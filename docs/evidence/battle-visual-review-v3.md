# Battle v3 visual review — truth-checked

Read-only review. Each of the 5 screenshots opened exactly once and checked
against its sibling `.json` truth file (expanded v3 truth: `kind`, `hp_total`,
`boss_hp`, `weapon`, `weapon_ticks`, `pickups`). No code was edited.
`artifacts/shots-v3-boss/shot-00960.*` was not in the brief and was not reviewed.

## Per-image checks

### 1. `artifacts/shots-v3/shot-00610.png` (tick 610, early live)

- **Truth match — PASS.** HUD `Wave 1`, army `5`, `Kills 0`, weapon `rifle`;
  no WeaponBar (truth `weapon_ticks: 0`) and no BossBar (`boss_hp: null`).
  Near strip (z 1.8 m): `×3`, `-3` ✓. Far strip (z 15.3 m): `÷2`, `+5` ✓.
  Enemy badge `11` (grunt group, z 18.94 m ≤ 40 m) ✓. No toast (both strips
  `crossed: false`) ✓. No pickups in truth, none drawn ✓.
- **Visual.** Cleanest shot. Blue stick army of 5 legible at the bottom with
  count badge `5`. Holographic translucent gates, mountains/horizon, green
  terrain skirt continuous to the road — no mint gap, no floating road end.
  Pennants are static triangles; no muzzle flash/tracer expected yet (no
  engagement). Contact shadows faint.

### 2. `artifacts/shots-v3/shot-02700.png` (tick 2700, mid live)

- **Truth match — PASS.** HUD `Wave 4`, army `432`, `Kills 139`, weapon
  `spread`; blue WeaponBar present (`weapon_ticks: 728`, ~2/3 full). Toast
  `×2 +7 ÷2 → 432` matches crossed strip 1323 (`x2, +7, /2`) and current
  army count — `÷` glyph renders correctly. All 4 uncrossed strips legible:
  `÷2 ×3 +10` (z 4.86), `÷2 ×2 +9` (z 22.95), `+13 -12 +19` (z 36.45),
  `÷2 +17 +14` (z 49.95). Enemy badge `1` (brute, z 38.65 m ≤ 40 m) ✓ —
  the only badge, as truth requires.
- **Pickup occlusion — PASS (with note).** `rapid` pickup (z 29.7 m) label
  sits between the z 22.95 and z 36.45 strips; every panel number of both
  strips remains visible. It does not draw over a closer panel.
- **Visual.** Dense blue army reads well; small blue tracer dots in the
  formation. Sunset sky, mountains, skirt all clean. **Issue:** three large
  translucent coloured diamonds (blue/green/red) float over the foreground
  army at the bottom — identity unclear, they obscure soldiers. See fix 3.

### 3. `artifacts/shots-v3/shot-06000.png` (tick 6000, late live)

- **Truth match — PASS.** HUD `Wave 9`, army `695`, `Kills 911`, weapon
  `heavy`; orange WeaponBar present (`weapon_ticks: 463`, ~half full).
  Toast `+37 ×3 ÷3 → 695` matches crossed strip 19883 and army count —
  `÷` glyph correct. Strips `÷2 ×2 +38` (z 40.05) and `+23 +32 ÷3`
  (z 53.55) legible. **No enemy badges** — correct, all groups are at
  z ≥ 44.65 m (> 40 m). No BossBar ✓.
- **Pickup occlusion — BORDERLINE PASS.** `spread` pickup (z 46.8 m) label
  and blue icon sit above the closer z 40.05 strip; its numbers (`÷2 ×2
  +38`) survive underneath, but the label overlaps the strip's top edge
  and the farther strip's row. Numbers are not hidden, but the margin is
  thin.
- **Visual.** Orange tracer streaks down the road — best action feel of the
  live set. Enemies at 44–67 m are sub-pixel dots; no brute/giant
  silhouette or HP bar can be judged here. Same large translucent diamonds
  (green/yellow/red) over the foreground army as in shot 02700.

### 4. `artifacts/shots-v3-boss/shot-00350.png` (tick 350, boss fixture)

- **Truth match — mostly PASS, occlusion FAIL.** `BOSS 3000 / 3000` bar ✓
  (`boss_hp` 3000/3000). HUD `Wave 1`, army `96`, `Kills 26`, `rifle`;
  no WeaponBar (`weapon_ticks: 0`) ✓. Strips `+12 ×2` (z 22.5) and
  `-8 ÷2 +10` (z 36.0) present. Badges `45` (grunts, z 21.0) and `16`
  (brutes, z 31.5) ✓; giants (z 43.9) and boss (z 51.6) correctly badge-less.
