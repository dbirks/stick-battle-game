# ADR-0014: Gates apply per soldier, by the panel each soldier crosses

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator; independent reviewer
- Related: [plan-3d-v2.md](../plan-3d-v2.md) item 9, ADR-0009, ADR-0013; supersedes the "once per (strip, group)" rule in docs/contracts/battle.md
- Implementation verification: Verified 2026-12-20 at ac9b0ff: unit tests, oracle, battle_straddle/gate_* scenarios, planted regressions, two Glimmer reviews, independent review ([v2 report](../evidence/battle-v2-report.md)).

## Context and problem

Today the whole army takes the panel under its centre, so a wide army that visibly straddles two panels still gets one result. The owner asked: "have it be each individual person: if an individual character goes over it, then it changes." With strips arriving faster, whole-army jumps also read as unexplained "rows of extras".

## Options considered

- Keep group-level gates and only improve the feedback. Simple, but it doesn't answer the request, and straddling stays meaningless.
- Proportional split: group-level, with the result weighted by the fraction of soldiers in each panel. Fair, but abstract: no individual soldier visibly changes.
- Per-soldier crossing: each soldier is judged by the panel whose `[x0, x1)` holds its own x when it crosses, once per strip.

## Decision and rationale

Per-soldier crossing, with per-panel rules applied to that panel's crossers in id order:
- `×k`: each crosser gains k-1 clones beside it.
- `÷k`: of every k crossers, k-1 are removed (floor; the first of each k survives).
- `+n`: n new soldiers join behind the panel when its first soldier crosses.
- `−n`: the first n crossers (in index order, counted across ticks) are removed.

All of this happens in the tick of crossing, within the caps (`ARMY_CAP` and the alive-enemy cap). Enemies follow the same rule. Each soldier carries the id of the last strip it crossed (the `gate` column; strips never pass each other, so allies meet them in increasing and enemies in decreasing id order), so no soldier is ever applied twice; a strip keeps per-panel running counters (`ally_seen`, `enemy_seen`). Results are integer and deterministic, and every removal emits `gate_loss`.

## Consequences and risks

- Strips must cross the army over several ticks (soldiers at different z), so gate events become per panel per tick, carrying counts.
- More gate events per strip; the oracle and the HUD feedback aggregate them per strip.
- Balance shifts: straddling lets a player hedge. Retuned with the policy comparison.
- The scripted policy must aim the whole army inside the best panel; the decision model gets per-panel previews.

## Verification and acceptance criteria

- [x] Unit tests per op with an army straddling two panels: counts and ids exact (`test_gates.gd`: split mul/sub, staggered rows, running div/add/sub counters, caps; `battle_straddle` fixture 2 → 3 → 6).
- [x] Oracle: each (strip, soldier) applied at most once; every result re-derived from the event's panel, crosser count and cap; since the independent review also running `seen` totals, the re-derived enemy cap, `before` chaining and stray `gate_loss` (`harness/battle_scenario.py`).
- [x] Planted regression: a soldier applied twice by one strip is caught with nonzero exit (`make test-gd` exit 2, `make scenarios` exit 2; also negative count and alive cap exceeded).
- [x] Rendered review: the indicator shows each panel's result (one label per panel of the latest strip plus a HUD toast; [review 1](../evidence/battle-visual-review-v2.md), [review 2](../evidence/battle-visual-review-v2b.md)).
