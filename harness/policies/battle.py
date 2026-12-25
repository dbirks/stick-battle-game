"""Battle policies: aim every 15 ticks; scripted also dodges, reads gates, and hunts.

All policy inputs are player-visible ``BattleObservation`` objects.  The return value is
``(action, info)``; the battle runner, rather than the policy, owns the 15-tick hold.
"""

from __future__ import annotations

import hashlib
import json
import os
import random
import time
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any, NamedTuple

from harness.battle_text import gate_criteria, panel_options, render_state
from harness.policies.decision import PostFn, TIMEOUT_S as DECISION_TIMEOUT_S, _default_post
from harness.protocol import (
    ARMY_CAP,
    Action,
    BattleObservation,
    GatePanelObs,
    MoveAction,
    ShellObs,
    StripObs,
    WIDTH,
)

HOLD_TICKS = 15
DEFAULT_HOLD_TICKS = HOLD_TICKS
URGENT_BOMBER_Z = 0.35  # ADR-0023: a bomber group this close is shot before any gate
GATE_DECISION_Z = 0.6
BLAST_RADIUS = 480 / WIDTH
CLEAR_MARGIN = 0.0002
FLIP_CLOSE_Z = 0.15
HUNT_GATE_Z = 0.25
GOOD_GATE_OPS = frozenset(("add", "mul"))
TIMEOUT_S = DECISION_TIMEOUT_S
RETRIES = 1
CIRCUIT_OPEN_DECISIONS = 20
CIRCUIT_FAILURE_THRESHOLD = 3
DEFAULT_MODEL = "david-birks/nemotron-3-5-decision-8b"
DEFAULT_URL = "https://llm-collective.e-gineering.com/v1/systemone"
INSTRUCTIONS = (
    "Which gate panel should our squad cross? Choose the option that best preserves or grows "
    "our army, using the visible consequences."
)


class BattleDecision(NamedTuple):
    """Tuple result with optional attribute access for POC-style callers."""

    action: Action | None
    info: dict[str, Any]

    @property
    def hold_ticks(self) -> int:
        return HOLD_TICKS


@dataclass(frozen=True)
class _PendingGate:
    strip_id: int
    panel_index: int
    key: str
    info: dict[str, Any]


@dataclass(frozen=True)
class _Selection:
    panel_index: int
    key: str
    info: dict[str, Any]


def clamp_formation_x(x: float, half_width: float) -> float:
    """Clamp a normalized squad center so its formation fits on the track."""
    if 2.0 * half_width >= 1.0:
        return 0.5
    return min(1.0 - half_width, max(half_width, x))


def clamp_to_road(obs: BattleObservation, x: float) -> float:
    """clamp_formation_x, then inside the branch road when the army is on one (ADR-0023)."""
    x = clamp_formation_x(x, obs.ally_half_width)
    if obs.branch is not None:
        x0, x1 = obs.branch
        lo, hi = x0 + obs.ally_half_width, x1 - obs.ally_half_width
        x = (x0 + x1) / 2.0 if lo > hi else min(hi, max(lo, x))
    return x


def aim_action(obs: BattleObservation) -> MoveAction:
    """Aim at the closest enemy group, or return to the center with no groups."""
    if not obs.groups:
        return MoveAction(target_x=0.5)
    nearest = min(obs.groups, key=lambda group: (group.z, group.id))
    return MoveAction(target_x=nearest.x)


def _panel_is_stolen(panel: GatePanelObs) -> bool:
    return panel.golden and panel.claimed == 1


def _panel_is_deferred_flip(panel: GatePanelObs) -> bool:
    """Never prefer a flip panel while its visible op is bad."""
    return panel.flip and panel.op not in GOOD_GATE_OPS


