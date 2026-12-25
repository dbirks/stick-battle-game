# Battle v6 "Crossroads" report (2026-12-24)

ADR: [0022](../adr/0022-crossroads-clash-forks.md). Reviews: [plan](plan-v6-review-neon.md), [implementation](plan-v6-impl-review-neon.md) (agy, Gemini Neon).

## What the owner asked for, and what changed

| Ask | Change |
|---|---|
| Path variations, real choices | Each wave from wave 1 starts at a fork: 2 route signs (3 from wave 4) drawn from SAFE, RICH, ARMORY, AMBUSH, BOUNTY. Steer under a sign to take it. Each route changes the next wave and tints the world. |
| The road stops at a fight | While a horde is engaged the road, gates, pickups, scenery and wave clock stop; gunners keep firing. |
| Swarming hordes combine | A horde reaching a fight merges into it: one group, one count badge, one "+N JOIN THE FIGHT" line. |
| 45-second standoffs at wave 9 | Whole-army clash attrition (every soldier pushes, not only the 14-wide front row) and a softer late ramp. |
| Be creative | Clash tug-of-war meter, brawl effects (dust, sparks, knock-backs, breakthrough surge), war drums, bounty recruits + FRENZY, ambush opens in FRENZY, long-lasting armory gun, sliding rich gates. |

## Measured stalemate (before) and fights (after)

`scripted`, seeds 1-6, 30,000 ticks; an engagement lasts from `engage` to `group_destroyed`.

| | v5 | v6 |
|---|---|---|
| grunt engagement median | 386 ticks | 30 |
| grunt engagement p90 | 1,243 | 97 |
| longest engagement | 2,956 (49 s) | 364 (6 s) |

## Difficulty ladder (6 seeds, 30,000 ticks)

| Policy | v5 | v6 |
|---|---|---|
| scripted (picks routes by army size) | 6.17 | 9.67 (dies waves 5-14) |
| scripted ignoring forks (before the policy read forks) | – | 9.33 |
| idle | 2.33 | 1.67 (dies every seed) |
| random-gate | 1.50 | 0.67 |

Route choice is worth about two waves (11.5 vs 9.3 at an earlier, easier tuning). Tuning path: clash 12 (too punishing
early) → 20/30 with a softer budget (11.5, too easy per review) → 20 + HP growth 12 (6.7, wave-9 wall again) → 25 + HP
growth 10 (9.67, accepted).

## Checks

- `make check` at 242b3a4: test-gd 299/299; pytest 200; all scenarios repeat-identical (4 new: battle_clash, battle_merge, battle_fork, battle_bounty); replay identical (seeds 1-3); web smoke 2 passed, 1 skipped (WebKit).
- perf-web heavy scene, alternating: v5 49.8 / 50.1 fps mean, v6 49.3 / 49.2; view 7.3 → 7.9 ms (crowd brawl effects); p5 frames lower on v6 (24-30 vs 33-42) on a loaded host (load 4-6).
- Screenshots reviewed: forks (2 and 3 signs), five route themes, clash meter + HOLD THE LINE, merge line, live frames seed 3 ticks 1500/2400.

## Limitations

- No real-phone play test; WebKit not tested on this host.
- p5 frame time regressed slightly; mean is at parity.
- The random-gate bot dies early (0.67 waves): early bad gates plus a small army lose a whole-army clash.
