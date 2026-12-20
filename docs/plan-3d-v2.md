# Plan: battle v2 (owner feedback, 2026-12-20)

Follows [plan-3d.md](plan-3d.md). Each item below is the owner's request, then my reading of it, then the design. Same process: proposed ADR first, contract first, pi workers own one file each, orchestrator reviews and commits.

## Requests and design

| # | Owner request | Design |
|---|---|---|
| 1 | "They need to be shooting all the time" | Allies not in melee fire on their cadence whenever they are alive, not only when an enemy is within `FIRE_RANGE`. Bullets fly the full range, so a steady stream is always visible. A muzzle flash and a short tracer make each shot readable. |
| 2 | "Make arrow keys work" | Desktop input: Left/Right arrows and A/D move the army (held keys move the target at a fixed speed). Mouse drag works like touch. Both go through the same `InputController`, so the harness and touch stay the single source of moves. |
| 3 | "Multipliers need to come faster", "progression hit us faster" | Strips spawn more often and move faster: several strips per wave, about 4-6 s apart at the start. Waves are shorter with smaller gaps, and difficulty ramps by wave. Tuned with the 20-seed policy comparison: a strong player should reach the boss waves in about 3-4 minutes. |
| 4 | "If there's overlap in them" | Strips get a minimum spacing, so labels never stack, and fade in at the horizon. |
| 5 | "Maxed out at 300, I want them higher" | `ARMY_CAP` raised to 1000. To pay for it, the simulation stores soldiers as packed arrays instead of objects ([ADR-0015](adr/0015-soa-simulation.md)). That was the bottleneck measured in ADR-0013: a struct-of-arrays rewrite was its revisit trigger. The rendering spike already drew 1000 figures at 52-57 fps on this GPU. |
| 6 | "Six multipliers in a row, then three rows of extras"; "range of filters" | Today every strip applies to the whole army at once, and nothing shows what fired. Fixes: per-soldier gates (#9), the trigger indicator (#8), a wider variety of panels (more ops and values, with at most one strong multiplier per strip), and spacing (#4). |
| 7 | "More detailed surroundings that move"; "standing on a guitar fretboard"; "more clouds"; "depth further away" | New arena: the road scrolls under the army (a textured road with edge curbs, no lane lines). Repeating side scenery (trees, rocks, fences, houses) scrolls past at the strip speed. A cloud layer drifts. The camera's far plane and fog start move farther out, so strips and enemies show earlier. |
| 8 | "Some indication of what multipliers we triggered" | When a gate applies: the panel flashes and pops, a floating "+12" / "×2" / "−8" rises from the army in the op colour, the count badge animates to its new value, and a short HUD toast reads "×2 → 96". |
| 9 | "Have it be each individual person. If an individual character goes over it, then it changes" | **Per-soldier gates** ([ADR-0014](adr/0014-per-soldier-gates.md)). Each soldier is judged by the panel it physically crosses, once per strip. ×k: each crossing soldier becomes k. ÷k: of every k crossing soldiers, k-1 are removed. +n: n soldiers join behind the panel on its first crosser. −n: up to n of that panel's crossers are removed. An army straddling two panels splits its outcome, so steering is skill. Enemies use the same rule. |
| 10 | "The big black numbers don't make sense" | Remove the dark plates. Each army gets one small team-coloured badge with an icon (stick-figure glyph and count), placed at the army's rear, plus the HUD count. Enemy groups get a red badge only within a readable distance. |
| 11 | "Different weapons" | **Weapon pickups** on the road (ADR-0016): rifle (default), rapid fire, spread shot (3 bullets), heavy rounds (more damage, slower). A soldier who crosses a pickup's lane picks it up for a number of seconds, and the whole army switches weapon. Each weapon is a shot pattern in the simulation, so it is deterministic and testable. |
| 12 | "Big characters that take 10 or 50 or 100 to kill" | **Enemy types** (ADR-0016). Grunt: hp 30. Brute: about 3× size, hp 300, takes many hits. Giant: hp 1000, slow. A boss every 5th wave: hp 3000 with a health bar. Hit flashes and a health bar show progress. Types are data (hp, damage, speed, size, melee reach), not code paths. |

## Architecture changes

- **ADR-0014 per-soldier gates.** Replaces "once per (strip, group)" with "once per (strip, soldier)". This keeps the core invariant: no soldier is ever applied twice by one strip. The oracle re-derives each soldier's result. Planted regression: a soldier applied twice.
- **ADR-0015 struct-of-arrays simulation.** Soldiers become parallel packed arrays (`PackedInt32Array` for id, x, z, hp, slot, foe, cd, type), and every subsystem moves to them. Canonical state and hashes keep the same meaning: the schema is bumped and new hashes recorded. Target: the heaviest scenario (1000 allies against the enemy cap) at ≥50 fps in the same GPU test. The alive-enemy cap (ADR-0013) stays, retuned.
- **ADR-0016 enemy types and weapons.** Data tables in the contract; weapons are shot patterns; pickups are lane objects that move like strips.
- The views read only the simulation (unchanged rule). Scenery scrolling is driven by the simulation tick, so screenshots stay reproducible.

## Phases

| Phase | Units (owner) |
|---|---|
| A. Contract v2 and ADRs 0014-0016 | orchestrator |
| B. SoA simulation core: state, formation, melee, fire, waves, gates (per-soldier), remove_dead | about 6 workers in waves of 4-5, one file each, bit-identical where rules didn't change |
| C. Enemy types, weapons, pickups, faster progression, keyboard input | about 4 workers |
| D. Views: arena with scrolling scenery and clouds, badges, gate trigger feedback, big-enemy health bars, weapon visuals | about 5 workers, Glimmer review |
| E. Balance: 20-seed comparison, long runs, tuning | orchestrator plus a worker |
| F. Perf, `make check`, independent review, deploy, live smoke | orchestrator |

## Done when

See the goal set from this plan (the same evidence bar as plan-3d.md, plus the new items).

## Reference from the owner (2026-12-20): a mobile ad for a commercial army runner

Genre ideas taken (not its art, levels, interface or name):
- The enemy is a mass that fills the far road, so scale and distance read at a glance. Supports items 5 and 7: more enemies alive at once, and the camera sees farther.
- A big armoured boss inside the horde, with a health bar over its head (item 12).
- Continuous bright bullet streams with impact sparks where they land (items 1 and 8: add impact sparks to the shot visuals).
- A raised road with low side walls and terrain falling away beside it (one candidate for the item 7 arena).

Not taken: shooting roadside objects (+1 blocks, +33 barrels) or a barricade with hit points to collect troops. That is "shooting gates", which the design docs rule out as the core mechanic; gates stay walk-through. Open to the owner as an optional side mechanic.
