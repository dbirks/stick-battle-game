# 3D battle contract (v2, canonical schema 4)

Shared contract for every worker on the 3D battle (ADR-0009, plan in docs/plan-3d.md). The orchestrator owns this file. Workers read it and never edit it. If something is wrong or unclear, say so in your NOTES and pick the most literal reading.

## Principles

- One authoritative simulation: `BattleWorld` in `game/simulation/battle/`. All gameplay values are integers. One tick is 1/60 s. Nothing in the simulation reads wall-clock time, Godot physics, Godot's RNG, floats, or anything in the view.
- The simulation is 2D on the ground plane: `x` runs across the track, `z` runs along it, and the enemy side is `+z`. The view adds height.
- The view (`game/view3d/`) reads the state and the tick's events. It never writes game state.
- Integer division: never divide a negative number. Every formula below is written so that dividends are not negative.

## Rules (`BattleRules`, `game/simulation/battle/rules.gd`)

| Constant | Value | Meaning |
|---|---|---|
| `TRACK_W` | 10000 | track x range `[0, TRACK_W]` (1000 units = 1 m in the view) |
| `SPACING` / `HALF_SPACING` | 450 / 225 | distance between formation slots |
| `MAX_COLS` | 14 | widest formation (ADR-0021; was 18) |
| `SQUAD_SPEED` | 185 | max ally squad-center x move per tick (ADR-0021; was 140); `FRENZY_SQUAD_SPEED` 250 during FRENZY |
| `SOLDIER_SPEED` | 250 | max soldier move per tick on each axis toward its target (ADR-0021; was 200) |
| `ARMY_CAP` | 1000 | most allies; gate results are capped here (v2; ADR-0015) |
| `GROUP_CAP` | 200 | most soldiers in one enemy group |
| `START_ALLIES` | 5 | allies after reset (unless the fixture says otherwise) |
| `START_X` | 5000 | squad center after reset |
| `ALLY_FRONT_Z` | 0 | z of the ally front row; rows behind are at negative z |
| `CONTACT_Z` | 600 | an enemy group stops and engages when its front z ≤ this |
| `MELEE_GAP` | 150 | paired melee soldiers stand at `CONTACT_Z / 2 ∓ MELEE_GAP` |
| `SPAWN_Z` | 70000 | z of a new enemy group's front |
| `STRIP_SPAWN_Z` | 54000 | z of a new gate strip or pickup |
| `STRIP_MIN_GAP` | 9000 | a due strip event waits while the newest strip's z > `STRIP_SPAWN_Z - STRIP_MIN_GAP`, so strips never overlap |
| `GATE_SPEED` | 90 | default `march_speed` for a fixture game (ADR-0019) |
| `HP_GROWTH_PCT` | 15 | enemy hp grows this % per wave after wave 1 (ADR-0020) |
| `ARMY_BUDGET_DIV` | 8 | a generated wave adds `army * (1 + w) / 8` grunts (ADR-0020) |
| `SUB_ARMY_DIV` | 4 | a generated sub panel adds `army / 4` (ADR-0020) |
| `MUL3_WAVE` | 4 | ×3 panels appear from this wave (ADR-0020) |
| `GEN_MARCH_SPEED` | 150 | `march_speed` of a generated game (no fixture waves) (ADR-0019) |
| `DESPAWN_Z` | -6000 | strips and bullets beyond `[DESPAWN_Z, SPAWN_Z + 20000]` are removed |
| `FIRE_ROWS` | 4 | only the front ranks fire: allies with `slot < FIRE_ROWS * cols(allies)` ([ADR-0017](../adr/0017-front-ranks-fire.md)) |
| `FIRE_RANGE` | 45000 | bullets also die after travelling this far |
| `BULLET_SPEED` | 1200 | bullet z increase per tick |
| `HIT_RADIUS` | 300 | bullet hits when `abs(dx) <= HIT_RADIUS + KIND_RADIUS[kind]` and the enemy's z is in `[z_before - ENEMY_MAX_SPEED, z_after]`. It must exceed `HALF_SPACING`: at 220, formations of different column parity are offset by exactly 225, and every bullet missed (fixed 2026-12-20). |
| `ENEMY_MAX_SPEED` | 320 | fastest enemy group (ADR-0021; was 150) |
| `ALLY_HP` / `ALLY_DAMAGE` / `ALLY_ATTACK_INTERVAL` | 30 / 10 / 30 | melee stats |
| `ENEMY_HP` / `ENEMY_DAMAGE` / `ENEMY_ATTACK_INTERVAL` | 30 / 10 / 33 | grunt stats (= `KIND_*[GRUNT]`) |
| `WAVE_GAP` | 30 | ticks between a wave being cleared and the next wave starting (ADR-0021; was 50) |
| `GROUP_LEAD` | 100 | extra start delay for generated groups in waves 0 and 1 (see "Waves") |
| `MAX_ALIVE_ENEMIES` | 600 | most enemies alive at once; due groups wait while a spawn would exceed it ([ADR-0013](../adr/0013-alive-enemy-cap.md)) |

Enemy kinds (ADR-0016, ADR-0021), arrays indexed by kind `GRUNT 0, BRUTE 1, GIANT 2, BOSS 3, GUNNER 4`:

| Array | grunt | brute | giant | boss | gunner | Meaning |
|---|---|---|---|---|---|---|
| `KIND_HP` | 30 | 300 | 1000 | 3000 | 240 | base hit points (rifle bullets to kill in waves 0-1: 3, 30, 100, 300); scaled per wave by `HP_GROWTH_PCT` (ADR-0020) |
| `KIND_DAMAGE` | 10 | 30 | 60 | 100 | 10 | melee damage |
| `KIND_INTERVAL` | 33 | 45 | 60 | 60 | 45 | melee attack interval |
| `KIND_SIZE` | 1 | 2 | 3 | 4 | 2 | formation spacing multiplier and view scale |
| `KIND_RADIUS` | 0 | 300 | 600 | 900 | 300 | extra bullet hit radius |
| `KIND_SPEED` | - | 130 | 110 | 100 | 140 | speed of generated big groups |
| `KIND_GROUP_CAP` | 200 | 48 | 12 | 4 | 4 | most soldiers in one group of this kind (fixtures and gate growth), so the group fits on the track |

Weapons (ADR-0016), indexed `RIFLE 0, RAPID 1, SPREAD 2, HEAVY 3`:

| Array | rifle | rapid | spread | heavy |
|---|---|---|---|---|
| `WEAPON_INTERVAL` | 40 | 16 | 40 | 60 |
| `WEAPON_BULLETS` | 1 | 1 | 3 | 1 |
| `WEAPON_SPREAD_DX` | 0 | 0 | 400 | 0 |
| `WEAPON_DAMAGE` | 10 | 10 | 10 | 40 |

`WEAPON_TICKS` 900: a picked-up weapon lasts this long. `PICKUP_W` 2400: pickup width. `ENEMY_GATE_NONE` 2147483647.

A strip takes `54000 / 90 = 600` ticks to reach the army; crossing the whole track takes `10000 / 140 ≈ 72` ticks.

## Data (`game/simulation/battle/*.gd`, orchestrator-owned types)

