# 3D battle contract (v1, canonical schema 3)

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
| `MAX_COLS` | 18 | widest formation |
| `SQUAD_SPEED` | 140 | max ally squad-center x move per tick |
| `SOLDIER_SPEED` | 200 | max soldier move per tick on each axis toward its target |
| `ARMY_CAP` | 300 | most allies; gate results are capped here |
| `GROUP_CAP` | 200 | most soldiers in one enemy group |
| `START_ALLIES` | 5 | allies after reset (unless the fixture says otherwise) |
| `START_X` | 5000 | squad center after reset |
| `ALLY_FRONT_Z` | 0 | z of the ally front row; rows behind are at negative z |
| `CONTACT_Z` | 600 | an enemy group stops and engages when its front z ≤ this |
| `MELEE_GAP` | 150 | paired melee soldiers stand at `CONTACT_Z / 2 ∓ MELEE_GAP` |
| `SPAWN_Z` | 60000 | z of a new enemy group's front |
| `STRIP_SPAWN_Z` | 45000 | z of a new gate strip |
| `GATE_SPEED` | 50 | gate strip z decrease per tick |
| `DESPAWN_Z` | -6000 | strips and bullets beyond `[DESPAWN_Z, SPAWN_Z + 20000]` are removed |
| `FIRE_INTERVAL` | 40 | an ally fires when `(tick + id * 7) % FIRE_INTERVAL == 0` and some enemy group front is ≤ `FIRE_RANGE` |
| `FIRE_RANGE` | 40000 | bullets also die after travelling this far |
| `BULLET_SPEED` | 1200 | bullet z increase per tick |
| `HIT_RADIUS` | 300 | bullet hits when `abs(dx) <= HIT_RADIUS` and the enemy's z is in `[z_before - ENEMY_MAX_SPEED, z_after]`. It must exceed `HALF_SPACING`: at 220, formations of different column parity are offset by exactly 225, and every bullet missed (fixed 2026-12-20). |
| `ENEMY_MAX_SPEED` | 150 | fastest enemy group |
| `BULLET_DAMAGE` | 10 | |
| `ALLY_HP` / `ALLY_DAMAGE` / `ALLY_ATTACK_INTERVAL` | 30 / 10 / 30 | melee stats |
| `ENEMY_HP` / `ENEMY_DAMAGE` / `ENEMY_ATTACK_INTERVAL` | 30 / 10 / 33 | melee and bullet target stats |
| `WAVE_GAP` | 120 | ticks between a wave being cleared and the next wave starting |
| `GROUP_LEAD` | 480 | extra start delay for generated groups in waves 0 and 1 (see "Waves") |
| `MAX_ALIVE_ENEMIES` | 600 | most enemies alive at once; due groups wait while a spawn would exceed it ([ADR-0013](../adr/0013-alive-enemy-cap.md)) |

Every gate strip can be reached: it takes `(45000 - 0) / 50 = 900` ticks to arrive, and crossing the whole track takes `10000 / 140 ≈ 72` ticks.

## Data (`game/simulation/battle/*.gd`, orchestrator-owned types)

- **Soldiers are struct-of-arrays (ADR-0015).** `Troops` (`troops.gd`) holds one army: the allies, or one enemy group's soldiers. It has `team`, `group_id` (-1 for allies), and one `PackedInt32Array` per field, all the same length. Index `i` across the arrays is one soldier, and index order is slot order:
  - `id`: unique within the run and never reused
  - `x`, `z`, `hp`
  - `cd`: melee cooldown ticks
  - `slot`: formation index, where 0 is the front row
  - `tx`, `tz`: movement target
  - `foe`: melee partner's id, or -1
  - Methods: `size()`, `is_empty()`, `add(id, x, z, hp) -> index` (target = position, `cd` 0, `foe` -1, `slot` = index), `truncate(n)` (drop from the end), `compact(keep: PackedByteArray)` (keep in order), `index_of(id)`, `any_dead()`, `row(i)` = `[id, x, z, hp, cd, slot, foe]`, `rows()`.
