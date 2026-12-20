# Battle v2 test report (2026-12-20)

What this report covers: the owner's v2 feedback ([plan](../plan-3d-v2.md)), built through poteto-mode with pi workers (Mistral Nano for most code, Qwen 4 for the oracle, Muse Glimmer for visual review). The orchestrator owned the contract, briefs, review, ADRs and commits. Decisions: [ADR-0014](../adr/0014-per-soldier-gates.md) per-soldier gates, [ADR-0015](../adr/0015-soa-simulation.md) struct-of-arrays and cap 1000, [ADR-0016](../adr/0016-enemy-types-and-weapons.md) enemy kinds and weapons, [ADR-0017](../adr/0017-front-ranks-fire.md) front ranks fire.

Every number below comes from a command that ran. The code under test is commit `ac9b0ff` unless stated.

## Deterministic suite

`env -u LLMC_API_KEY make check` at `ac9b0ff` exited 0:

- GDScript unit tests: 142 passed, 0 failed.
- Harness tests (pytest): 172 passed.
- Battle scenarios: 13 scenarios, each run twice with identical final hashes. This includes the v2 scenarios `battle_straddle` (ed1f45aa222f), `battle_brute` (6d554f498df6), `battle_boss` (404098edc8ea), `battle_pickup` (e333122dd1ea) and `battle_cap` (45e9cb331200, 600 to 1000 allies).
- Replay: M0 replay identical (3 seeds). Battle replay identical (3 seeds × 200 steps).
- Web smoke: Chromium touch and keyboard smoke passed; WebKit was skipped because host libraries are missing.

Bit identity of the struct-of-arrays sim against the object sim, measured before any rule change: [soa-bit-identity.md](soa-bit-identity.md).

## Planted regressions

A throwaway script (not committed) runs each plant in a clean worktree at `ac9b0ff`. The output is kept as `artifacts/perf/plants-v2.txt`, which is not committed. The control run (no plant) gave exit 0 for both `make test-gd` and `make scenarios`.

