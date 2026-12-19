# Instructions for development agents

## Mission and scope

Build an original challenging portrait mobile-browser stick-figure army shooter and a reusable local agentic playtesting workflow. Read README.md and all docs before coding. Treat the design decisions there as requirements; clearly identify provisional choices and do not silently revert user-rejected ideas.

- Godot 4 stable (pin an actual version and matching export templates), typed GDScript, Compatibility renderer, single-threaded web export initially.
- Keep game simulation independent of renderer and test orchestration. One authoritative implementation of gameplay; no parallel imitation of combat rules in Python.
- No runtime AI API, remote model dependency, base-building, forced advertising, or copied commercial assets/levels/interface.
- Both teams use the gate mechanic; do not implement shooting gates as the core mechanic. One finger, automatic shooting, melee clashes with individual losses, meaningful difficulty.
- Model integrations are optional local development-only services. Keep model credentials/endpoints out of Git and release artifacts. Do not expose debug ports or unrestricted execution to the internet.

## POTETO stack and swarm coordination (owner requirement)

Use the **POTETO stack** (spelled P-O-T-E-T-O; also referred to by the owner as Pystack) to drive the agent swarm's design, planning, implementation, testing, review and coordination throughout the project. The owner will set up the corresponding agent skills in this repository later. Their source, exact commands, and configuration are not yet known; do not invent a package, skill syntax, or installation instructions.

- **Installed:** pstack v0.15.51, vendored in `.agents/` (see `.agents/VENDORED.md`), also reachable through `.claude/skills`. Entry point `.agents/skills/poteto-mode/SKILL.md`; in Claude Code read `.agents/docs/harness/claude-code.md` first. Orchestrator and pi worker fleet: [ADR-0003](docs/adr/0003-pstack-vendoring-and-swarm.md).
- Before work, discover and read the installed POTETO skills and follow their workflow. If absent, report which setup information/skills are missing. Keep this handoff ready; do not silently replace POTETO with a different orchestration stack or claim it has been configured.
- Use the stack to decompose each milestone into bounded design tasks and acceptance criteria, assign non-conflicting ownership to agents, coordinate dependencies, integrate changes, and arrange independent review and playtesting.
- Keep each implementation agent's scope, branch/worktree (as appropriate), test worker, artifacts and state isolated; do not concurrently edit the same scenes or drive the same game instance.
- Keep a shared decision log, task status and evidence. Review design and test results before integrating. Avoid overbuilding the swarm infrastructure; the existing stack should orchestrate, not become a new runtime dependency of the game.
- Runtime model policies in the external playtesting harness are distinct from the POTETO development-agent swarm. Both the shipped game and deterministic regression suite must work without POTETO/model services.

## Architecture decision records (ADRs)

Create and maintain ADRs in [docs/adr/](docs/adr/README.md) as the work proceeds. For nontrivial architectural choices, write or update a proposed ADR before implementing, include design context, alternatives, decision, rationale, consequences, risks, and acceptance/verification criteria. Update status and evidence once the choice is made and tested. Link the ADR in the relevant task, docs, code review or commit. Do not silently rewrite accepted history: create a new ADR that supersedes the previous record. Keep ADRs concise and focused; routine local code changes do not need one.

Use POTETO to coordinate design discussions, independent review and ADR ownership. The ADR documents the actual decision; it does not replace implementation evidence or tests.

## Development loop

1. Read the relevant design, coordinate the task through POTETO (once its skills have been configured), and identify a narrow task with objective acceptance criteria. Write a proposed ADR for a meaningful design decision before implementation.
2. Add or update a regression scenario before or alongside implementation; distinguish planned / implemented / verified.
3. Make the smallest coherent change. Use typed GDScript; explicit inputs and outputs; data-driven parameters; versioned fixtures.
4. Import/parse/lint, run logic and integration tests, then exercise the feature in a native running Godot build. Inspect logs, actual screenshots and game state.
5. When the task affects controls, rendering, layout, export or user experience, test the exported build at a mobile browser viewport with accurate touch inputs and inspect screenshots.
6. Diagnose failures, fix them, rerun related and existing regression tests. Never weaken tests merely to pass. Do not conflate a failed player policy, infrastructure failure, or timeout with a confirmed bug.
7. Record commands, versions, seed, action trace, assertions, screenshots and remaining limitations. Update associated ADR status and link evidence; have the designated swarm reviewer verify decisions and results. Commit only verified changes (or clearly label incomplete planning/prototypes). Never claim a test ran if it did not.

## Rules of testing

- Prefer small deterministic fixtures to waiting through long runs; then run full-game smoke tests.
- Use the same input controller for real and simulated players; for vision policy evaluation give only player-visible observations and goals, with state assertions kept outside the policy.
- Use exact simulation ticks, not wall-clock sleeps, where the adapter supports stepping. Use timeouts and event waits otherwise. Record nondeterministic outputs and replay actual actions.
- Do not assume engine physics, random sequences across engine versions, or floating-point operations across platforms are bitwise deterministic. Prove repeatability with canonical serialized state and hashes on a pinned build.
- Bound and validate inputs, time, resource use, state writes and fixtures. Keep one controller per game instance, with distinct run directories, ports and save data. No arbitrary-code execution in public builds.
- Never auto-approve changed screenshot baselines without investigation. Use stable scenes/settings and explicit review for human-facing polish.
- All core tests and release builds must work with both local model endpoints offline.
- No need for a custom MCP server, multiple editors, RL training, or a dashboard until the minimal workflow proves a need.

## What counts as done for the first task

Implement only the proof of concept in docs/roadmap.md (movement, collectible, scoreboard, restart). Verify actual input, screenshot, state observation, repeatability, CLI test exit status, web export and mobile browser smoke. Compare candidate tools in docs/research.md on an isolated local project and pin the chosen versions; if unavailable, document the blocker and use Godot CLI plus a simple adapter. Provide a compact test report and clear follow-up tasks.
