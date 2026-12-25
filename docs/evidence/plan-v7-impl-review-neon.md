# Battle v7 ("Feel", ADR-0023) — Implementation Review

**Reviewer:** Antigravity (Neon, independent read-only review)
**Scope:** `game/simulation/battle/{troops.gd, formation.gd, fire.gd, battle_state.gd, clash.gd, waves.gd, gates.gd, pickups.gd, shells.gd, melee.gd, rules.gd}` and `harness/policies/battle.py` (commits `77ac84d..9705924`).

---

## Findings (Severity Ranked)

### 1. [HIGH] Dead bombers and bomber-killed allies still cross gates (resurrecting via `mul`/`add`) and collect pickups on the blast tick

- **Where:** `game/simulation/battle/formation.gd:71-78`, `game/simulation/battle/clash.gd:65-85`, `game/simulation/battle/gates.gd:74-86, 144-156`, `game/simulation/battle/pickups.gd:13-25`
- **Root cause:** In tick-order step 4 (`Formation.march_groups`), a bomber group reaching `CONTACT_Z` calls `Clash.blast(state, g)`, setting every bomber's `hp` to `0` and subtracting `BOMB_DMG` (`30`) from hit allies (driving them to `hp <= 0`). Dead soldiers are not removed until step 10 (`BattleState.remove_dead`). Between those steps, `Gates._resolve_allies`, `Gates._resolve_group`, and `Pickups.update` (steps 5 and 5b) **never check `hp[i] > 0`**. (And because bombers never engage, `state.clashing()` is `false` unless another group is already engaged.)
- **Failing scenarios:**
  1. **Double-detonating zombie bombers:** A bomber group detonates at `CONTACT_Z = 600` on tick `T` while a `×2` strip is at `z = 600` (passing over the bombers). In step 5, `_resolve_group` lets the dead (`hp == 0`) bombers cross `×2`, spawning fresh living bombers with full `kind_hp(BOMBER, wave)` (`50+ HP`) at `z = 600`. Step 10 removes the original dead bombers, leaving the newly cloned living bombers in the same group at `g.z = 600`. On tick `T+1` step 4, `Clash.blast` detonates the cloned bombers a **second time** on the army.
  2. **Resurrecting wiped allies / absorbing gate losses:** A bomber blast kills front-row allies (or wipes the entire army to `hp <= 0`) on tick `T` while a strip crosses `ALLY_FRONT_Z = 0`. In step 5:
     - Through `mul` (`×2`/`×3`), dead allies clone into **living full-HP (`30 HP`) allies** — even resurrecting a 100%-wiped army and cancelling defeat.
     - Through `sub`/`div`, dead allies are picked as gate-loss victims, sparing living allies behind them and emitting `gate_loss` instead of `kill` (skipping `ally_losses`).
     - Dead allies still vote in `_judge_panel` for streak/FRENZY.
  3. **Corpse weapon pickup:** In `pickups.gd:13-15`, `for i in allies.size(): if i < cols: front_x.append(xs[i])` ignores `allies.hp[i] <= 0`. Dead front-row allies killed by `Clash.blast` still collect a weapon pickup in step 5b (even on the tick the whole army dies).
