# ADR-0012: Nemotron chooses gates, once per strip, in the battle playtest loop

- Status: Proposed (2026-12-20)
- Date: 2026-12-20
- Related: ADR-0007 (System One client, fallback rules), ADR-0009, docs/contracts/battle.md
- Implementation verification: Not started.

## Context

In the POC, the decision model picked a move every 6 ticks: 4240 calls for 20 seeds, with a p95 of 2.35 s (M0 test report). The battle's meaningful choice is which gate to take. Aiming at enemies is simple geometry. A model call per tick would be slow and would mostly measure aiming.

## Decision

- A shared aim helper steers toward the nearest enemy group.
- The model is asked only when a new gate strip approaches: one `choice` question whose options are the panels.
- Each option's criterion states the consequence the player can see: "x2: our 17 soldiers would become 34".
- The state text lists our count and the enemy groups' counts and distances.
- Fallback: ADR-0007's rules (one retry, then the scripted choice, labelled, with a circuit breaker).
- Baselines: `random` (random gates and aim), `random-gate` (random gates, scripted aim), and `scripted` (best count, scripted aim).
  - `random-gate` vs `decision` isolates the model's contribution to the gate choice.

## Alternatives

- Per-tick model control. Rejected: about 1000 calls per seed, and it measures aim latency rather than judgement.
- Giving the model raw positions only, with no consequences. Possible later as an ablation, like M0's raw variant.

## Consequences

- A few calls per wave, so a 20-seed comparison stays affordable, and latency barely matters with exact stepping.
- With consequences precomputed, `decision` should match `scripted` when the model follows them. The interesting cases are ties and the enemy groups the strips also change.

## Verification

- [ ] Fake-endpoint tests: valid choice, invalid choice → fallback, timeout, missing key, key never logged.
- [ ] Offline 20-seed run completes with every seed labelled `model_unavailable`.
- [ ] Live 20-seed comparison of random, random-gate, scripted and decision (waves cleared, kills, fallbacks, latency) in the committed report.
