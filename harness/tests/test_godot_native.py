from __future__ import annotations

import json
from pathlib import Path

import pytest

from harness.adapters.fake_server import FakeGameServer
from harness.adapters.godot_native import GodotSession, LaunchConfig, launch
from harness.protocol import Capabilities, MoveAction, Observation, ProtocolError, StepResult

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
MAIN_SCENE = _REPO_ROOT / "game/scenes/main.tscn"


def _connect(server: FakeGameServer, run_dir: Path, timeout: float = 1.0) -> GodotSession:
    return GodotSession.connect(server.host, server.port, "test-token", run_dir, timeout)


def test_hello_reset_and_observe(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            assert session.session_id
            assert session.engine == "fake-godot"
            assert session.capabilities == Capabilities(True, True, True, True, False)
            observation = session.reset(42, {"player_x": 1000})
            assert isinstance(observation, Observation)
            assert observation.player_x == 0.1
            assert session.observe().tick == 0
        finally:
            session.close()


def test_step_moves_player_and_returns_typed_result(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            session.reset(1)
            before = session.observe().player_x
            result = session.step(MoveAction(0.25), 10)
            assert isinstance(result, StepResult)
            assert result.observation.player_x != before
            assert result.observation.tick == 10
            assert result.events == []
            assert len(result.state_hash) == 64
            state, state_hash = session.get_state()
            assert state["tick"] == 10
            assert state_hash == result.state_hash
        finally:
            session.close()


def test_invalid_ticks_and_action_do_not_send(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            log = tmp_path / "protocol.jsonl"
            before = log.read_text().splitlines()
            for ticks in (0, 601):
                with pytest.raises(ValueError):
                    session.step(None, ticks)
            with pytest.raises(ValueError):
                MoveAction(1.5)
            assert log.read_text().splitlines() == before
        finally:
            session.close()


def test_wrong_id_is_bad_response(tmp_path: Path) -> None:
    with FakeGameServer(mode="wrong_id") as server:
        with pytest.raises(ProtocolError) as caught:
            _connect(server, tmp_path)
        assert caught.value.kind == "bad_response"


def test_bad_json_is_protocol_error(tmp_path: Path) -> None:
    with FakeGameServer(mode="bad_json") as server:
        with pytest.raises(ProtocolError):
            _connect(server, tmp_path)


def test_close_after_hello_is_crash_and_close_is_idempotent(tmp_path: Path) -> None:
    with FakeGameServer(mode="close_after_hello") as server:
        session = _connect(server, tmp_path)
        with pytest.raises(ProtocolError) as caught:
            session.observe()
        assert caught.value.kind == "crash"
        session.close()
        session.close()


def test_slow_response_is_timeout(tmp_path: Path) -> None:
    with FakeGameServer(mode="slow") as server:
        with pytest.raises(ProtocolError) as caught:
            _connect(server, tmp_path, timeout=0.05)
        assert caught.value.kind == "timeout"


def test_protocol_log_has_one_entry_per_request(tmp_path: Path) -> None:
    with FakeGameServer() as server:
        session = _connect(server, tmp_path)
        try:
            session.reset(7)
            session.observe()
            session.step(None, 1)
            session.get_state()
            with pytest.raises(ProtocolError) as caught:
                session.screenshot(tmp_path / "shot.png")
            assert caught.value.kind == "unsupported"
            session.close()
        finally:
            session.close()
        entries = [json.loads(line) for line in (tmp_path / "protocol.jsonl").read_text().splitlines()]
        assert len(entries) == 6  # hello, reset, observe, step, get_state, quit
        assert all({"t", "req", "resp"} <= entry.keys() for entry in entries)


@pytest.mark.skipif(not GODOT_BIN.exists() or not MAIN_SCENE.exists(), reason="real Godot scene not ready")
def test_real_godot_launch(tmp_path: Path) -> None:
    config = LaunchConfig(
        run_dir=tmp_path / "real-godot",
        startup_timeout_s=10.0,
        request_timeout_s=5.0,
    )
    with launch(config) as session:
        observation = session.reset(1)
        assert isinstance(observation, Observation)
        result = session.step(MoveAction(0.25), 1)
        assert isinstance(result, StepResult)
