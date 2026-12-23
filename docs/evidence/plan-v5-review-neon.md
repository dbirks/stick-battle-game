# Independent Game-Design Review: Battle v5 "Blitz"

**Reviewer:** Gemini Neon (independent review — design & sim audit only; no code edited)
**Reviewed against:** `docs/plan-v5-blitz.md`, `docs/game-design.md`, `docs/contracts/battle.md`, `AGENTS.md`, `game/simulation/battle/{rules,waves,gates,formation,fire,melee,battle_world,battle_state,gate_strip,troops}.gd`, `game/input/input_controller.gd`, `game/view3d/{arena_view,crowd_view,gate_view}.gd`.

**Bottom line up front:** Your diagnosis of v4 is dead-on, and the *direction* (ranged threats, moving gates, escalating pace, real streak payoff) is right. **As specced, however, v5 has three structural math bugs that will silently break core requirements and make mid/late waves feel unfair or broken:**

1. **Raising `march_speed` to `160–280` while keeping `ENEMY_MAX_SPEED = 150` completely kills the "both teams use gates" rule** (and makes enemies visually moonwalk backwards on the scrolling road).
2. **At ≥ 151 allies, your formation is so wide (`half_w >= 3375`) that `squad_x` is mathematically locked inside the middle panel `[3333, 6666)`** — breaking your Frenzy streak trigger, making 2-bad-1-good strips an unavoidable tax, and making center gunner shells literally undodgeable.
3. **Gunners as specced (up to 24 firing every 150 ticks = ~10 shells/sec, each one-shotting ~12–16 allies) are an undodgeable carpet-bombing blender** whenever meatshields block bullets — and invisible fodder when lanes are clear.

Fix the math underneath first; otherwise you will spend two pi-worker waves polishing features that play badly on an actual phone.

---

## 1. What Will and Won't Be Fun — and Why

### What WILL be fun
- **Ranged pressure that forces lateral decisions between gates.** Giving the player a reason to move *between* gate strips is the single highest-leverage fix for v4's "hold still and watch" dead time.
- **Sliding gate boundaries (at sane amplitude).** Turning static arithmetic into a moving-window timing test keeps gates tense past wave 2.
- **Mechanical streak payoff (Frenzy).** Turning the cosmetic combo banner into a loud, tangible power spike creates a genuine risk/reward hook ("do I dive for the risky gate to keep my streak?").
- **Faster wave transitions (`WAVE_GAP` 50 → 30) and speed lines / tempo ramp.** Tightening downtime and coupling audio tempo + visual motion to pace immediately makes the game feel punchier.

### What WON'T be fun (and why)

1. **Escalating `march_speed` without accelerating strip cadence or enemy speed.**
   - **Cadence stays flat:** In `waves.gd`, strips still spawn at `t = 20 + si * 80`. Arrival time is `t + 54000 / march_speed`, so consecutive strips **still arrive exactly 80 ticks (1.33 s) apart** whether `march_speed` is 160 or 280! Faster `march_speed` alone just stretches strips further apart on the road (12.8 m → 22.4 m), making the track look *emptier* while reducing preview lead time.
   - **Enemy gates die completely:** In `gates.gd`, `on_strip_spawned` sets `gate = min(gate, sid)` for any enemy with `z <= strip.z`, and `_resolve_group` only triggers when `z <= strip.z` and `gate > sid`. An enemy spawning behind a strip (`70000 > 54000`) moves at `<= 150/tick` while the strip moves at `160–280/tick`. The gap grows every tick (`march_speed - enemy.speed >= 10`), so **zero enemies ever cross a single gate strip in any generated game** (this is already mostly broken in v4 at `GEN_MARCH_SPEED = 150`). That directly violates `AGENTS.md` ("Both teams use the gate mechanic").
   - **Moonwalking enemies:** When the road scrolls at `280` (16.8 m/s) and grunts advance at `145` (8.7 m/s), enemies visually slide *backwards* relative to the road at 8.1 m/s.

