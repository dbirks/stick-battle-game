class_name CrowdView
extends Node3D
## Read-only renderer for the battle simulation's soldiers, bullets, deaths and impacts.
## Team and death figures share the procedural mesh and its vertex-shader poses.
##
## v2 (plan-3d-v2 items 1 and 12): each enemy is scaled by KIND_SIZE[kind] and
## brute-and-up kinds get a darker armoured tint plus a health bar scaled by
## hp / KIND_HP[kind]; bullets are elongated tracers coloured by the Shots dmg
## column (dmg >= BULLET_HEAVY_DAMAGE: orange and bigger); `hit` events spawn
## impact sparks from a pool capped at MAX_SPARKS. Death effects and the
## preallocated-buffer approach are unchanged.
##
## Performance (ADR-0011): refresh() rewrites persistent max-capacity scratch
## buffers in bulk and publishes an exact-size slice; there are no nodes and no
## per-soldier objects, and constant floats are pre-filled when a buffer grows.

const FIGURE_SCALE: float = 0.48 # 1.88 m mesh -> 0.9024 m figures.
const FIGURE_HEIGHT: float = 1.88 * FIGURE_SCALE
const HIT_FLASH_FRAMES: int = 6
const DEATH_LIFETIME: float = 0.6
const MAX_DEATHS: int = 64
const MAX_SPARKS: int = 96
## Sparks live a fixed number of refreshes (like hit flashes), not wall-clock
## seconds, so they survive slow frames and stay deterministic in tests.
const SPARK_FRAMES: int = 6
const SPARK_SIZE_START: float = 0.12
const SPARK_SIZE_END: float = 0.55
const SPARK_HEIGHT: float = 0.6
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
## Brute, giant and boss: a darker red reads as armour against the bright horde.
const ENEMY_ARMOR_COLOR: Color = Color("#8c2020")
const BULLET_COLOR: Color = Color("#fff59d") # rifle/rapid/spread: yellow-white
const BULLET_HEAVY_COLOR: Color = Color("#ff9800") # heavy rounds (dmg >= 40)
const BULLET_HEAVY_DAMAGE: int = 40
const BULLET_HEAVY_SCALE: float = 1.35
const BULLET_HEIGHT: float = 0.55
## Health bars: unit quads scaled per kind (all widths/heights multiply by
## KIND_SIZE[kind]); the fill quad is left-anchored and shrinks with hp.
const HEALTH_BAR_WIDTH: float = 0.6
const HEALTH_BAR_HEIGHT: float = 0.12
const HEALTH_BAR_GAP: float = 0.25
const HEALTH_FULL_COLOR: Color = Color("#66bb6a")
const HEALTH_LOW_COLOR: Color = Color("#ef5350")
const SPARK_START_COLOR: Color = Color("#fff9c4")
const SPARK_END_COLOR: Color = Color("#ff8f00")
## Row-major floats per instance: 12 transform + 4 color + 4 custom data.
const SOLDIER_FLOATS: int = 20
## Quad instances (bullets, health bars, sparks): 12 transform + 4 color.
const QUAD_FLOATS: int = 16
const TRANSFORM_FLOATS: int = 12

var ally_mm: MultiMesh
var enemy_mm: MultiMesh
var bullet_mm: MultiMesh
var death_mm: MultiMesh
var health_mm: MultiMesh
var spark_mm: MultiMesh
var ally_instance: MultiMeshInstance3D
var enemy_instance: MultiMeshInstance3D
var bullet_instance: MultiMeshInstance3D
var death_instance: MultiMeshInstance3D
var health_instance: MultiMeshInstance3D
var spark_instance: MultiMeshInstance3D
var death_effects: Array[Dictionary] = []
var spark_effects: Array[Dictionary] = []

