"""Replay recorded native-adapter actions and verify canonical state hashes."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from harness.adapters.godot_native import LaunchConfig, launch
from harness.protocol import MAX_STEP_TICKS, POC_SCENE, MoveAction, ProtocolError, ReleaseAction


class TraceError(Exception):
    """The trace is malformed or does not contain a requested seed."""


def _integer(value: Any, field: str) -> int:
    if type(value) is not int:
        raise TraceError(f"{field} must be an integer")
    return value


def _load_trace(path: Path, selected_seed: int | None = None) -> dict[int, dict[str, Any]]:
    """Group reset and step records by seed, preserving their original order."""
    grouped: dict[int, dict[str, Any]] = {}
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise TraceError(f"could not read {path}: {exc}") from exc
    for line_number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError as exc:
            raise TraceError(f"line {line_number}: invalid JSON") from exc
        if not isinstance(record, dict):
            raise TraceError(f"line {line_number}: record must be an object")
        seed = _integer(record.get("seed"), f"line {line_number} seed")
        if selected_seed is not None and seed != selected_seed:
            continue
        entry = grouped.setdefault(seed, {"reset": None, "steps": []})
        if record.get("reset") is True:
            if entry["reset"] is not None:
                raise TraceError(f"seed {seed}: duplicate reset record")
            if not isinstance(record.get("state_hash"), str):
                raise TraceError(f"seed {seed}: reset state_hash must be a string")
            if "state" in record and not isinstance(record["state"], dict):
                raise TraceError(f"seed {seed}: reset state must be an object")
            entry["reset"] = record
        else:
            if not isinstance(record.get("state_hash"), str):
                raise TraceError(f"seed {seed}: step state_hash must be a string")
            _integer(record.get("i"), f"seed {seed} i")
            hold = _integer(record.get("hold"), f"seed {seed} hold")
            if not 1 <= hold <= MAX_STEP_TICKS:
                raise TraceError(f"seed {seed}: invalid hold {hold}")
            if record.get("action") is not None and not isinstance(record.get("action"), dict):
                raise TraceError(f"seed {seed}: action must be an object or null")
            if "state" in record and not isinstance(record["state"], dict):
                raise TraceError(f"seed {seed}: step state must be an object")
            entry["steps"].append(record)
    if not grouped:
        raise TraceError(f"no trace records in {path}")
    if selected_seed is not None and selected_seed not in grouped:
        raise TraceError(f"seed {selected_seed} is not present in {path}")
    for seed, entry in grouped.items():
        if entry["reset"] is None:
            raise TraceError(f"seed {seed}: missing reset record")
    return grouped


def _action_from_wire(raw: Any) -> MoveAction | ReleaseAction | None:
    if raw is None:
        return None
    if not isinstance(raw, dict):
        raise TraceError("action must be an object or null")
    kind = raw.get("kind")
    if kind == "release":
        return ReleaseAction()
    if kind != "move":
        raise TraceError(f"unknown action kind: {kind!r}")
    target = raw.get("target_x")
    if isinstance(target, bool) or not isinstance(target, (int, float)):
        raise TraceError("move target_x must be a number")
    try:
        return MoveAction(target_x=float(target))
    except ValueError as exc:
        raise TraceError(str(exc)) from exc


def _state_diff(expected: dict[str, Any] | None, actual: dict[str, Any]) -> dict[str, Any]:
    expected = expected or {}
    keys = sorted(set(expected) | set(actual))
    return {
        key: {
            "expected": expected.get(key, "<missing>"),
            "got": actual.get(key, "<missing>"),
        }
        for key in keys
        if key not in expected or key not in actual or expected[key] != actual[key]
    }


def _print_divergence(
    seed: int, index: Any, expected_hash: str, got_hash: str,
    expected_state: dict[str, Any] | None, actual_state: dict[str, Any],
) -> None:
    print(
        f"REPLAY seed={seed} divergence index={index} "
        f"expected={expected_hash} got={got_hash}"
    )
    print("EXPECTED_STATE " + json.dumps(expected_state, sort_keys=True, separators=(",", ":")))
    print("GOT_STATE " + json.dumps(actual_state, sort_keys=True, separators=(",", ":")))
    print("STATE_DIFF " + json.dumps(_state_diff(expected_state, actual_state), sort_keys=True))


def replay_seed(seed: int, entry: dict[str, Any], run_dir: Path) -> bool:
    """Replay one seed in a fresh headless session and report its first divergence."""
    reset = entry["reset"]
    steps: list[dict[str, Any]] = entry["steps"]
    session = launch(LaunchConfig(run_dir=run_dir, scene=POC_SCENE, headless=True))
    try:
        session.reset(seed)
        actual_state, actual_hash = session.get_state()
        if actual_hash != reset["state_hash"]:
            _print_divergence(
                seed, "reset", reset["state_hash"], actual_hash, reset.get("state"), actual_state
            )
            return False
        for record in steps:
            action = _action_from_wire(record.get("action"))
            result = session.step(action, record["hold"])
            if result.state_hash != record["state_hash"]:
                actual_state, _actual_hash = session.get_state()
                _print_divergence(
                    seed, record["i"], record["state_hash"], result.state_hash,
                    record.get("state"), actual_state,
                )
                return False
        print(f"REPLAY seed={seed} steps={len(steps)} identical")
        return True
    finally:
        session.close()


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--seed", type=int)
    parser.add_argument("--out", type=Path)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    trace_path = args.trace.resolve()
    try:
        grouped = _load_trace(trace_path, args.seed)
        out = (args.out or trace_path.parent / "replay").resolve()
        multiple = len(grouped) > 1
        identical = True
        for seed, entry in grouped.items():
            run_dir = out / f"seed{seed}" if multiple else out
            if not replay_seed(seed, entry, run_dir):
                identical = False
        return 0 if identical else 1
    except (TraceError, ProtocolError, OSError, ValueError) as exc:
        print(f"REPLAY infrastructure_error: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