2. **Gunners as a 24-unit mortar swarm.**
   - **Undodgeable for real armies:** At `n = 100`, your army is `5,400` units wide (`half_w = 2,700`). At `n >= 216`, `cols = 18` (`MAX_COLS`), so your army is **`7,650` units wide** (`half_w = 3,825`) and `squad_x` is clamped to `[3825, 6175]` — only `2,350` units of total movement! The middle 53% of the track (`[2350, 7650]`) is permanently covered by your army no matter where your thumb is. Add `BLAST_R = 700` and **any shell in `[1650, 8350]` (67% of the track) is mathematically undodgeable.**
   - **Carpet-bombing spam:** 24 gunners × 1 shell / 150 ticks = **9.6 shells/sec** (~10 shells airborne simultaneously at 62-tick flight time). Each shell kills `~12–16` allies (`BLAST_R = 700` ≈ 3–4 cols × `BLAST_DEPTH = 1400` = 4 rows, `SHELL_DMG = 30` = instant kill). That is 100+ allies vaporized per second, not skill dodging.
   - **Feast-or-famine targeting:** Gunners have only `60` base HP and march inside `FIRE_RANGE` from `z = 45000` to `16000` (207 ticks = 3.45 s). If the lane is clear, front-rank auto-fire deletes them before they ever stop to fire. If a Brute/Giant/grunt blob is in front, `Fire.update` hits the closest `(z, id)` enemy — body-blocking 100% of your bullets while gunners sit untouched at `16000` and obliterate you.
   - **"Frenzy ignores shells" is a band-aid.** Making Frenzy an invincibility bubble against shells doesn't make dodging fun; it toggles gunners between "non-existent" and "unfair."

3. **Sliding gates with `amp = 2600` + deep formations.**
   - Static 3-panel boundaries are at `3333` and `6666`. At `amp = 2600`, one outer panel bloats to `5,933` units while the opposite outer panel collapses to **`733` units** (493 units after `PANEL_GAP = 120` on each side — 0.49 m wide!). That's narrower than two soldiers and smaller than its own `Label3D`.
   - Worse, at 400–1,000 allies, your army is `23–56` rows deep (`9,900–24,750` units). At `march_speed = 280`, a strip takes `35–88` ticks to sweep your army — up to **73% of a slide period (`120` ticks)**! Even if you nail the front-row timing, the moving boundary slices across your back rows into a bad panel anyway. That feels like getting cheated after doing the right thing.

4. **Mystery gates (`?`).**
   - Equal 25% odds of `×3`, `÷3`, `+(10+4w)`, `−(10+4w+army/4)` is **pure slot-machine RNG**, not skill.
   - If there's a visible good panel on the strip, rational play ALWAYS ignores `?` (dead feature). If `?` replaces the only good panel on a 2-bad-1-good strip, you are forced into a blind 50% wipe (`÷3` / `-army/4`) — directly contradicting `docs/game-design.md` ("Bad outcomes should be telegraphed... No hidden forced loss").
   - Cut blind `?` gates and replace them with a **skill-readable Flip-Gate** (see Section 4, Idea 2).

5. **Frenzy streak logic & infinite-chain bug.**
   - **Locked out by `squad_x` clamping:** At `n = 151`, `cols_for(151) = 16`, `half_w = 3375`, so `squad_x` is clamped to `[3375, 6625]` — **strictly inside the middle panel `[3333, 6666)`!** From 151 soldiers onward, judging streak by `panel_index(squad_x)` makes it **impossible** to get streak credit for left or right panels, and guarantees a streak reset whenever the middle panel is bad.
   - **Infinite Frenzy loop:** Strips arrive every `80` ticks. Frenzy lasts `360` ticks (4.5 strips!). Because the spec resets streak at trigger without pausing streak gain during Frenzy, 3 good gates during Frenzy immediately re-trigger Frenzy at tick 240 — creating **permanent Frenzy (and permanent shell immunity)** for the rest of the run.
   - **60% baseline uptime even if paused:** Streak 3 = 240 ticks (4 s) to earn 360 ticks (6 s) of Frenzy. That's too easy and too frequent; Frenzy becomes the default state instead of a climax.