var _world: BattleWorld
var _hit_flashes: Dictionary = {}
## Ally basis floats and color, computed once; every float of an ally instance
## except the five per-soldier ones is pre-filled from these when the buffer grows.
var _team_bases: Array[PackedFloat32Array] = []
var _team_colors: Array[PackedFloat32Array] = []
## Enemy basis/color per kind (ADR-0016): KIND_SIZE scales the figure, and
## kinds from BRUTE up use the darker armoured color.
var _enemy_bases: Array[PackedFloat32Array] = []
var _enemy_colors: Array[PackedFloat32Array] = []
var _bullet_basis: PackedFloat32Array
var _bullet_basis_heavy: PackedFloat32Array
## Persistent max-capacity scratch buffers. They never shrink, so the
## pre-filled floats survive count fluctuations; each frame writes only the
## varying floats and publishes scratch.slice(0, count * floats).
var _scratch_ally := PackedFloat32Array()
var _scratch_enemy := PackedFloat32Array()
var _scratch_bullets := PackedFloat32Array()
var _scratch_health := PackedFloat32Array()
var _scratch_sparks := PackedFloat32Array()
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
	spark_effects.clear()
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

	# Elongated tracers: bright, unshaded, coloured per instance by dmg.
	var bullet_mesh := CapsuleMesh.new()
	bullet_mesh.radius = 0.05
	bullet_mesh.height = 0.7
	bullet_mesh.radial_segments = 8
	bullet_mesh.rings = 3
	var bullet_material := StandardMaterial3D.new()
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_material.albedo_color = Color.WHITE
	bullet_material.vertex_color_use_as_albedo = true
	bullet_instance = _make_instance("Bullets", bullet_mesh, bullet_material, true, false)
	bullet_mm = bullet_instance.multimesh

	# Unit quads in the XY plane: health bars over big enemies and impact sparks.
	# The chase camera keeps a fixed facing, so a camera-aligned quad reads as a
	# billboard without per-instance camera math; culling is disabled for safety.
	var quad := QuadMesh.new()
	var quad_material := StandardMaterial3D.new()
	quad_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad_material.albedo_color = Color.WHITE
	quad_material.vertex_color_use_as_albedo = true
	quad_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	health_instance = _make_instance("HealthBars", quad, quad_material, true, false)
	health_mm = health_instance.multimesh
	spark_instance = _make_instance("Sparks", quad, quad_material, true, false)
	spark_mm = spark_instance.multimesh
	var no_events: Array[Dictionary] = []
	refresh(no_events)


func _init_constants() -> void:
	_team_bases = [_basis_floats(BattleRules.ALLY)]
	_team_colors = [
		PackedFloat32Array([ALLY_COLOR.r, ALLY_COLOR.g, ALLY_COLOR.b, ALLY_COLOR.a]),
	]
	_enemy_bases.clear()
	_enemy_colors.clear()
	for kind: int in BattleRules.KIND_SIZE.size():
		var basis: Basis = Basis(Vector3.UP, PI).scaled(
			Vector3.ONE * (FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])))
		_enemy_bases.append(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, 0.0,
			basis.x.y, basis.y.y, basis.z.y, 0.0,
			basis.x.z, basis.y.z, basis.z.z, 0.0,
		]))
		var color: Color = ENEMY_COLOR if kind < BattleRules.BRUTE else ENEMY_ARMOR_COLOR
		_enemy_colors.append(PackedFloat32Array([color.r, color.g, color.b, color.a]))
	var basis := Basis(Vector3.RIGHT, PI * 0.5)
	_bullet_basis = _basis_to_floats(basis)
	_bullet_basis_heavy = _basis_to_floats(basis.scaled(Vector3.ONE * BULLET_HEAVY_SCALE))


## The mesh's forward is -Z: identity for allies, a half turn for enemies (+Z).
## Same expression as the old per-soldier Basis, so the stored float32 bits
## match exactly (the half-turn basis carries tiny non-zero sin(PI) terms).
func _basis_floats(team: int) -> PackedFloat32Array:
	var yaw: float = 0.0 if team == BattleRules.ALLY else PI
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * FIGURE_SCALE)
	return _basis_to_floats(basis)


## Godot 4.7 row-major buffer order, origin in column four of each row:
## x.x, y.x, z.x, 0.0, x.y, ... (the caller writes the origin itself).
func _basis_to_floats(basis: Basis) -> PackedFloat32Array:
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
	_write_health_bars(health_mm)
	_write_bullets(_world.state.bullets)
	var delta: float = _frame_delta()
	_advance_effects(death_effects, DEATH_LIFETIME, delta)
	_advance_sparks()
	_write_deaths()
	_write_sparks()
	# Kill and hit events refer to the previous frame's soldiers; cache after events.
	_cache_previous()


func on_restart() -> void:
	_hit_flashes.clear()
	death_effects.clear()
	spark_effects.clear()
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
	if health_instance != null:
		health_instance.free()
	if spark_instance != null:
		spark_instance.free()
	ally_instance = null
	enemy_instance = null
	bullet_instance = null
	death_instance = null
	health_instance = null
	spark_instance = null
	ally_mm = null
	enemy_mm = null
	bullet_mm = null
	death_mm = null
	health_mm = null
	spark_mm = null


func _process_events(events: Array[Dictionary]) -> void:
	var killed: Dictionary = {}
	var hit_targets: Dictionary = {}
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "hit" or event_type == "melee_hit":
			# The contract calls this field target; id is accepted for small fixtures too.
			var target: int = int(event.get("target", event.get("id", -1)))
			if target >= 0:
				_hit_flashes[target] = HIT_FLASH_FRAMES
				if event_type == "hit":
					hit_targets[target] = true
		elif event_type == "kill":
			killed[int(event.get("id", -1))] = int(event.get("team", BattleRules.ALLY))
	if not killed.is_empty():
		_spawn_deaths(killed)
	if not hit_targets.is_empty():
		_spawn_sparks(hit_targets)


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


