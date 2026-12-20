"""Declarative scenario runner for the Milestone 0 POC (docs/contracts/poc.md).

Scenario files (JSON, ``schema_version`` ``"poc-1"``) describe a seed, an optional
fixture, a sequence of exact-tick steps driven through the real game via the
native protocol-v1 adapter, and the expectations each step must meet:

- ``expect.obs``               player-visible observation fields (floats within 1e-4)
- ``expect.state``             canonical state keys (exact equality)
- ``expect.events_count``      exact per-type event counts over the step's events
- ``expect.hash_equals_step``  an earlier step index whose state_hash must match
- ``invariants``               cross-step checks, see ``KNOWN_INVARIANTS``

Every run writes ``trace.jsonl`` (one record per step: action, ticks, observation,
events, state, state_hash) and ``result.json`` (outcome, failures with step index,
expected vs actual). ``--repeat N`` reruns each scenario in fresh sessions and
requires identical state_hash sequences, else the outcome is ``nondeterministic``.

Exit codes: 0 all passed; 1 assertion failed or nondeterministic; 2
infrastructure (launch/protocol/missing capability); 3 fixture invalid (nothing
launched).

Usage::

  uv run --project harness python -m harness.scenario \\
      examples/scenarios/poc_collect.json [more files...] \\
      [--out artifacts/scenarios/<run>] [--repeat N] [--rendered --screenshots]

One fresh Godot session is launched per scenario per repeat; sessions are never
shared between scenarios, so each run starts from a clean process.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Sequence

from harness.adapters.godot_native import GodotSession, LaunchConfig, launch
from harness.protocol import (
    POC_SCENE,
    MAX_STEP_TICKS,
    Capabilities,
    MoveAction,
    Observation,
    ProtocolError,
    ReleaseAction,
)

SCHEMA_VERSION = "poc-1"
FLOAT_TOLERANCE = 1e-4
WIDTH = 10000
HEIGHT = 10000

KNOWN_REQUIREMENTS = frozenset({"state", "exact_step", "reset", "touch", "pixels"})
KNOWN_INVARIANTS = frozenset({"nonnegative_counts", "score_monotonic", "tick_advances_exactly"})
KNOWN_EVENT_TYPES = frozenset({"spawn", "collect", "miss", "run_over"})
CANONICAL_STATE_KEYS = frozenset(
    {
        "schema", "tick", "seed", "rng", "player_x", "target_x", "coll_active",
        "coll_x", "coll_y", "score", "misses", "spawned", "resolved",
        "gap_remaining", "over",
    }
)
CANONICAL_STATE_BOOL_KEYS = frozenset({"coll_active", "over"})
OBS_FIELDS = frozenset(
    {"tick", "viewport", "player_x", "collectible", "score", "misses", "remaining", "over"}
)
OBS_INT_FIELDS = frozenset({"tick", "score", "misses", "remaining"})
TOP_LEVEL_KEYS = frozenset(
    {"schema_version", "name", "description", "seed", "fixture", "requires",
     "steps", "invariants", "timeout_ticks"}
)
STEP_KEYS = frozenset({"action", "ticks", "expect", "reset"})
EXPECT_KEYS = frozenset({"obs", "state", "events_count", "hash_equals_step"})
FIXTURE_KEYS = frozenset({"player_x", "spawn_xs"})
FIXTURE_MAX_SPAWNS = 100  # mirrors game/dev/harness_server.gd


class FixtureInvalidError(Exception):
    """A scenario file does not conform to schema poc-1; nothing may be launched."""


@dataclass(frozen=True)
class ScenarioStep:
    index: int
    kind: str  # "step" (action + ticks) or "reset" (models the Restart button)
    action: MoveAction | ReleaseAction | None
    ticks: int | None
    reset_seed: int | None
    reset_fixture: dict[str, Any] | None
    expect: dict[str, Any]
    hash_equals_step: int | None


@dataclass(frozen=True)
class Scenario:
    source: str
    name: str
    description: str
    seed: int
    fixture: dict[str, Any] | None
    requires: tuple[str, ...]
    steps: tuple[ScenarioStep, ...]
    invariants: tuple[str, ...]
    timeout_ticks: int

# ---------------------------------------------------------------------------
# Schema validation (fully before anything launches)
# ---------------------------------------------------------------------------


def _fail(where: str, message: str) -> FixtureInvalidError:
    return FixtureInvalidError(f"{where}: {message}")


def _unknown_keys(obj: dict[str, Any], allowed: frozenset[str], where: str) -> None:
    unknown = sorted(set(obj) - allowed)
    if unknown:
        raise _fail(where, f"unknown key(s) {unknown}; allowed keys are {sorted(allowed)}")


def _require_int(
    value: Any, where: str, *, minimum: int | None = None, maximum: int | None = None
) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise _fail(where, f"expected an integer, got {value!r}")
    if minimum is not None and value < minimum:
        raise _fail(where, f"value {value} is below the minimum {minimum}")
    if maximum is not None and value > maximum:
        raise _fail(where, f"value {value} is above the maximum {maximum}")
    return value


def _require_number_01(value: Any, where: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise _fail(where, f"expected a number, got {value!r}")
    if not 0.0 <= float(value) <= 1.0:
        raise _fail(where, f"value {value!r} is outside [0, 1]")
    return float(value)


def _parse_fixture(raw: Any, where: str) -> dict[str, Any]:
    if not isinstance(raw, dict):
        raise _fail(where, f"fixture must be an object, got {raw!r}")
    _unknown_keys(raw, FIXTURE_KEYS, where)
    fixture: dict[str, Any] = {}
    if "player_x" in raw:
        fixture["player_x"] = _require_int(
            raw["player_x"], f"{where}.player_x", minimum=0, maximum=WIDTH
        )
    if "spawn_xs" in raw:
        spawn_xs = raw["spawn_xs"]
        if not isinstance(spawn_xs, list):
            raise _fail(f"{where}.spawn_xs", f"expected an array, got {spawn_xs!r}")
        if len(spawn_xs) > FIXTURE_MAX_SPAWNS:
            raise _fail(
                f"{where}.spawn_xs",
                f"cannot contain more than {FIXTURE_MAX_SPAWNS} items",
            )
        fixture["spawn_xs"] = [
            _require_int(item, f"{where}.spawn_xs[{i}]", minimum=0, maximum=WIDTH)
            for i, item in enumerate(spawn_xs)
        ]
    return fixture


def _parse_action(raw: Any, where: str) -> MoveAction | ReleaseAction | None:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise _fail(where, f"action must be null or an object, got {raw!r}")
    kind = raw.get("kind")
    if kind == "move":
        _unknown_keys(raw, frozenset({"kind", "target_x"}), where)
        if "target_x" not in raw:
            raise _fail(where, "move action requires target_x")
        return MoveAction(target_x=_require_number_01(raw["target_x"], f"{where}.target_x"))
    if kind == "release":
        _unknown_keys(raw, frozenset({"kind"}), where)
        return ReleaseAction()
    raise _fail(where, f"action kind must be 'move' or 'release', got {kind!r}")


def _parse_expect_obs(raw: Any, where: str) -> dict[str, Any]:
    if not isinstance(raw, dict):
        raise _fail(where, f"expect.obs must be an object, got {raw!r}")
    _unknown_keys(raw, OBS_FIELDS, f"{where} (allowed observation fields: {sorted(OBS_FIELDS)})")
    out: dict[str, Any] = {}
    for field_name, expected in raw.items():
        field_where = f"{where}.{field_name}"
        if field_name in OBS_INT_FIELDS:
            out[field_name] = _require_int(expected, field_where, minimum=0)
        elif field_name == "over":
            if not isinstance(expected, bool):
                raise _fail(field_where, f"expected a bool, got {expected!r}")
            out[field_name] = expected
        elif field_name == "player_x":
            out[field_name] = _require_number_01(expected, field_where)
        elif field_name == "collectible":
            if expected is None:
                out[field_name] = None
            else:
                if not isinstance(expected, dict):
                    raise _fail(field_where, f"expected null or an object, got {expected!r}")
                _unknown_keys(expected, frozenset({"x", "y"}), field_where)
                if "x" not in expected or "y" not in expected:
                    raise _fail(field_where, "collectible requires both x and y")
                out[field_name] = {
                    "x": _require_number_01(expected["x"], f"{field_where}.x"),
                    "y": _require_number_01(expected["y"], f"{field_where}.y"),
                }
        elif field_name == "viewport":
            if (
                not isinstance(expected, list)
                or len(expected) != 2
                or any(
                    isinstance(v, bool) or not isinstance(v, int) or v < 0 for v in expected
                )
            ):
                raise _fail(field_where, f"expected [width, height] nonnegative integers, got {expected!r}")
            out[field_name] = list(expected)
    return out


def _parse_expect_state(raw: Any, where: str) -> dict[str, Any]:
    if not isinstance(raw, dict):
        raise _fail(where, f"expect.state must be an object, got {raw!r}")
    _unknown_keys(raw, CANONICAL_STATE_KEYS, f"{where} (canonical state keys are {sorted(CANONICAL_STATE_KEYS)})")
    out: dict[str, Any] = {}
    for key, expected in raw.items():
        key_where = f"{where}.{key}"
        if key in CANONICAL_STATE_BOOL_KEYS:
            if not isinstance(expected, bool):
                raise _fail(key_where, f"expected a bool, got {expected!r}")
            out[key] = expected
        else:
            out[key] = _require_int(expected, key_where)
    return out


def _parse_events_count(raw: Any, where: str) -> dict[str, int]:
    if not isinstance(raw, dict):
        raise _fail(where, f"expect.events_count must be an object, got {raw!r}")
    _unknown_keys(raw, KNOWN_EVENT_TYPES, f"{where} (event types are {sorted(KNOWN_EVENT_TYPES)})")
    return {
        event_type: _require_int(count, f"{where}.{event_type}", minimum=0)
        for event_type, count in raw.items()
    }


def _parse_expect(raw: Any, index: int, source: str) -> dict[str, Any]:
    where = f"{source}: steps[{index}].expect"
    if not isinstance(raw, dict):
        raise _fail(where, f"expect must be an object, got {raw!r}")
    _unknown_keys(raw, EXPECT_KEYS, where)
    out: dict[str, Any] = {}
    if "obs" in raw:
        out["obs"] = _parse_expect_obs(raw["obs"], f"{where}.obs")
    if "state" in raw:
        out["state"] = _parse_expect_state(raw["state"], f"{where}.state")
    if "events_count" in raw:
        out["events_count"] = _parse_events_count(raw["events_count"], f"{where}.events_count")
    if "hash_equals_step" in raw:
        target = _require_int(raw["hash_equals_step"], f"{where}.hash_equals_step", minimum=0)
        if target >= index:
            raise _fail(
                f"{where}.hash_equals_step",
                f"must reference an earlier step, got {target} (this is step {index})",
            )
        out["hash_equals_step"] = target
    return out


def _parse_step(raw: Any, index: int, source: str) -> ScenarioStep:
    where = f"{source}: steps[{index}]"
    if not isinstance(raw, dict):
        raise _fail(where, f"step must be an object, got {raw!r}")
    _unknown_keys(raw, STEP_KEYS, where)
    expect = _parse_expect(raw["expect"], index, source) if "expect" in raw else {}
    hash_equals_step = expect.get("hash_equals_step")
    if "reset" in raw:
        if "action" in raw or "ticks" in raw:
            raise _fail(where, "a reset step must not carry action or ticks")
        reset = raw["reset"]
        if not isinstance(reset, dict):
            raise _fail(f"{where}.reset", f"expected an object, got {reset!r}")
        _unknown_keys(reset, frozenset({"seed", "fixture"}), f"{where}.reset")
        if "seed" not in reset:
            raise _fail(f"{where}.reset", "reset step requires a seed")
        reset_seed = _require_int(reset["seed"], f"{where}.reset.seed", minimum=0)
        reset_fixture = (
            _parse_fixture(reset["fixture"], f"{where}.reset.fixture")
            if "fixture" in reset
            else None
        )
        return ScenarioStep(
            index=index, kind="reset", action=None, ticks=None,
            reset_seed=reset_seed, reset_fixture=reset_fixture,
            expect=expect, hash_equals_step=hash_equals_step,
        )
    if "action" not in raw:
        raise _fail(where, "step requires an action (or null) and ticks")
    if "ticks" not in raw:
        raise _fail(where, "step requires ticks (a reset step uses 'reset' instead)")
    action = _parse_action(raw["action"], f"{where}.action")
    ticks = _require_int(
        raw["ticks"], f"{where}.ticks", minimum=1, maximum=MAX_STEP_TICKS
    )
    return ScenarioStep(
        index=index, kind="step", action=action, ticks=ticks,
        reset_seed=None, reset_fixture=None, expect=expect,
        hash_equals_step=hash_equals_step,
    )


def _parse_name_list(raw: Any, where: str) -> list[str]:
    if not isinstance(raw, list):
        raise _fail(where, f"expected an array, got {raw!r}")
    values: list[str] = []
    for i, item in enumerate(raw):
        if not isinstance(item, str):
            raise _fail(f"{where}[{i}]", f"expected a string, got {item!r}")
        values.append(item)
    return values


def parse_scenario(raw: Any, source: str = "<memory>") -> Scenario:
    """Validate one parsed scenario file fully; raise FixtureInvalidError on any problem."""
    if not isinstance(raw, dict):
        raise _fail(source, f"scenario must be a JSON object, got {type(raw).__name__}")
    _unknown_keys(raw, TOP_LEVEL_KEYS, source)
    if raw.get("schema_version") != SCHEMA_VERSION:
        raise _fail(
            source,
            f"schema_version must be {SCHEMA_VERSION!r}, got {raw.get('schema_version')!r}",
        )
    name = raw.get("name")
    if not isinstance(name, str) or not name.strip():
        raise _fail(f"{source}: name", f"expected a non-empty string, got {name!r}")
    description = raw.get("description", "")
    if not isinstance(description, str):
        raise _fail(f"{source}: description", f"expected a string, got {description!r}")
    seed = _require_int(raw.get("seed"), f"{source}: seed", minimum=0)
    fixture = _parse_fixture(raw["fixture"], f"{source}: fixture") if "fixture" in raw else None
    requires_values = _parse_name_list(raw["requires"], f"{source}: requires") if "requires" in raw else []
    for requirement in requires_values:
        if requirement not in KNOWN_REQUIREMENTS:
            raise _fail(
                f"{source}: requires",
                f"unknown requirement {requirement!r}; known: {sorted(KNOWN_REQUIREMENTS)}",
            )
    raw_steps = raw.get("steps")
    if not isinstance(raw_steps, list) or not raw_steps:
        raise _fail(f"{source}: steps", "steps must be a non-empty array")
    steps = tuple(
        _parse_step(raw_step, index, source) for index, raw_step in enumerate(raw_steps)
    )
    invariants_values = (
        _parse_name_list(raw["invariants"], f"{source}: invariants") if "invariants" in raw else []
    )
    for invariant in invariants_values:
        if invariant not in KNOWN_INVARIANTS:
            raise _fail(
                f"{source}: invariants",
                f"unknown invariant {invariant!r}; known: {sorted(KNOWN_INVARIANTS)}",
            )
    total_ticks = sum(step.ticks or 0 for step in steps)
    timeout_ticks = (
        _require_int(raw["timeout_ticks"], f"{source}: timeout_ticks", minimum=1)
        if "timeout_ticks" in raw
        else total_ticks
    )
    if total_ticks > timeout_ticks:
        raise _fail(
            f"{source}: timeout_ticks",
            f"total step ticks {total_ticks} exceed timeout_ticks {timeout_ticks}",
        )
    if any(step.kind == "reset" for step in steps) and "reset" not in requires_values:
        raise _fail(
            f"{source}: requires",
            "a scenario with reset steps must declare the 'reset' requirement",
        )
    return Scenario(
        source=source, name=name, description=description, seed=seed, fixture=fixture,
        requires=tuple(requires_values), steps=steps, invariants=tuple(invariants_values),
        timeout_ticks=timeout_ticks,
    )


def load_scenario_file(path: str | Path) -> Scenario:
    """Read and fully validate one scenario file. Never touches the game."""
    path = Path(path)
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise FixtureInvalidError(f"{path}: cannot read file: {exc}") from exc
    try:
        raw = json.loads(text)
    except json.JSONDecodeError as exc:
        raise FixtureInvalidError(f"{path}: invalid JSON: {exc}") from exc
    return parse_scenario(raw, str(path))


# ---------------------------------------------------------------------------
# Value comparison
# ---------------------------------------------------------------------------


def value_matches(actual: Any, expected: Any, tolerance: float = FLOAT_TOLERANCE) -> bool:
    """Equality with float tolerance. Bools match only bools; ints compare exactly."""
    if isinstance(expected, bool):
        return isinstance(actual, bool) and actual == expected
    if isinstance(actual, bool):
        return False
    if expected is None:
        return actual is None
    if isinstance(expected, (int, float)):
        if not isinstance(actual, (int, float)):
            return False
        if isinstance(expected, float):
            return abs(float(actual) - expected) <= tolerance
        return actual == expected
    return actual == expected


def _obs_field(obs: Observation, name: str) -> Any:
    if name == "collectible":
        if obs.collectible is None:
            return None
        return {"x": obs.collectible.x, "y": obs.collectible.y}
    if name == "viewport":
        return list(obs.viewport)
    return getattr(obs, name)


def _obs_field_matches(actual: Any, expected: Any) -> bool:
    if isinstance(expected, dict):  # collectible
        if not isinstance(actual, dict):
            return False
        return value_matches(actual.get("x"), expected["x"]) and value_matches(
            actual.get("y"), expected["y"]
        )
    if expected is None:
        return actual is None
    if isinstance(expected, list):  # viewport
        return (
            isinstance(actual, list)
            and len(actual) == len(expected)
            and all(a == e for a, e in zip(actual, expected))
        )
    return value_matches(actual, expected)


# ---------------------------------------------------------------------------
# Running one scenario
# ---------------------------------------------------------------------------


@dataclass
class ScenarioResult:
    name: str
    source: str
    outcome: str  # passed | assertion_failed | nondeterministic | infrastructure_error
    failures: list[dict[str, Any]]
    steps: int
    final_hash: str | None
    engine: str
    repeats: list[dict[str, Any]]

    def to_dict(self) -> dict[str, Any]:
        return {
            "name": self.name,
            "source": self.source,
            "outcome": self.outcome,
            "failures": self.failures,
            "steps": self.steps,
            "final_hash": self.final_hash,
            "engine": self.engine,
            "repeats": self.repeats,
        }


@dataclass
class _RunOnce:
    failures: list[dict[str, Any]]
    trace: list[dict[str, Any]]
    hashes: list[str]
    final_hash: str | None


def _check_capabilities(scenario: Scenario, caps: Capabilities) -> None:
    for requirement in scenario.requires:
        if not getattr(caps, requirement):
            raise ProtocolError(
                "unsupported",
                f"scenario {scenario.name!r} requires capability {requirement!r} "
                "but the engine reports it unavailable",
            )
    if any(step.kind == "reset" for step in scenario.steps) and not caps.reset:
        raise ProtocolError(
            "unsupported",
            f"scenario {scenario.name!r} has reset steps but the engine lacks 'reset'",
        )


def _obs_dict(obs: Observation) -> dict[str, Any]:
    return {
        "tick": obs.tick,
        "viewport": list(obs.viewport),
        "player_x": obs.player_x,
        "collectible": None
        if obs.collectible is None
        else {"x": obs.collectible.x, "y": obs.collectible.y},
        "score": obs.score,
        "misses": obs.misses,
        "remaining": obs.remaining,
        "over": obs.over,
    }


def _evaluate_expects(
    step: ScenarioStep,
    index: int,
    obs: Observation,
    state: dict[str, Any],
    events: list[dict[str, Any]],
    state_hash: str,
    earlier_hashes: Sequence[str],
) -> list[dict[str, Any]]:
    failures: list[dict[str, Any]] = []
    for field_name, expected in step.expect.get("obs", {}).items():
        actual = _obs_field(obs, field_name)
        if not _obs_field_matches(actual, expected):
            failures.append(
                {"step": index, "check": "obs", "field": field_name,
                 "expected": expected, "actual": actual}
            )
    for field_name, expected in step.expect.get("state", {}).items():
        actual = state.get(field_name, "<missing>")
        if not value_matches(actual, expected, tolerance=0.0):
            failures.append(
                {"step": index, "check": "state", "field": field_name,
                 "expected": expected, "actual": actual}
            )
    counts: dict[str, int] = {}
    for event in events:
        event_type = event.get("type")
        if isinstance(event_type, str):
            counts[event_type] = counts.get(event_type, 0) + 1
    for event_type, expected in step.expect.get("events_count", {}).items():
        actual = counts.get(event_type, 0)
        if actual != expected:
            failures.append(
                {"step": index, "check": "events_count", "field": event_type,
                 "expected": expected, "actual": actual}
            )
    if "hash_equals_step" in step.expect:
        target = step.expect["hash_equals_step"]
        expected_hash = earlier_hashes[target]
        if state_hash != expected_hash:
            failures.append(
                {"step": index, "check": "hash_equals_step", "equals_step": target,
                 "expected": expected_hash, "actual": state_hash}
            )
    return failures


def _check_invariants(
    invariants: Sequence[str],
    step: ScenarioStep,
    index: int,
    previous: Observation,
    obs: Observation,
) -> list[dict[str, Any]]:
    failures: list[dict[str, Any]] = []
    for invariant in invariants:
        if invariant == "nonnegative_counts":
            if obs.score < 0 or obs.misses < 0 or obs.remaining < 0:
                failures.append(
                    {"step": index, "check": "invariant", "invariant": invariant,
                     "actual": {"score": obs.score, "misses": obs.misses,
                                "remaining": obs.remaining}}
                )
        elif invariant == "score_monotonic":
            if obs.score < previous.score:
                failures.append(
                    {"step": index, "check": "invariant", "invariant": invariant,
                     "previous": previous.score, "actual": obs.score}
                )
        elif invariant == "tick_advances_exactly":
            expected_tick = 0 if step.kind == "reset" else previous.tick + (step.ticks or 0)
            if obs.tick != expected_tick:
                failures.append(
                    {"step": index, "check": "invariant", "invariant": invariant,
                     "expected": expected_tick, "actual": obs.tick}
                )
    return failures


def _run_once(
    scenario: Scenario, session: GodotSession, rep_dir: Path, screenshots: bool
) -> _RunOnce:
    _check_capabilities(scenario, session.capabilities)
    shots_dir = rep_dir / "screenshots" if screenshots else None
    if shots_dir is not None:
        shots_dir.mkdir(parents=True, exist_ok=True)
    failures: list[dict[str, Any]] = []
    trace: list[dict[str, Any]] = []
    hashes: list[str] = []
    obs = session.reset(scenario.seed, scenario.fixture)
    state, state_hash = session.get_state()
    trace.append(
        {"kind": "initial_reset", "seed": scenario.seed, "fixture": scenario.fixture,
         "observation": _obs_dict(obs), "state": state, "state_hash": state_hash}
    )
    if shots_dir is not None:
        session.screenshot(shots_dir / "initial-reset.png")
    previous = obs
    for index, step in enumerate(scenario.steps):
        events: list[dict[str, Any]] = []
        if step.kind == "reset":
            assert step.reset_seed is not None
            obs = session.reset(step.reset_seed, step.reset_fixture)
            state, step_hash = session.get_state()
            record: dict[str, Any] = {
                "kind": "reset", "step": index, "seed": step.reset_seed,
                "fixture": step.reset_fixture, "observation": _obs_dict(obs),
                "state": state, "state_hash": step_hash,
            }
        else:
            result = session.step(step.action, step.ticks)  # type: ignore[arg-type]
            state, _ = session.get_state()
            obs = result.observation
            events = result.events
            step_hash = result.state_hash
            record = {
                "kind": "step", "step": index,
                "action": None if step.action is None else step.action.to_wire(),
                "ticks": step.ticks, "observation": _obs_dict(obs), "events": events,
                "state": state, "state_hash": step_hash,
            }
        failures.extend(
            _evaluate_expects(step, index, obs, state, events, step_hash, hashes)
        )
        failures.extend(_check_invariants(scenario.invariants, step, index, previous, obs))
        trace.append(record)
        hashes.append(step_hash)
        if shots_dir is not None:
            session.screenshot(shots_dir / f"step-{index:03d}.png")
        previous = obs
    return _RunOnce(
        failures=failures, trace=trace, hashes=hashes,
        final_hash=hashes[-1] if hashes else None,
    )


def _hash_sequences_deterministic(sequences: Sequence[Sequence[str]]) -> bool:
    if len(sequences) <= 1:
        return True
    first = list(sequences[0])
    for sequence in sequences[1:]:
        if list(sequence) != first:
            return False
    return True


def _first_difference(sequences: Sequence[Sequence[str]]) -> dict[str, Any] | None:
    first = list(sequences[0])
    for repeat_index, sequence in enumerate(sequences[1:], start=1):
        other = list(sequence)
        for position in range(max(len(first), len(other))):
            left = first[position] if position < len(first) else None
            right = other[position] if position < len(other) else None
            if left != right:
                return {"repeat": repeat_index, "step": position,
                        "repeat-0": left, f"repeat-{repeat_index}": right}
    return None


def _launch_config(run_dir: Path, rendered: bool) -> LaunchConfig:
    config = LaunchConfig(run_dir=run_dir, scene=POC_SCENE, headless=not rendered)
    if rendered and not os.environ.get("DISPLAY"):
        # No display here: wrap the pinned Godot in xvfb-run (see project rules).
        config = LaunchConfig(
            run_dir=run_dir, scene=POC_SCENE, headless=False, godot_bin=_render_wrapper(run_dir, config.godot_bin)
        )
    return config


def _render_wrapper(out_dir: Path, real_godot: Path) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    wrapper = out_dir / "godot-xvfb.sh"
    wrapper.write_text(
        "#!/bin/sh\n"
        "exec xvfb-run -a -s '-screen 0 1280x1024x24' "
        + shlex.quote(str(real_godot)) + ' "$@"\n',
        encoding="utf-8",
    )
    wrapper.chmod(0o755)
    return wrapper


def run_scenario(
    scenario: Scenario,
    out_dir: Path | str,
    *,
    rendered: bool = False,
    screenshots: bool = False,
    repeat: int = 1,
) -> ScenarioResult:
    """Run one scenario ``repeat`` times in fresh sessions; write trace + result files."""
    out_dir = Path(out_dir).resolve()  # absolute: the game validates screenshot paths
    out_dir.mkdir(parents=True, exist_ok=True)
    if repeat < 1:
        raise ValueError(f"repeat must be >= 1: {repeat!r}")
    repeats_meta: list[dict[str, Any]] = []
    failures: list[dict[str, Any]] = []
    hash_sequences: list[list[str]] = []
    engine = ""
    final_hash: str | None = None
    infra_error: str | None = None
    for repeat_index in range(repeat):
        rep_dir = out_dir / f"repeat-{repeat_index}"
        rep_dir.mkdir(parents=True, exist_ok=True)
        try:
            session = launch(_launch_config(rep_dir, rendered))
        except ProtocolError as exc:
            infra_error = f"repeat {repeat_index}: launch failed: {exc}"
            break
        try:
            engine = session.engine
            run = _run_once(scenario, session, rep_dir, screenshots)
        except ProtocolError as exc:
            infra_error = f"repeat {repeat_index}: {exc}"
            run = None
        finally:
            session.close()
        if infra_error is not None or run is None:
            break
        trace_text = "".join(
            json.dumps(record, separators=(",", ":")) + "\n" for record in run.trace
        )
        (rep_dir / "trace.jsonl").write_text(trace_text, encoding="utf-8")
        hash_sequences.append(run.hashes)
        final_hash = run.final_hash
        failures.extend(run.failures)
        repeats_meta.append(
            {"repeat": repeat_index, "final_hash": run.final_hash, "hashes": run.hashes,
             "trace": f"repeat-{repeat_index}/trace.jsonl"}
        )
    if infra_error is not None:
        outcome = "infrastructure_error"
        failures.append({"check": "infrastructure", "message": infra_error})
    else:
        has_assertion_failures = bool(failures)
        nondeterministic = not _hash_sequences_deterministic(hash_sequences)
        if nondeterministic:
            difference = _first_difference(hash_sequences)
            failures.append({"check": "determinism", "message": "state_hash sequences differ",
                             "detail": difference})
        if has_assertion_failures:
            outcome = "assertion_failed"
        elif nondeterministic:
            outcome = "nondeterministic"
        else:
            outcome = "passed"
    result = ScenarioResult(
        name=scenario.name, source=scenario.source, outcome=outcome, failures=failures,
        steps=len(scenario.steps), final_hash=final_hash, engine=engine,
        repeats=repeats_meta,
    )
    (out_dir / "result.json").write_text(
        json.dumps(result.to_dict(), indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    return result


EXIT_CODES = {
    "passed": 0,
    "assertion_failed": 1,
    "nondeterministic": 1,
    "infrastructure_error": 2,
    "fixture_invalid": 3,
}


def exit_code_for(outcomes: Sequence[str]) -> int:
    """Map scenario outcomes to one process exit code; the most severe wins."""
    return max((EXIT_CODES.get(outcome, 2) for outcome in outcomes), default=0)


def _safe_dir_name(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "_", name) or "scenario"


def _format_line(result: ScenarioResult) -> str:
    label = {"passed": "PASS", "assertion_failed": "FAIL",
             "nondeterministic": "FAIL"}.get(result.outcome, "ERROR")
    digest = (result.final_hash or "-")[:12]
    return f"{label} {result.name} ({result.steps} steps, final hash {digest})"


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m harness.scenario",
        description="Run declarative poc-1 scenarios against the real game with exact ticks.",
    )
    parser.add_argument("files", nargs="+", help="scenario JSON files (schema_version poc-1)")
    parser.add_argument(
        "--out", default=None,
        help="output directory (default: artifacts/scenarios/<UTC timestamp>)",
    )
    parser.add_argument(
        "--repeat", type=int, default=1,
        help="run each scenario N times in fresh sessions; state_hash sequences must match",
    )
    parser.add_argument(
        "--rendered", action="store_true",
        help="launch a rendered Godot (wrapped in xvfb-run when no DISPLAY is set)",
    )
    parser.add_argument(
        "--screenshots", action="store_true",
        help="save a PNG after each step (requires --rendered)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = _parser()
    args = parser.parse_args(argv)
    if args.repeat < 1:
        parser.error("--repeat must be >= 1")
    if args.screenshots and not args.rendered:
        parser.error("--screenshots requires --rendered")
    out_root = (
        Path(args.out)
        if args.out
        else Path("artifacts/scenarios") / time.strftime("%Y%m%d-%H%M%S")
    )
    scenarios: list[Scenario] = []
    invalid: list[tuple[str, str]] = []
    for path_text in args.files:
        try:
            scenarios.append(load_scenario_file(path_text))
        except FixtureInvalidError as exc:
            invalid.append((path_text, str(exc)))
    for path_text, message in invalid:
        print(f"ERROR {path_text} (fixture_invalid: {message})")
    exit_code = 3 if invalid else 0
    for scenario in scenarios:
        result = run_scenario(
            scenario, out_root / _safe_dir_name(scenario.name),
            rendered=args.rendered, screenshots=args.screenshots, repeat=args.repeat,
        )
        print(_format_line(result))
        for failure in result.failures:
            print(f"  FAIL {json.dumps(failure, sort_keys=True)}")
        exit_code = max(exit_code, EXIT_CODES[result.outcome])
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