def scripted_panel_index(obs: BattleObservation, strip: StripObs) -> int:
    """Choose the largest resulting count; distance and a close good flip break ties."""
    if not strip.panels:
        raise ValueError("cannot choose a panel from an empty strip")
    candidates = [
        index for index, panel in enumerate(strip.panels) if not _panel_is_stolen(panel)
    ]
    if not candidates:
        candidates = list(range(len(strip.panels)))
    if obs.branch is not None and (obs.branch_z is None or strip.z <= obs.branch_z):
        # ADR-0023: a strip that meets the army inside its branch road: only the panels
        # overlapping the branch are reachable (filtered before the flip preference).
        x0, x1 = obs.branch
        reachable = [
            index for index in candidates
            if strip.panels[index].x1 > x0 and strip.panels[index].x0 < x1
        ]
        if reachable:
            candidates = reachable
    preferred = [
        index for index in candidates
        if not _panel_is_deferred_flip(strip.panels[index])
    ]
    if preferred:
        candidates = preferred

    def choice_key(index: int) -> tuple[int, float, int, int]:
        panel = strip.panels[index]
        after = panel.apply(obs.ally_count, ARMY_CAP)
        close_good_flip = (
            panel.flip and strip.z < FLIP_CLOSE_Z and panel.op in GOOD_GATE_OPS
        )
        return (
            -after, abs(panel.center - obs.ally_x),
            0 if close_good_flip else 1, index,
        )

    return min(candidates, key=choice_key)


def _blast_bounds(shell: ShellObs) -> tuple[float, float]:
    return shell.x - BLAST_RADIUS, shell.x + BLAST_RADIUS


def _army_overlaps_blast(center: float, half_width: float, shell: ShellObs) -> bool:
    blast_left, blast_right = _blast_bounds(shell)
    return center - half_width <= blast_right and center + half_width >= blast_left


def _army_clears_blast(center: float, half_width: float, shell: ShellObs) -> bool:
    blast_left, blast_right = _blast_bounds(shell)
    return center + half_width < blast_left or center - half_width > blast_right


def _dodge_target(obs: BattleObservation) -> float | None:
    """Return the nearest safe center, or the center with least total blast overlap."""
    soon = tuple(shell for shell in obs.shells if shell.fuse > 0 or shell.z < 0.35)
    if not soon or not any(
        _army_overlaps_blast(obs.ally_x, obs.ally_half_width, shell) for shell in soon
    ):
        return None

    half_width = obs.ally_half_width
    if 2.0 * half_width >= 1.0:
        lower = upper = 0.5
    else:
        lower, upper = half_width, 1.0 - half_width
    if obs.branch is not None:
        # The army cannot leave its branch road: dodge inside it.
        b0, b1 = obs.branch
        if b0 + half_width <= b1 - half_width:
            lower, upper = max(lower, b0 + half_width), min(upper, b1 - half_width)
    current = min(upper, max(lower, clamp_formation_x(obs.ally_x, half_width)))
    candidates = [lower, upper, current]
    for shell in soon:
        blast_left, blast_right = _blast_bounds(shell)
        candidates.extend((
            blast_left - half_width - CLEAR_MARGIN,
            blast_right + half_width + CLEAR_MARGIN,
        ))
    valid = [
        center for center in candidates
        if lower <= center <= upper
        and all(_army_clears_blast(center, half_width, shell) for shell in soon)
    ]
    if valid:
        target = min(valid, key=lambda center: (abs(center - obs.ally_x), center))
        return clamp_formation_x(target, half_width)

    # If the whole track is covered, minimize the summed overlap.  The transition
    # points are where an army edge crosses a blast edge, so the minimum is represented.
    candidates = [lower, upper, current]
    for shell in soon:
        blast_left, blast_right = _blast_bounds(shell)
        candidates.extend((
            blast_left - half_width, blast_right - half_width,
            blast_left + half_width, blast_right + half_width,
        ))
    candidates = [clamp_formation_x(center, half_width) for center in candidates]

    def overlap_key(center: float) -> tuple[float, float, float]:
        overlap = 0.0
        for shell in soon:
            blast_left, blast_right = _blast_bounds(shell)
            overlap += max(
                0.0,
                min(center + half_width, blast_right)
                - max(center - half_width, blast_left),
            )
        return overlap, abs(center - obs.ally_x), center

    return min(candidates, key=overlap_key)


