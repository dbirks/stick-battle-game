# ADR-0016: Enemy types and weapon pickups as data

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator; independent reviewer
- Related: [plan-3d-v2.md](../plan-3d-v2.md) items 11-12
- Implementation verification: Verified 2026-12-20: unit tests, brute/boss/pickup scenarios, rendered preview review ([v2 report](../evidence/battle-v2-report.md)).

## Context and problem

The owner wants different weapons, and big enemies that "take 10 or 50 or 100 to kill" in the harder parts. Every soldier is currently the same.

## Decision and rationale

- **Enemy types** are a table in the contract: grunt (hp 30), brute (hp 300, about 3× size, wider melee reach), giant (hp 1000, slow) and boss (every 5th wave, hp 3000). Each row gives hp, melee damage, attack interval, speed, size and occupied slots. Waves draw types by wave number. A big enemy occupies several formation slots and pairs in melee with several allies.
- **Weapons** are shot patterns: rifle (1 bullet), rapid (shorter interval), spread (3 bullets with a fixed x offset) and heavy (×3 damage, longer interval). Each is integer, so deterministic.
- **Pickups** are lane objects that move like strips. When a soldier first crosses one, the army's weapon is set for N ticks. Pickups are spawned by the wave generator.

Everything stays integer and table-driven, so new types and weapons don't need new code paths.

## Consequences and risks

- Balance gets more dimensions. The 20-seed comparison and long runs are the guardrail.
- The views need size scaling, health bars and weapon visuals.

## Verification and acceptance criteria

- [x] Unit tests: each type's hp and damage; a brute takes exactly ceil(300 / damage) hits (30 rifle, 8 heavy); each weapon's bullet pattern (`test_fire.gd`, `test_melee.gd`, `test_pickups.gd`).
- [x] Scenarios: a boss fixture (300 hits, 1 kill); a brute fixture (30 hits, 1 kill); a pickup fixture (spread shots, then rifle after expiry).
- [x] Rendered review: big enemies and health bars read clearly, and the active weapon is visible (hand-built preview with brutes, giants and a boss; [review 2](../evidence/battle-visual-review-v2b.md)). A live boss frame with truth is still a follow-up.
