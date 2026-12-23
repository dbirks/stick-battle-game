# Independent Implementation Review: Battle v5 "Blitz" (ADR-0021)

**Reviewer:** Gemini Neon (code & screenshot audit only — no code edited, no git/Godot/browser run)
**Reviewed:** `docs/adr/0021-blitz-rules.md`, `docs/contracts/battle.md`, `game/simulation/battle/*`, `game/tests/test_blitz.gd`, `game/view3d/{crowd_view,gate_view,hud,arena_view,arena_scenery}.gd`, `game/view3d/{stick,gate_panel}.gdshader`, and screenshots (`artifacts/crowd_blitz_*.png`, `artifacts/living-*.png`, `artifacts/v5-arena-speed.png`, `/tmp/claude-1000/s/865352581370/scratchpad/frenzy.png`).

**Bottom line:** The sim architecture is clean and disciplined, and restoring enemy gate crossings + clamping `MAX_COLS` + fixed-pool shells are huge wins. **However, there are 5 real simulation bugs and 9 concrete view/HUD bugs** — several of them glaringly visible in your screenshots (gold Boss crowns on every gunner, invisible double-scaled gunner tubes, vertical white "flagpole" speed lines sticking out of the grass, invisible ground-buried explosions, and `SPEED UP!` silently deleting `WAVE N` on tick 0). Also, a non-dodging gate-only bot averaging **7.5 waves (2/6 surviving)** is a red flag that gunners and late-wave pressure are still too soft once dodging is added.

---

## 1. Real Bugs (with `file:line` and concrete failing cases)

### Simulation Bugs

1. **Dead gunners fire phantom shells on the tick they die** — `game/simulation/battle/shells.gd:64-72` (interaction with `battle_world.gd:44-46`)
   - `BattleWorld.step()` runs `Fire.update` (line 44) → `Shells.update` (line 45) → `state.remove_dead()` (line 46).
   - `Shells._aim` loops over `g.soldiers` without checking `if t.hp[i] <= 0: continue`.
   - **Failing case:** A standing gunner (id `12`) takes its lethal bullet (`hp <= 0`) during `Fire.update` on tick `t` where `(t + 12 * 7) % 180 == 0`. `Shells._aim` spawns a shell and emits `shell_aim`, then `remove_dead()` emits `kill` for gunner `12` in the same tick. *(Related fairness bug: shells already in `fuse > 0` keep charging and launch out of empty air after their gunner dies.)*

2. **Crossing an enemy-shattered golden panel STILL awards streak credit (and triggers FRENZY)** — `game/simulation/battle/gates.gd:85-89`
   - `_apply_panels` sets local `shattered = true` and `op = "none"` (`added = 0`), leaving `panel.op` unchanged (`"mul"` or `"add"`).
   - Line 86 then calls `strip.active_op(judged, BattleRules.ALLY, state.tick)` which returns `["mul", 3]`, so `GatePanel.is_good("mul")` evaluates `true` and calls `credit_streak(state)`.
   - **Failing case:** Enemies claim golden `★×3` panel 0 (`claimed_team = ENEMY`). Allies cross panel 0 in a blitz game. The `gate` event reports `shattered: true, added: 0`, yet `Gates._resolve_allies` emits `streak: 1` (or fires `frenzy` at streak 3→4) for walking through a dead shattered gate.

