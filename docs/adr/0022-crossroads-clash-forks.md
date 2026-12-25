# ADR-0022: Crossroads: clashes that stop the road, merged hordes, route forks

- Status: Accepted
- Date: 2026-12-24
- Owner / reviewers: orchestrator (Claude Code); second opinion agy (Gemini Neon); pi workers (qwen4, mistral-5-nano) for view, HUD, audio and harness
- Related tasks, decisions and implementation commits: owner feedback 2026-12-24 on v5 (see Context); builds on ADR-0021 (blitz), ADR-0015 (SoA), ADR-0020 (difficulty)
- Supersedes / superseded by: extends ADR-0021; plain fixtures (no `blitz`) keep every v5 rule
- Implementation verification: Verified at 242b3a4 ([report](../evidence/battle-v6-report.md))

## Context and problem

Owner feedback on v5 (2026-12-24):

1. "Add some variations to the pathing, so you're not just on one path ... make it so you actually have to strategize and make choices."
2. "When you meet another opponent, make the road stop, so you have to battle it out."
3. "When another group swarms over them, the two groups get combined and you see just one message and one count."
4. "I always die in level nine ... my group meets up with another group and they just stand there, forever, shooting each other for 45 seconds."

Measured on v5 (`scripted`, seeds 1-6, 30,000 ticks): engagements last a median of 386 ticks for grunt
hordes, p90 1,243 and a max of 2,956 ticks (49 s). Giants: median 773, max 2,876. Cause: in an engagement
only the ally front row (at most 14) fights in melee and rows 2-4 shoot; the other hundreds of allies stand
idle, so a 1,000-strong army fights like 56 soldiers. The enemy side is limited the same way, so a fight is
two 14-wide lines trading slowly. Enemy hordes also grow through gates (one giant became twelve).

## Options considered

- **A. Wider melee (pair every row).** Still capped by the enemy front width; keeps the slow line trade.
- **B. Crowd-runner subtraction (counts cancel 1:1 at contact).** Instant and readable but throws away kinds, hp growth and the melee spectacle.
- **C. Clash: the whole army pushes (pooled attrition), chosen.** Every soldier of both sides contributes damage per tick to a pool that kills the other side front-first. Bigger armies win fast with proportional losses (square-law-like), kinds keep their weight through a per-kind clash damage table, and the existing per-pair melee stays as the visible front.
- **Forks: a separate map/route screen** was rejected: it breaks the one-finger flow. Forks are in-world, steered like a gate.

## Decision and rationale

Blitz games only (generated games, or a fixture with `"blitz": true`). Integer, deterministic, one implementation in the simulation.

1. **Clash.** While a blitz group is engaged, each tick every ally adds `CLASH_ALLY` (centi-hp; x3/2 in FRENZY) to an ally pool, and every engaged enemy soldier adds `KIND_CLASH[kind]` to an enemy pool. The ally pool damages the earliest engaged group's soldiers in slot order (front first); the enemy pool damages allies in slot order. Remainders carry in the state (`clash_pool`). Melee pairs and front-rank fire continue on top.
2. **The road stops.** `BattleState.clashing()` is true while any blitz group is engaged. While clashing, strips and pickups do not move, the scenery stops (the view reads `road_speed()`), and the wave clock (`wave_tick`, spawning) pauses. Already spawned groups keep charging and can join the clash.
3. **Merge.** A blitz group that engages while another group is engaged joins the earliest engaged group: its soldiers move into that group (ids, hp, kind kept), it emits `merge {into, from, count}` instead of `engage`, and the wave bookkeeping keeps tracking the merged group. The merged group takes the larger formation size. One badge, one count, one callout.
4. **Forks (Crossroads).** From wave 1, each generated blitz wave starts with a fork: a strip of 2 route signs (3 from wave 4) drawn from SAFE, RICH, ARMORY, AMBUSH, BOUNTY. The wave's enemies and gates are generated only when the army crosses the fork, by the side it is on, with that route's modifiers:
   - SAFE: 60 % enemy budget, one strip fewer, no gunners.
   - RICH: 125 % budget, two extra strips, one golden.
   - ARMORY: a guaranteed heavy or spread pickup early; double brutes.
   - AMBUSH: 150 % budget, an extra gunner group; the streak starts at FRENZY_STREAK - 1.
   - BOUNTY: a boss leads the wave; killing it adds allies (`BOUNTY_ALLIES`).
   The route also tints the world (view-only theme) so each path looks different.
5. **Softer ramp.** Retuned with the ladder after 1-4 (HP growth, budget), so wave 9 is not a wall.

## Consequences and risks

- New canonical keys only when non-default (`clash_pool`, `fork`, `route`), so plain fixtures and their hashes are unchanged; blitz fixtures and replays get new hashes.
- Clash changes balance a lot; the ladder must be rerun and the constants tuned.
- Merged groups can exceed GROUP_CAP (bounded by MAX_ALIVE_ENEMIES); view/HUD must accept mixed kinds in one group (crowd already draws per-soldier kind).
- Workers own view (fork signs, themes), HUD (clash meter, merge/route callouts) and harness (observation, scripted route choice).

## Verification and acceptance criteria

- Unit tests for clash pools, road stop, merge bookkeeping, fork crossing and each route modifier; a scenario per feature with hand arithmetic.
- Ladder (6 seeds): no engagement over 600 ticks; p90 under 300 ticks; scripted mean waves above v5 (6.17) with wave 9 survivable; idle still dies on every seed.
- `make check` green; determinism repeat-identical; perf-web at v5 parity; screenshots of a fork, a clash and a merge reviewed; live deploy smoke.
