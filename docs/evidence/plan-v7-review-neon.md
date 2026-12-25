# Second-Opinion Plan Review: Battle v7 "Feel" (ADR-0023)

**Reviewer:** Gemini Neon (read-only design & sim review; no code edited, no git run)
**Reviewed:** `docs/adr/0023-feel-stable-crowd-branch-roads.md`, `docs/contracts/battle.md` ("Feel"), and `game/simulation/battle/{waves,formation,battle_state,rules,troops,gates,fire,melee}.gd`.

**Verdict:** Every piece of v7 hits the owner's feedback squarely. **Before implementing the rest of v7, there are 4 concrete sim/perf traps** to catch early: `compact_fill` breaks `fire.gd`'s sorted-id fast path and pulls back-row runners into front-row melee/fire slots, a 3-way branch at 1,000 allies stretches to **75 meters (167 rows)** — taking longer to form than the branch lasts, `LASER` pierce will double-hit the same target across ticks without a `last_hit_id` guard, and `ROCKET` splash must write into `hp_locals[gi]` in `fire.gd`.

---

## 1. Stable Spots (`Troops.compact_fill`): Verdict & Pitfalls

**Conceptually right — kills the left-right shuffle and boosts `crowd_view.gd` cache hits — but raw back-to-front swapping has 3 concrete pitfalls in this codebase:**

1. **Breaks `fire.gd`'s sorted-ID fast path on EVERY tick (`fire.gd:215-251`):**
   - The first time a front-row ally dies, `compact_fill` puts the highest-ID back soldier into slot `0`. `_ids_ordered(ids)` then returns `false` **forever**.
   - The fallback (`fire.gd:249`) calls `ids.duplicate()` on the **entire 1,000-element array** + allocates a `Dictionary` + sorts every tick — a real perf regression right when the owner asked for *less lag*!
   - **Fix:** Slice/sort only `0..fire_count` (at most 56 entries, zero full-array duplicate), or iterate `0..fire_count` directly in slot order (deterministic and O(56)).

2. **Distant back-row runners steal front-row Melee & Fire slots (`melee.gd:113`, `fire.gd:200`):**
   - At 500–1,000 allies, `compact_fill` moves a soldier from **row 35 (`z = -15,750`)** into **slot `0`**.
   - While it jogs `15.75 m` forward (`63` ticks = `1.05 s`), `Melee._front_row` (`slot < cols`) pairs it with an enemy front-liner (`foe != -1`) even though it is out of `REACH`, blocking nearby row-1 allies from pairing! Meanwhile `Fire` fires bullets out of `z = -15,750` (dying 15 m short of `FIRE_RANGE`), and visually soldiers streak diagonally from the very back to the front.
   - **Better algorithm (Column-wise shift, ~15 lines in `Troops`):** When slot `(r, c)` dies, shift **only column `c`** forward by 1 row (`(r+1, c) → (r, c)`, etc.), and move only the back-most soldier into column `c`'s empty tail slot.
     - **Result:** Zero left-right shuffling, front holes plug in **2 ticks** from `0.45 m` behind (true Pikmin feel, instant melee/fire continuity), and gate splits (`÷3` left, `×2` right) visually shorten the left columns in place while doubling the right!

3. **Gates crosser remap (`gates.gd:219`):**
   - Switching `gates.gd:219` from `t.compact(keep)` to `var remap = t.compact_fill(keep)` keeps the `kept_crossers` remap working cleanly for multi-panel ticks — just keep `pc` index order intact before calling `compact_fill`. (Note: with column-wise shift, `remap` works identically!)

---

## 2. Branch Squeeze (`1,000` Allies in a 3-Way Branch)

Check the exact integer math in `battle_state.gd:74`:
- `branch_cols(3) = (10000 / 3 - 700) / 450 + 1 = 2633 / 450 + 1 = 6` cols (not 7!).
- At `1,000` allies, `6` cols = **`167` rows × `450` = `74.7 meters` deep** (over 52 m behind the `22 m` camera!).
- **Fatal timing mismatch:** `BRANCH_LEN = 30000` lasts only `30000 / 220 = 136` ticks (`2.3 s`). Moving row 166 from `z = -31,950` back to `-74,700` at `SOLDIER_SPEED = 250` takes **`171` ticks** — **longer than the entire branch exists!** The back half of the army spends the whole branch running *backwards*, never finishes funneling, then reverses.
- Also note: the new wave's first strip (`z = 54000`, arrives in ~245 ticks) and first enemies (~250 ticks) don't even reach you until *after* `branch_z = 30000` ends — so the branch is mostly an empty 2-second tunnel unless leftover enemies are alive.

