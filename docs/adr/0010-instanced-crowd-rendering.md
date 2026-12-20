# ADR-0010: Instanced procedural crowds with shader animation

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Related: ADR-0009, [3D spike](../evidence/3d-spike.md), docs/contracts/battle.md "View"
- Implementation verification: Verified 2026-12-20, [battle test report](../evidence/battle-test-report.md).

## Context

Armies range from 1 to 300 allies, plus up to several hundred enemies, rendered through WebGL2 on phones. Every figure must visibly march, fight and die. We have no art assets and must not copy any.

## Options

1. One `Node3D` per soldier, with an `AnimationPlayer` on a skinned mesh. Simple, but the node and skeleton cost per soldier is too high on the web for hundreds of soldiers, and it needs a rigged asset.
2. One `MultiMesh` per team with a procedural stick mesh (cylinder limbs and a sphere head, 132 triangles). Body parts are tagged in UV, and a vertex shader poses the run, attack and hit flash from instance custom data. The instance buffer is written in bulk each frame.
3. Billboard sprites. Cheap, but not the 3D look the owner asked for.

## Decision

Option 2. Deaths are a few separate short effects (at most 64 at once), driven by `kill` events. Bullets get their own MultiMesh.

## Consequences

- One draw call per team. The spike drew 1000 figures at 52-57 fps on an Intel HD 630 in mobile Chromium.
- Animation is cosmetic and phase-shifted per instance, so it has no gameplay effect.
- Figures can't vary in shape per instance beyond color and pose. Good enough for stick figures.

## Verification

- [x] The crowd view renders allies and enemies from a live state, and a screenshot review shows run and attack poses plus team colors: two Glimmer reviews ([1](../evidence/battle-visual-review.md), [2](../evidence/battle-visual-review-2.md)), plus orchestrator inspection of the frames. CrowdView writes preallocated buffers, checked float-exact against the original method (a2e727a).
- [x] The GPU perf test (ADR-0011) meets its target in the heaviest scenario: 56.1 / 56.1 / 54.9 fps at host load ~6, with views at 2.7-2.9 ms per frame.
