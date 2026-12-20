# 3D battle test report (Milestones 1 and 2)

Date: 2026-12-20. Godot 4.7.2-stable (official), Linux, Compatibility renderer. Decisions: [ADR-0009](../adr/0009-3d-presentation.md) (3D over a ground-plane simulation), [ADR-0010](../adr/0010-instanced-crowd-rendering.md) (instanced crowd), [ADR-0011](../adr/0011-gpu-browser-perf-testing.md) (GPU browser perf), [ADR-0012](../adr/0012-battle-gate-chooser.md) (gate chooser). Contract: [docs/contracts/battle.md](../contracts/battle.md).

## Results by goal criterion

| Criterion | Result | Evidence |
|---|---|---|
| `env -u LLMC_API_KEY make check` passes | PASS, exit 0 at the final game commit 09bc7c5 (also at 499e653) | [below](#make-check) |
| Battle scenarios identical across repeats and replay | PASS: 9 battle scenarios twice, identical hashes; scripted seeds 1-3 replay identical | [below](#scenarios-and-replay) |
| Planted regressions caught with nonzero exit | PASS: gate applied twice, negative count, duplicate kill | [battle-regressions.md](battle-regressions.md) |
| Glimmer-reviewed native screenshots, HUD counts equal sim counts | PASS on all counts | [battle-visual-review.md](battle-visual-review.md), [second review](battle-visual-review-2.md) |
| Mobile Chromium on the Intel GPU at >= 50 fps average in the heaviest scenario | PASS: 56.1 / 56.1 / 54.9 fps at host load ~6. Below target when other sessions saturate the host | [below](#gpu-performance) |
| Random vs scripted vs Nemotron over 20 seeds, offline fallback | PASS | [below](#gate-chooser-comparison) |
| CI image, deployment, touch smoke on the live URL | PASS: sha-09bc7c5 live; touch smoke passed twice on the live URL | [below](#deployment) |

## make check

`env -u LLMC_API_KEY make check` exited 0 at 09bc7c5 (model key removed from the environment):
- GDScript tests 92/92.
- pytest 151 passed.
- POC and battle scenarios all PASS twice with identical hashes.
- POC replay and battle replay identical.
- Chromium battle touch smoke passed. WebKit skipped: host libraries are missing.

At 9c4434c `make check` failed once: the web smoke could not reach the defeat screen within 90 s, because capping catch-up ticks at 2 made the CPU-rendered game run in slow motion under load 15. Reverting to 8 (09bc7c5) fixed it.

## Scenarios and replay

`make scenarios` runs the 9 battle fixtures (`examples/scenarios/battle_*.json`) twice each in fresh Godot sessions, checking expected counts and events plus invariants after every step:
- unique ids;
- hp in range;
- counts within caps;
- no repeated gate per (strip, team, group);
- every gate result re-derived from the contract math;
- no duplicate kill.

`make replay-check` records scripted seeds 1-3 for 3000 ticks and replays every action, comparing every state hash.

## Gate-chooser comparison

Policies (ADR-0012):
- `random`: random moves.
- `random-gate`: aims at a random panel of each strip.
- `scripted`: aims at the panel with the best result.
- `decision`: asks the Nemotron decision model (`david-birks/nemotron-3-5-decision-8b`, `/v1/systemone`) once per strip, and falls back to scripted when the model is unavailable.

Runs used 20 seeds (1-20) and a 12000-tick cap, at the final commit 9c4434c, in a clean worktree. Earlier runs at c3c16f2 and c1d8da1 gave the same means to two decimals. `decision-offline` ran with `LLMC_API_KEY` removed. No file in the live run's artifacts or logs contains the key (scanned).

| Policy | Mean waves cleared | Median | Min-max | Mean kills | Survived 12000 ticks | Model calls | Failures | Fallbacks | Latency p50 / p95 ms | Seeds labelled model_unavailable | Wall s |
|---|---|---|---|---|---|---|---|---|---|---|---|
| random | 0.80 | 0.5 | 0-2 | 16 | 0/20 | 0 | 0 | 0 | - | 0 | 19 |
| random-gate | 2.50 | 1.5 | 0-16 | 358 | 2/20 | 0 | 0 | 0 | - | 0 | 52 |
| scripted | 14.90 | 16.0 | 4-16 | 3401 | 19/20 | 0 | 0 | 0 | - | 0 | 297 |
| decision-offline | 14.90 | 16.0 | 4-16 | 3401 | 19/20 | 0 | 0 | 564 | - | 20 | 307 |
| decision-live | 15.00 | 16.0 | 4-17 | 3411 | 19/20 | 565 | 0 | 0 | 259 / 1379 | 0 | 529 |

Notes:
- Policy matters: scripted clears ~15 waves, aiming at random panels ~2.5, random movement under 1.
- The live model matched the scripted choice on the first strip of every seed. Its later choices did slightly better on 2 seeds (16 to 17, 15 to 16 waves) and worse on none. On these rules it is a near-copy of the greedy choice, not a stronger strategy.
- Model latency: p50 259 ms, p95 1379 ms, 565 calls, 0 failures. Offline, every seed is labelled `model_unavailable` and all 564 gate decisions are fallbacks, with results identical to scripted.
- Difficulty: with the 12000-tick limit, scripted survives 19/20. In longer runs at 9c4434c (seeds 1-5) it always loses eventually, at waves 35, 38, 30, 43 and 23 (by tick 68190 at the latest). Before the alive-enemy cap the same seeds fell at waves 35, 29, 29, 27 and 23: the cap streams late waves, which eases them slightly.

### Bugs this comparison found

The first comparison (commit ef23a59) showed every policy, scripted included, losing wave 0 on the same 8 seeds. The first enemy group overtook the only strip, took its panel (for example 8 ×3 = 24) and fought the 5 allies before they could reach any gate. Fix (6d3533a): generated waves 0-1 start their groups 480 ticks later. Test: on seeds 1-40, an ally gate comes before the first fight.

The second comparison (6d3533a) showed scripted surviving every seed, because the wave budget grew only linearly. Fix (c3c16f2): quadratic budget, split so no group exceeds `GROUP_CAP`.

Earlier, rendering review frames exposed `HIT_RADIUS` 220 < `HALF_SPACING` 225. Formations of different column parity never hit each other: an 18-soldier group took 0 hits. Fixed in 9275579, with a red/green test.

## GPU performance

Method (ADR-0011): `make perf-web` (`harness/web/perf.py`).
- Playwright Chromium 161.0.8219.4 runs with `--enable-gpu --ignore-gpu-blocklist --use-angle=gl-egl` in a 390×844 @3× mobile context.
- The renderer is checked to be `ANGLE (Intel, Mesa Intel(R) HD Graphics 630 (KBL GT2), OpenGL ES 3.2)`.
- It plays `?scenario=heavy` (300 allies; 14 enemy groups of 200 arriving 90 ticks apart).
- Stats come from 25 s after a 5 s warm-up: mean, p5 and worst second, plus simulation and view ms. Host load is recorded each run.
- The host is shared with other projects (headless Chrome and ffmpeg from other repositories), so load varied from 6 to 12 on 8 cores.

**Final result (game code 09bc7c5, the export built by `make check`; runs at 06:13, host load 6.0-6.3): PASS, means 56.1, 56.1 and 54.9 fps; p5 39.4, 40.2 and 37.4; simulation 6.1-6.3 ms per tick, views 2.7-2.9 ms per frame; 293-300 allies against up to 595 enemies.** Files: `artifacts/perf/perf-20261220T0613*.json` and `perf-20261220T061411.json` (artifacts are not committed).

The target holds when the host is not saturated by other work. At load 9-18 the same build fell to 42-49 fps (history below).

History, kept because the misses drove the design:

| When | Build | Load | Mean fps per run | Notes |
|---|---|---|---|---|
| 01:56 | crowd-perf (a2e727a) | 7.3-8.4 | 55.3, 53.4 | p5 31-41 |
| 02:25 | bubble-fix (9a5cb07) | 9.1-9.4 | 50.1, 46.5, 47.0 | view ms doubled (2.7 to 5.0): bubble placement 2 ms native. Fixed in fa78e59 (0.285 ms) |
| 03:46 | f2d24b3 | 10-12 | 49.7, 42.4, 43.3 | contended host |
| 05:06 | c8bb785 | 7.2-7.6 | 54.1, 53.3, 47.2 | p5 down to 15.6 |
| 05:08 | catch-up ticks 8 to 2 | 7.4-9.2 | 52.3, 49.5, 48.1 | worst second about 31 instead of 15. Reverted in 09bc7c5: on a slow software renderer the game ran in slow motion and the web smoke timed out |
| 05:12 | enemy cap 600 (ADR-0013), from the tree committed next as the cap commit | 6.1-6.2 | 58.8, 58.5, 57.4 | p5 54.6, 52.0, 44.7 |
| 05:50 | 9c4434c (cap + gate clamp) | 9.1-17.9 | 49.0, 41.8, 45.3 | host saturated by other sessions; sim 7.6-9.0 ms against 5.8-6.6 ms at load 6 for the same simulation |

Two optimization attempts that did not pay off are recorded here, not committed:
- A worker's simulation rewrite changed hashes and gained under 6% after an hour; it was stopped and reverted.
- A counting-sort fire index was bit-identical but gained 6% in an interleaved A/B, inside the noise; reverted.

The simulation is bound by GDScript object access. A struct-of-arrays rewrite is the documented next step if real phones need more headroom (ADR-0013).

## Independent review

A fresh reviewer (a Claude subagent given the contract and code, not my conclusions) checked the simulation and the test oracle read-only.

| Finding | Severity | Outcome |
|---|---|---|
| Enemy ×-gates could push living enemies past `MAX_ALIVE_ENEMIES` (six 100-groups reached 1200) | high, confirmed by running it | Fixed in 9c4434c: enemy gate growth is clamped to the room under the cap. Fixture `battle_alive_cap` fails on the old code (1200 > 600, exit 1) |
| Oracle never checked the alive cap | medium | Fixed: invariant added |
| Oracle never reconciled `ally_losses` with ally `kill` events | medium | Fixed: invariant added |
| Invariants only checked at step boundaries (steps of up to 600 ticks) | low | Kept as a limitation. Event checks are cumulative; state checks between steps are not |
| An enemy keeps a stale `foe_id` when its ally partner is removed by a gate | low | Fixed: partners are freed, as in `remove_dead`. Red/green test |

It ruled out determinism problems: no Dictionary order decides an outcome, every sort breaks ties by id, and the simulation uses no floats or engine RNG.

## Deployment

- CI (`.github/workflows/image.yml`) built `ghcr.io/dbirks/stick-battle-game:sha-09bc7c5`, manifest digest `sha256:2f4d2b2430930d70568b763137709fefa1dd8c23b5bff142ebe075045e76a153` (resolved from the registry).
- The home-k8s agent rolled it out pinned by digest (home-k8s commit 8e4b6c49).
- Checked independently: `/healthz` returns `ok`, the page title is "Stick Battle" (the POC was "Stick Battle Game"), and `index.pck` is 106228 bytes (the POC's was 14856).
- `SBG_WEB_URL=https://stick-battle-game.beluga-wyvern.ts.net` with `harness/web/test_web_smoke.py`: 1 passed (Chromium touch), 1 skipped (WebKit libraries missing), twice. Screenshots show the 3D battle.

## Limitations

- Performance and touch tests use Chromium mobile emulation on one desktop Intel GPU, not real phones. WebKit is untested (host libraries missing).
- Rendered screenshots are CPU-rendered (llvmpipe) for determinism; the GPU path is checked only for frame rate.
- Balance is measured with simple policies (greedy scripted and a model copying it), not human players.
- Not built: sound placeholders; the enemy-baiting experiment.
