"""Deterministic native battle runs for random, scripted and Nemotron policies.

The CLI deliberately keeps the policy boundary small: policies return ``(action, info)`` and
this module alone injects that action and advances exactly 15 ticks (or the remaining budget).
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
from dataclasses import asdict
from pathlib import Path
from typing import Any, Callable, TextIO

from harness.adapters.godot_native import GodotSession, LaunchConfig, launch
from harness.policies.battle import HOLD_TICKS, make_policy
from harness.protocol import (
    BATTLE_SCENE,
    Action,
    BattleObservation,
    Decision,
    MoveAction,
    ProtocolError,
    ReleaseAction,
)

_REPO_ROOT = Path(__file__).resolve().parents[1]
TraceWriter = TextIO | list[dict[str, Any]] | Callable[[dict[str, Any]], None]


class BattleSeedResult(dict[str, Any]):
    """Dict row with optional attribute access for scenario/test callers."""

    def __getattr__(self, name: str) -> Any:
        try:
            return self[name]
        except KeyError as exc:
            raise AttributeError(name) from exc

    def to_dict(self) -> dict[str, Any]:
        return dict(self)


SeedResult = BattleSeedResult


def parse_seeds(spec: str) -> list[int]:
    """Parse comma-separated seeds and inclusive ranges, preserving order."""
    seeds: list[int] = []
    for part in spec.split(","):
        part = part.strip()
        if not part:
            raise ValueError("empty seed specification")
        if "-" in part[1:]:
            start_text, end_text = part.split("-", 1)
            start, end = int(start_text), int(end_text)
            if end < start:
                raise ValueError(f"descending seed range: {part}")
            values = range(start, end + 1)
        else:
            values = range(int(part), int(part) + 1)
        for value in values:
            if value not in seeds:
                seeds.append(value)
    if not seeds:
        raise ValueError("no seeds")
    return seeds


def _write_trace(writer: TraceWriter, record: dict[str, Any]) -> None:
    if isinstance(writer, list):
        writer.append(record)
    elif callable(writer) and not hasattr(writer, "write"):
        writer(record)
    else:
        writer.write(json.dumps(record, separators=(",", ":")) + "\n")


def _observation_dict(obs: BattleObservation) -> dict[str, Any]:
    return asdict(obs)


def _action_wire(action: Action | None) -> dict[str, Any] | None:
    return None if action is None else action.to_wire()


def _stats(policy: Any) -> dict[str, Any]:
    stats = getattr(policy, "stats", None)
    return stats if isinstance(stats, dict) else {}


def _unpack_decision(value: Any) -> tuple[Action | None, dict[str, Any]]:
    # Accept the POC Decision object too, which makes adapter fixtures convenient, while the
    # battle policies themselves use the brief's compact tuple interface.
    if isinstance(value, Decision):
        action, info = value.action, value.info
    else:
        try:
            action, info = value
        except (TypeError, ValueError) as exc:
            raise ProtocolError("bad_response", "battle policy must return (action, info)") from exc
    if action is not None and not isinstance(action, (MoveAction, ReleaseAction)):
        raise ProtocolError("bad_response", f"invalid battle action: {action!r}")
    if not isinstance(info, dict):
        raise ProtocolError("bad_response", "battle policy info must be an object")
    return action, info


def run_seed(
    session: GodotSession,
    policy: Any,
    seed: int,
    max_ticks: int,
    trace_writer: TraceWriter,
) -> dict[str, Any]:
    """Run one seed and return its JSON-serializable per-seed summary row."""
    if max_ticks < 0:
        raise ValueError("max_ticks must be nonnegative")
    policy.reset(seed)
    stats_before = _stats(policy)
    calls_before = int(stats_before.get("calls", 0))
    obs: BattleObservation = session.reset(seed)  # type: ignore[assignment]
    reset_record: dict[str, Any] = {
        "seed": seed,
        "reset": True,
        "tick_after": obs.tick,
        "observation": _observation_dict(obs),
    }
    get_state = getattr(session, "get_state", None)
    if callable(get_state):
        state, state_hash = get_state()
        reset_record["state"] = state
        reset_record["state_hash"] = state_hash
    _write_trace(trace_writer, reset_record)
    gate_choices: list[dict[str, Any]] = []
    fallbacks = 0
    decisions = 0
    while not obs.over and obs.tick < max_ticks:
        action, info = _unpack_decision(policy.decide(obs))
        hold = min(HOLD_TICKS, max_ticks - obs.tick)
        tick_before = obs.tick
        result = session.step(action, hold)
        obs = result.observation  # type: ignore[assignment]
        if obs.tick != tick_before + hold:
            raise ProtocolError(
                "bad_response",
                f"tick advanced {obs.tick - tick_before}, expected {hold}",
            )
        decisions += 1
        choice = info.get("gate_choice")
        if isinstance(choice, dict):
            gate_choices.append({
                "strip": choice["strip"],
                "label": choice["label"],
                "before": choice["before"],
                "after": choice["after"],
            })
        # Pending records repeat the gate audit for traceability; do not count those repeats
        # as additional model fallbacks.
        if (
            info.get("model_fallback", False) and not info.get("gate_pending", False)
        ) or (isinstance(choice, dict) and info.get("fallback", False)):
            fallbacks += 1
        _write_trace(trace_writer, {
            "seed": seed,
            "i": decisions - 1,
            "decision": decisions - 1,
            "tick_before": tick_before,
            "action": _action_wire(action),
            "hold": hold,
            "tick_after": obs.tick,
            "state_hash": result.state_hash,
            "events": result.events,
            "info": info,
            "observation": _observation_dict(obs),
            "step": {
                "tick_after": obs.tick,
                "state_hash": result.state_hash,
                "events": result.events,
                "observation": _observation_dict(obs),
            },
        })
    calls_after = int(_stats(policy).get("calls", 0))
    gate_decisions = len(gate_choices)
    model_unavailable = False
    if getattr(policy, "name", "") == "decision":
        model_unavailable = (
            fallbacks == gate_decisions and gate_decisions > 0
        ) or (gate_decisions == 0 and not getattr(policy, "api_key", None))
    return BattleSeedResult({
        "seed": seed,
        "waves_cleared": obs.wave,
        "ticks": obs.tick,
        "final_allies": obs.ally_count,
        "kills": obs.kills,
        "gate_choices": gate_choices,
        "fallbacks": fallbacks,
        "calls": max(0, calls_after - calls_before),
        "decisions": decisions,
        "outcome": "completed" if obs.over else "max_ticks",
        "truncated": not obs.over and obs.tick >= max_ticks,
        "survived_to_max": not obs.over and obs.tick >= max_ticks,
        "model_unavailable": model_unavailable,
    })


def _percentile(values: list[float], percent: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    position = (len(ordered) - 1) * percent / 100.0
    lower = int(position)
    upper = min(lower + 1, len(ordered) - 1)
    fraction = position - lower
    return ordered[lower] * (1.0 - fraction) + ordered[upper] * fraction


def build_summary(
    policy_name: str,
    seeds: list[int],
    results: list[dict[str, Any]],
    *,
    max_ticks: int,
    engine: str = "",
    git_sha: str = "unknown",
    policy_stats: dict[str, Any] | None = None,
    wall_time_s: float = 0.0,
) -> dict[str, Any]:
    """Build aggregate metrics without hiding fallback-only seeds."""
    stats = policy_stats or {}
    count = len(results)
    mean_waves = sum(int(row["waves_cleared"]) for row in results) / count if count else 0.0
    mean_kills = sum(int(row["kills"]) for row in results) / count if count else 0.0
    survival = (
        sum(bool(row.get("survived_to_max", False)) for row in results) / count
        if count else 0.0
    )
    unavailable_ids = [int(row["seed"]) for row in results if row.get("model_unavailable")]
    latencies = [
        float(value) for value in stats.get("latencies", [])
        if isinstance(value, (int, float)) and not isinstance(value, bool)
    ]
    totals: dict[str, Any] = {
        "mean_waves_cleared": mean_waves,
        "mean_kills": mean_kills,
        "survival_rate_to_max_ticks": survival,
        "decision_calls": sum(int(row.get("calls", 0)) for row in results),
        "calls": sum(int(row.get("calls", 0)) for row in results),
        "failures": int(stats.get("failures", 0)),
        "fallbacks": sum(int(row.get("fallbacks", 0)) for row in results),
        "latency_p50_ms": _percentile(latencies, 50),
        "latency_p95_ms": _percentile(latencies, 95),
        "model_unavailable_seeds": len(unavailable_ids),
        "model_unavailable_seed_ids": unavailable_ids,
    }
    # Keep the POC runner's seeds/results convention and also expose per-seed rows directly.
    return {
        "policy": policy_name,
        "seeds": seeds,
        "seed_ids": seeds,
        "results": results,
        "per_seed": results,
        "totals": totals,
        **totals,
        "git_sha": git_sha,
        "engine": engine,
        "wall_time_s": wall_time_s,
        "max_ticks": max_ticks,
    }


# --- CLI -----------------------------------------------------------------------------------

def _launch_config(out: Path) -> LaunchConfig:
    return LaunchConfig(run_dir=out / "native", scene=BATTLE_SCENE, headless=True)


def _git_sha() -> str:
    """Return HEAD at launch, marked dirty when tracked game/harness files differ."""
    try:
        head = subprocess.run(
            ["git", "rev-parse", "HEAD"], cwd=_REPO_ROOT,
            capture_output=True, text=True, timeout=5, check=False,
        )
        dirty = subprocess.run(
            ["git", "status", "--porcelain", "--untracked-files=no", "--", "game", "harness"],
            cwd=_REPO_ROOT, capture_output=True, text=True, timeout=5, check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    if head.returncode != 0:
        return "unknown"
    return head.stdout.strip() + ("-dirty" if dirty.stdout.strip() else "")


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--policy", required=True,
        choices=("random", "scripted", "random-gate", "decision", "idle"),
    )
    parser.add_argument("--seeds", required=True, help="comma-separated seeds and inclusive ranges")
    parser.add_argument("--out", required=True)
    parser.add_argument("--max-ticks", type=int, default=12000)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    if args.max_ticks < 0:
        _parser().error("max ticks must be nonnegative")
    try:
        seeds = parse_seeds(args.seeds)
    except ValueError as exc:
        _parser().error(str(exc))
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    git_sha_at_start = _git_sha()
    policy = make_policy(args.policy, seeds[0])
    started = time.perf_counter()
    session: GodotSession | None = None
    results: list[dict[str, Any]] = []
    exit_code = 0
    try:
        session = launch(_launch_config(out))
        with (out / "trace.jsonl").open("w", encoding="utf-8") as trace_writer:
            for seed in seeds:
                results.append(run_seed(session, policy, seed, args.max_ticks, trace_writer))
    except ProtocolError as exc:
        print(f"ERROR {type(exc).__name__}: {exc}", file=sys.stderr)
        exit_code = 1
    except Exception as exc:
        print(f"ERROR {type(exc).__name__}: {exc}", file=sys.stderr)
        exit_code = 1
    finally:
        try:
            if session is not None:
                session.close()
        except Exception as exc:
            print(f"ERROR {type(exc).__name__}: {exc}", file=sys.stderr)
            exit_code = 1
        summary = build_summary(
            args.policy,
            seeds,
            results,
            max_ticks=args.max_ticks,
            engine=getattr(session, "engine", "") if session else "",
            git_sha=git_sha_at_start,
            policy_stats=_stats(policy),
            wall_time_s=time.perf_counter() - started,
        )
        (out / "summary.json").write_text(
            json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )
        totals = summary["totals"]
        print(
            f"SUMMARY policy={args.policy} seeds={len(results)} "
            f"mean_waves_cleared={totals['mean_waves_cleared']:.6f} "
            f"mean_kills={totals['mean_kills']:.6f} "
            f"survival_rate_to_max_ticks={totals['survival_rate_to_max_ticks']:.6f} "
            f"calls={totals['decision_calls']} failures={totals['failures']} "
            f"fallbacks={totals['fallbacks']}"
        )
    # Reaching --max-ticks is a completed bounded comparison run (and is reported as a
    # survival/truncation outcome), not an adapter timeout.  Protocol/adapter timeouts above
    # still set exit_code=1.
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