### Better Solution: Dynamic Row Compression (+ Tighter Branch Cols)
- **Compress `z` row spacing cleanly when deep:**
  `row_sp = clampi(MAX_ARMY_DEPTH / maxi(1, rows), 180, BattleRules.SPACING)` with `MAX_ARMY_DEPTH = 13500` (`13.5 m`).
  - Small/medium armies (`<= 30` rows): unchanged `450` spacing.
  - 1,000 allies on main road (`72` rows): `row_sp = 187` → **`13.5 m` deep** (100% visible in front of the camera, dense Pikmin-like swarm!).
  - 1,000 allies in 3-way branch (`8–9` cols if `BRANCH_COL_SPACING = 340`, `HALF = 170 < HIT_RADIUS 300`): `~112` rows × `180` = **`20.0 m` deep** — funnels cleanly in ~35 ticks!
- **Optional branch spice:** Spawn the chosen route's signature opening object (e.g., `ARMORY`'s early pickup or a bonus micro-gate) **inside** the branch at `z = 24000` on the branch's lane so staying on the physical branch feels tangibly rewarding.

---

## 3. Flowing Columns (`max(90, 250 - row * 12)`)

- **Feel:** Huge win for Pikmin-like organic motion! Front rows (`0..4`: `250..202`) snap sharply to your thumb (so shell dodging in `BLAST_DEPTH = 900` stays 100% crisp!), while back rows whip behind like a ribbon.
- **Gate-split & FRENZY tuning trap:**
  - At `FLOW_MIN = 90` (`FLOW_DROP = 12`), row `14+` moves at `90/tick` — less than half of `SQUAD_SPEED = 185` and **36%** of `FRENZY_SQUAD_SPEED = 250`! Crossing `4,150` units takes `22` ticks for the front vs **`46` ticks (`0.77 s`)** for the tail. On fast sliding/flip gates (`march_speed = 250`), even an *early* swerve drags your tail into `÷3`, which feels sluggish rather than fair.
  - **Recommended numbers:** **`FLOW_MIN = 130`**, **`FLOW_DROP = 8`** (plus `+40` during FRENZY). That creates a crisp `0.25–0.35 s` Pikmin ribbon: intentional late swerves produce genuine, readable gate splits (`×2` front, `÷3` tail), while clean early steering brings the whole army through intact!
  - Apply flowing columns to `state.allies` only (not enemy groups).

---

## 4. New Enemies (`SHIELD`, `BOMBER`) & New Weapons (`LASER`, `ROCKET`)

All four are strong, distinct, one-finger-friendly additions. Watch these exact rules & numbers:

### Enemies
1. **SHIELD (kind 5, from wave 3):**
   - **Rule tweak:** If `HEAVY` and `ROCKET` *also* get quartered (`40 → 10`), they aren't proportionally better anti-shield weapons than rifles (`10 → 2`). Make **Rifle/Rapid/Spread deal `1/4` (`maxi(1, dmg / 4)`)**, **Laser deal `1/2`**, and **Heavy/Rocket ignore Shield armor (full damage)**! Now `ARMORY` is a true tactical counter-pick.
   - **Stats:** `KIND_HP = 180`, `KIND_DAMAGE = 15`, `KIND_INTERVAL = 40`, `KIND_CLASH = 18`, `KIND_SIZE = 2`, `KIND_RADIUS = 250`, `KIND_GROUP_CAP = 24`, **`KIND_TRACK_SPEED = 0`** (never evade — Shields must march straight down the road blocking bullets for grunts/gunners behind them!).
   - **Feedback:** Distinct cyan/steel tower shield + metallic "clink" sparks & ping SFX when bullets bounce so the rule teaches itself in 0.5 s.

