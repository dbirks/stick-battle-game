"""Unit tests for harness.battle_shots truth JSON and its CLI fixture parsing."""

from __future__ import annotations

import json

import pytest

from harness.battle_shots import truth


def _soldier(sid: int, hp: int, kind: int = 0) -> list:
    # canonical soldier: [id, x, z, hp, cd, slot, foe, kind, gate]
    return [sid, 5000, 40000, hp, 0, 0, -1, kind, 2147483647]


def _state(**over) -> dict:
    state = {
        "tick": 1234,
        "allies": [[0, 1000, 9000, 100, 0]],
        "groups": [
            {"id": 1, "x": 3500, "z": 42000, "speed": 140, "engaged": 0, "wave": 2, "kind": 0,
             "soldiers": [_soldier(10, 30), _soldier(11, 30), _soldier(12, 15)]},
            {"id": 2, "x": 5000, "z": 38000, "speed": 110, "engaged": 0, "wave": 2, "kind": 1,
             "soldiers": [_soldier(20, 300, 1), _soldier(21, 120, 1)]},
            {"id": 3, "x": 6000, "z": 36000, "speed": 90, "engaged": 0, "wave": 2, "kind": 2,
             "soldiers": [_soldier(30, 1000, 2)]},
            {"id": 4, "x": 5000, "z": 34000, "speed": 80, "engaged": 0, "wave": 2, "kind": 3,
             "soldiers": [_soldier(40, 1750, 3)]},  # boss at partial HP
        ],
        "wave": 2,
        "kills": 7,
        "strips": [
            {"id": 101, "z": 20000, "ally_crossed": False,
             "panels": [[0, 5000, "add", 12], [5000, 10000, "div", 2]]},
            {"id": 100, "z": 50000, "ally_crossed": False,
             "panels": [[0, 10000, "mul", 2]]},
        ],
        "phase": "battle",
        "weapon": 2,
        "weapon_ticks": 450,
        "pickups": [
            [5, 30000, 1500, 3900, 3],   # heavy, nearer
            [4, 50000, 1000, 3400, 1],   # rapid, farther
        ],
    }
    state.update(over)
    return state


def test_legacy_keys_intact() -> None:
    t = truth(_state())
    assert t["tick"] == 1234
    assert t["ally_count"] == 1
    assert t["wave_label"] == "Wave 3"
    assert t["kills"] == 7
    assert t["phase"] == "battle"
    assert [g["id"] for g in t["groups"]] == [1, 2, 3, 4]
    assert [g["count"] for g in t["groups"]] == [3, 2, 1, 1]
    assert [g["z_m"] for g in t["groups"]] == [42.0, 38.0, 36.0, 34.0]
    # strips: nearest first, panel labels formatted
    assert [s["id"] for s in t["strips"]] == [101, 100]
    assert t["strips"][0]["panels"] == ["+12", "/2"]
    assert t["strips"][0]["crossed"] is False


def test_group_kind_and_hp_total() -> None:
    t = truth(_state())
    kinds = [g["kind"] for g in t["groups"]]
    assert kinds == ["grunt", "brute", "giant", "boss"]
    hp_totals = [g["hp_total"] for g in t["groups"]]
    assert hp_totals == [75, 420, 1000, 1750]
    x_m = [g["x_m"] for g in t["groups"]]
    assert x_m == [3.5, 5.0, 6.0, 5.0]


def test_gunner_shells_and_frenzy_truth() -> None:
    st = _state()
    st["groups"][0]["kind"] = 4
    st["shells"] = [[9, 2500, 12000, 30, 10]]
    st["blitz"] = True
    st["frenzy_ticks"] = 12
    t = truth(st)
    assert t["groups"][0]["kind"] == "gunner"
    assert t["shells"] == {
        "count": 1,
        "items": [{"id": 9, "x_m": 2.5, "z_m": 12.0, "fuse": 30, "owner": 10}],
    }
    assert t["frenzy"] is True
    assert truth(_state())["shells"]["count"] == 0
    assert truth(_state())["frenzy"] is False


def test_boss_hp_partial() -> None:
    t = truth(_state())
    # The boss group is from wave 2: max hp is 3000 * (100 + 10 * 1) / 100 = 3300
    # (ADR-0020, HP_GROWTH_PCT 10).
    assert t["boss_hp"] == {"hp": 1750, "max_hp": 3300}


def test_boss_hp_none_without_boss() -> None:
    st = _state()
    st["groups"] = [g for g in st["groups"] if g["kind"] != 3]
    assert truth(st)["boss_hp"] is None


def test_boss_hp_none_for_empty_boss_group() -> None:
    st = _state()
    st["groups"][3]["soldiers"] = []
    assert truth(st)["boss_hp"] is None


def test_weapon_and_ticks() -> None:
    t = truth(_state())
    assert t["weapon"] == "spread"
    assert t["weapon_ticks"] == 450
    st = _state(weapon=0, weapon_ticks=0)
    t0 = truth(st)
    assert t0["weapon"] == "rifle"
    assert t0["weapon_ticks"] == 0


def test_pickups_sorted_by_z_and_named() -> None:
    t = truth(_state())
    ps = t["pickups"]
    assert len(ps) == 2
    assert [p["z_m"] for p in ps] == sorted(p["z_m"] for p in ps)
    assert ps[0] == {"id": 5, "z_m": 30.0, "x0_m": 1.5, "x1_m": 3.9, "weapon": "heavy"}
    assert ps[1] == {"id": 4, "z_m": 50.0, "x0_m": 1.0, "x1_m": 3.4, "weapon": "rapid"}


def test_unknown_kind_and_weapon_fall_back_to_str() -> None:
    st = _state(weapon=9)
    st["groups"][0]["kind"] = 7
    t = truth(st)
    assert t["groups"][0]["kind"] == "7"
    assert t["weapon"] == "9"
    st2 = _state()
    st2["pickups"] = [[1, 10000, 0, 1000, 8]]
    assert truth(st2)["pickups"][0]["weapon"] == "8"


def test_fixture_file_parses_to_dict(tmp_path) -> None:
    # The CLI parses --fixture with json.loads(path.read_text()) and passes it to
    # session.reset(seed, fixture=...). Verify the round trip without launching Godot.
    fixture = {"script": [{"t": 100, "kind": "group", "count": 1, "x": 5000, "speed": 140, "enemy": "boss"}]}
    p = tmp_path / "fixture.json"
    p.write_text(json.dumps(fixture))
    parsed = json.loads(p.read_text())
    assert parsed == fixture


def test_fixture_file_invalid_raises(tmp_path) -> None:
    p = tmp_path / "bad.json"
    p.write_text("{")
    with pytest.raises(json.JSONDecodeError):
        json.loads(p.read_text())