- **Soldiers are struct-of-arrays (ADR-0015).** `Troops` (`troops.gd`) holds one army: the allies, or one enemy group's soldiers. It has `team`, `group_id` (-1 for allies), and one `PackedInt32Array` per field, all the same length. Index `i` across the arrays is one soldier, and index order is slot order:
  - `id`: unique within the run and never reused
  - `x`, `z`, `hp`
  - `cd`: melee cooldown ticks
  - `slot`: formation index, where 0 is the front row
  - `tx`, `tz`: movement target
  - `foe`: melee partner's id, or -1
  - `kind`: enemy kind (`GRUNT` for allies)
  - `gate`: the last strip id this soldier crossed (ADR-0014). Allies start at 0; enemies start at `ENEMY_GATE_NONE`.
  - Methods: `size()`, `is_empty()`, `add(id, x, z, hp, kind = GRUNT, gate = team default) -> index` (target = position, `cd` 0, `foe` -1, `slot` = index), `truncate(n)` (drop from the end), `compact(keep: PackedByteArray)` (keep in order), `index_of(id)`, `any_dead()`, `row(i)` = `[id, x, z, hp, cd, slot, foe, kind, gate]`, `rows()`.
- `EnemyGroup` holds `id`, `x` (fixed center), `z` (front), `speed`, `engaged: bool`, `soldiers: Troops`, `wave` and `kind` (all its soldiers have this kind).
- **Bullets** are `Shots` (`shots.gd`): `PackedInt32Array` columns `id`, `x`, `z`, `z0` (spawn z), `owner`, `dmg`, kept in id order. Methods: `size()`, `is_empty()`, `add(id, x, z, owner, dmg) -> index` (`z0 = z`), `compact(keep)`, `row(i)` = `[id, x, z, z0, owner, dmg]`, `rows()`.
- **Hot-loop rule (measured: 2.6× faster, and correct).** Packed arrays are copy-on-write values. In a loop, copy each column you use into a typed local (`var xs: PackedInt32Array = t.x`), read and write the local, and assign every written column back (`t.x = xs`) before the function returns and before calling anything that reads that army. Never keep a column local across a call that changes the army's size.
- The removed `BSoldier` and `Bullet` classes have no replacement: there are no soldier objects. Code that needs "a soldier" uses (army, index), or the id.
- `GatePanel` holds `x0`, `x1`, `op` (`"add" | "sub" | "mul" | "div"`) and `n` (≥ 1; ≥ 2 for `mul` and `div`).
- `GateStrip` holds these fields:
  - `id`, `z`, `panels: Array[GatePanel]`
  - `ally_seen`, `enemy_seen: PackedInt32Array`: per panel, how many soldiers of that team have crossed it so far
  - `ally_crossed: bool`: some ally has crossed
  - `panel_index(x) -> int`
  - `wave`
- `BattleState` holds these fields:
  - `tick`, `seed`, `rng: Xorshift32`
  - `phase`: `"running" | "defeat"`
  - `wave`, `wave_tick`: ticks since the wave started; -1 during the gap
  - `gap_remaining`
  - `next_id`: for soldiers, groups, bullets and strips alike
  - `squad_x`, `target_x`: -1 means none
  - `allies: Troops`, kept in slot order
  - `groups: Array[EnemyGroup]`, kept sorted by id
  - `bullets: Shots`, kept in id order
  - `strips: Array[GateStrip]`, kept sorted by id
  - `pickups: Array[Pickup]`, kept sorted by id. `Pickup` (`pickup.gd`) holds `id`, `z`, `x0`, `x1`, `weapon`.
  - `weapon`, `weapon_ticks`: the army's weapon and the ticks it has left (0 with the rifle)
  - `kills`, `ally_losses`
  - `fixture_waves: Array`: fixture waves not yet started
  - `pending: Array[Dictionary]`: the current wave's not-yet-emitted events
  - `wave_group_ids: Array[int]`
  - `events: Array[Dictionary]`: this tick's events, cleared at the start of `step()`
  - Helpers: `new_id() -> int`, `emit(type, fields)`, `alive_enemy_count()`, `find_group(id)`, `remove_dead()`, `static clear_foes(t: Troops, gone_ids: Dictionary)` (sets `foe = -1` where the foe id is a key), `canonical() -> Dictionary`

## Formation

For `n` soldiers:
- `cols = clamp(ceil_sqrt(n * 3 / 2), 1, MAX_COLS)`, where `ceil_sqrt(v)` is the smallest integer `c` with `c * c >= v` and `ceil_sqrt(0) = 1`.
- Slot `i` is at `row = i / cols` and `col = i % cols`.
- Local x offset: `(2 * col - (cols - 1)) * HALF_SPACING`. When this is negative, compute it as `-(((cols - 1) - 2 * col) * HALF_SPACING)`.
- Ally slot target: `(squad_x + off_x, ALLY_FRONT_Z - row * SPACING)`.
- Enemy slot target: `(group.x + off_x, group.z + row * SPACING)`. For a group of kind `k`, every spacing in these formulas (`SPACING`, `HALF_SPACING`) is multiplied by `KIND_SIZE[k]`, so big enemies stand apart; `slot_offset(i, n, size = 1)` takes the multiplier.
- Formation half-width: `(cols - 1) * HALF_SPACING`.
- The squad center is clamped to `[half_w, TRACK_W - half_w]`, or `TRACK_W / 2` if `2 * half_w > TRACK_W`.
- `Formation.slot_offset(i: int, n: int) -> Vector2i` returns `(off_x, row * SPACING)` for slot `i` of `n`, and `Formation.cols_for(n)` returns `cols`. Waves and Gates use these to place new soldiers directly at their slot target, so nothing else repeats the formula.
- Order invariant: `allies` and each group's `soldiers` are always in slot order. Removal keeps order, and gate gains append at the end. `assign_slots` relies on this and renumbers by index with no sort.
- Slots are compact: after any change in membership, a team's soldiers are re-slotted `0..n-1`. Order is kept by the old slot, so survivors step forward and the front row stays full.

## Gates (per soldier, ADR-0014)

- A strip spans the track. With `k` panels (2 or 3), panel `j` covers `x0 = j * TRACK_W / k` to `x1 = (j + 1) * TRACK_W / k`. A soldier is under the panel whose `[x0, x1)` holds its x; `x < 0` counts as the first panel and `x >= TRACK_W` as the last.
- Each tick, strips move `z -= march_speed`. Then, for each strip in id order, crossings resolve for the allies, then for each group in id order.
- **Who crosses (once per strip and soldier).** An ally `i` crosses strip `S` when `S.z <= z[i]` and `gate[i] < S.id`. An enemy `i` crosses when `z[i] <= S.z` and `gate[i] > S.id`. Crossing sets `gate[i] = S.id`. Strips never pass each other, so allies meet strips in increasing id order and (faster) enemies in decreasing id order: one integer per soldier is enough.
- **Strip spawn:** every existing enemy with `z <= S.z` (already past the new strip) gets `gate = min(gate, S.id)`, so it never crosses `S`. Waves calls `Gates.on_strip_spawned(state, strip)` right after adding the strip.
- **Per panel, per army, per tick:** the crossers of panel `p`, in index order, are numbered `j = 0, 1, ...`. `seen` is the team's counter for `p` (`ally_seen[p]` or `enemy_seen[p]`, shared by all groups) before this tick; afterwards it grows by the crosser count.
  - `mul k`: each crosser in order gains `k - 1` clones, until the cap's room runs out.
  - `add n`: if `seen == 0`, `min(n, room)` newcomers join (once per strip and team).
  - `sub n`: crosser `j` is removed when `seen + j < n`.
  - `div k`: crosser `j` is removed when `(seen + j) % k != 0` (the first of every `k` stays).