3. **`gate_sabotage` almost never triggers on `div 2` for medium/large enemy groups (multi-row crossing bug)** — `game/simulation/battle/gates.gd:268-271`
   - Line 269 checks `removed_ids.size() * 4 >= before` on a **single tick's** crossers.
   - In blitz, grunts outpace strips by only `30..55` units/tick (`KIND_REL_SPEED[GRUNT]`), while rows are `SPACING = 450` apart — so rows cross **8–15 ticks apart**, one row per tick.
   - **Failing case:** A 40-grunt group (`cols = 8`, 5 rows deep) crosses `div 2` at relative speed `40`. Each row removes `4` soldiers: tick 0 removes `4/40` (`16 < 40`), tick 11 removes `4/36` (`16 < 36`), tick 22 removes `4/32` (`16 < 32`), tick 33 removes `4/28` (`16 < 28`), tick 44 removes `4/24` (`16 < 24`). **The group loses 20 of 40 soldiers (50%), yet `gate_sabotage` never fires.** Any group of ≥ 19 grunts (4+ rows) fails this check on `div 2`. (`test_blitz.gd:248` passed only because it tested `count = 8`, 2 rows, at rel speed `110`.)
   - **Fix:** Track cumulative enemy gate removals per strip (or per `(strip, group)`), or check `removed_ids.size() >= 6` / cumulative removed `>= 25%` of group size at first contact.