---

## 2. Concrete Number Changes

| Parameter | v5 Proposed | Recommended | Why |
|---|---|---|---|
| `MARCH_START` / `RAMP` / `MAX` | `160` / `+12` / `280` | `140` / `+10` / `230` | Keeps preview readable on a phone (~3.9 s → 2.3 s from spawn; ~2.5 s → 1.5 s readable range) and stops visual smear. |
| Enemy speeds (`ENEMY_MAX_SPEED` & relative speed) | Grunts `130..150`, Bigs `100..130`, cap `150` | **`ENEMY_MAX_SPEED = 320`**. Set generated enemy speed = `march_speed + rel_speed`, where `rel_speed` is Grunt `30 + rng % 26` (`+30..55`), Brute `+20`, Giant `+15`, Boss `+10`, Gunner `+25`. | **Restores "both teams use gates"** (`enemy.speed > march_speed` always!) and fixes backwards moonwalking. `Fire.update` sweep `[z_before - 320, z_before + 1200]` still catches every enemy with zero misses (`BULLET_SPEED = 1200`). |
| Strip spawn cadence (`waves.gd`) | Fixed `80` ticks (`t = 20 + si * 80`) | **`max(52, 84 - 3 * w)`** ticks (84 → 52 ticks = 1.4 s → 0.87 s) and `strip_count = 3 + min(3, w / 2)` | Actually makes decision frequency escalate wave-over-wave instead of staying flat at 1.33 s! |
| `SQUAD_SPEED` / `SOLDIER_SPEED` | `140` / `200` | **`185` / `250`** | Crisp 1-finger mobile dodging (~0.54 s full-track cross vs 1.2 s). Without faster steering, faster hazards just feel sluggish and unfair. |
| Formation width (`MAX_COLS`, `SPACING`) | `MAX_COLS = 18`, `SPACING = 450` (`half_w = 3825`, width `7650`) | **`MAX_COLS = 14`**, **`SPACING = 400`** (`HALF_SPACING = 200`), or compact spacing `360` when `n > 150`. (`half_w = 2600`, max width **`5200`**) | Cuts max footprint from 76.5% to **52% of the track** (`squad_x` travel doubles from `2,350` to `4,800`!). You can actually maneuver a large army, dodge shells partially/cleanly, and steer into outer 3-panel gates. *(Note: keep `HIT_RADIUS = 300 > HALF_SPACING`.)* |
| Gunner group size, HP, & stand-off | Up to `24` gunners, HP `60`, size `1`, stand `16000` | **Cap `4` gunners** (`min(4, 1 + w / 3)`), **base HP `240`**, **size `2`** (`KIND_RADIUS = 300`), **`GUNNER_STAND_Z = 22000`**, **`GUNNER_DRIFT = 20`** | Turns gunners from an invisible-or-carpet-bomb swarm into readable, armored artillery squads that survive long enough to fire 1–2 volleys and stay visible behind melee clashes. |
| Gunner fire & shells | Interval `150`, `MAX_SHELLS = 40`, `SHELL_SPEED = 260`, `BLAST_R = 700`, `BLAST_DEPTH = 1400`, `SHELL_DMG = 30` | **Fire only when `g.z <= GUNNER_STAND_Z`**. Interval **`180`** (3.0 s), **`MAX_SHELLS = 8`**, **`SHELL_TELEGRAPH = 30` ticks** (0.5 s lock-on lane before launch) + **`SHELL_SPEED = 220`** (~1.67 s from `22000` = **2.17 s total telegraph** or `SHELL_SPEED = 300` for 1.22 s flight + 0.5 s lock-on = 1.72 s), **`BLAST_R = 480`**, **`BLAST_DEPTH = 900`**, **`SHELL_DMG = 30`** | At most 1–4 shells active instead of 10+; narrower blast kills 4–6 troops on a direct hit instead of 16; lock-on telegraph gives phone thumbs real reaction time. |
| Sliding gates | `amp = min(2600, 900 + 200*(w-3))`, `period = 200 - min(80, 8*(w-3))`, keeps sliding during sweep | **`amp = min(1300, 600 + 100*(w-3))`**, **`period = max(130, 200 - 8*(w-3))`**, **freeze `offset` once `strip.ally_crossed == true`** | Narrowest outer panel stays `>= 2,033` units (4+ columns, readable label). Freezing on first ally contact stops back-row betrayal on deep armies. |
| 2-bad-1-good strips | Wave 3+, 1-in-3 chance, unrestricted bad ops | Wave 4+, 1-in-3 chance; **never pair two `div` panels** (at least one bad panel must be `sub`), and place the good panel on an edge OR cap `sub` when wide | Avoids guaranteed double-division wipes on wide armies while keeping bad-panel routing brutal. |
| Mystery gate (`?`) | Wave 2+, 25% each `×3 / ÷3 / + / −` | **Remove blind `?` completely**; replace with **Flip-Gate** (Idea 2) | Eliminates unfun slot-machine wipes. |
| FRENZY trigger, duration & buff | Streak `3` via `panel_index(squad_x)`, duration `360` ticks (6 s), halves fire interval, ignores shells | **Streak `4`** judged by **plurality of front-row ally crossers** (ties broken by `squad_x`); **pause streak while `frenzy_ticks > 0`**; duration **`240` ticks (4 s)**; buff = **bullet damage +50% (integer `dmg * 3 / 2`) + `SQUAD_SPEED` +35% (`250`) + fire interval × 3/4 (not 1/2)**; **do NOT ignore shells** | Fixes the 151-soldier `squad_x` lock bug, kills infinite Frenzy chaining, keeps uptime around ~30–35% for skilled play, avoids doubling bullet count/perf load, and makes Frenzy let you *out-maneuver* shells instead of deleting them. |

