# Plan: 3D crowd battle (Milestones 1 and 2 in 3D)

Status: proposed 2026-12-20, awaiting owner approval of the goal. Orchestrated with pstack `/pstack:poteto-mode`, with pi workers per ADR-0003.

## Scope

A playable 3D portrait mobile-browser run, with the existing roadmap content for Milestones 1 and 2:
- One-finger slide with automatic fire. Soldiers have stable IDs and fire bullets. Melee attrition is individual and visible.
- Enemy waves, defeat and retry.
- Shared arithmetic gates (+N, -N, xN, /N) that both armies cross, applied once per crossing, with telegraphing.
- Start, retry and result screens, and HUD counts for both armies.

Out of scope for now: Milestone 3 (weapons and upgrades, roguelite run), real phone tuning, audio beyond placeholders, and final art.

## Architecture (ADR-0009)

```
input (touch/mouse/harness) -> InputController -> BattleWorld (integer sim, fixed 60 Hz)
                                                      | snapshot (read-only)
                                                      v
                              BattleView3D: crowds (MultiMesh), gates, camera, HUD, FX
```

- `game/simulation/battle/`: `BattleWorld`, plus `Army`, `Soldier`, `Gate` and `WaveSpawner` data, all integer.
  - It has an authoritative rules table, tick order and canonical state at schema 3, with a sha256 hash.
- `game/view3d/`: stick mesh and shader, crowd renderer, arena/environment/camera, gate visuals, HUD, and capped hit/death effects.
- `game/scenes/battle.tscn`: binds input, simulation and view. It becomes the main scene. The M0 POC stays as `poc.tscn` for regression.
- Harness:
  - Protocol v1 is unchanged. Observation schema 3, a new `battle` scenario type, and fixtures for the fairness examples in game-design.md.
  - Policies: random; scripted, which routes to the better gate by explicit arithmetic; and decision.
  - The decision policy sends Nemotron a choice of gate lane only when a gate is approaching, not on every tick.

## Phases and units

Each unit has a contract owned by me, a single worker that owns its files, a GDScript or harness test, and my review followed by a commit. Up to 5 workers run in parallel, about 60% Mistral 5 Nano, 30% Qwen 4 and 10% Muse Glimmer.

| Phase | Unit | Owner | Depends on |
|---|---|---|---|
| A foundations | ADR-0009/0010/0011, `docs/contracts/battle.md` (rules, tick order, schema 3, snapshot API, file ownership), typed stubs | orchestrator | none |
| B sim (parallel) | B1 armies, movement, formation, width | Mistral | A |
| | B2 auto-fire, bullets, hits (stable IDs, no duplicate kills) | Mistral | A |
| | B3 melee engagement and attrition | Qwen | A |
| | B4 gates: math, cap, floor, crossing-once, both teams | Mistral | A |
| | B5 waves, spawner, telegraph, difficulty budget, defeat | Qwen | A |
| C view (parallel with B, against a snapshot fixture) | C1 stick mesh, shader, crowd renderer (states: run, attack, die, flash) | Mistral | A |
| | C2 arena, environment, chase camera, portrait framing, safe areas | Mistral | A |
| | C3 gate visuals, Label3D, HUD counts, start/retry/result UI | Qwen | A |
| D integration | `BattleWorld` composition, `battle.tscn`, input binding, main scene switch | orchestrator + Mistral | B, C |
| E harness | schema 3, battle scenarios (fairness examples, bad and good routes, zero, cap, repeat-trigger), replay | Mistral, Qwen | B, D |
| | policies: random, scripted gate-router, decision gate-chooser (Nemotron, offline fallback) and a 20-seed comparison | Mistral | E |
| F verification | rendered screenshot review | Glimmer | D |
| | GPU web performance test (ANGLE gl-egl, ≥50 fps target), touch smoke, CI, image, deploy request to home-k8s | orchestrator | D |
| | independent review | Claude reviewer | all |

## Done when

- `make check` passes with the model offline: GDScript tests, harness tests, POC and battle scenarios twice with identical hashes, replay, and web touch smoke.
- Planted regressions are caught: a gate applied twice, a negative count, a duplicate kill.
- Native rendered screenshots reviewed by Glimmer show 3D stick armies, readable gates, and HUD counts that equal the simulation's counts.
- The GPU web perf test meets its target in the heaviest scenario, with the numbers recorded.
- Random, scripted and decision gate-chooser are compared over 20 seeds on mean surviving troops and waves cleared, recorded in a committed report with latency and fallbacks.
- The deployed URL runs the new build and the touch smoke passes there.
- ADRs 0009-0011 are closed with evidence, and the roadmap's M1/M2 boxes reflect the truth.
