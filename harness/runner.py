"""Deterministic policy runs and auditable traces for the native game adapter.

Exit codes:

| Code | Meaning |
| --- | --- |
| 0 | every seed completed |
| 1 | a seed timed out, failed an assertion, or failed its policy |
| 2 | infrastructure or summary failure |
"""

from __future__ import annotations

import argparse
import json
import os
import shlex
import subprocess
import sys
import time
from collections import Counter
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any, TextIO

from harness.adapters.godot_native import GodotSession, LaunchConfig, launch
from harness.policies.base import Policy
from harness.policies.decision import DecisionPolicy
from harness.policies.random_policy import RandomPolicy
from harness.policies.scripted import ScriptedPolicy
from harness.protocol import (
    POC_SCENE,
    COLLECTIBLES_PER_RUN,
    MAX_STEP_TICKS,
    Decision,
    MoveAction,
    Observation,
    ProtocolError,
    ReleaseAction,
)

_REPO_ROOT = Path(__file__).resolve().parents[1]
TraceWriter = TextIO | list[dict[str, Any]] | Callable[[dict[str, Any]], None]


@dataclass
class SeedResult:
    """The public, JSON-serializable result of one seed."""

    seed: int
    score: int
    misses: int
    outcome: str
    ticks: int
    decisions: int
    fallback_decisions: int
    model_unavailable: bool = False
    details: dict[str, Any] | None = None

    def to_dict(self) -> dict[str, Any]:
        result: dict[str, Any] = {
            "seed": self.seed,
            "score": self.score,
            "misses": self.misses,
            "outcome": self.outcome,
            "ticks": self.ticks,
            "decisions": self.decisions,
            "fallback_decisions": self.fallback_decisions,
        }
        if self.model_unavailable:
            result["model_unavailable"] = True
        if self.details is not None:
            result["details"] = self.details
        return result

    def __getitem__(self, key: str) -> Any:
        """Allow dict-style inspection without giving up typed attributes."""
        return getattr(self, key)


def _write_trace(writer: TraceWriter, record: dict[str, Any]) -> None:
    if isinstance(writer, list):
        writer.append(record)
        return
    if callable(writer) and not hasattr(writer, "write"):
        writer(record)
        return
    writer.write(json.dumps(record, separators=(",", ":")) + "\n")  # type: ignore[union-attr]


def _error_details(exc: Exception) -> dict[str, str]:
    return {"type": type(exc).__name__, "message": str(exc)}


def _fallback_count(policy: Policy) -> int:
    stats = getattr(policy, "stats", None)
    if isinstance(stats, dict) and type(stats.get("fallbacks")) is int:
        return stats["fallbacks"]
    return -1


def _reset_session(
    session: GodotSession, seed: int, trace_writer: TraceWriter
) -> Observation:
    observation = session.reset(seed)
    state, state_hash = session.get_state()
    _write_trace(trace_writer, {
        "seed": seed, "reset": True, "tick_after": 0,
        "state_hash": state_hash, "state": state,
    })
    return observation


def _make_result(
    policy_name: str,
    seed: int,
    observation: Any,
    outcome: str,
    decisions: int,
    fallbacks: int,
    details: dict[str, Any] | None = None,
) -> SeedResult:
    return SeedResult(
        seed=seed,
        score=observation.score,
        misses=observation.misses,
        outcome=outcome,
        ticks=observation.tick,
        decisions=decisions,
        fallback_decisions=fallbacks,
        model_unavailable=policy_name.startswith("decision") and fallbacks > 0,
        details=details,
    )