- `EnemyGroup` holds `id`, `x` (fixed center), `z` (front), `speed`, `engaged: bool`, `soldiers: Troops` and `wave`.
- **Bullets** are `Shots` (`shots.gd`): `PackedInt32Array` columns `id`, `x`, `z`, `z0` (spawn z), `owner`, kept in id order. Methods: `size()`, `is_empty()`, `add(id, x, z, owner) -> index` (`z0 = z`), `compact(keep)`, `row(i)` = `[id, x, z, z0, owner]`, `rows()`.
- **Hot-loop rule (measured: 2.6× faster, and correct).** Packed arrays are copy-on-write values. In a loop, copy each column you use into a typed local (`var xs: PackedInt32Array = t.x`), read and write the local, and assign every written column back (`t.x = xs`) before the function returns and before calling anything that reads that army. Never keep a column local across a call that changes the army's size.
- The removed `BSoldier` and `Bullet` classes have no replacement: there are no soldier objects. Code that needs "a soldier" uses (army, index), or the id.
- `GatePanel` holds `x0`, `x1`, `op` (`"add" | "sub" | "mul" | "div"`) and `n` (≥ 1; ≥ 2 for `mul` and `div`).
- `GateStrip` holds these fields:
  - `id`, `z`, `panels: Array[GatePanel]`
  - `crossed: Array[int]`: enemy group ids already resolved, sorted
  - `ally_crossed: bool`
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
- Enemy slot target: `(group.x + off_x, group.z + row * SPACING)`.
- Formation half-width: `(cols - 1) * HALF_SPACING`.
- The squad center is clamped to `[half_w, TRACK_W - half_w]`, or `TRACK_W / 2` if `2 * half_w > TRACK_W`.
- `Formation.slot_offset(i: int, n: int) -> Vector2i` returns `(off_x, row * SPACING)` for slot `i` of `n`, and `Formation.cols_for(n)` returns `cols`. Waves and Gates use these to place new soldiers directly at their slot target, so nothing else repeats the formula.
- Order invariant: `allies` and each group's `soldiers` are always in slot order. Removal keeps order, and gate gains append at the end. `assign_slots` relies on this and renumbers by index with no sort.
- Slots are compact: after any change in membership, a team's soldiers are re-slotted `0..n-1`. Order is kept by the old slot, so survivors step forward and the front row stays full.

## Gates

- A strip spans the track. With `k` panels (2 or 3), panel `j` covers `x0 = j * TRACK_W / k` to `x1 = (j + 1) * TRACK_W / k`.
- A group picks the panel whose `[x0, x1)` holds its center x. The last panel includes `TRACK_W`.
- Math on count `c`, with cap `ARMY_CAP` for allies and, for a group, `min(GROUP_CAP, c + max(0, MAX_ALIVE_ENEMIES - living enemies))`, so a gate never takes the living enemies above `MAX_ALIVE_ENEMIES` (ADR-0013; found by the independent review). The `gate` event reports the cap used:
  - `add`: `min(cap, c + n)`
  - `sub`: `max(0, c - n)`
  - `mul`: `min(cap, c * n)`
  - `div`: `c / n` (floor)
- New soldiers get new ids and take the next slots. They start at their slot target with full HP, `cd = 0` and `foe = -1`.
- Removed soldiers are the highest slots. They emit `gate_loss` and are not counted as kills or `ally_losses`. Their melee partners get `foe = -1`, as in `remove_dead`.
- **Enemy crossing:** once per (strip, group). It applies when `group.z <= strip.z` and the group id is not in `strip.crossed`. When a strip spawns, every existing group with `z < strip.z` is added to `crossed` without applying anything, because those groups are already past it. Waves calls `Gates.on_strip_spawned(state, strip)` right after adding the strip, and that call does the marking.
- **Ally crossing:** once per strip. It applies when `strip.z <= ALLY_FRONT_Z` and not `ally_crossed`, using `squad_x`.
- A group reduced to 0 is removed and emits `group_destroyed`. Allies reduced to 0 set the phase to `defeat`.

## Melee

For each engaged group, in id order:
1. Take its front row: alive soldiers with `slot < cols(group)`, sorted by `(x, id)`.
2. Take the ally front row: alive allies with `slot < cols(allies)` and `foe == -1` (not already paired this tick), sorted by `(x, id)`.
3. Pair element `i` with element `i` for `i < min(len_a, len_b)`.
4. Pairs persist while both partners live. Pairing runs only for soldiers whose `foe` is -1 or whose partner died.
5. A paired soldier's target is `(mid_x, CONTACT_Z / 2 - MELEE_GAP)` for the ally and `(mid_x, CONTACT_Z / 2 + MELEE_GAP)` for the enemy, where `mid_x = (a.x + e.x) / 2`.
6. Attack: a paired soldier with `cd == 0` and `abs(dz) <= 2 * MELEE_GAP + SOLDIER_SPEED` to its partner deals its team's damage and sets `cd` to its attack interval, emitting `melee_hit`. Otherwise `cd` decreases toward 0.
7. Damage is applied immediately, in soldier id order, so a soldier at hp ≤ 0 deals no damage later in the same tick.

## Fire

- Allies with `foe == -1` fire on the `FIRE_INTERVAL` rule, emitting `shot`.
- A bullet moves `+BULLET_SPEED`. It then hits the first living enemy soldier, ordered by `(z, id)`, that matches the hit rule; the soldier must have `hp > 0`. The hit deals `BULLET_DAMAGE`, emits `hit`, and removes the bullet.
- Check a group's bounding box before checking its soldiers.

## Tick order (`BattleWorld.step()`)