- **Fix:** Skip `t.hp[i] <= 0` in `Gates._resolve_allies` (`gates.gd:79`), `Gates._resolve_group` (`gates.gd:151`), and `Pickups.update` (`pickups.gd:14`). (Also note: `Clash.blast` detonates back-row bombers regardless of their individual `b.z[k]` as soon as `g.z <= CONTACT_Z`, which is fine as long as dead bombers can't cross gates afterward.)

---

### 2. [HIGH] `BRANCH_LEN` (`45000`) ends before ANY strip, pickup, or enemy of the chosen wave arrives — hollowing out branch roads in generated games and breaking branch-aware gate selection

- **Where:** `game/simulation/battle/rules.gd:17, 151`, `game/simulation/battle/waves.gd:44-68, 223-260, 286-340`, `harness/policies/battle.py:114-122`
- **Root cause:** Crossing a fork sets `state.branch_z = BRANCH_LEN = 45000`. The chosen wave's first strip and ARMORY pickup spawn at `wave_tick = 20` at `z = STRIP_SPAWN_Z = 54000`, and its enemies spawn at `z = SPAWN_Z = 70000`. Because `branch_z` and `strip.z` / `pickup.z` decrement at the exact same `march_speed` (and both pause during Clash), `branch_z` is strictly smaller than `strip.z` from the moment Strip 0 spawns.
- **Failing scenario (every generated game):**
  - Wave 1 (`march_speed = 160`): Fork crosses at tick `T` → `branch_z = 45000`. Even with `gap_remaining == 0`, Wave 1 starts at `T+1` (`branch_z = 44840`).
  - At `wave_tick = 20` (`T+21`), Strip 0 and any ARMORY pickup spawn at `z = 54000`, when `branch_z = 45000 - 21 * 160 = 41640`.
  - Constant gap: `strip.z - branch_z = 12360` (and larger if `WAVE_GAP` ticks burned `branch_z` first). When `branch_end` fires (`branch_z == 0`), **Strip 0 and the ARMORY pickup are still at `z >= 12360`** (~1.3 s away), and even the fastest `t = 0` grunts (`speed <= 215` on wave 1, `305` on wave 10) are still at **`z >= 9600..15100`** (bombers at `z >= 21000`).
  - Previous-wave strips already passed before the fork (`_spawn_fork` waits for `pending.is_empty()` and `STRIP_MIN_GAP = 9000`).
  - Result:
    1. **Zero strips, zero pickups, and zero new-wave clashes ever happen on a branch road** in generated games — the branch is purely empty transition space before the wave arrives, and the player rejoins the main road before making a single gate or dodge decision for that wave.
    2. **Harness bug amplified by this:** In `harness/policies/battle.py:114-122`, `scripted_panel_index` filters out panels outside `obs.branch` whenever `obs.branch is not None`. While `branch_z` is between `~30000` and `0`, Strip 0 is already below `GATE_DECISION_Z` (`0.6`), so the policy **falsely treats off-branch panels as unreachable** even though the branch will end 12,360+ units before Strip 0 reaches the army.
- **Fix:**
  - Decide what belongs on the branch road: to put at least Strip 0 (and the ARMORY pickup / first contact) physically inside the branch road, `BRANCH_LEN` must exceed `STRIP_SPAWN_Z + 20 * march_speed` (~`60000`+ — e.g. `75000`–`90000`, or end the branch after Strip 0 / 1 crosses while ensuring the next fork never overlaps; see #7).
  - Expose `branch_z` in `BattleObservation` so `scripted_panel_index` only restricts panels to `obs.branch` when `strip.z <= obs.branch_z` (i.e., the strip will actually arrive *before* the branch rejoins the main road).

---

### 3. [HIGH] Off-by-one in late `_spawn_fork` (`wave_tick == -1`) spawns a 3-way fork on Wave 3 instead of Wave 4

- **Where:** `game/simulation/battle/waves.gd:17-21, 26-34, 194-196`
- **Root cause:**
  - The normal spawn path (`waves.gd:26-28`) runs while the current wave is still active, **before** `check_clear` increments `state.wave`. So `_spawn_fork` (`waves.gd:33`) computes `3 if state.wave + 1 >= BattleRules.FORK_THREE_WAVE else 2`.
  - The late spawn path (`waves.gd:17-21`) runs during `wave_tick == -1`, **after** `check_clear` (`waves.gd:194`) already executed `state.wave += 1`. Line 17 correctly checks `state.wave >= BattleRules.FORK_FROM_WAVE` (without `+ 1`), but then calls `_spawn_fork(state)`, which adds `+ 1` a second time!
- **Failing scenario:** On Wave 2 (`state.wave == 2`), all enemies die while `_strip_too_close(state)` is true (the last strip just spawned). `check_clear` emits `wave_cleared` for wave 2 and increments `state.wave` to `3`, setting `wave_tick = -1`. Once `gap_remaining` reaches `0` and `_strip_too_close` clears, line 20 calls `_spawn_fork(state)`. Line 33 evaluates `3 + 1 >= 4` → **spawns a 3-way fork for Wave 3** instead of waiting until Wave 4 (`FORK_THREE_WAVE = 4`).
- **Fix:** Pass `next_wave: int` into `_spawn_fork(state, next_wave)`: call `_spawn_fork(state, state.wave)` at line 20 and `_spawn_fork(state, state.wave + 1)` at line 28, checking `next_wave >= BattleRules.FORK_THREE_WAVE`.

---

### 4. [HIGH] Laser pierce jump can double-hit the same enemy when re-slotting, merging, or melee pushes that enemy backward (`+z`)

- **Where:** `game/simulation/battle/fire.gd:219-225`
- **Root cause:** When a piercing bullet hits soldier `si`, line 224 sets `bz[i] = maxi(z_after, t.z[si] + BattleRules.ENEMY_MAX_SPEED + 1)`. On the next tick, the hit sweep starts at `bz[i] - ENEMY_MAX_SPEED = t.z[si] + 1`. That only guarantees skipping `si` if `si` never increases its `z` coordinate.
- **Failing scenario:**
  - Group B merges into an engaged host A (`Clash.merge`), appending B's soldiers into back formation rows where `tz > z` (or a paired melee enemy is pulled backward from `z = 200` toward `ENEMY_FOE_Z = 450`, or a fast-moving soldier overshoots its slot).
  - Tick `T`: A laser bullet hits soldier `si` at `t.z[si] = 1000`, setting `bz[i] = 1321` and decrementing `bpierce[i]`.
  - Tick `T+1`: `Formation.move_soldiers` moves `si` `+250` (`SOLDIER_SPEED`) to `z = 1250`. In step 8, the laser's sweep window is `[1321 - 320, 1321 + 1200] = [1001, 2521]`. Soldier `si` at `z = 1250` is inside the window and **gets hit a second time by the exact same laser bolt**, taking double damage and wasting a pierce charge.
- **Fix:** Add a `last_hit` (soldier id) column to `Shots` (or skip `gids[si] == blast_hit[i]` in the sweep). Even better: since a laser only moves forward, skipping `last_hit` plus keeping the `t.z[si] + 1` floor prevents same-target re-hits in all cases without skipping other soldiers at similar `z`.

---

### 5. [MEDIUM] `ScriptedBattlePolicy` starves Bomber hunting behind distant gates, ignores `obs.branch` when dodging, and drops reachable flip panels

- **Where:** `harness/policies/battle.py:36, 106-123, 143-175, 389-396, 445-462`
- **Three concrete bugs in one file:**
  1. **Bombers ignored whenever any gate is below `z = 0.6` (`battle.py:446-462`):** Bomber hunting lives inside `_hunt_action` (`group.z < 0.6`), but `decide()` returns `_gate_decision` for `close_gate` (`strip.z < 0.6`) **before** ever calling `_hunt_action` (except when clashing with no close gate). Because a strip is almost always below `z = 0.6` in blitz waves, a Bomber pack charging at `z = 0.15` (0.3 s from wiping 10+ allies) is completely ignored in favor of lining up for a gate at `z = 0.55`. Also, line 456 (`if strip is None or strip.z > HUNT_GATE_Z:`) is effectively dead for normal strips because `close_gate` already caught every strip with `strip.z < 0.6 > HUNT_GATE_Z (0.25)`, making `HUNT_GATE_Z` unused.
  2. **`_dodge_target` ignores `obs.branch` (`battle.py:153-173`):** `_dodge_target` computes safe candidates on `[half_width, 1.0 - half_width]` (the full track), ignoring `obs.branch = (x0, x1)`. Inside a branch road, if a shell lands near the center of the branch, `_dodge_target` can pick a "safe" target across the grass median (closer than the branch's opposite edge). The sim clamps `squad_x` to the branch edge — keeping the army directly inside the shell blast radius — when dodging toward the other side of its own branch would have cleared it. (Same issue in `_hunt_action`: `clamp_formation_x` ignores `obs.branch`.)
  3. **Filter order bug in `scripted_panel_index` (`battle.py:108-122`):** `preferred` removes deferred flips *before* `reachable` intersects with `obs.branch`. Failing scenario: 3-panel strip inside the middle branch (`[0.393, 0.607]`) where panel 1 (the only panel overlapping the branch) is currently on its bad flip phase, while panels 0 and 2 are outside the branch. `preferred` drops panel 1, leaving `[0, 2]`; then `reachable` is empty (`[]`), so `if reachable:` is skipped and the policy aims at panel 0 or 2 across the median (slamming into the branch wall) instead of choosing the best reachable position or panel.
- **Fix:**
  - Check for urgent charging bombers (e.g., `group.z < 0.35`, or `bomber.z < strip.z`) **before** `close_gate` (right after `_dodge_target`), and clamp target `x` to `obs.branch` when active.
  - Constrain `[lower, upper]` in `_dodge_target` to `obs.branch` when `obs.branch is not None`.
  - In `scripted_panel_index`, filter `reachable` (when `obs.branch is not None` and `strip.z <= branch_z`) **before** filtering `preferred` (deferred flips).

---

### 6. [MEDIUM] Engaged pure `SHIELD` (and pure `BOSS`) groups never close laterally toward `squad_x`

- **Where:** `game/simulation/battle/formation.gd:79`, `game/simulation/battle/rules.gd:113`
- **Root cause:** `KIND_TRACK_SPEED` is `[38, 22, 12, 0, 0, 0, 0]` (`BOSS` = `0`, `SHIELD` = `0`), and `formation.gd:79` gates engaged lateral closing on `g.mixed or BattleRules.KIND_TRACK_SPEED[g.kind] > 0`.
- **Failing scenario:** On wave 4+, a pure Shield wall spawns at `x = 1500` while the player is at `squad_x = 8000` (e.g. taking a right-side gate). The Shield wall reaches `CONTACT_Z = 600` and engages, stopping the road. Because `g.mixed == false` and `KIND_TRACK_SPEED[SHIELD] == 0`, the Shield group freezes at `x = 1500` instead of closing on `squad_x = 8000`. Clash attrition grinds both sides down from opposite sides of the track completely outside the army's rifle lanes (until the player manually steers over or another group merges into it to set `g.mixed = true`). Same for a solo wave-4/9 Boss spawned at `x = 5000` while the army is parked at `x = 1500`.
- **Fix:** Change `formation.gd:79` to `elif state.blitz and g.engaged:` — `GUNNER` and `BOMBER` never engage (`continue` at lines 68 and 78), so every engaged blitz group should close laterally to fight face-to-face.

---

### 7. [MEDIUM] Branch + next-fork overlap traps steering and misaligns `fork_index()` (latent in generated waves today, live in fixtures or once #2 is fixed)

- **Where:** `game/simulation/battle/battle_state.gd:59-62`, `game/simulation/battle/formation.gd:39-47`, `game/simulation/battle/waves.gd:10-28`
- **Root cause:**
  1. `BattleState.fork_index()` (`battle_state.gd:62`) passes `(Formation.cols_for(allies.size()) - 1) * BattleRules.HALF_SPACING` instead of `ally_half_w()`, ignoring both the branch column squeeze and `BRANCH_COL_SPACING` (`300` vs `450`).
  2. `Formation.move_squad` (`formation.gd:39-47`) clamps `squad_x` to `branch_span(branch, branch_k)` whenever `state.branch != -1`. If a fork arrives while `state.branch != -1` (possible in fixture waves today, and guaranteed on short/SAFE waves once `BRANCH_LEN` is raised to fix #2), the player is physically locked inside their old branch road and **cannot steer to any other sign on the new fork**.
- **Fix:** Use `ally_half_w()` in `fork_index()`, and guarantee `branch` ends well before the next fork arrives (e.g., end `branch` when `fork` spawns or when `fork.z <= ...`, or never spawn a fork while `branch_z` exceeds a safe lead).

---

### 8. [LOW] Spec/comment drift on Shield armor (`quarter` vs `half`)

- **Where:** `game/simulation/battle/rules.gd:44, 67-69`, `game/simulation/battle/shots.gd:11`, `game/simulation/battle/fire.gd:206`
- **Detail:** `rules.gd:44` (`SHIELD := 5 # ADR-0023: bullets do a quarter damage`) and `shots.gd:11` (`armor: shield damage percent (0 = a quarter)`) both say **quarter** (`25%`), whereas `rules.gd:68` and `fire.gd:206` actually implement **half** (`dmg / 2`). Update the stale comments (and ADR-0023 / `docs/contracts/battle.md` if still quoting quarter) to match the tuned `50%` code.

---

### 9. [LOW] Multi-panel gate crosser order is no longer index-sorted after `compact_cols`

- **Where:** `game/simulation/battle/gates.gd:220-244`
- **Detail:** `_apply_panels` documents `crossers/panels_of` as "army indices in index order." When panel `p` runs `sub`/`div`, `compact_cols` pulls back-row donors into lower indices `ni`. Remapping `crossers` in-place preserves the old order rather than the new index order, so on panel `p + 1` of the same tick, `pc` is not sorted by index. This is still deterministic, but subtly changes which soldiers are counted as `seen_before + j` (victims of `sub`/`div` or first-crosser anchor of `add`) when a single army straddles a bad panel `p` and another panel `p + 1` on the same tick.
- **Fix:** Sort `kept_crossers` (carrying `panels_of`) by `ni` after remapping, or rebuild `kept_crossers` in ascending `ni` order.

---

### 10. [LOW] Minor cleanup: unconditional write-back in `_bomber_chain` and sticky `stats` in `DecisionBattlePolicy.reset()`

- **Where:** `game/simulation/battle/battle_state.gd:185`, `harness/policies/battle.py:495-498`
- **Detail:**
  1. `battle_state.gd:185` assigns `t.hp = hp` for every enemy group inside `_bomber_chain()`, even groups with zero hits. Guard with a per-group `changed: bool` (matching `Fire` and `Shells._burst`).
  2. `DecisionBattlePolicy.reset(seed)` (`harness/policies/battle.py:495-498`) resets `_consecutive_failures` and `_circuit_remaining`, but leaves `self.stats` (`calls`, `failures`, `fallbacks`, `latencies`) un-reset if a single policy instance is reused across runs.

---

## Verified Clean (Checked Explicitly)

- **`Troops._reorder` in-place ascending copy (`troops.gd:127-136`):** Algebraically sound for `compact_cols`. Every non-donor stays in column `k` with `old_rr >= rr`, so `src >= ni`. Every donor comes from `old_rr >= want(k_src)`, which yields `src >= (q + 1) * c + k_src >= m` (for `k_src < rem`) or `src >= q * c + k_src >= q * c + rem = m` (for `k_src >= rem`), so `src >= m > ni` for all `ni < m`. No unread source slot can ever be clobbered.
- **`Formation.assign_slots` `layout_ver` cache (`formation.gd:147-155`):** `Troops.add`, `Troops._resize_all` (called by `truncate`, `compact`, `compact_cols`), and `Melee._target_pair` all bump `layout_ver += 1`, and `layout_key` covers `[layout_ver, size, cols, squad_x, hs, sp]`.
- **Branch geometry (`battle_state.gd:92-99`):** `branch_cols(3) = 7` (formation width `6 * 300 = 1800` fits inside middle branch `2133` with `333 >= BRANCH_MARGIN`); `branch_cols(2) = 13` (width `3600` fits inside `4400`).
- **Restart isolation (`battle_world.gd`):** `BattleWorld.reset()` constructs fresh `BattleState` and `Troops`, leaving no stale sim caches across restarts.
- **Dead-soldier guards in `Melee`, `Clash.update`, `Fire`, and `Shells`:** All four check `hp > 0` before pairing, clashing, firing, or aiming, so `Clash.blast` victims only leak through `Gates` and `Pickups` (#1).

---

## Top-5 Priority Fixes

1. **Guard `hp[i] > 0` in `Gates._resolve_allies`, `Gates._resolve_group`, and `Pickups.update` (#1)** — eliminates zombie double-detonating bombers, corpse-cloned ally resurrection, and dead-ally pickups.
2. **Fix branch road timing (`BRANCH_LEN` vs `STRIP_SPAWN_Z`) and expose `branch_z` to the harness (#2, #7)** — otherwise generated branch roads end 12,000+ units before the chosen wave's first gate/pickup arrives, and `scripted_panel_index` mis-filters gates that will arrive after `branch_end`.
3. **Pass `next_wave` into `Waves._spawn_fork` (#3)** — fixes the off-by-one that spawns a 3-way fork on Wave 3 when a wave clears during `_strip_too_close`.
4. **Fix `ScriptedBattlePolicy` bomber priority + branch-aware dodge/panel filtering (#5)** — right now charging bombers are ignored whenever any gate is below `z = 0.6`, and dodging inside a branch can steer into the median wall.
5. **Close all engaged blitz groups laterally (`formation.gd:79`) and track `last_hit` on piercing lasers (`fire.gd:224`) (#4, #6)** — prevents off-axis Shield/Boss walls from clashing out of rifle range and prevents lasers from double-hitting backward-pushed soldiers.
