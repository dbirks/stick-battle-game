from __future__ import annotations

import io
import json
from pathlib import Path
from typing import Any

import pytest

from harness.adapters.fake_server import FakeGameServer
from harness.adapters.godot_native import GodotSession, LaunchConfig
from harness.policies.scripted import ScriptedPolicy
from harness.protocol import Action, Observation, StepResult
from harness.replay import main as replay_main
from harness.runner import (
    SeedResult,
    _make_result,
    build_summary,
    main as runner_main,
    parse_seeds,
    run_seed,
)

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
MAIN_SCENE = _REPO_ROOT / "game/scenes/main.tscn"


def _connect(server: FakeGameServer, run_dir: Path) -> GodotSession:
    return GodotSession.connect(server.host, server.port, "test-token", run_dir, 1.0)


def test_trace_shape_and_timeout_with_fake_server(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            trace = io.StringIO()
            result = run_seed(session, ScriptedPolicy(), 7, 12, trace)
        finally:
            session.close()
    assert result.outcome == "timeout"
    assert result.ticks == 12
    assert result.decisions == 2
    rows = [json.loads(line) for line in trace.getvalue().splitlines()]
    assert rows[0]["reset"] is True and rows[0]["tick_after"] == 0
    required = {
        "seed", "i", "tick_before", "action", "hold", "tick_after", "state_hash",
        "score", "misses", "events", "info",
    }
    assert required <= rows[1].keys()
    assert rows[1]["tick_before"] == 0 and rows[1]["tick_after"] == 6
    assert rows[1]["action"] == {"kind": "release"}
    assert rows[1]["hold"] == 6


class _SkipTickSession:
    """Adapter wrapper that makes the engine advance one fewer tick."""

    def __init__(self, session: GodotSession) -> None:
        self._session = session

    def step(self, action: Action | None, ticks: int) -> StepResult:
        return self._session.step(action, ticks - 1)

    def __getattr__(self, name: str) -> Any:
        return getattr(self._session, name)


def test_tick_invariant_violation_is_assertion_failed(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            trace = io.StringIO()
            result = run_seed(_SkipTickSession(session), ScriptedPolicy(), 3, 12, trace)  # type: ignore[arg-type]
        finally:
            session.close()
    assert result.outcome == "assertion_failed"
    assert result.details is not None
    assert result.details["invariant"] == "tick_advance"
    assert result.details["expected"] == 6
    assert result.details["actual"] == 5
    assert json.loads(trace.getvalue().splitlines()[-1])["invariant_error"]["invariant"] == "tick_advance"


def test_summary_math_and_decision_latency() -> None:
    results = [
        SeedResult(1, 10, 0, "completed", 1300, 200, 0),
        SeedResult(2, 5, 5, "timeout", 100, 20, 0),
    ]
    summary = build_summary("scripted", [1, 2], results, wall_time_s=2.5)
    assert summary["catch_rate"] == 0.75
    assert summary["mean_score"] == 7.5
    assert summary["outcomes"] == {"completed": 1, "timeout": 1}
    decision = build_summary(
        "decision", [1], [], policy_stats={
            "calls": 4, "failures": 1, "fallbacks": 2, "latencies": [10.0, 20.0, 30.0, 40.0]
        }
    )
    assert decision["calls"] == 4 and decision["failures"] == 1
    assert decision["latency_p50_ms"] == 25.0
    assert decision["latency_p95_ms"] == pytest.approx(38.5)


def test_decision_raw_fallback_is_model_unavailable() -> None:
    observation = Observation(
        tick=12, viewport=(540, 960), player_x=0.5, collectible=None,
        score=0, misses=0, remaining=10, over=False,
    )
    result = _make_result("decision-raw", 7, observation, "timeout", 2, 2)
    assert result.outcome == "timeout"
    assert result.fallback_decisions == 2
    assert result.model_unavailable
    assert result.to_dict()["model_unavailable"] is True
    summary = build_summary(
        "decision-raw", [7], [result],
        policy_stats={"calls": 0, "failures": 0, "fallbacks": 2, "latencies": []},
    )
    assert summary["calls"] == 0
    assert summary["failures"] == 0
    assert summary["fallbacks"] == 2
    assert summary["model_unavailable_seeds"] == 1
    assert summary["model_catch_rate"] is None


def test_decision_summary_model_catch_rate_excludes_fallback_seeds() -> None:
    results = [
        SeedResult(1, 10, 0, "completed", 100, 10, 0),
        SeedResult(2, 5, 5, "timeout", 100, 10, 2, model_unavailable=True),
        SeedResult(3, 10, 0, "completed", 100, 10, 0),
    ]
    summary = build_summary("decision-raw", [1, 2, 3], results)
    assert summary["model_unavailable_seeds"] == 1
    assert summary["model_catch_rate"] == 1.0


def test_runner_main_timeout_exits_1(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    with FakeGameServer() as server:
        def fake_launch(config: LaunchConfig) -> GodotSession:
            return GodotSession.connect(
                server.host, server.port, "test-token", config.run_dir, 5.0
            )

        monkeypatch.setattr("harness.runner.launch", fake_launch)
        out = tmp_path / "timeout"
        code = runner_main([
            "--policy", "scripted", "--seeds", "7", "--out", str(out),
            "--max-ticks", "1",
        ])
    assert code == 1
    summary = json.loads((out / "summary.json").read_text(encoding="utf-8"))
    assert summary["outcomes"] == {"timeout": 1}


def test_parse_seeds_ranges_and_deduplication() -> None:
    assert parse_seeds("1-3,2,7") == [1, 2, 3, 7]
    with pytest.raises(ValueError):
        parse_seeds("3-1")


@pytest.mark.skipif(not GODOT_BIN.exists() or not MAIN_SCENE.exists(), reason="real Godot scene not ready")
def test_real_scripted_run_and_replay(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    out = tmp_path / "scripted"
    assert runner_main(["--policy", "scripted", "--seeds", "1-2", "--out", str(out)]) == 0
    summary = json.loads((out / "summary.json").read_text(encoding="utf-8"))
    assert summary["catch_rate"] == 1.0
    assert replay_main([str(out / "trace.jsonl"), "--out", str(tmp_path / "replay")]) == 0
    output = capsys.readouterr().out
    assert "REPLAY seed=1 steps=" in output
    assert "REPLAY seed=2 steps=" in output
    assert "identical" in output