---

## 3. Risks

### A. Fairness on a Phone (540×960 portrait, one finger)
- **Thumb occlusion over the blast zone:** In `input_controller.gd`, touch maps `x` directly across the screen while the player's thumb rests on the lower third — right on top of `z = 0..-1400` where shells burst. If the shell telegraph only highlights the impact spot near the squad, the player's own thumb hides it. **Mitigation:** draw a full-length ground hazard corridor from the gunner down to `z = 0` plus a bright pulsing chevron bar at `z = +3000` (above the squad and thumb).
- **Reaction + travel budget:** Human mobile reaction + thumb drag initiation is ~250–350 ms (`15–21` ticks). With `SHELL_SPEED = 260` from `16000` (61 ticks total), only ~40 ticks remain — and at `SQUAD_SPEED = 140` with a 5,400+ wide army, clean dodging is impossible. Raising `SQUAD_SPEED` to `185`, narrowing `MAX_COLS` to `14`, and adding a `30`-tick pre-launch lock-on telegraph fixes this cleanly.
- **Unavoidable split-losses on 2-bad-1-good strips:** If the good panel is centered and flanked by `÷3` and `÷2`, an army wider than `3,333` units (`n >= 45` at current spacing) takes unavoidable cuts on both flanks. Guarding 2-bad strips (max one `div`, smaller max formation width) keeps losses fair and understandable.
- **Blind `?` gates:** Getting `÷3` on a coin flip in a 3-minute mobile run feels terrible and drives instant quits.

