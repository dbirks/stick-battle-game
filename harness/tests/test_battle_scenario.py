"""Unit tests for the battle scenario runner (harness/battle_scenario.py).

Covers the invariant checker on hand-made schema-4 states/events (per-soldier gates,
negative count, duplicate kill id), the scenario loader (bad files rejected, CLI exit 2),
and one real Godot run of battle_gate_add (skipped when the pinned Godot is missing).
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from harness.battle_scenario import (
    InvariantTracker,
    ScenarioError,
    evaluate_expect,
    load_scenario,
    main,
)
from harness.battle_text import gate_criteria
from harness.protocol import ARMY_CAP, BattleObservation, GatePanelObs, StripObs

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
BATTLE_SCENE = _REPO_ROOT / "game/scenes/battle.tscn"
SCENARIO_DIR = _REPO_ROOT / "examples/scenarios"
requires_godot = pytest.mark.skipif(
    not GODOT_BIN.exists() or not BATTLE_SCENE.exists(), reason="real Godot scene not ready"
)


def _ally(id_: int, hp: int = 30, slot: int = 0, kind: int = 0, gate: int = 0) -> list[Any]:
    return [id_, 5000, 0, hp, 0, slot, -1, kind, gate]


def _enemy(id_: int, hp: int = 30, slot: int = 0, kind: int = 0) -> list[Any]:
    return _ally(id_, hp, slot, kind, 2147483647)


def _group(id_: int, soldiers: list[list[Any]], kind: int = 0) -> dict[str, Any]:
    return {"id": id_, "x": 5000, "z": 10000, "speed": 100, "engaged": False,
            "wave": 0, "kind": kind, "soldiers": soldiers}


def _gate(**changes: Any) -> dict[str, Any]:
    event: dict[str, Any] = {
        "type": "gate", "tick": 10, "strip": 6, "team": 0, "group": -1, "panel": 0,
        "op": "mul", "n": 2, "seen": 0, "crossers": [1, 2], "added": 2,
        "removed": [], "before": 2, "after": 4, "cap": ARMY_CAP,
    }
    event.update(changes)
    return event


def _loss(id_: int, tick: int = 10, team: int = 0) -> dict[str, Any]:
    return {"type": "gate_loss", "tick": tick, "id": id_, "team": team}


def _state(**overrides: Any) -> dict[str, Any]:
    state: dict[str, Any] = {
        "schema": 4, "tick": 10, "seed": 1, "rng": 7, "phase": "running", "wave": 0,
        "wave_tick": 5, "gap_remaining": 0, "next_id": 100, "squad_x": 5000, "target_x": -1,
        "kills": 0, "ally_losses": 0, "weapon": 0, "weapon_ticks": 0,
        "allies": [_ally(1), _ally(2)],
        "groups": [], "bullets": [], "strips": [], "pickups": [],
        "pending": [], "fixture_waves": [], "wave_group_ids": [],
    }
    state.update(overrides)
    return state


# --- Invariant checker ------------------------------------------------------------------


def test_clean_state_has_no_violations() -> None:
    assert InvariantTracker().check(_state(bullets=[[500, 5000, 100, 100, 1, 10]]), []) == []
    group = _group(50, [_enemy(51), _enemy(52, hp=29)])
    assert InvariantTracker().check(_state(groups=[group]), []) == []


def test_gate_events_may_repeat_for_disjoint_crossers() -> None:
    tracker = InvariantTracker()
    first = _gate()
    assert tracker.check(_state(), [first]) == []
    # Multiple ticks/panels for one army are normal with per-soldier gates.
    second = _gate(tick=11, panel=1, crossers=[3, 4], before=4, after=6)
    state = _state(allies=[_ally(1), _ally(2), _ally(3), _ally(4)])
    assert tracker.check(state, [second]) == []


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
    allies = [_ally(i + 1) for i in range(ARMY_CAP + 1)]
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


# --- Per-soldier gate events --------------------------------------------------------------


def test_mul_gate_re_derives_added_with_cap_room() -> None:
    # 998 + min(2 crossers * (3 - 1), 1000 - 998) = 1000.
    event = _gate(before=998, crossers=[1, 2], n=3, added=2, after=1000)
    assert InvariantTracker().check(_state(), [event]) == []
    bad = _gate(before=998, crossers=[1, 2], n=3, added=1, after=999)
    violations = InvariantTracker().check(_state(), [bad])
    assert any("mul added" in v for v in violations), violations


def test_add_gate_first_crossing_and_later_crossing() -> None:
    # First crossing (seen 0): add 12 applies once; the later crossing (seen 2, the
    # running crosser total) adds nothing.
    state = _state(allies=[_ally(1), _ally(2), _ally(3)])
    tracker = InvariantTracker()
    first = _gate(op="add", n=12, before=5, crossers=[1, 2], added=12, after=17)
    assert tracker.check(state, [first]) == []
    later = _gate(tick=11, op="add", n=12, seen=2, before=17, crossers=[3], added=0, after=17)
    assert tracker.check(state, [later]) == []
    bad = _gate(tick=11, op="add", n=12, seen=2, before=17, crossers=[3], added=2, after=19)
    violations = InvariantTracker().check(state, [bad])
    assert any("add added" in v for v in violations), violations


def test_add_gate_cannot_remove_crossers() -> None:
    event = _gate(op="add", n=2, before=5, crossers=[1, 2], added=2,
                  removed=[1], after=6)
    violations = InvariantTracker().check(_state(), [event, _loss(1)])
    assert any("add removed" in v for v in violations), violations


def _sub_stream() -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """A valid ally stream: one crosser at tick 9, then seen=1 removes the first two of four."""
    prior = _gate(tick=9, op="mul", n=2, seen=0, crossers=[1], added=1, before=3, after=4)
    main = _gate(op="sub", n=3, seen=1, crossers=[2, 3, 4, 5], added=0,
                 removed=[2, 3], before=10, after=8)
    state = _state(allies=[_ally(i) for i in range(1, 7)])
    return [prior, main, _loss(2), _loss(3)], state


def test_sub_gate_uses_seen_and_crosser_index() -> None:
    # The tick-9 crosser makes seen 1 for (strip, team, panel); seen=1, n=3 then
    # removes crosser indices 0 and 1 of the tick-10 event: ids 2 and 3.
    events, state = _sub_stream()
    assert InvariantTracker().check(state, events) == []
    bad = dict(events[1], removed=[3], after=9)
    violations = InvariantTracker().check(state, [events[0], bad, _loss(3)])
    assert any("sub removed" in v for v in violations), violations


def _div_stream() -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """A valid ally stream ending in a div whose seen makes it remove ids 2, 4 and 6."""
    prior = _gate(tick=9, op="mul", n=2, seen=0, crossers=[1], added=1, before=3, after=4)
    main = _gate(op="div", n=2, seen=1, crossers=[2, 3, 4, 5, 6], added=0,
                 removed=[2, 4, 6], before=10, after=7)
    state = _state(allies=[_ally(i) for i in range(1, 8)])
    return [prior, main, _loss(2), _loss(4), _loss(6)], state


def test_div_gate_uses_seen_and_crosser_index() -> None:
    # seen=1, n=2 removes the (seen+j) odd crossers of the tick-10 event: ids 2, 4, 6.
    events, state = _div_stream()
    assert InvariantTracker().check(state, events) == []
    bad = dict(events[1], removed=[2, 4], after=8)
    violations = InvariantTracker().check(state, [events[0], bad, _loss(2), _loss(4)])
    assert any("div removed" in v for v in violations), violations


def test_gate_removed_ids_must_be_crossers() -> None:
    event = _gate(removed=[99], after=3)
    violations = InvariantTracker().check(_state(), [event, _loss(99)])
    assert any("subset of crossers" in v for v in violations), violations


def test_gate_caps_are_team_specific() -> None:
    bad_ally = _gate(cap=ARMY_CAP - 1)
    violations = InvariantTracker().check(_state(), [bad_ally])
    assert any("ally cap" in v for v in violations), violations
    # Group 50 never appears in a state, so its kind is unknown: the relaxed bounds
    # before <= cap <= GROUP_CAP apply.
    good_group = _gate(team=1, group=50, cap=10)
    assert InvariantTracker().check(_state(), [good_group]) == []
    for cap in (1, 201):
        bad_group = _gate(team=1, group=50, cap=cap, added=0 if cap == 1 else 2,
                          after=2 if cap == 1 else 4)
        violations = InvariantTracker().check(_state(), [bad_group])
        assert any("group cap" in v for v in violations), violations


# --- Cross-step gate state (review-fix-oracle) ------------------------------------------


def test_seen_counter_must_accumulate_across_ticks() -> None:
    """A sim that resets seen per tick repeats seen 0 instead of the running total."""
    tracker = InvariantTracker()
    first = _gate(op="mul", n=2, crossers=[1, 2], added=2, before=2, after=4)
    state_a = _state(allies=[_ally(1), _ally(2)])
    assert tracker.check(state_a, [first]) == []
    second_ok = _gate(tick=11, op="mul", n=2, seen=2, crossers=[3, 4], added=2,
                      before=4, after=6)
    state_b = _state(allies=[_ally(i) for i in range(1, 5)])
    assert tracker.check(state_b, [second_ok]) == []
    bad = _gate(tick=11, op="mul", n=2, seen=0, crossers=[3, 4], added=2,
                before=4, after=6)
    violations = tracker.check(state_b, [bad])
    assert any("running total" in v for v in violations), violations


def test_enemy_seen_is_shared_across_groups() -> None:
    """A sim that keeps seen per group repeats seen 0 for the second group."""
    state_a = _state(groups=[_group(50, [_enemy(101)]), _group(51, [_enemy(201)])])
    first = _gate(team=1, group=50, strip=6, op="mul", n=2, seen=0,
                  crossers=[101], added=1, before=1, after=2, cap=200)
    state_b = _state(groups=[_group(50, [_enemy(101), _enemy(999)]),
                             _group(51, [_enemy(201)])])
    second_ok = _gate(tick=11, team=1, group=51, strip=6, op="mul", n=2, seen=1,
                      crossers=[201], added=1, before=1, after=2, cap=200)
    state_c = _state(groups=[_group(50, [_enemy(101), _enemy(999)]),
                             _group(51, [_enemy(201), _enemy(998)])])
    tracker = InvariantTracker()
    assert tracker.check(state_a, []) == []
    assert tracker.check(state_b, [first]) == []
    assert tracker.check(state_c, [second_ok]) == []
    per_group = _gate(tick=11, team=1, group=51, strip=6, op="mul", n=2, seen=0,
                      crossers=[201], added=1, before=1, after=2, cap=200)
    violations = tracker.check(state_c, [per_group])
    assert any("running total" in v for v in violations), violations


def test_enemy_cap_is_re_derived_from_kind_and_alive_room() -> None:
    # A brute group (kind 1): KIND_GROUP_CAP[1] = 48, and with 1 living enemy the
    # headroom never binds, so cap must be exactly 48.
    state_a = _state(groups=[_group(50, [_enemy(101)], kind=1)])
    assert InvariantTracker().check(state_a, []) == []
    good = _gate(team=1, group=50, strip=6, op="mul", n=2, seen=0,
                 crossers=[101], added=1, before=1, after=2, cap=48)
    state_b = _state(groups=[_group(50, [_enemy(101), _enemy(999)], kind=1)])
    assert InvariantTracker().check(state_b, [good]) == []
    bad = _gate(team=1, group=50, strip=6, op="mul", n=2, seen=0,
                crossers=[101], added=1, before=1, after=2, cap=47)
    violations = InvariantTracker().check(state_b, [bad])
    assert any("group cap" in v for v in violations), violations


def test_enemy_cap_uses_alive_headroom() -> None:
    # 600 living enemies leave no headroom: cap == before == 200, nothing may be added.
    ids = iter(range(1000, 1600))
    groups = [_group(gid, [_enemy(next(ids)) for _ in range(200)]) for gid in (900, 901, 902)]
    state = _state(groups=groups)
    assert InvariantTracker().check(state, []) == []
    good = _gate(team=1, group=902, strip=6, op="mul", n=2, seen=0,
                 crossers=[1400], added=0, before=200, after=200, cap=200)
    assert InvariantTracker().check(state, [good]) == []
    bad = _gate(team=1, group=902, strip=6, op="mul", n=2, seen=0,
                crossers=[1400], added=0, before=200, after=200, cap=150)
    violations = InvariantTracker().check(state, [bad])
    assert any("group cap" in v for v in violations), violations


def test_gate_events_of_one_tick_chain_before_to_after() -> None:
    state = _state(allies=[_ally(i) for i in range(1, 5)])
    first = _gate(op="mul", n=2, crossers=[1, 2], added=2, before=2, after=4)
    ok = _gate(panel=1, op="mul", n=2, seen=0, crossers=[3, 4], added=2, before=4, after=6)
    assert InvariantTracker().check(state, [first, ok]) == []
    broken = _gate(panel=1, op="mul", n=2, seen=0, crossers=[3, 4], added=2,
                   before=5, after=7)
    violations = InvariantTracker().check(state, [first, broken])
    assert any("previous after" in v for v in violations), violations


def test_stray_gate_loss_is_flagged() -> None:
    violations = InvariantTracker().check(_state(), [_loss(1)])
    assert any("stray gate_loss" in v for v in violations), violations
    # A removal with its loss is fine.
    event = _gate(op="sub", n=1, crossers=[1, 2], added=0, removed=[1], before=2, after=1)
    assert InvariantTracker().check(_state(), [event, _loss(1)]) == []


def test_crossers_must_be_unique_ordered_and_known() -> None:
    state = _state(allies=[_ally(1), _ally(2)])
    dup = _gate(crossers=[1, 1], added=1)
    violations = InvariantTracker().check(state, [dup])
    assert any("duplicate crosser" in v for v in violations), violations
    unordered = _gate(crossers=[2, 1], added=2)
    violations = InvariantTracker().check(state, [unordered])
    assert any("index order" in v for v in violations), violations
    unknown = _gate(crossers=[77], added=1)
    violations = InvariantTracker().check(state, [unknown])
    assert any("not a known soldier id" in v for v in violations), violations


def test_strip_state_counters_must_match_event_totals() -> None:
    strip = {"id": 6, "z": 1000, "wave": 0, "ally_crossed": True,
             "ally_seen": [2, 0], "enemy_seen": [0, 0],
             "panels": [[0, 5000, "mul", 2], [5000, 10000, "add", 3]]}
    event = _gate(op="mul", n=2, crossers=[1, 2], added=2, before=2, after=4)
    state = _state(allies=[_ally(1), _ally(2)], strips=[strip])
    assert InvariantTracker().check(state, [event]) == []
    wrong = dict(strip, ally_seen=[3, 0])
    violations = InvariantTracker().check(
        _state(allies=[_ally(1), _ally(2)], strips=[wrong]), [event])
    assert any("running crosser total" in v for v in violations), violations


def test_living_enemy_replay_must_match_state() -> None:
    # The gate event claims added=1 but the state shows no clone: the replay diverges.
    state_a = _state(groups=[_group(50, [_enemy(101)])])
    tracker = InvariantTracker()
    assert tracker.check(state_a, []) == []
    event = _gate(team=1, group=50, strip=6, op="mul", n=2, seen=0,
                  crossers=[101], added=1, before=1, after=2, cap=200)
    state_b = _state(groups=[_group(50, [_enemy(101)])])
    violations = tracker.check(state_b, [event])
    assert any("living enemies replayed" in v for v in violations), violations


def test_soldier_cannot_cross_same_strip_twice_across_steps() -> None:
    tracker = InvariantTracker()
    state = _state(allies=[_ally(1), _ally(2), _ally(3)])
    assert tracker.check(state, [_gate()]) == []
    second = _gate(tick=11, panel=1, crossers=[1, 3], before=4, after=6)
    violations = tracker.check(state, [second])
    assert any("crossed strip 6 twice" in v for v in violations), violations
    # The same soldier may cross a different strip.
    other_strip = InvariantTracker()
    assert other_strip.check(state, [_gate()]) == []
    assert other_strip.check(state, [_gate(strip=7, crossers=[1, 3], before=4, after=6)]) == []


def test_gate_loss_must_match_same_tick_team_and_be_unique() -> None:
    event = _gate(op="sub", n=1, crossers=[1, 2], added=0, removed=[1], before=2, after=1)
    assert InvariantTracker().check(_state(), [event, _loss(1)]) == []
    for losses in ([], [_loss(1, tick=11)], [_loss(1, team=1)], [_loss(1), _loss(1)]):
        violations = InvariantTracker().check(_state(), [event, *losses])
        assert any("gate_loss" in v for v in violations), (losses, violations)


def test_schema4_rows_and_kind_hp_bounds() -> None:
    group = _group(50, [_enemy(51, hp=300, kind=1)], kind=1)
    assert InvariantTracker().check(_state(groups=[group]), []) == []
    bad_hp = _group(50, [_enemy(51, hp=301, kind=1)], kind=1)
    assert any("hp" in v for v in InvariantTracker().check(_state(groups=[bad_hp]), []))
    bad_row = _state(allies=[[1, 5000, 0, 30, 0, 0, -1]])
    assert any("9 fields" in v for v in InvariantTracker().check(bad_row, []))
    bad_bullet = _state(bullets=[[500, 5000, 100, 100, 1]])
    assert any("6 or 9 fields" in v for v in InvariantTracker().check(bad_bullet, []))
    # ADR-0023 kinds: SHIELD 90 and BOMBER 50 base hp bound their soldiers.
    shield = _group(50, [_enemy(51, hp=90, kind=5)], kind=5)
    assert InvariantTracker().check(_state(groups=[shield]), []) == []
    over = _group(50, [_enemy(51, hp=91, kind=5)], kind=5)
    assert any("hp" in v for v in InvariantTracker().check(_state(groups=[over]), []))
    bomber = _group(50, [_enemy(51, hp=50, kind=6)], kind=6)
    assert InvariantTracker().check(_state(groups=[bomber]), []) == []


def test_bullet_rows_carry_optional_adr0023_columns() -> None:
    # ADR-0023: laser/rocket/heavy bullets gain the trailing [pierce, splash, armor],
    # and the canonical row only grows when one of them is non-zero.
    laser = [500, 5000, 100, 100, 1, 12, 3, 0, 100]
    assert InvariantTracker().check(_state(bullets=[laser]), []) == []
    rocket = [501, 5000, 100, 100, 1, 35, 0, 20, 100]
    assert InvariantTracker().check(_state(bullets=[rocket]), []) == []
    zero_extras = [502, 5000, 100, 100, 1, 10, 0, 0, 0]
    violations = InvariantTracker().check(_state(bullets=[zero_extras]), [])
    assert any("must stay at 6 fields" in v for v in violations), violations
    seven = _state(bullets=[[500, 5000, 100, 100, 1, 10, 3]])
    assert any("6 or 9 fields" in v for v in InvariantTracker().check(seven, []))


def test_blitz_crossers_need_not_increase_with_ids() -> None:
    # ADR-0023 stable spots: compact_cols reorders blitz survivors, so crosser ids no
    # longer increase with slots; only uniqueness still holds. Plain games keep the order.
    state = _state(allies=[_ally(1), _ally(2)], blitz=True)
    event = _gate(crossers=[2, 1], added=2)
    assert InvariantTracker().check(state, [event]) == []
    plain = _state(allies=[_ally(1), _ally(2)])
    violations = InvariantTracker().check(plain, [_gate(crossers=[2, 1], added=2)])
    assert any("index order" in v for v in violations), violations


def test_stable_spots_check_flags_a_sideways_shuffle() -> None:
    # Six allies stand in 3 columns; killing id 1 (column 0) closes that column up and
    # the back-most soldier of the long column (id 6) fills its tail: compact_cols order
    # [4, 2, 3, 6, 5]. Any other survivor order is a shuffle the player should not see.
    tracker = InvariantTracker()
    first = _state(allies=[_ally(i) for i in range(1, 7)], blitz=True)
    assert tracker.check(first, []) == []
    kill = {"type": "kill", "tick": 11, "id": 1, "team": 0}
    good = _state(allies=[_ally(i) for i in (4, 2, 3, 6, 5)], blitz=True, ally_losses=1)
    assert tracker.check(good, [kill]) == []
    broken_tracker = InvariantTracker()
    broken_tracker.check(first, [])
    shuffled = _state(allies=[_ally(i) for i in (2, 4, 5, 3, 6)], blitz=True, ally_losses=1)
    violations = broken_tracker.check(shuffled, [kill])
    assert any("stable spots" in v for v in violations), violations


def test_stable_spots_check_ignores_plain_games_and_gate_steps() -> None:
    # Plain games keep compact (order preserved); the check only guards blitz removals.
    tracker = InvariantTracker()
    first = _state(allies=[_ally(i) for i in range(1, 7)])
    assert tracker.check(first, []) == []
    kill = {"type": "kill", "tick": 11, "id": 1, "team": 0}
    compact = _state(allies=[_ally(i) for i in (2, 3, 4, 5, 6)], ally_losses=1)
    assert tracker.check(compact, [kill]) == []
    # A blitz step that also has an ally gate event is outside the check's scope.
    blitz_tracker = InvariantTracker()
    assert blitz_tracker.check(_state(allies=[_ally(i) for i in range(1, 7)], blitz=True), []) == []
    gate = _gate(op="sub", n=1, crossers=[1], added=0, removed=[1], before=6, after=5)
    after = _state(allies=[_ally(i) for i in range(2, 7)], blitz=True,
                   ally_losses=0, kills=0)
    assert blitz_tracker.check(after, [gate, _loss(1)]) == []


def test_evaluate_expect_checks_squad_x() -> None:
    state = _state(squad_x=1950)
    assert evaluate_expect({"squad_x": 1950}, state, []) == []
    assert evaluate_expect({"squad_x": 2925}, state, []) == [
        "squad_x 1950 != expected 2925"
    ]


def test_gate_preview_uses_v2_cap_and_preserves_format() -> None:
    strip = StripObs(id=1, z=0.5, ally_crossed=False, panels=(
        GatePanelObs(x0=0.0, x1=0.5, op="mul", n=2),
        GatePanelObs(x0=0.5, x1=1.0, op="div", n=2),
    ))
    obs = BattleObservation(
        tick=0, viewport=(540, 960), phase="running", wave=0, kills=0, ally_losses=0,
        over=False, ally_count=601, ally_x=0.5, ally_half_width=0.1, groups=(), strips=(strip,),
    )
    # 601 * 2 is capped at 1000; division keeps ceil(601 / 2) = 301 first crossers.
    assert gate_criteria(obs, strip) == {
        "left": "x2: our 601 soldiers would become 1000",
        "right": "/2: our 601 soldiers would become 301",
    }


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
        ("fixture-allies-over-cap", {**base, "fixture": {"allies": ARMY_CAP + 1}}),
        ("strip-one-panel", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["add", 5]]}]}]}}),
        ("mul-n-one", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["mul", 1], ["add", 2]]}]}]}}),
        ("bad-op", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "strip", "panels": [["bogus", 2], ["add", 2]]}]}]}}),
        ("group-speed-over-max", {**base, "fixture": {"waves": [{"events": [
            {"t": 0, "kind": "group", "count": 5, "x": 5000, "speed": 321}]}]}}),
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


def test_loader_accepts_v2_group_and_pickup_events(tmp_path: Path) -> None:
    raw = _base()
    raw["fixture"]["waves"] = [{"events": [
        {"t": 0, "kind": "group", "count": 2, "x": 5000, "speed": 100, "enemy": "brute"},
        {"t": 1, "kind": "pickup", "x": 5000, "weapon": "rapid"},
    ]}]
    scenario = load_scenario(_write(tmp_path, raw))
    events = scenario.fixture["waves"][0]["events"]
    assert events[0]["enemy"] == "brute"
    assert events[1] == {"t": 1, "kind": "pickup", "x": 5000, "weapon": "rapid"}


def test_loader_accepts_v7_kinds_weapons_and_squad_x(tmp_path: Path) -> None:
    # ADR-0023: shield/bomber fixture groups, laser/rocket pickups and the squad_x expect.
    raw = _base()
    raw["fixture"]["waves"] = [{"events": [
        {"t": 0, "kind": "group", "count": 4, "x": 5000, "speed": 100, "enemy": "shield"},
        {"t": 0, "kind": "group", "count": 2, "x": 5000, "speed": 100, "enemy": "bomber"},
        {"t": 1, "kind": "pickup", "x": 5000, "weapon": "laser"},
        {"t": 2, "kind": "pickup", "x": 6000, "weapon": "rocket"},
    ]}]
    raw["steps"] = [{"action": None, "ticks": 10, "expect": {"squad_x": 5000}}]
    scenario = load_scenario(_write(tmp_path, raw))
    assert scenario.steps[0].expect["squad_x"] == 5000
    bad = _base()
    bad["steps"] = [{"action": None, "ticks": 10, "expect": {"squad_x": 1.5}}]
    with pytest.raises(ScenarioError):
        load_scenario(_write(tmp_path, bad))
    over_cap = _base()
    over_cap["fixture"]["waves"] = [{"events": [
        {"t": 0, "kind": "group", "count": 7, "x": 5000, "speed": 100, "enemy": "bomber"},
    ]}]
    with pytest.raises(ScenarioError):
        load_scenario(_write(tmp_path, over_cap))


def test_loader_accepts_blitz_options(tmp_path: Path) -> None:
    raw = _base()
    raw["fixture"] = {"blitz": True, "forks": True, "march_speed": 120, "allies": 5, "waves": [{"events": [
        {"t": 0, "kind": "group", "count": 4, "x": 5000, "speed": 320, "enemy": "gunner"},
        {"t": 0, "kind": "strip", "slide": [1000, 200], "panels": [
            {"op": "mul", "n": 3, "alt": ["div", 2], "flip": 50, "flip_offset": 10},
            {"op": "add", "n": 2, "golden": True},
        ]},
    ]}]}
    scenario = load_scenario(_write(tmp_path, raw))
    events = scenario.fixture["waves"][0]["events"]
    assert scenario.fixture["blitz"] is True
    assert scenario.fixture["forks"] is True
    assert scenario.fixture["march_speed"] == 120
    assert events[0]["enemy"] == "gunner"
    assert events[1]["slide"] == [1000, 200]
    assert events[1]["panels"][0]["alt"] == ["div", 2]
    assert events[1]["panels"][1]["golden"] is True


def test_loader_rejects_bad_blitz_options(tmp_path: Path) -> None:
    fixtures = [
        {"blitz": 1},
        {"forks": 1},
        {"waves": [{"events": [{"t": 0, "kind": "strip", "slide": [2001, 200],
                                "panels": [["add", 1], ["add", 1]]}]}]},
        {"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [
            {"op": "mul", "n": 3, "flip": 50}, ["add", 1]]}]}]},
        {"waves": [{"events": [{"t": 0, "kind": "group", "count": 5, "x": 5000,
                                "speed": 320, "enemy": "gunner"}]}]},
    ]
    for fixture in fixtures:
        raw = _base()
        raw["fixture"] = fixture
        with pytest.raises(ScenarioError):
            load_scenario(_write(tmp_path, raw))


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
    # v2 per-soldier gates: the front row's 3 crossers trigger add 12 once (5 -> 17); the
    # 2 back-row crossers arrive later with seen 3 and add nothing.
    assert len(gates) == 2
    assert [(g["op"], g["n"], g["seen"], len(g["crossers"]), g["added"], g["before"], g["after"])
            for g in gates] == [("add", 12, 0, 3, 12, 5, 17), ("add", 12, 3, 2, 0, 17, 17)]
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
    checker = InvariantTracker()
    bad = _gate(after=5)
    assert any("after" in v for v in checker.check(_state(), [bad]))
    good = _gate(strip=7)
    assert InvariantTracker().check(_state(), [good]) == []


def test_invariant_flags_alive_enemies_above_the_cap() -> None:
    """ADR-0013: more than MAX_ALIVE_ENEMIES living enemies is a violation."""
    from harness.battle_scenario import InvariantTracker
    from harness.protocol import MAX_ALIVE_ENEMIES

    soldiers = [_enemy(1000 + i) for i in range(MAX_ALIVE_ENEMIES // 3 + 1)]
    groups = [_group(900 + g, [[r[0] + 10000 * g] + r[1:] for r in soldiers]) for g in range(3)]
    violations = InvariantTracker().check(_state(groups=groups), [])
    assert any("MAX_ALIVE_ENEMIES" in v for v in violations), violations


def test_invariant_reconciles_ally_losses_with_ally_kill_events() -> None:
    from harness.battle_scenario import InvariantTracker

    tracker = InvariantTracker()
    assert not any("ally_losses" in v for v in tracker.check(_state(ally_losses=0), []))
    violations = tracker.check(_state(ally_losses=1), [])
    assert any("ally_losses=1 != ally kill events seen=0" in v for v in violations), violations


def test_blitz_shell_rows_and_events() -> None:
    group = _group(50, [_enemy(51, hp=240, kind=4)], kind=4)
    state = _state(groups=[group], shells=[[7, 5000, 22000, 30, 51]],
                   blitz=True, streak=3, frenzy_ticks=240)
    events = [
        {"type": "shell_aim", "id": 7},
        {"type": "shell_launch", "id": 7},
        {"type": "shell_burst", "id": 7, "hits": 0},
    ]
    assert InvariantTracker().check(state, events) == []
    bad = _state(shells=[[7, 5000, 0, 31, 51], [6, 5000, 0, 0, 51]],
                 streak=4, frenzy_ticks=241)
    violations = InvariantTracker().check(bad, [
        {"type": "shell_launch", "id": 99},
        {"type": "shell_burst", "id": 99, "hits": -1},
    ])
    assert any("strictly increasing" in v for v in violations)
    assert any("fuse" in v for v in violations)
    assert any("streak" in v for v in violations)
    assert any("frenzy_ticks" in v for v in violations)
    assert any("not aimed earlier" in v for v in violations)
    assert any("non-negative" in v for v in violations)


def test_shattered_golden_gate_and_single_claim() -> None:
    strip = {"id": 6, "z": 1000, "wave": 0, "ally_crossed": True,
             "ally_seen": [2, 0], "enemy_seen": [0, 0],
             "panels": [[0, 5000, "mul", 3, {"golden": True, "claimed": 1}],
                        [5000, 10000, "add", 1]]}
    event = _gate(op="none", n=3, added=0, before=2, after=2, shattered=True)
    assert InvariantTracker().check(_state(strips=[strip]), [event]) == []
    claimed = dict(strip)
    claimed["panels"] = [[0, 5000, "mul", 3, {"golden": True, "claimed": 0}],
                         [5000, 10000, "add", 1]]
    claim = {"type": "gate_claim", "strip": 6, "panel": 0, "team": 1}
    violations = InvariantTracker().check(_state(strips=[claimed]), [claim])
    assert any("both teams" in v for v in violations), violations


def test_frenzy_requires_streak_reset() -> None:
    event = {"type": "frenzy", "ticks": 240}
    violations = InvariantTracker().check(
        _state(blitz=True, streak=1, frenzy_ticks=239), [event])
    assert any("streak reset" in v for v in violations), violations
    assert InvariantTracker().check(
        _state(blitz=True, streak=0, frenzy_ticks=239), [event]) == []


def test_blitz_big_enemy_add_gate_uses_grunt_hp_and_allows_zero() -> None:
    event = _gate(team=1, group=50, strip=6, op="add", n=17, seen=0,
                  crossers=[101], added=1, before=1, after=2, cap=48)
    soldiers = [_enemy(101, hp=300, kind=1), _enemy(999, hp=300, kind=1)]
    state = _state(groups=[_group(50, soldiers, kind=1)], blitz=True)
    assert InvariantTracker().check(state, [event]) == []
    plain_violations = InvariantTracker().check(_state(groups=[_group(50, soldiers, kind=1)]), [event])
    assert any("add added" in violation for violation in plain_violations)

    zero = _gate(team=1, group=51, strip=6, op="add", n=1, seen=0,
                 crossers=[201], added=0, before=1, after=1, cap=4)
    boss_state = _state(groups=[_group(51, [_enemy(201, hp=3000, kind=3)], kind=3)], blitz=True)
    assert InvariantTracker().check(boss_state, [zero]) == []


def test_merge_replays_host_growth_without_group_destroyed() -> None:
    host = _group(50, [_enemy(101)], kind=0)
    merged = _group(50, [_enemy(101 + i) for i in range(5)], kind=0)
    event = {"type": "merge", "tick": 10, "into": 50, "from": 51, "count": 4}
    # The joiner was not previously seen, so its four soldiers are added to living.
    tracker = InvariantTracker()
    assert tracker.check(_state(groups=[host]), []) == []
    assert tracker.check(_state(groups=[merged]), [event]) == []
    # If the joiner was already counted, the merge must not add its count twice.
    joiner = _group(51, [_enemy(201 + i) for i in range(4)], kind=0)
    initial = _state(groups=[host, joiner])
    final = _state(groups=[_group(50, [_enemy(101)] + [_enemy(201 + i) for i in range(4)], kind=0)])
    tracker = InvariantTracker()
    assert tracker.check(initial, []) == []
    assert tracker.check(final, [event]) == []


def test_clash_kill_events_need_no_hit_event_and_bounty_adds_allies() -> None:
    enemy = _group(50, [_enemy(101)], kind=0)
    tracker = InvariantTracker()
    assert tracker.check(_state(groups=[enemy], blitz=True), []) == []
    kill = {"type": "kill", "tick": 10, "id": 101, "team": 1}
    assert tracker.check(_state(groups=[], blitz=True, kills=1), [kill]) == []

    tracker = InvariantTracker()
    initial = _state()
    assert tracker.check(initial, []) == []
    recruits = [_ally(i + 1) for i in range(5)]
    assert tracker.check(_state(allies=recruits), [{"type": "bounty", "tick": 10, "allies": 3}]) == []


def test_event_checks_match_fields() -> None:
    from harness.battle_scenario import evaluate_expect
    expect = {"event_checks": [{"type": "gate", "where": {"team": 0},
                                "count": 1, "every": {"op": "mul", "n": 3}}]}
    assert evaluate_expect(expect, _state(), [_gate(n=3)]) == []
    assert evaluate_expect(expect, _state(), [_gate(op="div")])
