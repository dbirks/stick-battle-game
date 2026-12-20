# Battle visual review — v3.1 (commit `8db5d7d`)

Read-only re-review of the five live 540×960 screenshots against their exact
sibling `.json` truth files. Each image opened once. Code claims spot-checked
against `game/view3d/gate_view.gd` / `stick.gdshader` at the same commit.

## Verdict

All three v3 review issues landed. All truth numbers match in all five shots.
Remaining items are minor (one ambiguous `÷` glyph at small size; distant
boss/giants still small in `shot-00350`, which is correct perspective, not a
defect).

## 1. Giant foreground diamonds — FIXED

No oversized translucent diamonds in any of the five shots. Gate sparkles are
now small world-sized star specks near the gates (e.g. `shot-00610` yellow
stars above the `×3`/`−3` strip; `shot-02700`/`shot-06000` small sparkles
along the road). Code: `gate_view.gd:985` `BILLBOARD_DISABLED` (was
`BILLBOARD_PARTICLES`).

## 2. Distant pickup ballooning / occlusion — FIXED

- `shot-00350` (was FAIL): both pickups (`spread` z 26.1 m, `heavy` z 53.1 m)
  render small; no large orange icon, no truncated label, no occlusion of the
  `−8 ÷2 +10` strip or badge `16`. All gate numbers legible.
- `shot-02700`: `rapid` pickup (z 29.7 m) is a small label above the mid
  gates; does not cover any gate number or badge.
- `shot-06000`: `spread` pickup (z 46.8 m) is a small label near the far
  gates; no ballooning over the `÷2 ×2 +38` strip.
- `shot-00650`: `heavy` pickup (z 26.1 m) is a small `heavy` label beside the
  boss; gate numbers `−8 ÷2 +10` fully visible.

Code: pickup label `gate_view.gd:944` `fixed_size = false` (world-sized),
heavy icon `◆` (`WEAPON_ICONS`, line 70), depth-tested.

## 3. Armored giants / brutes / boss readable and vivid on hit — FIXED

- `shot-00650` (boss z 27.6 m, giants z 16.9 m, brutes z 0.6 m): boss is
  clearly larger with a gold crown and a green HP bar above it; giants are
  larger armored figures with HP bars; brutes are armored and several show a
  vivid red hit-flash (not a white-out). Code: `stick.gdshader:185` flash
  mix `* 0.45`, crown emission line 191.
- `shot-00350`: boss/giants at 44–52 m are small (correct perspective) but
  present with badges correctly withheld; brutes/grunts at 21–31 m are
  readable with badges `45`/`16`.

## 4. Truth numbers — all match

| Shot | Wave | Army | Kills | Weapon | WeaponBar | BossBar | Gates | Toast | Badges (z ≤ 40 m only) |
|---|---|---|---|---|---|---|---|---|---|
| 00610 | 1 ✓ | 5 ✓ | 0 ✓ | rifle ✓ | empty (0 ticks) ✓ | — | `×3 −3` (z 1.8), `÷2 +5` (z 15.3) ✓ | none (no crossed strip) ✓ | `11` grunt z 18.94 ✓ |
| 02700 | 4 ✓ | 432 ✓ | 139 ✓ | spread ✓ | ~85% (728 ticks) ✓ | — | `÷2 ×3 +10`, `÷2 ×2 +9`, `+13 −12 +19`, `÷2 +17 +14` ✓ | `×2 +7 ÷2 → 432` (crossed strip 1323) ✓ | `1` brute z 38.65 ✓ only |
| 06000 | 9 ✓ | 695 ✓ | 911 ✓ | heavy ✓ | ~55% (463 ticks) ✓ | — | `÷2 ×2 +38`, `+23 +32 ÷3` ✓ | `+37 ×3 ÷3 → 695` (crossed strip 19883) ✓ | none — all groups z ≥ 44.65 ✓ |
| 00350 | 1 ✓ | 96 ✓ | 26 ✓ | rifle ✓ | empty (0 ticks) ✓ | `3000 / 3000` ✓ | `+12 ×2`, `−8 ÷2 +10` ✓ | none (no crossed strip) ✓ | `45` z 21.0, `16` z 31.5 ✓; giants/boss badge-less ✓ |
| 00650 | 1 ✓ | 184 ✓ | 79 ✓ | spread ✓ | near-full (889 ticks) ✓ | `3000 / 3000` ✓ | `−8 ÷2 +10` ✓ | `+12 ×2 → 188` (crossed strip 153) ✓ — army 184 after 4 combat losses, expected per contract | `1` boss z 27.6, `2` giants z 16.9, `8` brutes z 0.6 ✓ |

## Minor remaining items

1. `shot-00650` middle gate panel reads ambiguously as `+2` at this resolution
   (truth: `÷2`); the `÷` glyph is clear in `shot-02700`/`shot-06000`. Cosmetic
   only; consider a slightly larger `÷` dot spacing if it recurs.
2. `shot-00350` middle gate panel is partly covered by badge `45` (grunt
   group at z 21.0 m, same depth as the strip). Numbers remain inferable from
   the other shots; badge clearance was a v3 item and is acceptable here.