| Plant | `make test-gd` | `make scenarios` | First catches |
|---|---|---|---|
| Soldier applied twice by one strip (ally `gate` column never updated) | exit 2 | exit 2 | long-run "crossed one strip twice" test; oracle "soldier 1 crossed strip 601 twice" |
| Negative count (sub subtracts n again from the gate's reported `after`; this corrupts the event, not the stored army, whose size cannot go below 0) | exit 2 | exit 2 | "gate never makes a negative count"; oracle `after != before + added - removed` |
| Duplicate kill (kill emitted twice) | exit 2 | exit 2 | "no soldier dies twice"; brute and boss kill counts 2 != 1 |
| Alive cap exceeded (enemy gate ignores `MAX_ALIVE_ENEMIES`) | exit 2 | exit 2 | "peak alive 1198 <= cap"; `battle_alive_cap` groups 200 != 100 |

## Rendered review against simulation truth

Native 540×960 renders were made with `harness.battle_shots` (seed 3). Each frame has a truth JSON file. Muse Glimmer reviewed them twice:

- [First review](battle-visual-review-v2.md): HUD and panel numbers matched truth in all five frames. It listed 5 fixes: the toast's ÷ was misread as +, the ally badge was lost at large armies, floating labels piled up, passed strips covered the screen, and pickups were too small.
- [Second review](battle-visual-review-v2b.md), after the fixes: HUD numbers matched truth in all frames, and 4 of the 5 fixes were confirmed. The remaining items (pickup label size at distance, enemy badges hidden by strips, ally badge contrast) were fixed in `ac9b0ff`. They have not been re-reviewed since.
- The big enemies, health bars, boss bar, pickup pad and weapon timer were reviewed on a hand-built preview state. A live boss frame with a truth file is a follow-up.

## GPU performance

Heaviest scenario: 1000 allies, twenty 200-enemy groups, plus brutes, giants and a strip. Mobile Chromium on an Intel HD 630 (ANGLE, OpenGL ES 3.2). Command: `make perf-web`, three runs.

| Run | Mean fps | p5 | Sim ms | View ms | Load (1, 5, 15 min) |
|---|---|---|---|---|---|
| 1 | 57.7 | 40.8 | 4.40 | 4.28 | 8.2, 10.4, 10.3 |
| 2 | 57.7 | 40.6 | 4.51 | 4.19 | 7.7, 10.0, 10.1 |
| 3 | 57.7 | 33.4 | 4.75 | 4.43 | 8.3, 9.9, 10.1 |

The target was a mean of at least 50 fps; all three runs pass. The host is shared, and the p5 dips match load spikes from other projects.

Native profile of the same scenario over 1500 ticks, run while the policy comparison was loading the host: 3.49 ms/tick in total. Fire took 0.53 ms, down from 0.98 ms before front ranks, and melee 1.48 ms.

## Policy comparison: 20 seeds, 12000 ticks (about 3.3 minutes of play)

Run in a clean worktree at `ac9b0ff` with `harness.battle_runner`.

| Policy | Mean waves cleared | Min / median / max | Reached boss wave 4 | Runs lost |
|---|---|---|---|---|
| random | 3.05 | 0 / 1 / 14 | 5 / 20 | 17 / 20 |
| random-gate | 2.55 | 0 / 1.5 / 13 | 5 / 20 | 18 / 20 |
| scripted | 12.95 | 12 / 13 / 14 | 20 / 20 | 0 / 20 |
| decision, offline (key unset, falls back to scripted) | 12.95 | 12 / 13 / 14 | 20 / 20 | 0 / 20 |
| decision, live Nemotron | 13.00 | 12 / 13 / 14 | 20 / 20 | 0 / 20 |

The live run made 948 model calls with 0 failures and 0 fallbacks. A scan of its artifacts and logs found no copy of the API key and no auth headers.

## Long runs (strong player eventually loses)

Scripted policy, seeds 1–5, up to 60000 ticks. Mean waves cleared: 24.8. Every run ended in defeat:

| Seed | Waves cleared | Defeat tick |
|---|---|---|
| 1 | 27 | 47505 |
| 2 | 28 | 53220 |
| 3 | 23 | 34050 |
| 4 | 26 | 45885 |
| 5 | 20 | 25065 |

Boss waves come at w % 5 == 4. A strong player reaches several of them (waves 4, 9, 14, 19 and, for most seeds, 24) and then loses. Random players usually lose in the first two waves.

## Independent review

A fresh reviewer read the simulation, contract and oracle without the orchestrator's conclusions. It found six issues:

1. A pickup was missed after a same-tick removal. Fixed.
2. Big groups could stand off the track, out of bullet reach. Fixed with per-kind group caps, and off-track x now maps to the edge panels.
3. The oracle did not check the running `seen` counters. Fixed.
4. Other oracle gaps: the enemy cap, `before` chaining and stray `gate_loss`. Fixed.
5. The pending sort order was not in the contract. Now documented.
6. Doc drift and dead code. Fixed.

It found the gate, fire, wave, melee, compaction and canonical-state logic correct. It found no determinism hazards.

## Verification by the swarm reviewer

A `poteto-agent` verifier (worker.md kickoff, read-only) reran `make check` at `37ec38a` (exit 0, same hashes) and the duplicate-kill plant (exit 2), and checked every other criterion against the raw data. It found two wrong numbers in this report (the random-gate median and seed 4's defeat tick) and an overclaimed plant description; all three are corrected above.

## Limitations

- Mobile testing is Chromium emulation on one Intel GPU, not real phones. WebKit was skipped.
- The live decision policy only chooses which gate to aim for, so it scores like the scripted player. It is a harness check, not a stronger player.
- There is no live (truth-checked) boss frame review yet. There is no sound.
- The owner's optional ad ideas (shoot-to-collect objects) are not built, because AGENTS.md rules out shooting gates as the core mechanic.

## Deployment

- CI built `ghcr.io/dbirks/stick-battle-game:sha-c38dca0`. The manifest digest is `sha256:cb68a98014f15595a741dfeef1f02ff9409aa236d4f5e22d67da57db2d406169`.
- home-k8s rolled it out in their commit f07bec77, and `/healthz` returned 200.
- The live site serves the same `index.pck` size as the local export.
- The live smoke ran twice against https://stick-battle-game.beluga-wyvern.ts.net using `SBG_WEB_URL=… uv run --project harness pytest -q -rs harness/web/test_web_smoke.py`. Both runs gave 2 passed (Chromium touch and keyboard) and 1 skipped (WebKit).
- Final view update: CI built `sha-c01fc5c` (digest `sha256:f45bcbe91d4a9f0f185e235922f7000a8e9d346f43c883aaa068f1428d35aaad`), with readable count badges. home-k8s rolled it out in their commit 4b9a7393. The live `index.pck` matches the local export. The live smoke gave 2 passed (touch and keyboard) and 1 skipped (WebKit). A fourth Glimmer review ([battle-visual-review-v2d.md](battle-visual-review-v2d.md)) confirmed that the HUD and badge counts equal the simulation truth in every frame.
