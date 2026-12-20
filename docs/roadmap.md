# Implementation roadmap and acceptance criteria

Status: Milestone 0 done (2026-12-19). Milestones 1 and 2 built in 3D ([ADR-0009](adr/0009-3d-presentation.md)) on 2026-12-20, with the gaps listed under each. Milestones 3-5 not started.

## Before milestone 0 — POTETO skill setup and design records

The owner intends to supply the POTETO stack skills later. Locate and read them before delegating work, confirm the invocation/configuration with the owner, and document installation/version/security. Use the stack to coordinate the swarm's design, planning, task assignment, implementation, testing and reviews. If skills are not yet available, surface that setup blocker rather than guess commands or silently substitute another stack. Establish docs/adr/ as the decision log; write proposed ADRs for consequential choices as work progresses, validate with evidence, and supersede rather than rewrite accepted records.

## Milestone 0 — prove end-to-end agent development

1. Detect local Linux dependencies (Godot version, matching export templates, Python, browsers, Git, optional display). Do not assume the author/chat workspace is the same Linux box.
2. Scaffold a portrait 2D Godot project using typed GDScript and Compatibility renderer. No external assets needed for initial tiny proof.
3. Implement one stick figure that moves horizontally with touch/mouse, one collectible, score counter and restart. Separate simulation and visuals, seeded fixture and fixed tick from the beginning.
4. Evaluate native MCP options with identical scenario and existing tools (see research); select one, pin version, document install and local-only security. Minimal CLI checks continue without MCP.
5. Implement thin Python adapter + scripted controller with reset, action, observation, exact-step when supported, close; scenario + simple deterministic assertion. Record trace, seed/state and rendered screenshots where available.
6. Add basic GDScript test, one end-to-end native visual test and one deterministic replay. Simulate failures and verify nonzero result; distinguish skipped capabilities and infrastructure.
7. Use matching templates, create single-threaded Web export, serve locally, Playwright mobile touch test, screenshots and console logs. Provide phone URL instructions or static hosting later, no publication by default.
8. Demonstrate coding agent can make a small modification (e.g., adjust collectible behavior), independently drive game to observe outcome, detect an intentionally failing test, correct code and rerun. Do not pretend this happened without evidence.

### Milestone 0 gates

Status 2026-12-19: all gates passed; evidence per gate in [docs/evidence/m0-test-report.md](evidence/m0-test-report.md). Limits: Chromium mobile emulation only (WebKit and real phones untested).

- [x] Clean import and no blocking errors.
- [x] Native process launches and stops reliably.
- [x] Nonblank screenshot and known position/score observable.
- [x] Real input moves stickman; boundaries respected; collectible score changes exactly once.
- [x] Restart resets tick, score and inputs.
- [x] Same pinned seed/action sequence matches canonical checkpoint states on repeated runs.
- [x] Intentional regression is detected with evidence and proper status/exit.
- [x] Mobile-sized exported web build boots, responds to touch drag, restarts and does not crash.
- [x] No model endpoints or debug bridge required for public gameplay; test infrastructure excluded from release where possible.
- [x] Reproducible dependency setup, commands and concise evidence report committed.
- [x] POTETO skills verified and swarm workflow documented, with isolated task ownership.
- [x] Significant architecture choices recorded in ADRs, linked to decisions and verification evidence.

## Milestone 1 — playable combat sandbox

One-finger horizontal movement with automatic fire. Individual stable-ID soldiers, basic ally/enemy squads, bullets, deterministic health and melee attrition with visible physical contact, waves and defeat/retry. Fixed seeded fixtures for combat, no negative health/count, no ghost actions, no duplicate kills. Clear UI and sound placeholders. First profile and mobile test.

Status 2026-12-20: built in 3D; evidence in [docs/evidence/battle-test-report.md](evidence/battle-test-report.md). Not done: sound placeholders. Mobile testing is Chromium emulation on one Intel GPU, not real phones.

## Milestone 2 — shared mathematical gates

Implement gate math and single group-cross tracking, telegraphed incoming gates, both armies affected, positive/negative options. Test good/bad routes, fairness and group width. Start with fixed encounters; experiment with enemy baiting as the signature mechanic. No shooting gates. Test zero, floor, cap, repeated-trigger and reset behavior. Render counts and gate labels truthfully.

Status 2026-12-20: gate math, single crossing per (strip, group), both armies, telegraphed strips, and zero/floor/cap/repeat/reset fixtures are built and tested; counts and labels were reviewed against the simulation. Not done: the enemy-baiting experiment and good/bad route fairness tests beyond the policy comparison.

Battle v2 update 2026-12-20 ([plan](plan-3d-v2.md), [report](evidence/battle-v2-report.md)): gates now apply once per (strip, soldier) by the panel each soldier crosses ([ADR-0014](adr/0014-per-soldier-gates.md)), the army cap is 1000 ([ADR-0015](adr/0015-soa-simulation.md)), and four enemy kinds plus four weapon pickups exist as data ([ADR-0016](adr/0016-enemy-types-and-weapons.md)); this starts Milestone 3's weapon types and difficulty budget. Still not done: upgrade choices, a run summary, sound, and a human playtest.

## Milestone 3 — roguelite run

Seeded wave sequencing and deterministic difficulty budget; two weapon types, limited data-driven upgrade choices and tradeoffs, carry losses across waves. Start/death/retry UI, run summary. Iterate on tough but fair and meaningful choices instead of guaranteed snowballing. Headless and native stress tests, browser smoke, a human playtest. No procedural generation via AI or online service.

## Milestone 4 — adaptive development-side testing

Mock planner, deterministic and random/baseline policies, validated vision-policy interface with self-hosted model configuration external to Git, offline fallback. Model planner picks objective/skills and collects summarized results, fast controller executes short action chunks; do not call large LLM on every frame. Compare against only scripted policies on coverage and reproducibility. Add parallel isolated workers, bounded queues, failure taxonomy, replay/minimize and promote confirmed bugs to regressions. Measure throughput, response p95 and resource limits. Add generic Linux desktop adapter only if needed for a second game.

## Milestone 5 — polish/ship

Test representative phone browsers and hardware, fit portrait viewport and touch, accessibility/readability, latency/performance, audio user gesture constraints and failure messages. Tune difficulty by empirical results and human enjoyment. Release to static hosting only after user wants it. Verify no debug ports, model credentials or dependencies, or accidental third-party proprietary content. Maintain game and deterministic regression suite for future changes.

## Important non-goals until proven necessary

No custom engine, large-scale RL training, arbitrary autonomous code execution against production, full dashboard, analytics backend, multiplayer/service, base building, complex economy, overbuilt microservices, or permanent meta-progression. Preserve reusable interfaces but only implement current needs.

## Unresolved information

POTETO skill source is settled (pstack, ADR-0003), but the swarm is not yet exercised; exact Godot/version availability and Linux graphics setup; preferred MCP after bake-off; shape of existing self-hosted decision model (pixels + goal? action format? endpoint?), hardware/model latency, preferred static hosting and target phone. Default to mocks and incremental evidence. These are not prerequisites to milestone 0 if basic dependencies can be detected.