def scripted_route_index(army_count: int, routes: Sequence[str]) -> int:
    """Choose a visible route by army size, keeping AMBUSH behind better options."""
    if not routes:
        raise ValueError("cannot choose a route from an empty fork")
    if army_count < 60:
        preferences = ("armory", "safe", "rich", "bounty")
    elif army_count < 400:
        preferences = ("rich", "bounty")
    else:
        preferences = ("bounty", "rich")
    for name in preferences:
        if name in routes:
            return routes.index(name)
    if army_count >= 250:
        for index, name in enumerate(routes):
            if name == "ambush":
                return index
    for index, name in enumerate(routes):
        if name != "ambush":
            return index
    return 0


# Short aliases useful to scenario code.
scripted_aim = aim_action
best_panel = scripted_panel_index


class _BattlePolicy:
    name = "battle"

    def __init__(self) -> None:
        self._pending: _PendingGate | None = None

    def reset(self, seed: int) -> None:
        self._pending = None

    def _base_info(self) -> dict[str, Any]:
        return {
            "policy": self.name,
            "source": self.name,
            "fallback": False,
            "request_sha256": None,
            "choice": None,
            "probabilities": None,
            "confidence": None,
            "latency_ms": None,
        }

    def _aim_info(self, obs: BattleObservation) -> dict[str, Any]:
        return self._base_info()

    def _choose_gate(self, obs: BattleObservation, strip: StripObs) -> _Selection:
        raise NotImplementedError

    def decide(self, obs: BattleObservation) -> tuple[Action | None, dict[str, Any]]:
        if self._pending is not None:
            strip = next((item for item in obs.strips if item.id == self._pending.strip_id), None)
            if strip is None or strip.ally_crossed:
                self._pending = None
            elif self._pending.panel_index < len(strip.panels):
                panel = strip.panels[self._pending.panel_index]
                target = clamp_formation_x(panel.center, obs.ally_half_width)
                info = {
                    **self._pending.info,
                    "gate_pending": strip.id,
                    "model_fallback": False,
                }
                return BattleDecision(MoveAction(target_x=target), info)
            else:
                self._pending = None

        strip = obs.next_strip()
        if strip is not None and strip.z < GATE_DECISION_Z and strip.panels:
            selection = self._choose_gate(obs, strip)
            pending_info = {**self._base_info(), **selection.info}
            self._pending = _PendingGate(
                strip.id, selection.panel_index, selection.key, pending_info
            )
            panel = strip.panels[selection.panel_index]
            before = obs.ally_count
            after = panel.apply(before, ARMY_CAP)
            info = {
                **pending_info,
                "choice": selection.key,
                "strip": strip.id,
                "label": panel.label,
                "before": before,
                "after": after,
                "gate_choice": {
                    "strip": strip.id,
                    "label": panel.label,
                    "before": before,
                    "after": after,
                },
            }
            target = clamp_formation_x(panel.center, obs.ally_half_width)
            return BattleDecision(MoveAction(target_x=target), info)
        return BattleDecision(self._aim(obs), self._aim_info(obs))

    def _aim(self, obs: BattleObservation) -> Action | None:
        return aim_action(obs)


class RandomBattlePolicy(_BattlePolicy):
    name = "random"

    def __init__(self, seed: int = 0) -> None:
        super().__init__()
        self._rng = random.Random(seed)

    def reset(self, seed: int) -> None:
        super().reset(seed)
        self._rng = random.Random(seed)

    def _choose_gate(self, obs: BattleObservation, strip: StripObs) -> _Selection:
        options = panel_options(strip)
        keys = list(options)
        index = self._rng.randrange(len(keys))
        return _Selection(index, keys[index], {**self._base_info(), "choice": keys[index]})

    def _aim(self, obs: BattleObservation) -> Action | None:
        return MoveAction(target_x=self._rng.random())


class RandomGateBattlePolicy(RandomBattlePolicy):
    name = "random-gate"

    def _aim(self, obs: BattleObservation) -> Action | None:
        return aim_action(obs)


