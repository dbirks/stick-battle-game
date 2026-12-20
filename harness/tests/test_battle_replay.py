"""Unit tests for harness.battle_replay against a fake session, plus one real run."""

from __future__ import annotations

import json
from pathlib import Path
from types import SimpleNamespace
from typing import Any

import pytest

from harness import battle_replay
from harness.battle_replay import main as replay_main

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
BATTLE_SCENE = _REPO_ROOT / "game/scenes/battle.tscn"


class FakeSession:
    """Deterministic stand-in for GodotSession: replays a fixed hash sequence per seed."""

    def __init__(self, plan: dict[int, list[str]]) -> None:
        self.plan = plan
        self.hashes: list[str] = []
        self.calls: list[tuple[str, Any]] = []
        self.closed = False
        self._step_index = 0

    def reset(self, seed: int, fixture: dict | None = None) -> None:
        self.calls.append(("reset", (seed, fixture)))
        self.hashes = list(self.plan[seed])
        self._step_index = 0

    def get_state(self) -> tuple[dict, str]:
        self.calls.append(("get_state", None))
        return ({"tick": 0}, self.hashes[0])

    def step(self, action: Any, ticks: int) -> SimpleNamespace:
        self.calls.append(("step", (action, ticks)))
        state_hash = self.hashes[1 + self._step_index]
        self._step_index += 1
        return SimpleNamespace(state_hash=state_hash)

    def close(self) -> None:
        self.closed = True


def _use_fake_session(monkeypatch: pytest.MonkeyPatch, plan: dict[int, list[str]]) -> list[FakeSession]:
    sessions: list[FakeSession] = []

    def fake_launch(config: Any) -> FakeSession:
        session = FakeSession(plan)
        sessions.append(session)
        return session

    monkeypatch.setattr(battle_replay, "launch", fake_launch)
    return sessions


def _write_trace(path: Path, seed: int, hashes: list[str], fixture: dict | None = None) -> None:
    records: list[dict[str, Any]] = [{
        "seed": seed,
        "reset": True,
        "state_hash": hashes[0],
    }]
    if fixture is not None:
        records[0]["fixture"] = fixture
    for index, state_hash in enumerate(hashes[1:]):
        records.append({
            "seed": seed,
            "i": index,
            "action": {"kind": "move", "target_x": 0.5} if index % 2 == 0 else None,
            "hold": 15,
            "state_hash": state_hash,
        })
    path.write_text(
        "".join(json.dumps(record, separators=(",", ":")) + "\n" for record in records),
        encoding="utf-8",
    )


def test_identical_trace_exits_0(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    hashes = ["aaaa111111111111", "bbbb222222222222", "cccc333333333333"]
    _write_trace(tmp_path / "trace.jsonl", 1, hashes)
    _use_fake_session(monkeypatch, {1: hashes})
    assert replay_main([str(tmp_path)]) == 0
    output = capsys.readouterr().out
    assert "IDENTICAL seed=1 steps=2 final=cccc33333333" in output


def test_reset_divergence_exits_1(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    recorded = ["aaaa111111111111", "bbbb222222222222"]
    replayed = ["9999999999999999", "bbbb222222222222"]
    _write_trace(tmp_path / "trace.jsonl", 1, recorded)
    _use_fake_session(monkeypatch, {1: replayed})
    assert replay_main([str(tmp_path)]) == 1
    output = capsys.readouterr().out
    assert "DIVERGED seed=1 step=reset expected=aaaa111111111111 actual=9999999999999999" in output


def test_changed_step_hash_exits_1_with_step_number(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    recorded = ["aaaa111111111111", "bbbb222222222222", "cccc333333333333"]
    _write_trace(tmp_path / "trace.jsonl", 1, recorded)
    disagreeing = ["aaaa111111111111", "bbbb222222222222", "eeee555555555555"]
    _use_fake_session(monkeypatch, {1: disagreeing})
    assert replay_main([str(tmp_path)]) == 1
    output = capsys.readouterr().out
    assert "DIVERGED seed=1 step=1 expected=cccc333333333333 actual=eeee555555555555" in output


def test_malformed_trace_exits_2(tmp_path: Path) -> None:
    (tmp_path / "trace.jsonl").write_text(
        '{"seed": 1, "reset": true, "state_hash": "x"}\nnot json\n', encoding="utf-8"
    )
    assert replay_main([str(tmp_path)]) == 2
    missing_reset = tmp_path / "missing"
    missing_reset.mkdir()
    (missing_reset / "trace.jsonl").write_text(
        '{"seed": 1, "i": 0, "hold": 15, "state_hash": "x"}\n', encoding="utf-8"
    )
    assert replay_main([str(missing_reset)]) == 2
    bad_hold = tmp_path / "badhold"
    bad_hold.mkdir()
    (bad_hold / "trace.jsonl").write_text(
        '{"seed": 1, "reset": true, "state_hash": "x"}\n'
        '{"seed": 1, "i": 0, "hold": 0, "state_hash": "y"}\n',
        encoding="utf-8",
    )
    assert replay_main([str(bad_hold)]) == 2


def test_fixture_and_seed_are_passed_to_session(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    hashes = ["aaaa111111111111"]
    _write_trace(tmp_path / "trace.jsonl", 7, hashes, fixture={"allies": 5})
    sessions = _use_fake_session(monkeypatch, {7: hashes})
    assert replay_main([str(tmp_path)]) == 0
    assert sessions[0].calls[0] == ("reset", (7, {"allies": 5}))
    assert sessions[0].closed is True


def test_seeds_subset_and_unknown_seed(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    hashes_a = ["aaaa111111111111"]
    hashes_b = ["bbbb222222222222"]
    _write_trace(tmp_path / "trace.jsonl", 1, hashes_a)
    path = tmp_path / "trace.jsonl"
    path.write_text(
        path.read_text(encoding="utf-8")
        + json.dumps({"seed": 2, "reset": True, "state_hash": hashes_b[0]}) + "\n",
        encoding="utf-8",
    )
    _use_fake_session(monkeypatch, {1: hashes_a, 2: hashes_b})
    assert replay_main([str(tmp_path), "--seeds", "2"]) == 0
    output = capsys.readouterr().out
    assert "IDENTICAL seed=2 steps=0 final=bbbb22222222" in output
    assert "seed=1" not in output
    assert replay_main([str(tmp_path), "--seeds", "5"]) == 2


@pytest.mark.skipif(
    not GODOT_BIN.exists() or not BATTLE_SCENE.exists(), reason="real Godot battle scene not ready"
)
def test_real_scripted_run_and_replay(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    from harness.battle_runner import main as battle_runner_main

    out = tmp_path / "scripted"
    assert battle_runner_main([
        "--policy", "scripted", "--seeds", "1", "--out", str(out), "--max-ticks", "900",
    ]) == 0
    assert replay_main([str(out)]) == 0
    output = capsys.readouterr().out
    assert "IDENTICAL seed=1 steps=" in output