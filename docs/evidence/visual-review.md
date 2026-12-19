# Visual review — Milestone 0 (independent)

Spec: `docs/contracts/poc.md` "Scene" + task drawing spec. Background `#1B1F3B`,
ground at 88% height, figure `#4FC3F7` on the ground at `player_x × width`,
coin `#FFD54F`/white outline falling from ~12% height, `Score N / 10` top-left,
`Restart` top-right, `Run over: N / 10` centred only when over.
Native expected x = `player_x/10000 × 540`; `coll_y` is inverted
(10000 at spawn → 0 at ground), so a low `coll_y` correctly draws near the ground.

## Web (390×844)

- `artifacts/web/shots/boot.png` — PASS. Score `0 / 10` top-left, Restart
  top-right, figure centred on the 88% ground line, coin mid-fall at left.
  No run-over label (correct). Readability: none.
- `artifacts/web/shots/drag-left.png` — PASS. Score `1 / 10`, figure moved
  far left, ground/Restart correct, no coin (gap between spawns). Readability: none.
- `artifacts/web/shots/drag-right.png` — PASS. Score `1 / 10`, figure far
  right (feet near, not past, the right edge), coin mid-fall centre. Readability: none.
- `artifacts/web/shots/catch.png` — ISSUE. Byte-identical to `drag-right.png`
  (same md5 `1004b65e…`): no distinct catch moment, no catch feedback visible,
  score still `1 / 10`. Cannot verify catch rendering from this shot.
- `artifacts/web/shots/restart.png` — PASS. Score reset to `0 / 10`, figure
  centred, coin falling at left. Restart demonstrably reset the run.

## Native rendered (540×960), vs `artifacts/runs/m0-rendered/trace.jsonl`

- `seed4-14.png` — PASS. Recorded `player_x=1856` → expected 100.2 px;
  drawn figure centre ≈100 px. Recorded score 0; label `Score 0 / 10`.
  Coin above the head matches `coll_y=1100` (near ground). Readability: none.
- `seed4-104.png` — PASS. Recorded `player_x=8850` → expected 477.9 px;
  drawn figure centre ≈478 px. Recorded score 5; label `Score 5 / 10`.
  No coin (recorded `coll_active=false`). Extra: yellow ring around the
  figure — a catch hit-flash, not in the drawing spec, but clear and unclipped.
- `seed4-209.png` — PASS. Recorded `player_x=6946` → expected 375.1 px;
  drawn figure centre ≈375 px. Recorded score 9; label `Score 9 / 10`.
  Coin above the head matches `coll_y=1100`. Readability: none.

## Readability (all 8)

White text on `#1B1F3B` is high-contrast and legible at phone size; labels
are inset, nothing is clipped by safe areas, and the coin's white outline
separates it from the background. Minor: the Restart button fill is close to
the background (no border), so it reads mainly by its text.

## Verdict

PASS with one issue: layout, colours, positions and scores match the spec
and the recorded state in 7 of 8 shots; `catch.png` is a duplicate of
`drag-right.png` and proves nothing about catching.

## Milestone 1 visual suggestions (≤5)

1. Capture a genuine catch frame (distinct from the pre-catch frame) and
   keep the hit-flash ring as the catch cue.
2. Give Restart a border / lighter fill so it reads as a button, not text.
3. Add a subtle ground fill or horizon so the 88% line anchors the scene.
4. Add a soft shadow under the figure and slightly larger coin/figure for
   phone legibility at the extremes.
5. Add a faint coin trail or spawn cue so the empty upper 60% reads as
   "waiting", not broken.

## Orchestrator follow-up (2026-12-19)

`catch.png` duplicate: confirmed. The test's catch assertion compares the score label's pixels with boot; here the catch
happened during the left drag (drag-left.png already shows `Score 1 / 10`), and the test then saved that same frame as
`catch.png`. The catch itself was verified, but the file name implied a separate moment. Fixed in
`harness/web/test_web_smoke.py`: no `catch.png` is written in that case. Reviewer model: pi `muse-glimmer-1-5-30b`.
