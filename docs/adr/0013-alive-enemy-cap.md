# ADR-0013: Cap the number of enemies alive at once

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator; independent reviewer at goal close
- Related: ADR-0011 (GPU perf target), [docs/contracts/battle.md](../contracts/battle.md) "Waves", c3c16f2 (quadratic budget)
- Supersedes / superseded by: none
- Implementation verification: Verified 2026-12-20, [battle test report](../evidence/battle-test-report.md).

## Context and problem

The browser build must hold at least 50 fps on the Intel GPU in the heaviest scenario (ADR-0011). It misses: means of 42-54 fps over 9 runs at host load 7-12, with the single-threaded wasm simulation at about 7.5 ms per tick and the views at about 4 ms.

The cost scales with soldier objects. Small restructurings of the hot loops gave under 10% (an A/B of a counting-sort fire index gained 6%, inside the noise; reverted).

The quadratic wave budget (c3c16f2) also means the game can produce far more enemies than the "heavy" benchmark: wave 35 has about 2600. So no fixed benchmark bounds the real game, and "the heaviest scenario" is undefined.

## Options considered

- Rewrite soldiers as packed struct-of-arrays in every subsystem. This is the largest speed-up (GDScript packed access is several times cheaper than object properties), but it changes every subsystem, the contract and the views. It is a separate project.
- Run the simulation at 30 Hz with per-tick constants doubled. This halves the simulation cost, but changes every rule constant and fixture and needs render interpolation.
- Cap enemies alive at once; groups due while the cap would be exceeded wait. This bounds the heaviest possible frame, keeps every rule, and changes nothing below the cap.

## Decision and rationale

Add `MAX_ALIVE_ENEMIES` (starting value 600) to the contract.
- Waves emit events whose `t <= wave_tick`, instead of `t == wave_tick`. This is identical when nothing waits.
- A due group whose spawn would take the living enemies above the cap stays pending. Later groups wait behind it, preserving order; strips are never held.
- A wave cannot clear while a group is pending, so the full budget still arrives.
- Enemy gates clamp growth to the room left under the cap: the group cap is `min(GROUP_CAP, before + room)`, and the `gate` event reports it. The first version only held spawns; the independent review showed ×2 gates taking six 100-groups to 1200 alive (fixture `battle_alive_cap`).

The heavy benchmark is then defined at the cap, as the heaviest scene the game can produce.

## Consequences and risks

- Late waves arrive in a stream instead of all at once. This may lower late difficulty, so the long-run balance check must be repeated.
- Fixtures above the cap are delayed, not rejected.
- If the cap must drop below what feels like a crowd, move to the struct-of-arrays rewrite. That is also the revisit trigger if real phones need more headroom.

## Verification and acceptance criteria

- [x] Unit test: with groups due that would exceed the cap, living enemies never exceed `MAX_ALIVE_ENEMIES`; the held group spawns once there is room; the wave clears only after it (red: peak 800). Also under gates (`battle_alive_cap`, red: 1200).
- [x] Bit-identical below the cap: the 8 earlier battle scenarios keep their hashes; seeded `hash_run` 1-5 × 4000 is unchanged.
- [x] `make perf-web` on the capped heavy scenario meets the ADR-0011 target: 56.1 / 56.1 / 54.9 fps at load ~6 (game code 09bc7c5).
- [x] The long-run balance check still ends in defeat: scripted seeds 1-5 fall at waves 35, 38, 30, 43 and 23 (by tick 68190 at the latest; three seeds needed more than 40000 ticks).
