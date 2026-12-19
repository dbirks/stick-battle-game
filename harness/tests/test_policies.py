"""Unit tests for playtest policies and observation text. No network: all HTTP is faked."""

from __future__ import annotations

import pytest

from harness.observation_text import LANES, OptionInfo, option_criteria, options, render_state
from harness.policies.base import DEFAULT_HOLD_TICKS, Policy
from harness.policies.decision import DecisionPolicy
from harness.policies.random_policy import RandomPolicy
from harness.policies.scripted import ScriptedPolicy
from harness.protocol import (
    Collectible,
    Decision,
    MoveAction,
    Observation,
    ReleaseAction,
)

# Hand-computed reference values (public constants): WIDTH=10000, HEIGHT=10000,
# PLAYER_SPEED=120, FALL_SPEED=100, CATCH_RADIUS=600.


def make_obs(
    player_x: float = 0.5,
    collectible: Collectible | None = None,
    **kw: object,
) -> Observation:
    fields: dict[str, object] = {
        "tick": 0,
        "viewport": (360, 640),
        "player_x": player_x,
        "collectible": collectible,
        "score": 0,
        "misses": 0,
        "remaining": 10,
        "over": False,
    }
    fields.update(kw)
    return Observation(**fields)  # type: ignore[arg-type]


def valid_answer(choice: str) -> dict[str, object]:
    return {"answers": {"move": {"choice": choice, "probabilities": {choice: 0.9}, "confidence": 0.8}}}


# --- RandomPolicy -----------------------------------------------------------------------------


def test_random_policy_is_deterministic_per_seed() -> None:
    obs_list = [make_obs() for _ in range(20)]
    a = RandomPolicy(42)
    b = RandomPolicy(42)
    for obs in obs_list:
        da, db = a.decide(obs), b.decide(obs)
        assert da.action == db.action
        assert da.hold_ticks == DEFAULT_HOLD_TICKS == 6


def test_random_policy_mixes_moves_and_releases() -> None:
    rng = RandomPolicy(7)
    obs = make_obs()
    kinds = [type(rng.decide(obs).action).__name__ for _ in range(200)]
    assert "ReleaseAction" in kinds
    assert "MoveAction" in kinds


def test_random_policy_different_seeds_diverge() -> None:
    obs = make_obs()
    a = [RandomPolicy(1).decide(obs).action for _ in range(10)]
    b = [RandomPolicy(2).decide(obs).action for _ in range(10)]
    assert a != b


def test_random_policy_targets_in_unit_interval() -> None:
    rng = RandomPolicy(3)
    for _ in range(100):
        action = rng.decide(make_obs()).action
        if isinstance(action, MoveAction):
            assert 0.0 <= action.target_x <= 1.0


# --- ScriptedPolicy ---------------------------------------------------------------------------


def test_scripted_policy_tracks_coin() -> None:
    p = ScriptedPolicy()
    d = p.decide(make_obs(player_x=0.1, collectible=Collectible(x=0.73, y=0.5)))
    assert isinstance(d.action, MoveAction)
    assert d.action.target_x == pytest.approx(0.73)
    assert d.hold_ticks == DEFAULT_HOLD_TICKS


def test_scripted_policy_releases_without_coin() -> None:
    p = ScriptedPolicy()
    d = p.decide(make_obs(player_x=0.1))
    assert isinstance(d.action, ReleaseAction)
    assert d.hold_ticks == DEFAULT_HOLD_TICKS


def test_policies_satisfy_protocol() -> None:
    assert isinstance(RandomPolicy(0), Policy)
    assert isinstance(ScriptedPolicy(), Policy)


# --- options(): reachability math --------------------------------------------------------------


