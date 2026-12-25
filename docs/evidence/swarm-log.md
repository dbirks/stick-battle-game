# Milestone 0 swarm log (ADR-0003 evidence)

Orchestrator: Claude Code running pstack `/pstack:poteto-mode` (multi-phase plan, then autonomous run). Workers: pi through `pi-orch`, launched by `tools/pi-worker` (`pi --no-skills`), each with a brief plus the shared rules (pstack `worker.md`, project rules). Workers never ran git. The orchestrator reviewed every diff, re-ran each worker's checks, and committed one verified unit at a time. Shared contract: [docs/contracts/poc.md](../contracts/poc.md), whose ownership table gave each worker a disjoint file set.

## Dispatches (2026-12-19, local time)

| Wave | Task | Model (`collective/david-birks/…:high`) | Result | Commit |
|---|---|---|---|---|
| 1 | sim: PocWorld + 11 tests | qwen4-35b-a3b | done | 9d954fc |
| 1 | scene: InputController, main scene, UI | mistral-5-nano-95b-a7b | done; orchestrator fixed the test runner it exposed | 78ab81e |
| 1 | bridge: loopback harness server | mistral-5-nano-95b-a7b | done | f8a9527 |
| 1 | adapter: protocol v1 client + fake server | mistral-5-nano-95b-a7b | done | dbe9b43 |
| 1 | policies: random, scripted, decision | qwen4-35b-a3b | done | 0e28e33 |
| 1 | mcp-eval: MCP bake-off | mistral-5-nano-95b-a7b | done | 9b98137 |
| 2 | runner + replay | mistral-5-nano-95b-a7b | done | 45261d0 |
| 2 | web export + mobile touch test | mistral-5-nano-95b-a7b | blocked on orchestrator-owned `project.godot` (ETC2/ASTC); orchestrator fixed and verified | 157acbd |
| 2 | scenario runner + fixtures | qwen4-35b-a3b | done | 5719fd6 |
| 2 | visual review of screenshots | muse-glimmer-1-5-30b | done; found a misleading duplicate screenshot, fixed | 03c7dd7 |
| 3 | decision-raw ablation | mistral-5-nano-95b-a7b | done | 1c716d8 |
| 4 | harden-bridge: review findings 1-4 | mistral-5-nano-95b-a7b | done | cc55944 |
| 4 | runner-honesty: review findings 5, 6 | mistral-5-nano-95b-a7b | done | c7a5062 |
| 4 | sim-schema2: fixture in hash, pinned values | qwen4-35b-a3b | done | 6b7fb35 |

Mix: Mistral Nano 9 of 14 (64%), Qwen 4 4 of 14 (29%), Muse Glimmer 1 of 14 (7%), matching ADR-0003's target. Wave 4 came from an independent read-only Claude reviewer's findings (see ADR-0006). Peak concurrency was 6 workers, on a shared 8-core host whose load average reached 38 from other projects.

## What the orchestrator did itself, and why

- Contract, shared Python types (`harness/protocol.py`), project skeleton, test runner, Makefile, ADRs: pivotal glue that every worker imports.
- Runner hardening (commit 78ab81e): tests ran in `_init` with no live tree, and a runtime script error left a test passing. Found while reviewing the scene worker's workaround.
- `boot/dev_loader.gd`: release exports must exclude `dev/`, which a static autoload would break.
- Small fixes after review: a headless viewport note, the web test's duplicate `catch.png`, the web catch check flaking under host load (61f26a6), recording the git SHA at run start instead of the end (65dde69), and logging the decision request digest ADR-0007 promised.

## Lessons

- The workers' NOTES were the most valuable part of their reports: the sim worker corrected an off-by-one in the brief; the scene worker surfaced the runner flaw; the web worker refused to weaken a preset to pass.
- Never trust a report alone. Each worker's checks were re-run here; one claim ("real Godot test ran") looked impossible and turned out true because another worker's files had already landed.
- `--no-skills` kept the small models' prompts to the brief. None of them needed pstack skills.

