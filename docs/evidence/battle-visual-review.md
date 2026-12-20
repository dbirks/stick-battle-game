# Battle visual review

Date: 2026-12-20
Model: Muse Glimmer 1.5 (laptop 5090) — id: david-birks/muse-glimmer-1-5-30b, provider: collective
Source: artifacts/shots/review/ shot-*.png (540x960) vs shot-*.json, seed 1 scripted policy. Each PNG opened exactly once, in tick order.

## shot-00400 (tick 400)

Truth: ally_count 5; groups [{id 22, count 14, z_m 56.311}]; wave_label "Wave 2"; kills 0; strips [{id 14, z_m 26.5, panels ["-12", "+13"]}, {id 37, z_m 44.95, panels ["x2", "-12"]}]; phase running.

Observed:
- HUD: top-left "Wave 2" (matches); top-right "Kills 0" (matches).
- Counts: ally bubble "5" (large, right-of-centre, above the small blue stick figures) — matches ally_count 5. Enemy bubble "14" (pale white, top-centre at horizon) — matches group 22 count 14; no other crowd bubble. Only 3 blue figures clearly visible below the 5 bubble (others may be occluded/small).
- Gates: near strip left red "-12", right green "+13" — matches strips[0] left-to-right. Far strip left blue "x2", right red "-12" — matches strips[1] left-to-right. All four labels legible; none covered by another element.
- Readability: distant "14" is very pale/low-contrast against sky/horizon and is the hardest element to read. Ally "5" is large but sits right of the visible figures rather than centred over them. Otherwise clear.

## shot-00900 (tick 900)

Truth: ally_count 5; groups [{id 22, count 15, z_m 0.6}]; wave_label "Wave 2"; kills 0; strips [{id 14, z_m 1.5, panels ["-12", "+13"]}, {id 37, z_m 19.95, panels ["x2", "-12"]}]; phase running.

Observed:
- HUD: top-left "Wave 2" (matches); top-right "Kills 0" (matches).
- Counts: ally bubble "5" (large, right-of-centre, above blue figures partly behind the near gate) — matches ally_count 5. Enemy bubble "15" (large white, centre, overlapping the far strip) — value matches group 22 count 15, but it sits over the far gate strip, not clearly over an enemy crowd; only a few small figures are visible behind the translucent gates, so the 15 crowd is not visually identifiable as 15.
- Gates: near strip left red "-12", right green "+13" — matches strips[0] left-to-right. Far strip left blue "x2", right red "-12" — matches strips[1] left-to-right. All labels legible, but the far "-12" is crowded/partially overlapped by the "15" bubble at its top edge.
- Readability: "15" over the gate is ambiguous/misleading (looks attached to the strip). Figures behind translucent gate panels are hard to distinguish by team or count. Otherwise HUD/gates clear.

## shot-01800 (tick 1800)

Truth: ally_count 20; groups []; wave_label "Wave 4"; kills 43; strips [{id 187, z_m 20.45, panels ["/2", "x2"]}, {id 241, z_m 32.45, panels ["-3", "x2"]}]; phase running.

Observed:
- HUD: top-left "Wave 4" (matches); top-right "Kills 43" (matches).
- Counts: ally bubble "20" (large, right-of-centre, above the blue crowd) — matches ally_count 20. No enemy bubble — correct, groups is empty. No other crowd numbers. (Only about 10 blue figures are clearly visible; the bubble value itself is correct.)
- Gates: near strip left red "÷2", right blue "x2" — matches strips[0] left-to-right ("/2" drawn as ÷). Far strip left red "-3", right blue "x2" — matches strips[1] left-to-right. All labels legible; none covered by another element, though the two strips overlap in projection.
- Readability: "20" sits to the right of the crowd rather than centred over it. Blue figures are small but distinct. Gates and HUD clear; no enemies present, as expected.

## shot-03600 (tick 3600)

Truth: ally_count 300; groups [{id 2346, count 33, z_m 33.9}, {id 2364, count 16, z_m 43.515}]; wave_label "Wave 6"; kills 139; strips [{id 1396, z_m 13.4, panels ["x2", "+6", "-12"]}, {id 1987, z_m 25.4, panels ["+7", "-6", "+13"]}, {id 2363, z_m 35.25, panels ["+12", "x3", "/2"]}]; phase running.

