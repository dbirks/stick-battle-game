# ADR-0009: 3D presentation over a ground-plane deterministic simulation

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Supersedes: the "2D stick figures" line in game-design.md's confirmed decisions (owner, 2026-12-20: "I was wanting a 3d game"). ADR-0002 still stands.
- Evidence: [3D spike](../evidence/3d-spike.md)
- Implementation verification: Verified 2026-12-20, [battle test report](../evidence/battle-test-report.md).

## Context

The owner wants a full 3D game. ADR-0002 requires one authoritative, deterministic, typed-GDScript simulation that is replayable from seeds and hashes, independent of the renderer and testable without a display. Godot 3D physics is not bitwise deterministic. The game itself is about lanes and fronts: the squad slides left and right, enemies march forward, and gates span the track.

## Options

1. Godot 3D physics bodies as the game state. Rejected: not deterministic, and a crowd of 1000 bodies is expensive on the web.
2. A full 3D integer simulation (x, y, z). Rejected: no rule needs height, so it adds cost for nothing.
3. An integer simulation on the ground plane: x across the track, z along it. All rules (movement, bullets, melee contact, gate crossing) live on that plane. A separate 3D view renders it with height, bodies, animation, camera and effects.

## Decision

Option 3.
- The simulation stays integer and fixed-tick, with an xorshift32 PRNG and canonical-state hashes, extending the M0 `PocWorld` pattern.
- The view reads a per-tick snapshot and never writes game state.
- Crowds are rendered with one `MultiMesh` per team, using procedural stick meshes animated in a vertex shader (spike-proven).
- The camera is a perspective chase camera in portrait orientation.
- 3D gates show their numbers on `Label3D`.
- Effects are capped, and every displayed count comes from the simulation.

## Consequences

- The harness protocol, replay, scenarios and decision loop all carry over. The observation gains z positions, soldier lists and gates.
- A render can never change an outcome, so screenshots test presentation only.
- Performance checks need a real GPU: Chromium using ANGLE on gl-egl with the Intel GPU (see the spike).
- game-design.md's confirmed-decisions line will be amended to point here once this ADR is accepted.

## Verification

- [x] Simulation state hashes match across runs at the same seed and actions (`make scenarios`, `make replay-check`), with combat and gates included: 9 battle scenarios twice, scripted seeds 1-3 replayed, in `make check` at 09bc7c5.
- [x] Rendered native screenshots reviewed: troop counts shown equal the simulation's counts, and gates are readable. Two Glimmer reviews found no wrong count; overlaps they and the orchestrator found were fixed.
- [x] Mobile Chromium on the Intel GPU averages at least 50 fps in the heaviest scripted scenario: 56.1 / 56.1 / 54.9 at host load ~6, after the enemy cap (ADR-0013).
- [x] Touch smoke passes on the deployed URL (sha-09bc7c5, twice).
