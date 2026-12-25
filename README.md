# Stick Battle Game

An original, portrait-first stick-figure army survival shooter and a proving ground for an agentic game-development workflow.

## Project status

**In progress, paused 2026-12-25:** three new game modes behind a mode-select screen. None is playable yet. See [HANDOFF.md](HANDOFF.md).

**Milestone 0 (proof of concept) implemented.** A portrait Godot 4.7.2 catch game (one-finger move, falling collectible, score, restart) runs on a deterministic integer simulation. A Python harness drives it with exact ticks through a dev-only loopback bridge, and random, scripted and LLM decision-model policies play it. Evidence: [docs/evidence/m0-test-report.md](docs/evidence/m0-test-report.md). Milestones 1 and 2 are built in 3D (2026-12-20, [ADR-0009](docs/adr/0009-3d-presentation.md)): a crowd battle with auto-fire, individual melee losses, waves, defeat/retry and shared +/-/×/÷ gates for both armies, on an integer fixed-tick simulation. Evidence: [docs/evidence/battle-test-report.md](docs/evidence/battle-test-report.md). Battle v2 (2026-12-20, [plan](docs/plan-3d-v2.md)) brings the army cap to 1000 on a struct-of-arrays sim ([ADR-0015](docs/adr/0015-soa-simulation.md)), gates applied per soldier by the panel each one crosses ([ADR-0014](docs/adr/0014-per-soldier-gates.md)), grunt/brute/giant/boss enemies and rifle/rapid/spread/heavy pickups ([ADR-0016](docs/adr/0016-enemy-types-and-weapons.md)), front ranks that always fire ([ADR-0017](docs/adr/0017-front-ranks-fire.md)), keyboard steering (arrows, A/D) beside touch drag, and a scrolling arena. Evidence: [docs/evidence/battle-v2-report.md](docs/evidence/battle-v2-report.md). Battle v3 (2026-12-20, [plan](docs/plan-v3-feel.md), [ADR-0018](docs/adr/0018-game-feel-polish-and-audio.md)) adds view-only game-feel polish without changing simulation rules: opaque cel-rim crowd shaders with ally carbines/visors and enemy armor/horns/crowns, contact shadows, recoil/lean/spawn pop-in, muzzle flashes, 4 weapon tracer styles, flying tumble deaths, holographic chevron gates, sunlit rolling-hill valley with wave sky shifts & swaying props, open live-diorama start screen with tactile HUD banners & `SFX` mute toggle, and 13 procedural PCM `AudioStreamWAV` sound effects. Evidence: [docs/evidence/battle-v3-report.md](docs/evidence/battle-v3-report.md).

## Quick start (Linux)

Requires: bash, curl, python3, [uv](https://docs.astral.sh/uv/), xvfb-run (rendered runs only).

```bash
make setup        # pinned Godot 4.7.2 + web templates into .tools/ (checksum-verified), harness venv
make check        # GDScript tests, harness tests, scenarios (x2, identical hashes), replay, web export + mobile touch smoke
make policies     # random vs scripted vs decision-model runs, seeds 1-20 (decision needs LLMC_API_KEY, else falls back and is labelled)
```

Single commands: `make test-gd`, `make test-py`, `make scenarios`, `make replay-check`, `make export-web`, `make test-web`. Play locally: serve the export with `uv run --project harness python -m harness.web.serve artifacts/web` and open the printed URL. Nothing here needs a model service.

## The game

- One-finger horizontal movement near the bottom of the arena; automatic shooting.
- Opposing stick-figure armies march toward the player, physically clash, and lose individual soldiers according to combat strength.
- Shared positive and negative mathematical gates affect both armies. Positioning and enemy routing, not shooting or reversing gates, are the main choices.
- Challenging, fair roguelite runs: survival, meaningful losses, clever decisions, expressive weapon choices and balanced upgrade stacking rather than effortless power fantasy.
- A mobile-friendly browser game built with Godot 4 and typed GDScript; original art, rules, levels, and identity.

## The other goal: reusable agentic development

Build the game and a thin external playtesting harness together. Use deterministic simulation and scripted tests for correctness, native Godot automation for development, and real browser automation for delivery. Optional, self-hosted planning and decision models are development tools only; the shipped game and deterministic regression tests never require an AI service.

The development-agent swarm should use the owner's **POTETO stack** for design, coordination, and execution once its repository skills are installed. Keep architectural decision records (ADRs) as significant choices are made. POTETO and any AI provider are development-side dependencies, never game runtime requirements.

## Start here

1. [AGENTS.md](AGENTS.md) — instructions and definition of done for coding agents.
2. [Game design](docs/game-design.md) — agreed mechanics, proposed defaults, and unresolved design decisions.
3. [Architecture and harness contract](docs/architecture-and-harness.md) — deterministic simulation, adapter interfaces, split between the game and testing tools.
4. [Testing and agent workflow](docs/testing-and-agent-workflow.md) — model hierarchy, scenarios, replay, coverage, performance and evidence.
5. [Research and tool evaluation](docs/research.md) — research links, candidate Godot MCP servers, trade-offs and verification plan.
6. [Implementation roadmap](docs/roadmap.md) — milestone order and acceptance tests.
7. [Architecture decision records](docs/adr/README.md) — decision log, status conventions and template.
8. [Illustrative scenario](examples/scenarios/shared-gate.json) — proposed declarative test fixture, not an implemented runner format.

Do not assume any third-party tool is installed or tested. The first engineering milestone establishes a reproducible local Linux workflow and validates a minimal Godot game in a phone-sized browser before choosing additional infrastructure.

## Container image

On every push to main, GitHub Actions builds the release web export and publishes `ghcr.io/dbirks/stick-battle-game` (tags `sha-<short>` and `latest`). The image is static nginx, non-root, on port 8080, with a `/healthz` endpoint. See [ADR-0008](docs/adr/0008-container-image-ghcr.md). Local build: `make export-web && docker build -f deploy/Dockerfile -t stick-battle-game .`
