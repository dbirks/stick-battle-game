"""Deterministic, replayable battle scenarios with invariant checks.

Runner: ``python -m harness.battle_scenario <files...> [--repeat N] [--out DIR]``

Each scenario file uses schema "battle-1" (examples/scenarios/battle_*.json):

    {"schema": "battle-1", "name", "description", "seed", "fixture": {...},
     "steps": [{"action": null | {"kind": "move", "target_x": 0..1} | {"kind": "release"},
                "ticks": 1..600,
                "expect": {optional: "allies", "group_counts", "phase", "wave", "kills",
                           "streak", "frenzy_ticks", "bounty", "squad_x",
                           "events": {"<type>": exact count},
                           "event_checks": [{"type", "where", "count", "every"}]}}}]}

``event_checks`` selects events by type and exact ``where`` fields, requires ``count``
matches, and requires every selected event to equal the exact ``every`` fields.

For every scenario the runner resets the battle scene with the seed and fixture
(docs/contracts/battle.md, canonical schema 4) through the harness adapter, runs the
steps, checks ``expect`` against ``get_state()`` and the step's events, and after every
step enforces the run invariants (InvariantTracker). A scenario with an empty ``steps``
list is a reset-determinism check: reset twice with the same seed and fixture and
require the same state hash (used by examples/scenarios/battle_restart.json).

Exit codes: 0 all pass, 1 any expectation/invariant/determinism failure,
2 bad scenario file, 3 infrastructure failure.
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from harness.adapters.godot_native import GodotSession, LaunchConfig, launch
from harness.protocol import (
    ARMY_CAP,
    BATTLE_SCENE,
    GROUP_CAP,
    GATE_OPS,
    KIND_GROUP_CAP,
    KIND_NAMES,
    MAX_ALIVE_ENEMIES,
    MAX_STEP_TICKS,
    Action,
    MoveAction,
    ProtocolError,
    ReleaseAction,
)

SCHEMA = "battle-1"

# BattleRules constants the invariants need (docs/contracts/battle.md "Rules").
ALLY_HP_MAX = 30
KIND_HP = (30, 300, 1000, 3000, 240, 90, 50)  # ADR-0023 adds SHIELD 90 and BOMBER 50
HP_GROWTH_PCT = 10  # ADR-0022, BattleRules.HP_GROWTH_PCT
ENEMY_MAX_SPEED = 320
MAX_SHELLS = 8
SHELL_FUSE = 30
FRENZY_TICKS = 240
ENEMY_KINDS = KIND_NAMES
# ADR-0023: blitz pickups and ARMORY also draw laser and rocket.
PICKUP_WEAPONS = ("rapid", "spread", "heavy", "laser", "rocket")
TEAM_ALLY = 0
TEAM_ENEMY = 1
TRACK_W = 10000
MAX_COLS = 14  # BattleRules.MAX_COLS (needed by the stable-spots replica)
MAX_WAVE_EVENT_T = 36000
MAX_PANEL_N = 100
MAX_FIXTURE_WAVES = 50

_TOP_KEYS = ("schema", "name", "description", "seed", "fixture", "steps")
_EXPECT_KEYS = ("allies", "group_counts", "phase", "wave", "kills", "streak",
                "frenzy_ticks", "bounty", "squad_x", "events", "event_checks")


class ScenarioError(Exception):
    """A scenario file is malformed; the runner exits 2."""


@dataclass(frozen=True)
class Step:
    action: Action | None  # None = no input event; the held touch (if any) persists
    ticks: int
    expect: dict[str, Any]


@dataclass(frozen=True)
class Scenario:
    path: Path
    name: str
    description: str
    seed: int
    fixture: dict[str, Any]
    steps: tuple[Step, ...]


def _is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _fail(detail: str) -> None:
    raise ScenarioError(detail)


def load_scenario(path: Path) -> Scenario:
    """Parse and validate one scenario file; raises ScenarioError on anything bad."""
    path = Path(path)
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except OSError as exc:
        _fail(f"cannot read {path}: {exc}")
    except json.JSONDecodeError as exc:
        _fail(f"invalid JSON: {exc}")
    if not isinstance(raw, dict):
        _fail("scenario must be a JSON object")
    unknown = sorted(set(raw) - set(_TOP_KEYS))
    if unknown:
        _fail(f"unknown top-level keys {unknown}")
    missing = [key for key in _TOP_KEYS if key not in raw]
    if missing:
        _fail(f"missing top-level keys {missing}")
    if raw["schema"] != SCHEMA:
        _fail(f"schema must be {SCHEMA!r}, got {raw['schema']!r}")
    name = raw["name"]
    if not isinstance(name, str) or not name or "/" in name or "\\" in name:
        _fail("name must be a non-empty string without path separators")
    description = raw["description"]
    if not isinstance(description, str):
        _fail("description must be a string")
    seed = raw["seed"]
    if not _is_int(seed):
        _fail("seed must be an integer")
    fixture = _parse_fixture(raw["fixture"])
    steps_raw = raw["steps"]
    if not isinstance(steps_raw, list):
        _fail("steps must be a list")
    steps = tuple(_parse_step(index, item) for index, item in enumerate(steps_raw))
    return Scenario(path=path, name=name, description=description, seed=seed,
                    fixture=fixture, steps=steps)


def _parse_fixture(raw: Any) -> dict[str, Any]:
    """Local mirror of BattleWorld.parse_fixture validation (game/simulation/battle)."""
    if not isinstance(raw, dict):
        _fail("fixture must be an object")
    unknown = sorted(set(raw) - {"allies", "squad_x", "waves", "blitz", "forks", "march_speed"})
    if unknown:
        _fail(f"unknown fixture keys {unknown}")
    out: dict[str, Any] = {}
    if "allies" in raw:
        value = raw["allies"]
        if not _is_int(value) or not 1 <= value <= ARMY_CAP:
            _fail(f"allies must be an integer from 1 to {ARMY_CAP}, got {value!r}")
        out["allies"] = value
    if "squad_x" in raw:
        value = raw["squad_x"]
        if not _is_int(value) or not 0 <= value <= TRACK_W:
            _fail(f"squad_x must be an integer from 0 to {TRACK_W}, got {value!r}")
        out["squad_x"] = value
    if "march_speed" in raw:
        value = raw["march_speed"]
        if not _is_int(value) or not 30 <= value <= 300:
            _fail(f"fixture march_speed must be an integer from 30 to 300, got {value!r}")
        out["march_speed"] = value
    if "blitz" in raw:
        if not isinstance(raw["blitz"], bool):
            _fail("fixture blitz must be a boolean")
        out["blitz"] = raw["blitz"]
    if "forks" in raw:
        if not isinstance(raw["forks"], bool):
            _fail("fixture forks must be a boolean")
        out["forks"] = raw["forks"]
    if "waves" in raw:
        waves_raw = raw["waves"]
        if not isinstance(waves_raw, list) or len(waves_raw) > MAX_FIXTURE_WAVES:
            _fail(f"waves must be a list of at most {MAX_FIXTURE_WAVES} waves")
        out["waves"] = [_parse_wave(index, wave) for index, wave in enumerate(waves_raw)]
    return out


def _parse_wave(index: int, raw: Any) -> dict[str, Any]:
    if not isinstance(raw, dict) or not isinstance(raw.get("events"), list):
        _fail(f"wave {index} must be an object with an 'events' list")
    events = [_parse_wave_event(index, event) for event in raw["events"]]
    return {"events": events}


def _parse_wave_event(wave_index: int, raw: Any) -> dict[str, Any]:
    where = f"wave {wave_index}"
    if not isinstance(raw, dict):
        _fail(f"{where}: event must be an object")
    t = raw.get("t")
    if not _is_int(t) or not 0 <= t <= MAX_WAVE_EVENT_T:
        _fail(f"{where}: event t must be an integer from 0 to {MAX_WAVE_EVENT_T}, got {t!r}")
    kind = raw.get("kind")
    if kind == "group":
        for key in ("count", "x", "speed"):
            if key not in raw:
                _fail(f"{where}: group event is missing {key}")
        count, x, speed = raw["count"], raw["x"], raw["speed"]
        if not _is_int(count) or not 1 <= count <= GROUP_CAP:
            _fail(f"{where}: group count must be 1..{GROUP_CAP}, got {count!r}")
        if not _is_int(x) or not 0 <= x <= TRACK_W:
            _fail(f"{where}: group x must be 0..{TRACK_W}, got {x!r}")
        if not _is_int(speed) or not 1 <= speed <= ENEMY_MAX_SPEED:
            _fail(f"{where}: group speed must be 1..{ENEMY_MAX_SPEED}, got {speed!r}")
        enemy = raw.get("enemy", "grunt")
        if enemy not in ENEMY_KINDS:
            _fail(f"{where}: enemy must be one of {ENEMY_KINDS}, got {enemy!r}")
        kind_index = ENEMY_KINDS.index(enemy)
        if count > KIND_GROUP_CAP[kind_index]:
            _fail(f"{where}: {enemy} group count must be at most {KIND_GROUP_CAP[kind_index]}, got {count}")
        extra = sorted(set(raw) - {"t", "kind", "count", "x", "speed", "enemy"})
        if extra:
            _fail(f"{where}: unknown group event keys {extra}")
        return {"t": t, "kind": "group", "count": count, "x": x, "speed": speed,
                "enemy": enemy}
    if kind == "strip":
        panels = raw.get("panels")
        if not isinstance(panels, list) or not 2 <= len(panels) <= 3:
            _fail(f"{where}: strip needs 2 or 3 panels, got {panels!r}")
        clean = [_parse_panel(wave_index, panel) for panel in panels]
        extra = sorted(set(raw) - {"t", "kind", "panels", "slide"})
        if extra:
            _fail(f"{where}: unknown strip event keys {extra}")
        out = {"t": t, "kind": "strip", "panels": clean}
        if "slide" in raw:
            slide = raw["slide"]
            if (not isinstance(slide, list) or len(slide) != 2
                    or not all(_is_int(value) for value in slide)
                    or not 0 <= slide[0] <= 2000 or not 20 <= slide[1] <= 600):
                _fail(f"{where}: slide must be [amp 0..2000, period 20..600]")
            out["slide"] = list(slide)
        return out
    if kind == "pickup":
        x = raw.get("x")
        if not _is_int(x) or not 0 <= x <= TRACK_W:
            _fail(f"{where}: pickup x must be an integer from 0 to {TRACK_W}, got {x!r}")
        weapon = raw.get("weapon")
        if weapon not in PICKUP_WEAPONS:
            _fail(f"{where}: pickup weapon must be one of {PICKUP_WEAPONS}, got {weapon!r}")
        extra = sorted(set(raw) - {"t", "kind", "x", "weapon"})
        if extra:
            _fail(f"{where}: unknown pickup event keys {extra}")
        return {"t": t, "kind": "pickup", "x": x, "weapon": weapon}
    _fail(f"{where}: event kind must be 'group', 'strip' or 'pickup', got {kind!r}")


def _check_panel_values(op: Any, n: Any, where: str) -> None:
    if op not in GATE_OPS:
        _fail(f"{where}: panel op must be one of {GATE_OPS}, got {op!r}")
    if not _is_int(n) or not 1 <= n <= MAX_PANEL_N:
        _fail(f"{where}: panel n must be 1..{MAX_PANEL_N}, got {n!r}")
    if op in ("mul", "div") and n < 2:
        _fail(f"{where}: {op} panels need n >= 2, got {n!r}")


def _parse_panel(wave_index: int, raw: Any) -> Any:
    where = f"wave {wave_index}"
    if isinstance(raw, list):
        if len(raw) != 2:
            _fail(f"{where}: panel must be [op, n], got {raw!r}")
        _check_panel_values(raw[0], raw[1], where)
        return [raw[0], raw[1]]
    if not isinstance(raw, dict):
        _fail(f"{where}: panel must be [op, n] or an object, got {raw!r}")
    unknown = sorted(set(raw) - {"op", "n", "alt", "flip", "flip_offset", "golden"})
    if unknown:
        _fail(f"{where}: unknown panel keys {unknown}")
    _check_panel_values(raw.get("op"), raw.get("n"), where)
    out: dict[str, Any] = {"op": raw["op"], "n": raw["n"]}
    if "flip" in raw or "alt" in raw:
        flip = raw.get("flip")
        alt = raw.get("alt")
        if (not _is_int(flip) or not 10 <= flip <= 600
                or not isinstance(alt, list) or len(alt) != 2):
            _fail(f"{where}: a flip panel needs alt [op, n] and flip 10..600")
        _check_panel_values(alt[0], alt[1], where)
        offset = raw.get("flip_offset", 0)
        if not _is_int(offset) or not 0 <= offset <= 1200:
            _fail(f"{where}: flip_offset must be 0..1200")
        out.update({"alt": [alt[0], alt[1]], "flip": flip, "flip_offset": offset})
    if "golden" in raw:
        if not isinstance(raw["golden"], bool):
            _fail(f"{where}: golden must be a boolean")
        if raw["golden"]:
            out["golden"] = True
    return out


def _parse_step(index: int, raw: Any) -> Step:
    where = f"step {index}"
    if not isinstance(raw, dict):
        _fail(f"{where}: step must be an object")
    unknown = sorted(set(raw) - {"action", "ticks", "expect"})
    if unknown:
        _fail(f"{where}: unknown keys {unknown}")
    for key in ("action", "ticks"):
        if key not in raw:
            _fail(f"{where}: missing {key}")
    ticks = raw["ticks"]
    if not _is_int(ticks) or not 1 <= ticks <= MAX_STEP_TICKS:
        _fail(f"{where}: ticks must be an integer from 1 to {MAX_STEP_TICKS}, got {ticks!r}")
    action_raw = raw["action"]
    action: Action | None
    if action_raw is None:
        action = None
    elif isinstance(action_raw, dict):
        action_kind = action_raw.get("kind")
        action_keys = set(action_raw)
        if action_kind == "move":
            if action_keys != {"kind", "target_x"}:
                _fail(f"{where}: move action keys must be exactly kind+target_x, got {sorted(action_keys)}")
            target = action_raw["target_x"]
            if not isinstance(target, (int, float)) or isinstance(target, bool) or not 0.0 <= float(target) <= 1.0:
                _fail(f"{where}: move target_x must be a number in [0, 1], got {target!r}")
            action = MoveAction(target_x=float(target))
        elif action_kind == "release":
            if action_keys != {"kind"}:
                _fail(f"{where}: release action takes no other keys, got {sorted(action_keys)}")
            action = ReleaseAction()
        else:
            _fail(f"{where}: action kind must be 'move' or 'release', got {action_kind!r}")
    else:
        _fail(f"{where}: action must be null, a move or a release object")
    expect = _parse_expect(where, raw.get("expect"))
    return Step(action=action, ticks=ticks, expect=expect)


def _parse_expect(where: str, raw: Any) -> dict[str, Any]:
    if raw is None:
        return {}
    if not isinstance(raw, dict):
        _fail(f"{where}: expect must be an object or null")
    unknown = sorted(set(raw) - set(_EXPECT_KEYS))
    if unknown:
        _fail(f"{where}: unknown expect keys {unknown}")
    out: dict[str, Any] = {}
    for key in ("allies", "wave", "kills", "streak", "frenzy_ticks", "squad_x"):
        if key in raw:
            if not _is_int(raw[key]):
                _fail(f"{where}: expect.{key} must be an integer, got {raw[key]!r}")
            out[key] = raw[key]
    if "bounty" in raw:
        if not isinstance(raw["bounty"], bool):
            _fail(f"{where}: expect.bounty must be a boolean")
        out["bounty"] = raw["bounty"]
    if "group_counts" in raw:
        counts = raw["group_counts"]
        if not isinstance(counts, list) or not all(_is_int(item) for item in counts):
            _fail(f"{where}: expect.group_counts must be a list of integers, got {counts!r}")
        out["group_counts"] = list(counts)
    if "phase" in raw:
        if raw["phase"] not in ("running", "defeat"):
            _fail(f"{where}: expect.phase must be 'running' or 'defeat', got {raw['phase']!r}")
        out["phase"] = raw["phase"]
    if "events" in raw:
        events = raw["events"]
        if not isinstance(events, dict) or not all(
            isinstance(key, str) and _is_int(value) for key, value in events.items()
        ):
            _fail(f"{where}: expect.events must map event types to exact counts, got {events!r}")
        out["events"] = dict(events)
    if "event_checks" in raw:
        checks = raw["event_checks"]
        if not isinstance(checks, list):
            _fail(f"{where}: event_checks must be a list")
        clean_checks: list[dict[str, Any]] = []
        for check in checks:
            if not isinstance(check, dict):
                _fail(f"{where}: each event_check must be an object")
            unknown_check = sorted(set(check) - {"type", "where", "count", "every"})
            if unknown_check or not isinstance(check.get("type"), str) or not check["type"]:
                _fail(f"{where}: event_check needs a type and only type/where/count/every keys")
            if not _is_int(check.get("count")) or check["count"] < 0:
                _fail(f"{where}: event_check count must be a non-negative integer")
            if any(not isinstance(check.get(key, {}), dict) for key in ("where", "every")):
                _fail(f"{where}: event_check where/every must be objects")
            clean_checks.append(dict(check))
        out["event_checks"] = clean_checks
    return out


class InvariantTracker:
    """Run-scoped battle invariants (docs/contracts/battle.md), checked after every step.

    State checks (canonical schema 4 from ``get_state``):
    - soldier rows have nine fields and bullets have six; hp is within the row's kind max;
    - counts are never negative and allies/groups/living enemies respect their caps;
    - all soldier ids are unique across allies and groups;
    - state ``kills`` and ``ally_losses`` reconcile with kill events (gate losses do not count);
    - ``phase == "defeat"`` iff there are no allies.
    Event checks (cumulative over the whole run):
    - each ``kill`` event id appears exactly once;
    - each soldier crosses a given strip at most once;
    - every gate result is re-derived from its crossers, seen counter and cap;
    - every removed soldier has exactly one same-tick, same-team ``gate_loss``, and every
      ``gate_loss`` matches a removal in a same-tick gate event (no stray losses);
    - each gate event's ``seen`` equals the running crosser total for its
      (strip, team, panel) across earlier events, and the state's strip ``ally_seen``/
      ``enemy_seen`` equal those totals at step ends;
    - an enemy gate event's ``cap`` equals
      ``min(KIND_GROUP_CAP[kind], before + max(0, MAX_ALIVE_ENEMIES - living))`` when the
      group's kind is known (else the relaxed bounds ``before <= cap <= GROUP_CAP``);
    - within one tick, the same army's gate events chain: each ``before`` equals the
      previous event's ``after``;
    - crossers are unique and refer to soldiers that exist in some state or were created
      during the step; in a plain game they also strictly increase (ids increase with
      slots). ADR-0023 stable spots reorder blitz armies, so in blitz only uniqueness holds;
    - ADR-0023 stable spots: in a blitz game with no branch road, when allies only lose
      soldiers to kill events (no ally gate or bounty events in the step), the new ally id
      order must equal ``Troops.compact_cols`` applied per death tick (each column closes up
      forward; only a long column's back-most soldier may move, to a short column's tail).
    """

    def __init__(self) -> None:
        self._kill_ids: set[int] = set()
        self._crossed: set[tuple[int, int]] = set()
        self._enemy_kills = 0
        self._ally_kills = 0
        # Cross-step gate bookkeeping (contract "Gates (per soldier)").
        self._seen_totals: dict[tuple[Any, Any, Any], int] = {}
        self._last_after: dict[tuple[Any, Any, Any], int] = {}
        self._group_kinds: dict[int, int] = {}
        self._soldier_kinds: dict[int, int] = {}
        self._counted_group_ids: set[int] | None = None
        self._known_ids: set[int] = set()
        self._living_enemies: int | None = None
        self._next_id: int | None = None
        self._prev_next_id: int | None = None
        self._shell_aim_ids: set[int] = set()
        self._golden_claims: dict[tuple[Any, Any], int] = {}
        # ADR-0023 stable-spots check: the previous state's ally id order and flags.
        self._prev_ally_ids: list[int] | None = None
        self._prev_blitz = False
        self._prev_branch = False

    def check(self, state: dict[str, Any], events: list[dict[str, Any]]) -> list[str]:
        violations: list[str] = []
        if state.get("schema") != 4:
            violations.append(f"canonical schema {state.get('schema')!r} != 4")
        self._check_blitz_state(state, violations)
        allies = state["allies"]
        groups = state["groups"]
        # Learn soldier ids and group kinds from this state before replaying events:
        # crosser ids must refer to soldiers that exist.
        for row in allies:
            if isinstance(row, list) and len(row) == 9 and _is_int(row[0]):
                self._known_ids.add(row[0])
        for group in groups:
            if _is_int(group.get("id")) and _is_int(group.get("kind")):
                self._group_kinds[group["id"]] = group["kind"]
            for row in group.get("soldiers", []):
                if isinstance(row, list) and len(row) == 9 and _is_int(row[0]):
                    self._known_ids.add(row[0])
                    if _is_int(row[7]):
                        self._soldier_kinds[row[0]] = row[7]
        for row in allies:
            if isinstance(row, list) and len(row) == 9 and _is_int(row[0]) and _is_int(row[7]):
                self._soldier_kinds[row[0]] = row[7]
        if self._counted_group_ids is None:
            self._counted_group_ids = {
                group["id"] for group in groups if _is_int(group.get("id"))
            }
        current_next = state.get("next_id")
        if _is_int(current_next):
            if self._next_id is not None:
                self._prev_next_id = self._next_id
            self._next_id = current_next
        # Living enemies at the start of this step, then replayed through the events:
        # gate events of a tick all happen before its kill events (tick order steps 5
        # and 10), so event order gives the living count at each gate event.
        living = self._living_enemies
        if living is None:
            living = sum(len(group["soldiers"]) for group in groups)
        gate_losses: dict[tuple[Any, Any, Any], int] = {}
        removals: dict[tuple[Any, Any, Any], int] = {}
        # Accumulate this step's events first: the state already reflects kills and
        # gate results applied in the same tick (contract tick order steps 5 and 10).
        for event in events:
            event_type = event.get("type")
            if event_type == "group_spawn":
                if _is_int(event.get("count")):
                    living += event["count"]
                if _is_int(event.get("id")):
                    self._counted_group_ids.add(event["id"])
            elif event_type == "group_destroyed":
                if _is_int(event.get("group")):
                    self._counted_group_ids.discard(event["group"])
            elif event_type == "merge":
                # A joiner already seen in an earlier state (or by group_spawn in this
                # step) is already included in living. Only an unseen joiner needs adding;
                # later kill events in the same tick then account for losses after the merge.
                from_id = event.get("from")
                count = event.get("count")
                if not _is_int(count) or count < 0:
                    violations.append(f"merge count must be a non-negative integer: {count!r}")
                elif _is_int(from_id) and from_id not in self._counted_group_ids:
                    living += count
                if _is_int(from_id):
                    self._counted_group_ids.discard(from_id)
            elif event_type == "kill":
                kill_id = event["id"]
                if kill_id in self._kill_ids:
                    violations.append(f"duplicate kill id {kill_id}")
                else:
                    self._kill_ids.add(kill_id)
                if event.get("team") == TEAM_ENEMY:
                    self._enemy_kills += 1
                    living -= 1
                elif event.get("team") == TEAM_ALLY:
                    self._ally_kills += 1
            elif event_type == "gate_loss":
                key = (event.get("tick"), event["id"], event.get("team"))
                gate_losses[key] = gate_losses.get(key, 0) + 1
            elif event_type == "gate":
                self._check_gate(event, violations, living, state.get("blitz") is True)
                if event.get("team") == TEAM_ENEMY and _is_int(event.get("added")):
                    living += event["added"] - len(event.get("removed", []))
                for soldier_id in event.get("removed", []):
                    key = (event.get("tick"), soldier_id, event.get("team"))
                    removals[key] = removals.get(key, 0) + 1
            elif event_type == "shell_aim":
                if _is_int(event.get("id")):
                    self._shell_aim_ids.add(event["id"])
            elif event_type == "shell_launch":
                if event.get("id") not in self._shell_aim_ids:
                    violations.append(f"shell_launch id {event.get('id')} was not aimed earlier")
            elif event_type == "shell_burst":
                if not _is_int(event.get("hits")) or event["hits"] < 0:
                    violations.append(f"shell_burst hits must be a non-negative integer: {event.get('hits')!r}")
            elif event_type == "gate_claim":
                self._claim_golden((event.get("strip"), event.get("panel")), event.get("team"), violations)
        frenzy_positions = [i for i, event in enumerate(events) if event.get("type") == "frenzy"]
        if frenzy_positions:
            last_frenzy = frenzy_positions[-1]
            later_streak = any(event.get("type") == "streak" for event in events[last_frenzy + 1:])
            if not later_streak and state.get("streak") != 0:
                violations.append("frenzy event did not coincide with a streak reset to 0")
        for (tick, soldier_id, team), removal_count in removals.items():
            loss_count = gate_losses.get((tick, soldier_id, team), 0)
            if removal_count != 1 or loss_count != 1:
                violations.append(
                    f"gate_loss for soldier {soldier_id} team {team} tick {tick}: "
                    f"expected one removal and one loss, got {removal_count} removals and {loss_count} losses"
                )
        for (tick, soldier_id, team) in gate_losses:
            if (tick, soldier_id, team) not in removals:
                violations.append(
                    f"stray gate_loss: soldier {soldier_id} team {team} tick {tick} "
                    "was not removed by any gate event of this tick"
                )
        # The strips' state counters must equal the crosser totals from the events.
        for strip in state.get("strips", []):
            strip_id = strip.get("id")
            panels = strip.get("panels", [])
            for team, field in ((TEAM_ALLY, "ally_seen"), (TEAM_ENEMY, "enemy_seen")):
                seen_list = strip.get(field, [])
                if not isinstance(seen_list, list) or len(seen_list) != len(panels):
                    violations.append(f"strip {strip_id} {field} must list one counter per panel")
                    continue
                for panel_index, value in enumerate(seen_list):
                    expected = self._seen_totals.get((strip_id, team, panel_index), 0)
                    if value != expected:
                        violations.append(
                            f"strip {strip_id} {field}[{panel_index}] = {value!r} != "
                            f"running crosser total {expected} from gate events"
                        )
        # Reconcile the event replay of living enemies with the state.
        actual_living = sum(len(group["soldiers"]) for group in groups)
        if self._living_enemies is not None and living != actual_living:
            violations.append(
                f"living enemies replayed from events = {living} != state {actual_living}"
            )
        self._living_enemies = actual_living
        self._counted_group_ids = {
            group["id"] for group in groups if _is_int(group.get("id"))
        }

        seen_ids: set[int] = set()
        if len(allies) > ARMY_CAP:
            violations.append(f"ally count {len(allies)} > ARMY_CAP {ARMY_CAP}")
        for row in allies:
            self._check_soldier(row, ALLY_HP_MAX, seen_ids, violations, "ally")
        for group in groups:
            soldiers = group["soldiers"]
            if len(soldiers) > GROUP_CAP:
                violations.append(f"group {group['id']} count {len(soldiers)} > GROUP_CAP {GROUP_CAP}")
            for row in soldiers:
                self._check_soldier(row, None, seen_ids, violations, f"group {group['id']}", enemy=True,
                                    wave=state.get("wave", 0) if isinstance(state.get("wave", 0), int) else 0)
        for bullet in state["bullets"]:
            # ADR-0023: a canonical bullet row is [id, x, z, z0, owner, dmg] and gains the
            # trailing [pierce, splash, armor] only when one of them is non-zero.
            if not isinstance(bullet, list) or len(bullet) not in (6, 9):
                size = len(bullet) if isinstance(bullet, list) else type(bullet).__name__
                violations.append(f"bullet row must have 6 or 9 fields, got {size}")
            elif not all(_is_int(value) for value in bullet):
                violations.append(f"bullet row must hold integers, got {bullet!r}")
            elif len(bullet) == 9 and bullet[6] == 0 and bullet[7] == 0 and bullet[8] == 0:
                violations.append(
                    f"bullet row {bullet!r} carries zero pierce/splash/armor; "
                    "the canonical row must stay at 6 fields"
                )
        alive_enemies = sum(len(group["soldiers"]) for group in groups)
        if alive_enemies > MAX_ALIVE_ENEMIES:
            violations.append(f"alive enemies {alive_enemies} > MAX_ALIVE_ENEMIES {MAX_ALIVE_ENEMIES}")
        kills = state["kills"]
        ally_losses = state["ally_losses"]
        if kills < 0 or ally_losses < 0:
            violations.append(f"negative count: kills={kills}, ally_losses={ally_losses}")
        if kills != self._enemy_kills:
            violations.append(f"state kills={kills} != enemy kill events seen={self._enemy_kills}")
        if ally_losses != self._ally_kills:
            violations.append(f"state ally_losses={ally_losses} != ally kill events seen={self._ally_kills}")
        defeat = state["phase"] == "defeat"
        if defeat != (len(allies) == 0):
            violations.append(f"phase={state['phase']!r} but ally count={len(allies)} (defeat iff allies are 0)")
        self._check_stable_spots(state, events, allies, violations)
        self._prev_ally_ids = [
            row[0] for row in allies
            if isinstance(row, list) and len(row) == 9 and _is_int(row[0])
        ]
        self._prev_blitz = state.get("blitz") is True
        self._prev_branch = "branch" in state
        return violations

    def _check_stable_spots(self, state: dict[str, Any], events: list[dict[str, Any]],
                            allies: list[Any], violations: list[str]) -> None:
        """ADR-0023: blitz ally removals must keep columns (compact_cols semantics).

        Only runs when the step is a pure-kill removal window in a non-branch blitz game:
        no ally gate events (sub/div/mul/add reorder or append the army on their own) and no
        bounty recruits. Each ally kill tick then re-derives the new ally id order with a
        replica of ``Troops.compact_cols``; any sideways shuffle beyond a column's back-most
        donor move shows up as a mismatch.
        """
        if self._prev_ally_ids is None or not self._prev_blitz or self._prev_branch:
            return
        if state.get("blitz") is not True or "branch" in state:
            return
        if any(event.get("type") == "gate" and event.get("team") == TEAM_ALLY for event in events):
            return
        if any(event.get("type") == "bounty" for event in events):
            return
        prev_ids = self._prev_ally_ids
        cur_ids = [
            row[0] for row in allies
            if isinstance(row, list) and len(row) == 9 and _is_int(row[0])
        ]
        cur_set = set(cur_ids)
        if not cur_set.issubset(set(prev_ids)):
            return  # newcomers (gates, bounty) are outside this check's scope
        dead = {soldier_id for soldier_id in prev_ids if soldier_id not in cur_set}
        by_tick: dict[int, set[int]] = {}
        for event in events:
            if (event.get("type") == "kill" and event.get("team") == TEAM_ALLY
                    and _is_int(event.get("id"))):
                tick = event.get("tick")
                if _is_int(tick):
                    by_tick.setdefault(tick, set()).add(event["id"])
        total_kills = sum(len(ids) for ids in by_tick.values())
        killed_ids: set[int] = set().union(*by_tick.values()) if by_tick else set()
        if len(dead) != total_kills or killed_ids != dead:
            return  # membership changed by something other than these kill events
        expected = prev_ids
        for tick in sorted(by_tick):
            expected = _compact_cols_ids(expected, by_tick[tick], _cols_for(len(expected)))
        if expected != cur_ids:
            violations.append(
                "stable spots: ally order after blitz deaths is not compact_cols: "
                f"expected {expected}, got {cur_ids}"
            )

    def _check_blitz_state(self, state: dict[str, Any], violations: list[str]) -> None:
        """Validate the optional ADR-0021 canonical rows and golden claims."""
        shells = state.get("shells", [])
        if not isinstance(shells, list):
            violations.append("canonical shells must be a list")
        else:
            if len(shells) > MAX_SHELLS:
                violations.append(f"shell count {len(shells)} > MAX_SHELLS {MAX_SHELLS}")
            previous_id: int | None = None
            for row in shells:
                if not isinstance(row, list) or len(row) != 5 or not all(_is_int(value) for value in row):
                    violations.append(f"shell row must have five integer fields, got {row!r}")
                    continue
                shell_id, _x, _z, fuse, _owner = row
                if previous_id is not None and shell_id <= previous_id:
                    violations.append(f"shell ids are not strictly increasing at {shell_id}")
                if not 0 <= fuse <= SHELL_FUSE:
                    violations.append(f"shell {shell_id} fuse {fuse} outside 0..{SHELL_FUSE}")
                previous_id = shell_id
        for key, maximum in (("streak", 3), ("frenzy_ticks", FRENZY_TICKS)):
            if key in state and (not _is_int(state[key]) or not 0 <= state[key] <= maximum):
                violations.append(f"canonical {key} {state[key]!r} outside 0..{maximum}")
        for strip in state.get("strips", []):
            for panel_index, row in enumerate(strip.get("panels", [])):
                if not isinstance(row, list) or len(row) < 5 or not isinstance(row[4], dict):
                    continue
                options = row[4]
                if not options.get("golden"):
                    continue
                claimed = options.get("claimed")
                key = (strip.get("id"), panel_index)
                if not _is_int(claimed) or claimed not in (-1, 0, 1):
                    violations.append(f"golden panel {key} has invalid claimed team {claimed!r}")
                elif claimed == -1 and key in self._golden_claims:
                    violations.append(f"golden panel {key} lost its earlier claim")
                elif claimed >= 0:
                    self._claim_golden(key, claimed, violations)

    def _claim_golden(self, key: tuple[Any, Any], team: Any, violations: list[str]) -> None:
        if not _is_int(team) or team not in (TEAM_ALLY, TEAM_ENEMY):
            violations.append(f"golden panel {key} claimed by invalid team {team!r}")
            return
        previous = self._golden_claims.get(key)
        if previous is not None and previous != team:
            violations.append(f"golden panel {key} claimed by both teams {previous} and {team}")
        else:
            self._golden_claims[key] = team

    def _check_gate(self, event: dict[str, Any], violations: list[str], living: int,
                    blitz: bool = False) -> None:
        """Re-derive one per-soldier gate event without using simulation code.

        ``living`` is the number of living enemies at this event's moment, replayed
        from the events since the last state.
        """
        key = (event.get("strip"), event.get("team"), event.get("group"), event.get("panel", -1))
        for soldier_id in event.get("crossers", []):
            crossing = (event.get("strip"), soldier_id)
            if crossing in self._crossed:
                violations.append(f"soldier {soldier_id} crossed strip {event.get('strip')} twice")
            else:
                self._crossed.add(crossing)
        required = ("before", "added", "after", "cap", "crossers", "removed", "seen", "n", "op")
        missing = [field for field in required if field not in event]
        if missing:
            violations.append(f"gate {key} missing fields {missing}")
            return
        before = event["before"]
        added = event["added"]
        after = event["after"]
        cap = event["cap"]
        crossers = event["crossers"]
        removed = event["removed"]
        seen = event["seen"]
        n = event["n"]
        op = event["op"]
        expected_after = before + added - len(removed)
        if after != expected_after:
            violations.append(
                f"gate {key} after {after} != before + added - len(removed) = {expected_after}"
            )
        # seen is the running per-(strip, team, panel) crosser total before this event;
        # the counters accumulate across ticks and across enemy groups (contract "Gates").
        seen_key = (event.get("strip"), event.get("team"), event.get("panel", -1))
        expected_seen = self._seen_totals.get(seen_key, 0)
        if seen != expected_seen:
            violations.append(
                f"gate {key} seen {seen} != running total {expected_seen} "
                "(per-soldier counters accumulate across ticks and groups)"
            )
        self._seen_totals[seen_key] = expected_seen + len(crossers)
        # Within one tick the same army's panels apply in index order and chain.
        chain_key = (event.get("tick"), event.get("team"), event.get("group"))
        previous_after = self._last_after.get(chain_key)
        if previous_after is not None and before != previous_after:
            violations.append(
                f"gate {key} before {before} != previous after {previous_after} "
                "(same tick and army: panels apply in index order and chain)"
            )
        self._last_after[chain_key] = after
        # Crossers: unique, in index order (ids increase with slots, so crosser ids
        # must strictly increase), and referring to soldiers that exist.
        if len(set(crossers)) != len(crossers):
            violations.append(f"gate {key} duplicate crosser ids within one event")
        if not blitz and any(later <= earlier for earlier, later in zip(crossers, crossers[1:])):
            violations.append(
                f"gate {key} crossers {crossers} are not in index order "
                "(ids increase with slots, so crossers must strictly increase)"
            )
        # ADR-0023 stable spots: in a blitz game compact_cols reorders survivors, so ids
        # no longer increase with slots and the ordering cannot be re-derived from ids.
        for soldier_id in crossers:
            if soldier_id in self._known_ids:
                continue
            if (self._prev_next_id is not None and self._next_id is not None
                    and self._prev_next_id <= soldier_id < self._next_id):
                continue  # created during this step (clone ids appear in no event)
            violations.append(f"gate {key} crosser {soldier_id} is not a known soldier id")
        if event["team"] == TEAM_ALLY:
            if cap != ARMY_CAP:
                violations.append(f"gate {key} ally cap {cap} != ARMY_CAP {ARMY_CAP}")
        else:
            kind = self._group_kinds.get(event.get("group"))
            if _is_int(kind) and 0 <= kind < len(KIND_GROUP_CAP):
                headroom = max(0, MAX_ALIVE_ENEMIES - living)
                expected_cap = min(KIND_GROUP_CAP[kind], before + headroom)
                if cap != expected_cap:
                    violations.append(
                        f"gate {key} group cap {cap} != min(KIND_GROUP_CAP[{KIND_NAMES[kind]}]"
                        f"={KIND_GROUP_CAP[kind]}, before + max(0, {MAX_ALIVE_ENEMIES} - living"
                        f" {living})) = {expected_cap}"
                    )
            elif not before <= cap <= GROUP_CAP:
                violations.append(
                    f"gate {key} group cap {cap} outside {before}..{GROUP_CAP} "
                    "(group kind unknown from events/state: relaxed bounds)"
                )
        if not set(removed).issubset(set(crossers)):
            violations.append(f"gate {key} removed ids are not a subset of crossers")
        if not _is_int(n) or n < 1 or (op in ("mul", "div") and n < 2):
            violations.append(f"gate {key} invalid panel n {n!r} for {op!r}")
            return
        if event.get("shattered") is True:
            if added != 0 or removed:
                violations.append(f"gate {key} shattered must have added 0 and no removals")
            return
        room = max(0, cap - before)
        if op == "mul":
            expected_added = min(len(crossers) * (n - 1), room)
            if added != expected_added:
                violations.append(f"gate {key} mul added {added} != expected {expected_added}")
            if removed:
                violations.append(f"gate {key} mul removed must be empty")
        elif op == "add":
            gain = n
            if blitz and event["team"] == TEAM_ENEMY and crossers:
                # ADR-0022: the first crosser's kind determines the grunt-hp worth of
                # recruits. The group-kind fallback also covers hand-built event fixtures.
                kind = self._soldier_kinds.get(
                    crossers[0], self._group_kinds.get(event.get("group"))
                )
                if _is_int(kind) and 0 <= kind < len(KIND_HP) and kind != 0:
                    gain = n * KIND_HP[0] // KIND_HP[kind]
            expected_added = min(gain, room) if seen == 0 else 0
            if added != expected_added:
                violations.append(f"gate {key} add added {added} != expected {expected_added}")
            if removed:
                violations.append(f"gate {key} add removed must be empty")
        elif op == "sub":
            expected_removed = [soldier_id for j, soldier_id in enumerate(crossers) if seen + j < n]
            if removed != expected_removed:
                violations.append(f"gate {key} sub removed {removed} != expected {expected_removed}")
            if added != 0:
                violations.append(f"gate {key} sub added {added} != 0")
        elif op == "div":
            expected_removed = [
                soldier_id for j, soldier_id in enumerate(crossers) if (seen + j) % n != 0
            ]
            if removed != expected_removed:
                violations.append(f"gate {key} div removed {removed} != expected {expected_removed}")
            if added != 0:
                violations.append(f"gate {key} div added {added} != 0")
        else:
            violations.append(f"gate {key} unknown op {op!r}")

    @staticmethod
    def _check_soldier(row: list[Any], hp_max: int | None, seen_ids: set[int],
                       violations: list[str], where: str, enemy: bool = False, wave: int = 0) -> None:
        if not isinstance(row, list) or len(row) != 9:
            size = len(row) if isinstance(row, list) else type(row).__name__
            violations.append(f"{where} soldier row must have 9 fields, got {size}")
            return
        soldier_id, hp, kind = row[0], row[3], row[7]
        if enemy:
            if not _is_int(kind) or not 0 <= kind < len(KIND_HP):
                violations.append(f"{where} soldier {soldier_id} has invalid kind {kind!r}")
            else:
                # ADR-0020: enemy hp grows HP_GROWTH_PCT per wave after wave 1 (waves 0-1, every fixture, unscaled).
                hp_max = KIND_HP[kind] * (100 + HP_GROWTH_PCT * max(wave - 1, 0)) // 100
        elif not _is_int(kind) or kind != 0:
            violations.append(f"{where} soldier {soldier_id} has non-grunt kind {kind!r}")
        if hp_max is not None and (not _is_int(hp) or not 1 <= hp <= hp_max):
            violations.append(f"{where} soldier {soldier_id} hp {hp} out of bounds 1..{hp_max}")
        if soldier_id in seen_ids:
            violations.append(f"duplicate soldier id {soldier_id} ({where})")
        else:
            seen_ids.add(soldier_id)


def evaluate_expect(expect: dict[str, Any], state: dict[str, Any],
                    events: list[dict[str, Any]]) -> list[str]:
    """Check one step's expect block against the canonical state and this step's events."""
    failures: list[str] = []
    actual_counts: dict[str, int] = {}
    for event in events:
        event_type = event.get("type")
        if isinstance(event_type, str):
            actual_counts[event_type] = actual_counts.get(event_type, 0) + 1
    if "allies" in expect:
        actual = len(state["allies"])
        if actual != expect["allies"]:
            failures.append(f"allies {actual} != expected {expect['allies']}")
    if "group_counts" in expect:
        actual = [len(group["soldiers"]) for group in state["groups"]]
        if actual != expect["group_counts"]:
            failures.append(f"group_counts {actual} != expected {expect['group_counts']}")
    if "squad_x" in expect:
        actual = state["squad_x"]
        if actual != expect["squad_x"]:
            failures.append(f"squad_x {actual} != expected {expect['squad_x']}")
    for key in ("phase", "wave", "kills", "streak", "frenzy_ticks"):
        if key in expect:
            actual = state[key]
            if actual != expect[key]:
                failures.append(f"{key} {actual!r} != expected {expect[key]!r}")
    if "bounty" in expect:
        actual_bounty = state.get("bounty_id", -1) != -1
        if actual_bounty != expect["bounty"]:
            failures.append(f"bounty {actual_bounty!r} != expected {expect['bounty']!r}")
    for event_type, expected in expect.get("events", {}).items():
        actual = actual_counts.get(event_type, 0)
        if actual != expected:
            failures.append(f"event {event_type} count {actual} != expected {expected}")
    for check in expect.get("event_checks", []):
        selected = [
            event for event in events
            if event.get("type") == check["type"]
            and all(event.get(key) == value for key, value in check.get("where", {}).items())
        ]
        if len(selected) != check["count"]:
            failures.append(
                f"event_check {check['type']} {check.get('where', {})} count "
                f"{len(selected)} != expected {check['count']}"
            )
        for event in selected:
            for key, value in check.get("every", {}).items():
                if event.get(key) != value:
                    failures.append(
                        f"event_check {check['type']} field {key} {event.get(key)!r} != expected {value!r}"
                    )
    return failures


def _launch_config(run_dir: Path, out_dir: Path) -> LaunchConfig:
    return LaunchConfig(run_dir=run_dir, scene=BATTLE_SCENE, headless=True)


@dataclass
class ScenarioRun:
    failures: list[str]
    hashes: list[str]
    trace: list[dict[str, Any]]

    @property
    def final_hash(self) -> str | None:
        return self.hashes[-1] if self.hashes else None


def _wire(action: Action | None) -> dict[str, Any] | None:
    return None if action is None else action.to_wire()


def _cols_for(n: int) -> int:
    """Mirror of ``Formation.cols_for``: clamp(ceil_sqrt(n * 3 / 2), 1, MAX_COLS)."""
    v = n * 3 // 2
    c = 1
    while c * c < v:
        c += 1
    return min(c, MAX_COLS)


def _compact_cols_ids(ids: list[int], dead: set[int], cols: int) -> list[int]:
    """Replica of ``Troops.compact_cols`` (ADR-0023 stable spots) over an id list.

    Column ``index % cols`` closes up forward in order; columns longer than the new even
    layout give their back-most soldiers (highest old index first) to the short columns'
    tails. Returns the kept ids in the new slot order.
    """
    c = max(1, cols)
    n0 = len(ids)
    lists: list[list[int]] = [[] for _ in range(c)]
    for r in range(n0):
        if ids[r] not in dead:
            lists[r % c].append(r)
    m = n0 - len(dead)
    q, rem = m // c, m % c
    spare: list[int] = []
    for k in range(c):
        want = q + (1 if k < rem else 0)
        while len(lists[k]) > want:
            spare.append(lists[k].pop())
    spare.sort(reverse=True)  # back-most (highest old index) first
    si = 0
    for k in range(c):
        want = q + (1 if k < rem else 0)
        while len(lists[k]) < want:
            lists[k].append(spare[si])
            si += 1
    order: list[int] = [-1] * m
    for k in range(c):
        for rr, old in enumerate(lists[k]):
            order[rr * c + k] = old
    return [ids[o] for o in order]


def run_scenario(scenario: Scenario, session: GodotSession) -> ScenarioRun:
    """Reset with seed+fixture, run every step, check expects and invariants."""
    failures: list[str] = []
    trace: list[dict[str, Any]] = []
    hashes: list[str] = []
    tracker = InvariantTracker()
    session.reset(scenario.seed, scenario.fixture)
    state, state_hash = session.get_state()
    violations = tracker.check(state, [])
    trace.append({"kind": "reset", "seed": scenario.seed, "fixture": scenario.fixture,
                  "state": state, "state_hash": state_hash,
                  "violations": violations})
    hashes.append(state_hash)
    if not scenario.steps:
        # Reset-determinism scenario: a second reset with the same seed/fixture
        # must produce the identical state hash.
        session.reset(scenario.seed, scenario.fixture)
        state2, hash2 = session.get_state()
        fresh = InvariantTracker()
        violations2 = fresh.check(state2, [])
        trace.append({"kind": "reset-again", "state": state2, "state_hash": hash2,
                      "violations": violations2})
        hashes.append(hash2)
        if hash2 != state_hash:
            failures.append(f"reset determinism: hashes {state_hash[:12]} and {hash2[:12]} differ")
        failures.extend(f"reset-again invariant: {v}" for v in violations2)
        return ScenarioRun(failures=failures, hashes=hashes, trace=trace)
    for index, step in enumerate(scenario.steps):
        result = session.step(step.action, step.ticks)
        state, step_hash = session.get_state()
        step_failures = evaluate_expect(step.expect, state, result.events)
        violations = tracker.check(state, result.events)
        trace.append({"kind": "step", "step": index, "action": _wire(step.action),
                      "ticks": step.ticks, "expect": step.expect, "events": result.events,
                      "state": state, "state_hash": step_hash,
                      "expect_failures": step_failures, "violations": violations})
        hashes.append(step_hash)
        failures.extend(f"step {index} expect: {f}" for f in step_failures)
        failures.extend(f"step {index} invariant: {v}" for v in violations)
    return ScenarioRun(failures=failures, hashes=hashes, trace=trace)


def _write_trace(path: Path, trace: list[dict[str, Any]]) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for entry in trace:
            handle.write(json.dumps(entry, separators=(",", ":")) + "\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="python -m harness.battle_scenario",
        description="Run deterministic battle scenarios with invariant checks "
                    "(docs/contracts/battle.md).",
    )
    parser.add_argument("files", nargs="+", type=Path, help="scenario files (schema battle-1)")
    parser.add_argument("--repeat", type=int, default=1,
                        help="run each scenario N times in fresh sessions; the state-hash "
                             "sequences must be identical (default 1)")
    parser.add_argument("--out", type=Path, default=Path("artifacts/battle-scenarios"),
                        help="output directory for traces and run dirs (default artifacts/battle-scenarios)")
    args = parser.parse_args(argv)
    if args.repeat < 1:
        parser.error("--repeat must be >= 1")
    scenarios: list[Scenario] = []
    seen_names: dict[str, Path] = {}
    for path in args.files:
        try:
            scenario = load_scenario(path)
        except ScenarioError as exc:
            print(f"FAIL {path}: {exc}")
            return 2
        if scenario.name in seen_names:
            print(f"FAIL {path}: duplicate scenario name {scenario.name!r} "
                  f"(first seen in {seen_names[scenario.name]})")
            return 2
        seen_names[scenario.name] = Path(path)
        scenarios.append(scenario)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    hash_sequences: dict[str, list[list[str]]] = {scenario.name: [] for scenario in scenarios}
    any_failure = False
    for repeat in range(1, args.repeat + 1):
        run_dir = out_dir / "runs" / f"repeat-{repeat}"
        try:
            with launch(_launch_config(run_dir, out_dir)) as session:
                for scenario in scenarios:
                    suffix = "" if repeat == 1 else f".r{repeat}"
                    _write_trace(out_dir / f"{scenario.name}{suffix}.trace.jsonl", [])
                    run = run_scenario(scenario, session)
                    _write_trace(out_dir / f"{scenario.name}{suffix}.trace.jsonl", run.trace)
                    hash_sequences[scenario.name].append(run.hashes)
                    if run.failures:
                        print(f"FAIL {scenario.name}: {run.failures[0]}")
                        any_failure = True
                    else:
                        final = run.final_hash or ""
                        print(f"PASS {scenario.name} (repeat {repeat}/{args.repeat}, "
                              f"final hash {final[:12]})")
        except ProtocolError as exc:
            print(f"FAIL infrastructure: {exc}")
            return 3
    if args.repeat > 1:
        for name, sequences in hash_sequences.items():
            first = sequences[0]
            for repeat_index, sequence in enumerate(sequences[1:], start=2):
                if sequence != first:
                    print(f"FAIL {name}: determinism: repeat {repeat_index} state-hash "
                          f"sequence differs from repeat 1")
                    any_failure = True
                    break
    return 1 if any_failure else 0


if __name__ == "__main__":
    sys.exit(main())