### B. Readability at High Speed
- **Red-on-red visual soup:** Enemies (`#ff3b3b`), bad gates (`#ef4444`), enemy badges (`#ff3b3b`), heavy bullets (`#ff7043`), orange Frenzy tint, and red shell lanes all collide in the warm red/orange spectrum on a 540px-wide screen. **Mitigation:** make gunner shell corridors **high-contrast yellow/black hazard stripes or bright magenta/cyan laser lines**, and cap simultaneous live shells at `<= 8` (not `40`).
- **Squished sliding gate labels:** At `amp = 2600`, an outer panel shrinks to `0.49 m` wide while `GATE_FONT_SIZE = 120` stays full size — text bleeds across neighboring panels. Clamping `amp <= 1300` keeps panels `>= 1.8 m` wide visually.
- **Road scroll teleport bug (`arena_view.gd:161`):**
  ```gdscript
  func _tick_scroll() -> float:
      return float(_world.state.tick) * float(_world.state.march_speed) / 1000.0
  ```
  Stepping `state.march_speed` up at wave transitions (`160 → 172 → 184...`) will **instantly teleport the ground texture and scenery forward by tens of meters in a single frame** (e.g., `+36 m` at tick 3000)! Fix by tracking cumulative integer `scroll_z += march_speed` per tick (not `tick * march_speed`).
- **FOV kick saturation & lane distortion:** `ArenaView` already adds up to `+3.0°` FOV for army size plus `+3.2°` punch on `mul`/pickups, clamped at `FOV_MAX = 60.0` (from `CAMERA_FOV = 55.0`). Adding another `march_speed` FOV kick will either hit the `60°` ceiling immediately or, if you raise `FOV_MAX`, warp lane perspective so players misjudge gate alignment at high speed. Prefer subtle peripheral speed lines + audio tempo over extra FOV distortion.

### C. Performance with 1,000 Soldiers (Single-Threaded Web Export)
- **Frenzy bullet explosion in `fire.gd`:** `FIRE_ROWS (4) * MAX_COLS (18) = 72` shooters. Halving `WEAPON_INTERVAL` during Frenzy pushes **Rapid** (`interval 8`) to `9.0` bullets/tick (`~338` live bullets) and **Spread** (`interval 20`, 3 bullets/shot) to `10.8` bullets/tick (**`~405` live bullets**)! In single-threaded WASM, 405 bullets scanning enemy x-buckets + 10+ `Dictionary` event allocations/tick + `CrowdView._spawn_muzzles` scanning all 1,000 allies every frame (`crowd_view.gd:480`) will tank mobile frame rates right at peak combat. Using **+50% bullet damage** instead of halving fire interval gives the same DPS spike at **zero extra bullet cost**.
- **Shell kills thrash `CrowdView`'s static-transform cache (`crowd_view.gd:581`):** `CrowdView._write_allies` skips per-soldier `cos/sin/hash` recomputation only when `_prev_ally_ids[i] == id`. Because gunner shells kill **front-row allies (`z >= -1400`, indices `0..71`)**, `t.compact(keep)` shifts *every* surviving index `0..999` down — invalidating all ~990 cache entries on every shell impact tick! At 10 shells/sec, that's a full 1,000-soldier trig rebuild every 6 frames. Capping gunners to 4 (`<= 1.3` shells/sec) drastically reduces this, and `CrowdView` should cache static fields or limit shell frequency.
- **Sliding panel mesh churn (`gate_view.gd:404`):** `_update_strip_visual` currently mutates `BoxMesh.size` every frame. With sliding panels changing width dynamically, mutating `BoxMesh.size` forces WebGL vertex-buffer re-uploads every frame; animate width via `panel.scale.x` and `panel.position.x` instead.
- **Deep army + sliding gates compacting every tick:** At 1,000 allies (56 rows), a strip sweeping across the army runs `Gates._apply_panels` for 40+ consecutive ticks. If bad panels kill soldiers on every sweep tick, `t.compact(keep)` + `clear_foes` + `remap` runs on 1,000 entries every single tick. Keeping `MAX_COLS = 14` with tighter `SPACING` slightly increases row count, so make sure `Gates` only allocates `remap` when `not removed_idx.is_empty()` (it already does — good; keep it that way).

