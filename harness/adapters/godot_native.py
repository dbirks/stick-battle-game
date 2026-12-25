"""Native Godot protocol-v1 client with isolated process lifecycle management."""

from __future__ import annotations

import json
import os
import secrets
import signal
import socket
import subprocess
import time
import uuid
from dataclasses import dataclass, field
from pathlib import Path
from collections.abc import Callable
from typing import Any

from harness.protocol import (
    BATTLE_SCENE,
    MAX_STEP_TICKS,
    BattleObservation,
    PROTOCOL_VERSION,
    Action,
    Capabilities,
    MoveAction,
    Observation,
    PointerAction,
    ProtocolError,
    ReleaseAction,
    StepResult,
)

_REPO_ROOT = Path(__file__).resolve().parents[2]


def _default_godot_bin() -> Path:
    return _REPO_ROOT / ".tools/godot/4.7.2/godot"


def _default_project_dir() -> Path:
    return _REPO_ROOT / "game"


@dataclass(frozen=True, kw_only=True)
class LaunchConfig:
    godot_bin: Path = field(default_factory=_default_godot_bin)
    project_dir: Path = field(default_factory=_default_project_dir)
    run_dir: Path
    scene: str | None = None  # res:// scene to run; None runs the project's main scene
    headless: bool = True
    port: int | None = None
    startup_timeout_s: float = 20.0
    request_timeout_s: float = 30.0
    extra_args: tuple[str, ...] = ("--resolution", "540x960")  # portrait window for rendered runs; headless ignores it (reports 960x960)