class IdleBattlePolicy(_BattlePolicy):
    """Never touches the screen: the army stays where it starts (owner balance check, 2026-12-23)."""

    name = "idle"

    def decide(self, obs: BattleObservation) -> tuple[Action | None, dict[str, Any]]:
        return BattleDecision(None, self._base_info())


class ScriptedBattlePolicy(_BattlePolicy):
    name = "scripted"

    def _choose_gate(self, obs: BattleObservation, strip: StripObs) -> _Selection:
        options = panel_options(strip)
        keys = list(options)
        index = scripted_panel_index(obs, strip)
        return _Selection(index, keys[index], {**self._base_info(), "choice": keys[index]})

    def _gate_decision(
        self, obs: BattleObservation, strip: StripObs
    ) -> tuple[Action | None, dict[str, Any]]:
        selection = self._choose_gate(obs, strip)
        panel = strip.panels[selection.panel_index]
        base_info = {
            **self._base_info(), **selection.info, "reason": "gate"
        }
        before = obs.ally_count
        after = panel.apply(before, ARMY_CAP)
        info = {
            **base_info,
            "choice": selection.key,
            "strip": strip.id,
            "label": panel.label,
            "before": before,
            "after": after,
            "gate_choice": {
                "strip": strip.id,
                "label": panel.label,
                "before": before,
                "after": after,
            },
        }
        target = clamp_formation_x(panel.center, obs.ally_half_width)
        return BattleDecision(MoveAction(target_x=target), info)

    def _hunt_action(self, obs: BattleObservation) -> Action | None:
        # ADR-0023: bombers charge and explode on contact, so shoot them first — the nearest
        # bomber group still far enough away to matter (z < 0.6 of the track).
        bombers = [group for group in obs.groups if group.kind == "bomber" and group.z < 0.6]
        if bombers:
            target_group = min(bombers, key=lambda group: (group.z, group.id))
            return MoveAction(target_x=clamp_to_road(obs, target_group.x))
        gunners = [group for group in obs.groups if group.kind == "gunner"]
        if gunners:
            target_group = min(gunners, key=lambda group: (group.z, group.id))
        else:
            enemies = [group for group in obs.groups if not group.engaged]
            if not enemies:
                return aim_action(obs)
            target_group = min(
                enemies, key=lambda group: (-group.count, group.z, group.id)
            )
        return MoveAction(target_x=clamp_to_road(obs, target_group.x))

    def _fork_decision(
        self, obs: BattleObservation, fork_z: float, routes: Sequence[str]
    ) -> BattleDecision:
        index = scripted_route_index(obs.ally_count, routes)
        target = clamp_formation_x((index + 0.5) / len(routes), obs.ally_half_width)
        return BattleDecision(
            MoveAction(target_x=target),
            {
                **self._base_info(), "reason": "fork", "choice": routes[index],
                "route_index": index, "fork_z": fork_z,
            },
        )

    def decide(self, obs: BattleObservation) -> tuple[Action | None, dict[str, Any]]:
        # Shells always win: a route or gate target must never starve a dodge.
        dodge_target = _dodge_target(obs)
        if dodge_target is not None:
            return BattleDecision(
                MoveAction(target_x=dodge_target),
                {**self._base_info(), "reason": "dodge"},
            )

        # ADR-0023 review: a bomber pack about to reach the army outranks any gate.
        urgent = [g for g in obs.groups if g.kind == "bomber" and g.z < URGENT_BOMBER_Z]
        if urgent:
            target_group = min(urgent, key=lambda group: (group.z, group.id))
            return BattleDecision(
                MoveAction(target_x=clamp_to_road(obs, target_group.x)),
                {**self._base_info(), "reason": "bomber"},
            )

        strip = obs.next_strip()
        fork = getattr(obs, "fork", None)
        fork_z: float | None = None
        routes: Sequence[str] = ()
        if fork is not None:
            if isinstance(fork, dict):
                fork_z = float(fork["z"])
                routes = tuple(fork["routes"])
            else:
                fork_z = float(fork.z)
                routes = tuple(fork.routes)

        # A stopped road gives the army something to hunt. Still let a close gate
        # win, since gates remain actionable while the road is stopped.
        clashing = bool(getattr(obs, "clashing", False))
        close_gate = strip is not None and strip.z < GATE_DECISION_Z and bool(strip.panels)
        if clashing and not close_gate:
            return BattleDecision(
                self._hunt_action(obs), {**self._base_info(), "reason": "hunt"}
            )

        close_fork = fork_z is not None and fork_z < GATE_DECISION_Z and bool(routes)
        if close_fork and (not close_gate or fork_z < strip.z):
            return self._fork_decision(obs, fork_z, routes)
        if close_gate:
            return self._gate_decision(obs, strip)
        if strip is None or strip.z > HUNT_GATE_Z:
            return BattleDecision(
                self._hunt_action(obs), {**self._base_info(), "reason": "hunt"}
            )
        return BattleDecision(
            aim_action(obs), {**self._base_info(), "reason": "hunt"}
        )