## 3D battle (goal set 2026-12-20, plan in docs/plan-3d.md)

The orchestrator wrote the contract (docs/contracts/battle.md), the typed state, `BattleWorld`'s tick order, subsystem stubs, the view preview and `battle.tscn` first. Each worker then owned exactly one subsystem or view file plus its test file, with up to 5 running at once.

| Wave | Task | Model | Outcome | Commit |
|---|---|---|---|---|
| 3d-w1 | formation, squad movement, march | mistral-5-nano-95b-a7b | done | 69ac1b5 |
| 3d-w1 | gates: shared arithmetic, once per crossing | mistral-5-nano-95b-a7b | done | 7103dcb |
| 3d-w1 | melee: front-row pairing, attrition | qwen4-35b-a3b | done; orchestrator fixed pairs drifting off the contact line (red/green test) | 429bfd7 |
| 3d-w1 | arena, environment, chase camera | mistral-5-nano-95b-a7b | done (reported blocked by another worker's in-progress file) | fb06262 |
| 3d-w1 | bridge: scene-owned fixture parsing | mistral-5-nano-95b-a7b | done (same false block) | 1c6236f |
| 3d-w1 | fire: auto-fire, swept hits | mistral-5-nano-95b-a7b | done; 4-5 ms/tick stress figure | 72df04c |
| 3d-w1 | waves: fixture and generated waves | qwen4-35b-a3b | done; orchestrator randomized the bad panel's side (it was always last) | 5b2f67c |
| 3d-w1 | crowd: instanced stick figures | mistral-5-nano-95b-a7b | done | 392cef4 |

Orchestrator units in this phase: POC scene rename (e28dc90), foundations (2064928), battle scene (f76fb43), GPU perf harness (955b07e), BattleObservation (harness), and a sim performance pass from 8.9 to 1.6 ms/tick with identical hashes (334b40f).

Lesson: three workers reported `blocked` because the shared `make test-gd` loaded another worker's half-written file. Their own tests passed. Next time, briefs should verify with `--filter` plus import only, and the orchestrator runs the full suite at integration.

| Wave | Task | Model | Outcome | Commit |
|---|---|---|---|---|
| 3d-w2 | gate view and HUD | qwen4-35b-a3b | done | c710713 |
| 3d-w2 | battle scenarios (8 fixtures, invariants) | qwen4-35b-a3b | done | 4ed7588 |
| 3d-w2 | battle runner and policies | mistral-5-nano-95b-a7b | done | 6c34d53 |
| 3d-w3 | fire performance | mistral-5-nano-95b-a7b | reported blocked: 1.29x, below its 3x target; hashes identical | decaa41 |
| 3d-w3 | HUD and gate polish | mistral-5-nano-95b-a7b | done | 4671474 |
| 3d-w3 | battle replay | qwen4-35b-a3b | done | cbc4c28 |
| 3d-w3 | web smoke for the battle | mistral-5-nano-95b-a7b | done | 58c7726 |
| 3d-w3 | crowd view performance (4.15x) | qwen4-35b-a3b | done; buffers checked float-exact against the old method | a2e727a |
| 3d-w4 | visual review of rendered frames vs sim truth | muse-glimmer-1-5-30b | first try hit the endpoint's 8-image limit by reopening images; brief now says "open each once"; done | 6ca8ec0 |
| 3d-w4 | count bubbles clear of gate labels | mistral-5-nano-95b-a7b | done; doubled the view cost (found by the orchestrator's view_ms split) | 9a5cb07 |
| 3d-w4 | gate view performance (2.07 to 0.285 ms) | qwen4-35b-a3b | done | fa78e59 |

Bugs found by the orchestrator while integrating, each with a red/green test:
- `HIT_RADIUS` 220 was below `HALF_SPACING` 225, so formations of different column parity never hit (an 18-soldier group took 0 hits). Two scenario fixtures had the bug baked into their expected values (9275579).
- The 20-seed policy comparison showed every policy losing wave 0 on the same 8 seeds: the enemy took the only gate and fought before the allies reached it (6d3533a).
- After that fix, the scripted policy survived every seed; the wave budget became quadratic (c3c16f2).

Lessons:
- A rendered frame and a cross-policy comparison found bugs that unit tests could not, because the tests encoded the same wrong assumption as the code.
- Performance must be split per part (`sim_ms`, `view_ms`, per view): a visual fix can quietly cost more than the whole crowd renderer.

| Wave | Task | Model | Outcome | Commit |
|---|---|---|---|---|
| 3d-w4 | enemy bubbles avoid every uncrossed strip | mistral-5-nano-95b-a7b | done | f7d7030 |
| 3d-w5 | second visual review of the final build | muse-glimmer-1-5-30b | done; no wrong count | 5a92385 |
| 3d-w5 | simulation performance, bit-identical | qwen4-35b-a3b | stopped after an hour: hashes changed, under 6% gain; reverted. A Godot script with a parse error hung its run; rule added: bound every Godot run with `timeout` and keep stderr | none |

The independent review (a fresh Claude subagent) found that enemy gates could exceed the new alive cap, plus oracle gaps; fixed in 9c4434c. Deployment: sha-09bc7c5 via the home-k8s agent (their commit 8e4b6c49); touch smoke passed on the live URL.

## Battle v2 (2026-12-20)

Orchestration: pstack poteto-mode workflow with the orchestrator owning the [v2 plan](../plan-3d-v2.md), the contract (`docs/contracts/battle.md` v2, ownership tables per wave), briefs, review, ADRs 0014-0017 and every commit. Workers were pi through `pi-orch` with shared preambles (`_rules.md`, `_soa.md`, `_v2.md`, `_v2view.md`); workers never ran git. Up to five ran at once, fewer when host load was high (the host is shared). 27 worker tasks: 19 Mistral Nano, 6 Qwen 4, 2 Muse Glimmer.

| Wave | Tasks | Models | Commit |
|---|---|---|---|
| v2-B (struct-of-arrays, rules unchanged) | soa-formation, soa-gates, soa-views; soa-melee, soa-fire | mistral ×3; qwen ×2 | 25abc65 (hash-identical to the object sim) |
| v2-C (rules) | v2-waves, v2-melee, v2-input, v2-oracle; v2-gates, v2-fire | mistral ×4; qwen ×2 | 6e7c991 |
| v2-D (views) | v2-arena, v2-gateview, v2-hud; v2-crowd | mistral ×3; qwen | bcdc8e6 |
| perf, balance | fire-perf; front-ranks | qwen; mistral | 62a3fcf, abc4aa7 |
| feedback aggregation | gateview-agg, hud-agg | mistral ×2 | 62a3fcf |
| web keyboard smoke | web-keys | mistral | 374fc19 |
| visual review 1, fixes | visual-review-v2; gateview-fix2, hud-fix2 | glimmer; mistral ×2 | 374fc19, 7834101 |
| visual review 2, polish | visual-review-v2b; gateview-polish3 | glimmer; mistral | e16bb53, ac9b0ff |
| independent review fixes | review-fix-sim; review-fix-oracle | mistral; qwen | ac9b0ff |

Found by the orchestrator while integrating: firing by the whole army made a 1000-army invulnerable (ADR-0017 front ranks); per-tick gate labels and toasts flooded the screen (aggregated per strip and panel); each hit copied a whole hp column (fire 2.3 → 1.0 ms). Found by the independent review: a pickup missed after a same-tick removal, big groups standing off the track, and oracle gaps (running `seen`, enemy cap, `before` chaining, stray `gate_loss`). Evidence: [battle-v2-report.md](battle-v2-report.md).

Process gap, recorded honestly: the first independent review ran as a general-purpose subagent rather than a `poteto-agent` with the `worker.md` kickoff. The final done-criteria verification was rerun as a `poteto-agent`.

## Battle v3 game-feel & audio overhaul (2026-12-20)

Orchestrator: Antigravity (`Gemini Helium`) with a one-shot creative brainstorm from a `Gemini Neon (High)` subagent (ADR-0018, [plan-v3-feel.md](../plan-v3-feel.md)). Workers: 13 `pi-orch` dispatches (9 Mistral 5 Nano, 2 Qwen 4, 2 Muse Glimmer). Workers never touched git.

| Wave | Tasks | Models | Commit |
|---|---|---|---|
| v3-w1 | v3-characters, v3-gates, v3-arena, v3-hud; v3-audio, v3-truth | mistral ×4; qwen ×2 | ed0179a (includes orchestrator CW winding fix in `stick_mesh.gd`) |
| v3-w2 | v3-crowd, v3-arena-polish, v3-badge-polish | mistral ×3 | db0effc (includes orchestrator `battle.gd` audio wiring) |
| v3-w3 review | v3-visual-review (live seed 3 + boss fixture truth JSON) | glimmer | 8db5d7d |
| v3.1 polish | v31-gates-fx, v31-chars-flash | mistral ×2 | 8db5d7d |
| v3.1 review | v31-visual-review | glimmer | (pending evidence commit) |

Findings caught by visual inspection & Glimmer: CCW inside-out winding in `stick_mesh.gd` (fixed via `_tri()`), terrain mint gap & hard road end (`v3-arena-polish`), `BILLBOARD_PARTICLES` blowing `GateSparkles` up to 1 m squares (`v31-gates-fx`), distant `fixed_size` pickup ballooning over closer strips/boss (`v31-gates-fx`), and pure-white hit flash washing out armored giants (`v31-chars-flash`). Evidence: [battle-v3-report.md](battle-v3-report.md).

| v3.2 glyphs/life/perf | v32-hud-icons, v32-gate-icons, v32-arena-life; v32-crowd-perf | mistral ×3; qwen | (v3.2 commit) |

## Battle v4: faster, louder, organic, fairer (2026-12-23)

Orchestrator: Claude Code (Opus 5.5), two `pi-orch` workers at a time (owner's request). Workers never touched git.
The orchestrator did the simulation work itself (ADR-0019 pacing, ADR-0020 balance, `idle` policy), the branding art,
and the web audio investigation.

| Wave | Tasks | Models | Commit |
|---|---|---|---|
| v4-a | v4-organic-crowd; v4-loud-audio (+ resume: incremental music build) | mistral; qwen | febb973, 58b32a7 |
| v4-b | v4-hud-fun; v4-gate-badges | mistral; qwen | 8eee73c, 4c7dfbe |
| v4-c | v4-perf | qwen | 980ccd8 |

What the orchestrator caught while integrating:
- A flaky 200 ms boot-synth test. The worker was resumed to build the music in chunks over frames, not to loosen the bound.
- The best-score labels pushed Retry off its touch position. The web smoke caught it; the labels moved into their own box.
- The boss bar max and the truth JSON needed per-wave boss hp after ADR-0020.

A wrong diagnosis, recorded honestly: in-page `AnalyserNode` taps read 0 for Godot's audio nodes, and c45c912 switched web
audio to stream playback, claiming the default "sample" playback was silent. A real recording of Chromium's output through
a private PulseAudio null sink showed both modes audible, so 39fdcec reverted it. Evidence: [battle-v4-report.md](battle-v4-report.md).

## Battle v5: Blitz (2026-12-23)

**Who did what**
- Orchestrator: Claude Code (Opus 5.5), two `pi-orch` workers at a time. Workers never touched git.
- The orchestrator wrote the plan, ADR-0021 and all simulation rules, plus every implementation-review fix in the simulation. It also ran the balance ladder and added "closing".
- agy (Gemini 4 Neon High, herdr terminal `stick-neon`) reviewed the plan and the implementation.

| Wave | Tasks | Models | Commit |
|---|---|---|---|
| v5-a | v5-arena-speed; v5-audio | mistral; qwen | 6cc8d0b (with sim), 8ce3aaa |
| v5-b | v5-gates-hud; v5-crowd-blitz | mistral; qwen | 1cf265a, d274b72 |
| v5-c | v5-harness-oracle (2 qwen runs truncated at the output limit, then mistral); v5-policy | qwen → mistral; mistral | 11eca98, c87ff0c |
| v5-d | v5-crowd-fix; v5-ui-fix | qwen; mistral | 439e00a, cf1da7b |

**What the orchestrator caught while integrating**
- The ladder showed enemy pursuit made doing nothing a winning strategy, so pursuit was replaced with evasion.
- The dodge-and-hunt policy exposed 30–70 s side-melee stalls, so "closing" was added.
- The FRENZY shader washed the army out to white, so the tint was retuned.
- An audio boot test failed while a worker was mid-edit under load; it passed 3/3 later.
- A full `make check` hit web screenshot timeouts at load 50 from another project's browsers; the rerun passed.

Evidence: [battle-v5-report.md](battle-v5-report.md).


## Battle v6: Crossroads (2026-12-24)

- Orchestrator: measured the v5 stalemate from ladder traces, wrote ADR-0022, the contract section and all simulation rules (clash, road stop, merge, forks, routes, bounty), the review fixes and the balance ladder; protocol parser for the new observation fields.
- Workers (two at a time): qwen4 `v6-fork-view`, `v6-view-fix`, `v6-ux-polish`; mistral-5-nano `v6-hud-audio`, `v6-harness` (blocked on protocol.py, finished by orchestrator), `v6-clash-fx`, `v6-scenario-retune`.
- agy (Gemini Neon): plan review (rebalanced routes, merge traps: formation width, hit radius, boss checks) and implementation review (fork skip on fast clear, parked gates in a clash, bounty via gate, posthumous fire, 3-way thumb travel, sign overflow, balance too easy). All sim items fixed with tests.
- Lesson: whole-army attrition is square-law; per-soldier ally strength must exceed grunts or a small early army can never win, and enemy add-gates must scale by kind hp.

## Battle v7: Feel (2026-12-25)

- Orchestrator: ADR-0023 and contract; all simulation rules (branch roads with squeeze/clamp/median/rejoin and branch-built gates, column-wise stable spots, row compression and flowing columns, SHIELD/BOMBER, LASER/ROCKET, shield armor by weapon), the review fixes, sim performance (layout cache, settled skip, in-place compaction, melee paired-only index), adaptive physics catch-up, balance ablations (branch, shields, bombers) and the ladder.
- Workers (two at a time): qwen4 `v7-branch-roads`, `v7-harness`, `v7-branch-polish`, `v7-median-fix`; mistral-5-nano `v7-perf`, `v7-units-view`, `v7-scenarios2`.
- agy (Gemini Neon): plan review (column-wise compaction instead of back-fill, row compression, shield counters, bomber chain reaction, tuned numbers: all adopted) and implementation review (zombie gate crossings after a bomb blast, empty branch roads, 3-way fork off-by-one, laser double hit, policy bomber priority and branch dodge, static shield/boss walls: all fixed).
- Lessons: ablate before tuning (shields cost 2.6 waves only through bullet soaking for the horde behind; branch roads cost 3 waves only because full-width gates met the army in a lane); an index built before a loop that creates pairs must be updated inside the loop; a web smoke at 7.5 fps software rendering times out under host load 10+, which is infrastructure, not a regression (the same fixture defeats at tick 529 on v6 and v7).
