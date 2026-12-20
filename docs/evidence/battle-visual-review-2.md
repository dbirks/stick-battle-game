# Battle visual review 2

Date: 2026-12-20
Model: Muse Glimmer 1.5 (laptop 5090) — id: david-birks/muse-glimmer-1-5-30b, provider: collective
Source: artifacts/shots/review/ shot-*.png (540x960, native Godot, CPU-rendered) vs shot-*.json, seed 1 scripted policy. Each PNG opened exactly once, in tick order; notes written before opening the next. "x" in JSON is drawn as ×, "/" as ÷. A count of 0 or a destroyed group has no bubble.

## shot-00600 (tick 600)

Truth: ally_count 5; groups [{id 7, count 7, z_m 47.52}]; wave_label "Wave 1"; kills 0; strips [{id 6, z_m 16.5, panels ["-12", "+13"]}]; phase running.

Observed:
- Counts: ally bubble "5" (large dark-blue, lower centre-right, above three small blue figures) — matches ally_count 5. Enemy bubble "7" (black, top centre) — matches group 7 count 7; the few pink figures below it are the only enemy crowd, so assignment is unambiguous. No other bubbles. Only 3 blue figures are clearly visible despite the count of 5.
- HUD: top-left "Wave 1" and top-right "Kills 0" — both match.
- Gates: left red "-12", right green "+13" — matches the strip left-to-right. Both legible, nothing covering them.
- Readability: enemy figures are tiny pink specks at the horizon; the "7" bubble floats well above them. The ally bubble is offset right of the visible figures. Otherwise clear.
- Visual quality (ranked): 1) Anchor each bubble to its crowd (bubble directly above the figures, not offset/floating) so a player can tell which crowd a number belongs to. 2) Enlarge distant enemy figures / add a subtle ground marker so a 7-crowd at 47.5 m is visible, not specks. 3) Reduce the empty sky band (camera pitch / horizon lower) so the track and action occupy more of the 540x960 frame.

## shot-01800 (tick 1800)

Truth: ally_count 18; groups [{id 117, count 16, z_m 42.388}]; wave_label "Wave 2"; kills 7; strips [{id 116, z_m 15.1, panels ["x2", "-12"]}]; phase running.

Observed:
- Counts: ally bubble "18" (large dark-blue, lower left-centre) — matches ally_count 18. Enemy bubble "16" (black, top centre) — matches group 117 count 16; the small pink row below it is the only enemy crowd. No other bubbles.
- HUD: top-left "Wave 2" and top-right "Kills 7" — both match.
- Gates: left blue "×2", right red "-12" — matches the strip left-to-right. Both legible, nothing covering them.
- Readability: the "18" bubble covers most of the ally crowd — only a row of blue heads/dots peeks above its top edge, so the crowd itself is barely visible. Enemy figures are again tiny pink specks under the "16". Gate panels are translucent, which is fine here.
- Visual quality (ranked): 1) Shrink / raise the ally bubble so it does not hide the crowd it counts (e.g. smaller, above the front row). 2) Make distant enemy figures larger or add a ground shadow/marker at the group position. 3) Give the enemy bubble the same dark, high-contrast backing as the ally bubble (the black box is OK, but its crowd anchor is missing).

## shot-03600 (tick 3600)

Truth: ally_count 104; groups [{id 622, count 56, z_m 0.6}]; wave_label "Wave 4"; kills 125; strips [{id 664, z_m 11.3, panels ["x3", "x3", "/2"]}, {id 826, z_m 23.3, panels ["-10", "x3", "x3"]}]; phase running.

Observed:
- Counts: ally bubble "104" (large dark-blue, bottom centre) — matches ally_count 104; the blue crowd is visible above/behind it. Enemy bubble "56" (black, upper left-centre) — matches group 622 count 56, but it floats over empty track/sky, roughly 200 px above and left of the pink/red enemy crowd at contact (z 0.6 m, lower left-centre, mixed with blue figures). Only one enemy group exists, so the value is right by elimination, but the bubble is not visibly over its crowd.
- HUD: top-left "Wave 4" and top-right "Kills 125" — both match.
- Gates: the two listed strips are correct left-to-right: the farther (upper) strip reads "-10", "×3", "×3" (id 826, z 23.3) and the nearer (middle) strip reads "×3", "×3", "÷2" (id 664, z 11.3). All six labels legible. BUT a third, unlisted gate row is visible at the very bottom: a red panel on the left (label covered by the "104" bubble) and a blue "×2" on the right. No JSON strip has a "×2" panel, and only two strips are listed. This extra row is a mismatch / misleading: it looks like a gate the player is about to cross.
- Readability: the "104" bubble covers the bottom gate row and part of the ally front rows. The enemy/ally melee mix at contact is hard to separate by colour at this size. Yellow bullet dots are visible mid-track.
- Visual quality (ranked): 1) Remove / explain the unlisted bottom gate row (×2) — a gate that is not in the simulation truth is the most misleading element in the run. 2) Anchor the "56" bubble over the pink crowd at contact instead of floating above empty track. 3) Offset the ally bubble upward/smaller so it does not cover a gate row or the front rows.

## shot-05400 (tick 5400)

Truth: ally_count 300; groups [{id 6477, count 141, z_m 48.567}]; wave_label "Wave 8"; kills 508; strips [{id 4180, z_m 3.25, panels ["-12", "x3", "x2"]}, {id 4883, z_m 15.0, panels ["+14", "+9", "/2"]}, {id 5444, z_m 27.0, panels ["-11", "x3", "x2"]}, {id 6619, z_m 41.35, panels ["+15", "-6", "+8"]}]; phase running.

