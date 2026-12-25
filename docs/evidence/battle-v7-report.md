# Battle v7 "Feel" report (ADR-0023)

Owner feedback after v6: forks were just signs; soldiers shuffled left and right when others died; gate results per
soldier; new weapons; new enemies; less lag; better feel.

## What changed

| Area | Change |
|---|---|
| Forks | The road physically splits into 2-3 branch roads (75 m) separated by raised grass islands with kerbs, hedges and rocks; the army squeezes shoulder to shoulder and cannot leave its road; the roads not taken dim; gates and pickups that meet the army on its branch are built on that road only; the branch rejoins before the next fork. |
| Crowd | Column-wise stable spots: when a soldier dies only its column closes up (at most one soldier evens the columns); nobody slides sideways. Big armies compress rows (about 13.5 m deep). Back rows step sideways slower, so the crowd streams when it steers. |
| Gates | Already per soldier; with stable spots a split stays visible and each panel floats its own result (+N on x2, -N on /3); the top line shows the chain (x2 +4 /3 = 205). |
| Enemies | SHIELD wall (rifle bullets do half; heavy, laser, rocket punch through); BOMBER (charges, explodes on contact; shot down, it chain-explodes among its friends). First-sight hints. |
| Weapons | LASER (pierces 3 more soldiers), ROCKET (splash), in pickups and ARMORY. |
| Performance | Sim: layout cache, settled skip, in-place compaction, melee paired-only index (heavy melee 0.75 -> 0.17 ms native); adaptive physics catch-up; view allocations and HUD/shader caching. |

## Evidence (pinned Godot 4.7.2)

- `make check` at 6da383a: test-gd 336/336, pytest 215, all battle scenarios repeat-identical (4 new: branch,
  bomber, stable, weapons), replay-check IDENTICAL seeds 1-3, web smoke 2 passed / 1 skipped (WebKit host libs).
- Determinism of the sim perf changes: canonical state hashes identical before/after (seeds 1-5 x 6000 ticks and the
  heavy scenario x2) for the layout cache, settled skip and melee index.
- Ladder (30000 ticks): scripted 9.50 waves over seeds 1-12 (v6 9.67); idle 1.67, random-gate 0.50 (seeds 1-6).
  Engagement durations: grunt median 29 ticks, p90 109, max 465 (no standoffs).
- Ablations (scripted, 12 seeds): without shields 10.4, without new enemies 10.5, before the shield fix 7.8;
  full-width gates in branch roads 3.25 -> branch-built gates 8.42 -> CLASH_ALLY 30 9.50.
- perf-web heavy scene (mobile Chromium, host GPU, shared host load 3-5): v7 52.2/40.6 and 51.1/35.8 fps mean/p5
  (PASS); v6 49.3/24-30; v5 49.8/33-42. Browser sim 3.9 -> 2.9 ms/tick.
- Same-session A/B against v5 (1cb09c2), same heavy scenario and perf harness, runs alternated and gated on host
  load < 4.5 (load stayed 3.7-4.6): v7 mean/p5 51.7/40.8, 51.6/34.7, 53.3/40.3; v5 49.5/30.5, 48.7/32.7, 48.3/39.1.
  v7 p5 beat v5 in each round (median 40.3 vs 32.7 fps); browser sim 2.9 vs 4.0 ms/tick.
- Screenshots reviewed: artifacts/v7-branch2-*.png, v7-median-930.png (branch road with its own gates and the next
  fork ahead), v7-units-*.png (shields, bombers, blast, laser, rocket, gate split).
- Reviews: docs/evidence/plan-v7-review-neon.md, docs/evidence/plan-v7-impl-review-neon.md.

## Limitations

- The web smoke runs at about 7.5 fps in software rendering; under host load 10+ its 90 s defeat wait can time out
  (infrastructure; the same fixture defeats at tick 529 on v6 and v7).
- The branch split is straight (the medians do not curve away); divergence is suggested by the nose/rejoin wedges.
- Per-panel gate popups aggregate per panel per strip; very fast double crossings show one net number.
