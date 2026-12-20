# Battle visual review v2 — independent review

Read-only review; no code changed. Images:
`artifacts/shots-v2b/shot-{00610,01300,02700,04200,06000}.png` (540×960,
llvmpipe), each checked against its `.json` truth file. Truth files carry no
weapon or enemy-kind fields, so those claims are unverifiable from truth.

## Per image

### shot-00610 (tick 610)
1. HUD: Wave 1 ✓; army 5 = 5 ✓; Kills 0 = 0 ✓; weapon "rifle" (not in
   truth). Panels near ×3/−3, far ÷2/+5 match truth.
2. Badges: ally badge "5" behind army ✓. Enemy badge red "11" mid-road ✓
   (group count 11, z 18.94 m ≤ 40 m).
3. Gate feedback: none expected (both strips uncrossed). None shown.
4. Readability: good; nothing overlaps the army. Enemy group is a faint
   red smudge near the badge.
5. Owner asks: clouds ✓, trees/houses/fences ✓, no lane lines ✓, far view ✓.

### shot-01300 (tick 1300)
1. HUD: Wave 2 ✓; army 18 = 18 ✓; Kills 16 = 16 ✓; "rifle" (not in
   truth). Panels near −9/×3, far ×3/−5 match truth.
2. Badges: ally "18" ✓. Enemy badge correctly absent (group z 54.375 m >
   40 m); red figures visible at horizon, no number.
3. Gate feedback: floating "+10" (blue) and "+5" (green) below the near
   strip — from an earlier strip, not in truth; readable. No toast visible.
4. Readability: good. Yellow tracers clearly show allies shooting.
5. Owner asks: scrolling scenery/clouds ✓, no lane lines ✓.

### shot-02700 (tick 2700)
1. HUD: Wave 4 ✓; army 432 = 432 ✓; Kills 139 = 139 ✓; "spread" + bar
   (not in truth). All five strips' panels match truth.
2. Badges: ally badge NOT visible — army fills lower third and the just-
   crossed strip covers the rear. Enemy group (count 1, z 38.65 m) shows no
   readable badge.
3. Gate feedback: toast "×2 +7 +2 → 432" — but crossed strip is ×2/+7/÷2:
   the ÷2 renders as "+2" (misleading). Floating labels (+146, +124, +7,
   −12, −9, +16) overlap panels and army; the crossed strip at the bottom
   covers a third of the screen and the army front.
4. Readability: poor at the bottom — huge crossed strip + overlapping
   floats obscure the army; toast is the clearest feedback.
5. Owner asks: dense tracers ✓, clouds/scenery ✓. No pickup or big enemy
   visible (truth has none).

### shot-04200 (tick 4200)
1. HUD: Wave 7 ✓; army 535 = 535 ✓; Kills 466 = 466 ✓; "spread" + bar
   (not in truth). All four strips' panels match truth.
2. Badges: ally badge NOT visible (army fills the bottom; badge behind it).
   No enemy groups in truth, none shown ✓.
3. Gate feedback: no toast (all strips uncrossed ✓). Bottom floating
   labels (−476, +12, +321, +127) overlap the army and are clipped by the
   screen edge. Pickup "rapid" is tiny and partly hidden behind a panel.
4. Readability: army reads well; bottom floating labels are cluttered.
5. Owner asks: tracers ✓, scenery/clouds ✓, pickup present but weak.

### shot-06000 (tick 6000)
1. HUD: Wave 9 ✓; army 695 = 695 ✓; Kills 911 = 911 ✓; "heavy" + bar
   (not in truth). Far strips ÷2/×2/+38, +23/+32/÷3 match truth.
2. Badges: ally badge NOT visible (army + crossed strip). Enemy badges
   correctly absent (all groups z ≥ 44.6 m > 40 m); red figures at horizon
   only — no big enemies or health bars visible (truth has no kind data).
3. Gate feedback: toast "+37 ×3 +3 → 695" — crossed strip is +37/×3/÷3:
   ÷3 again renders as "+3" (misleading). The crossed strip's ×3 panel is
   buried under floating labels (−640, +228, +36, −11, +16); floats overlap
   panels and army throughout.
4. Readability: worst of the five — bottom strip + label pile-up hides the
   army front and the ×3 panel. Orange heavy tracers read well.
5. Owner asks: orange heavy tracers ✓, clouds/scenery ✓. No pickup or
   big-enemy health bar visible in this frame.

## Verdict

HUD numbers and panel labels are correct in all five shots; badges are
correct when visible, but the ally badge disappears in 3 of 5 shots. Gate
feedback exists (floats + toast) but the toast mislabels ÷k as +k and
labels pile up over panels/army. Arena/scenery/clouds/far-view ask is met;
big enemies with health bars and pickups are not demonstrable here.

## Top 5 fixes (priority order)

1. Toast: render ÷k as "÷k", not "+k" (seen in 02700 and 06000).
2. Keep the ally badge visible at large army sizes — pin it above the army
   front, never under a crossed strip.
3. Cap/space floating gate labels (max ~3, fade fast, offset from panels
   and army) so they stop burying panels and the army front.
4. Shrink/fade the just-crossed strip quickly instead of leaving a
   full-width panel covering the lower third.
5. Make pickups bigger and unobstructed (glow pad + icon + name, drawn
   above panels); capture a brute/giant/boss frame to verify health bars.
