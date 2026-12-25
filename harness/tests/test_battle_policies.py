from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from harness.battle_runner import main as battle_main
from harness.battle_text import render_state
from harness.policies.battle import (
    DecisionBattlePolicy,
    IdleBattlePolicy,
    RandomGateBattlePolicy,
    ScriptedBattlePolicy,
    aim_action,
    make_policy,
    scripted_route_index,
)
from harness.protocol import (
    BattleObservation,
    GatePanelObs,
    GroupObs,
    MoveAction,
    ShellObs,
    StripObs,
)

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
BATTLE_SCENE = _REPO_ROOT / "game/scenes/battle.tscn"


def make_obs(
    ally_count: int = 5,
    *,
    strip_z: float = 0.5,
    strip_id: int = 7,
    crossed: bool = False,
    ally_x: float = 0.5,
    half_width: float = 0.1,
    groups: tuple[GroupObs, ...] = (),
    panels: tuple[GatePanelObs, ...] | None = None,
    shells: tuple[ShellObs, ...] = (),
    strips: tuple[StripObs, ...] | None = None,
    branch: tuple[float, float] | None = None,
) -> BattleObservation:
    if panels is None:
        panels = (
            GatePanelObs(x0=0.0, x1=0.5, op="add", n=12),
            GatePanelObs(x0=0.5, x1=1.0, op="mul", n=2),
        )
    if strips is None:
        strips = (StripObs(id=strip_id, z=strip_z, panels=panels, ally_crossed=crossed),)
    return BattleObservation(
        tick=0,
        viewport=(540, 960),
        phase="running",
        wave=0,
        kills=0,
        ally_losses=0,
        over=False,
        ally_count=ally_count,
        ally_x=ally_x,
        ally_half_width=half_width,
        groups=groups,
        strips=strips,
        shells=shells,
        branch=branch,
    )


def answer(choice: str) -> dict[str, Any]:
    return {"answers": {"gate": {
        "choice": choice,
        "probabilities": {choice: 0.9},
        "confidence": 0.8,
    }}}


@pytest.fixture(autouse=True)
def _clean_model_env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("LLMC_API_KEY", raising=False)
    monkeypatch.delenv("SYSTEMONE_URL", raising=False)


def test_scripted_gate_math_small_and_large_armies() -> None:
    small_action, small_info = ScriptedBattlePolicy().decide(make_obs(5))
    large_action, large_info = ScriptedBattlePolicy().decide(make_obs(20))
    assert isinstance(small_action, MoveAction)
    assert isinstance(large_action, MoveAction)
    assert small_action.target_x == pytest.approx(0.25)
    assert large_action.target_x == pytest.approx(0.75)
    assert small_info["gate_choice"] == {
        "strip": 7, "label": "+12", "before": 5, "after": 17,
    }
    assert large_info["gate_choice"]["label"] == "x2"
    assert large_info["gate_choice"]["after"] == 40


def test_scripted_route_preferences_and_fork_target() -> None:
    assert scripted_route_index(59, ("safe", "armory")) == 1
    assert scripted_route_index(100, ("bounty", "rich")) == 1
    assert scripted_route_index(400, ("rich", "bounty")) == 1
    assert scripted_route_index(249, ("ambush", "rich")) == 1
    assert scripted_route_index(250, ("ambush", "safe")) == 0
    policy = ScriptedBattlePolicy()
    action, info = policy._fork_decision(
        make_obs(ally_count=400, half_width=0.1), 0.5, ("rich", "bounty")
    )
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.75)
    assert info["reason"] == "fork" and info["choice"] == "bounty"


def test_scripted_dodges_a_shell_lane_over_the_army() -> None:
    shell = ShellObs(x=0.5, z=0.2, fuse=0)
    action, info = ScriptedBattlePolicy().decide(
        make_obs(ally_x=0.5, half_width=0.1, strips=(), shells=(shell,))
    )
    assert isinstance(action, MoveAction)
    assert info["reason"] == "dodge"
    assert (
        action.target_x + 0.1 < shell.x - 0.048
        or action.target_x - 0.1 > shell.x + 0.048
    )


def test_scripted_hunts_a_gunner_when_no_strip_is_present() -> None:
    gunner = GroupObs(id=9, count=2, x=0.8, z=0.3, engaged=False, kind="gunner")
    action, info = ScriptedBattlePolicy().decide(
        make_obs(groups=(gunner,), strips=())
    )
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.8)
    assert info["reason"] == "hunt"


def test_scripted_hunts_the_nearest_bomber_before_gunners() -> None:
    # ADR-0023: bombers explode on contact, so they outrank gunners in the hunt.
    bomber = GroupObs(id=4, count=2, x=0.2, z=0.3, engaged=False, kind="bomber")
    far_bomber = GroupObs(id=5, count=2, x=0.9, z=0.5, engaged=False, kind="bomber")
    gunner = GroupObs(id=9, count=2, x=0.8, z=0.3, engaged=False, kind="gunner")
    action, info = ScriptedBattlePolicy().decide(
        make_obs(groups=(gunner, far_bomber, bomber), strips=())
    )
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.2)
    assert info["reason"] == "bomber"  # z 0.3 < URGENT_BOMBER_Z: the urgent check fires first


