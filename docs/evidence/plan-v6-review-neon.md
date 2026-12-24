# Second-Opinion Review: Battle v6 "Crossroads" (ADR-0022)

**Reviewer:** Gemini Neon (read-only design & sim review; no code edited, no git run)
**Reviewed:** `docs/adr/0022-crossroads-clash-forks.md`, `game/simulation/battle/{rules,melee,formation,waves,fire,gates,battle_world,battle_state}.gd`

**Verdict:** Pooled clash attrition, road-stop, horde merging, and in-world forks are the **exact right direction** for v6. Below are the exact starting constants, the 6 concrete merge/sim traps hiding in the current codebase, why `RICH` dominates the proposed fork routes (and how to fix all 5), idle/determinism loopholes, and a few high-leverage one-finger additions.

---

## 1. Pooled Clash Attrition: Verdict & Starting Constants

**Yes — pooled clash attrition is the right fix.** Right now `14` melee pairs + `42` shooters cap effective army size at `56`, so `400 vs 200` fights identically to `56 vs 56`. Per-soldier pooled damage restores Lanchester square-law scaling (bigger armies win fast with proportional losses) in O(N) integer math while preserving visible melee and gunfire on top.

### Starting constants (centi-hp per soldier per tick, 60 ticks/s)
- **`CLASH_ALLY := 15`** (`0.15` hp/ally/tick; **`22`** in FRENZY via `15 * 3 / 2`)
- **`KIND_CLASH := [10, 45, 140, 400, 0]`** (`grunt`, `brute`, `giant`, `boss`, `gunner`)

### Why these exact numbers work (with `ALLY_HP = 30`, `H_e(w) = 30 * (100 + 15 * max(w - 1, 0)) / 100`)
Let `alpha = CLASH_ALLY / (100 * H_e)` and `beta = KIND_CLASH[GRUNT] / (100 * 30) = 0.00333 / tick`:
- **3:1 stomp (`300` allies vs `100` grunts)** — Lanchester wipe time `T ≈ atanh(1/3 * sqrt(beta/alpha)) / sqrt(alpha*beta)` (faster with ~`0.3–0.5` kills/tick from front-row fire/melee):
  - **Wave 1 (`H_e = 30`):** `alpha = 0.0050` → **~55 ticks (0.9 s)**, ~10 allies lost.
  - **Wave 5 (`w = 4, H_e = 43`):** `alpha = 0.00349` → **~100 ticks (1.7 s)**, ~16 allies lost.
  - **Wave 9 (`w = 8, H_e = 61`):** `alpha = 0.00246` → **~105 ticks (1.8 s)**, ~25 allies lost.
- **Even fight (`200` vs `200` grunts):**
  - **Wave 1 (`H_e = 30`):** `alpha / beta = 1.5` → allies win in **~240 ticks (4.0 s)** with ~115 survivors.
  - **Wave 5 (`H_e = 43`):** `alpha ≈ beta` → gunfire breaks symmetry; allies win in **~320–350 ticks (5.3–5.8 s)**.
  - **Wave 9 (`H_e = 61`):** `beta / alpha = 1.35`; gunfire keeps it razor-close (**~300–350 ticks, 5–6 s**), and triggering **FRENZY** (`CLASH_ALLY = 22` → `alpha = 0.00361 > beta`) visibly flips a losing clash into a win.
- **Why `CLASH_ALLY > KIND_CLASH[GRUNT]` (15 vs 10) is mandatory:** If `c_a == c_e`, wave-9 HP scaling (`H_e / H_a = 2.03`) makes enemies kill allies **2× faster**, so even `280 vs 200` loses at wave 9. The `1.5:1` ratio keeps wave 1 snappy and wave 9 winnable at ~1.15× army advantage.
- **Boss / Giant note:** With `CLASH_ALLY = 15`, 300 allies deal `45 hp/tick` (+15 fire/melee), killing a wave-9 Boss (`6,600 HP`) in `~1.8 s` and 1,000 allies melt it in `0.8 s`. If Boss clashes feel too brief at high army counts, cap effective ally clash contributors against `BOSS` (or halve clash damage dealt to `kind == BOSS` soldiers) so Bosses stay memorable without ever dragging past ~5 s.
- **Critical implementation detail:** Compute BOTH teams' pool additions from living (`hp > 0`) soldiers **before** applying either pool's damage (simultaneous attrition, no ally-first bias), skip `hp[i] <= 0` when draining pools so Clash doesn't waste damage on Melee/Fire corpses, and **reset `clash_pool = [0, 0]`** whenever `not state.clashing()`.

