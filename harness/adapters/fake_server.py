"""Small in-process protocol-v1 server used only by adapter tests."""
from __future__ import annotations
import hashlib
import json
import secrets
import socket
import threading
import time
from typing import Any, BinaryIO

class FakeGameServer:
    """A threaded loopback server with a one-player, 120-units/tick model."""
    def __init__(self, mode: str = "ok") -> None:
        if mode not in {"ok", "wrong_id", "bad_json", "close_after_hello", "slow"}:
            raise ValueError(f"unknown fake server mode: {mode}")
        self.mode = mode
        self.host = "127.0.0.1"
        self._closed = False
        self._listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        start = secrets.randbelow(1000)
        for offset in range(1000):
            port = 9000 + (start + offset) % 1000
            try:
                self._listener.bind((self.host, port))
                break
            except OSError:
                continue
        else:
            self._listener.close()
            raise OSError("no free fake-server port in 9000..9999")
        self._listener.listen()
        self._listener.settimeout(0.1)
        self.port: int = self._listener.getsockname()[1]
        self.player_x = 5000
        self.target_x = -1
        self.tick = 0
        self._thread = threading.Thread(target=self._serve, daemon=True)
        self._thread.start()
    def _serve(self) -> None:
        while not self._closed:
            try:
                connection, _ = self._listener.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            threading.Thread(target=self._handle, args=(connection,), daemon=True).start()
    def _handle(self, connection: socket.socket) -> None:
        with connection:
            reader = connection.makefile("rb")
            writer = connection.makefile("wb")
            while True:
                line = reader.readline()
                if not line:
                    return
                try:
                    request = json.loads(line)
                except (json.JSONDecodeError, UnicodeDecodeError):
                    continue
                if not isinstance(request, dict):
                    continue
                cmd = request.get("cmd")
                if self.mode == "close_after_hello" and cmd == "hello":
                    self._send(writer, self._response(request))
                    return
                if self.mode == "slow":
                    time.sleep(0.2)
                if self.mode == "bad_json":
                    try:
                        writer.write(b"not-json\n")
                        writer.flush()
                    except OSError:
                        pass
                    return
                response = self._response(request)
                if self.mode == "wrong_id":
                    response["id"] = request.get("id", 0) + 1
                self._send(writer, response)
                if cmd == "quit":
                    return
    @staticmethod
    def _send(writer: BinaryIO, response: dict[str, Any]) -> None:
        try:
            writer.write((json.dumps(response, separators=(",", ":")) + "\n").encode())
            writer.flush()
        except OSError:
            pass
    def _observation(self) -> dict[str, Any]:
        return {"tick": self.tick, "viewport": [540, 960], "player_x": round(self.player_x / 10000, 4),
                "collectible": None, "score": 0, "misses": 0, "remaining": 10, "over": False}
    def _state_hash(self) -> str:
        state = {"tick": self.tick, "player_x": self.player_x, "target_x": self.target_x}
        encoded = json.dumps(state, sort_keys=True, separators=(",", ":")).encode()
        return hashlib.sha256(encoded).hexdigest()
    def _response(self, request: dict[str, Any]) -> dict[str, Any]:
        response: dict[str, Any] = {"id": request.get("id"), "ok": True}
        cmd = request.get("cmd")
        if cmd == "hello":
            response.update(protocol=1, engine="fake-godot", capabilities={
                "state": True, "exact_step": True, "reset": True, "touch": True, "pixels": False})
        elif cmd == "reset":
            fixture = request.get("fixture") or {}
            self.player_x = int(fixture.get("player_x", 5000))
            self.target_x = -1
            self.tick = 0
            response["observation"] = self._observation()
        elif cmd == "observe":
            response["observation"] = self._observation()
        elif cmd == "step":
            action = request.get("action")
            if isinstance(action, dict) and action.get("kind") == "move":
                self.target_x = max(0.0, min(10000.0, float(action["target_x"]) * 10000))
            elif isinstance(action, dict) and action.get("kind") == "release":
                self.target_x = -1
            for _ in range(int(request.get("ticks", 1))):
                if self.target_x >= 0:
                    difference = self.target_x - self.player_x
                    self.player_x += max(-120.0, min(120.0, difference))
                self.tick += 1
            response.update(observation=self._observation(), events=[], state_hash=self._state_hash())
        elif cmd == "get_state":
            response.update(state={"tick": self.tick, "player_x": self.player_x, "target_x": self.target_x},
                            state_hash=self._state_hash())
        elif cmd == "screenshot":
            response.update(ok=False, error={"kind": "unsupported", "message": "headless"})
        elif cmd != "quit":
            response.update(ok=False, error={"kind": "bad_request", "message": "unknown command"})
        return response
    def close(self) -> None:
        self._closed = True
        try:
            self._listener.close()
        except OSError:
            pass
        self._thread.join(timeout=1.0)
    def __enter__(self) -> FakeGameServer:
        return self
    def __exit__(self, exc_type: object, exc: object, traceback: object) -> None:
        self.close()