- **Caps.** Allies: `cap = ARMY_CAP`. A group: `cap = min(KIND_GROUP_CAP[group.kind], before + max(0, MAX_ALIVE_ENEMIES - living enemies))` (`KIND_GROUP_CAP[GRUNT]` = `GROUP_CAP`). `room = max(0, cap - before)`, where `before` is the army's live size just before this panel applies. An army's panels apply in index order.
- **New soldiers** (clones, newcomers) get new ids and are appended (the next slots). They start at their crosser's position (newcomers at the first crosser's), with full HP for their kind (enemies `kind_hp(group kind, current wave)`; allies `ALLY_HP`), `cd = 0`, `foe = -1` and `gate = S.id`. So they count as having crossed `S` and every strip the army met before it, and a strip still sweeping the back rows never multiplies them again.
- **Removed soldiers** each emit `gate_loss` `{id, team}`, are not counted as kills or `ally_losses`, and free their melee partners (`foe = -1`). Removal keeps order (compact).
- **Event:** one `gate` per panel and army that had crossers this tick: `{strip, team, group (-1 for allies), panel, op, n, seen, crossers: [ids], added, removed: [ids], before, after, cap}`, with `after = before + added - removed.size()`. Clones and newcomers are not in `crossers`.
- `ally_crossed` becomes true when the first ally crosses. A group reduced to 0 is removed and emits `group_destroyed`. Allies reduced to 0 set the phase to `defeat`.
- **Despawn:** a strip is removed when `S.z < DESPAWN_Z` and `S.z < (lowest ally z) - SPACING`, so a deep army is fully swept first.

## Pickups (`Pickups`, `pickups.gd`, ADR-0016)

- Each tick (step 5b), every pickup moves `z -= march_speed`. A pickup resolves on the first tick its `z <= ALLY_FRONT_Z`: if any ally of the front row (index `< cols(allies.size())` in the current army, so a removal earlier in the same tick is accounted for; independent review 2026-12-20) has `x` in `[x0, x1)`, the army takes it: `weapon = pickup.weapon`, `weapon_ticks = WEAPON_TICKS`, and it emits `pickup` `{id, weapon, taken: true}`. Otherwise it emits `{id, weapon, taken: false}`. Either way the pickup is removed. A new pickup replaces the current weapon and restarts the timer.
## Melee

For each engaged group, in id order:
1. Take its front row: alive soldiers with `slot < cols(group)`, sorted by `(x, id)`.
2. Take the ally front row: alive allies with `slot < cols(allies)` and `foe == -1` (not already paired this tick), sorted by `(x, id)`.
3. Pair element `i` with element `i` for `i < min(len_a, len_b)`.
4. Pairs persist while both partners live. Pairing runs only for soldiers whose `foe` is -1 or whose partner died.
5. A paired soldier's target is `(mid_x, CONTACT_Z / 2 - MELEE_GAP)` for the ally and `(mid_x, CONTACT_Z / 2 + MELEE_GAP)` for the enemy, where `mid_x = (a.x + e.x) / 2`.
6. Attack: a paired soldier with `cd == 0` and `abs(dz) <= 2 * MELEE_GAP + SOLDIER_SPEED` to its partner deals its damage and sets `cd` to its attack interval (allies: `ALLY_DAMAGE` / `ALLY_ATTACK_INTERVAL`; an enemy: `KIND_DAMAGE[kind]` / `KIND_INTERVAL[kind]`), emitting `melee_hit`. Otherwise `cd` decreases toward 0.
7. Damage is applied immediately, in soldier id order, so a soldier at hp ≤ 0 deals no damage later in the same tick.

## Fire (always firing, v2)

- Weapon timer first: if `weapon_ticks > 0`, decrement it; when it reaches 0, `weapon = RIFLE`.
- Allies fire in id order, whether or not enemies are near: an ally in the front ranks (`slot < FIRE_ROWS * cols(allies)`, ADR-0017) with `foe == -1` fires when `(tick + id * 7) % WEAPON_INTERVAL[weapon] == 0`. A shot is `WEAPON_BULLETS[weapon]` bullets at `x + (b - (count - 1) / 2) * WEAPON_SPREAD_DX[weapon]` for `b = 0..count-1` (clamped to `[0, TRACK_W]`), at the ally's z, with `dmg = WEAPON_DAMAGE[weapon]`. Each bullet gets its own id and emits `shot` `{id, owner}`.
- A bullet moves `+BULLET_SPEED`. It then hits the first living enemy soldier, ordered by `(z, id)`, with `abs(dx) <= HIT_RADIUS + KIND_RADIUS[kind]` and z in `[z_before - ENEMY_MAX_SPEED, z_after]`. The hit deals the bullet's `dmg`, emits `hit` `{bullet, target}`, and removes the bullet. A bullet more than `FIRE_RANGE` from its spawn z is removed.
- Check a group's bounding box (widened by its kind's radius) before checking its soldiers.
## Tick order (`BattleWorld.step()`)

1. Clear `events`. If `phase == "defeat"`: `tick += 1` and return.
2. `Formation.move_squad`: move `squad_x` toward `target_x`, then clamp.
3. `Waves.update`: emit due events, which spawn groups and strips.
4. `Formation.march_groups`: clamp every group's center x to its formation half-width, as for the squad. Then, for each group that is not engaged, `z -= speed`. When `z <= CONTACT_Z`, set `z = CONTACT_Z` and `engaged = true`, and emit `engage`.
4b. (ADR-0021) A gunner group marches to `GUNNER_STAND_Z` (clamped there) and never engages. Once standing, it drifts by at most `GUNNER_DRIFT` per tick toward its post, `squad_x + GUNNER_OFFSET` (2200) when `x >= squad_x` and `squad_x - GUNNER_OFFSET` otherwise, before its x clamp. In a blitz game, an unengaged non-gunner group with `TRACK_STOP_Z < z <= TRACK_START_Z` evades first. Let `clear = army_half + group_half + EVADE_MARGIN`. If `|x - squad_x| < clear`, the group moves x by at most `KIND_TRACK_SPEED[kind]` toward `squad_x ± clear` on its own side (`dx >= 0` is the right side), or, when its own side would leave the track, toward that side's track edge. It never crosses the army. An engaged blitz group of a kind with `KIND_TRACK_SPEED > 0` moves x toward `squad_x` by at most `CLOSE_SPEED` (60) per tick.
5. `Gates.update`: move strips, resolve per-soldier crossings, despawn swept strips.
5b. `Pickups.update`: move pickups and resolve the ones that reached the army.
6. `Formation.assign_slots`: re-slot and set `tx`, `tz` for everyone.
7. `Melee.update`: pair, override targets for paired soldiers, attack.
8. `Formation.move_soldiers`: move each soldier toward `(tx, tz)` by at most `SOLDIER_SPEED` per axis.
9. `Fire.update`: count down `weapon_ticks`; fire; count down `frenzy_ticks` (emits `frenzy_end` at 0); move bullets, hit, despawn.
9b. `Shells.update` (ADR-0021): advance shells in id order (fuse down, emitting `shell_launch` at 0; else fly and burst), then standing gunners aim. Damage only lowers hp.
10. `BattleState.remove_dead`: the only place soldiers leave because of damage.
    - Every soldier with `hp <= 0` is removed exactly once and emits `kill` (`{"id", "team"}`).
    - Enemy kills add to `kills`, ally deaths add to `ally_losses`, and empty groups emit `group_destroyed`.
    - Partners of the dead get `foe = -1`.
    - The phase becomes `defeat` when no allies remain.
