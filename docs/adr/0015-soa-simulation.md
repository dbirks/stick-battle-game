# ADR-0015: Struct-of-arrays soldiers so the army can reach 1000

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator; independent reviewer
- Related: [plan-3d-v2.md](../plan-3d-v2.md) item 5, ADR-0011, ADR-0013 (its revisit trigger)
- Implementation verification: Verified 2026-12-20: bit identity before rule changes, profile, GPU test ([v2 report](../evidence/battle-v2-report.md)).

## Context and problem

The owner wants more than 300 allies. Measured in ADR-0013: the simulation, not the GPU, limits the browser frame rate. It costs about 6 ms per tick in wasm for about 900 soldiers, bound by GDScript object property access. Two micro-optimizations gained under 10%. The rendering spike drew 1000 figures at 52-57 fps.

## Options considered

- Keep objects, raise the cap: the frame rate falls below target. Rejected by measurement.
- Fewer simulated soldiers, with each one standing for several: breaks "individual soldiers" and per-soldier gates.
- Struct-of-arrays: parallel `PackedInt32Array`s per army (id, x, z, hp, slot, foe, cd, type, weapon), with indexes instead of objects, written in tight loops.

## Decision and rationale

Struct-of-arrays in `BattleState`, with every subsystem rewritten to index into it. `ARMY_CAP` becomes 1000. Canonical state keeps the same rows (schema bumped to 4), so hashing and the oracle keep their meaning.

## Consequences and risks

This touches every simulation file, the views and the tests. Workers convert one subsystem each against a contract-first state API. For subsystems whose rules don't change, it is proven bit-identical to the object version before any rule changes land.

## Verification and acceptance criteria

- [x] Before the v2 rule changes: SoA gives identical hashes to the object version: every event of 5 seeds × 12000 ticks and the heavy scenario, and all 9 battle scenarios ([evidence](../evidence/soa-bit-identity.md)).
- [x] Native profile of the heaviest scenario: faster per soldier. (A first guess said 3×; a micro-benchmark measured 2.2× on a movement loop, and the conversion measured 1.8× per tick: [evidence](../evidence/soa-bit-identity.md).)
- [x] GPU test: the new heaviest scenario (1000 allies against the alive-enemy cap) at ≥50 fps mean, with host load recorded: 57.7 / 57.7 / 57.7 fps at load 8.2 / 7.7 / 8.3 (Intel HD 630, ANGLE; `artifacts/perf/perf-20261220T0853*.json`, `…0854*.json`).
