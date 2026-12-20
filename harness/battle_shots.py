"""Rendered battle screenshots paired with the simulation's exact counts, for visual review.

Plays the scripted battle policy in a rendered (Xvfb) native Godot and, at each requested tick,
saves `shot-<tick>.png` and `shot-<tick>.json` holding what the HUD must show: ally count,
each enemy group's count, wave (1-based), kills, and each visible strip's panel labels.

    uv run --project harness python -m harness.battle_shots --seed 1 --ticks 600,1500,2400 --out artifacts/shots
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

from harness.adapters.godot_native import LaunchConfig, launch
from harness.policies.battle import make_policy
from harness.protocol import BATTLE_SCENE, MAX_STEP_TICKS
from harness.scenario import _render_wrapper

_LABEL = {"add": "+", "sub": "-", "mul": "x", "div": "/"}


def truth(state: dict) -> dict:
    """What a correct HUD shows for this canonical state."""
    return {
        "tick": state["tick"],
        "ally_count": len(state["allies"]),
        "groups": [{"id": g["id"], "count": len(g["soldiers"]), "z_m": g["z"] / 1000} for g in state["groups"]],
        "wave_label": f"Wave {state['wave'] + 1}",
        "kills": state["kills"],
        # Every strip on track, nearest first; "crossed" ones are behind or under the allies.
        "strips": [
            {"id": s["id"], "z_m": s["z"] / 1000, "crossed": s["ally_crossed"],
             "panels": [f"{_LABEL[p[2]]}{p[3]}" for p in s["panels"]]}
            for s in sorted(state["strips"], key=lambda s: s["z"])
        ],
        "phase": state["phase"],
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--ticks", default="600,1500,2400")
    ap.add_argument("--policy", default="scripted")
    ap.add_argument("--out", type=Path, default=Path("artifacts/shots"))
    args = ap.parse_args(argv)
    out = args.out.resolve()  # the game only writes screenshots inside the run dir
    out.mkdir(parents=True, exist_ok=True)
    targets = sorted(int(t) for t in args.ticks.split(","))
    real = LaunchConfig(run_dir=out).godot_bin
    godot = real if os.environ.get("DISPLAY") else _render_wrapper(out, real)
    policy = make_policy(args.policy, args.seed)
    with launch(LaunchConfig(run_dir=out, scene=BATTLE_SCENE, headless=False, godot_bin=godot)) as session:
        policy.reset(args.seed)
        obs = session.reset(args.seed)
        tick = 0
        for target in targets:
            while tick < target and not obs.over:
                action, _info = policy.decide(obs)
                n = min(15, target - tick, MAX_STEP_TICKS)
                obs = session.step(action, n).observation
                tick = obs.tick
            state, _hash = session.get_state()
            png = session.screenshot(out / f"shot-{tick:05d}.png")
            (out / f"shot-{tick:05d}.json").write_text(json.dumps(truth(state), indent=2))
            print(f"SHOT {png} allies={len(state['allies'])} groups={[len(g['soldiers']) for g in state['groups']]}")
            if obs.over:
                break
    return 0


if __name__ == "__main__":
    sys.exit(main())