### D. Determinism
1. **Fixture hash breakage from Streak / Frenzy (CRITICAL):** The plan promises *"Fixtures keep their behaviour and hashes: every new rule is either generated-only or opt-in per fixture event, and new canonical keys appear only when non-default."* **Bug:** If `streak` increments on every ally gate crossing, any existing fixture where allies cross 1+ good gates will suddenly serialize `"streak": 1`, breaking its canonical hash — and crossing 3 good gates will trigger Frenzy and change combat! **Fix:** Enable `streak`/Frenzy only on generated games or when the fixture opts in (e.g., `"blitz": true` or `"frenzy": true`).
2. **Missing `spawn_tick` on `GateStrip` & negative division in `offset(age)`:** Computing `offset(age)` requires `age = state.tick - strip.spawn_tick`. `spawn_tick` (and `slide` / `locked_offset`) MUST live on `GateStrip` and serialize in `canonical()` whenever `slide` is present. Write the triangle wave strictly with non-negative integer math (`p = age % period; half = period / 2; q = period / 4` — never divide a negative dividend).
3. **Exact `BattleWorld.step()` placement & `remove_dead()` discipline for shells:** The plan omits where shells fire, move, and burst in the 12-step tick order. Put `Shells.update(state)` right after `Fire.update(state)` (step 9b) and **BEFORE `state.remove_dead()` (step 10)**, dealing damage by subtracting `SHELL_DMG` from `allies.hp[i]` (never calling `compact()` inside shell code!). That guarantees `kill` events, `ally_losses`, `clear_foes`, and `defeat` stay 100% unified through step 10.
4. **Gunner fire order & `next_id` coupling:** When `MAX_SHELLS` is nearly full and multiple gunners are due on the same tick, iterate `state.groups` in `id` order and soldiers in `id` (index) order. Note that allocating shell IDs from `state.new_id()` shifts subsequent soldier/bullet IDs (and thus `(tick + id * 7)` fire phases), which is deterministic as long as shell spawns are strictly ordered — document this in `docs/contracts/battle.md`.
5. **Gunner stand-off overshoot:** Clamp gunner march with `g.z = maxi(g.z - g.speed, GUNNER_STAND_Z)` so gunners land cleanly at `GUNNER_STAND_Z` regardless of starting z/speed, and clamp `g.x` after `GUNNER_DRIFT` using the same formation half-width clamp.
6. **View determinism for screenshot regression:** All new view effects (shell lanes, speed lines, Frenzy tint, road scroll) must derive purely from `state.tick` and cumulative integer `scroll_z`, never `delta` or wall-clock time.

---

## 4. Three Original Ideas to Make It Way More Fun

All three respect one-finger portrait play, deterministic integer sim, both teams using gates, and no shooting gates.

### Idea 1: Enemy Lateral Pursuit & Gate-Sabotage ("Baiting")
**Why it's fun:** Right now enemies march in rigid vertical rails, so whether they hit a `×2` or `÷2` gate is pure spawn RNG. Making incoming enemy squads partially track `squad_x` turns every gate strip into a **two-sided mind game**: feint left to drag a 60-grunt horde into `÷3`, then whip right at the last second to grab `+18` for yourself. Conversely, camping greedily on `×2` too early drags the enemy straight into `×2` as well! *(This was actually a proposed twist in `docs/game-design.md` that never got built.)*

**Exact sim rules:**
- Constants in `BattleRules`:
  - `TRACK_START_Z := 56000` (start tracking just ahead of strip spawn)
  - `TRACK_STOP_Z := 4000` (commit straight into final melee approach)
  - `KIND_TRACK_SPEED: Array[int] = [38, 22, 12, 0, 20]` (grunt, brute, giant, boss, gunner)
- In `Formation.march_groups(state)` (step 4), for each unengaged group `g` (only in generated games or when fixture opts in with `"pursuit": true`):
  - If `g.z <= TRACK_START_Z and g.z > TRACK_STOP_Z` (or for gunners at `GUNNER_STAND_Z`):
    - `var ts: int = BattleRules.KIND_TRACK_SPEED[g.kind]`
    - `var dx: int = clampi(state.squad_x - g.x, -ts, ts)`
    - `g.x += dx` (then apply the existing `g_half` clamp).