Observed:
- Counts: ally bubble "300" (large dark-blue, bottom centre, below the blue crowd) — matches ally_count 300; the full 300-figure formation fills the lower track and is clearly readable. Enemy bubble "141" (black, top centre) — matches group 6477 count 141, but no enemy figures are visibly under it (group at 48.6 m; only empty track/gates). Only one enemy group exists, so assignment is unambiguous by elimination.
- HUD: top-left "Wave 8" and top-right "Kills 508" — both match.
- Gates: all four strips legible and correct left-to-right, nearest to farthest: "-12", "×3", "×2" (id 4180); "+14", "+9", "÷2" (id 4883); "-11", "×3", "×2" (id 5444); "+15", "-6", "+8" (id 6619). Nothing covers a label; the ally crowd sits below the nearest gate.
- Readability: best shot of the set — gates and the ally crowd are clear. The "141" bubble has no visible crowd to anchor to, and the upper sky/horizon is empty.
- Visual quality (ranked): 1) Show the distant enemy crowd (larger figures / a marker) so "141" is anchored, as in the 3600 case. 2) Reduce the empty sky band so the four gate rows and the crowd use more of the frame. 3) Keep the ally bubble below the crowd (as here) rather than over it — this placement works and should be the template for the other shots.

## shot-07000 (tick 7000)

Truth: ally_count 288; groups []; wave_label "Wave 11"; kills 1327; strips [{id 10112, z_m 13.7, panels ["+11", "x3", "-5"]}, {id 10973, z_m 25.7, panels ["+12", "+11", "/2"]}]; phase running.

Observed:
- Counts: ally bubble "288" (large dark-blue, bottom centre, below the blue crowd) — matches ally_count 288. No enemy bubble — correct, since groups is empty. However a small cluster of pink/red figures (about 6) is visible mid-track, just below the "+11 / ×3 / -5" strip and above the blue crowd, with no bubble. If groups is empty, those figures should not be there; they read as an uncounted enemy group.
- HUD: top-left "Wave 11" and top-right "Kills 1327" — both match.
- Gates: the two listed strips are correct left-to-right: nearer "+11", "×3", "-5" (id 10112, z 13.7) and farther "+12", "+11", "÷2" (id 10973, z 25.7). All legible. BUT a third, unlisted gate row is visible at the bottom foreground: "×2", "-12", "×2", overlapping the front rows of the blue crowd. No JSON strip has these panels. Same pattern as shot-03600: an extra bottom gate row not in the truth.
- Readability: the bottom "×2 / -12 / ×2" row covers the front rows of the ally crowd, and the un-bubbled pink cluster is ambiguous (enemy? debris?).
- Visual quality (ranked): 1) Remove / explain the unlisted bottom gate row (×2 / -12 / ×2) — it is the most misleading element in this shot. 2) Remove or bubble the un-bubbled pink cluster, or confirm it is not a live enemy group. 3) Keep the ally bubble below the crowd (as here) and do not let a gate row overlap the front rows.

## Summary

| shot | counts_ok | hud_ok | gates_ok | notes |
|---|---|---|---|---|
| 00600 | yes | yes | yes | Ally 5 / enemy 7 match; -12 / +13 correct. Enemy figures tiny, bubble offset. |
| 01800 | yes | yes | yes | Ally 18 / enemy 16 match; ×2 / -12 correct. Ally bubble hides most of the crowd. |
| 03600 | yes* | yes | no | Ally 104 / enemy 56 match by value, but "56" floats above empty track. Extra unlisted bottom gate row (red obscured, ×2); left label covered by "104". |
| 05400 | yes* | yes | yes | Ally 300 / enemy 141 match; all 4 strips correct. "141" has no visible crowd at 48.6 m. |
| 07000 | yes* | yes | no | Ally 288 matches; no enemy bubble (correct, groups empty) but an un-bubbled pink cluster is visible. Extra unlisted bottom gate row ×2 / -12 / ×2. |

\* counts_ok = yes on drawn-vs-truth values (every drawn number equals its JSON count, and no bubble is drawn for a missing group). The asterisk flags anchoring: in 03600/05400/07000 the enemy bubble is not visibly over a crowd, and in 07000 a pink cluster appears with no group in the truth.

Overall: HUD and all *listed* gate panels are correct in every shot. The recurring defects are (1) an extra bottom gate row in 03600 and 07000 that is not in the JSON truth, (2) enemy bubbles floating over empty track with no visible crowd, and (3) ally bubbles sometimes covering the crowd or a gate row. No drawn count value was wrong.

## Orchestrator notes (2026-12-20)

I checked the two `gates_ok = no` frames:
- The "extra unlisted bottom gate row" in frames 3600 and 7000 is the strip the allies are crossing. `battle_shots` left crossed strips out of the truth JSON, which misled the review. It now lists every strip with a `crossed` flag.
- The pink cluster with `groups = []` at tick 7000 is the death animation of the group destroyed just before: fading, falling figures, drawn by `CrowdView` from `kill` events.

Still open from this review: the 240 px bound lets an engaged group's bubble float well above its crowd (frame 3600), and a group at about 48 m is hard to see in fog (frame 5400). Neither changes a number shown.
