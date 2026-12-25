# Signpost Field Kit

**Pitch:** "Every mode starts at a signpost you walk through, one glance at the top bar says who is winning, and the result screen tells you exactly what killed you and how close the next medal was."

One rule everywhere: **colour says who, shape says what happened.**

## Screens

1. **Muster (title).** Dimmed live sim behind; stroke-drawn logo; PLAY (replays last mode), MODES, SETTINGS. First launch skips straight to a coached run.
2. **Crossroads (mode select).** A forked road in `_draw`, one signboard card per mode on a snap carousel, neighbours peeking 40 px. Card: name, three-verb line, looping 3 s diagram, length chip ("3 MIN"), best medal. Tap or drag the card down to march in.
3. **Briefing.** Bottom sheet, three lines: GOAL, DANGER, THUMB (animated gesture glyph). A ring auto-starts in 3 s; tap starts now; skipped after two views.
4. **Pause.** Sheet: RESUME (largest), RETRY, MODES, sound and haptics. Resume counts 3-2-1; auto-pause when the tab hides.
5. **Result.** Slam order: headline, cause line ("Lost 31 at a /2 gate, 1:42"), three medals with thresholds printed, four stat rows counting up, timeline strip (army size over time with event pips), next-medal line ("Gold at 120, you had 97"). RETRY sits where PLAY sat and arms after 36 ticks.
6. **Settings.** Sound, Music, Haptics, Shake (Full/Low/Off), Reduce flash, Big numbers, Left-handed, Reset hints.
7. **Coach hints.** A ghost thumb performs the gesture in the thumb zone and vanishes once the player does it. One at a time, three showings each, never pauses the sim.

## Widget kit

Tokens: Ink `#101522`, Slate `#1C2540`, Fog `#8A93A6`, Paper `#F6F1E4`, Blue `#2F7DFF`, Red `#F0433A`, Gold `#FFD166` (reward, combo), Mint `#3DDC97` (objective done), Violet `#9B6BFF` (neutral, hazard). Radius 14 cards, 22 pills; 4 px Ink border; 6 px darker lip under every pressable. Type 56 / 36 / 24 / 18 / 14 caps; 4 px Ink outline on text over the world; digits in fixed 0.6 em cells so counters never jitter. All icons are `_draw` strokes (the embedded font lacks glyphs). Minimum hit target 72x72, which is 48 CSS px on a 360 px phone.

| Widget | Size px | Notes |
|---|---|---|
| ChunkButton | 420x88, 200x72 | lip collapses on press |
| IconButton | 72x72 | pause, gear, back |
| CountBadge | 132x56 | team token and digits; world-anchored 96x44 |
| TugBar | 540x12 | blue against red strength |
| TimerRing, TimerBar | 64x64, 300x10 | pulses under 10 s |
| ObjectiveChip | 300x44 | text and 5 pips |
| ToastLane | 400x48 | one visible, queue 3 |
| ComboMeter | 120x64 | step and drain bar |
| DeltaFloater | 96x36 | "+12" up chevron, "-30" down chevron |
| EdgeArrow | 40x40 | off-screen threat |
| ModeCard | 420x520 | carousel item |
| Sheet | 540x420 | pause, briefing, settings |
| Medal | 96x96 | three tiers and empty |
| StatRow, Toggle | 460x48, 460x72 | whole row is the target |
| TimelineStrip | 460x90 | 360 samples |
| CoachChip | 360x44 | beside the ghost thumb |

## Motion and juice rules

- All motion is a function of an integer `ui_tick` the harness can set, so screenshot baselines repeat.
- Three curves: arrive (back-out, overshoot 1.12, 10 ticks), leave (cubic-out, 7 ticks), punch (scale 1 to 1.18 to 1, 8 ticks) on any value change. Screen changes take 14 ticks.
- Displayed counts reach the truth within 12 ticks.
- Loss: team colour drains to Fog, down chevron. Gain: team colour flashes to Paper, up chevron. Never red-for-bad.
- Floaters merge inside 15 ticks (thirty deaths read "-30"); 8 alive at most.
- One screen-wide effect at a time: shake (6 px, 10 ticks), flash (12% Paper, 4 ticks) or hit-stop (3 ticks, boss kill and wipe only).
- Every widget event has a procedural blip; each combo step is one semitone higher, cap 12. Vibrate 10 ms on confirm, 30 ms on a loss over 10.

## What is on screen

Top to bottom in a run: safe inset 48; TugBar at y 48; status band y 60-128 (blue CountBadge left, ObjectiveChip centre, red CountBadge and pause right); world window y 128-700 with ToastLane at y 150, world-anchored badges, floaters, edge arrows, ComboMeter at the right edge y 620; thumb zone y 700-920, empty except coach hints; bottom inset 40. Bands anchor top and bottom, so tall phones only grow the world window. The camera belongs to each mode.

## Why it is fun

Today a run ends with a count and a retry. Here every death has a named cause, a medal missed by a printed margin, and a timeline showing the gate where the run turned: that is the "one more go". The tug bar makes any mode read as red versus blue in half a second. The combo pitch ladder and a merged "-30" floater are the clip moments.

## Simulation data shape

The kit never reads a sim. Each mode fills flat integer structures:

- `HudFrame` per tick: `tick, time_left, blue, red, obj_id, obj_cur, obj_max, combo_step, combo_left, meter_kind, meter_cur, meter_max`, and `events: PackedInt32Array` of `(kind, amount, x, z)`.
- `RunResult`: `outcome, score, stats[4], cause_code, cause_amount, cause_tick, timeline[<=360]`, sampled every 60 ticks.
- `ModeCard` (static): `id, name, verbs, session_ticks, medal_thresholds[3], stat_labels[4]`.
- `Profile` (saved): best medal per mode, hints bitmask, settings bitmask.

Order: `sim.step`, `sim.fill_hud(frame)`, `hud.apply(frame)` (the diff against the previous frame spawns punches and floaters), `ui_tick += 1`, draw.

## Build slices

1. **Tokens and icons:** `game/ui_kit/ui_tokens.gd`, `ui_theme.gd`, `ui_icons.gd`, `ui_gallery.tscn`; about 450 lines.
2. **Widgets:** `game/ui_kit/widgets/*.gd`; about 900.
3. **Motion:** `ui_clock.gd`, `ui_motion.gd`, `ui_juice.gd`, `ui_sfx.gd`; about 350.
4. **Shell:** `game/shell/shell.tscn`, `shell.gd`, `mode_registry.gd`, `profile_store.gd`; about 700.
5. **HUD contract:** `hud_frame.gd`, `run_result.gd`, `run_hud.gd`, `coach.gd`, and `battle_hud_adapter.gd` for the current mode; about 600.
6. **Harness:** shell-walk scenario and `game/tests/test_ui_kit.gd`; screenshots at 360x640, 390x844, 540x960; asserts on bands and 72 px targets; about 300.

## Risks and how to de-risk in a day

- **Polish on a boring game.** Wire the adapter to the current battle first; cause line, medals and timeline alone show whether retries go up.
- **Rewriting the 2,496-line `/home/user/stick-battle-game/game/view3d/hud.gd`.** Do not; new modes use the kit, the old HUD stays until the adapter matches it.
- **Default font looks cheap.** Gallery scene at 360 CSS px on day one; fallback is seven-stroke digits in `_draw`.
- **Top-right pause is a thumb stretch.** Left-handed mirror plus auto-pause; check reach in the mobile smoke.
- **Juice costs frames on web.** Control transforms only, capped counts; rerun the existing load-gated fps A/B.