# ADR-0002: Godot, deterministic simulation and offline runtime

- Status: Accepted (2026-12-19; baseline verified by Milestone 0)
- Date: 2026-12-19
- Related: docs/architecture-and-harness.md, docs/roadmap.md
- Implementation verification: Verified for Milestone 0, see [M0 test report](../evidence/m0-test-report.md). Engine pin in ADR-0004.

## Context

The initial game is a challenging portrait browser shooter with shared arithmetic gates and real-time stick-figure combat. It doubles as a proof point for an agent-driven development loop. The owner prefers GDScript to C#, and has explicitly removed the idea of AI-driven runtime content. The harness must be capable of reproducing failures and remain useful on bigger games.

## Options

- Engine-led physics and scene nodes as the only authoritative state: idiomatic but deterministic reproduction is not guaranteed.
- A separate duplicated Python simulator: efficient for testing, but drift between production gameplay and tests risks false confidence.
- A single typed GDScript simulation with fixed ticks and seeded content, scene/renderer separation, plus optional external adapters for automated testing.

## Decision

Propose the third approach: Godot 4 stable pinned with matching export templates, typed GDScript, Compatibility renderer, single-threaded web export. Gameplay simulation is authoritative in Godot and independent of model services; the renderer and native/browser/player harness read or drive the same gameplay. Deterministic replay is verified on a pinned build, not assumed across versions or platforms. Do not add extra agent infrastructure to the runtime.

## Consequences and risks

Custom contact and movement rules require explicit implementation and tests. Rendering and browser input are still separate end-to-end concerns. Performance limits and exact engine/MCP versions must be measured. A complete native simulation is not evidence that the mobile browser render works. The tool bake-off may change the selected native bridge; record that choice in a separate ADR after evidence.

## Verification

Milestone 0: minimal movement, collectible, score and restart; exact same seed/actions reproduce canonical checkpoints; rendered native and mobile web tests demonstrate actual input, screenshots, and correct outcomes; game and tests work without local model services. All checked 2026-12-19 on the pinned build (M0 test report); cross-platform repeatability remains unclaimed.