## Same single-pass resolution as deaths: hit ids are looked up once in the
## previous frame's columns, so a burst of hits costs one cache scan.
func _spawn_sparks(hit_targets: Dictionary) -> void:
	for i: int in _prev_ally_count:
		var id: int = _prev_ally_ids[i]
		if hit_targets.has(id):
			_spawn_spark(_prev_ally_xs[i], _prev_ally_zs[i])
	for i: int in _prev_enemy_count:
		var id: int = _prev_enemy_ids[i]
		if hit_targets.has(id):
			_spawn_spark(_prev_enemy_xs[i], _prev_enemy_zs[i])


func _spawn_spark(x: int, z: int) -> void:
	while spark_effects.size() >= MAX_SPARKS:
		spark_effects.pop_front()
	var position := _map_position(x, z)
	position.y = SPARK_HEIGHT
	spark_effects.append({"position": position, "frames": 0})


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
## Unlike the ally path, basis and color vary per kind (KIND_SIZE scale and the
## armoured tint), so every float of each enemy instance is rewritten from the
## cached per-kind basis/color arrays instead of pre-filled constants.
func _write_enemies(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		count += group.soldiers.size()
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_enemy, needed)
	mm.instance_count = count
	mm.visible_instance_count = count
	var has_flashes: bool = not _hit_flashes.is_empty()
	var last_kind: int = _enemy_bases.size() - 1
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var foes: PackedInt32Array = soldiers.foe
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			var id: int = ids[i]
			var kind: int = clampi(kinds[i], 0, last_kind)
			var base: PackedFloat32Array = _enemy_bases[kind]
			scratch[offset + 0] = base[0]
			scratch[offset + 1] = base[1]
			scratch[offset + 2] = base[2]
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0
			scratch[offset + 4] = base[4]
			scratch[offset + 5] = base[5]
			scratch[offset + 6] = base[6]
			scratch[offset + 7] = 0.0
			scratch[offset + 8] = base[8]
			scratch[offset + 9] = base[9]
			scratch[offset + 10] = base[10]
			scratch[offset + 11] = -float(zs[i]) / 1000.0
			var color: PackedFloat32Array = _enemy_colors[kind]
			scratch[offset + 12] = color[0]
			scratch[offset + 13] = color[1]
			scratch[offset + 14] = color[2]
			scratch[offset + 15] = color[3]
			scratch[offset + 16] = float((id * 37) % 100) / 100.0
			scratch[offset + 17] = 1.0 if foes[i] >= 0 else 0.0
			var flash: float = 0.0
			if has_flashes and _hit_flashes.has(id):
				flash = float(int(_hit_flashes[id])) / float(HIT_FLASH_FRAMES)
			scratch[offset + 18] = flash
			scratch[offset + 19] = 0.0
			offset += SOLDIER_FLOATS
	mm.buffer = scratch.slice(0, needed)
	_scratch_enemy = scratch


## One left-anchored quad per big enemy (kind >= BRUTE), in group order: the
## fill width is bar_width * hp / KIND_HP[kind], the color runs red -> green.
func _write_health_bars(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		var kinds: PackedInt32Array = group.soldiers.kind
		for i: int in group.soldiers.size():
			if kinds[i] >= BattleRules.BRUTE:
				count += 1
	var needed: int = count * QUAD_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_health, needed)
	mm.instance_count = count
	mm.visible_instance_count = count
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var kinds: PackedInt32Array = soldiers.kind
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var hps: PackedInt32Array = soldiers.hp
		for i: int in soldiers.size():
			var kind: int = kinds[i]
			if kind < BattleRules.BRUTE:
				continue
			var size: float = float(BattleRules.KIND_SIZE[kind])
			var fraction: float = clampf(float(hps[i]) / float(BattleRules.KIND_HP[kind]), 0.0, 1.0)
			var bar_width: float = HEALTH_BAR_WIDTH * size
			var bar_height: float = HEALTH_BAR_HEIGHT * size
			scratch[offset + 0] = bar_width * fraction
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0 \
					- bar_width * (1.0 - fraction) * 0.5
			scratch[offset + 5] = bar_height
			scratch[offset + 7] = (FIGURE_HEIGHT + HEALTH_BAR_GAP) * size
			scratch[offset + 10] = 1.0
			scratch[offset + 11] = -float(zs[i]) / 1000.0
			var color: Color = HEALTH_LOW_COLOR.lerp(HEALTH_FULL_COLOR, fraction)
			scratch[offset + 12] = color.r
			scratch[offset + 13] = color.g
			scratch[offset + 14] = color.b
			scratch[offset + 15] = color.a
			offset += QUAD_FLOATS
	mm.buffer = scratch.slice(0, needed)
	_scratch_health = scratch


