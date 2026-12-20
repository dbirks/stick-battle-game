# ADR-0017: Only the front ranks fire

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator; independent reviewer
- Related: [plan-3d-v2.md](../plan-3d-v2.md) items 1, 3, 5, 12; ADR-0014, ADR-0015, ADR-0016
- Implementation verification: Verified 2026-12-20 at ac9b0ff ([v2 report](../evidence/battle-v2-report.md)).

## Context and problem

v2 lets every ally fire all the time and raised the army cap to 1000. Measured on the integrated v2 build (commit 6e7c991):
- A greedy gate-steering run (`game/dev/trace_hash.gd`, seeds 1-3, 12000 ticks) reaches wave 17-18 with 931-980 allies and never loses. Rendered seed 3 reaches the 1000 cap by wave 5 (tick 3000).
- 1000 rifles deal about 250 damage per tick at 45 m: a boss (3000 hp) dies in about 12 ticks of fire, so big enemies never reach melee and army size beyond a few hundred only adds fire.
- Fire is the largest simulation cost (2.3 of 4.07 ms per tick native in the heavy scenario) because every ally is checked and shoots.

The owner asked for difficulty that ramps, big enemies that take many hits, and a melee clash with individual losses.

## Options considered

- Keep whole-army fire; scale enemy hp or counts with wave. Enemy counts are bounded by the alive cap (ADR-0013, a perf limit), so this means ever more hp per enemy: grunts become sponges and the "many soldiers" feel is lost.
- Fire falls off with army size (each ally fires less often as the army grows). Abstract and hard to read on screen.
- **Only the front `FIRE_ROWS` rows fire** (slot < `FIRE_ROWS * cols`). The rear ranks are reserves that refill the front as it takes losses (slots are compact, so survivors step forward).

## Decision and rationale

Front ranks fire, with `FIRE_ROWS = 4`: at most 72 shooters (18 columns). They fire all the time on the weapon's cadence, so the stream of bullets never stops (owner item 1). Army size then matters as width (more columns, up to 18) and depth (reserves for the melee clash), which is how the genre reads. Bosses and giants survive long enough to reach the army. Cost: a fixed number of shooters instead of up to 1000.

## Consequences and risks

- Balance changes everywhere; tuned with the 20-seed policy comparison and long runs (phase E).
- Fixtures with more than 4 rows re-derived (brute, boss, pickup use small armies: unaffected or re-derived).

## Verification and acceptance criteria

- [x] Unit test: only allies with slot < FIRE_ROWS * cols fire; after front losses the next rank fires (`test_fire.gd`).
- [x] Long runs: a strong (scripted) player reaches boss waves and still eventually loses (seeds 1-5: waves 20-28, all defeated by tick 53220); a random player loses early (median 1 wave, 17/20 lost by tick 12000).
- [x] Perf: the heavy scenario's fire cost drops accordingly (profile recorded): fire 0.98 → 0.53 ms/tick.