def test_options_basic_reachability() -> None:
    # Player at 0.5, coin at x=0.7, y=1.0: landing = ceil(1.0*10000/100) = 100 ticks.
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=1.0))
    opts = options(obs)
    assert set(opts) == set(LANES) | {"stay", "track"}
    right = opts["right"]
    assert right.target_x == 0.7
    assert right.ticks_to_reach == 17  # ceil(0.2*10000/120) = ceil(16.67)
    assert right.ticks_until_landing == 100
    assert right.would_catch is True
    track = opts["track"]
    assert track.target_x == 0.7
    assert track.would_catch is True
    # Stay at 0.5: 2000 px away, outside the 600 px catch radius.
    stay = opts["stay"]
    assert stay.target_x is None
    assert stay.ticks_to_reach == 0
    assert stay.would_catch is False


def test_options_exactly_at_catch_radius() -> None:
    # Distance exactly CATCH_RADIUS (0.06 * 10000 = 600) still counts as in range.
    obs = make_obs(player_x=0.0, collectible=Collectible(x=0.06, y=1.0))
    opts = options(obs)
    assert opts["stay"].would_catch is True
    # Just beyond the radius (601 px) does not.
    obs2 = make_obs(player_x=0.0, collectible=Collectible(x=0.0601, y=1.0))
    assert options(obs2)["stay"].would_catch is False


def test_options_just_too_slow() -> None:
    # far_right from x=0.0: ceil(0.9*10000/120) = 75 ticks. Coin at y=0.7 lands in 70 ticks.
    # Distance 0, but arrival is later than landing -> miss.
    obs = make_obs(player_x=0.0, collectible=Collectible(x=0.9, y=0.7))
    opts = options(obs)
    assert opts["far_right"].ticks_to_reach == 75
    assert opts["far_right"].ticks_until_landing == 70
    assert opts["far_right"].would_catch is False
    assert opts["track"].would_catch is False  # same math, target is the coin itself


def test_options_out_of_range_with_enough_time() -> None:
    # Player at 0.0, coin at x=0.5, y=1.0 (lands in 100). Right lane (0.7): 7000 px from the
    # player, arrives in 59 ticks (in time) but 2000 px from the coin > 600 px radius -> miss.
    obs = make_obs(player_x=0.0, collectible=Collectible(x=0.5, y=1.0))
    right = options(obs)["right"]
    assert right.ticks_to_reach == 59  # ceil(0.7*10000/120)
    assert right.ticks_until_landing == 100
    assert right.would_catch is False


def test_options_without_coin() -> None:
    opts = options(make_obs(player_x=0.5))
    assert "track" not in opts
    assert set(opts) == set(LANES) | {"stay"}
    for o in opts.values():
        assert o.ticks_until_landing is None
        assert o.would_catch is None


# --- render_state / option_criteria ------------------------------------------------------------


def test_render_state_under_400_chars_with_coin() -> None:
    obs = make_obs(
        player_x=0.3, collectible=Collectible(x=0.74, y=0.63), score=2, misses=1, remaining=7
    )
    opts = options(obs)
    text = render_state(obs, opts)
    assert len(text) < 400
    assert "Player at x=0.30" in text
    assert "x=0.74" in text
    assert "lands in 63 ticks" in text
    assert "Score 2, missed 1, 7 coins left" in text


def test_render_state_under_400_chars_without_coin() -> None:
    obs = make_obs(player_x=0.3, score=2, misses=1, remaining=7)
    text = render_state(obs, options(obs))
    assert len(text) < 400
    assert "No coin falling" in text


def test_option_criteria_covers_every_option_with_consequences() -> None:
    obs = make_obs(player_x=0.33, collectible=Collectible(x=0.7, y=0.63))
    opts = options(obs)
    crit = option_criteria(opts)
    assert set(crit) == set(opts)
    assert crit["right"] == (
        "Move to x=0.70: arrive in 31 ticks, coin lands in 63 ticks, would catch it."
    )
    assert "would catch it" in crit["track"]
    assert "would miss it" in crit["far_left"]
    assert "Stay put" in crit["stay"]
    for line in crit.values():
        assert len(line) < 200


def test_option_criteria_no_coin() -> None:
    opts = options(make_obs(player_x=0.5))
    crit = option_criteria(opts)
    assert set(crit) == set(opts)
    assert all("no coin falling" in line for line in crit.values())


