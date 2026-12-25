from __future__ import annotations

from typing import Any

import pytest

from harness.protocol import BattleObservation, ProtocolError


def raw_battle_observation() -> dict[str, Any]:
    return {
        "tick": 10,
        "viewport": [540, 960],
        "phase": "running",
        "wave": 2,
        "kills": 3,
        "ally_losses": 1,
        "over": False,
        "allies": {"count": 5, "x": 0.5, "half_width": 0.1},
        "groups": [
            {"id": 4, "count": 2, "x": 0.8, "z": 0.3, "engaged": False}
        ],
        "strips": [
            {
                "id": 7,
                "z": 0.4,
                "ally_crossed": False,
                "panels": [
                    {"x0": 0.0, "x1": 0.5, "op": "add", "n": 12},
                    {"x0": 0.5, "x1": 1.0, "op": "mul", "n": 2},
                ],
            }
        ],
    }


def test_battle_protocol_parses_legacy_observation_with_defaults() -> None:
    obs = BattleObservation.parse(raw_battle_observation())
    assert obs.groups[0].kind == "grunt"
    assert obs.strips[0].sliding is False
    assert obs.strips[0].panels[0].flip is False
    assert obs.strips[0].panels[0].golden is False
    assert obs.strips[0].panels[0].claimed == -1
    assert obs.shells == ()
    assert obs.streak == 0
    assert obs.frenzy_ticks == 0


def test_battle_protocol_parses_blitz_fields() -> None:
    raw = raw_battle_observation()
    raw["groups"][0]["kind"] = "gunner"
    raw["strips"][0]["sliding"] = True
    raw["strips"][0]["panels"][0].update(
        {"flip": True, "golden": True, "claimed": 1}
    )
    raw["shells"] = [{"x": 0.8, "z": 0.2, "fuse": 4}]
    raw["streak"] = 3
    raw["frenzy_ticks"] = 120
    obs = BattleObservation.parse(raw)
    assert obs.groups[0].kind == "gunner"
    assert obs.strips[0].sliding is True
    panel = obs.strips[0].panels[0]
    assert panel.flip is True and panel.golden is True and panel.claimed == 1
    assert len(obs.shells) == 1
    assert obs.shells[0].x == 0.8 and obs.shells[0].z == 0.2
    assert obs.shells[0].fuse == 4
    assert obs.streak == 3 and obs.frenzy_ticks == 120


def test_battle_protocol_parses_branch_road() -> None:
    # ADR-0023: the branch road the army is on, normalized [x0, x1]; absent = main road.
    assert BattleObservation.parse(raw_battle_observation()).branch is None
    raw = raw_battle_observation()
    raw["branch"] = [0.5, 1.0]
    assert BattleObservation.parse(raw).branch == (0.5, 1.0)


@pytest.mark.parametrize("bad", [[0.5], [0.5, 0.5, 0.2], [0.7, 0.2], "x"])
def test_battle_protocol_rejects_malformed_branch(bad: Any) -> None:
    raw = raw_battle_observation()
    raw["branch"] = bad
    with pytest.raises(ProtocolError):
        BattleObservation.parse(raw)