def test_scripted_shoots_an_urgent_bomber_before_a_close_gate() -> None:
    # v7 review: a bomber pack about to hit the army outranks a gate under the decision line.
    bomber = GroupObs(id=4, count=2, x=0.2, z=0.2, engaged=False, kind="bomber")
    action, info = ScriptedBattlePolicy().decide(make_obs(groups=(bomber,), strip_z=0.4))
    assert isinstance(action, MoveAction)
    assert info["reason"] == "bomber"
    assert action.target_x == pytest.approx(0.2)


def test_scripted_ignores_a_bomber_beyond_the_hunt_horizon() -> None:
    # z >= 0.6 is too far to matter yet; the gunner keeps priority until then.
    far_bomber = GroupObs(id=4, count=2, x=0.2, z=0.7, engaged=False, kind="bomber")
    gunner = GroupObs(id=9, count=2, x=0.8, z=0.3, engaged=False, kind="gunner")
    action, _info = ScriptedBattlePolicy().decide(
        make_obs(groups=(gunner, far_bomber), strips=())
    )
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.8)


def test_scripted_gate_choice_stays_inside_the_branch_road() -> None:
    # ADR-0023: inside a branch only panels overlapping the branch are reachable, even
    # when another panel would grow the army more.
    panels = (
        GatePanelObs(x0=0.0, x1=0.5, op="add", n=12),
        GatePanelObs(x0=0.5, x1=1.0, op="mul", n=2),
    )
    action, _info = ScriptedBattlePolicy().decide(
        make_obs(panels=panels, strips=None, branch=(0.5, 1.0), ally_x=0.75)
    )
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.75)
    # Without the branch the same strip prefers the larger add panel.
    action2, _info2 = ScriptedBattlePolicy().decide(
        make_obs(panels=panels, ally_x=0.75)
    )
    assert isinstance(action2, MoveAction)
    assert action2.target_x == pytest.approx(0.25)


def test_scripted_does_not_choose_a_stolen_golden_panel() -> None:
    panels = (
        GatePanelObs(x0=0.0, x1=0.5, op="mul", n=10, golden=True, claimed=1),
        GatePanelObs(x0=0.5, x1=1.0, op="add", n=12),
    )
    action, _info = ScriptedBattlePolicy().decide(make_obs(panels=panels))
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.75)


def test_scripted_does_not_choose_a_flip_panel_showing_div() -> None:
    panels = (
        GatePanelObs(x0=0.0, x1=0.5, op="div", n=2, flip=True),
        GatePanelObs(x0=0.5, x1=1.0, op="div", n=3),
    )
    action, _info = ScriptedBattlePolicy().decide(make_obs(panels=panels))
    assert isinstance(action, MoveAction)
    assert action.target_x == pytest.approx(0.75)


def test_random_gate_is_reproducible_per_seed() -> None:
    def sequence(seed: int) -> list[tuple[float | None, str]]:
        policy = RandomGateBattlePolicy(seed)
        policy.reset(seed)
        rows: list[tuple[float | None, str]] = []
        for index in range(8):
            action, info = policy.decide(make_obs(strip_id=index + 1))
            rows.append((action.target_x if isinstance(action, MoveAction) else None, info["choice"]))
        return rows

    assert sequence(42) == sequence(42)
    assert sequence(42) != sequence(43)


def test_aim_uses_nearest_group_and_center_without_groups() -> None:
    groups = (
        GroupObs(id=2, count=8, x=0.8, z=0.4, engaged=False),
        GroupObs(id=1, count=3, x=0.2, z=0.1, engaged=False),
    )
    action = aim_action(make_obs(groups=groups))
    assert isinstance(action, MoveAction) and action.target_x == pytest.approx(0.2)
    center = aim_action(make_obs())
    assert isinstance(center, MoveAction) and center.target_x == pytest.approx(0.5)


def test_decision_valid_choice_maps_to_panel_and_logs_audit() -> None:
    calls: list[tuple[str, dict[str, str], dict[str, Any], float]] = []

    def fake_post(url: str, headers: dict[str, str], body: dict[str, Any], timeout: float) -> dict[str, Any]:
        calls.append((url, headers, body, timeout))
        return answer("right")

    policy = DecisionBattlePolicy(post=fake_post, api_key="secret")
    action, info = policy.decide(make_obs())
    assert isinstance(action, MoveAction) and action.target_x == pytest.approx(0.75)
    assert info["source"] == "model" and info["fallback"] is False
    assert info["choice"] == "right" and info["confidence"] == 0.8
    assert len(info["request_sha256"]) == 64 and len(calls) == 1
    body = calls[0][2]
    assert body["model"] == "david-birks/nemotron-3-5-decision-8b"
    assert set(body["questions"]["gate"]["criteria"]) == {"left", "right"}
    assert calls[0][3] == 3.0