---

## 2. Merge Edge Cases (Code-Verified Traps)

1. **Formation explosion when big kinds merge with grunts (`formation.gd:89, 94`):**
   - ADR-0022 says *"the merged group takes the larger formation size."* **Bug trap:** if 1 Boss (`KIND_SIZE = 4`) merges with 100 grunts (`cols = 13`), `g_half = 12 * 225 * 4 = 10,800` → **21,600 wide (2.16× the entire 10,000 track!)**, pushing half the grunts into the grass outside the fences! Even 1 Brute (`size 2`) + 100 grunts (`10,800` wide) spills off the track.
   - **Fix:** Decouple formation spacing from `max_kind`. Compute `eff_size` as the largest `s` in `1..max_size` where `2 * (cols_for(n) - 1) * HALF_SPACING * s <= TRACK_W - 800` (so a lone Boss stays `size 4`, 4 Giants stay `size 3`, and a 100-grunt + Boss mixed swarm packs cleanly inside the road at `size 1`).
2. **Bullet hitbox bug for mixed kinds (`fire.gd:65, 290, 355`):**
   - `_group_data` and `_hit_ctx` widen bounding boxes and x-buckets using `BattleRules.KIND_RADIUS[g.kind]` (assuming every soldier in `g` shares `g.kind`). If a Giant (`r = 600`) or Boss (`r = 900`) merges into a Grunt group (`g.kind = 0`), bullets `301..900` units off-center will skip the group box and miss the Giant/Boss!
   - **Fix:** Promote `dst.kind = maxi(dst.kind, src.kind)` (monotonic for melee kinds `0..3`; gunners never merge) OR store `max_radius` on `EnemyGroup` for `Fire` while keeping `eff_size` bounded as above.
3. **Boss Bar, Boss sky mood, and BOUNTY trigger break on merged groups (`hud.gd`, `arena_view.gd`, `battle_state.gd`):**
   - `hud.gd` (`_update_boss_bar`) and `arena_view.gd` (`_boss_alive`) currently check `group.kind == BattleRules.BOSS`. If `dst.kind` stays `GRUNT`, the Boss Bar vanishes when a Boss merges; if `dst.kind` becomes `BOSS`, `_update_boss_bar` counts every merged grunt as `3000+` max HP (`BOSS 9000 / 303000`)!
   - **Fix:** Scan **per-soldier** `soldiers.kind[i] == BattleRules.BOSS` in `_update_boss_bar`, `_boss_alive`, `crowd_view.gd` health bars, and BOUNTY kill rewards (`remove_dead()`).