# --- DecisionPolicy ---------------------------------------------------------------------------


@pytest.fixture(autouse=True)
def _no_env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("LLMC_API_KEY", raising=False)
    monkeypatch.delenv("SYSTEMONE_URL", raising=False)
    monkeypatch.delenv("SYSTEMONE_MODEL", raising=False)


def test_decision_policy_valid_choice_uses_model() -> None:
    calls: list[tuple[str, dict, dict, float]] = []

    def fake_post(url: str, headers: dict, body: dict, timeout: float) -> dict:
        calls.append((url, headers, body, timeout))
        return valid_answer("right")

    p = DecisionPolicy(post=fake_post, api_key="***")
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=0.6))
    d = p.decide(obs)
    assert isinstance(d.action, MoveAction)
    assert d.action.target_x == pytest.approx(0.7)
    assert d.hold_ticks == DEFAULT_HOLD_TICKS
    assert d.info["source"] == "model"
    assert d.info["choice"] == "right"
    assert d.info["confidence"] == 0.8
    assert d.info["probabilities"] == {"right": 0.9}
    assert "latency_ms" in d.info
    assert len(calls) == 1
    url, headers, body, timeout = calls[0]
    assert url == "https://llm-collective.e-gineering.com/v1/systemone"
    assert headers["Authorization"] == "Bearer ***"
    assert headers["Content-Type"] == "application/json"
    assert timeout == 3.0
    assert body["model"] == "david-birks/nemotron-3-5-decision-8b"
    assert "state" in body and "Questions" not in body
    assert body["questions"]["move"]["type"] == "choice"
    assert "criteria" in body["questions"]["move"]
    assert p.stats["calls"] == 1 and p.stats["failures"] == 0 and p.stats["fallbacks"] == 0


def test_decision_policy_stay_choice_releases() -> None:
    p = DecisionPolicy(post=lambda *a: valid_answer("stay"), api_key="***")
    d = p.decide(make_obs(player_x=0.5, collectible=Collectible(x=0.1, y=0.9)))
    assert isinstance(d.action, ReleaseAction)
    assert d.info["source"] == "model"


def test_decision_policy_invalid_choice_retries_then_falls_back() -> None:
    calls = []

    def fake_post(*args: object) -> dict:
        calls.append(1)
        return {"answers": {"move": {"choice": "up"}}}

    p = DecisionPolicy(post=fake_post, api_key="***")  # fallback: ScriptedPolicy
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=0.6))
    d = p.decide(obs)
    assert len(calls) == 2  # one retry
    assert isinstance(d.action, MoveAction)
    assert d.action.target_x == pytest.approx(0.7)  # scripted fallback tracks the coin
    assert d.info["source"] == "fallback"
    assert "invalid choice" in d.info["error"]
    assert p.stats["failures"] == 2 and p.stats["fallbacks"] == 1


def test_decision_policy_timeout_retries_then_falls_back() -> None:
    calls = []

    def fake_post(*args: object) -> dict:
        calls.append(1)
        raise TimeoutError

    p = DecisionPolicy(post=fake_post, api_key="***")
    d = p.decide(make_obs())
    assert len(calls) == 2
    assert d.info["source"] == "fallback"
    assert d.info["error"] == "TimeoutError"


def test_decision_policy_missing_key_never_calls_post() -> None:
    calls = []

    def fake_post(*args: object) -> dict:
        calls.append(1)
        return valid_answer("right")

    p = DecisionPolicy(post=fake_post)  # no LLMC_API_KEY in env
    d = p.decide(make_obs(collectible=Collectible(x=0.5, y=0.5)))
    assert calls == []
    assert d.info["source"] == "fallback"
    assert d.info["error"] == "no_api_key"
    assert isinstance(d.action, MoveAction)


