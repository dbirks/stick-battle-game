#!/usr/bin/env python3
"""Small standard-library smoke client for the development harness bridge."""

from __future__ import annotations

import json
import os
import socket
import sys
from typing import BinaryIO


def check(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def request(stream: BinaryIO, payload: dict[str, object]) -> dict[str, object]:
    stream.write((json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8"))
    stream.flush()
    line = stream.readline()
    if not line:
        raise RuntimeError(f"connection closed before response to {payload.get('cmd')}")
    response = json.loads(line)
    print(json.dumps(response, sort_keys=True, separators=(",", ":")))
    check(isinstance(response, dict), "response is not an object")
    return response


def expect_ok(response: dict[str, object], command: str) -> None:
    check(response.get("ok") is True, f"{command} failed: {response}")


def expect_error(response: dict[str, object], kind: str) -> None:
    error = response.get("error")
    check(response.get("ok") is False, f"expected {kind} error, got {response}")
    check(isinstance(error, dict) and error.get("kind") == kind, f"wrong error: {response}")


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(f"usage: {argv[0]} PORT (set SBG_HARNESS_TOKEN)", file=sys.stderr)
        return 2
    try:
        port = int(argv[1])
        token = os.environ.get("SBG_HARNESS_TOKEN", "")
        check(1024 <= port <= 65535 and bool(token), "invalid port or token")
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as sock:
            sock.settimeout(5.0)
            with sock.makefile("rwb") as stream:
                hello = request(stream, {"id": 1, "cmd": "hello", "token": token})
                expect_ok(hello, "hello")
                check(hello.get("protocol") == 1, "wrong protocol")

                reset = request(stream, {"id": 2, "cmd": "reset", "seed": 3, "fixture": {"spawn_xs": [2500]}})
                expect_ok(reset, "reset")

                step = request(stream, {"id": 3, "cmd": "step", "action": {"kind": "move", "target_x": 0.25}, "ticks": 120})
                expect_ok(step, "step")
                observation = step.get("observation")
                check(isinstance(observation, dict) and observation.get("score") == 1, f"expected score 1: {step}")

                state = request(stream, {"id": 4, "cmd": "get_state"})
                expect_ok(state, "get_state")
                canonical = state.get("state")
                check(isinstance(canonical, dict) and canonical.get("score") == 1, f"expected canonical score 1: {state}")
                check(abs(float(canonical.get("player_x", -1)) - 2500) <= 1, f"wrong target mapping: {state}")

                observe = request(stream, {"id": 5, "cmd": "observe"})
                expect_ok(observe, "observe")

                bad_step = request(stream, {"id": 6, "cmd": "step", "action": None, "ticks": 0})
                expect_error(bad_step, "bad_request")

                unknown = request(stream, {"id": 7, "cmd": "not_a_command"})
                expect_error(unknown, "unsupported")

                quit_response = request(stream, {"id": 8, "cmd": "quit"})
                expect_ok(quit_response, "quit")
        return 0
    except (OSError, ValueError, RuntimeError, AssertionError, json.JSONDecodeError) as exc:
        print(f"SMOKE FAIL: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