11. `Waves.check_clear`: the wave is cleared when all its events have been emitted and no group from it survives. It emits `wave_cleared` and starts the gap.
12. `tick += 1`.

## Waves (`Waves`)

- A wave is `{"events": [...]}`; `t` counts ticks from the wave's start. Event kinds:
  - `{"t", "kind": "group", "count", "x", "speed", "enemy": "grunt" | "brute" | "giant" | "boss"}` (`enemy` defaults to grunt). The group gets that `kind`; its soldiers get `kind_hp(kind, wave) = KIND_HP[kind] * (100 + HP_GROWTH_PCT * max(wave - 1, 0)) / 100` for the current wave (ADR-0020; waves 0-1 and every single-wave fixture get exactly `KIND_HP`); formation offsets use `KIND_SIZE`. Emits `group_spawn` `{id, count, x}`.
  - `{"t", "kind": "strip", "panels": [[op, n], ...]}`. Emits `strip_spawn` `{id}`.
  - `{"t", "kind": "pickup", "x", "weapon": "rapid" | "spread" | "heavy"}`: spawns a `Pickup` at `STRIP_SPAWN_Z` centred on `x`. Emits `pickup_spawn` `{id, weapon}` (weapon as its index).
- At wave start, pending events are stable-sorted by `t` (equal `t` keep their listed order). Emission (ADR-0013): each tick, pending events with `t <= wave_tick` are emitted in pending order. A due group that would take the living enemies above `MAX_ALIVE_ENEMIES` stays pending, and every later group waits behind it. A due strip waits while the newest live strip has `z > STRIP_SPAWN_Z - STRIP_MIN_GAP`, and later strips wait behind it. Pickups never wait. A wave cannot clear while any event is pending.
- Fixture waves run first; then waves are generated from the RNG.
- Generated wave `w` (0-based). Draw every value with `rng.next() % range`, in exactly this order:
  1. `budget = 8 + 6 * w + 3 * w * w + rng % 4 + army * (1 + w) / ARMY_BUDGET_DIV` grunts, where `army` is the ally count when the wave starts (ADR-0020), in `max(1 + rng % min(3, 1 + w / 2), ceil(budget / GROUP_CAP))` grunt groups of near-equal size (the first `budget % count` groups get one extra). Each grunt group draws `x = 1500 + rng % 7001`, `speed = 130 + rng % 21`, `t = lead + group_index * (40 + rng % 41)`, with `lead = GROUP_LEAD` in waves 0 and 1, else 0.
  2. Brutes, from wave 2: one group of `min(12, w - 1)` brutes, `x = 1500 + rng % 7001`, `speed = KIND_SPEED[BRUTE]`, `t = 60`.
  3. Giants, from wave 5: one group of `min(6, (w - 2) / 3)` giants, `x = 1500 + rng % 7001`, `speed = KIND_SPEED[GIANT]`, `t = 100`.
  4. A boss on every 5th wave (`w % 5 == 4`): one group of 1 boss, `x = 5000` (no draw), `speed = KIND_SPEED[BOSS]`, `t = 140`.
  5. Strips: `2 + min(2, w / 2)` strips at `t = 20 + strip_index * 80`, with 2 panels in waves 0-1 and 3 after. Per strip: draw `panel_count - 1` good panels in order, then one bad panel, then its insert index `rng % panel_count`. A good panel draws `r = rng % 10`; if `r < 6` or the strip already has a `mul`: `add (3 + 2 * w + rng % (8 + 2 * w))`, else `mul (2 + m3)` where `m3 = rng % 2` is always drawn but only used from wave `MUL3_WAVE` (before it every mul is ×2). The bad panel draws `r = rng % 3`: `r == 0`: `sub (3 + w + rng % (5 + w) + army / SUB_ARMY_DIV)` from wave 1, and `div 2` in wave 0 (the draw still happens); `r == 1`: `div 2`; `r == 2`: `div 3` from wave 4, else `div 2`.
  6. A pickup from wave 1: `t = 60`, `weapon = ["rapid", "spread", "heavy"][rng % 3]`, then `x = 1500 + rng % 7001`.
- A wave starts when `gap_remaining` hits 0. After `reset`, wave 0 starts on the first tick.

## API

```gdscript
class_name BattleWorld extends RefCounted
var state: BattleState
func reset(seed: int, fixture: Dictionary = {}) -> void   # fixture keys: "allies": int 1..ARMY_CAP, "squad_x": int, "waves": Array (format above), "march_speed": int 30..300 (ADR-0019; default GATE_SPEED with waves, GEN_MARCH_SPEED without; serialised in canonical state only when != GATE_SPEED)
func set_target_x(target_x: int) -> void                  # -1 clears; clamped to [0, TRACK_W]
func step() -> Array[Dictionary]                          # copy of this tick's events
func canonical() -> Dictionary
func state_hash() -> String                               # sha256 of JSON.stringify(canonical(), "", true)
static func parse_fixture(value: Variant) -> Dictionary   # {"fixture": Dictionary} or {"error": String}; used by the bridge
```

Canonical state (schema 4, keys exactly these):
- `schema`, `tick`, `seed`, `rng`, `phase`, `wave`, `wave_tick`, `gap_remaining`, `next_id`, `squad_x`, `target_x`, `kills`, `ally_losses`, `weapon`, `weapon_ticks`
- `allies`: `[[id, x, z, hp, cd, slot, foe, kind, gate], ...]` in slot order
- `groups`: `[{"id", "x", "z", "speed", "engaged", "wave", "kind", "soldiers": [[id, x, z, hp, cd, slot, foe, kind, gate], ...]}]`
- `bullets`: `[[id, x, z, z0, owner, dmg], ...]`
- `pickups`: `[[id, z, x0, x1, weapon], ...]`
- `strips`: `[{"id", "z", "wave", "ally_crossed", "ally_seen", "enemy_seen", "panels": [[x0, x1, op, n], ...]}]`
- `pending`, `fixture_waves`, `wave_group_ids`

Events are `{"type", "tick", ...}`:

| Type | Extra fields |
|---|---|
| `wave_start` | `wave` |
| `group_spawn` | `id`, `count`, `x` |
| `strip_spawn` | `id` |
| `pickup_spawn` | `id`, `weapon` |
| `pickup` | `id`, `weapon`, `taken` |
| `engage` | `group` |
| `gate` | `strip`, `team`, `group`, `panel`, `op`, `n`, `seen`, `crossers` (ids), `added`, `removed` (ids), `before`, `after`, `cap` (see "Gates") |
| `gate_loss` | `id`, `team` |
| `shot` | `id`, `owner` |
| `hit` | `bullet`, `target` |
| `melee_hit` | `attacker`, `target` |
| `kill` | `id`, `team` |
| `group_destroyed` | `group` |
| `wave_cleared` | `wave` |
| `defeat` | none |

