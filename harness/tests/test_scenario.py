"""Tests for the declarative poc-1 scenario runner (harness/scenario.py).

Covers schema validation (every rule), tolerance comparison, exit-code mapping,
the CLI end-to-end against FakeGameServer, and (when Godot is installed) the
four Milestone 0 scenarios against the real headless game with --repeat 2.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from harness import scenario as scenario_mod
from harness.adapters.fake_server import FakeGameServer
from harness.adapters.godot_native import GodotSession
from harness.protocol import ProtocolError, StepResult
from harness.scenario import (
    FixtureInvalidError,
    Scenario,
    exit_code_for,
    load_scenario_file,
    main,
    parse_scenario,
    value_matches,
)

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
POC_SCENARIOS = sorted((_REPO_ROOT / "examples/scenarios").glob("poc_*.json"))


def _valid_raw() -> dict[str, Any]:
    return {
        "schema_version": "poc-1",
        "name": "unit",
        "description": "valid minimal scenario",
        "seed": 3,
        "requires": ["exact_step", "state"],
        "steps": [
            {
                "action": {"kind": "move", "target_x": 0.25},
                "ticks": 120,
                "expect": {"obs": {"score": 1, "player_x": 0.25}},
            }
        ],
        "invariants": ["nonnegative_counts"],
        "timeout_ticks": 2000,
    }


def _invalid(mutate: Any) -> str:
    raw = _valid_raw()
    mutate(raw)
    with pytest.raises(FixtureInvalidError) as excinfo:
        parse_scenario(raw, "test")
    return str(excinfo.value)


# ---------------------------------------------------------------------------
# Schema validation: each rule rejects its violation
# ---------------------------------------------------------------------------


def test_rejects_wrong_schema_version() -> None:
    message = _invalid(lambda raw: raw.__setitem__("schema_version", "0.1-proposal"))
    assert "schema_version" in message


def test_rejects_unknown_top_level_key() -> None:
    message = _invalid(lambda raw: raw.__setitem__("extra", 1))
    assert "unknown key" in message and "extra" in message


def test_rejects_missing_or_empty_name() -> None:
    assert "name" in _invalid(lambda raw: raw.pop("name"))
    assert "name" in _invalid(lambda raw: raw.__setitem__("name", "  "))


def test_rejects_bad_seed() -> None:
    assert "seed" in _invalid(lambda raw: raw.pop("seed"))
    assert "seed" in _invalid(lambda raw: raw.__setitem__("seed", "3"))
    assert "seed" in _invalid(lambda raw: raw.__setitem__("seed", -1))
    assert "seed" in _invalid(lambda raw: raw.__setitem__("seed", True))


def test_rejects_unknown_fixture_key() -> None:
    message = _invalid(lambda raw: raw.__setitem__("fixture", {"enemy_x": 1}))
    assert "unknown key" in message


def test_rejects_bad_fixture_values() -> None:
    assert "player_x" in _invalid(lambda raw: raw.__setitem__("fixture", {"player_x": 10001}))
    assert "spawn_xs" in _invalid(lambda raw: raw.__setitem__("fixture", {"spawn_xs": [ -1 ]}))
    assert "spawn_xs" in _invalid(lambda raw: raw.__setitem__("fixture", {"spawn_xs": [1.5]}))
    assert "spawn_xs" in _invalid(lambda raw: raw.__setitem__("fixture", {"spawn_xs": "x"}))
    assert "spawn_xs" in _invalid(
        lambda raw: raw.__setitem__("fixture", {"spawn_xs": list(range(101))})
    )


def test_rejects_unknown_requirement() -> None:
    message = _invalid(lambda raw: raw.__setitem__("requires", ["exact_step", "flight"]))
    assert "flight" in message


def test_rejects_empty_steps() -> None:
    assert "steps" in _invalid(lambda raw: raw.__setitem__("steps", []))


def test_rejects_unknown_step_key() -> None:
    message = _invalid(lambda raw: raw["steps"][0].__setitem__("hold", 5))
    assert "hold" in message


def test_rejects_unknown_action_kind() -> None:
    message = _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "action", {"kind": "hold_position", "ticks": 10}
        )
    )
    assert "kind" in message


def test_rejects_bad_move_target() -> None:
    assert "target_x" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("action", {"kind": "move", "target_x": 1.5})
    )
    assert "target_x" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("action", {"kind": "move", "target_x": -0.1})
    )
    assert "target_x" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("action", {"kind": "move", "target_x": "0.5"})
    )
    assert "target_x" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("action", {"kind": "move"})
    )


def test_rejects_release_with_extra_keys() -> None:
    message = _invalid(
        lambda raw: raw["steps"][0].__setitem__("action", {"kind": "release", "ticks": 3})
    )
    assert "unknown key" in message


def test_rejects_bad_ticks() -> None:
    assert "ticks" in _invalid(lambda raw: raw["steps"][0].__setitem__("ticks", 0))
    assert "ticks" in _invalid(lambda raw: raw["steps"][0].__setitem__("ticks", 601))
    assert "ticks" in _invalid(lambda raw: raw["steps"][0].__setitem__("ticks", "12"))
    assert "ticks" in _invalid(lambda raw: raw["steps"][0].pop("ticks"))


def test_rejects_reset_step_with_action_or_ticks() -> None:
    def mutate(raw: dict[str, Any]) -> None:
        raw["requires"] = ["exact_step", "state", "reset"]
        raw["steps"] = [{"reset": {"seed": 3}, "ticks": 5}]

    assert "reset step" in _invalid(mutate)


def test_rejects_reset_without_seed() -> None:
    def mutate(raw: dict[str, Any]) -> None:
        raw["requires"] = ["reset"]
        raw["steps"] = [{"reset": {"fixture": {"player_x": 100}}}]

    assert "seed" in _invalid(mutate)


def test_rejects_reset_step_without_reset_requirement() -> None:
    def mutate(raw: dict[str, Any]) -> None:
        raw["steps"] = [{"reset": {"seed": 3}}]

    message = _invalid(mutate)
    assert "reset" in message and "requires" in message


def test_rejects_bad_hash_equals_step() -> None:
    def self_reference(raw: dict[str, Any]) -> None:
        raw["steps"][0]["expect"] = {"hash_equals_step": 0}

    def forward_reference(raw: dict[str, Any]) -> None:
        raw["steps"].append({"action": None, "ticks": 1,
                             "expect": {"hash_equals_step": 0}})
        raw["steps"][0]["expect"] = {"hash_equals_step": 1}

    def negative(raw: dict[str, Any]) -> None:
        raw["steps"].append({"action": None, "ticks": 1, "expect": {"hash_equals_step": -1}})

    assert "earlier step" in _invalid(self_reference)
    assert "earlier step" in _invalid(forward_reference)
    assert "minimum" in _invalid(negative)


def test_accepts_hash_equals_step_earlier() -> None:
    raw = _valid_raw()
    raw["steps"].append({"action": None, "ticks": 1, "expect": {"hash_equals_step": 0}})
    scenario = parse_scenario(raw, "test")
    assert scenario.steps[1].hash_equals_step == 0


def test_rejects_unknown_obs_field_and_bad_types() -> None:
    assert "unknown key" in _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "expect", {"obs": {"rng_state": 5}}
        )
    )
    assert "integer" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("expect", {"obs": {"score": 1.5}})
    )
    assert "bool" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("expect", {"obs": {"over": "yes"}})
    )
    assert "collectible" in _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "expect", {"obs": {"collectible": {"x": 0.5, "y": 2.0}}}
        )
    )
    assert "collectible" in _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "expect", {"obs": {"collectible": {"x": 0.5}}}
        )
    )


def test_rejects_unknown_state_key_and_bad_state_types() -> None:
    assert "unknown key" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("expect", {"state": {"hp": 3}})
    )
    assert "bool" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("expect", {"state": {"over": 1}})
    )
    assert "integer" in _invalid(
        lambda raw: raw["steps"][0].__setitem__("expect", {"state": {"score": 1.5}})
    )


def test_rejects_bad_events_count() -> None:
    assert "unknown key" in _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "expect", {"events_count": {"exploded": 1}}
        )
    )
    assert "minimum" in _invalid(
        lambda raw: raw["steps"][0].__setitem__(
            "expect", {"events_count": {"collect": -1}}
        )
    )


def test_rejects_unknown_invariant() -> None:
    message = _invalid(lambda raw: raw.__setitem__("invariants", ["vibes"]))
    assert "vibes" in message


def test_rejects_total_ticks_exceeding_timeout() -> None:
    message = _invalid(lambda raw: raw.__setitem__("timeout_ticks", 119))
    assert "timeout_ticks" in message


def test_accepts_minimal_scenario_with_defaults() -> None:
    raw = {
        "schema_version": "poc-1",
        "name": "minimal",
        "seed": 0,
        "steps": [{"action": None, "ticks": 7}],
    }
    scenario = parse_scenario(raw, "test")
    assert scenario.timeout_ticks == 7
    assert scenario.requires == ()
    assert scenario.invariants == ()
    assert scenario.steps[0].action is None


def test_example_files_parse_and_old_format_is_rejected() -> None:
    assert len(POC_SCENARIOS) == 4
    for path in POC_SCENARIOS:
        scenario = load_scenario_file(path)
        assert scenario.name == path.stem
    with pytest.raises(FixtureInvalidError):
        load_scenario_file(_REPO_ROOT / "examples/scenarios/shared-gate.json")


# ---------------------------------------------------------------------------
# Tolerance comparison
# ---------------------------------------------------------------------------


def test_value_matches_float_tolerance() -> None:
    assert value_matches(0.25, 0.25)
    assert value_matches(0.25005, 0.25)  # within 1e-4
    assert not value_matches(0.2502, 0.25)  # outside 1e-4
    assert value_matches(0, 0.0)


def test_value_matches_int_bool_and_null() -> None:
    assert value_matches(1, 1)
    assert not value_matches(2, 1)
    assert not value_matches(1, True)  # int is not a bool
    assert not value_matches(True, 1)
    assert value_matches(True, True)
    assert value_matches(None, None)
    assert not value_matches(0, None)
    assert not value_matches("1", 1)


def test_obs_collectible_comparison() -> None:
    assert scenario_mod._obs_field_matches(None, None)
    assert scenario_mod._obs_field_matches({"x": 0.25, "y": 0.0}, None) is False
    assert scenario_mod._obs_field_matches({"x": 0.25005, "y": 0.0}, {"x": 0.25, "y": 0.0})
    assert not scenario_mod._obs_field_matches({"x": 0.26, "y": 0.0}, {"x": 0.25, "y": 0.0})
    assert scenario_mod._obs_field_matches([540, 960], [540, 960])

# ---------------------------------------------------------------------------
# Exit-code mapping
# ---------------------------------------------------------------------------


def test_exit_code_mapping() -> None:
    assert exit_code_for(["passed", "passed"]) == 0
    assert exit_code_for(["passed", "assertion_failed"]) == 1
    assert exit_code_for(["nondeterministic"]) == 1
    assert exit_code_for(["infrastructure_error"]) == 2
    assert exit_code_for(["fixture_invalid"]) == 3
    assert exit_code_for(["infrastructure_error", "assertion_failed"]) == 2
    assert exit_code_for([]) == 0


# ---------------------------------------------------------------------------
# CLI end-to-end against FakeGameServer (monkeypatched launcher)
# ---------------------------------------------------------------------------


def _fake_scenario_raw(expect_score: int) -> dict[str, Any]:
    # FakeGameServer: player 5000 -> target 2500 at 120 units/tick, so player_x
    # is 0.25 after 30 ticks; score stays 0 (no collectibles in the fake).
    return {
        "schema_version": "poc-1",
        "name": "fake_run",
        "seed": 1,
        "requires": ["exact_step", "state"],
        "steps": [
            {
                "action": {"kind": "move", "target_x": 0.25},
                "ticks": 30,
                "expect": {"obs": {"player_x": 0.25, "score": expect_score},
                           "state": {"target_x": 2500}},
            }
        ],
        "invariants": ["nonnegative_counts", "score_monotonic", "tick_advances_exactly"],
        "timeout_ticks": 100,
    }


def _write_scenario(tmp_path: Path, raw: dict[str, Any], name: str = "fake.json") -> Path:
    path = tmp_path / name
    path.write_text(json.dumps(raw), encoding="utf-8")
    return path


def _patch_launcher(monkeypatch: pytest.MonkeyPatch, server: FakeGameServer) -> None:
    def fake_launch(config: scenario_mod.LaunchConfig) -> GodotSession:
        return GodotSession.connect(server.host, server.port, "test-token", config.run_dir, 5.0)

    monkeypatch.setattr(scenario_mod, "launch", fake_launch)


def test_main_passes_with_fake_server(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    with FakeGameServer() as server:
        _patch_launcher(monkeypatch, server)
        path = _write_scenario(tmp_path, _fake_scenario_raw(expect_score=0))
        out_dir = tmp_path / "out"
        code = main([str(path), "--out", str(out_dir), "--repeat", "2"])
    assert code == 0
    result = json.loads((out_dir / "fake_run" / "result.json").read_text(encoding="utf-8"))
    assert result["outcome"] == "passed"
    assert result["final_hash"] is not None
    trace = (out_dir / "fake_run" / "repeat-0" / "trace.jsonl").read_text(encoding="utf-8")
    records = [json.loads(line) for line in trace.splitlines()]
    assert records[0]["kind"] == "initial_reset"
    assert records[1]["kind"] == "step" and records[1]["ticks"] == 30
    assert records[1]["action"] == {"kind": "move", "target_x": 0.25}
    assert len(result["repeats"]) == 2
    assert result["repeats"][0]["hashes"] == result["repeats"][1]["hashes"]


def test_main_fails_on_wrong_expectation(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    with FakeGameServer() as server:
        _patch_launcher(monkeypatch, server)
        path = _write_scenario(tmp_path, _fake_scenario_raw(expect_score=5))
        out_dir = tmp_path / "out"
        code = main([str(path), "--out", str(out_dir)])
    assert code == 1
    result = json.loads((out_dir / "fake_run" / "result.json").read_text(encoding="utf-8"))
    assert result["outcome"] == "assertion_failed"
    failures = result["failures"]
    assert any(f["check"] == "obs" and f["field"] == "score" for f in failures)
    score_failure = next(f for f in failures if f["field"] == "score")
    assert score_failure["expected"] == 5 and score_failure["actual"] == 0
    assert score_failure["step"] == 0


def test_main_invalid_fixture_exits_3_without_launching(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def never_launch(config: scenario_mod.LaunchConfig) -> GodotSession:
        raise AssertionError("launch must not happen for an invalid fixture")

    monkeypatch.setattr(scenario_mod, "launch", never_launch)
    raw = _fake_scenario_raw(expect_score=0)
    raw["steps"][0]["ticks"] = 0
    path = _write_scenario(tmp_path, raw)
    code = main([str(path), "--out", str(tmp_path / "out")])
    assert code == 3
    assert not (tmp_path / "out").exists()


def test_main_infrastructure_error_exits_2(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def broken_launch(config: scenario_mod.LaunchConfig) -> GodotSession:
        raise ProtocolError("infrastructure", "Godot exited before readiness")

    monkeypatch.setattr(scenario_mod, "launch", broken_launch)
    path = _write_scenario(tmp_path, _fake_scenario_raw(expect_score=0))
    out_dir = tmp_path / "out"
    code = main([str(path), "--out", str(out_dir)])
    assert code == 2
    result = json.loads((out_dir / "fake_run" / "result.json").read_text(encoding="utf-8"))
    assert result["outcome"] == "infrastructure_error"


def test_main_detects_nondeterminism(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    original_step = GodotSession.step
    calls = {"count": 0}

    def flaky_step(
        self: GodotSession, action: Any, ticks: int
    ) -> StepResult:
        result = original_step(self, action, ticks)
        calls["count"] += 1
        # Alternate the reported hash between repeats to fake divergence.
        fake_hash = "a" * 64 if calls["count"] == 1 else "b" * 64
        return StepResult(result.observation, result.events, fake_hash)

    monkeypatch.setattr(GodotSession, "step", flaky_step)
    with FakeGameServer() as server:
        _patch_launcher(monkeypatch, server)
        path = _write_scenario(tmp_path, _fake_scenario_raw(expect_score=0))
        out_dir = tmp_path / "out"
        code = main([str(path), "--out", str(out_dir), "--repeat", "2"])
    assert code == 1
    result = json.loads((out_dir / "fake_run" / "result.json").read_text(encoding="utf-8"))
    assert result["outcome"] == "nondeterministic"
    assert any(f["check"] == "determinism" for f in result["failures"])


def test_main_reports_nondeterminism_with_assertion_failure(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    original_step = GodotSession.step
    calls = {"count": 0}

    def flaky_step(
        self: GodotSession, action: Any, ticks: int
    ) -> StepResult:
        result = original_step(self, action, ticks)
        calls["count"] += 1
        fake_hash = "a" * 64 if calls["count"] == 1 else "b" * 64
        return StepResult(result.observation, result.events, fake_hash)

    monkeypatch.setattr(GodotSession, "step", flaky_step)
    with FakeGameServer() as server:
        _patch_launcher(monkeypatch, server)
        path = _write_scenario(tmp_path, _fake_scenario_raw(expect_score=5))
        out_dir = tmp_path / "out"
        code = main([str(path), "--out", str(out_dir), "--repeat", "2"])
    assert code == 1
    result = json.loads((out_dir / "fake_run" / "result.json").read_text(encoding="utf-8"))
    assert result["outcome"] == "assertion_failed"
    checks = {failure["check"] for failure in result["failures"]}
    assert "obs" in checks
    assert "determinism" in checks


# ---------------------------------------------------------------------------
# Real headless Godot: the four Milestone 0 scenarios, repeated twice
# ---------------------------------------------------------------------------


@pytest.mark.skipif(not GODOT_BIN.exists(), reason="Godot binary not installed")
def test_real_godot_poc_scenarios_pass_with_repeat_2(tmp_path: Path) -> None:
    out_dir = tmp_path / "scenarios"
    code = main([str(path) for path in POC_SCENARIOS] + ["--repeat", "2", "--out", str(out_dir)])
    assert code == 0
    for path in POC_SCENARIOS:
        scenario = load_scenario_file(path)
        result_path = out_dir / scenario_mod._safe_dir_name(scenario.name) / "result.json"
        result = json.loads(result_path.read_text(encoding="utf-8"))
        assert result["outcome"] == "passed", f"{path.name}: {result['failures']}"
        assert result["engine"].startswith("4.7"), result["engine"]
        assert result["final_hash"] is not None
