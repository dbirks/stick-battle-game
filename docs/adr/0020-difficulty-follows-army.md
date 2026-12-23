# ADR-0020: Difficulty follows the wave and the player's army

- Status: Accepted (2026-12-23)
- Date: 2026-12-23
- Owner / reviewers: orchestrator (Claude Code); verified by the deterministic suite and the policy ladder below
- Related: ADR-0013, ADR-0014, ADR-0016, ADR-0019; [contract](../contracts/battle.md); `harness/policies/battle.py` (`idle` policy)

## Context and problem

Owner (2026-12-23): "the game seems to like play itself if I just let it sit there. Once I get to a certain maximum
point ... we just need to rescale it ... them just mowing through people."

Measured at `5408d60` with a new `idle` policy (never touches the screen; seeds 1-6, 24000 ticks): idle cleared
**11.3 waves** on average, and 2 of 6 runs were still alive after 6.7 minutes. Per-soldier ×3 and large + panels take the army
to the 1000 cap by about wave 6 (seed 2: 979 allies at tick 2600). After that, 72 front-rank shooters out-damage an enemy budget
that grows only with the wave (`8 + 6w + 3w²`). Meanwhile a random first pick of `sub 8` with 5 soldiers ended a run in 6 s.

## Decision

1. Enemy hp grows 15% per wave after wave 1: `kind_hp(kind, w) = KIND_HP[kind] * (100 + 15 * max(w - 1, 0)) / 100`
   (spawns and gate clones alike).
2. The generated grunt budget adds `army * (1 + w) / 8`, where `army` is the ally count at wave start. Big armies meet big hordes.
3. A generated `sub` panel adds `army / 4`, so a bad gate still matters at 500 soldiers.
4. ×3 panels only appear from wave 4. Earlier, every `mul` is ×2. The RNG draw still happens, so the draw order is unchanged.
5. Wave 0's bad panel is always `div 2`, so the first wrong choice hurts but cannot wipe the 5-soldier start. Again, the draw
   still happens.

The tuning constants are named in `BattleRules`: `HP_GROWTH_PCT`, `ARMY_BUDGET_DIV`, `SUB_ARMY_DIV`, `MUL3_WAVE`.
Single-wave fixtures (wave 0) are unaffected, so their hashes are unchanged.

## Alternatives

- Fewer gates or pickups: this slows growth but doesn't fix "a capped army mows everything".
- A lower army cap: the owner asked for more than 300 (ADR-0015), and a big army is the fun.
- Dynamic difficulty from recent kills: harder to reason about and to replay; the army size at wave start is simple and deterministic.

## Verification (offline, 12000 ticks, seeds 1-6, at the commit introducing this ADR)

| Policy | Mean waves cleared | Survived 12000 ticks | Before (ADR-0019 pacing) |
|---|---|---|---|
| idle (no input) | 1.2 | 0/6 | 11.3 waves, 2/6 alive at 24000 ticks |
| random | 0.7 | 0/6 | 2.3 (10 seeds) |
| random-gate (aims, random gates) | 2.3 | 0/6 | — |
| scripted (aims, best gate) | 8.5 | 4/6 | 16.1, 10/10 survived |

- `make scenarios`: all 13 fixtures ×2 give the same final hashes as before. `make test-gd` and pytest pass. The oracle in
  `harness/battle_scenario.py` bounds enemy hp by the scaled maximum. A new `test_idle_policy_never_moves` covers the policy.
- Long scripted runs (seeds 1-3, 40000-tick budget): all defeated, at waves 9, 8 and 14 (ticks 15090, 10080, 32550), versus 20-28 waves in v2. Good play goes far but still ends.