# --- Nemotron gate chooser -----------------------------------------------------------------

class DecisionBattlePolicy(_BattlePolicy):
    """Choose one panel per approaching strip, with ADR-0007's offline fallback."""

    name = "decision"

    def __init__(
        self,
        post: PostFn | None = None,
        api_key: str | None = None,
        url: str | None = None,
        model: str | None = None,
    ) -> None:
        super().__init__()
        self.api_key = api_key if api_key is not None else os.environ.get("LLMC_API_KEY")
        self.url = url if url is not None else os.environ.get("SYSTEMONE_URL", DEFAULT_URL)
        self.model = model or DEFAULT_MODEL
        self._post: PostFn = post if post is not None else _default_post
        self.stats: dict[str, Any] = {
            "calls": 0,
            "failures": 0,
            "fallbacks": 0,
            "latencies": [],
        }
        self._consecutive_failures = 0
        self._circuit_remaining = 0

    def reset(self, seed: int) -> None:
        super().reset(seed)
        self._consecutive_failures = 0
        self._circuit_remaining = 0

    def _offline_reason(self) -> str | None:
        if not self.api_key:
            return "no_api_key"
        if self._circuit_remaining > 0:
            return "circuit_open"
        return None

    def _aim_info(self, obs: BattleObservation) -> dict[str, Any]:
        # In an offline run even the aim records are explicitly labelled as fallback.  The
        # runner counts model_fallback separately, so aim records do not inflate gate stats.
        reason = self._offline_reason()
        if reason is not None:
            return {
                **self._base_info(),
                "source": "fallback",
                "fallback": True,
                "model_fallback": False,
                "error": reason,
            }
        return {**self._base_info(), "source": "scripted"}

    def _redact(self, value: Any) -> Any:
        """Keep a credential out of even a malicious fake endpoint's response fields."""
        if not self.api_key:
            return value
        if isinstance(value, str):
            return value.replace(self.api_key, "[redacted]")
        if isinstance(value, dict):
            return {self._redact(key): self._redact(item) for key, item in value.items()}
        if isinstance(value, list):
            return [self._redact(item) for item in value]
        if isinstance(value, tuple):
            return tuple(self._redact(item) for item in value)
        return value

    @staticmethod
    def _parse_choice(answer: Any, opts: dict[str, Any]) -> tuple[str, dict[str, Any]]:
        if not isinstance(answer, dict):
            raise ValueError("response is not an object")
        try:
            gate = answer["answers"]["gate"]
            choice = gate["choice"]
        except (KeyError, TypeError) as exc:
            raise ValueError(f"missing answers.gate.choice: {type(exc).__name__}") from exc
        if not isinstance(choice, str) or choice not in opts:
            raise ValueError("invalid choice")
        return choice, gate if isinstance(gate, dict) else {}

    def _record_latency(self, started: float) -> float:
        latency = (time.perf_counter() - started) * 1000.0
        self.stats["latencies"].append(latency)
        return latency

    def _fallback_selection(
        self,
        obs: BattleObservation,
        strip: StripObs,
        options: dict[str, Any],
        error: str,
        request_sha256: str | None,
        latency_ms: float | None,
        count_failure: bool,
    ) -> _Selection:
        index = scripted_panel_index(obs, strip)
        key = list(options)[index]
        self.stats["fallbacks"] += 1
        if count_failure:
            self._consecutive_failures += 1
            if self._consecutive_failures >= CIRCUIT_FAILURE_THRESHOLD:
                self._circuit_remaining = CIRCUIT_OPEN_DECISIONS
                self._consecutive_failures = 0
        info = {
            **self._base_info(),
            "source": "fallback",
            "fallback": True,
            "model_fallback": True,
            "error": self._redact(error),
            "request_sha256": request_sha256,
            "choice": key,
            "probabilities": None,
            "confidence": None,
            "latency_ms": round(latency_ms, 1) if latency_ms is not None else None,
        }
        return _Selection(index, key, info)

    def _choose_gate(self, obs: BattleObservation, strip: StripObs) -> _Selection:
        options = panel_options(strip)
        reason = self._offline_reason()
        if reason is not None:
            if reason == "circuit_open":
                self._circuit_remaining -= 1
            return self._fallback_selection(
                obs, strip, options, reason, None, None, count_failure=False
            )

        body = {
            "model": self.model,
            "state": render_state(obs, strip),
            "questions": {
                "gate": {
                    "type": "choice",
                    "instructions": INSTRUCTIONS,
                    "criteria": gate_criteria(obs, strip),
                }
            },
        }
        request_sha256 = hashlib.sha256(
            json.dumps(body, sort_keys=True).encode("utf-8")
        ).hexdigest()
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }
        last_error = "unknown"
        last_latency: float | None = None
        for _attempt in range(1 + RETRIES):
            self.stats["calls"] += 1
            started = time.perf_counter()
            try:
                answer = self._post(self.url, headers, body, TIMEOUT_S)
            except (OSError, ValueError) as exc:
                last_error = type(exc).__name__
                last_latency = self._record_latency(started)
                self.stats["failures"] += 1
                continue
            last_latency = self._record_latency(started)
            try:
                choice, gate = self._parse_choice(answer, options)
            except ValueError as exc:
                last_error = str(exc)
                self.stats["failures"] += 1
                continue
            self._consecutive_failures = 0
            index = list(options).index(choice)
            info = {
                **self._base_info(),
                "source": "model",
                "fallback": False,
                "model_fallback": False,
                "choice": choice,
                "probabilities": self._redact(gate.get("probabilities")),
                "confidence": self._redact(gate.get("confidence")),
                "latency_ms": round(last_latency, 1),
                "request_sha256": request_sha256,
            }
            return _Selection(index, choice, info)
        return self._fallback_selection(
            obs, strip, options, last_error, request_sha256, last_latency,
            count_failure=True,
        )


# Familiar names for callers using the POC policy module's naming convention.
RandomPolicy = RandomBattlePolicy
RandomGatePolicy = RandomGateBattlePolicy
ScriptedPolicy = ScriptedBattlePolicy
DecisionPolicy = DecisionBattlePolicy
BattleRandomPolicy = RandomBattlePolicy
BattleRandomGatePolicy = RandomGateBattlePolicy
BattleScriptedPolicy = ScriptedBattlePolicy
BattleDecisionPolicy = DecisionBattlePolicy


def make_policy(name: str, seed: int = 0) -> _BattlePolicy:
    """Construct one of the command-line policy variants."""
    if name == "random":
        return RandomBattlePolicy(seed)
    if name == "random-gate":
        return RandomGateBattlePolicy(seed)
    if name == "scripted":
        return ScriptedBattlePolicy()
    if name == "idle":
        return IdleBattlePolicy()
    if name == "decision":
        return DecisionBattlePolicy()
    raise ValueError(f"unknown battle policy: {name}")
