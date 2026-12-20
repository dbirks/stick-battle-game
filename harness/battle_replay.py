"""Replay recorded native battle runs and prove identical state-hash sequences.

Input is a ``harness.battle_runner`` output directory: its ``trace.jsonl`` holds, per seed,
a reset line with ``state_hash`` (and optionally ``fixture``) plus step lines with ``action``,
``hold`` and ``state_hash``. Every selected seed is reset in a fresh headless battle session
with the same seed (and fixture when recorded), the reset hash is checked, then each recorded
action is re-sent with its hold ticks and the returned state hash compared to the recorded one.

CLI: ``python -m harness.battle_replay <run_dir> [--seeds 1-3]``
Exit codes: 0 every seed identical, 1 a divergence, 2 a malformed trace, 3 infrastructure failure.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from harness.adapters.godot_native import LaunchConfig, launch
from harness.battle_runner import parse_seeds
from harness.protocol import (
    BATTLE_SCENE,
    MAX_STEP_TICKS,
    MoveAction,
    ReleaseAction,
)

HASH_PREVIEW = 12


class TraceError(Exception):
    """The trace is malformed or does not contain a requested seed."""


def _integer(value: Any, field: str) -> int:
    if type(value) is not int:
        raise TraceError(f"{field} must be an integer")
    return value


def _load_trace(path: Path, selected_seeds: list[int] | None = None) -> dict[int, dict[str, Any]]:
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
        if selected_seeds is not None and seed not in selected_seeds:
            continue
        entry = grouped.setdefault(seed, {"reset": None, "steps": []})
        if record.get("reset") is True:
            if entry["reset"] is not None:
                raise TraceError(f"seed {seed}: duplicate reset record")
            if not isinstance(record.get("state_hash"), str):
                raise TraceError(f"seed {seed}: reset state_hash must be a string")
            if "fixture" in record and not isinstance(record["fixture"], dict):
                raise TraceError(f"seed {seed}: reset fixture must be an object")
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
            entry["steps"].append(record)
    if not grouped:
        raise TraceError(f"no trace records in {path}")
    if selected_seeds is not None:
        for seed in selected_seeds:
            if seed not in grouped:
                raise TraceError(f"seed {seed} is not present in {path}")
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


def replay_seed(seed: int, entry: dict[str, Any], run_dir: Path) -> bool:
    """Replay one seed in a fresh headless battle session; report and return its outcome."""
    reset: dict[str, Any] = entry["reset"]
    steps: list[dict[str, Any]] = entry["steps"]
    fixture = reset.get("fixture")
    session = launch(LaunchConfig(run_dir=run_dir, scene=BATTLE_SCENE, headless=True))
    try:
        session.reset(seed, fixture)
        _state, actual_hash = session.get_state()
        expected_hash: str = reset["state_hash"]
        if actual_hash != expected_hash:
            print(
                f"DIVERGED seed={seed} step=reset expected={expected_hash} actual={actual_hash}"
            )
            return False
        for record in steps:
            action = _action_from_wire(record.get("action"))
            result = session.step(action, record["hold"])
            expected_hash = record["state_hash"]
            if result.state_hash != expected_hash:
                print(
                    f"DIVERGED seed={seed} step={record['i']} "
                    f"expected={expected_hash} actual={result.state_hash}"
                )
                return False
        print(f"IDENTICAL seed={seed} steps={len(steps)} final={expected_hash[:HASH_PREVIEW]}")
        return True
    finally:
        session.close()


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_dir", type=Path, help="harness.battle_runner output directory")
    parser.add_argument(
        "--seeds", help="comma-separated seeds and inclusive ranges; default every trace seed"
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    run_dir = args.run_dir.resolve()
    selected: list[int] | None = None
    if args.seeds:
        try:
            selected = parse_seeds(args.seeds)
        except ValueError as exc:
            _parser().error(str(exc))
    try:
        grouped = _load_trace(run_dir / "trace.jsonl", selected)
    except TraceError as exc:
        print(f"REPLAY trace_error: {exc}", file=sys.stderr)
        return 2
    order = selected if selected is not None else list(grouped)
    out = run_dir / "replay"
    identical = True
    try:
        for seed in order:
            entry = grouped[seed]
            if not replay_seed(seed, entry, out / f"seed{seed}"):
                identical = False
    except TraceError as exc:
        print(f"REPLAY trace_error: {exc}", file=sys.stderr)
        return 2
    except Exception as exc:
        print(f"REPLAY infrastructure_error: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 3
    return 0 if identical else 1


if __name__ == "__main__":
    raise SystemExit(main())