## Scene API (`game/scenes/battle.tscn`, `battle.gd`; `poc.tscn` has the same shape)

```gdscript
var world                       # BattleWorld here, PocWorld in poc.tscn
var input_controller: InputController
var harness_mode: bool = false  # true: no self-ticking, no start screen; ticks only via advance_ticks
func advance_ticks(n: int) -> Array[Dictionary]
func restart(new_seed: int = -1) -> void
func observation() -> Dictionary
```

`InputController` is reused unchanged: `target_x` is in `[0, 10000]`, which matches `TRACK_W`. The bridge validates fixtures with `world.parse_fixture`, so each scene owns its own fixture rules.

Battle observation (what the player can see; normalized and rounded to 4 decimals):
- Top level: `tick`, `viewport`, `phase`, `wave`, `kills`, `ally_losses`, `over` (`phase == "defeat"`).
- `allies`: `{"count", "x": squad_x / TRACK_W, "half_width": half_w / TRACK_W}`.
- `groups`: `[{"id", "count", "x", "z": z / SPAWN_Z, "engaged"}]`.
- `strips`: `[{"id", "z": z / SPAWN_Z, "panels": [{"x0", "x1", "op", "n"}], "ally_crossed"}]`.

## View (`game/view3d/`)

- World → view: `X = (x - 5000) / 1000.0` m and `Z = -z / 1000.0` m, so the enemy side is `-Z`, with `Y` up.
- Every view node has `func bind(world: BattleWorld) -> void` and `func refresh(events: Array[Dictionary]) -> void`. `refresh` runs once per rendered frame after the scene steps. Views must not mutate state.
- Crowds use one `MultiMesh` per team, with procedural stick meshes animated in a vertex shader. The reference is `spikes/3d-crowd/`.
  - Instance custom data: `x` = phase, `y` = attack (1 when `foe >= 0`), `z` = hit flash.
  - Write `multimesh.buffer` in bulk. Do not loop over `set_instance_transform` per soldier.
- Displayed counts always come from the state (`allies.size()`, `group.soldiers.size()`).
- Parts. Each is one script with no `.tscn`; the preview and `battle.tscn` instantiate it with `new()`.
  - `res://view3d/arena_view.gd`: `class_name ArenaView extends Node3D`. Owns the track, ground scroll, sky and fog (`WorldEnvironment`), lights, and the current `Camera3D` (chase camera).
    - Portrait framing: the ally front row sits in the lower third of a 540×960 view, enemies are visible from `z ≤ 40000`, and the track's edges are visible at the ally line.
    - The camera follows `squad_x` gently, with at most 30% of the x offset.
  - `res://view3d/crowd_view.gd`: `class_name CrowdView extends Node3D`. Owns the ally and enemy MultiMeshes, bullets (a third MultiMesh), and short capped death effects driven by `kill` events. At most 64 dying figures at once.
    - Team colors: allies `#2f7dff`, enemies `#ff3b3b`.
  - `res://view3d/gate_view.gd`: `class_name GateView extends Node3D`. Owns the gate strips: translucent panels colored by op (add/mul green-blue, sub/div red-orange), a `Label3D` reading `+12`, `-8`, `×2` or `÷2`, and a brief flash on a `gate` event.
    - It also owns the count bubbles: a `Label3D` above the ally squad and above each enemy group, showing that crowd's exact count.
  - `res://view3d/hud.gd`: `class_name Hud extends CanvasLayer`. Shows the wave number and kills at the top, inside the safe area (`DisplayServer.get_display_safe_area()`).
    - Screens: `show_screen("start" | "playing" | "result")`, with result showing the wave reached and kills.
    - Signals `start_pressed` and `retry_pressed`. Buttons are at least 120×56 px.
    - Node names used by tests: `WaveLabel`, `KillsLabel`, `StartButton`, `RetryButton`, `ResultLabel`.

## View v2 (plan-3d-v2 items 1, 7, 8, 10, 11, 12)