Observed:
- HUD: top-left "Wave 6" (matches); top-right "Kills 139" (matches).
- Counts: ally bubble "300" (huge, centred above the dense blue crowd) — matches ally_count 300. Enemy bubbles "33" and "16" (pale white, top-centre, above the far gates) — values match the two group counts (33 and 16), with "33" lower/nearer and "16" higher/farther, consistent with z_m 33.9 vs 43.515. However no enemy crowd is identifiable beneath either bubble (only small dots behind the gates/horizon), so the association is by value/ordering only, not by a visible crowd. Both enemy numbers are low-contrast.
- Gates: near strip left blue "x2", centre green "+6", right red "-12" — matches strips[0] left-to-right. Middle strip left green "+7", centre red "-6", right green "+13" — matches strips[1] left-to-right. Far strip left green "+12", centre blue "x3", right red "÷2" — matches strips[2] left-to-right ("/2" drawn as ÷). All nine labels legible; none covered by another element.
- Readability: enemy bubbles are the weak point (pale, floating over gates with no visible crowd). The three stacked gate strips are distinct and readable. Ally crowd and "300" read well here.

## shot-07000 (tick 7000)

Truth: ally_count 295; groups []; wave_label "Wave 14"; kills 650; strips [{id 9295, z_m 2.3, panels ["x3", "+14", "-7"]}, {id 9536, z_m 14.3, panels ["+10", "-9", "+10"]}, {id 10381, z_m 27.15, panels ["+11", "x2", "/2"]}, {id 11087, z_m 39.15, panels ["-12", "x2", "x2"]}]; phase running.

Observed:
- HUD: top-left "Wave 14" (matches); top-right "Kills 650" (matches).
- Counts: ally bubble "295" (huge, centred above the dense blue crowd) — matches ally_count 295. No enemy bubble — correct, groups is empty. No other crowd numbers.
- Gates: near strip left blue "x3", centre green "+14", right red "-7" — matches strips[0] left-to-right, but the "295" bubble overlaps the centre panel and partially covers "+14" (the digits are still faintly visible behind the bubble). Middle strip left green "+10", centre red "-9", right green "+10" — matches strips[1]. Next strip left green "+11", centre blue "x2", right red "÷2" — matches strips[2] ("/2" drawn as ÷). Far strip left red "-12", centre blue "x2", right blue "x2" — matches strips[3]. All other labels legible; the far strip is smallest but readable.
- Readability: the "295" bubble covering "+14" is the main flaw in this shot. Four stacked strips form a busy wall, but each strip's labels remain distinguishable. Ally crowd reads well.

## Visual quality: three concrete improvements, ranked by impact

1. **Give count bubbles a dark outline / opaque backing and anchor them to their crowd.** Distant enemy bubbles ("14" at tick 400, "33"/"16" at tick 3600) are pale white on sky/horizon and float over gate panels ("15" over the far strip at tick 900) with no identifiable crowd beneath. A dark-outlined pill, centred on the crowd's projected centroid and kept clear of gate panels, would make every count readable and attributable at phone size.
2. **Stop count bubbles covering gate labels.** At tick 7000 the "295" bubble covers the near strip's "+14"; at tick 900 "15" crowds the far "-12". Offset/shrink the bubble when it would overlap a strip (or draw strips above bubbles), and centre the ally bubble over the crowd instead of right of it (ticks 400, 900, 1800).
3. **Make enemy crowds visible and team-distinct at range.** In ticks 900 and 3600 the enemy crowd is barely identifiable — small figures washed out behind translucent gate panels, with no clear red-vs-blue distinction. Darker outlines / larger enemy figures at contact range, and less translucent gate panels over crowds, would let a player see who the enemy bubble belongs to.

## Summary

| shot | counts_ok | hud_ok | gates_ok | notes |
|---|---|---|---|---|
| shot-00400 | yes | yes | yes | Enemy "14" pale at horizon; ally "5" offset right of figures. |
| shot-00900 | yes | yes | yes | "15" over far gate, not clearly over enemy crowd; far "-12" crowded by "15". |
| shot-01800 | yes | yes | yes | Ally "20" offset right of crowd; no enemy bubble, correctly. |
| shot-03600 | yes | yes | yes | Enemy "33"/"16" pale, over gates, no identifiable crowd; depth order matches z. |
| shot-07000 | yes | yes | no | "295" bubble partially covers near strip "+14"; all other labels match. |

Verdict: all drawn counts and HUD values match simulation truth in every shot, and gate labels match the JSON strips left-to-right in every shot. The failures are presentational, not numeric: pale/floating enemy bubbles, bubbles covering gate labels, and enemy crowds that are hard to identify. counts_ok is judged on value + readability (all counts were readable); position/association weaknesses are recorded in the per-shot notes.
