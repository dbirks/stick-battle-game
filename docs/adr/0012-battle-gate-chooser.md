# ADR-0012: Nemotron chooses gates, once per strip, in the battle playtest loop

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Related: ADR-0007 (System One client, fallback rules), ADR-0009, docs/contracts/battle.md
- Implementation verification: Verified 2026-12-20, [battle test report](../evidence/battle-test-report.md#gate-chooser-comparison).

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

- [x] Fake-endpoint tests: valid choice, invalid choice → fallback, timeout, missing key, key never logged (`harness/tests/test_battle_policies.py`, in `make check`).
- [x] Offline 20-seed run completes with every seed labelled `model_unavailable` (20/20; 564 fallbacks; results identical to scripted).
- [x] Live 20-seed comparison of random, random-gate, scripted and decision (waves cleared, kills, fallbacks, latency) in the committed report. Mean waves: random 0.80, random-gate 2.50, scripted 14.90, decision 15.00. 565 calls, 0 failures, p50 254 ms, p95 1366 ms.

Outcome: the model agrees with the greedy choice on every first strip and is slightly better on 2 of 20 seeds. It is a working, safe playtest policy, not yet a stronger strategy. The comparison also found two balance bugs that no single-policy test could (see the report).