- **Sabotage Streak Reward** in `Gates._apply_panels`:
  - Add `sabotage_credited: bool = false` to `GateStrip` (omitted from `canonical()` when false).
  - When `enemy == true`, `panel.op in ["sub", "div"]`, `not strip.sabotage_credited`, and `removed_ids.size() * 4 >= before` (enemy group lost ≥ 25% of its soldiers to a bad gate):
    - Set `strip.sabotage_credited = true`.
    - Increment `state.streak += 1` (if `state.frenzy_ticks == 0`, triggering Frenzy if it hits the threshold).
    - Emit `gate_sabotage` `{"strip": strip.id, "group": group_id, "removed": removed_ids.size()}`.
- **View:** Brief gold/red "BAITED! −24" callout + crisp crunch SFX when an enemy group gets shredded by a bad gate.

### Idea 2: Telegraphed Flip-Gates (`×3 ↔ ÷2`) — Replaces Blind Mystery `?`
**Why it's fun:** Replaces zero-skill `?` gambling with pure timing adrenaline. A Flip-Gate visibly alternates between a huge reward and a nasty punishment on a fixed beat, with a draining timer bar on the panel frame. You read the rhythm from down the road, dive toward a red `÷2` panel knowing it will snap to blue-gold `×3` 0.3 seconds before impact — or bait enemies into hitting it during its `÷2` window right before it flips for you!

**Exact sim rules:**
- Extend `GatePanel` with `alt_op: String = ""`, `alt_n: int = 0`, `flip_period: int = 0` (serialized in `canonical()` only when `flip_period > 0`).
- Add `spawn_tick: int = 0` and `ally_flip_phase: int = -1` to `GateStrip` (serialized only when any panel has `flip_period > 0` or `slide` is set).
- Helper `GatePanel.active_pair(phase: int) -> Array`: if `flip_period <= 0` or `phase == 0`, return `[op, n]`, else `[alt_op, alt_n]`.
- Helper `GateStrip.current_phase(tick: int, period: int) -> int`:
  - `var age: int = maxi(0, tick - spawn_tick)`
  - `return (age / period) % 2` (strictly non-negative integer division).
- In `Gates._resolve_allies`: on the first ally crossing (`not strip.ally_crossed`), lock `strip.ally_flip_phase = strip.current_phase(state.tick, p.flip_period)` per strip (or store `ally_cross_tick: int = state.tick` once on first crossing so every flipping panel on that strip evaluates at `ally_cross_tick` — even cleaner, just one `int`!). That guarantees a deep army's back rows get the exact op the player timed with their front row.
- Enemies evaluate `current_phase(state.tick, p.flip_period)` live on their crossing tick.
- Generation (from wave 2, at most 1 strip per wave, 1 panel on that strip): replace one panel with a Flip-Gate: `flip_period = max(60, 100 - 4 * w)`, `op = "mul", n = 3` (or `add, 12 + 4 * w` on waves 2–3), `alt_op = "div", alt_n = 2`, starting phase randomized by offsetting `spawn_tick` by `0` or `-flip_period` via `rng % 2`.

### Idea 3: Golden "Crack" Gates (First-Team-Takes-It Race)
**Why it's fun:** A high-value golden panel (e.g., `★×3` or `★+25`) can only be claimed by **one team** — whichever team touches it first gets the bonus and **shatters** the panel for the other team! Because enemies march ahead of you, seeing an enemy squad heading straight for a golden `×3` panel creates an instant, frantic micro-objective: **snap under them to wipe them out with gunfire 0.2 s before they reach the gate — or bait them sideways — so they don't steal your `×3`!** No extra buttons, zero explanation needed once you see an enemy shatter one once.

