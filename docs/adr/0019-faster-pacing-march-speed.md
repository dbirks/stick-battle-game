# ADR-0019: Faster pacing through a per-game march speed and a tighter generated-wave schedule

- Status: Accepted (2026-12-23)
- Date: 2026-12-23
- Owner / reviewers: orchestrator (Claude Code); verification by the deterministic suite and the policy comparison
- Related: ADR-0013 (alive cap), ADR-0014 (per-soldier gates), ADR-0016 (kinds and weapons), ADR-0018 (feel); [contract](../contracts/battle.md)

## Context and problem

Owner feedback (2026-12-23): "we need to make it like a little bit faster so that things come out quicker."
Measured at `5fb3359`: a strip spawns 54 m out and moves 90 units (0.09 m) per 60 Hz tick, so it takes 10 s to reach the
army. Waves 0 and 1 hold their first group back 240 ticks (4 s), strips in a wave are 150 ticks (2.5 s) apart, and a
cleared wave waits 90 ticks (1.5 s) before the next one starts.

## Options considered

1. **Raise `GATE_SPEED` for everything.** It's simple, but every gate and pickup fixture, and several unit tests, derive
   crossing ticks from 90 by hand (e.g. "the front row crosses at tick 599"). Retiming them all risks weakening checks.
2. **Run the simulation faster than 60 Hz.** Hashes stay intact, but everything speeds up together, including lateral
   steering and fire. A 60 Hz display would then get 1 or 2 ticks per frame, which judders.
3. **A per-game `march_speed` for strips, pickups and scenery, plus a tighter generator schedule (chosen).** Fixtures keep
   `GATE_SPEED`, so their timings and hashes are unchanged. Generated games march at `GEN_MARCH_SPEED = 150` (strips arrive
   in 6 s instead of 10 s).

`ENEMY_MAX_SPEED` (150) stays: it is part of the bullet hit window in `fire.gd`, so changing it would change hit results.

## Decision

- `BattleState.march_speed`: `GATE_SPEED` (90) when the fixture has waves, otherwise `GEN_MARCH_SPEED` (150). A fixture may
  set `march_speed` (30..300). Canonical state carries it only when it differs from `GATE_SPEED`, so fixture hashes hold.
- Strips and pickups move `z -= march_speed`; the arena scenery scrolls at the same speed.
- Generated waves: `GROUP_LEAD` 240 → 100; grunt group spacing `60 + rng % 61` → `40 + rng % 41`; grunt speed
  `110 + rng % 41` → `130 + rng % 21`; `KIND_SPEED` 110/90/80 → 130/110/100; brute/giant/boss `t` 90/150/200 → 60/100/140;
  strips `t = 30 + 150 i` → `20 + 80 i`; pickup `t` 105 → 60; `WAVE_GAP` 90 → 50. The RNG draw order is unchanged.

## Consequences and risks

- Generated games are harder: enemies arrive sooner, so there is less shooting time before contact. The 20-seed policy
  comparison is rerun and recorded, and the scripted policy must still clear several waves.
- Replays and policy results recorded before this change no longer reproduce generated games. Fixture scenarios do.

## Verification

- [x] `make scenarios`: all 13 battle fixtures ×2 give the same final hashes as v2/v3 (e.g. `battle_gate_mul` `4fc56219869c`,
  `battle_pickup` `e333122dd1ea`). `make test-gd` 181/181, pytest 182/182. `make replay-check`: M0 3×212 identical, battle 3×200
  identical (new finals `084acc46b3b9`, `4cf8637377e9`, `df2d95aeb765`, as expected for generated games).
- [x] New unit test `test_waves.gd:test_march_speed_defaults_and_motion`.
- [x] Policy comparison, seeds 1-10, 12000 ticks, offline: scripted 16.1 waves mean, 10/10 survived (v2 at the same budget:
  12.95); random 2.3 waves, 1/10 survived (v2: 3.05). Progress comes faster for a player who steers, and the gap between
  skilled and unskilled play is wider.
