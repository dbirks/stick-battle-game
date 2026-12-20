class_name CrowdView
extends Node3D
## Read-only renderer for the battle simulation's soldiers, bullets and deaths.
## Team and death figures share the procedural mesh and its vertex-shader poses.
##
## Performance (ADR-0011): refresh() must stay cheap for ~960 figures. Per-team
## basis floats and colors are computed once; the team and bullet buffers are
## persistent max-capacity scratch arrays whose constant floats are pre-filled
## when they grow, so each frame rewrites only the five per-soldier floats and
## publishes an exact-size slice (MultiMesh validates buffer size against
## instance_count). Kill events resolve against persistent previous-frame
## soldier columns instead of a per-frame position dictionary. Published buffers
## are float-identical to the original per-soldier computation (see
## tests/test_crowd_view.gd reference test).

const FIGURE_SCALE: float = 0.48 # 1.88 m mesh -> 0.9024 m figures.
const HIT_FLASH_FRAMES: int = 6
const DEATH_LIFETIME: float = 0.6
const MAX_DEATHS: int = 64
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const BULLET_COLOR: Color = Color("#fff176")
## Row-major floats per instance: 12 transform + 4 color + 4 custom data.
const SOLDIER_FLOATS: int = 20
const TRANSFORM_FLOATS: int = 12

var ally_mm: MultiMesh
var enemy_mm: MultiMesh
var bullet_mm: MultiMesh
var death_mm: MultiMesh
var ally_instance: MultiMeshInstance3D
var enemy_instance: MultiMeshInstance3D
var bullet_instance: MultiMeshInstance3D
var death_instance: MultiMeshInstance3D
var death_effects: Array[Dictionary] = []

var _world: BattleWorld
var _hit_flashes: Dictionary = {}
## Per-team row-major basis floats and colors, computed once from the same
## expressions the per-soldier writes used, so the float32 bits match.
var _team_bases: Array[PackedFloat32Array] = []
var _team_colors: Array[PackedFloat32Array] = []
var _bullet_basis: PackedFloat32Array
## Persistent max-capacity scratch buffers. They never shrink, so the
## pre-filled basis/color floats survive count fluctuations; each frame writes
## only the per-soldier floats and publishes scratch.slice(0, count * floats).
var _scratch_ally := PackedFloat32Array()
var _scratch_enemy := PackedFloat32Array()
var _scratch_bullets := PackedFloat32Array()
## Previous frame's soldier columns. The packed buffers are grown only when
## needed and overwritten in place, so caching never allocates per soldier.
## Enemy soldiers are flattened in group/index order to preserve death order.
var _prev_ally_ids: PackedInt32Array = PackedInt32Array()
var _prev_ally_xs: PackedInt32Array = PackedInt32Array()
var _prev_ally_zs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_ids: PackedInt32Array = PackedInt32Array()
var _prev_enemy_xs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_zs: PackedInt32Array = PackedInt32Array()
var _prev_ally_count: int = 0
var _prev_enemy_count: int = 0


func bind(world: BattleWorld) -> void:
	_world = world
	_hit_flashes.clear()
	death_effects.clear()
	_clear_previous()
	_init_constants()
	_clear_instances()
	var mesh: ArrayMesh = StickMesh.build()
	var material: ShaderMaterial = _stick_material()
	ally_instance = _make_instance("Allies", mesh, material, true, true)
	enemy_instance = _make_instance("Enemies", mesh, material, true, true)
	death_instance = _make_instance("Deaths", mesh, material, true, true)
	ally_mm = ally_instance.multimesh
	enemy_mm = enemy_instance.multimesh
	death_mm = death_instance.multimesh

	var bullet_mesh := CapsuleMesh.new()
	bullet_mesh.radius = 0.06
	bullet_mesh.height = 0.24
	bullet_mesh.radial_segments = 8
	bullet_mesh.rings = 3
	var bullet_material := StandardMaterial3D.new()
	bullet_material.albedo_color = BULLET_COLOR
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_instance = _make_instance("Bullets", bullet_mesh, bullet_material, false, false)
	bullet_mm = bullet_instance.multimesh
	var no_events: Array[Dictionary] = []
	refresh(no_events)


func _init_constants() -> void:
	_team_bases = [_basis_floats(BattleRules.ALLY), _basis_floats(BattleRules.ENEMY)]
	_team_colors = [
		PackedFloat32Array([ALLY_COLOR.r, ALLY_COLOR.g, ALLY_COLOR.b, ALLY_COLOR.a]),
		PackedFloat32Array([ENEMY_COLOR.r, ENEMY_COLOR.g, ENEMY_COLOR.b, ENEMY_COLOR.a]),
	]
	var basis := Basis(Vector3.RIGHT, PI * 0.5)
	_bullet_basis = PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, 0.0,
		basis.x.y, basis.y.y, basis.z.y, 0.0,
		basis.x.z, basis.y.z, basis.z.z, 0.0,
	])