4. **2-bad strips + Flip panels create all-bad strips and violate ADR-0021's "never two divisions" rule** — `game/simulation/battle/waves.gd:199-207` (masked by `game/tests/test_blitz.gd:332`)
   - On waves `w >= 4`, lines 199–201 have a 1/3 chance to convert `panels[1]` to `sub`, leaving 2 bad panels (one often `div 2` or `div 3`, plus `sub`) and 1 good panel.
   - Then `if si == flip_si:` replaces `_first_good(panels)` — the **only** good panel — with `{"op": "mul", "n": 3, "alt": ["div", 2], ...}`.
   - **Failing case:** Wave 4+, strip `si == flip_si` rolls 2-bad (`div 3`, `sub`) + flip (`×3 ↔ ÷2`). During the `alt` phase, the strip is **`div 3 | sub | div 2`** — two divisions simultaneously and zero safe panels! `test_blitz.gd:332` hid this by skipping flip panels (`continue`) before counting `divs`. Similarly, if `golden_si` lands on a 2-bad strip and an enemy claims it, all 3 panels are bad/dead.
   - *(Minor related validation mismatch: `waves.gd:209` computes `add * 3 / 2` for golden panels, which exceeds `100` from wave 13+, and `waves.gd:195,201` `sub` exceeds `100` once `army >= 360` — rejected by `battle_world.gd:173`'s `n > 100` fixture cap if a generated wave is exported.)*

5. **FRENZY off-by-one: fire buff drops 1 tick early (lasts 239 ticks, not 240)** — `game/simulation/battle/fire.gd:23-27`
   - `Fire.update` decrements `state.frenzy_ticks` from `1 → 0` and emits `frenzy_end` BEFORE calling `_fire_allies(state)` (line 27), which then sees `state.frenzy_ticks == 0` and skips the fire buff. Meanwhile on the trigger tick, `Formation.move_squad` already ran in step 2 before `Gates.update` set `frenzy_ticks = 240`. Both fire and steering buffs therefore run for **239 ticks**, not 240.

### View & HUD Bugs (many visible in the screenshots)

6. **Every gunner wears a glowing gold Boss crown, Giant horns, and Brute pauldrons** — `game/view3d/crowd_view.gd:1066` (and `:1299`) + `game/view3d/stick.gdshader:131-136`
   - `crowd_view.gd:1066` writes `scratch[offset + 19] = float(kind) / 3.0`. For `GUNNER` (`kind = 4`), `tier = 1.333 >= 0.9`, triggering all three armor/boss thresholds in `stick.gdshader:133` AND extrapolating `stride = mix(1.0, 0.58, 1.333) = 0.44` (`stick.gdshader:79`).
   - **Visible in:** `artifacts/crowd_blitz_lanes.png`, `crowd_blitz_burst.png`, `crowd_blitz_frenzy.png` — all 4 purple gunners have bright glowing gold Boss crowns on their heads.

7. **Gunner artillery tubes are double-scaled down to 1.7 cm and completely invisible** — `game/view3d/crowd_view.gd:264` + `:1579`
   - Line 264 builds `tube_mesh.size = Vector3(0.13, 0.13, 0.55)`. Line 1579 THEN multiplies the instance transform by `Basis.from_scale(Vector3(0.13, 0.13, 0.55))` a second time, shrinking the tube to `0.0169 × 0.0169 × 0.30 m` (sub-pixel at camera distance!).
   - **Visible in:** `artifacts/crowd_blitz_lanes.png` — zero tubes visible on any of the 4 gunners. (Also `GUNNER_TUBE_HEIGHT = 0.42` is knee-height on a `1.30 m`-tall crouched size-2 gunner; shoulder height is `~0.95 m`.)

8. **Air speed lines are rotated vertically (+Y) and look like floating white poles in the grass** — `game/view3d/arena_view.gd:267-271`
   - `QuadMesh` has `size = Vector2(0.05, 1.0)` (long axis = local `Y`). For `band == 0` (curbs), slot `9` (`basis.y.z = length`) lays the streak along `Z`. For `band == 1, 2` (air), slot `5` (`basis.y.y = length`) stands the streak **straight up vertically**!
   - **Visible in:** `artifacts/v5-arena-speed.png`, `crowd_blitz_frenzy.png`, and `scratchpad/frenzy.png` — vertical white sticks standing upright over the grass on both sides of the road.

9. **Roadside scenery ignores `march_speed` and slides at 0.36× road speed** — `game/view3d/arena_scenery.gd:8, 162`
   - `ArenaView` fixed road scroll to accumulate `march_speed` (`0.15..0.25 m/tick`), but `ArenaScenery.refresh(tick)` still uses hardcoded `SCROLL_PER_TICK = 0.09` (`0.09 m/tick`). At `march_speed = 250`, the road surface and gates race past **2.78× faster** than the road curbs bolted to the edges of the road.

10. **Shell lane pulse never accelerates with proximity** — `game/view3d/crowd_view.gd:1625`
    - Computes `proximity = clampf(1.0 - float(aim_z) / stand_z, 0.0, 1.0)` using `aim_z` (fixed at `22000 == stand_z`) instead of current `z`. `proximity` is permanently `0.0`, so lanes never pulse faster as impact approaches.

11. **Shell lane depth truncates mid-road if first seen mid-flight** — `game/view3d/crowd_view.gd:1621-1623`
    - `_shell_lane_z[id] = z` records whatever `z` the shell has on the first rendered `refresh()`. If a lag spike / frame skip / preview jump steps multiple ticks between renders, the hazard lane starts halfway down the track instead of at the gunner (`GUNNER_STAND_Z` or `shell_aim`'s `z`).

12. **HUD `SPEED UP!` immediately erases `WAVE N` on frame 0, and `INCOMING!` erases `FRENZY!`** — `game/view3d/hud.gd:180-182, 1132-1135, 1150-1152`
    - On every generated wave `1..10`, `_apply_callout_events` (line 180) handles `wave_start` and shows `"WAVE N"`. Two lines later in the **same `refresh()`**, `_apply_blitz_events` (line 182) handles the same `wave_start`, sees `speed > _last_wave_speed`, and calls `_show_speed()` → `_clear_callout()`, **deleting `"WAVE N"` before it ever renders a single frame.**
    - Similarly, any `shell_aim` event during the 1.4 s `FRENZY!` banner calls `_show_incoming()` → `_clear_frenzy_banner()`, killing your Frenzy celebration banner instantly.

13. **HUD `StreakPips` never fills all 4 pips and shows empty `○○○○` during FRENZY** — `game/view3d/hud.gd:1221, 1244`
    - `clampi(s.streak, 0, BattleRules.FRENZY_STREAK - 1)` caps at `3`, and during Frenzy `s.streak == 0`, so the 4 pips turn completely dark/empty right above the bright yellow Frenzy bar (`living-hud_frenzy.png`). Also `_apply_blitz_events` (line 1255) updates invisible `streak_pips.text` without updating `PipRow` textures.

14. **`_evade` makes cornered enemies walk *across* the player's bullets** — `game/simulation/battle/formation.gd:79-85`
    - When `dx >= 0`, `right_ok == false`, and `left_ok == true` (e.g., `squad_x = 6500`, `a_half = 2925`, enemy at `x = 7000`), `target` flips to `left = 1850`, causing the enemy group to march straight across the player's entire fire stream trying to reach the far wall instead of hugging its own side.

---

## 2. Fairness & Readability Problems Visible in the Screenshots

1. **Shell bursts are buried underneath the army (`artifacts/crowd_blitz_burst.png`)**
   - `ring_mm` and `flash_mm` draw flat on the ground at `y = 0.05 m` (`crowd_view.gd:1732`). Underneath 65 standing 0.9 m stick figures, the explosion is nearly invisible — you can barely tell a shell just burst in `crowd_blitz_burst.png`. Raise burst flashes/sparks to torso height (`y = 0.7–1.2 m`, billboarded) and make the shockwave ring wider and brighter.

2. **Flying shell orb has no ground shadow and looks like a gate ornament (`artifacts/crowd_blitz_lanes.png`)**
   - In `crowd_blitz_lanes.png`, the white sphere sits right on top of the `+12 | ×2` seam with no shadow directly beneath it on the lane, so you cannot read its altitude or time-to-impact. Adding a shrinking/darkening target reticle or shadow dot on the ground at `(x_view, 0.04, z_view)` makes impact timing immediately intuitive.

3. **Warning bar blends into the hazard lane, and gates clip the lanes (`artifacts/crowd_blitz_lanes.png`)**
   - `ShellWarnBars` is solid `#ffd600` (`crowd_view.gd:1651`) drawn on top of `#ffd600`/black stripes — virtually invisible! Use a distinct high-contrast **bright red-orange or white/red chevron bar** at `z = +3000`.
   - The gate's `DepthOccluder` cleanly slices the hazard lanes in half when a gate passes between gunners and allies, breaking the visual link from gunner to lane. (Render shell lanes after/above road depth or accept mild overlay behind translucent panels.)

4. **Flip-Gate text is low-contrast green-on-green, and doesn't show what it flips into (`artifacts/living-flip.png`)**
   - `gate_view.gd:715` tints flip labels with `base_color.lightened(0.25)`, turning `+12` muddy green-on-green (and `÷2` red-on-red!). Keep flip text crisp `Color.WHITE` like normal panels.
   - The `0.07 m` yellow `FlipTimer` bar at the top edge is hair-thin on a phone and **doesn't tell the player what the alternate op is**. At minimum, double the timer bar thickness (`0.18 m`), color the bar by the *upcoming* op (red when about to flip to `÷2`, blue/gold when about to flip to `×3`), and add a small `⇄ ÷2` pill below the main label.

5. **Frenzy orange allies risk blending with red enemies (`scratchpad/frenzy.png`)**
   - The shader fix in `scratchpad/frenzy.png` is much better than the blown-out beige in `crowd_blitz_frenzy.png`, **but** saturated orange-red (`vec3(1.0, 0.42, 0.02)`) is uncomfortably close to `#ff3b3b` enemies during chaotic melee. Pushing Frenzy toward **bright gold-yellow (`#ffbe0b` / `#ffd166`)** keeps allies visually distinct from red enemies while matching the gold HUD Frenzy bar and streak pips.
   - Also in `living-hud_frenzy.png`, once the 1.4 s `FRENZY!` banner fades, there is 2.6 s of active Frenzy left with just an unlabeled yellow bar under 4 empty circles (`○○○○`). Light all 4 pips gold (or pulse them) while `frenzy_ticks > 0`.

6. **Visual polish wins worth keeping:** `living-golden.png` (`★×3`), `living-shattered.png` (cracked gray `✕`), `living-slide_a/b.png` (clean scaling with zero label bleed), and the `StreakPips` top-bar placement all read cleanly at 540×960.

---

## 3. Balance & Fun Concerns With the Numbers As Implemented

1. **A non-dodging gate-only bot ALREADY averages 7.5 waves (2/6 surviving) — late game is too forgiving.**
   - Your target for a *dodge+hunt* scripted bot is 6–10 waves. If a bot that **ignores every single shell** already hits 7.5 waves and survives 33% of seeds to 12,000 ticks, then a human (or a bot that actually dodges and hunts gunners) will cruise past wave 12+.
   - **Why:**
     - **Too many good gates per wave:** `3 + min(3, w / 2)` = **6 strips/wave** by wave 6, plus golden `×3` and flip `×3`. A single `×2` gate adds `+150` troops, effortlessly out-healing un-dodged gunners.
     - **Gunners are too passive & slow:** At `GUNNER_INTERVAL = 180` (3.0 s) and max `4` gunners, total fire is `<= 1.33` shells/sec (~6–9 kills on a direct hit). Worse, `GUNNER_DRIFT = 20` walks gunners straight into the center of your rifles so they die before firing a second volley.
     - **Weapon pickups last too long for Blitz pace:** `WEAPON_TICKS = 900` (15 s) was tuned for slow v2/v4 waves. With faster Blitz waves (`WAVE_GAP = 30`, enemies at `180–320/tick`), a 15-second Rapid/Spread pickup lasts nearly the whole wave — stacking with `2.0× DPS` Frenzy to melt bosses and brutes effortlessly.

2. **Deviation (b) (`MAX_COLS = 14`, `SPACING = 450`): workable, with two caveats.**
   - `width = 5,850` (`squad_x in [2925, 7075]`) successfully unlocks the outer 3-panel gates and gives 4,150 units of travel. The center `27%` of the track (`[3670, 6330]`) is still impossible to completely clear against a `480`-radius shell once `n >= 114`, which is actually a fair "big army is clumsier" tradeoff — you can shift to take a glancing 2–3 troop clip instead of a 9-troop center hit.
   - **Caveat:** At `1,000` allies, `72` rows × `450` = **`31.95 m` deep** (`10 m` behind `CAMERA_BACK = 22.0 m`!), and a strip takes `2.13 s` to finish sweeping the back rows. If you ever tighten `SPACING` only on `z` (e.g., `ROW_SPACING = 360`, keeping `COL_SPACING = 450` so `HIT_RADIUS` parity stays untouched), late armies stay on-screen and sweeps feel much snappier.

3. **Deviation (a) (Evasion instead of Pursuit): smart fix for idle, needs polish to feel fun.**
   - Switching from pursuit to evasion solved the idle-survivability exploit cleanly (`4.33 → 1.83` waves) — good measurement-driven call.
   - **Two fun gaps to close:**
     - **Zero telegraph:** Enemies slide sideways with no lateral lean or visual cue, so players don't immediately realize *why* enemies are dodging their bullets or that they can actively herd them into bad gates.
     - **No sabotage payoff (Bug #3):** Even when you skillfully herd a 40-grunt horde into `÷2`, the single-tick `25%` check fails, robbing you of `BAITED!` and `+1` streak. Fixing Bug #3 immediately makes evasion-herding feel awesome!

4. **Waves 0–1 still start slow.**
   - Wave 0 has `march_speed = 150` (0 speed lines), `GROUP_LEAD = 100`, 2-panel static gates, no gunners, no flip/golden/slide. The Blitz personality doesn't kick in until wave 2–3 (~25–35 seconds into a run). Lowering wave 0–1 `GROUP_LEAD` to `50` and introducing Flip or Golden on wave 1 gets players hooked in the first 10 seconds.

---

## 4. Top 5 Most Valuable Changes Left, in Order

1. **Fix the 5 sim bugs first (`shells.gd`, `gates.gd`, `waves.gd`, `fire.gd`).**
   - Add `if t.hp[i] <= 0: continue` in `Shells._aim` (and consider canceling `fuse > 0` shells if their owner dies).
   - Skip `credit_streak` when the judged golden panel was shattered (`panel.golden and panel.claimed_team != BattleRules.ALLY`).
   - Fix `gate_sabotage` for multi-row enemy groups by accumulating enemy gate losses per strip (not single-tick `removed * 4 >= before`) so herding 20–100 grunts into `÷2` actually pays out `BAITED!` + streak.
   - Prevent `flip_si` and `golden_si` from landing on a 2-bad strip (never produce `div | sub | div` or 0-good strips), and clamp golden `add` / `sub` or raise `parse_fixture`'s cap above 100.
   - Decrement `frenzy_ticks` *after* `_fire_allies` (or check `was_frenzy`) so FRENZY runs a clean 240 ticks.

2. **Fix the glaring view/HUD bugs visible in the screenshots (`crowd_view.gd`, `arena_view.gd`, `arena_scenery.gd`, `hud.gd`).**
   - Cap `tier` in `crowd_view.gd:1066` (e.g., `0.35` for `GUNNER`, not `4.0 / 3.0`) so gunners stop wearing gold Boss crowns.
   - Remove the duplicate `Basis.from_scale` on `GunnerTubes` (`crowd_view.gd:1579`) and raise `GUNNER_TUBE_HEIGHT` to `~0.95 m` so artillery barrels are actually visible.
   - Fix air speed lines (`arena_view.gd:267-271`) to align along `Z`, not vertical `+Y` poles, and pass cumulative `_scroll` into `ArenaScenery` so curbs and fences match `march_speed`.
   - Fix `crowd_view.gd:1625` (`proximity` using current `z`, not static `aim_z`) and seed `_shell_lane_z[id]` from `GUNNER_STAND_Z` / `shell_aim` event `z`.
   - Fix `hud.gd` banner clobbering (`SPEED UP!` deleting `WAVE N` on tick 0; `INCOMING!` deleting `FRENZY!`) and light all 4 streak pips gold during active Frenzy.

3. **Upgrade readability for Flip-Gates, Shell Threats, and Frenzy on 540×960 (`gate_view.gd`, `crowd_view.gd`, `stick.gdshader`).**
   - Restore crisp `Color.WHITE` text on Flip-Gates (`gate_view.gd:715`), thicken `FlipTimer` (`0.18 m`) tinted to the *incoming* alt op, and display a small `⇄ ÷2` sub-label so players know what's coming.
   - Elevate burst rings/flashes (`y = 0.7–1.2 m` billboarded flash + brighter ring), add a ground shadow/reticle directly under flying `ShellOrbs`, and recolor `ShellWarnBars` to high-contrast red-orange/white (not yellow-on-yellow).
   - Shift Frenzy army tint from orange-red toward bright gold-yellow (`#ffbe0b`) so allies stay unmistakable against `#ff3b3b` enemies in melee.

4. **Tighten Blitz difficulty & test against a dodge+hunt scripted bot (`rules.gd`, `waves.gd`, `formation.gd`, `harness/*`).**
   - Add shell-dodging and gunner-hunting to the scripted ladder bot, then tune until **gate-only** drops to ~4–5 waves and **dodge+hunt** lands cleanly in 7–10 waves:
     - Reduce `WEAPON_TICKS` `900 → 600` (10 s) and cap strips at `3 + min(2, w / 2)` (max 5/wave).
     - Make gunners hold a `±2200` offset from `squad_x` (so they stop suiciding into dead-center fire) and speed up their cadence (`GUNNER_INTERVAL` `180 → 145`, `SHELL_SPEED` `260 → 290`, or `SHELL_DMG` / `BLAST_R` 480 → 520).
     - Bring Flip or Golden in at wave 1 and cut wave 0–1 `GROUP_LEAD` to `50` for a faster opening hook.

5. **Fix `_evade` wall-crossover suicide & add enemy evasion lean (`formation.gd`, `crowd_view.gd`).**
   - In `formation.gd:79-85`, when an evading group's own side hits the track edge (`not right_ok` / `not left_ok`), hold/slide along that wall instead of flipping `target` across the player's entire fire zone.
   - Add a subtle lateral lean to moving enemy groups in `crowd_view.gd` so players visually *feel* enemies ducking their shots and actively herd them into bad gates.