4. **Picking "earliest engaged" ≠ lowest `group.id` (`formation.gd:39-63`):**
   - A fast Grunt group (id `15`, speed `280`) often engages *before* a slow Giant/Boss spawned earlier (id `12`, speed `160`). Merging into lowest `id` would replace the active engaged group id mid-clash.
   - **Fix:** Add `engaged_tick: int = -1` on `EnemyGroup` (or keep the already-engaged group as `primary`, breaking same-tick multi-engage ties by lowest `id`). Never erase from `state.groups` inside `for g in state.groups:`: do a march pass, then a merge pass (appending `src.soldiers` to `dst.soldiers` so existing front-row melee pairs don't pop or re-index).
5. **Wave bookkeeping & events (`waves.gd:114-122`):**
   - On merge, emit **only** `merge {into: dst.id, from: src.id, count: src.soldiers.size()}` — do **not** emit `group_destroyed` for `src`. Ensure `dst.id` is in `state.wave_group_ids` and remove `src.id` from `state.wave_group_ids` so `check_clear` stays exact.
6. **Gates during a stopped clash (`gates.gd:138`):**
   - If a strip happens to sit at `z = 1200` when a mixed horde merges behind it, `Gates._apply_panels` uses `group.kind` for `kind_hp` and `KIND_GROUP_CAP` (a grunt crossing `×2` in a Boss-tagged group would clone a 3,000 HP Boss!).
   - **Fix:** Skip `Gates.update` (and `Pickups.update`) entirely while `state.clashing()` is true — the road is stopped anyway.

---

## 3. Fork Routes: Balance Critique & Better Designs

**Blunt verdict: As proposed, `RICH` is overwhelmingly dominant, `SAFE` is a starvation trap, `AMBUSH` is strictly worse than `RICH`, and `ARMORY` is weaker than a normal wave.**

- **`RICH` (S-tier, always pick):** `+2` extra strips + 1 Golden strip easily 2×–4× your army AND gives +2 FRENZY streak for only `+25%` grunts (cheap under square-law Clash). Every good player and bot will pick `RICH` on sight.
- **`SAFE` (noob trap):** `-1` strip starves your army while wave HP (`+15%/w`) and quadratic budget (`3w²`) keep climbing. Taking SAFE on wave 3 makes wave 4 harder, creating a death spiral.
- **`AMBUSH` (dominated by `RICH`):** Paying `150%` budget + an extra gunner group just to start at `streak = 3` (literally 1 strip before FRENZY) is awful next to `RICH`, which gives +2 strips of permanent troops AND +2 streak for `125%` budget and no extra gunners.
- **`ARMORY` (downgrade):** Normal blitz waves *already* spawn a weapon pickup at `t = 60` (`waves.gd:215`). Paying `2×` brutes just to get `heavy`/`spread` slightly earlier (and losing `rapid`!) is a bad trade.
- **`BOUNTY` (great idea, scaling caveat):** A flat `BOUNTY_ALLIES` (e.g., `+25`) is broken-OP on wave 1 (`5 → 30`) and irrelevant on wave 8 (`400 → 425`). Scale it with army size.

### Suggested Rebalanced 5 Routes (each answers a distinct tactical need)

| Route | Tradeoff (Risk) | Payout (Reward) | When to pick it |
|---|---|---|---|
| **RALLY** *(replaces SAFE)* | No `mul`, no golden, no flip (low ceiling) | `65%` enemies, no gunners, **all strips have safe `+add` panels (no `div`)** | Army just got shredded (`< 35`) and needs guaranteed recovery without wipe risk |
| **RICH** | `125%` enemies, **all strips are 3-panel sliding/flip** | **`+1` strip** (not +2) + 1 Golden strip | Confident in dodging/timing; wants steady snowball |
| **ARMORY** | `2×` brutes (`75%` grunts) | Early `spread`/`heavy` pickup with **`2×` duration (`1800` ticks — carries into next wave!)** | Prepping to shred next wave's Boss/BOUNTY or when rifle-locked |
| **AMBUSH** | `145%` enemies + extra gunner group | **Starts IN FRENZY (`360` ticks, 1.5× duration)** + 1 Golden strip late in wave | Large army ready to brawl for a massive kill/troop spike |
| **BOUNTY** | Early Boss leads the wave (`70%` grunts) | Killing the Boss grants **`+maxi(25, allies / 3)` allies + instant FRENZY** | High-DPS squad (especially right after ARMORY!) |

That creates real multi-wave strategy (**ARMORY → carry weapon → BOUNTY → burst allies → AMBUSH**, or **bad `÷3` hit → RALLY → RICH**).

---

## 4. Idle-Play Loopholes & Determinism Risks

### Idle & Pacing Loopholes
1. **`Waves.check_clear` infinite-wave-skip bug:** While a fork strip is marching toward the player, `state.pending` and `state.wave_group_ids` are empty. `Waves.check_clear` MUST return early while `state.fork != null`, or wave 1 skips straight to wave 999 in 30 ticks!
2. **Dead-road pacing trap (8–11 s of nothing per wave):** If a fork spawns at `STRIP_SPAWN_Z = 54000`, waiting for it takes `337` ticks (**5.6 s** of empty road), then enemies take another `2–3 s` to reach gun range. **Fix:** Spawn forks closer (`FORK_SPAWN_Z = 30000`, ~2–3 s to read and steer) and spawn the chosen wave's first strip immediately (`t = 0`, or closer at `z = 42000`).
3. **Idle fork selection & zero-count guard:** Always shuffle route order across fork panels via `state.rng` so idle (`x = 5000`) doesn't deterministically hit `RALLY`/`RICH` every wave. Guard all scaled budgets with `maxi(1, ...)` so `60%` routes can never spawn `0`-count groups.
4. **Keep Gunners & timers active during Clash:** While `state.clashing()` pauses the road, strips, pickups, and `wave_tick`, **keep `Shells.update`, `weapon_ticks`, and `frenzy_ticks` ticking** — otherwise an idle player gets free immunity from gunners during clashes and infinite weapon uptime.

### Determinism Risks
1. **Clash pool order & cleanup:** Compute both pools from pre-damage living counts, apply front-first skipping `hp <= 0`, use non-negative integer `/ 100` and `% 100`, and zero `clash_pool` on clash end.
2. **Fork judging & isolation:** Judge the fork strip using the same plurality-of-first-tick-crossers rule as `_judge_panel` (tie → `squad_x`, then lowest index). Keep forks completely separate from `state.strips` so they never emit `gate`, never touch `streak`/FRENZY, and never interact with enemies.
3. **Canonical state completeness:** Serialize `clash_pool` (when non-zero), `fork` (id, z, routes), `route` (when set), and `engaged_tick` (on engaged blitz groups) so mid-wave snapshots/replays hash identically.
4. **Road-stop scroll determinism in views:** Don't compute `_scroll_units += elapsed * road_speed()` over multi-tick batches (`advance_ticks(50)` across a clash boundary would smear the jump). Either track an integer `state.scroll_z += road_speed()` per tick or ensure the harness steps views per tick.

---

## 5. Fun Ideas That Fit One-Finger Play

1. **"CENTER BREAK" micro-game during stopped Clashes:** While the road is stopped, if no gunners are firing, the player's finger has nothing to do. Give a **`+25%` Clash damage bonus** whenever `absi(state.squad_x - primary.x) <= 800` (with a crisp gold spark arc at the front line). Because newly merged flank groups shift `primary.x` and gunners force you to sidestep shells, you now actively play *inside* every clash: sidestep a shell for 0.7 s, snap back onto center to break the horde!
2. **"BREAKTHROUGH!" Surge on merged Clash wins:** Winning a clash against a merged horde (2+ groups or ≥ 40 enemies) emits `clash_win` and triggers a 1 s speed-burst + dust kick; winning with `< 25%` ally losses awards `+1` FRENZY streak.
3. **Biome-tinted fork lanes:** Behind each fork sign, tint that lane's road strip with the route's biome color (meadow green / desert gold / steel blue / storm red / royal purple) + bold icon (`🛡`, `★`, `⚙`, `⚡`, `👑`) so choices read in 0.3 s on a 540×960 phone with zero text clutter.

---

## Top 5 Priorities (in Order)

1. **Implement Clash + Road-Stop with exact constants & simultaneous math:** `CLASH_ALLY = 15` (`22` in FRENZY), `KIND_CLASH = [10, 45, 140, 400, 0]`, simultaneous pool compute before damage, `clash_pool` reset on clash end, pause `Waves` (`wave_tick`), `Gates`, and `Pickups` during `clashing()`, keep `Shells` / timers running.
2. **Implement Safe Horde Merge (fixing the 3 mixed-kind traps):** Two-pass march→merge using `engaged_tick` for primary selection, clamp merged `eff_size` inside track width (never push grunts into grass!), widen `fire.gd` buckets by `max_kind` radius, and switch Boss Bar / `_boss_alive` / BOUNTY reward to per-soldier `soldiers.kind[i] == BOSS`.
3. **Implement Forks with fast spawn & reworked non-dominated routes:** Spawn at `FORK_SPAWN_Z = 30000` (avoiding 8 s dead-road gaps), guard `Waves.check_clear` while `fork != null`, keep forks isolated from `streak`, and use the rebalanced 5 routes (`RALLY`, nerfed `RICH`, 2×-duration `ARMORY`, instant-FRENZY `AMBUSH`, scaling `BOUNTY`).
4. **Add "CENTER BREAK" (+25% aligned clash push) + Clash Tug-of-War HUD bar:** Keeps one-finger play active *during* road-stopped clashes and makes Clash attrition immediately readable.
5. **Run the 6-seed ladder & tune wave 8–10 ramp:** Verify max engagement `< 600` ticks, p90 `< 300` ticks, wave 9 survivable by `scripted`, `idle` still dying ≤ wave 2, and check fork route pick distribution (no single route picked > 45% of the time when offered).
