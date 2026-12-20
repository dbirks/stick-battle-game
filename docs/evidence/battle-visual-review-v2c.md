# Battle visual review v2c — final build (shots-v2d)

Read-only review; no code changed. Images: `artifacts/shots-v2d/shot-{00610,02700,06000}.png`
(540×960, llvmpipe) vs their `.json` truth files, plus `preview-bigs.png`
(no truth file; hand-built state as briefed). Re-checks the three open
v2b fixes: pickups readable at distance, enemy badges never hidden by
strips (incl. a 1-soldier group), ally badge contrast.

## shot-00610 (tick 610)
1. HUD: Wave 1 = 1 ✓; army 5 = 5 ✓; Kills 0 = 0 ✓; "rifle" (not in truth).
2. Badges: ally "5" ✓ behind army. Enemy red "11" ✓ (count 11, z 18.94 m),
   but small/tiny at this distance.
3. Gate feedback: none expected (both strips uncrossed); none shown ✓.
   Panels ×3/−3 and ÷2/+5 match truth.
4. Readability: good; nothing covers the army. Enemy badge is the
   smallest legible element.
5. Owner asks: clouds ✓, trees/houses/fences ✓, no lane lines ✓, far view ✓.

## shot-02700 (tick 2700)
1. HUD: Wave 4 = 4 ✓; army 432 = 432 ✓; Kills 139 = 139 ✓; "spread" + bar
   (not in truth).
2. Badges: ally "432" ✓ but blue-on-blue over the army (weak contrast).
   Enemy group count 1, z 38.65 m (≤ 40 m): **no badge visible anywhere** ✗.
3. Gate feedback: toast "×2 +7 ÷2 → 432" ✓ matches crossed strip
   ×2/+7/÷2; ÷ renders with dots. Panels ÷2/×3/+10, ÷2/×2/+9,
   +13/−12/+19, ÷2/+17/+14 all match truth. Crossed strip gone ✓.
4. Readability: good overall; dense yellow tracers read well. Pickup
   "rapid" is white text + green icon **sitting on a strip panel**, no
   glowing pad — readable only because it is large, not as a pickup.
5. Owner asks: scenery/clouds/far view ✓; no big enemy in frame.

## shot-06000 (tick 6000)
1. HUD: Wave 9 = 9 ✓; army 695 = 695 ✓; Kills 911 = 911 ✓; "heavy" + bar
   (not in truth).
2. Badges: ally "695" ✓, again blue-on-blue. Enemy badges correctly
   absent (all groups z ≥ 44.6 m > 40 m) ✓.
3. Gate feedback: toast "+37 ×3 ÷3 → 695" ✓ matches crossed strip
   +37/×3/÷3. Near panels ÷2/×2/+38 ✓; far +23/+32/÷3 ✓ but the
   "spread" pickup label/icon **covers the far strip's panels**.
4. Readability: orange heavy tracers ✓. Pickup has no pad; its text/icon
   obscure gate panels instead of marking a lane.
5. Owner asks: scenery/clouds/far view ✓; no big enemy in frame.

## preview-bigs.png (no truth file)
1. HUD: Wave 1, army 96, Kills 0, "heavy" + bar. Boss bar "BOSS 1800 / 3000"
   ✓ legible, ~60% red fill.
2. Badges: ally "96" ✓ (blue-on-blue). Enemy badges present ("42", "6")
   but **partially hidden behind strip panels** (top-left badge behind
   −8; "6" on the blue panel). No badge readable for the engaged group.
3. Gate feedback: panels −8/÷2/+6 and +12/÷2 visible; no toast (expected).
   Pickup "spread": blue pad on the road ✓, but label/icon sit on a strip.
4. Readability: big red enemies clearly larger than grunts; small health
   bars above some, but tiny and absent/obscured on others. Boss figure
   itself not clearly identifiable.
5. Owner asks: big enemies + boss bar ✓; pickup pad ✓ here only.

## Verdict
HUD numbers, panel labels and toasts (incl. ÷) are correct in all three
truth-checked shots, and crossed strips no longer cover the army. **None
of the three v2b fixes landed in live play**: pickups are still text on
strips (pad only in the preview), the count-1 enemy badge is still
missing in shot-02700 and badges are still hidden behind panels in the
preview, and the ally badge is still blue-on-blue with no backing.

## Top 5 fixes (priority order)
1. Pickups: draw the glowing pad + icon at the pickup's own z, offset
   above the road, never on a strip panel; keep the name with it.
2. Enemy badges: draw above all strips (render order / offset above the
   group), including count-1 groups at z ≤ 40 m.
3. Ally badge: dark backing or white/dark outline so it reads over blue
   figures at any army size.
4. Big-enemy health bars: larger, always above the head, never behind a
   strip; make the boss figure identifiable in the horde.
5. Capture a live brute/giant/boss frame with truth to verify per-enemy
   health bars and boss-bar values (preview only proves the preview).