def _invariant_error(
    *,
    index: int,
    tick_before: int,
    hold: int,
    observation: Any,
    previous_score: int,
    initial_score: int,
    initial_misses: int,
    collect_events: int,
    miss_events: int,
) -> dict[str, Any] | None:
    """Check game invariants without using policy-provided information."""
    obs = observation
    counts = (obs.score, obs.misses, obs.remaining, obs.tick)
    if any(value < 0 for value in counts):
        return {"invariant": "nonnegative_counts", "index": index, "observation": {
            "score": obs.score, "misses": obs.misses, "remaining": obs.remaining, "tick": obs.tick
        }}
    if obs.tick != tick_before + hold:
        return {
            "invariant": "tick_advance", "index": index,
            "expected": tick_before + hold, "actual": obs.tick,
        }
    if obs.score + obs.misses + obs.remaining != COLLECTIBLES_PER_RUN:
        return {
            "invariant": "collectible_accounting", "index": index,
            "expected": COLLECTIBLES_PER_RUN,
            "actual": obs.score + obs.misses + obs.remaining,
        }
    if obs.score < previous_score:
        return {
            "invariant": "score_monotonic", "index": index,
            "previous": previous_score, "actual": obs.score,
        }
    expected_collects = obs.score - initial_score
    expected_misses = obs.misses - initial_misses
    if collect_events != expected_collects or miss_events != expected_misses:
        return {
            "invariant": "resolution_events", "index": index,
            "expected": {"collect": expected_collects, "miss": expected_misses},
            "actual": {"collect": collect_events, "miss": miss_events},
        }
    return None


def run_seed(
    session: GodotSession,
    policy: Policy,
    seed: int,
    max_ticks: int,
    trace_writer: TraceWriter,
    *,
    screenshot_every: int = 0,
    shots_dir: Path | None = None,
) -> SeedResult:
    """Run one seed, writing reset and per-decision records to ``trace_writer``."""
    if max_ticks < 0:
        raise ValueError("max_ticks must be nonnegative")
    policy_name = getattr(policy, "name", policy.__class__.__name__)
    observation: Any = None
    decisions = 0
    fallbacks = 0
    fallback_before = _fallback_count(policy)
    try:
        policy.reset(seed)
    except Exception as exc:  # Policy failures are not engine infrastructure failures.
        observation = _reset_session(session, seed, trace_writer)
        return _make_result(policy_name, seed, observation, "policy_failed", 0, 0,
                            {"phase": "reset", "error": _error_details(exc)})
    observation = _reset_session(session, seed, trace_writer)
    initial_score = observation.score
    initial_misses = observation.misses
    previous_score = initial_score
    collect_events = 0
    miss_events = 0
    while not observation.over and observation.tick < max_ticks:
        index = decisions
        try:
            decision = policy.decide(observation)
        except Exception as exc:
            return _make_result(policy_name, seed, observation, "policy_failed", decisions,
                                fallbacks, {"phase": "decide", "index": index,
                                            "error": _error_details(exc)})
        if not isinstance(decision, Decision) or not isinstance(decision.info, dict):
            return _make_result(policy_name, seed, observation, "policy_failed", decisions,
                                fallbacks, {"phase": "decide", "index": index,
                                            "error": {"type": "InvalidDecision",
                                                      "message": "expected Decision with dict info"}})
        hold = decision.hold_ticks
        if type(hold) is not int or not 1 <= hold <= MAX_STEP_TICKS:
            return _make_result(policy_name, seed, observation, "policy_failed", decisions,
                                fallbacks, {"phase": "decide", "index": index,
                                            "error": {"type": "InvalidHold",
                                                      "message": f"invalid hold: {hold!r}"}})
        action = decision.action
        if action is not None and not isinstance(action, (MoveAction, ReleaseAction)):
            return _make_result(policy_name, seed, observation, "policy_failed", decisions,
                                fallbacks, {"phase": "decide", "index": index,
                                            "error": {"type": "InvalidAction",
                                                      "message": f"invalid action: {action!r}"}})
        fallback_after = _fallback_count(policy)
        if fallback_after >= 0 and fallback_before >= 0:
            fallbacks += fallback_after - fallback_before
            fallback_before = fallback_after
        elif decision.info.get("source") == "fallback":
            fallbacks += 1
        tick_before = observation.tick
        action_wire = None if action is None else action.to_wire()
        result = session.step(action, hold)  # Engine ProtocolError intentionally propagates.
        observation = result.observation
        decisions += 1
        collect_events += sum(event.get("type") == "collect" for event in result.events)
        miss_events += sum(event.get("type") == "miss" for event in result.events)
        violation = _invariant_error(
            index=index, tick_before=tick_before, hold=hold, observation=observation,
            previous_score=previous_score, initial_score=initial_score,
            initial_misses=initial_misses, collect_events=collect_events,
            miss_events=miss_events,
        )
        record: dict[str, Any] = {
            "seed": seed, "i": index, "tick_before": tick_before,
            "action": action_wire, "hold": hold, "tick_after": observation.tick,
            "state_hash": result.state_hash, "score": observation.score,
            "misses": observation.misses, "events": result.events, "info": decision.info,
        }
        if violation is None:
            # Canonical state makes divergence diagnostics possible, not just hash comparison.
            state, _state_hash = session.get_state()
            record["state"] = state
        else:
            record["invariant_error"] = violation
        _write_trace(trace_writer, record)
        if violation is not None:
            return _make_result(policy_name, seed, observation, "assertion_failed", decisions,
                                fallbacks, violation)
        previous_score = observation.score
        if screenshot_every > 0 and shots_dir is not None and (index + 1) % screenshot_every == 0:
            shots_dir.mkdir(parents=True, exist_ok=True)
            session.screenshot(shots_dir / f"seed{seed}-{index}.png")
    outcome = "completed" if observation.over else "timeout"
    return _make_result(policy_name, seed, observation, outcome, decisions, fallbacks)