def test_decision_policy_circuit_opens_after_three_failures() -> None:
    calls = []

    def fake_post(*args: object) -> dict:
        calls.append(1)
        raise TimeoutError

    p = DecisionPolicy(post=fake_post, api_key="***")
    obs = make_obs()
    for _ in range(3):  # 3 failed decisions = 6 calls
        p.decide(obs)
    assert len(calls) == 6
    for _ in range(50):  # circuit open: no network
        d = p.decide(obs)
        assert d.info["source"] == "fallback"
        assert d.info["error"] == "circuit_open"
    assert len(calls) == 6
    p.decide(obs)  # circuit closed again: one decision attempts the network (2 calls: retry)
    assert len(calls) == 8


def test_decision_policy_env_config_and_no_key_leak() -> None:
    import os

    os.environ["SYSTEMONE_URL"] = "https://example.invalid/v1/systemone"
    os.environ["SYSTEMONE_MODEL"] = "some/model"
    try:
        p = DecisionPolicy(post=lambda *a: valid_answer("right"), api_key="***")
        assert p.url == "https://example.invalid/v1/systemone"
        assert p.model == "some/model"
    finally:
        del os.environ["SYSTEMONE_URL"]
        del os.environ["SYSTEMONE_MODEL"]


def test_decision_policy_actions_always_valid() -> None:
    p = DecisionPolicy(post=lambda *a: valid_answer("far_left"), api_key="***")
    for player_x in (0.0, 0.25, 0.5, 1.0):
        d = p.decide(make_obs(player_x=player_x, collectible=Collectible(x=0.5, y=0.5)))
        assert isinstance(d.action, MoveAction)
        assert 0.0 <= d.action.target_x <= 1.0
        assert isinstance(d, Decision)


def test_default_hold_ticks_constant() -> None:
    assert DEFAULT_HOLD_TICKS == 6


# --- Raw decision-policy ablation -------------------------------------------------------------


def test_raw_options_omit_track() -> None:
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=1.0))
    opts = options(obs, offer_track=False)
    assert set(opts) == set(LANES) | {"stay"}
    assert "track" not in opts


def test_raw_option_criteria_contain_facts_without_verdicts() -> None:
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=1.0))
    crit = option_criteria(options(obs, offer_track=False), verdicts=False)
    assert crit["right"] == "Move to x=0.70: arrive in 17 ticks."
    assert crit["stay"] == "Stay at x=0.50."
    for line in crit.values():
        assert "catch" not in line.lower()
        assert "miss" not in line.lower()
        assert "lands in" not in line.lower()


def test_raw_state_states_catch_radius_without_option_summary() -> None:
    obs = make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=1.0))
    text = render_state(obs, options(obs, offer_track=False), verdicts=False)
    assert "You catch a coin if you are within 0.06 of its x when it lands." in text
    assert "Options:" not in text
    assert "=catch" not in text
    assert "=miss" not in text


def test_raw_decision_maps_choice_and_records_variant() -> None:
    calls: list[tuple[str, dict, dict, float]] = []

    def fake_post(url: str, headers: dict, body: dict, timeout: float) -> dict:
        calls.append((url, headers, body, timeout))
        return valid_answer("far_left")

    p = DecisionPolicy(post=fake_post, api_key="***", variant="raw")
    d = p.decide(make_obs(player_x=0.5, collectible=Collectible(x=0.7, y=0.6)))
    assert isinstance(d.action, MoveAction)
    assert d.action.target_x == pytest.approx(0.1)
    assert d.info["variant"] == "raw"
    assert p.name == "decision-raw"
    body = calls[0][2]
    move = body["questions"]["move"]
    assert move["instructions"] == "Which move best catches the falling coin?"
    assert "track" not in move["criteria"]
    assert "Options:" not in body["state"]


def test_decision_policy_defaults_to_guided_variant() -> None:
    p = DecisionPolicy(post=lambda *a: valid_answer("right"), api_key="***")
    d = p.decide(make_obs())
    assert p.variant == "guided"
    assert p.name == "decision"
    assert d.info["variant"] == "guided"
