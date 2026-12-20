# Battle visual review v2d — final build, re-check of v2b fixes

Read-only review; no code changed. Images: `artifacts/shots-v2e/shot-{00610,02700,06000}.png`
(540×960, llvmpipe) checked against their `.json` truth files. Truth files carry
no weapon, pickup, or enemy-kind fields, so those claims are unverifiable from
truth. Badge rule per contract: enemy badges only for groups with `z ≤ 40000`.

## Per image

### shot-00610 (tick 610)
1. HUD: Wave 1 = 1 ✓; army 5 = 5 ✓; Kills 0 = 0 ✓; weapon "rifle" (not in truth).
2. Badges: ally "5" ✓ (dark backing, blue glyph+number, behind the army).
   Enemy red "11" ✓ (count 11, z 18.94 m ≤ 40 m), above the far strip, not hidden.
3. Gate feedback: none expected (both strips uncrossed). None shown ✓.
   Panels near ×3/−3, far ÷2/+5 match truth.
4. Readability: good; nothing overlaps the army. Small yellow tracers visible.
5. Owner asks: clouds ✓, trees/houses/fences ✓, no lane lines ✓, far view ✓.
   No pickup or big enemy in frame (truth has no such data).

### shot-02700 (tick 2700)
1. HUD: Wave 4 = 4 ✓; army 432 = 432 ✓; Kills 139 = 139 ✓; "spread" + bar
   (not in truth).
2. Badges: ally "432" ✓ at the rear over the army, dark backing, readable.
   Enemy red "1" ✓ — the count-1 group (z 38.65 m ≤ 40 m) now shows a badge,
   sitting above the far strip, not hidden behind it. **v2b fix 2 landed.**
3. Gate feedback: toast "×2 +7 ÷2 → 432" — ÷ renders as ÷, matching the
   crossed strip x2/+7//2 ✓. No floating-label pile-up ✓. Crossed strip
   (z −8.64 m) gone from the lower third ✓. Panels ÷2/×3/+10, ÷2/×2/+9,
   +13/−12/+19, ÷2/+17/+14 all match truth.
4. Readability: good; dense yellow tracers read well. Pickup "rapid" is now
   larger white text with green chevrons, but it sits on the mid strip and
   partly covers the −12 panel. No glowing pad/icon distinct from the strip.
5. Owner asks: scenery/clouds ✓, far view ✓. No big enemy in frame (truth
   has no kind data).

### shot-06000 (tick 6000)
1. HUD: Wave 9 = 9 ✓; army 695 = 695 ✓; Kills 911 = 911 ✓; "heavy" + bar
   (not in truth).
2. Badges: ally "695" ✓, dark backing, readable. Enemy badges correctly
   absent (all groups z ≥ 44.6 m > 40 m) ✓.
3. Gate feedback: toast "+37 ×3 ÷3 → 695" — ÷3 renders correctly, matching
   the crossed strip +37/x3//3 ✓. No pile-up ✓. Crossed strip (z −5.49 m)
   gone from the bottom ✓. Near panels ÷2/×2/+38 match truth; far panels
   +23/+32/÷3 are partly covered by the pickup label (see 4).
4. Readability: good; orange heavy tracers read well. Pickup "spread" is
   larger white text with a blue weapon icon above it, but it overlaps the
   far strip and obscures +23/+32. No glowing pad on the road.
5. Owner asks: scenery/clouds ✓, far view ✓. No big enemy or health bar
   visible in this frame (truth has no kind data).

## Verdict

HUD numbers, panel labels, toasts (including ÷), and badge counts are correct
in all three truth-checked shots. Of the three v2b fixes asked to be
re-checked: **enemy badges never hidden by strips — landed** (count-1 badge
visible in shot-02700); **ally badge contrast — landed** (dark backing in all
three shots, readable at 5/432/695); **pickups readable at distance —
partially landed** (larger label/icon than v2b, but still drawn on top of
gate panels, hiding panel numbers, with no glowing pad). Big enemies with
health bars remain unverified: no live frame in this set shows one.

## Top 5 fixes (priority order)

1. Pickups: draw the glowing pad/icon offset above the road surface (not on
   top of gate panels) so panel numbers stay readable; keep the larger label.
2. Capture a live brute/giant/boss frame with truth to verify per-enemy
   health bars and the boss bar (still unverified since v2).
3. Keep the toast ÷ glyph and badge backings as-is; re-check both at
   540×960 after any HUD change.
4. Pickup label should not cover the panel it crosses — nudge it up/above
   the strip or fade panels behind it.
5. Verify a live pickup actually changes the HUD weapon/bar on collection
   (truth files carry no weapon field, so this is still unproven).