## The mesh's forward is -Z: identity for allies, a half turn for enemies (+Z).
## Same expression as the old per-soldier Basis, so the stored float32 bits
## match exactly (the half-turn basis carries tiny non-zero sin(PI) terms).
func _basis_floats(team: int) -> PackedFloat32Array:
	var yaw: float = 0.0 if team == BattleRules.ALLY else PI
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * FIGURE_SCALE)
	return PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, 0.0,
		basis.x.y, basis.y.y, basis.z.y, 0.0,
		basis.x.z, basis.y.z, basis.z.z, 0.0,
	])


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	# Age old flashes first, then let this frame's events start a fresh six-frame flash.
	_decay_hit_flashes()
	_process_events(events)
	_write_allies(ally_mm)
	_write_enemies(enemy_mm)
	_write_bullets(_world.state.bullets)
	_advance_deaths(_frame_delta())
	_write_deaths()
	# Kill events refer to the previous frame's soldiers; cache after events.
	_cache_previous()


func on_restart() -> void:
	_hit_flashes.clear()
	death_effects.clear()
	_clear_previous()


func _clear_previous() -> void:
	_prev_ally_count = 0
	_prev_enemy_count = 0


## Copies positions into persistent packed buffers. Unlike keeping a Troops
## reference, these values remain the previous frame after the simulation
## compacts or replaces its columns. Buffer capacity is retained across refreshes.
func _cache_previous() -> void:
	var allies: Troops = _world.state.allies
	var ally_ids: PackedInt32Array = allies.id
	var ally_xs: PackedInt32Array = allies.x
	var ally_zs: PackedInt32Array = allies.z
	var ally_count: int = allies.size()
	if _prev_ally_ids.size() < ally_count:
		_prev_ally_ids.resize(ally_count)
		_prev_ally_xs.resize(ally_count)
		_prev_ally_zs.resize(ally_count)
	for i: int in ally_count:
		_prev_ally_ids[i] = ally_ids[i]
		_prev_ally_xs[i] = ally_xs[i]
		_prev_ally_zs[i] = ally_zs[i]
	_prev_ally_count = ally_count

	var enemy_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		enemy_count += group.soldiers.size()
	if _prev_enemy_ids.size() < enemy_count:
		_prev_enemy_ids.resize(enemy_count)
		_prev_enemy_xs.resize(enemy_count)
		_prev_enemy_zs.resize(enemy_count)
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		for i: int in soldiers.size():
			_prev_enemy_ids[offset] = ids[i]
			_prev_enemy_xs[offset] = xs[i]
			_prev_enemy_zs[offset] = zs[i]
			offset += 1
	_prev_enemy_count = enemy_count


func _stick_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://view3d/stick.gdshader") as Shader
	return material


