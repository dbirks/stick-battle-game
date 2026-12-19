# Technical architecture and proposed harness contract

## Development orchestration boundary

POTETO is the owner-selected stack for coordinating the development agent swarm, not a Godot/game runtime library. Its repository skills will be supplied separately; discover and follow them, don't invent setup. Use architectural decision records as the design evolves. Record significant tradeoffs (simulation, adapter contracts, tool selection, data formats, testing/security boundaries) in docs/adr and link test evidence. Keep dev orchestration separate from runtime and the standalone deterministic tests.

## Target stack

Godot 4 stable + matching templates, Compatibility renderer (WebGL 2), GDScript with type annotations, single-threaded web export initially. Native Linux development, Git, Python test runner + Playwright (browser). Choose GUT or gdUnit4 for GDScript tests after checking versions. Optional gdtoolkit lint/format. Avoid C# for this web-first Godot 4 project. Serve exported index.html and companion files with a static HTTP host; test Safari/WebKit and Chromium mobile viewports, plus real phone checks when possible. Do not advertise native offline caching/PWA until verified.

## Simulation design

Use one authoritative typed GDScript simulation, separate from scene/UI visualization. A World/Simulation model owns tick, seeded RNG, entities (stable IDs, team, position, health, stats), gate state, waves, projectiles, outcome and events. InputController converts touch/mouse to a normalized movement command; renderer draws current state with optional interpolation/animations. HUD reads state. No duplicate rule engine in Python.

Proposed fixed simulation tick is 60 Hz; rendering can vary. Update ordering must be defined, e.g., accept latest validated action, move groups and resolve gate crossings, advance agents/projectiles and collect hits, resolve melee damage simultaneously where possible, apply removals/spawns, evaluate win/loss and emit events. Put decisions such as gate precedence and rounding in one documented rule module. Deterministic ordering (stable ID sort, fixed system order), explicit seeded random streams (separate cosmetic RNG), integer/fixed-point quantities when useful, and no dependence on wall-clock for gameplay. Godot physics is not guaranteed deterministic: for this small stylized game use simple custom position/collision calculations and spatial bucketing as scale requires. Built-in physics can still be used for cosmetic effects outside authoritative state.

Repeatability scope: same pinned game build, engine version, initial state, platform and action sequence. Verify it by canonical serialization (stable keys/IDs, quantized representation where appropriate) and state hash at checkpoints. Do not promise bit-identical web/native cross-platform behavior without proving it; compare semantic invariants there. Include build and fixture versions in replay. Native worker can step without drawing at higher than real-time; screenshots require an actual render-capable instance and a completed draw. Cap counts and profile before optimizing. Simple sprites or CanvasItem drawing initially; if needed, batching/MultiMeshInstance2D and spatial indexing avoid O(n²) contacts. No assumption that a fixed tick alone creates determinism.

## Suggested repository structure (not yet implemented)

    game/project.godot
    game/scenes/
    game/simulation/
    game/ui/
    game/tests/
    harness/adapters/
    harness/policies/
    harness/scenarios/
    harness/runner.py
    harness/replay.py
    harness/orchestrator.py
    examples/scenarios/
    docs/
    artifacts/                 # generated, ignored by Git
    Makefile                   # thin stable dev commands

Proposed commands once implemented: make check, make test, make play, make scenario NAME=..., make replay FILE=..., make export-web, make test-web, make smoke. Document actual commands and dependency versions; don't falsely claim these exist now.

## Thin environment interface (inspired by Gymnasium)

The orchestrator knows about game sessions, not Godot internals. Keep adapters replaceable. Initial Python contract:

    launch(config) -> Session
    capabilities() -> {state, pixels, exact_step, reset, touch, ...}
    reset(seed, scenario, observation_mode) -> Observation
    observe(mode) -> Observation
    act(action) -> acknowledgement
    step(action, ticks) -> StepResult
    get_state() -> debug snapshot (privileged; optional)
    screenshot() -> image artifact (optional)
    close() -> cleanup

Where possible, step combines validated action injection, advancement and fresh observation. Each observation carries session id, frame/tick, viewport size, optional pixels or player-visible semantic state, terminal flag, and errors. State debug info for oracles is separate. StepResult distinguishes game over, test timeout/truncation, unsupported capability, infrastructure error and model-policy failure. No adapter claims exact stepping if it only supports sleep. For generic desktop and browser, act + await observable state/timeout is a fallback. A scenario can require capabilities and correctly skip unsupported tests. Session cleanup on errors/timeouts is mandatory.

Game action example: {"kind":"move","target_x":0.28,"hold_ticks":12}, normalized x in [0,1]; start/restart/menu choices separate typed actions; stop/release/cancel gestures explicitly supported. Strip any invalid coordinates/options, cap durations (short horizon), and reject stale session/tick results. Input adapter delivers mouse/touch events through actual control path; internal simulation test can inject the same canonical command. No high-level scenario mutations masquerading as human actions.

- Native Godot adapter: selected MCP for process, snapshots, time control and input. Engine-side scenario loader/step control is a small development-only extension if the MCP does not cover deterministic reset.
- Headless adapter: actual GDScript simulation via native CLI, fixture reset and batch actions; can skip pixel observations.
- Browser adapter: Playwright runs actual exported WASM, screenshot viewport/canvas, input via real touch simulation (Chromium CDP dispatchTouchEvent for drags; use browser-appropriate emulation in other engines); capture console errors and check outcomes. Do not claim native MCP controls release WASM.
- Generic desktop adapter later: rendered Linux window, screenshot/crop, normalized pointer/keyboard injection, real-time only unless the app exposes stepping. Dedicated graphical session/Xvfb when compatible. Avoid manipulating user's unrelated desktop windows. Not a milestone-one requirement.

## Development-only bridges and security

Keep debug endpoints local loopback, session-scoped with auth where applicable, no remote arbitrary exec feature in normal play. Release export excludes test scripts, test fixtures, MCP addons/bridge and model configs wherever practical; verify no debug connection or AI API required. Use isolated per-worker save directories, port and process group; terminate process on timeout. Pin and review third-party tool source and release binary/checksum; avoid unpinned latest or executing arbitrary scenario files. Never commit tokens, internal URLs, session cookies, logs containing secrets, proprietary models or weights.

## Model adapter boundary

Models live in the harness, not game. Model interfaces remain deliberately small:
- Planner: objective + game-specific capability registry + recent structured summary + relevant evidence -> validated scenario/skill plan, not arbitrary executable payload.
- Decision policy: observation (pixels or explicitly allowed state), goal, allowed actions -> short action chunk and optional confidence. Interface to existing self-hosted decision model is unknown; support a mock/safe scripted policy first. **Update 2026-12-19 (observed, not yet an ADR):** the model is `nemotron-3-5-decision-8b` on the LLM Collective, served only at `POST /v1/systemone` (refuses chat). Request: `{model, state: <text>, questions: {<id>: {type: choice|noul|score, instructions, criteria: {<option>: <description>}}}}`. Response: per question `choice` + `probabilities` + `confidence`, or a `noul` probability. Text state only, no pixels, so observations must be player-visible state rendered as text. One probe preferred `+3` over `x2` for a 10-soldier squad, so precompute option consequences in the state text rather than relying on the model for arithmetic. Adapter config/env outside Git; validate/timeout/rate-limit; on offline or failure use deterministic fallback where appropriate, otherwise accurately mark model-specific tests skipped/unavailable.
- Policy controller checks completion, re-observes after a short action chunk, detects stagnation or invalid action, escalates to planner only on meaningful events. Never apply a result to a different session or stale observation.