- **Pickup occlusion — FAIL.** A large orange pickup icon with a truncated
  label (`he…`, presumably the far `heavy` pickup at z 53.1 m, or the
  `spread` pickup at z 26.1 m) is drawn large in mid-frame, overlapping
  the z 36.0 gate strip and badge `16`, hiding the label's own text.
  A distant pickup must never render at this size over closer gates.
- **Big enemies — NOT VERIFIED / FAIL.** At 31–52 m the brutes, giants and
  boss are tiny; no armor/helm/crown silhouette and no discernible HP bar
  is visible for any group. The red grunt mob at z 21 m is the only
  clearly readable enemy. This fixture was supposed to prove big-enemy
  readability; it does not.

### 5. `artifacts/shots-v3-boss/shot-00650.png` (tick 650, boss fixture)

- **Truth match — PASS with one discrepancy.** `BOSS 3000 / 3000` ✓.
  HUD `Wave 1`, army `184`, `Kills 79`, weapon `spread`; blue WeaponBar
  near-full (`weapon_ticks: 889`) ✓ — live pickup change from `rifle`
  (shot 00350) to `spread` is confirmed in HUD + bar, with `SPREAD SHOT!`
  banner. Toast `+12 ×2 → 188` matches crossed strip 153 (`+12, x2`) but
  the result `188` ≠ current HUD army `184` (Δ4 — plausibly post-gate
  losses, but the truth file alone cannot prove it; flag, don't assume).
  Strip `-8 ÷2 +10` (z 9.0) present; the `÷` glyph is small and at this
  resolution reads ambiguously as `+2` — verify at zoom. Badges `1` (boss,
  z 27.6), `2` (giants, z 16.9), `8` (brutes, z 0.6) all ≤ 40 m ✓.
- **Pickup occlusion — PASS.** `heavy` pickup (z 26.1 m) label sits above
  the z 9.0 strip; all gate numbers visible. Badge `2` clips the label's
  left edge only.
- **Big enemies — PARTIAL.** Giants at z 16.9 m read as larger horned
  pale figures with small green HP bars; brutes at z 0.6 m are large but
  read as pale figures with red caps, not unmistakable armor/helm. The
  boss at z 27.6 m is an orange blob with a badge — no crown, no
  unmistakable boss silhouette. HP bars exist but are tiny/inconsistent.
  Same foreground translucent diamond (blue/yellow) over the army.

## Verdict

**Landed:** HUD (Wave/Army/Kills/Weapon), WeaponBar presence and fill
ordering (463 < 728 < 889 ticks), BossBar, gate panel numbers, toast
ops/results including `÷`, enemy-badge distance rule (z ≤ 40 m) in all
five shots, live weapon change rifle → spread, horizon/mountains/terrain
skirt (no mint gap or floating road end in any shot), tracer feel in
06000/00650.

**Still open:** (1) distant-pickup occlusion/scale — regressed in the
boss fixture (00350); (2) big-enemy readability — brutes/giants/boss are
not unmistakably larger with armor/helm/crown and HP bars at 20–50 m;
(3) unexplained oversized translucent diamonds over the foreground army
in 02700/06000/00650; (4) toast result vs HUD army mismatch in 00650;
(5) muzzle flashes, contact shadows and pennant wave not evidenced in
any still (may be motion-only — needs action stills to confirm).

## Top 5 polish fixes (priority order)

1. **Fix pickup depth sorting/scale.** Sort pickups by z against gate
   strips; cap pickup label/icon size by distance; never draw a pickup
   label over a closer strip or badge. Regression target: 00350.
2. **Make boss/giant/brute unmistakable at range.** Distinct crown/helm/
   armor silhouettes, larger scale steps, and always-visible HP bars
   above every non-grunt group (and grunts when close). Regression
   target: 00350 (nothing readable) and 00650 (boss = orange blob).
3. **Identify and remove the foreground translucent diamonds** in
   02700/06000/00650 — they obscure the army and read as rendering
   artifacts, not effects.
4. **Resolve toast vs HUD in 00650** (`→ 188` vs army `184`): either
   freeze the toast to the gate result and label it as such, or
   recompute; and confirm the `÷` glyph renders unambiguously at gate
   size (00650 middle panel).
5. **Tactile polish pass, verified with action stills:** muzzle flash on
   fire, stronger contact shadows under figures, animated (waving)
   pennants, and dust puffs on gate crossing — none is evidenced in
   these five stills.