func _make_instance(node_name: String, mesh: Mesh, material: Material, colors: bool, custom: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	# The battle can span the whole track and the full spawn distance.
	mm.custom_aabb = AABB(Vector3(-10.0, -2.0, -100.0), Vector3(20.0, 5.0, 110.0))
	mm.instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	add_child(node)
	return node


func _clear_instances() -> void:
	if ally_instance != null:
		ally_instance.free()
	if enemy_instance != null:
		enemy_instance.free()
	if bullet_instance != null:
		bullet_instance.free()
	if death_instance != null:
		death_instance.free()
	ally_instance = null
	enemy_instance = null
	bullet_instance = null
	death_instance = null
	ally_mm = null
	enemy_mm = null
	bullet_mm = null
	death_mm = null


func _process_events(events: Array[Dictionary]) -> void:
	var killed: Dictionary = {}
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "hit" or event_type == "melee_hit":
			# The contract calls this field target; id is accepted for small fixtures too.
			var target: int = int(event.get("target", event.get("id", -1)))
			if target >= 0:
				_hit_flashes[target] = HIT_FLASH_FRAMES
		elif event_type == "kill":
			killed[int(event.get("id", -1))] = int(event.get("team", BattleRules.ALLY))
	if not killed.is_empty():
		_spawn_deaths(killed)


## One pass over the previous frame's columns resolves this frame's kills, so
## no per-frame position dictionary is needed. Insertion order of `killed`
## matches remove_dead's emission order (allies, then groups in array order).
func _spawn_deaths(killed: Dictionary) -> void:
	for i: int in _prev_ally_count:
		var id: int = _prev_ally_ids[i]
		if killed.has(id):
			_spawn_death(id, _prev_ally_xs[i], _prev_ally_zs[i], int(killed[id]))
	for i: int in _prev_enemy_count:
		var id: int = _prev_enemy_ids[i]
		if killed.has(id):
			_spawn_death(id, _prev_enemy_xs[i], _prev_enemy_zs[i], int(killed[id]))

func _spawn_death(id: int, x: int, z: int, team: int) -> void:
	while death_effects.size() >= MAX_DEATHS:
		death_effects.pop_front()
	death_effects.append({
		"position": _map_position(x, z),
		"team": team,
		"age": 0.0,
		"phase": float((id * 37) % 100) / 100.0,
	})


func _decay_hit_flashes() -> void:
	if _hit_flashes.is_empty():
		return
	var expired: Array[int] = []
	for key: Variant in _hit_flashes.keys():
		var id: int = int(key)
		var remaining: int = int(_hit_flashes[key]) - 1
		if remaining <= 0:
			expired.append(id)
		else:
			_hit_flashes[key] = remaining
	for id: int in expired:
		_hit_flashes.erase(id)


func _write_allies(mm: MultiMesh) -> void:
	var soldiers: Troops = _world.state.allies
	var ids: PackedInt32Array = soldiers.id
	var xs: PackedInt32Array = soldiers.x
	var zs: PackedInt32Array = soldiers.z
	var foes: PackedInt32Array = soldiers.foe
	var count: int = soldiers.size()
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_team(_scratch_ally, count, BattleRules.ALLY)
	mm.instance_count = count
	mm.visible_instance_count = count
	var has_flashes: bool = not _hit_flashes.is_empty()
	var offset: int = 0
	# Inlined fill: only the five per-soldier floats change per frame; the
	# basis, color, origin-y and padding floats were pre-filled by _grow_team.
	for i: int in count:
		var id: int = ids[i]
		scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0
		scratch[offset + 11] = -float(zs[i]) / 1000.0
		scratch[offset + 16] = float((id * 37) % 100) / 100.0
		scratch[offset + 17] = 1.0 if foes[i] >= 0 else 0.0
		var flash: float = 0.0
		if has_flashes and _hit_flashes.has(id):
			flash = float(int(_hit_flashes[id])) / float(HIT_FLASH_FRAMES)
		scratch[offset + 18] = flash
		offset += SOLDIER_FLOATS
	mm.buffer = scratch.slice(0, needed)
	_scratch_ally = scratch


## Groups are iterated directly; no per-frame concatenation of enemy soldiers.
func _write_enemies(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		count += group.soldiers.size()
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_team(_scratch_enemy, count, BattleRules.ENEMY)
	mm.instance_count = count
	mm.visible_instance_count = count
	var has_flashes: bool = not _hit_flashes.is_empty()
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var foes: PackedInt32Array = soldiers.foe
		for i: int in soldiers.size():
			var id: int = ids[i]
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0
			scratch[offset + 11] = -float(zs[i]) / 1000.0
			scratch[offset + 16] = float((id * 37) % 100) / 100.0
			scratch[offset + 17] = 1.0 if foes[i] >= 0 else 0.0
			var flash: float = 0.0
			if has_flashes and _hit_flashes.has(id):
				flash = float(int(_hit_flashes[id])) / float(HIT_FLASH_FRAMES)
			scratch[offset + 18] = flash
			offset += SOLDIER_FLOATS
	mm.buffer = scratch.slice(0, needed)
	_scratch_enemy = scratch


## Grows the scratch to fit `count` instances, pre-filling the constant team
## floats for the new slots. resize() keeps existing data and zeroes the grown
## region, so only slots [old_count, count) need pre-filling.
func _grow_team(scratch: PackedFloat32Array, count: int, team: int) -> PackedFloat32Array:
	var needed: int = count * SOLDIER_FLOATS
	if scratch.size() >= needed:
		return scratch
	var from: int = scratch.size() / SOLDIER_FLOATS
	scratch.resize(needed)
	_prefill_team(scratch, from, count, team)
	return scratch


## Fills the constant floats of slots [from, to): 9 basis + origin-y 0.0 +
## 4 color + padding 0.0. Godot 4.7 row-major buffer order, origin in column
## four of each row: x.x, y.x, z.x, origin.x, x.y, ... (old _transform_floats).
func _prefill_team(scratch: PackedFloat32Array, from: int, to: int, team: int) -> void:
	var base: PackedFloat32Array = _team_bases[team]
	var color: PackedFloat32Array = _team_colors[team]
	var offset: int = from * SOLDIER_FLOATS
	for _i: int in to - from:
		scratch[offset + 0] = base[0]
		scratch[offset + 1] = base[1]
		scratch[offset + 2] = base[2]
		scratch[offset + 4] = base[4]
		scratch[offset + 5] = base[5]
		scratch[offset + 6] = base[6]
		scratch[offset + 7] = 0.0
		scratch[offset + 8] = base[8]
		scratch[offset + 9] = base[9]
		scratch[offset + 10] = base[10]
		scratch[offset + 12] = color[0]
		scratch[offset + 13] = color[1]
		scratch[offset + 14] = color[2]
		scratch[offset + 15] = color[3]
		scratch[offset + 19] = 0.0
		offset += SOLDIER_FLOATS


func _write_bullets(bullets: Shots) -> void:
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	var count: int = bullets.size()
	var needed: int = count * TRANSFORM_FLOATS
	var scratch: PackedFloat32Array = _grow_bullets(_scratch_bullets, count)
	bullet_mm.instance_count = count
	bullet_mm.visible_instance_count = count
	var offset: int = 0
	for i: int in count:
		scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0
		scratch[offset + 11] = -float(zs[i]) / 1000.0
		offset += TRANSFORM_FLOATS
	bullet_mm.buffer = scratch.slice(0, needed)
	_scratch_bullets = scratch


## Bullet basis floats and origin-y 0.55 are constant; pre-filled on growth.
func _grow_bullets(scratch: PackedFloat32Array, count: int) -> PackedFloat32Array:
	var needed: int = count * TRANSFORM_FLOATS
	if scratch.size() >= needed:
		return scratch
	var from: int = scratch.size() / TRANSFORM_FLOATS
	scratch.resize(needed)
	var basis: PackedFloat32Array = _bullet_basis
	var offset: int = from * TRANSFORM_FLOATS
	for _i: int in count - from:
		scratch[offset + 0] = basis[0]
		scratch[offset + 1] = basis[1]
		scratch[offset + 2] = basis[2]
		scratch[offset + 4] = basis[4]
		scratch[offset + 5] = basis[5]
		scratch[offset + 6] = basis[6]
		scratch[offset + 7] = 0.55
		scratch[offset + 8] = basis[8]
		scratch[offset + 9] = basis[9]
		scratch[offset + 10] = basis[10]
		offset += TRANSFORM_FLOATS
	return scratch


func _advance_deaths(delta: float) -> void:
	# Compact in place; survivor order is unchanged.
	var index: int = death_effects.size() - 1
	while index >= 0:
		var age: float = float(death_effects[index]["age"]) + delta
		if age < DEATH_LIFETIME:
			death_effects[index]["age"] = age
		else:
			death_effects.remove_at(index)
		index -= 1


func _write_deaths() -> void:
	var count: int = death_effects.size()
	death_mm.instance_count = count
	death_mm.visible_instance_count = count
	var buffer := PackedFloat32Array()
	buffer.resize(count * SOLDIER_FLOATS)
	var offset: int = 0
	for effect: Dictionary in death_effects:
		var progress: float = clampf(float(effect["age"]) / DEATH_LIFETIME, 0.0, 1.0)
		var team: int = int(effect["team"])
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var fall := Basis(Vector3.RIGHT, progress * PI * 0.5)
		var basis: Basis = (Basis(Vector3.UP, yaw) * fall).scaled(
			Vector3.ONE * FIGURE_SCALE * (1.0 - 0.15 * progress))
		var origin: Vector3 = effect["position"]
		buffer[offset + 0] = basis.x.x
		buffer[offset + 1] = basis.y.x
		buffer[offset + 2] = basis.z.x
		buffer[offset + 3] = origin.x
		buffer[offset + 4] = basis.x.y
		buffer[offset + 5] = basis.y.y
		buffer[offset + 6] = basis.z.y
		buffer[offset + 7] = origin.y
		buffer[offset + 8] = basis.x.z
		buffer[offset + 9] = basis.y.z
		buffer[offset + 10] = basis.z.z
		buffer[offset + 11] = origin.z
		var color: Color = ALLY_COLOR if team == BattleRules.ALLY else ENEMY_COLOR
		color.a = 1.0 - progress
		buffer[offset + 12] = color.r
		buffer[offset + 13] = color.g
		buffer[offset + 14] = color.b
		buffer[offset + 15] = color.a
		buffer[offset + 16] = float(effect["phase"])
		buffer[offset + 17] = 0.0
		buffer[offset + 18] = 0.0
		buffer[offset + 19] = 0.0
		offset += SOLDIER_FLOATS
	death_mm.buffer = buffer


func _map_position(x: int, z: int) -> Vector3:
	return Vector3(float(x - BattleRules.START_X) / 1000.0, 0.0, -float(z) / 1000.0)


func _frame_delta() -> float:
	# Cosmetic effects use rendered-frame time; the simulation remains tick-driven.
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0