2. **BOMBER (kind 6, from wave 2):**
   - **Best gameplay addition in v7** — instant one-finger target-priority panic!
   - **Critical rules:**
     - **Never engages, never stops the road, never merges.** On reaching `CONTACT_Z`, it immediately detonates (`BOMB_R = 650`, `BOMB_DEPTH = 1350`, `BOMB_DMG = 30` to allies, `hp = 0`, emit `bomber_blast {id, x, hits}`) even if the player dodged (`hits = 0`)! Gives TWO fair counterplays: shoot first, OR emergency-dodge.
     - **Chain-reaction bonus (huge fun, ~6 lines in `remove_dead`):** If a Bomber is **killed by player fire** (`hp <= 0` before reaching `CONTACT_Z`), it explodes on **nearby enemies** (within `900` units of its `(x, z)`) for `60` damage! Sniping a Bomber inside a Shield/Grunt pack feels incredible.
   - **Stats:** `KIND_HP = 50` (must be killable in ~0.5 s so small armies aren't unfairly wiped!), `KIND_REL_SPEED = 65` (fastest threat, clamped to `ENEMY_MAX_SPEED = 320`), `KIND_SIZE = 2`, `KIND_RADIUS = 250`, `KIND_GROUP_CAP = 6`, `KIND_TRACK_SPEED = 0` (straight charge, bright pulsing orange/black silhouette).

### Weapons
3. **LASER (pierce):**
   - **CRITICAL SIM BUG TO AVOID (`fire.gd` double-hit):** Bullet sweeps are `[z_before - ENEMY_MAX_SPEED (320), z_after (+1200)]`. The top `320` units of tick `T`'s window overlap the bottom `320` units of tick `T+1`'s window! A surviving piercing bolt **WILL hit the exact same soldier twice on consecutive ticks** unless `Shots` stores a `last_hit: PackedInt32Array` column (skip `gids[si] == last_hit[i]`; omitted from canonical when 0 or tracked cleanly).
   - **Numbers:** `WEAPON_INTERVAL = 32`, `WEAPON_BULLETS = 1`, `WEAPON_DAMAGE = 12`, **`pierce = 3`** (4 total hits, 1 hit/tick so it visibly slices through ranks and punches behind Shields/Brutes to snipe Gunners & Bombers!).

4. **ROCKET (splash):**
   - **CRITICAL SIM BUG TO AVOID (`fire.gd:191-193`):** Apply splash damage into **`hp_locals[gi]`** (NOT directly onto `g.soldiers.hp`!), otherwise `fire.gd`'s post-loop `hp_locals` write-back silently erases all splash damage! Use integer box distance (`absi(xs[j] - hx) <= SPLASH_R and absi(zs[j] - hz) <= SPLASH_R`) — zero floats, deterministic, fast.
   - **Numbers:** `WEAPON_INTERVAL = 72` (slow so 56 shooters don't spam AoE scans in WASM), `WEAPON_BULLETS = 1`, `WEAPON_DAMAGE = 35` (ignores Shield armor), **`SPLASH_DMG = 20`**, **`SPLASH_R = 950`**. Add `laser` and `rocket` to `ARMORY` & normal pickup pools!

---

## 5. Extra Wins for Feel & Less Lag

1. **Cheap 18× perf win in `crowd_view.gd` (`_spawn_muzzles`):** `_spawn_muzzles` currently loops over all `1,000` allies every frame a shot fires, even though only `0..FIRE_ROWS * ally_cols()` (`<= 56`) can ever fire. Clamping that loop to `mini(soldiers.size(), BattleRules.FIRE_ROWS * _world.state.ally_cols())` + fixing `fire.gd:249`'s 1,000-int `ids.duplicate()` removes the two biggest per-frame CPU spikes at 1,000 allies.
2. **Simultaneous per-panel gate popups:** When a crowd splits across `÷3` and `×2`, emit/render a separate floating delta (`−18` red over the left panel, `+24` green over the right panel) at the exact panel x-center — paired with column-shift stable spots, the owner's "half through ×2, half through ÷3" moment becomes unmistakably clear.
3. **Branch entry feel:** Add a subtle camera sway toward the chosen branch center + wind/swoosh SFX + distinct grass median curbs so entering a physical fork *feels* like turning onto a real road.

---

## Top 5 Priorities (in Order)

1. **Use column-wise shift (not raw back-to-front swap) for stable spots + fix `fire.gd:249` & `crowd_view.gd` `_spawn_muzzles`:** Eliminates left-right shuffling without pulling back-row runners into front-row melee/fire slots, and cuts two major 1,000-ally frame spikes immediately.
2. **Add dynamic row-spacing compression (`row_sp = clampi(13500 / rows, 180, 450)`) for branch roads & large armies:** Prevents 1,000-ally 3-way branches from stretching 75 m behind the camera and makes crowds look like dense, cohesive Pikmin swarms.
3. **Ship `BOMBER` (with kill-splash chain reaction) & `SHIELD` (bypassed by Heavy/Rocket, halved by Laser):** Biggest moment-to-moment gameplay jump — adds urgent target-snapping and real weapon counterplay.
4. **Ship `LASER` (with `last_hit` double-hit guard) & `ROCKET` (splash into `hp_locals[gi]`):** Add both to `ARMORY` and pickup tables for high-impact roguelite variety.
5. **Tune Flowing Columns (`FLOW_MIN = 130, FLOW_DROP = 8`) + per-panel split popups:** Delivers fluid Pikmin steering and crystal-clear split-gate feedback without feeling sluggish on sliding/flip gates.
