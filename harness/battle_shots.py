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
_KIND = {0: "grunt", 1: "brute", 2: "giant", 3: "boss", 4: "gunner", 5: "shield", 6: "bomber"}
_WEAPON = {0: "rifle", 1: "rapid", 2: "spread", 3: "heavy", 4: "laser", 5: "rocket"}
_BOSS_MAX_HP = 3000  # KIND_HP[BOSS] (docs/contracts/battle.md); scaled per wave below (ADR-0020)


def truth(state: dict) -> dict:
    """What a correct HUD shows for this canonical state."""
    groups = []
    for g in state["groups"]:
        kind = g["kind"]
        groups.append({
            "id": g["id"],
            "count": len(g["soldiers"]),
            "z_m": g["z"] / 1000,
            "x_m": round(g["x"] / 1000, 3),
            "kind": _KIND.get(kind, str(kind)),
            "hp_total": sum(s[3] for s in g["soldiers"]),
        })
    boss_soldiers = [s for g in state["groups"] if g["kind"] == 3 for s in g["soldiers"]]
    boss_hp = {"hp": sum(s[3] for s in boss_soldiers), "max_hp": sum(len(g["soldiers"]) * _BOSS_MAX_HP * (100 + 10 * max(g["wave"] - 1, 0)) // 100
                              for g in state["groups"] if g["kind"] == 3)} \
        if boss_soldiers else None
    pickups = [
        {"id": p[0], "z_m": p[1] / 1000, "x0_m": p[2] / 1000, "x1_m": p[3] / 1000,
         "weapon": _WEAPON.get(p[4], str(p[4]))}
        for p in sorted(state["pickups"], key=lambda p: p[1])
    ]
    # The truth JSON is flat (there is no nested state section), so expose Blitz
    # shell and FRENZY facts at the top level as well.
    shells = sorted(state.get("shells", []), key=lambda row: row[0])
    return {
        "tick": state["tick"],
        "ally_count": len(state["allies"]),
        "groups": groups,
        "wave_label": f"Wave {state['wave'] + 1}",
        "kills": state["kills"],
        "weapon": _WEAPON.get(state["weapon"], str(state["weapon"])),
        "weapon_ticks": state["weapon_ticks"],
        "pickups": pickups,
        "shells": {
            "count": len(shells),
            "items": [
                {"id": row[0], "x_m": round(row[1] / 1000, 3), "z_m": row[2] / 1000,
                 "fuse": row[3], "owner": row[4]}
                for row in shells
            ],
        },
        "frenzy": state.get("frenzy_ticks", 0) > 0,
        "boss_hp": boss_hp,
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
    ap.add_argument("--fixture", type=Path, default=None,
                    help="JSON fixture file passed to the session reset instead of a pure seeded run")
    args = ap.parse_args(argv)
    fixture: dict | None = None
    if args.fixture is not None:
        fixture = json.loads(args.fixture.read_text())
    out = args.out.resolve()  # the game only writes screenshots inside the run dir
    out.mkdir(parents=True, exist_ok=True)
    targets = sorted(int(t) for t in args.ticks.split(","))
    real = LaunchConfig(run_dir=out).godot_bin
    godot = real if os.environ.get("DISPLAY") else _render_wrapper(out, real)
    policy = make_policy(args.policy, args.seed)
    with launch(LaunchConfig(run_dir=out, scene=BATTLE_SCENE, headless=False, godot_bin=godot)) as session:
        policy.reset(args.seed)
        obs = session.reset(args.seed, fixture=fixture)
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