## Grows the ally scratch to fit `count` instances, pre-filling the constant
## ally floats for the new slots. resize() keeps existing data and zeroes the
## grown region, so only slots [old_count, count) need pre-filling.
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
## four of each row: x.x, y.x, z.x, origin.x, x.y, ...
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


## Grows a buffer whose every float is rewritten each frame; the zeroed grown
## region only needs its never-written slots (basis zeros) to stay zero.
func _grow_plain(scratch: PackedFloat32Array, needed: int) -> PackedFloat32Array:
	if scratch.size() >= needed:
		return scratch
	scratch.resize(needed)
	return scratch


## Tracers coloured by the Shots dmg column (ADR-0016 WEAPON_DAMAGE): light
## rounds are yellow-white at unit scale; heavy rounds (dmg >= 40) are orange
## and BULLET_HEAVY_SCALE times bigger. Basis floats come from cached arrays.
func _write_bullets(bullets: Shots) -> void:
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	var dmgs: PackedInt32Array = bullets.dmg
	var count: int = bullets.size()
	var needed: int = count * QUAD_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_bullets, needed)
	bullet_mm.instance_count = count
	bullet_mm.visible_instance_count = count
	var offset: int = 0
	for i: int in count:
		var heavy: bool = dmgs[i] >= BULLET_HEAVY_DAMAGE
		var basis: PackedFloat32Array = _bullet_basis_heavy if heavy else _bullet_basis
		scratch[offset + 0] = basis[0]
		scratch[offset + 1] = basis[1]
		scratch[offset + 2] = basis[2]
		scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0
		scratch[offset + 4] = basis[4]
		scratch[offset + 5] = basis[5]
		scratch[offset + 6] = basis[6]
		scratch[offset + 7] = BULLET_HEIGHT
		scratch[offset + 8] = basis[8]
		scratch[offset + 9] = basis[9]
		scratch[offset + 10] = basis[10]
		scratch[offset + 11] = -float(zs[i]) / 1000.0
		var color: Color = BULLET_HEAVY_COLOR if heavy else BULLET_COLOR
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	bullet_mm.buffer = scratch.slice(0, needed)
	_scratch_bullets = scratch


func _advance_effects(effects: Array[Dictionary], lifetime: float, delta: float) -> void:
	# Compact in place; survivor order is unchanged.
	var index: int = effects.size() - 1
	while index >= 0:
		var age: float = float(effects[index]["age"]) + delta
		if age < lifetime:
			effects[index]["age"] = age
		else:
			effects.remove_at(index)
		index -= 1


## Sparks age one refresh per frame, like the hit flashes.
func _advance_sparks() -> void:
	var index: int = spark_effects.size() - 1
	while index >= 0:
		var frames: int = int(spark_effects[index]["frames"]) + 1
		if frames < SPARK_FRAMES:
			spark_effects[index]["frames"] = frames
		else:
			spark_effects.remove_at(index)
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


## Sparks: small bright quads that grow and fade over SPARK_FRAMES refreshes,
## one per `hit` event, pool-capped at MAX_SPARKS (oldest dropped first).
func _write_sparks() -> void:
	var count: int = spark_effects.size()
	var needed: int = count * QUAD_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_sparks, needed)
	spark_mm.instance_count = count
	spark_mm.visible_instance_count = count
	var offset: int = 0
	for effect: Dictionary in spark_effects:
		var progress: float = clampf(float(effect["frames"]) / float(SPARK_FRAMES), 0.0, 1.0)
		var size: float = SPARK_SIZE_START + (SPARK_SIZE_END - SPARK_SIZE_START) * progress
		var origin: Vector3 = effect["position"]
		scratch[offset + 0] = size
		scratch[offset + 3] = origin.x
		scratch[offset + 5] = size
		scratch[offset + 7] = origin.y
		scratch[offset + 10] = 1.0
		scratch[offset + 11] = origin.z
		var color: Color = SPARK_START_COLOR.lerp(SPARK_END_COLOR, progress)
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	spark_mm.buffer = scratch.slice(0, needed)
	_scratch_sparks = scratch


func _map_position(x: int, z: int) -> Vector3:
	return Vector3(float(x - BattleRules.START_X) / 1000.0, 0.0, -float(z) / 1000.0)


func _frame_delta() -> float:
	# Cosmetic effects use rendered-frame time; the simulation remains tick-driven.
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0