**Exact sim rules:**
- Extend `GatePanel` with `single_team: bool = false` and `claimed_team: int = -1` (`-1` unclaimed, `0` ally, `1` enemy; omitted from `canonical()` when `single_team == false`).
- In `Gates._apply_panels`, for panel `p`:
  - If `panel.single_team`:
    - If `panel.claimed_team == -1`: set `panel.claimed_team = team` and emit `gate_claim` `{"strip": strip.id, "panel": p, "team": team}`.
    - Else if `panel.claimed_team != team`: **skip panel math completely** (`added = 0`, `removed = []`, still increment `seen[p]` and emit `gate` with `added: 0` or skip gate effect; the panel is shattered for the other team).
    - *(Note: all rows of the claiming team still receive the panel's full sweep on subsequent ticks because `claimed_team == team`.)*
- Generation (from wave 2, 1-in-2 waves on one strip): mark the strip's strongest good panel (`mul` or largest `add`) as `single_team = true` and boost its value (`mul 3` from wave 3+, or `add` × 3/2).
- **View:** Gold metallic frame + crown/star icon while unclaimed; when enemies claim it first, glass-shatter burst + panel turns dark cracked gray with `×` so the player immediately understands "they stole it!"

---

## 5. Top 5 Priorities in Order

1. **Fix the fundamental speed & formation math FIRST (`rules.gd`, `waves.gd`, `formation.gd`, `arena_view.gd`).**
   - Make enemy speeds `march_speed + rel_speed` and raise `ENEMY_MAX_SPEED = 320` so **both teams actually cross gates again** and enemies stop moonwalking.
   - Tighten strip cadence per wave (`84 → 52` ticks), raise `SQUAD_SPEED` to `185` (`SOLDIER_SPEED` to `250`), shrink max formation width (`MAX_COLS = 14`, `SPACING = 400`), and replace `tick * march_speed` in `arena_view.gd` with cumulative `scroll_z`.
   - *Why #1:* Every other v5 feature sits on top of movement speed, formation width, and gate crossings. Building anything else first means rebalancing everything twice.

2. **Ship redesigned Gunners (1–4 armored artillery units, lock-on telegraph, narrower blasts).**
   - Cap at `4` high-HP (`240`), size-2 gunners parked at `GUNNER_STAND_Z = 22000`; `MAX_SHELLS = 8`; 30-tick pre-launch hazard corridor; `BLAST_R = 480`; resolve damage cleanly via step 9b → `remove_dead()`.
   - *Why #2:* Biggest gameplay upgrade over v4 — creates genuine minute-to-minute movement & target prioritization without becoming an undodgeable 10-shell/sec wall.

3. **Ship fixed FRENZY + Enemy Pursuit/Baiting (Idea 1).**
   - Fix the streak bug (plurality of front-row crossers, disabled on un-opted fixtures to preserve hashes), pause streak during Frenzy (kills infinite loop), trigger at streak `4` for `240` ticks with `+50%` bullet damage + `+35%` squad speed (no bullet-count doubling, no shell immunity).
   - Add enemy lateral pursuit (`KIND_TRACK_SPEED`) and `+1` streak credit on enemy gate sabotage.
   - *Why #3:* Together, these turn the entire middle of every wave into active play (herding enemies into red gates to charge Frenzy) while protecting 1,000-soldier WebGL perf.

4. **Ship Sliding Gates (clamped `amp <= 1300`, freeze on front-row contact) + Flip-Gates (Idea 2, replacing blind `?`).**
   - Clamp slide amplitude so outer panels stay `>= 2,033` units and labels stay legible; animate width via `scale.x` (not `BoxMesh.size`); freeze slide & flip phase on `ally_crossed`.
   - Replace blind `?` with telegraphed `×3 ↔ ÷2` Flip-Gates; guard 2-bad-1-good strips against double `div`.
   - *Why #4:* Makes gate reading genuinely thrilling and skill-based without RNG salt or back-row betrayal.

5. **Add Golden "Crack" Gates (Idea 3) + Run the 6-seed ladder & mobile perf soak.**
   - Add `single_team` first-claim golden gates to reward aggressive focus-fire + baiting.
   - Verify all 6 seeds against the ladder (`idle` dies wave ≤ 2, `random` ≤ 3, `scripted` 6–10) AND profile a 1,000-ally + Frenzy + 4-gunner stress fixture in single-threaded web export (checking `fire.gd`, `crowd_view.gd`'s `_prev_ally_ids` cache thrash, and portrait readability at 540×960).