1. Clear `events`. If `phase == "defeat"`: `tick += 1` and return.
2. `Formation.move_squad`: move `squad_x` toward `target_x`, then clamp.
3. `Waves.update`: emit due events, which spawn groups and strips.
4. `Formation.march_groups`: clamp every group's center x to its formation half-width, as for the squad. Then, for each group that is not engaged, `z -= speed`. When `z <= CONTACT_Z`, set `z = CONTACT_Z` and `engaged = true`, and emit `engage`.
5. `Gates.update`: move strips, resolve crossings, then despawn strips below `DESPAWN_Z`.
6. `Formation.assign_slots`: re-slot and set `tx`, `tz` for everyone.
7. `Melee.update`: pair, override targets for paired soldiers, attack.
8. `Formation.move_soldiers`: move each soldier toward `(tx, tz)` by at most `SOLDIER_SPEED` per axis.
9. `Fire.update`: fire, move bullets, hit, despawn.
10. `BattleState.remove_dead`: the only place soldiers leave because of damage.
    - Every soldier with `hp <= 0` is removed exactly once and emits `kill` (`{"id", "team"}`).
    - Enemy kills add to `kills`, ally deaths add to `ally_losses`, and empty groups emit `group_destroyed`.
    - Partners of the dead get `foe = -1`.
    - The phase becomes `defeat` when no allies remain.
11. `Waves.check_clear`: the wave is cleared when all its events have been emitted and no group from it survives. It emits `wave_cleared` and starts the gap.
12. `tick += 1`.

## Waves (`Waves`)

- A wave is `{"events": [{"t": int, "kind": "group", "count": int, "x": int, "speed": int} | {"t": int, "kind": "strip", "panels": [[op, n], ...]}]}`, where `t` counts ticks from the wave's start.
- Emission (ADR-0013): each tick, pending events with `t <= wave_tick` are emitted in pending order. A due group that would take the living enemies above `MAX_ALIVE_ENEMIES` stays pending, and every later group waits behind it. Strips never wait. A wave cannot clear while any event is pending. With nothing waiting, events are emitted exactly at their `t`.
- Fixture waves run first. After they are used up, waves are generated from the RNG, so a fixture never leaves the run empty.
- Generated wave `w` (0-based) works like this:
  - `budget = 6 + 5 * w + 2 * w * w + rng % 4` enemies, in `max(1 + (rng % min(3, 1 + w / 2)), ceil(budget / GROUP_CAP))` groups of near-equal size. The quadratic term (2026-12-20) makes a strong player fall eventually: with a linear budget the scripted policy survived every seed, because a capped army's fire kills a 200-group before contact. Measured: scripted falls at waves 31-39 (seeds 1-5, 40000-tick cap).
  - Each group: `x` is `1500 + rng % 7001`, `speed` is `80 + rng % 41`, and `t` is `lead + group_index * (60 + rng % 61)`, where `lead` is `GROUP_LEAD` (480) in waves 0 and 1 and 0 after. The lead makes the allies reach the single strip before the first fight; without it, 8 of 20 seeds were lost before any choice (fixed 2026-12-20). The RNG draw order is unchanged.
  - Strips: `1 + (w >= 2 ? 1 : 0)` per wave, at `t = 30 + strip_index * 240`, with 2 panels (3 from wave 3 on).
  - Each strip has `panel_count - 1` good panels, each drawn as `rng % 2 == 0 ? add 5 + rng % 11 : mul 2 + rng % 2`. It then has one bad panel, drawn as `rng % 2 == 0 ? sub 3 + rng % 10 : div 2`, inserted at index `rng % panel_count` so its side is not predictable.
  - Draw every value with `rng.next() % range` in exactly the order written here.
- A wave starts when `gap_remaining` hits 0. After `reset`, wave 0 starts on the first tick.

## API

```gdscript
class_name BattleWorld extends RefCounted
var state: BattleState
func reset(seed: int, fixture: Dictionary = {}) -> void   # fixture keys: "allies": int 1..ARMY_CAP, "squad_x": int, "waves": Array (format above)
func set_target_x(target_x: int) -> void                  # -1 clears; clamped to [0, TRACK_W]
func step() -> Array[Dictionary]                          # copy of this tick's events
func canonical() -> Dictionary
func state_hash() -> String                               # sha256 of JSON.stringify(canonical(), "", true)
static func parse_fixture(value: Variant) -> Dictionary   # {"fixture": Dictionary} or {"error": String}; used by the bridge
```

Canonical state (schema 3, keys exactly these):
- `schema`, `tick`, `seed`, `rng`, `phase`, `wave`, `wave_tick`, `gap_remaining`, `next_id`, `squad_x`, `target_x`, `kills`, `ally_losses`
- `allies`: `[[id, x, z, hp, cd, slot, foe], ...]` in slot order
- `groups`: `[{"id", "x", "z", "speed", "engaged", "wave", "soldiers": [[id, x, z, hp, cd, slot, foe], ...]}]`
- `bullets`: `[[id, x, z, z0, owner], ...]`
- `strips`: `[{"id", "z", "wave", "ally_crossed", "crossed", "panels": [[x0, x1, op, n], ...]}]`
- `pending`, `fixture_waves`, `wave_group_ids`

Events are `{"type", "tick", ...}`:

| Type | Extra fields |
|---|---|
| `wave_start` | `wave` |
| `group_spawn` | `id`, `count`, `x` |
| `strip_spawn` | `id` |
| `engage` | `group` |
| `gate` | `strip`, `team`, `group`, `op`, `n`, `before`, `after`, `cap` (the cap the math used) |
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
