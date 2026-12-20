"""Unit tests for the battle scenario runner (harness/battle_scenario.py).

Covers the invariant checker on hand-made states/events (repeated gate, negative
count, duplicate kill id), the scenario loader (bad files rejected, CLI exit 2), and
one real Godot run of battle_gate_add (skipped when the pinned Godot is missing).
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from harness.battle_scenario import (
    InvariantTracker,
    ScenarioError,
    load_scenario,
    main,
)

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
BATTLE_SCENE = _REPO_ROOT / "game/scenes/battle.tscn"
SCENARIO_DIR = _REPO_ROOT / "examples/scenarios"
requires_godot = pytest.mark.skipif(
    not GODOT_BIN.exists() or not BATTLE_SCENE.exists(), reason="real Godot scene not ready"
)


def _ally(id_: int, hp: int = 30, slot: int = 0) -> list[Any]:
    return [id_, 5000, 0, hp, 0, slot, -1]


def _group(id_: int, soldiers: list[list[Any]]) -> dict[str, Any]:
    return {"id": id_, "x": 5000, "z": 10000, "speed": 100, "engaged": False,
            "wave": 0, "soldiers": soldiers}


def _state(**overrides: Any) -> dict[str, Any]:
    state: dict[str, Any] = {
        "schema": 3, "tick": 10, "seed": 1, "rng": 7, "phase": "running", "wave": 0,
        "wave_tick": 5, "gap_remaining": 0, "next_id": 100, "squad_x": 5000, "target_x": -1,
        "kills": 0, "ally_losses": 0,
        "allies": [_ally(1), _ally(2)],
        "groups": [], "bullets": [], "strips": [],
        "pending": [], "fixture_waves": [], "wave_group_ids": [],
    }
    state.update(overrides)
    return state


# --- Invariant checker ------------------------------------------------------------------


def test_clean_state_has_no_violations() -> None:
    assert InvariantTracker().check(_state(), []) == []
    group = _group(50, [_ally(51), _ally(52, hp=29)])
    assert InvariantTracker().check(_state(groups=[group]), []) == []


def test_repeated_gate_event_is_flagged() -> None:
    tracker = InvariantTracker()
    gate = {"type": "gate", "tick": 899, "strip": 6, "team": 0, "group": -1,
            "op": "add", "n": 12, "before": 5, "after": 17}
    assert tracker.check(_state(), [dict(gate)]) == []
    violations = tracker.check(_state(), [dict(gate)])
    assert any("repeated gate" in v for v in violations), violations
    # A different (strip, team, group) key is a new crossing, not a repeat.
    other = {"type": "gate", "tick": 900, "strip": 7, "team": 1, "group": 9,
             "op": "div", "n": 2, "before": 40, "after": 20}
    assert tracker.check(_state(), [other]) == []


def test_negative_count_is_flagged() -> None:
    violations = InvariantTracker().check(_state(kills=-1), [])
    assert any("negative count" in v for v in violations), violations
    violations = InvariantTracker().check(_state(ally_losses=-2), [])
    assert any("negative count" in v for v in violations), violations


def test_duplicate_kill_id_is_flagged() -> None:
    tracker = InvariantTracker()
    kill = {"type": "kill", "tick": 3, "id": 42, "team": 0}  # ally death: no kills-counter effect
    assert tracker.check(_state(ally_losses=1), [dict(kill)]) == []
    violations = tracker.check(_state(ally_losses=1), [dict(kill)])
    assert any("duplicate kill id" in v for v in violations), violations
    # Enemy duplicates are flagged too (the counter stays consistent at kills=1).
    tracker2 = InvariantTracker()
    enemy_kill = {"type": "kill", "tick": 3, "id": 43, "team": 1}
    assert tracker2.check(_state(kills=1), [dict(enemy_kill)]) == []
    violations = tracker2.check(_state(kills=1), [dict(enemy_kill)])
    assert any("duplicate kill id" in v for v in violations), violations


def test_kills_counter_must_match_enemy_kill_events() -> None:
    enemy_kill = {"type": "kill", "tick": 3, "id": 42, "team": 1}
    ally_kill = {"type": "kill", "tick": 4, "id": 43, "team": 0}
    # Only enemy kills add to `kills`; ally deaths go to ally_losses.
    assert InvariantTracker().check(_state(kills=1, ally_losses=1), [dict(enemy_kill), dict(ally_kill)]) == []
    violations = InvariantTracker().check(_state(kills=0), [dict(enemy_kill)])
    assert any("enemy kill events" in v for v in violations), violations
    # Events are accumulated before the counter is compared, so same-tick kills match.
    tracker = InvariantTracker()
    assert tracker.check(_state(kills=1), [dict(enemy_kill)]) == []
    assert tracker.check(_state(kills=1), []) == []


def test_defeat_iff_zero_allies() -> None:
    violations = InvariantTracker().check(_state(phase="defeat"), [])
    assert any("defeat" in v for v in violations), violations
    violations = InvariantTracker().check(_state(allies=[], phase="running"), [])
    assert any("defeat" in v for v in violations), violations
    assert InvariantTracker().check(_state(allies=[], phase="defeat"), []) == []


def test_caps_and_hp_bounds_and_unique_ids() -> None:
    allies = [_ally(i + 1) for i in range(301)]
    violations = InvariantTracker().check(_state(allies=allies), [])
    assert any("ARMY_CAP" in v for v in violations), violations
    group = _group(50, [_ally(1000 + i) for i in range(201)])
    violations = InvariantTracker().check(_state(groups=[group]), [])
    assert any("GROUP_CAP" in v for v in violations), violations
    violations = InvariantTracker().check(_state(allies=[_ally(1, hp=31)]), [])
    assert any("hp" in v for v in violations), violations
    violations = InvariantTracker().check(_state(allies=[_ally(1, hp=0)]), [])
    assert any("hp" in v for v in violations), violations
    violations = InvariantTracker().check(
        _state(allies=[_ally(1, hp=-5)]), [])
    assert any("hp" in v for v in violations), violations
    group = _group(50, [_ally(60, hp=31)])
    violations = InvariantTracker().check(_state(groups=[group]), [])
    assert any("hp" in v for v in violations), violations
    # The same id in an ally row and a group soldier row is a duplicate.
    violations = InvariantTracker().check(
        _state(allies=[_ally(7)], groups=[_group(50, [_ally(7)])]), [])
    assert any("duplicate soldier id" in v for v in violations), violations


# --- Scenario loader ----------------------------------------------------------------------


def _base() -> dict[str, Any]:
    return {"schema": "battle-1", "name": "unit", "description": "test", "seed": 1,
            "fixture": {"allies": 5}, "steps": [{"action": None, "ticks": 1}]}


def _write(tmp_path: Path, raw: Any) -> Path:
    path = tmp_path / "scenario.json"
    path.write_text(raw if isinstance(raw, str) else json.dumps(raw), encoding="utf-8")
    return path


def _mutate(changes: dict[str, Any], **step_changes: Any) -> dict[str, Any]:
    raw = _base()
    for key, value in changes.items():
        raw[key] = value
    if step_changes:
        raw["steps"] = [{**raw["steps"][0], **step_changes}]
    return raw


def _bad_files() -> list[tuple[str, Any]]:
    base = _base()
    no_name = {key: value for key, value in base.items() if key != "name"}
    return [
        ("invalid-json", "not json{"),
        ("not-an-object", "[1, 2, 3]"),
        ("wrong-schema", {**base, "schema": "poc-1"}),
        ("missing-name", no_name),
        ("unknown-top-key", {**base, "bogus": 1}),
        ("seed-bool", {**base, "seed": True}),
        ("seed-float", {**base, "seed": 1.5}),
        ("ticks-zero", _mutate({}, ticks=0)),
        ("ticks-601", _mutate({}, ticks=601)),
        ("ticks-bool", _mutate({}, ticks=True)),
        ("target-x-out-of-range", _mutate({}, action={"kind": "move", "target_x": 1.5})),
        ("bad-action-kind", _mutate({}, action={"kind": "fly"})),
        ("unknown-step-key", _mutate({}, bogus=1)),
        ("unknown-expect-key", _mutate({}, expect={"bogus": 1})),
        ("expect-allies-float", _mutate({}, expect={"allies": 1.5})),
        ("expect-phase-invalid", _mutate({}, expect={"phase": "won"})),
        ("expect-events-non-int", _mutate({}, expect={"events": {"gate": "1"}})),
        ("fixture-unknown-key", {**base, "fixture": {"allies": 5, "bogus": 1}}),
        ("fixture-allies-zero", {**base, "fixture": {"allies": 0}}),
        ("fixture-allies-over-cap", {**base, "fixture": {"allies": 301}}),
        ("strip-one-panel", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["add", 5]]}]}]}}),
        ("mul-n-one", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["mul", 1], ["add", 2]]}]}]}}),
        ("bad-op", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["bogus", 2], ["add", 2]]}]}]}}),
        ("group-speed-over-max", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "group", "count": 5, "x": 5000, "speed": 151}]}]}}),
        ("event-t-negative", {**base, "fixture": {"waves": [{"events": [
            {"t": -1, "kind": "group", "count": 5, "x": 5000, "speed": 80}]}]}}),
        ("steps-not-a-list", {**base, "steps": {}}),
    ]


@pytest.mark.parametrize("label,raw", _bad_files(), ids=[label for label, _ in _bad_files()])
def test_loader_rejects_bad_file(tmp_path: Path, label: str, raw: Any) -> None:
    with pytest.raises(ScenarioError):
        load_scenario(_write(tmp_path, raw))


def test_loader_accepts_valid_file(tmp_path: Path) -> None:
    scenario = load_scenario(_write(tmp_path, _base()))
    assert scenario.name == "unit"
    assert scenario.seed == 1
    assert scenario.steps[0].action is None
    assert scenario.steps[0].ticks == 1
    move = _mutate({}, action={"kind": "move", "target_x": 0.25},
                   expect={"allies": 5, "events": {"gate": 1}})
    scenario = load_scenario(_write(tmp_path, move))
    assert scenario.steps[0].action is not None
    assert scenario.steps[0].expect["events"] == {"gate": 1}


def test_loader_rejects_missing_file(tmp_path: Path) -> None:
    with pytest.raises(ScenarioError):
        load_scenario(tmp_path / "does-not-exist.json")


def test_cli_exits_2_on_bad_file(tmp_path: Path) -> None:
    bad = _write(tmp_path, {**_base(), "schema": "wrong"})
    code = main([str(bad), "--out", str(tmp_path / "out")])
    assert code == 2


def test_cli_exits_2_on_duplicate_names(tmp_path: Path) -> None:
    first = _write(tmp_path, _base())
    second = tmp_path / "second.json"
    second.write_text(json.dumps(_base()), encoding="utf-8")
    code = main([str(first), str(second), "--out", str(tmp_path / "out")])
    assert code == 2


# --- Real Godot run ------------------------------------------------------------------------


@requires_godot
def test_battle_gate_add_real_godot_run(tmp_path: Path) -> None:
    scenario_path = SCENARIO_DIR / "battle_gate_add.json"
    code = main([str(scenario_path), "--out", str(tmp_path)])
    assert code == 0
    records = [json.loads(line)
               for line in (tmp_path / "battle_gate_add.trace.jsonl").read_text().splitlines()]
    gates = [event for record in records for event in record.get("events", [])
             if event.get("type") == "gate"]
    assert len(gates) == 1
    assert (gates[0]["op"], gates[0]["n"], gates[0]["before"], gates[0]["after"]) == \
        ("add", 12, 5, 17)
    final_state = records[-1]["state"]
    assert len(final_state["allies"]) == 17
    assert final_state["phase"] == "running"


@requires_godot
def test_battle_restart_repeat_two_is_deterministic(tmp_path: Path) -> None:
    scenario_path = SCENARIO_DIR / "battle_restart.json"
    code = main([str(scenario_path), "--repeat", "2", "--out", str(tmp_path)])
    assert code == 0
    assert (tmp_path / "battle_restart.trace.jsonl").exists()
    assert (tmp_path / "battle_restart.r2.trace.jsonl").exists()


def test_invariant_flags_gate_math_that_breaks_the_contract() -> None:
    """Orchestrator: a negative or otherwise wrong gate result is flagged from the event alone."""
    from harness.battle_scenario import InvariantTracker

    checker = InvariantTracker()
    state = _state(allies=[], phase="defeat")
    bad = {"type": "gate", "strip": 7, "team": 0, "group": -1, "op": "sub", "n": 10, "before": 5, "after": -5}
    assert any("contract says 0" in v for v in checker.check(state, [bad]))
    good = dict(bad, strip=8, after=0)
    assert not any("contract says" in v for v in InvariantTracker().check(state, [good]))


def test_invariant_flags_alive_enemies_above_the_cap() -> None:
    """ADR-0013: more than MAX_ALIVE_ENEMIES living enemies is a violation."""
    from harness.battle_scenario import InvariantTracker
    from harness.protocol import MAX_ALIVE_ENEMIES

    soldiers = [[1000 + i, 5000, 9000, 30, 0, i, -1] for i in range(MAX_ALIVE_ENEMIES // 3 + 1)]
    groups = [{"id": 900 + g, "x": 5000, "z": 9000, "speed": 100, "engaged": False, "wave": 0,
               "soldiers": [[r[0] + 10000 * g] + r[1:] for r in soldiers]} for g in range(3)]
    violations = InvariantTracker().check(_state(groups=groups), [])
    assert any("MAX_ALIVE_ENEMIES" in v for v in violations), violations


def test_invariant_reconciles_ally_losses_with_ally_kill_events() -> None:
    from harness.battle_scenario import InvariantTracker

    tracker = InvariantTracker()
    assert not any("ally_losses" in v for v in tracker.check(_state(ally_losses=0), []))
    violations = tracker.check(_state(ally_losses=1), [])
    assert any("ally_losses=1 != ally kill events seen=0" in v for v in violations), violations