class GodotSession:
    """One authenticated connection to a Godot harness server."""

    def __init__(
        self,
        sock: socket.socket,
        run_dir: Path,
        request_timeout_s: float,
        process: subprocess.Popen[bytes] | None = None,
    ) -> None:
        self.session_id: str = uuid.uuid4().hex
        self.capabilities: Capabilities = Capabilities(False, False, False, False, False)
        self.engine: str = ""
        self.scene: str = ""  # scene file the bridge reports in hello
        self._sock = sock
        self._run_dir = Path(run_dir)
        self._request_timeout_s = request_timeout_s
        self._process = process
        self._buffer = b""
        self._next_id = 1
        self._closed = False
        self._run_dir.mkdir(parents=True, exist_ok=True)
        # Observation.parse for the POC scene; launch() switches to BattleObservation.parse for the battle.
        self.observation_parser: Callable[[Any], Any] = Observation.parse

    @classmethod
    def connect(
        cls,
        host: str,
        port: int,
        token: str,
        run_dir: Path,
        request_timeout_s: float,
    ) -> GodotSession:
        """Connect to an existing server and perform the protocol hello."""
        return cls._connect(host, port, token, Path(run_dir), request_timeout_s)

    @classmethod
    def _connect(
        cls,
        host: str,
        port: int,
        token: str,
        run_dir: Path,
        request_timeout_s: float,
        process: subprocess.Popen[bytes] | None = None,
    ) -> GodotSession:
        try:
            sock = socket.create_connection((host, port), timeout=request_timeout_s)
        except (socket.timeout, TimeoutError) as exc:
            raise ProtocolError("timeout", f"timed out connecting to {host}:{port}") from exc
        except OSError as exc:
            raise ProtocolError("crash", f"could not connect to {host}:{port}: {exc}") from exc
        try:
            sock.settimeout(request_timeout_s)
            session = cls(sock, run_dir, request_timeout_s, process)
            session._hello(token)
            return session
        except BaseException:
            sock.close()
            raise

    def _hello(self, token: str) -> None:
        response = self._request("hello", token=token)
        if response.get("protocol") != PROTOCOL_VERSION:
            raise ProtocolError("bad_response", "unsupported protocol version")
        engine = response.get("engine")
        self.scene = str(response.get("scene", ""))
        raw_caps = response.get("capabilities")
        if not isinstance(engine, str) or not isinstance(raw_caps, dict):
            raise ProtocolError("bad_response", "malformed hello response")
        names = ("state", "exact_step", "reset", "touch", "pixels")
        if any(not isinstance(raw_caps.get(name), bool) for name in names):
            raise ProtocolError("bad_response", "malformed capabilities")
        self.engine = engine
        self.capabilities = Capabilities(**{name: raw_caps[name] for name in names})

    def _request(self, cmd: str, **fields: Any) -> dict[str, Any]:
        request_id = self._next_id
        self._next_id += 1
        request: dict[str, Any] = {"id": request_id, "cmd": cmd, **fields}
        payload = (json.dumps(request, separators=(",", ":")) + "\n").encode("utf-8")
        try:
            self._sock.sendall(payload)
        except (socket.timeout, TimeoutError) as exc:
            raise ProtocolError("timeout", f"timed out sending {cmd}") from exc
        except OSError as exc:
            raise ProtocolError("crash", self._crash_message(f"could not send {cmd}")) from exc
        line = self._readline(cmd)
        raw_response = line.decode("utf-8", errors="replace").rstrip("\r\n")
        try:
            response = json.loads(raw_response)
        except (json.JSONDecodeError, TypeError) as exc:
            self._log(request, raw_response)
            raise ProtocolError("bad_response", f"invalid JSON response to {cmd}") from exc
        self._log(request, response)
        if not isinstance(response, dict):
            raise ProtocolError("bad_response", f"response to {cmd} is not an object")
        if type(response.get("id")) is not int or response["id"] != request_id:
            raise ProtocolError("bad_response", f"response id does not match request {request_id}")
        if response.get("ok") is False:
            error = response.get("error")
            if (
                not isinstance(error, dict)
                or not isinstance(error.get("kind"), str)
                or not isinstance(error.get("message"), str)
            ):
                raise ProtocolError("bad_response", "malformed error response")
            raise ProtocolError(error["kind"], error["message"])
        if response.get("ok") is not True:
            raise ProtocolError("bad_response", f"response to {cmd} has no ok flag")
        return response

    def _readline(self, cmd: str) -> bytes:
        while True:
            newline = self._buffer.find(b"\n")
            if newline >= 0:
                line = self._buffer[: newline + 1]
                self._buffer = self._buffer[newline + 1 :]
                return line
            try:
                chunk = self._sock.recv(4096)
            except (socket.timeout, TimeoutError) as exc:
                raise ProtocolError("timeout", f"timed out waiting for {cmd}") from exc
            except OSError as exc:
                raise ProtocolError("crash", self._crash_message(f"connection failed during {cmd}")) from exc
            if not chunk:
                raise ProtocolError("crash", self._crash_message(f"connection closed during {cmd}"))
            self._buffer += chunk

    def _log(self, request: dict[str, Any], response: Any) -> None:
        entry = {"t": time.monotonic(), "req": request, "resp": response}
        with (self._run_dir / "protocol.jsonl").open("a", encoding="utf-8") as log:
            log.write(json.dumps(entry, separators=(",", ":")) + "\n")

    def _crash_message(self, message: str) -> str:
        return f"{message}; last Godot log lines:\n{self._log_tail()}"

    def _log_tail(self) -> str:
        try:
            lines = (self._run_dir / "godot.log").read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            lines = []
        return "\n".join(lines[-20:]) if lines else "<empty>"

    def _observation(self, response: dict[str, Any]) -> Any:
        if "observation" not in response:
            raise ProtocolError("bad_response", "response has no observation")
        return self.observation_parser(response["observation"])

    def reset(self, seed: int, fixture: dict | None = None) -> Observation:
        fields: dict[str, Any] = {"seed": seed}
        if fixture is not None:
            fields["fixture"] = fixture
        return self._observation(self._request("reset", **fields))

    def observe(self) -> Observation:
        return self._observation(self._request("observe"))

    def step(self, action: Action | None, ticks: int) -> StepResult:
        if isinstance(ticks, bool) or not isinstance(ticks, int) or not 1 <= ticks <= MAX_STEP_TICKS:
            raise ValueError(f"ticks must be in 1..{MAX_STEP_TICKS}: {ticks!r}")
        if action is None:
            wire_action = None
        elif isinstance(action, (MoveAction, ReleaseAction, PointerAction)):
            wire_action = action.to_wire()
        else:
            raise TypeError(f"unsupported action: {action!r}")
        response = self._request("step", action=wire_action, ticks=ticks)
        events = response.get("events")
        state_hash = response.get("state_hash")
        if not isinstance(events, list) or not all(isinstance(event, dict) for event in events):
            raise ProtocolError("bad_response", "step events must be a list of objects")
        if not isinstance(state_hash, str):
            raise ProtocolError("bad_response", "step state_hash must be a string")
        return StepResult(self._observation(response), events, state_hash)

    def get_state(self) -> tuple[dict, str]:
        response = self._request("get_state")
        state = response.get("state")
        state_hash = response.get("state_hash")
        if not isinstance(state, dict) or not isinstance(state_hash, str):
            raise ProtocolError("bad_response", "malformed get_state response")
        return state, state_hash

    def screenshot(self, path: Path) -> Path:
        response = self._request("screenshot", path=str(path))
        response_path = response.get("path")
        if not isinstance(response_path, str):
            raise ProtocolError("bad_response", "screenshot response has no path")
        return Path(response_path)

    def close(self) -> None:
        """Stop the process group; repeated calls are harmless."""
        if self._closed:
            return
        self._closed = True
        deadline = time.monotonic() + 5.0
        try:
            remaining = max(0.001, deadline - time.monotonic())
            self._sock.settimeout(min(self._request_timeout_s, remaining))
            try:
                self._request("quit")
            except BaseException:
                pass
        except BaseException:
            pass
        finally:
            try:
                self._sock.close()
            except BaseException:
                pass
        process = self._process
        if process is None:
            return
        try:
            if process.poll() is None:
                process.wait(timeout=max(0.0, deadline - time.monotonic()))
        except BaseException:
            _kill_process(process)

    def __enter__(self) -> GodotSession:
        return self

    def __exit__(self, exc_type: object, exc: object, traceback: object) -> None:
        self.close()


