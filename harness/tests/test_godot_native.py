from __future__ import annotations

import json
import socket
import time
from pathlib import Path

import pytest

from harness.adapters.fake_server import FakeGameServer
from harness.adapters.godot_native import GodotSession, LaunchConfig, _kill_process, launch
from harness.protocol import POC_SCENE, Capabilities, MoveAction, Observation, ProtocolError, StepResult

_REPO_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = _REPO_ROOT / ".tools/godot/4.7.2/godot"
MAIN_SCENE = _REPO_ROOT / "game/scenes/poc.tscn"
requires_real_godot = pytest.mark.skipif(
    not GODOT_BIN.exists() or not MAIN_SCENE.exists(), reason="real Godot scene not ready"
)


@pytest.fixture
def real_token(monkeypatch: pytest.MonkeyPatch) -> str:
    token = "real-godot-test-token"

    def token_hex(_size: int) -> str:
        return token

    monkeypatch.setattr("harness.adapters.godot_native.secrets.token_hex", token_hex)
    return token


def _real_config(tmp_path: Path, name: str) -> LaunchConfig:
    return LaunchConfig(
        run_dir=tmp_path / name,
        scene=POC_SCENE,
        startup_timeout_s=10.0,
        request_timeout_s=2.0,
    )


def _detach_client(session: GodotSession) -> None:
    session._sock.close()
    session._closed = True


def _connect_real(port: int, token: str, run_dir: Path) -> GodotSession:
    deadline = time.monotonic() + 5.0
    while True:
        try:
            return GodotSession.connect("127.0.0.1", port, token, run_dir, 2.0)
        except ProtocolError:
            if time.monotonic() >= deadline:
                raise
            time.sleep(0.05)


def _cleanup_launch(session: GodotSession) -> None:
    process = session._process
    if process is not None and process.poll() is None:
        _kill_process(process)
    session._sock.close()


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
        assert len(entries) == 7  # hello, reset, observe, step, get_state, screenshot, quit
        assert all({"t", "req", "resp"} <= entry.keys() for entry in entries)


@pytest.mark.skipif(not GODOT_BIN.exists() or not MAIN_SCENE.exists(), reason="real Godot scene not ready")
def test_real_godot_launch(tmp_path: Path) -> None:
    config = LaunchConfig(
        run_dir=tmp_path / "real-godot",
        scene=POC_SCENE,
        startup_timeout_s=10.0,
        request_timeout_s=5.0,
    )
    with launch(config) as session:
        observation = session.reset(1)
        assert isinstance(observation, Observation)
        result = session.step(MoveAction(0.25), 1)
        assert isinstance(result, StepResult)


@requires_real_godot
def test_real_godot_hello_reports_current_scene(tmp_path: Path, real_token: str) -> None:
    with launch(_real_config(tmp_path, "hello-scene")) as session:
        response = session._request("hello", token=real_token)
        assert response["scene"] == POC_SCENE


@requires_real_godot
def test_real_godot_reconnects_after_client_closes(tmp_path: Path, real_token: str) -> None:
    session = launch(_real_config(tmp_path, "reconnect"))
    process = session._process
    assert process is not None
    second: GodotSession | None = None
    try:
        port = int(session._sock.getpeername()[1])
        _detach_client(session)
        second = _connect_real(port, real_token, session._run_dir)
        second._process = process
        second.observe()
    finally:
        if second is not None:
            second.close()
        _cleanup_launch(session)


@requires_real_godot
def test_real_godot_closes_silent_client_and_accepts_next(
    tmp_path: Path, real_token: str
) -> None:
    session = launch(_real_config(tmp_path, "silent-client"))
    process = session._process
    assert process is not None
    second: GodotSession | None = None
    try:
        port = int(session._sock.getpeername()[1])
        _detach_client(session)
        with socket.create_connection(("127.0.0.1", port), timeout=3.0) as raw:
            raw.settimeout(3.0)
            started = time.monotonic()
            assert raw.recv(1) == b""
            assert time.monotonic() - started < 3.0
        second = _connect_real(port, real_token, session._run_dir)
        second._process = process
        second.observe()
    finally:
        if second is not None:
            second.close()
        _cleanup_launch(session)


@requires_real_godot
def test_real_godot_rejects_oversized_line_and_accepts_next(
    tmp_path: Path, real_token: str
) -> None:
    session = launch(_real_config(tmp_path, "oversized-line"))
    process = session._process
    assert process is not None
    second: GodotSession | None = None
    try:
        port = int(session._sock.getpeername()[1])
        _detach_client(session)
        with socket.create_connection(("127.0.0.1", port), timeout=3.0) as raw:
            raw.settimeout(3.0)
            stream = raw.makefile("rwb")
            stream.write(b"x" * 70000)
            stream.flush()
            response = json.loads(stream.readline())
            assert response["id"] is None
            assert response["ok"] is False
            assert response["error"]["kind"] == "bad_request"
            try:
                assert stream.read() == b""
            except ConnectionResetError:
                # Closing with unread request bytes can be reported as a TCP reset.
                pass
            stream.close()
        assert process.poll() is None
        second = _connect_real(port, real_token, session._run_dir)
        second._process = process
        second.observe()
    finally:
        if second is not None:
            second.close()
        _cleanup_launch(session)


@requires_real_godot
def test_real_godot_token_is_not_in_process_argv(
    tmp_path: Path, real_token: str
) -> None:
    with launch(_real_config(tmp_path, "argv-token")) as session:
        process = session._process
        assert process is not None
        cmdline = Path(f"/proc/{process.pid}/cmdline").read_bytes()
        assert real_token.encode("utf-8") not in cmdline
        assert b"--harness-token" not in cmdline


@requires_real_godot
def test_real_godot_screenshot_path_validation_headless(tmp_path: Path) -> None:
    with launch(_real_config(tmp_path, "screenshot-paths")) as session:
        for path in ("res://x.png", "user://x.png", "/etc/x.png"):
            with pytest.raises(ProtocolError) as caught:
                session._request("screenshot", path=path)
            assert caught.value.kind == "bad_request"
        with pytest.raises(ProtocolError) as caught:
            session.screenshot(session._run_dir / "inside.png")
        assert caught.value.kind == "unsupported"