def _percentile(values: list[float], percent: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    position = (len(ordered) - 1) * percent / 100.0
    lower = int(position)
    upper = min(lower + 1, len(ordered) - 1)
    fraction = position - lower
    return ordered[lower] * (1.0 - fraction) + ordered[upper] * fraction


def _result_dict(result: SeedResult | dict[str, Any]) -> dict[str, Any]:
    return result.to_dict() if isinstance(result, SeedResult) else dict(result)


def build_summary(
    policy_name: str,
    seeds: list[int],
    results: list[SeedResult | dict[str, Any]],
    *,
    engine: str = "",
    git_sha: str = "unknown",
    wall_time_s: float = 0.0,
    policy_stats: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Build aggregate metrics from completed seed results."""
    rows = [_result_dict(result) for result in results]
    total_score = sum(int(row["score"]) for row in rows)
    total_collectibles = len(rows) * COLLECTIBLES_PER_RUN
    outcomes = Counter(str(getattr(row["outcome"], "value", row["outcome"])) for row in rows)
    summary: dict[str, Any] = {
        "policy": policy_name,
        "seeds": seeds,
        "results": rows,
        "catch_rate": total_score / total_collectibles if total_collectibles else 0.0,
        "mean_score": total_score / len(rows) if rows else 0.0,
        "outcomes": dict(sorted(outcomes.items())),
        "engine": engine,
        "git_sha": git_sha,
        "wall_time_s": wall_time_s,
    }
    if policy_name.startswith("decision"):
        stats = policy_stats or {}
        latencies = [
            float(value) for value in stats.get("latencies", [])
            if isinstance(value, (int, float)) and not isinstance(value, bool)
        ]
        model_rows = [
            row for row in rows if int(row.get("fallback_decisions", 0)) == 0
        ]
        model_unavailable_seeds = sum(
            1
            for row in rows
            if row.get("model_unavailable", False)
            or int(row.get("fallback_decisions", 0)) > 0
        )
        model_catch_rate = (
            sum(int(row["score"]) for row in model_rows)
            / (len(model_rows) * COLLECTIBLES_PER_RUN)
            if model_rows
            else None
        )
        summary.update({
            "calls": int(stats.get("calls", 0)),
            "failures": int(stats.get("failures", 0)),
            "fallbacks": int(stats.get("fallbacks", 0)),
            "latency_p50_ms": _percentile(latencies, 50),
            "latency_p95_ms": _percentile(latencies, 95),
            "model_unavailable_seeds": model_unavailable_seeds,
            "model_catch_rate": model_catch_rate,
        })
    return summary


def _git_sha() -> str:
    """HEAD at the time of the call, suffixed -dirty when tracked files under game/ or harness/ differ."""
    try:
        head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=_REPO_ROOT,
                              capture_output=True, text=True, timeout=5, check=False)
        dirty = subprocess.run(["git", "status", "--porcelain", "--untracked-files=no", "--", "game", "harness"],
                               cwd=_REPO_ROOT, capture_output=True, text=True, timeout=5, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    if head.returncode != 0:
        return "unknown"
    return head.stdout.strip() + ("-dirty" if dirty.stdout.strip() else "")


def _make_policy(name: str, seeds: list[int]) -> Policy:
    if name == "random":
        return RandomPolicy(seeds[0])
    if name == "scripted":
        return ScriptedPolicy()
    if name == "decision":
        return DecisionPolicy()
    if name == "decision-raw":
        return DecisionPolicy(variant="raw")
    raise ValueError(f"unknown policy: {name}")


def _render_wrapper(out: Path, real_godot: Path) -> Path:
    wrapper = out / "godot-xvfb.sh"
    wrapper.write_text(
        "#!/bin/sh\n"
        "exec xvfb-run -a -s '-screen 0 1280x1024x24' "
        + shlex.quote(str(real_godot)) + ' "$@"\n',
        encoding="utf-8",
    )
    wrapper.chmod(0o755)
    return wrapper


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--policy", required=True, choices=("random", "scripted", "decision", "decision-raw")
    )
    parser.add_argument("--seeds", required=True, help="comma-separated seeds and inclusive ranges")
    parser.add_argument("--out", required=True)
    parser.add_argument("--rendered", action="store_true")
    parser.add_argument("--screenshot-every-decisions", type=int, default=0)
    parser.add_argument(
        "--max-ticks", type=int, default=3000,
        help="bound each seed; reaching it is a timeout and exits 1",
    )
    return parser


def parse_seeds(spec: str) -> list[int]:
    """Parse ``1-3,7`` into an ordered, duplicate-free seed list."""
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


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    if args.max_ticks < 0 or args.screenshot_every_decisions < 0:
        _parser().error("tick and screenshot counts must be nonnegative")
    try:
        seeds = parse_seeds(args.seeds)
    except ValueError as exc:
        _parser().error(str(exc))
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    policy = _make_policy(args.policy, seeds)
    config = LaunchConfig(run_dir=out, scene=POC_SCENE, headless=not args.rendered)
    if args.rendered and not os.environ.get("DISPLAY"):
        config = LaunchConfig(
            run_dir=out, scene=POC_SCENE, headless=False, godot_bin=_render_wrapper(out, config.godot_bin)
        )
    shots_dir = out / "shots" if args.rendered and args.screenshot_every_decisions else None
    started = time.perf_counter()
    git_sha_at_start = _git_sha()  # the code that runs is the code at launch, not at the end
    session: GodotSession | None = None
    results: list[SeedResult] = []
    exit_code = 0
    try:
        session = launch(config)
        with (out / "trace.jsonl").open("w", encoding="utf-8") as trace_writer:
            for seed in seeds:
                result = run_seed(
                    session, policy, seed, args.max_ticks, trace_writer,
                    screenshot_every=args.screenshot_every_decisions, shots_dir=shots_dir,
                )
                results.append(result)
    except ProtocolError as exc:
        print(f"INFRASTRUCTURE {type(exc).__name__}: {exc}", file=sys.stderr)
        exit_code = 2
    except Exception as exc:
        print(f"INFRASTRUCTURE {type(exc).__name__}: {exc}", file=sys.stderr)
        exit_code = 2
    finally:
        if session is not None:
            session.close()
        try:
            summary = build_summary(
                args.policy, seeds, results, engine=getattr(session, "engine", "") if session else "",
                git_sha=git_sha_at_start, wall_time_s=time.perf_counter() - started,
                policy_stats=getattr(policy, "stats", None),
            )
            (out / "summary.json").write_text(
                json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8"
            )
            model_summary = ""
            if args.policy.startswith("decision"):
                model_catch_rate = summary["model_catch_rate"]
                model_catch_rate_text = (
                    "null" if model_catch_rate is None else f"{model_catch_rate:.6f}"
                )
                model_summary = (
                    f" model_unavailable_seeds={summary['model_unavailable_seeds']}"
                    f" model_catch_rate={model_catch_rate_text}"
                )
            print(
                f"SUMMARY policy={args.policy} seeds={len(seeds)} "
                f"catch_rate={summary['catch_rate']:.6f} mean_score={summary['mean_score']:.3f} "
                f"outcomes={json.dumps(summary['outcomes'], sort_keys=True)}"
                f"{model_summary} "
                f"wall_time_s={summary['wall_time_s']:.3f}"
            )
        except Exception as exc:
            print(f"INFRASTRUCTURE could not write summary: {exc}", file=sys.stderr)
            exit_code = 2
    if exit_code == 0 and any(result.outcome != "completed" for result in results):
        exit_code = 1
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