def _kill_process(process: subprocess.Popen[bytes]) -> None:
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except BaseException:
        try:
            process.kill()
        except BaseException:
            pass
    try:
        process.wait(timeout=5.0)
    except BaseException:
        pass


def _pick_port() -> int:
    start = secrets.randbelow(1000)
    for offset in range(1000):
        port = 9000 + (start + offset) % 1000
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as candidate:
            try:
                candidate.bind(("127.0.0.1", port))
            except OSError:
                continue
            return port
    raise ProtocolError("infrastructure", "no free port in 9000..9999")


def _log_tail(path: Path) -> str:
    try:
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        lines = []
    return "\n".join(lines[-20:]) if lines else "<empty>"


def _has_ready(path: Path, port: int) -> bool:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False
    return f"HARNESS_READY port={port}" in text


def _raw_observation(value: Any) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise ProtocolError("bad_response", "observation must be an object")
    return value


def launch(config: LaunchConfig) -> GodotSession:
    """Launch an isolated Godot process and connect to its harness server."""
    run_dir = Path(config.run_dir).resolve()
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "user-data").mkdir(parents=True, exist_ok=True)
    log_path = run_dir / "godot.log"
    port = config.port if config.port is not None else _pick_port()
    token = secrets.token_hex(16)
    command = [
        str(config.godot_bin),
        "--path",
        str(config.project_dir),
        "--user-data-dir",
        str(run_dir / "user-data"),
    ]
    if config.headless:
        command.append("--headless")
    command.extend(config.extra_args)
    if config.scene is not None:
        # A positional scene path is ignored after other options; --scene works anywhere.
        command.extend(["--scene", config.scene])
    command.extend(["--", f"--harness-port={port}"])
    env: dict[str, str] = os.environ.copy()
    env["SBG_HARNESS_TOKEN"] = token
    env["SBG_HARNESS_ARTIFACT_DIR"] = str(run_dir)
    process: subprocess.Popen[bytes] | None = None
    try:
        try:
            with log_path.open("wb") as log:
                process = subprocess.Popen(
                    command,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    start_new_session=True,
                    env=env,
                )
        except OSError as exc:
            raise ProtocolError(
                "infrastructure", f"could not launch Godot: {exc}; log tail:\n{_log_tail(log_path)}"
            ) from exc
        deadline = time.monotonic() + config.startup_timeout_s
        while not _has_ready(log_path, port):
            if process.poll() is not None:
                raise ProtocolError(
                    "infrastructure",
                    f"Godot exited before readiness; log tail:\n{_log_tail(log_path)}",
                )
            if time.monotonic() >= deadline:
                raise ProtocolError(
                    "infrastructure",
                    f"Godot readiness timed out; log tail:\n{_log_tail(log_path)}",
                )
            time.sleep(0.05)
        session = GodotSession.connect(
            "127.0.0.1", port, token, run_dir, config.request_timeout_s
        )
        session._process = process
        if config.scene is not None and session.scene != config.scene:
            raise ProtocolError(
                "infrastructure", f"asked for scene {config.scene} but the game runs {session.scene or '<unknown>'}"
            )
        if config.scene == BATTLE_SCENE:
            session.observation_parser = BattleObservation.parse
        elif config.scene is not None and config.scene.startswith("res://modes/"):
            # ADR-0024 modes own their observation shape; the generic smoke reads it as a plain dict.
            session.observation_parser = _raw_observation
        return session
    except BaseException:
        if process is not None:
            _kill_process(process)
        raise