def test_decision_invalid_choice_retries_then_falls_back() -> None:
    calls = 0

    def fake_post(*args: Any) -> dict[str, Any]:
        nonlocal calls
        calls += 1
        return answer("not-a-panel")

    policy = DecisionBattlePolicy(post=fake_post, api_key="secret")
    action, info = policy.decide(make_obs())
    assert calls == 2 and policy.stats["failures"] == 2
    assert info["fallback"] is True and info["model_fallback"] is True
    assert "invalid choice" in info["error"]
    assert isinstance(action, MoveAction) and action.target_x == pytest.approx(0.25)


def test_decision_timeout_and_missing_response_key_fall_back() -> None:
    def timeout_post(*args: Any) -> dict[str, Any]:
        raise TimeoutError

    policy = DecisionBattlePolicy(post=timeout_post, api_key="secret")
    _action, info = policy.decide(make_obs())
    assert info["fallback"] is True and info["error"] == "TimeoutError"

    missing_calls = 0

    def missing_post(*args: Any) -> dict[str, Any]:
        nonlocal missing_calls
        missing_calls += 1
        return {}

    policy = DecisionBattlePolicy(post=missing_post, api_key="secret")
    _action, info = policy.decide(make_obs())
    assert missing_calls == 2 and info["fallback"] is True
    assert "missing answers.gate.choice" in info["error"]


def test_decision_missing_api_key_never_calls_post(monkeypatch: pytest.MonkeyPatch) -> None:
    calls = 0

    def fake_post(*args: Any) -> dict[str, Any]:
        nonlocal calls
        calls += 1
        return answer("right")

    monkeypatch.delenv("LLMC_API_KEY", raising=False)
    policy = DecisionBattlePolicy(post=fake_post)
    _action, info = policy.decide(make_obs())
    assert calls == 0 and info["fallback"] is True and info["error"] == "no_api_key"


def test_api_key_never_enters_info_or_request_body() -> None:
    secret = "super-secret-key"

    def fake_post(_url: str, _headers: dict[str, str], body: dict[str, Any], _timeout: float) -> dict[str, Any]:
        assert secret not in json.dumps(body)
        return {"answers": {"gate": {
            "choice": "right", "probabilities": {secret: secret}, "confidence": secret,
        }}}

    policy = DecisionBattlePolicy(post=fake_post, api_key=secret)
    _action, info = policy.decide(make_obs())
    assert secret not in json.dumps(info)
    assert secret not in repr(info)


def test_decision_calls_once_per_pending_strip() -> None:
    calls = 0

    def fake_post(*args: Any) -> dict[str, Any]:
        nonlocal calls
        calls += 1
        return answer("right")

    policy = DecisionBattlePolicy(post=fake_post, api_key="secret")
    _action, first = policy.decide(make_obs())
    _action, pending = policy.decide(make_obs(strip_z=0.4))
    assert calls == 1 and "gate_choice" in first and "gate_choice" not in pending
    assert pending["choice"] == "right" and pending["gate_pending"] == 7
    _action, _after = policy.decide(make_obs(crossed=True))
    assert calls == 1


def test_decision_circuit_skips_twenty_gate_decisions() -> None:
    calls = 0

    def fake_post(*args: Any) -> dict[str, Any]:
        nonlocal calls
        calls += 1
        raise TimeoutError

    policy = DecisionBattlePolicy(post=fake_post, api_key="secret")
    for index in range(3):
        policy.decide(make_obs(strip_id=index + 1))
    assert calls == 6
    for index in range(20):
        _action, info = policy.decide(make_obs(strip_id=index + 10))
        assert info["error"] == "circuit_open"
    assert calls == 6
    policy.decide(make_obs(strip_id=100))
    assert calls == 8


def test_state_text_has_panel_results_and_enemy_distances() -> None:
    groups = (GroupObs(id=4, count=9, x=0.7, z=0.25, engaged=False),)
    text = render_state(make_obs(groups=groups))
    assert "our allies 5" in text
    assert "+12" in text and "17" in text
    assert "x2" in text and "10" in text
    assert "count 9" in text and "distance 15.00 m" in text


@pytest.mark.skipif(
    not GODOT_BIN.exists() or not BATTLE_SCENE.exists(),
    reason="real Godot battle scene not ready",
)
def test_real_godot_scripted_smoke(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    out = tmp_path / "battle-smoke"
    code = battle_main([
        "--policy", "scripted", "--seeds", "1", "--out", str(out), "--max-ticks", "1200",
    ])
    summary = json.loads((out / "summary.json").read_text(encoding="utf-8"))
    assert code == 0, capsys.readouterr()
    assert len(summary["results"]) == 1
    assert summary["results"][0]["seed"] == 1


def test_idle_policy_never_moves() -> None:
    policy = make_policy("idle")
    assert isinstance(policy, IdleBattlePolicy)
    policy.reset(1)
    for index in range(6):
        action, info = policy.decide(make_obs(strip_id=index + 1))
        assert action is None
        assert info["policy"] == "idle"
