# Testing strategy and hierarchical agent workflow

## Development swarm

The POTETO stack is the intended orchestration layer for development agents. Use its repository skills once the owner supplies them to drive design, task assignment, review, dependency ordering, agent isolation and integration. Do not confuse that development workflow with the game's external test-policy hierarchy below. The coding agents should produce and maintain ADRs for meaningful design decisions, identify independent acceptance tests, link evidence and ensure one owner/controller per affected file or game session. The released game and deterministic tests remain independent of the stack.

## Objective hierarchy

No models inside the shipped game. The large self-hosted LLM is useful as development-side test planner and diagnostic assistant; the fast decision model or scripted controllers carry out actions. Treat both as replaceable, optional policy providers. Start with deterministic logic tests and mocked plans; no RL training required.

Large model receives game rules/capability descriptions, goals, recent coverage and prior failures; proposes small validated scenario plans/skill sequences. It need not decide every frame. The orchestrator launches an isolated worker and routes skills to a deterministic scripted policy, simple state heuristic, or vision model. Fast model receives minimal player-visible frames/goal/allowed-action schema and emits bounded actions at a chosen cadence (experiment 5-10 decisions/s, not a guarantee). Freeze/step native simulation when waiting where supported; evaluate real-time browser play separately. Re-observe after action chunks and replan at wave transitions/failure/stagnation. Batch independent workers if resources allow; prioritize meaningful tests, not token consumption.

Skill registry ideas: start/restart, move_to, approach_gate, avoid_gate, track_enemy, survive_wave, choose_upgrade, explore, intentionally_trigger_defeat. Define preconditions, goal predicates, allowed inputs, timeout, observation mode, deterministic fallback. A goal may be intentional defeat or rare edge coverage, not simply maximize score. Never let the policy alter scenario state or assertions when performing a player-facing test. A planner may propose new skills/test scenarios; validate code/fixtures before execution and keep their version and audit trail.

## Test layers

1. Static/import: Godot import/parse errors, warnings relevant to correctness, lint and type checks.
2. Unit: gate math, rounding/clamping and single application, spawn seeds, timers, movement bounds, projectile damage and health/death.
3. Simulation integration: fixed initial fixture, action schedule at ticks, assert event sequence and state hashes. Stress/fuzz generated seeds and actions; collect invariant violations independently of policy. 
4. Native end-to-end: drive actual input, inspect rendered screen and structured state. Record screenshots at assertions, console/error logs, selected replay.
5. Web end-to-end: export and host locally, test portrait sizes and touch, Start/restart, gate visibility, melee clarity, overlays, viewport scaling, console errors and no model dependency. Chromium and WebKit emulation where supported; real phone smoke still necessary for performance/browser quirks.
6. Optional model exploratory runs: state heuristics, random and stationary baselines, goal-directed vision only; compare coverage, skill success, speed, failure types. No assumption that a policy loss is a bug.
7. Human playtest: periodic feel and fairness checks. Automated tests cannot establish fun.

## Example scenario definition

See examples/scenarios/shared-gate.json, an illustrative v0 proposed format (not Stagehand API or implemented runner). A fixture establishes initial conditions and known seed. Steps specify normal player input and tick budgets. Oracles independently check expected effects, state invariants and outcome. Validate shape, IDs, bounds, time, capabilities and expectations. For external adapters that lack exact ticks, use event waits and semantic expectations instead of claiming exact replay.

Initial scenarios:
- POC: drag left/right to collectible, increase score once, restart resets state, replay identical checkpoints.
- Ally multiply: 10 x2 -> 20 once; repeated frames inside the gate do not amplify again.
- Enemy divide: 40 /2 -> 20 once; shared gate uses independently tracked crossing per group (unless experimenting with limited-use rules).
- Positive versus multiplier under small and large squads; rounding/cap/zero.
- Gate avoidance possible given movement speed and telegraphed time; bait enemy toward shrinking gate if enabled.
- Small vs large army; melee both sides lose individuals per declared stats; dead units cannot fire.
- Projectiles, failed collision and simultaneous depletion; negative health/troop counts prohibited.
- No movement bot, seeded random movement, intentionally bad route, good heuristic route.
- Defeat and rapid restart; no leftover entities or held inputs.
- All model endpoints offline: deterministic tests and web play succeed.
- Stress max intended entities and projectiles; one worker first, then parallel. Compare baseline and changed build on matched hardware.

## Determinism and regression evidence

Any exploratory bug becomes a candidate regression: preserve fixture/seed, build SHA, engine version, policy/version, actual action/tick trace (not just model prompt), last good state, failure state, predicate, logs and screenshots. Replay under the same build; minimize input sequence if possible while retaining failure. Store small permanent fixtures in Git, bulky runtime outputs outside. Test result taxonomy: confirmed assertion violation, policy fails objective, visual anomaly requiring review, test/fixture invalid, crash, timeout, unavailable dependency, infrastructure problem. Don't convert all failures into bugs.

Tests are code. No unapproved automatic rewriting of assertions or baselines to pass a test. Separate candidate behavior discovery from verified regression. Never let a model directly mutate game source from an unreviewed test-plan object. Keep a bounded, declarative goal registry or reviewed scripts. If using any MCP arbitrary-eval feature for a local fixture, constrain to trusted isolated dev instances only and prefer explicit fixture loading.

## Metrics and diagnostics

Per run: wall time, simulation ticks / wall seconds, decision requests/sec, policy response p50/p95 latency, render capture time, model error/timeouts, actions taken, seed, wave reached, survivors, gate choices/crossings, enemy casualties, coverage by event/branch and game outcome. Native real-time and browser visual tests: sustained measured FPS, frame time p95, peak entity count, memory, errors and screenshots. Compare baselines on same device/config. Target thresholds chosen after POC; demo speed numbers are examples, not measured. Limit concurrency by GPU/CPU/memory; batch frames or state only if useful and supported. Track rare event coverage, risk from changed modules, and deduplicate tests by behavior rather than storing every run.

## Development feedback loop

Coding agent changes feature -> focused deterministic test -> native visual/input test -> web smoke as relevant -> exploratory policy runs -> verify bugs with replay -> fix -> add regression -> rerun suite. The large LLM can prioritize tests using diff and coverage, generate new plans and summarize evidence. Use smaller fast controllers for repetitive actions; all fundamental correctness tests remain independent of model output. No model service required for production.