- **Arena** (`ArenaView`): no lane lines (the owner read them as a guitar fretboard). A road surface with texture but no stripes, low walls or curbs along both edges, and terrain beside the road. Side scenery (trees, rocks, fences, small houses) repeats in segments and scrolls toward the camera at the strip speed: offset `= tick * march_speed / 1000.0` m, so a screenshot at a given tick is reproducible. Clouds drift across the sky. The camera sees farther: enemies are visible from `z ≤ 60000`, with fog starting beyond that. The ally front row stays in the lower third of a 540×960 view. Scenery uses MultiMesh or a few merged meshes: at most 30 extra draw calls.
- **Crowds** (`CrowdView`): each enemy is scaled by `KIND_SIZE[kind]`; big kinds (brute and up) get a darker, armoured tint and a small health bar above them (hp / `KIND_HP[kind]`), drawn in bulk (no node per enemy). Bullets read as bright tracers, coloured by damage (heavy rounds bigger and orange). `hit` events spawn short impact sparks from a capped pool (at most 96 alive). There is no per-frame allocation.
- **Badges and gates** (`GateView`): the dark count plates are gone. Each army has one small team-coloured badge (allies `#2f7dff`, enemies `#ff3b3b`) with a stick-figure glyph and the exact count. The ally badge sits just behind the army's rear centre; enemy badges sit above a group's rear and show only for groups with `z ≤ 40000`. Gate feedback on each ally `gate` event: the panel flashes and pops (brief scale-up), and floating text in the op's colour (`+12`, `×2`, `−8`, `÷2`, or the actual change such as `+37`) rises from the crossers. Enemy `gate` events get a smaller red version. Pickups render as glowing pads on the road with the weapon's icon and name, moving with their `z`.
- **HUD** (`Hud`): the top bar adds the ally count with a stick glyph, and the current weapon (name, plus a draining bar while `weapon_ticks > 0`). An ally gate toast shows `×2 → 96` (the op, then the army's new size) for about 1.2 s; several gates in a short time stack. A boss health bar shows across the top while a boss lives. Node names used by tests: `ArmyLabel`, `WeaponLabel`, `GateToast`, `BossBar` (plus the v1 names).
- Every number shown comes from state or this frame's events.

## File ownership (v2 wave D: views)

| Path | Owner |
|---|---|
| `game/view3d/arena_view.gd`, `game/view3d/arena_*.gdshader` (and new `arena_*` files) | worker `v2-arena` |
| `game/view3d/crowd_view.gd`, `game/view3d/stick*`, `game/tests/test_crowd_view.gd` | worker `v2-crowd` |
| `game/view3d/gate_view.gd`, `game/tests/test_gate_view.gd` | worker `v2-gateview` |
| `game/view3d/hud.gd`, `game/tests/test_hud.gd` | worker `v2-hud` |

## File ownership (v2 wave C: rules, ADR-0014/0016)

| Path | Owner |
|---|---|
| `rules.gd`, `troops.gd`, `shots.gd`, `pickup.gd`, `gate_strip.gd`, `battle_state.gd`, `enemy_group.gd`, `battle_world.gd`, `game/dev/*`, `game/scenes/battle.*`, `game/tests/test_battle_world.gd`, `examples/scenarios/battle_*.json`, docs | orchestrator |
| `fire.gd`, `game/tests/test_fire.gd` | worker `v2-fire` |
| `gates.gd`, `game/tests/test_gates.gd` | worker `v2-gates` |
| `waves.gd`, `formation.gd`, `game/tests/test_waves.gd`, `game/tests/test_formation.gd` | worker `v2-waves` |
| `melee.gd`, `pickups.gd`, `game/tests/test_melee.gd`, `game/tests/test_pickups.gd` (new) | worker `v2-melee` |
| `game/input/input_controller.gd`, `game/tests/test_input_controller.gd` | worker `v2-input` |
| `harness/battle_scenario.py`, `harness/protocol.py`, `harness/battle_text.py`, `harness/tests/test_battle_scenario.py` | worker `v2-oracle` |

## File ownership (v2 wave B: struct-of-arrays, ADR-0015)

| Path | Owner |
|---|---|
| `troops.gd`, `shots.gd`, `battle_state.gd`, `enemy_group.gd`, `battle_world.gd`, `game/dev/*`, `game/scenes/battle.*`, `game/tests/test_battle_world.gd`, docs | orchestrator |
| `formation.gd`, `game/tests/test_formation.gd` | worker `soa-formation` |
| `melee.gd`, `game/tests/test_melee.gd` | worker `soa-melee` |
| `fire.gd`, `game/tests/test_fire.gd` | worker `soa-fire` |
| `gates.gd`, `waves.gd`, `game/tests/test_gates.gd`, `game/tests/test_waves.gd` | worker `soa-gates` |
| `game/view3d/crowd_view.gd`, `game/view3d/gate_view.gd`, `game/tests/test_crowd_view.gd`, `game/tests/test_gate_view.gd` | worker `soa-views` |

## File ownership (wave 1)

| Path | Owner |
|---|---|
| `docs/**`, `game/project.godot`, `Makefile`, `harness/protocol.py`, `game/simulation/battle/{rules,soldier,enemy_group,bullet,gate_panel,gate_strip,battle_state,battle_world}.gd`, `game/dev/view_preview.*`, `game/scenes/battle.*` | orchestrator |
| `game/simulation/battle/formation.gd`, `game/tests/test_formation.gd` | worker `formation` |
| `game/simulation/battle/fire.gd`, `game/tests/test_fire.gd` | worker `fire` |
| `game/simulation/battle/melee.gd`, `game/tests/test_melee.gd` | worker `melee` |
| `game/simulation/battle/gates.gd`, `game/tests/test_gates.gd` | worker `gates` |
| `game/simulation/battle/waves.gd`, `game/tests/test_waves.gd` | worker `waves` |
| `game/view3d/crowd_*`, `game/view3d/stick*` | worker `crowd` |
| `game/view3d/arena*`, `game/view3d/camera*` | worker `arena` |
| `game/view3d/gate_view*`, `game/view3d/hud*` | worker `hud` |
| `game/dev/harness_server.gd`, `game/simulation/poc_world.gd` (only `parse_fixture`), `harness/tests/test_godot_native.py` | worker `bridge` |

Commands: `make test-gd`, or one file with `.tools/godot/4.7.2/godot --headless --path game -s res://tests/run_tests.gd -- --filter=<substring>`. The view preview: `xvfb-run -a -s '-screen 0 1280x1024x24' .tools/godot/4.7.2/godot --path game --resolution 540x960 res://dev/view_preview.tscn -- --shot=<abs path under artifacts/> --ticks=<n>`.

## Blitz (ADR-0021)

[ADR-0021](../adr/0021-blitz-rules.md) is the source for every rule below; the code is in `shells.gd`, `gates.gd`, `gate_strip.gd`, `gate_panel.gd`, `formation.gd`, `fire.gd` and `waves.gd`.

- **`state.blitz`:** true for a generated game (no fixture `waves`), or a fixture `"blitz": true`. Blitz turns on the march ramp, relative enemy speed, evasion, streak, sabotage and FRENZY. Canonical adds `blitz`, `streak` and `frenzy_ticks` only when blitz.
- **Gunners and shells:** the constants are `GUNNER_STAND_Z` 22000, `GUNNER_DRIFT` 20, `GUNNER_OFFSET` 2200, `GUNNER_INTERVAL` 180, `MAX_SHELLS` 8, `SHELL_FUSE` 30, `SHELL_SPEED` 260, `BLAST_R` 480, `BLAST_DEPTH` 900 and `SHELL_DMG` 30.
  - `state.shells` (`ShellList`) has rows `[id, x, z, fuse, owner]`. They appear in canonical `shells` only when non-empty.
  - **Aim:** a standing, living gunner (`hp > 0`; groups in order, soldiers in index order) aims when `(tick + id * 7) % GUNNER_INTERVAL == 0` and fewer than `MAX_SHELLS` exist. The shell takes a new id, its lane is `x = squad_x` at aim time and its z is the gunner's, and it emits `shell_aim` `{id, x, z, owner, from_x}`.
  - **Cancel:** a shell still aiming (`fuse > 0`) whose gunner is no longer alive is removed with `shell_cancel` `{id}`.
  - **Launch and flight:** the fuse counts down and emits `shell_launch` `{id}` at 0. A launched shell moves `-SHELL_SPEED` per tick.
  - **Burst:** at `z <= ALLY_FRONT_Z` the shell bursts. Every ally with `abs(x - shell.x) <= BLAST_R` and `z >= ALLY_FRONT_Z - BLAST_DEPTH` loses `SHELL_DMG`. It emits `shell_burst` `{id, x, hits}` and is removed.
- **Strip options:** a strip event may carry `"slide": [amp 0..2000, period 20..600]`. A panel may be an object:
  - `{"op", "n", "alt": [op, n], "flip": 10..600, "flip_offset": 0..1200}` for a flip panel;
  - `{"op", "n", "golden": true}` for a golden panel.

  `GateStrip` keeps `spawn_tick`, `slide_amp`, `slide_period`, `ally_cross_tick` and `sabotaged`. Canonical adds `spawn_tick`, `ally_cross_tick` and `slide` when the strip has slide or a flip panel, and `sabotaged` when true. A panel row gains a trailing object only when it is a flip or golden panel.
  - **Slide:** `offset_at(tick)` uses `age = (ally_cross_tick if >= 0 else tick) - spawn_tick`, `p = age % period`, `half = period / 2`, `v = min(p < half ? p : period - p, half)`, and gives `offset = -amp + 2 * amp * v / half`. Crossings use `panel_index(x - offset)`.
  - **Flip:** the op in force is `op` when `((age + flip_offset) / flip) % 2 == 0`, otherwise `alt`. Allies use `ally_cross_tick`, set on the tick of a strip's first ally crossing; enemies use the current tick. `gate` events carry the op and n actually applied.
  - **Golden:** the first team to cross claims the panel and emits `gate_claim` `{strip, panel, team}`. For the other team it applies nothing: the `gate` event has `"shattered": true`, `added` 0 and no removals.
- **Streak and FRENZY (blitz):**
  - **Judging:** on the tick of a strip's first ally crossing, the panel with the most crossers decides. A tie goes to `panel_index_at(squad_x)` if it is among the tied panels, otherwise to the lowest index.
  - **Good op (add or mul):** while `frenzy_ticks == 0`, `streak += 1` and `streak` `{streak}` is emitted. At `FRENZY_STREAK` (4), the streak resets to 0, `frenzy_ticks = FRENZY_TICKS` (240), and `frenzy` `{ticks}` is emitted.
  - **Bad op:** resets the streak, emitting `streak` `{streak: 0}` only if it was above 0.
  - **Sabotage:** `strip.sab_track[group]` holds `[size at the group's first crossing of the strip, soldiers lost to sub/div there]`, summed over all rows. When `lost * 4 >= size` (once per strip), it emits `gate_sabotage` `{strip, group, removed: lost}` and credits the streak. Canonical has `sab_track` rows `[group, size, lost]` when non-empty.
  - **Stolen golden:** if the judged panel is golden and claimed by the enemy, it neither credits nor resets the streak.
  - **During FRENZY:** the fire interval is `max(1, interval * 3 / 4)`, bullet damage is `dmg * 3 / 2`, and the squad moves at `FRENZY_SQUAD_SPEED`. `Fire.update` fires first and then counts `frenzy_ticks` down, so exactly `FRENZY_TICKS` ticks of fire are buffed, starting with the trigger tick. `frenzy_end` comes `FRENZY_TICKS - 1` ticks after `frenzy`.
- **Generated blitz waves:**
  - **March:** at each generated wave start, `march_speed = min(MARCH_START 150 + MARCH_RAMP 10 * w, MARCH_MAX 250)`.
  - **Group speed:** `min(march_speed + KIND_REL_SPEED[kind], ENEMY_MAX_SPEED)`; grunts draw `30 + rng % 26` instead.
  - **Strips:** `3 + min(3, w / 2)` strips, every `max(52, 84 - 3w)` ticks. Gunners from wave 2 (`min(4, 1 + w / 3)` at t 80).
  - **Bad panels:** from wave 4, a 1-in-3 chance that the second good panel becomes `sub`, never on the flip or golden strip.
  - **Flip and golden:** from wave 2, one flip panel per wave; golden with a 1-in-2 chance on the next strip.
  - **Slide:** from wave 3, a 1-in-2 chance per strip.
  - The authoritative draw order is `Waves._generate`.

## Crossroads (ADR-0022)

[ADR-0022](../adr/0022-crossroads-clash-forks.md) is the source; code in `clash.gd`, `route_fork.gd`, `formation.gd`, `waves.gd`, `gates.gd`, `pickups.gd`, `battle_state.gd`. Blitz games only; plain fixtures are unchanged.

- **Clash (tick step 7b, `Clash.update`, after Melee):** while any group is engaged, `clash_ally_pool += living allies * CLASH_ALLY` (30 since ADR-0023, was 25; x3/2 in FRENZY) and `clash_enemy_pool += sum over engaged living enemy soldiers of KIND_CLASH[kind]` ([10, 50, 120, 400, 0, 18, 0]), in centi-hp. The ally pool damages engaged groups in group order, each soldier in index (slot) order, `min(pool / 100, hp)` at a time; the enemy pool damages allies the same way. Remainders carry; an ally pool left over after every engaged enemy took damage is dropped; with no engaged group both pools reset to 0. Canonical `clash_pool: [ally, enemy]` only when either is non-zero.
- **The road stops:** `state.clashing()` is true while a blitz group is engaged; `state.road_speed()` is 0 then, else `march_speed`. While clashing `Gates.update` and `Pickups.update` return at once (parked strips and pickups neither move nor resolve). `Waves.update` returns at once while clashing (no fork motion, gap countdown, spawning or `wave_tick`). Groups keep marching. **View: scroll the road and scenery by `road_speed()`, not `march_speed`.**
- **Merge (step 4):** the earliest already-engaged group is the host. A blitz group that reaches `CONTACT_Z` while a host exists is engaged and merged into it at the end of step 4 (`Clash.merge`): soldiers appended with id, x, z, hp, cd, foe, kind, gate kept; the host takes the joiner's kind when its `KIND_SIZE` is larger; the host joins `wave_group_ids` if the joiner was in it; the joiner leaves `groups`. Emits `merge {into, from, count}` instead of `engage`. A group may hold mixed soldier kinds: draw each soldier by `soldiers.kind[i]`.
- **Forks:** `state.forks` (generated blitz games, or fixture `"forks": true`). Once a wave has emitted all its events and no fork or picked route exists, and no strip is too close (`_strip_too_close`), a `RouteFork` spawns at `STRIP_SPAWN_Z` with 2 distinct routes (3 when `wave + 1 >= FORK_THREE_WAVE` 4), drawn by `rng`, emitting `fork_spawn {id, routes}`. The fork moves by `march_speed` inside `Waves.update`; at `z <= ALLY_FRONT_Z` the route at `state.fork_index()` is taken: signs are drawn in equal widths over the track, but the choice maps the army's playable range `[half_w, TRACK_W - half_w]` (`half_w = (cols - 1) * HALF_SPACING`) onto them, `clamp((squad_x - half_w) * k / (TRACK_W - 2 half_w), 0, k - 1)`; views highlight `fork_index()`: `state.route = routes[i]`, `route {id, route, index}`, fork removed. The next wave does not start while a fork is on the road; if a wave clears before its fork spawned, the gap spawns it (spaced like a strip) and waits. At wave start `wave_route = route`, `route = -1`. Canonical (forks games) adds `forks`, `route`, `wave_route`, and `fork: [id, z, routes]` while one exists.
- **Routes** (`ROUTE_NAMES` safe, rich, armory, ambush, bounty), applied by `_generate` to the wave they start (rebalanced after the agy review):
  - budget x `ROUTE_BUDGET_PCT` [65, 125, 75, 145, 70] %;
  - SAFE: one strip fewer, no regular gunner group, no mul, flip or golden, every bad panel is `sub 2 + w`;
  - RICH: one more strip, every strip slides, always a golden panel;
  - ARMORY: brutes doubled (and present from wave 0), plus a heavy or spread pickup at t 20 lasting `ARMORY_WEAPON_TICKS` 1800 (`Pickup.ticks`; canonical pickup row gains a 6th value only when not `WEAPON_TICKS`);
  - AMBUSH: an extra gunner group at t 40 (`min(4, 2 + w / 3)`), always a golden panel, and the wave opens in FRENZY (`frenzy_ticks = FRENZY_TICKS * 3 / 2`, `frenzy` event, streak 0);
  - BOUNTY: one bounty target at t 30, x 5000 (brute before wave 3, giant before wave 6, then boss), event flag `"bounty": true`. `state.bounty_id` is its soldier id; when it dies `remove_dead` adds `min(max(BOUNTY_ALLIES 25, allies / 3), ARMY_CAP - allies)` allies at the back (`squad_x`, last ally's z and gate), starts FRENZY (`FRENZY_TICKS`, `frenzy` event) and emits `bounty {allies}`; a bounty target removed by a sub/div gate pays the same way (`pay_bounty`). Canonical `bounty_id` only when set.
  - Player hints: SAFE "fewer foes, soft gates"; RICH "moving gates, gold, more foes"; ARMORY "long big gun, brutes"; AMBUSH "gunners! opens in FRENZY"; BOUNTY "slay the boss: recruits".
- **Review fixes:** allies with `hp <= 0` never fire (clash kills happen before Fire). An engaged blitz group closes on `squad_x` at `CLOSE_SPEED` 120 (was 60) when `mixed` or its kind has `KIND_TRACK_SPEED > 0`.
- **Merged groups:** `EnemyGroup.mixed` (canonical `mixed: true`) after merging different kinds; `hit_kind()` is the widest-radius soldier kind (fire boxes). The host only takes a bigger `KIND_SIZE` when `2 * (cols - 1) * HALF_SPACING * size <= TRACK_W - 800`. Boss bars / boss checks must look at `soldiers.kind[i]`, not `group.kind`.
- **Balance (ADR-0022):** `HP_GROWTH_PCT` 10 (was 15); the army budget term is `army * (1 + min(w, ARMY_BUDGET_WAVES 5)) / 8`; base budget `4 + 8w + 3w²`; in blitz an enemy of a non-grunt kind crossing an add gate gains `n * 30 / KIND_HP[kind]` soldiers (a brute through +17 gains 1).

## File ownership (v6 Crossroads)

- Orchestrator: everything under `game/simulation/`, this contract, ADR-0022, `test_crossroads.gd`, `test_battle_world.gd`.
- Workers: per their brief only.

## Feel (ADR-0023)

[ADR-0023](../adr/0023-feel-stable-crowd-branch-roads.md). Blitz/forks games only unless noted.

- **Branch roads:** at the fork crossing the army enters the branch of the sign it took: `state.branch` (index),
  `state.branch_k` (2 or 3), `state.branch_z = BRANCH_LEN` (75000), event `branch {index, k}`. `branch_z` moves down by
  `march_speed` each tick in `Waves.update` (so not while clashing); at `<= 0` the branch ends (`branch_end`, branch -1).
  Canonical `branch: [index, k, z, run]` while in one (`branch_run`: distance marched since entering, so the split point is `branch_run` behind the army front and the rejoin `branch_z` ahead). `BattleState.ally_cols()` is the ally formation's columns:
  `min(cols_for(n), branch_cols(k))` in a branch (`branch_cols(k) = (TRACK_W / k - BRANCH_MEDIAN_W 1200 - BRANCH_MARGIN 200) / BRANCH_COL_SPACING 300 + 1`),
  else `cols_for(n)`; every ally-columns use (slots, fire rows, melee front, pickups, squad clamp, evasion, observation
  half width) uses it. In a branch the army packs shoulder to shoulder: `ally_col_sp()` = BRANCH_COL_SPACING 300 (else SPACING), `ally_half_w() = (ally_cols() - 1) * ally_col_sp() / 2`; blitz ally rows compress: `ally_row_sp() = clamp(MAX_ARMY_DEPTH 13500 / rows, ROW_SP_MIN 160, SPACING)`; firepower stays `FIRE_ROWS * cols_for(n)` (a squeezed column keeps its guns). In a branch `squad_x` is clamped inside the branch road `BattleState.branch_span(i, k)` (`[i*W/k, (i+1)*W/k)` minus
  half a `BRANCH_MEDIAN_W` at each inner border: nobody stands on a median). `BRANCH_LEN` is 75000; while a fork exists `branch_z = min(branch_z, fork.z - BRANCH_REJOIN_GAP 8000)`, so a branch always rejoins before the next fork. A strip or pickup spawned while `branch_z >= STRIP_SPAWN_Z + BRANCH_STRIP_SLACK 2000` is built on the branch road: the strip's panels divide `branch_span` (no slide), soldiers outside a narrow strip's span pass it untouched (`panel_index` -1, their gate still marks it crossed); the pickup's centre is clamped into the span (centred when the span is narrower than PICKUP_W). Observation `branch_z` (normalized by SPAWN_Z) or null.
  **View:** the road splits at the fork's z into k branch roads separated by grass medians that run `BRANCH_LEN` from
  the fork z; after crossing, the medians keep scrolling with the road until `branch_z` reaches 0 (the rejoin point is
  `branch_z` ahead of the army front). Views use `state.ally_cols()` for ally columns.
- **Stable spots:** in blitz, removals (deaths in `remove_dead`, gate sub/div) use `Troops.compact_cols(keep, cols)`
  (cols = `ally_cols()` for allies, `cols_for(n_before)` for a group): each column (`index % cols`) closes up forward
  in order; columns longer than the new even layout give their back-most soldiers (highest old index first) to the
  short columns' tails. Returns old->new index (Gates remaps its crossers with it). Plain games keep `compact`.
  Ally fire in blitz walks indices `0..fire_count` (ids are not in index order).
- **Rows and flow:** blitz ally row spacing `ally_row_sp() = clamp(MAX_ARMY_DEPTH 13500 / rows, ROW_SP_MIN 160, SPACING)`.
  Blitz allies step sideways at most `max(FLOW_MIN 130, SOLDIER_SPEED - row * FLOW_DROP 8)` per tick (row =
  index / ally_cols()); forward/back and enemy steps are unchanged.
- **SHIELD (kind 5):** hp 90, size 2, radius 250, never evades (track speed 0), clash 18, cap 16. Bullets deal
  `armor`% (`Shots.armor`, per weapon `WEAPON_SHIELD_PCT`; 0 = half), min 1: rifle/rapid/spread half,
  heavy/laser/rocket full. Generated from wave 4 (not on SAFE): `3 + 2 * (w - 4)` at t 30.
- **BOMBER (kind 6):** hp 50, size 2, rel speed 65, cap 6, clash 0, never engages or merges. `march_groups` steers it
  `BOMBER_STEER 50`/tick toward `squad_x` and moves it down by its speed; at `CONTACT_Z` `Clash.blast`: every living
  bomber hits allies with `|x - bx| <= BOMB_R 650` and `z >= ALLY_FRONT_Z - BOMB_DEPTH 1350` for `BOMB_DMG 30`, dies,
  event `bomb {group, x, hits}`. Shot down above CONTACT_Z: `remove_dead` first chains it: `BOMB_CHAIN_DMG 60` to
  every living enemy within `BOMB_CHAIN_R 900` (x and z), event `bomb_chain {x, z, hits}` (one pass).
  Generated from wave 3: `1 + w / 3` at t 50..109.
- **Weapons:** LASER (4): interval 32, dmg 12, `pierce` 3: after a hit the bullet keeps going (its z jumps past the
  target + ENEMY_MAX_SPEED + 1, so it never hits that soldier again). ROCKET (5): interval 72, dmg 35, `splash` 20 to
  the hit group's other living soldiers within `SPLASH_R 950` (x and z), event `splash {x, z, hits}`.
  `Shots` gains `pierce`, `splash`, `armor` columns; a canonical bullet row gains `[pierce, splash, armor]` only when
  any is non-zero. Pickups and ARMORY draw from rapid/spread/heavy/laser/rocket (ARMORY: heavy/spread/laser/rocket).
