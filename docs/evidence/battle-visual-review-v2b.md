# Battle visual review v2b — re-review after hud-fix2 / gateview-fix2

Read-only review; no code changed. Images: `artifacts/shots-v2c/shot-{00610,02700,06000}.png`
(540×960, llvmpipe) checked against their `.json` truth files, plus
`artifacts/shots-v2c/preview-bigs.png` (no truth file). This re-checks the
five fixes from `battle-visual-review-v2.md`. Truth files carry no weapon
or enemy-kind fields, so those claims are unverifiable from truth.

## Per image

### shot-00610 (tick 610)
1. HUD: Wave 1 ✓; army 5 = 5 ✓; Kills 0 = 0 ✓; weapon "rifle" (not in
   truth). Panels near ×3/−3, far ÷2/+5 match truth.
2. Badges: ally "5" behind army ✓. Enemy red "11" mid-road ✓ (count 11,
   z 18.94 m ≤ 40 m).
3. Gate feedback: none expected (both strips uncrossed). None shown ✓.
4. Readability: good; nothing overlaps the army.
5. Owner asks: clouds ✓, trees/houses/fences ✓, no lane lines ✓, far view ✓.

### shot-02700 (tick 2700)
1. HUD: Wave 4 ✓; army 432 = 432 ✓; Kills 139 = 139 ✓; "spread" + bar
   (not in truth). All five strips' panels match truth.
2. Badges: ally "432" now visible at the bottom over the army (readable,
   though blue-on-blue). Enemy group (count 1, z 38.65 m ≤ 40 m) shows no
   readable badge — not ok.
3. Gate feedback: toast "×2 +7 ÷2 → 432" — ÷2 now renders as ÷ (dots
   visible), matching the crossed strip ×2/+7/÷2 ✓. No floating-label
   pile-up over panels or army ✓. Crossed strip (z −8.64 m) no longer
   covers the lower third ✓.
4. Readability: good. Dense yellow tracers read well. Pickup "rapid" is
   only tiny text on a strip — no clear glowing pad/icon.
5. Owner asks: scenery/clouds ✓, far view ✓. No big enemy in this frame
   (truth has no kind data).

### shot-06000 (tick 6000)
1. HUD: Wave 9 ✓; army 695 = 695 ✓; Kills 911 = 911 ✓; "heavy" + bar
   (not in truth). Far strips ÷2/×2/+38, +23/+32/÷3 match truth.
2. Badges: ally "695" visible at the bottom over the army ✓. Enemy badges
   correctly absent (all groups z ≥ 44.6 m > 40 m) ✓.
3. Gate feedback: toast "+37 ×3 ÷3 → 695" — ÷3 now renders as ÷, matching
   the crossed strip +37/×3/÷3 ✓. No floating-label pile-up ✓. Crossed
   strip (z −5.49 m) is gone from the bottom; only a faint line remains ✓.
4. Readability: good; orange heavy tracers read well. Pickup "spread" is
   only tiny text on a far strip — no clear pad/icon.
5. Owner asks: scenery/clouds ✓, far view ✓. No big enemy or health bar
   visible (truth has no kind data).

### preview-bigs.png (no truth file — unverifiable counts)
1. HUD: Wave 1, army 96, Kills 0, "heavy"; top bar "BOSS 1800 / 3000" ✓
   (boss bar present and legible).
2. Badges: ally "96" visible ✓. Red enemy badges visible (e.g. "42"),
   but counts cannot be verified without truth.
3. Gate feedback: panels −8/÷2/+6 and +12/÷2 visible; no toast (expected
   if nothing crossed yet).
4. Readability: big red enemies are clearly larger than grunts, with
   small health bars above some of them. Pickup "spread" pad (blue square)
   and label are visible here, but the label sits on a panel.
5. Owner asks: big enemies + boss bar ✓; pickup pad ✓ in this preview.

## Verdict

HUD numbers and panel labels are correct in all three truth-checked shots.
Four of the five v2 fixes are confirmed: toast ÷k, ally badge at large
armies, no floating-label pile-up, and passed strips fading instead of
covering the lower third. Remaining: pickups are still only tiny text in
live shots (the bigger pad shows only in the preview), and the count-1
enemy badge was not visible in shot-02700.

## Top 5 fixes (priority order)

1. Pickups in live play: make the pad/icon/name large and unobstructed
   (as in preview-bigs) instead of tiny text on a strip panel.
2. Enemy badge for small groups (count 1, z ≤ 40 m) must be visible, not
   hidden behind a strip.
3. Ally badge contrast: blue-on-blue over the army is readable but weak —
   add a dark outline/backing.
4. Capture a live (not preview) brute/giant/boss frame with truth to
   verify per-enemy health bars.
5. Keep the toast ÷ glyph as-is; re-check it at 540×960 after any HUD
   change (it was the most-misread element in v2).
