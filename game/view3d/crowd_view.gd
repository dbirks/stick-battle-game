class_name CrowdView
extends Node3D
## Read-only, instanced renderer for the battle's soldiers and cosmetic effects.
## Simulation state is only read; all effect randomness is deterministic integer hashing.

const FIGURE_SCALE: float = 0.48
const FIGURE_HEIGHT: float = 1.88 * FIGURE_SCALE
const HIT_FLASH_FRAMES: int = 6
const RECOIL_FRAMES: int = 6
const POP_IN_FRAMES: int = 14
const DEATH_LIFETIME: float = 0.6
const MAX_DEATHS: int = 64
const MAX_SPARKS: int = 128
const SPARK_FRAMES: int = 6
const SPARK_SIZE_START: float = 0.12
const SPARK_SIZE_END: float = 0.32
const SPARK_HEIGHT: float = 0.6
const MAX_MUZZLES: int = 64
const MUZZLE_FRAMES: int = 3
const MUZZLE_SIZE: float = 0.34
const MUZZLE_HEIGHT: float = 0.58
const MUZZLE_FORWARD: float = 0.45
const MAX_DUST: int = 48
const DUST_FRAMES: int = 12
const DUST_ALPHA: float = 0.36
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const ENEMY_ARMOR_COLOR: Color = Color("#8c2020")
const BULLET_COLOR: Color = Color("#fff176")
const BULLET_RAPID_COLOR: Color = Color("#38bdf8")
const BULLET_SPREAD_COLOR: Color = Color("#60a5fa")
const BULLET_HEAVY_COLOR: Color = Color("#ff7043")
const BULLET_HEAVY_DAMAGE: int = 40
const BULLET_HEAVY_SCALE: float = 1.55
const BULLET_HEIGHT: float = 0.55
const MUZZLE_RIFLE_COLOR: Color = Color("#fff59d")
const MUZZLE_RAPID_COLOR: Color = Color("#67e8f9")
const MUZZLE_SPREAD_COLOR: Color = Color("#93c5fd")
const MUZZLE_HEAVY_COLOR: Color = Color("#ff9800")
const SHADOW_COLOR: Color = Color(0.06, 0.05, 0.08, 0.42)
const SHADOW_WIDTH: float = 0.56
const SHADOW_DEPTH: float = 0.40
const SHADOW_Y: float = 0.025
const DUST_COLOR: Color = Color("#d8c7a8")
const HEALTH_BAR_WIDTH: float = 0.78
const HEALTH_BAR_HEIGHT: float = 0.16
const HEALTH_BAR_GAP: float = 0.32
const HEALTH_FULL_COLOR: Color = Color("#66bb6a")
const HEALTH_LOW_COLOR: Color = Color("#ef5350")
const SPARK_START_COLOR: Color = Color("#fff9c4")
const SPARK_END_COLOR: Color = Color("#ff8f00")
const SPARK_MELEE_START_COLOR: Color = Color("#e0ffff")
const SPARK_MELEE_END_COLOR: Color = Color("#67e8f9")
const SQUAD_LEAN_SMOOTHING: float = 0.35
const JOSTLE_X: float = 0.10
const JOSTLE_Z: float = 0.14
const LEAN_HISTORY_SIZE: int = 32
const MAX_ROW_ROLL: float = 0.18
const HASH_SALT: int = 0x9E3779B9
const ORGANIC_PARAM_FLOATS: int = 8
## Row-major floats per instance: 12 transform + 4 color + 4 custom data.
const SOLDIER_FLOATS: int = 20
## Quad instances: 12 transform + 4 color.
const QUAD_FLOATS: int = 16

var ally_mm: MultiMesh
var enemy_mm: MultiMesh
var bullet_mm: MultiMesh
var death_mm: MultiMesh
var health_mm: MultiMesh
var spark_mm: MultiMesh
var shadow_mm: MultiMesh
var muzzle_mm: MultiMesh
var dust_mm: MultiMesh
var ally_instance: MultiMeshInstance3D
var enemy_instance: MultiMeshInstance3D
var bullet_instance: MultiMeshInstance3D
var death_instance: MultiMeshInstance3D
var health_instance: MultiMeshInstance3D
var spark_instance: MultiMeshInstance3D
var shadow_instance: MultiMeshInstance3D
var muzzle_instance: MultiMeshInstance3D
var dust_instance: MultiMeshInstance3D
var death_effects: Array[Dictionary] = []
var spark_effects: Array[Dictionary] = []
var muzzle_effects: Array[Dictionary] = []
var dust_effects: Array[Dictionary] = []

var _world: BattleWorld
var _ally_material: ShaderMaterial
var _hit_flashes: Dictionary = {}
var _recoils: Dictionary = {}
var _spawn_pops: Dictionary = {}
## Soldier ids are strictly monotonically increasing (BattleState.new_id, never
## reused), so any ally with id greater than this is a fresh spawn: O(1)
## pop-in detection with no per-frame id-set rebuild.
var _max_seen_ally_id: int = -1
## Reused per-frame containers: event buckets and decay expiry lists.
var _evt_killed: Dictionary = {}
var _evt_gate_losses: Dictionary = {}
var _evt_hit_targets: Dictionary = {}
var _evt_melee_targets: Dictionary = {}
var _evt_shot_owners: Dictionary = {}
var _expired_ids: Array[int] = []
var _initialized: bool = false
var _prev_squad_x: int = 0
var _squad_lean: float = 0.0
var _lateral_delta: float = 0.0
var _time: float = 0.0
var _lean_history: PackedFloat32Array = PackedFloat32Array()
var _lean_history_cursor: int = 0
var _dust_frame: int = 0
var _team_bases: Array[PackedFloat32Array] = []
var _team_colors: Array[PackedFloat32Array] = []
var _enemy_bases: Array[PackedFloat32Array] = []
var _enemy_colors: Array[PackedFloat32Array] = []
var _shadow_bases: Array[PackedFloat32Array] = []
var _bullet_basis: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_rapid: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_spread: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_heavy: PackedFloat32Array = PackedFloat32Array()
var _scratch_ally: PackedFloat32Array = PackedFloat32Array()
var _scratch_enemy: PackedFloat32Array = PackedFloat32Array()
var _scratch_bullets: PackedFloat32Array = PackedFloat32Array()
var _scratch_health: PackedFloat32Array = PackedFloat32Array()
var _scratch_sparks: PackedFloat32Array = PackedFloat32Array()
var _scratch_deaths: PackedFloat32Array = PackedFloat32Array()
var _scratch_shadows: PackedFloat32Array = PackedFloat32Array()
var _scratch_muzzles: PackedFloat32Array = PackedFloat32Array()
var _scratch_dust: PackedFloat32Array = PackedFloat32Array()
## Reused x/z visual offsets, shared by soldiers and their shadows.
var _organic_offsets: PackedFloat32Array = PackedFloat32Array()
var _organic_ids: PackedInt32Array = PackedInt32Array()
var _organic_params: PackedFloat32Array = PackedFloat32Array()
var _organic_next_id: int = -1
var _organic_ally_count: int = -1
var _organic_enemy_count: int = -1
## Leading floats of _scratch_shadows already holding the constant ally
## shadow pattern (basis, ground height, colour); only x/z change per frame.
var _shadow_const_filled: int = 0
var _prev_ally_ids: PackedInt32Array = PackedInt32Array()
var _prev_ally_xs: PackedInt32Array = PackedInt32Array()
var _prev_ally_zs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_ids: PackedInt32Array = PackedInt32Array()
var _prev_enemy_xs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_zs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_kinds: PackedInt32Array = PackedInt32Array()
var _prev_ally_count: int = 0
var _prev_enemy_count: int = 0

static var _radial_texture_cache: ImageTexture


func bind(world: BattleWorld) -> void:
	_world = world
	_hit_flashes.clear()
	_recoils.clear()
	_spawn_pops.clear()
	_max_seen_ally_id = -1
	_shadow_const_filled = 0
	death_effects.clear()
	spark_effects.clear()
	muzzle_effects.clear()
	dust_effects.clear()
	_initialized = false
	_prev_squad_x = world.state.squad_x
	_squad_lean = 0.0
	_lateral_delta = 0.0
	_time = 0.0
	_reset_lean_history()
	_organic_ids.resize(0)
	_organic_params.resize(0)
	_organic_next_id = -1
	_organic_ally_count = -1
	_organic_enemy_count = -1
	_dust_frame = 0
	_clear_previous()
	_init_constants()
	_clear_instances()
	var ally_mesh: ArrayMesh = StickMesh.build_ally()
	var enemy_mesh: ArrayMesh = StickMesh.build_enemy()
	_ally_material = _stick_material(0.0, false)
	var enemy_material: ShaderMaterial = _stick_material(1.0, false)
	var death_material: ShaderMaterial = _stick_material(0.0, true)
	ally_instance = _make_instance("Allies", ally_mesh, _ally_material, true, true)
	enemy_instance = _make_instance("Enemies", enemy_mesh, enemy_material, true, true)
	# One clean death mesh is intentional: the death shader supplies alpha fading.
	death_instance = _make_instance("Deaths", ally_mesh, death_material, true, true)
	ally_mm = ally_instance.multimesh
	enemy_mm = enemy_instance.multimesh
	death_mm = death_instance.multimesh
	var quad: QuadMesh = QuadMesh.new()
	var plain_material: StandardMaterial3D = _quad_material(false, false, false)
	health_instance = _make_instance("HealthBars", quad, plain_material, true, false)
	spark_instance = _make_instance("Sparks", quad, plain_material, true, false)
	shadow_instance = _make_instance("Shadows", quad, _quad_material(true, false, true), true, false)
	muzzle_instance = _make_instance("Muzzles", quad, _quad_material(true, true, true), true, false)
	dust_instance = _make_instance("Dust", quad, _quad_material(true, false, true), true, false)
	health_mm = health_instance.multimesh
	spark_mm = spark_instance.multimesh
	shadow_mm = shadow_instance.multimesh
	muzzle_mm = muzzle_instance.multimesh
	dust_mm = dust_instance.multimesh
	var bullet_mesh: CapsuleMesh = CapsuleMesh.new()
	bullet_mesh.radius = 0.05
	bullet_mesh.height = 0.7
	bullet_mesh.radial_segments = 8
	bullet_mesh.rings = 3
	var bullet_material: StandardMaterial3D = StandardMaterial3D.new()
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_material.albedo_color = Color.WHITE
	bullet_material.vertex_color_use_as_albedo = true
	bullet_instance = _make_instance("Bullets", bullet_mesh, bullet_material, true, false)
	bullet_mm = bullet_instance.multimesh
	var no_events: Array[Dictionary] = []
	refresh(no_events)


func _init_constants() -> void:
	_team_bases = [_basis_floats(BattleRules.ALLY)]
	_team_colors = [PackedFloat32Array([ALLY_COLOR.r, ALLY_COLOR.g, ALLY_COLOR.b, ALLY_COLOR.a])]
	_enemy_bases.clear()
	_enemy_colors.clear()
	for kind: int in BattleRules.KIND_SIZE.size():
		var basis: Basis = Basis(Vector3.UP, PI).scaled(
			Vector3.ONE * (FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])))
		_enemy_bases.append(_basis_to_floats(basis))
		var color: Color = ENEMY_COLOR if kind < BattleRules.BRUTE else ENEMY_ARMOR_COLOR
		_enemy_colors.append(PackedFloat32Array([color.r, color.g, color.b, color.a]))
	_shadow_bases.clear()
	_shadow_bases.append(_flat_basis_floats(SHADOW_WIDTH, SHADOW_DEPTH))
	for kind: int in BattleRules.KIND_SIZE.size():
		var size: float = float(BattleRules.KIND_SIZE[kind])
		_shadow_bases.append(_flat_basis_floats(SHADOW_WIDTH * size, SHADOW_DEPTH * size))
	var bullet_basis: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	_bullet_basis = _basis_to_floats(bullet_basis)
	_bullet_basis_rapid = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(0.45, 1.65, 0.45)))
	_bullet_basis_spread = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(1.25, 0.65, 1.25)))
	_bullet_basis_heavy = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3.ONE * BULLET_HEAVY_SCALE))


func _stick_material(is_enemy: float, death: bool) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://view3d/stick_death.gdshader" if death else "res://view3d/stick.gdshader") as Shader
	material.set_shader_parameter("is_enemy", is_enemy)
	if not death:
		material.set_shader_parameter("squad_lean", 0.0)
		material.set_shader_parameter("lean_history", _lean_history)
		material.set_shader_parameter("lean_cursor", 0)
		material.set_shader_parameter("ally_cols", 1)
	return material


func _quad_material(textured: bool, additive: bool, depth_never: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if textured:
		material.albedo_texture = _radial_texture()
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if depth_never:
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return material


static func _radial_texture() -> ImageTexture:
	if _radial_texture_cache != null:
		return _radial_texture_cache
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y: int in 32:
		for x: int in 32:
			var nx: float = (float(x) + 0.5) / 16.0 - 1.0
			var ny: float = (float(y) + 0.5) / 16.0 - 1.0
			var distance: float = sqrt(nx * nx + ny * ny)
			var alpha: float = clampf(1.0 - distance, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_radial_texture_cache = ImageTexture.create_from_image(image)
	return _radial_texture_cache


func _make_instance(node_name: String, mesh: Mesh, material: Material, colors: bool, custom: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.custom_aabb = AABB(Vector3(-20.0, -3.0, -120.0), Vector3(40.0, 15.0, 160.0))
	mm.instance_count = 0
	mm.visible_instance_count = 0
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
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
	if shadow_instance != null:
		shadow_instance.free()
	if muzzle_instance != null:
		muzzle_instance.free()
	if dust_instance != null:
		dust_instance.free()
	ally_instance = null
	enemy_instance = null
	bullet_instance = null
	death_instance = null
	health_instance = null
	spark_instance = null
	shadow_instance = null
	muzzle_instance = null
	dust_instance = null
	ally_mm = null
	enemy_mm = null
	bullet_mm = null
	death_mm = null
	health_mm = null
	spark_mm = null
	shadow_mm = null
	muzzle_mm = null
	dust_mm = null


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_decay_hit_flashes()
	_decay_recoils()
	_decay_spawn_pops()
	var delta: float = _frame_delta()
	_time += delta
	# Age old effects before adding this frame's events, so a new effect gets its full lifetime.
	_advance_effects(death_effects, DEATH_LIFETIME, delta)
	_advance_sparks()
	_advance_muzzles()
	_advance_dust()
	_update_squad_lean()
	_prepare_organic()
	_process_events(events)
	_emit_marching_dust()
	_write_allies(ally_mm)
	_write_enemies(enemy_mm)
	_write_shadows(shadow_mm)
	_write_health_bars(health_mm)
	_write_bullets(_world.state.bullets)
	_write_deaths()
	_write_sparks()
	_write_muzzles()
	_write_dust()
	_cache_previous()


func on_restart() -> void:
	_hit_flashes.clear()
	_recoils.clear()
	_spawn_pops.clear()
	_max_seen_ally_id = -1
	_shadow_const_filled = 0
	death_effects.clear()
	spark_effects.clear()
	muzzle_effects.clear()
	dust_effects.clear()
	_initialized = false
	_squad_lean = 0.0
	_lateral_delta = 0.0
	_time = 0.0
	_reset_lean_history()
	_organic_ids.resize(0)
	_organic_params.resize(0)
	_organic_next_id = -1
	_organic_ally_count = -1
	_organic_enemy_count = -1
	_dust_frame = 0
	if _world != null:
		_prev_squad_x = _world.state.squad_x
	if _ally_material != null:
		_ally_material.set_shader_parameter("squad_lean", 0.0)
	_clear_previous()


func _clear_previous() -> void:
	_prev_ally_count = 0
	_prev_enemy_count = 0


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
		_prev_enemy_kinds.resize(enemy_count)
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			_prev_enemy_ids[offset] = ids[i]
			_prev_enemy_xs[offset] = xs[i]
			_prev_enemy_zs[offset] = zs[i]
			_prev_enemy_kinds[offset] = kinds[i]
			offset += 1
	_prev_enemy_count = enemy_count


func _basis_floats(team: int) -> PackedFloat32Array:
	var yaw: float = 0.0 if team == BattleRules.ALLY else PI
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * FIGURE_SCALE)
	return _basis_to_floats(basis)


func _basis_to_floats(basis: Basis) -> PackedFloat32Array:
	return PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, 0.0,
		basis.x.y, basis.y.y, basis.z.y, 0.0,
		basis.x.z, basis.y.z, basis.z.z, 0.0,
	])


func _flat_basis_floats(width: float, depth: float) -> PackedFloat32Array:
	var basis: Basis = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(width, depth, 1.0))
	return _basis_to_floats(basis)


func _grow_plain(scratch: PackedFloat32Array, needed: int) -> PackedFloat32Array:
	if scratch.size() != needed:
		scratch.resize(needed)
	return scratch


func _cache_organic(id: int, index: int) -> void:
	var h0: int = _id_hash(id, 0)
	var h1: int = _id_hash(id, HASH_SALT)
	var p: int = index * ORGANIC_PARAM_FLOATS
	_organic_ids[index] = id
	_organic_params[p] = 0.6 + float(h0 & 255) * (0.8 / 255.0)
	_organic_params[p + 1] = 0.6 + float((h0 >> 8) & 255) * (0.8 / 255.0)
	_organic_params[p + 2] = TAU * float((h0 >> 16) & 255) / 256.0
	_organic_params[p + 3] = TAU * float((h0 >> 24) & 255) / 256.0
	_organic_params[p + 4] = 0.94 + float((h1 >> 21) & 255) * (0.12 / 255.0)
	var hashed_yaw: float = (float((h1 >> 13) & 255) / 255.0 - 0.5) * 0.20
	_organic_params[p + 5] = float((id * 37) % 100) / 100.0 + float((h1 >> 10) & 7)
	_organic_params[p + 6] = cos(hashed_yaw)
	_organic_params[p + 7] = sin(hashed_yaw)


func _reset_lean_history() -> void:
	if _lean_history.size() != LEAN_HISTORY_SIZE:
		_lean_history.resize(LEAN_HISTORY_SIZE)
	_lean_history.fill(0.0)
	_lean_history_cursor = 0


func _update_squad_lean() -> void:
	var current_x: int = _world.state.squad_x
	var dx: float = float(current_x - _prev_squad_x) / 1000.0
	_lateral_delta = dx
	var target: float = clampf(dx, -0.35, 0.35)
	_squad_lean = lerpf(_squad_lean, target, SQUAD_LEAN_SMOOTHING)
	_prev_squad_x = current_x
	if _lean_history.size() != LEAN_HISTORY_SIZE:
		_reset_lean_history()
	_lean_history[_lean_history_cursor] = _squad_lean
	_lean_history_cursor = (_lean_history_cursor + 1) % LEAN_HISTORY_SIZE
	if _ally_material != null:
		_ally_material.set_shader_parameter("squad_lean", _squad_lean)
		_ally_material.set_shader_parameter("lean_history", _lean_history)
		_ally_material.set_shader_parameter("lean_cursor", _lean_history_cursor)
		_ally_material.set_shader_parameter("ally_cols", Formation.cols_for(_world.state.allies.size()))


func _lean_for_row(row: int) -> float:
	# The newest sample is immediately before the write cursor. Each rank looks
	# two frames farther back, so the tilt travels through the formation.
	var delay: int = mini(row * 2, LEAN_HISTORY_SIZE - 1)
	var index: int = (_lean_history_cursor - 1 - delay + LEAN_HISTORY_SIZE) % LEAN_HISTORY_SIZE
	return clampf(_lean_history[index], -MAX_ROW_ROLL, MAX_ROW_ROLL)


static func _id_hash(id: int, salt: int) -> int:
	return (id * 2654435761 + salt) & 0xFFFFFFFF


func _jostle(id: int) -> Vector2:
	var h: int = _id_hash(id, 0)
	var r1: float = 0.6 + float(h & 255) * (0.8 / 255.0)
	var r2: float = 0.6 + float((h >> 8) & 255) * (0.8 / 255.0)
	var p1: float = TAU * float((h >> 16) & 255) / 256.0
	var p2: float = TAU * float((h >> 24) & 255) / 256.0
	return Vector2(JOSTLE_X * sin(_time * r1 + p1), JOSTLE_Z * sin(_time * r2 + p2))


func _charge_weave(id: int) -> float:
	var h: int = _id_hash(id, 0)
	var p1: float = TAU * float((h >> 16) & 255) / 256.0
	return 0.18 * sin(_time * 2.2 + p1)


func _enemy_offset(id: int, kind: int, foe: int, engaged: bool) -> Vector2:
	var offset: Vector2 = _jostle(id)
	if kind >= BattleRules.BRUTE:
		offset *= 0.5
	elif kind == BattleRules.GRUNT and foe < 0 and not engaged:
		offset.x += _charge_weave(id)
	return offset


static func _height_scale(id: int) -> float:
	var h: int = _id_hash(id, HASH_SALT)
	return 0.94 + float((h >> 21) & 255) * (0.12 / 255.0)


static func _hashed_yaw(id: int) -> float:
	var h: int = _id_hash(id, HASH_SALT)
	return (float((h >> 13) & 255) / 255.0 - 0.5) * 0.20


func _soldier_yaw(id: int) -> float:
	var h: int = _id_hash(id, HASH_SALT)
	var hashed_yaw: float = (float((h >> 13) & 255) / 255.0 - 0.5) * 0.20
	var slow_phase: float = TAU * float((h >> 29) & 7) / 8.0
	return hashed_yaw + 0.06 * sin(_time * 0.8 + slow_phase)


static func pack_cadence(phase: float, bucket: int) -> float:
	return fposmod(phase, 1.0) + float(clampi(bucket, 0, 7))


static func _pack_soldier_cadence(id: int) -> float:
	var phase: float = float((id * 37) % 100) / 100.0
	var bucket: int = (_id_hash(id, HASH_SALT) >> 10) & 7
	return pack_cadence(phase, bucket)


func _process_events(events: Array[Dictionary]) -> void:
	# Reused member buckets: cleared only when they still hold last frame's data.
	if not _evt_killed.is_empty():
		_evt_killed.clear()
	if not _evt_gate_losses.is_empty():
		_evt_gate_losses.clear()
	if not _evt_hit_targets.is_empty():
		_evt_hit_targets.clear()
	if not _evt_melee_targets.is_empty():
		_evt_melee_targets.clear()
	if not _evt_shot_owners.is_empty():
		_evt_shot_owners.clear()
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "hit" or event_type == "melee_hit":
			var target: int = int(event.get("target", event.get("id", -1)))
			if target >= 0:
				_hit_flashes[target] = HIT_FLASH_FRAMES
				if event_type == "hit":
					_evt_hit_targets[target] = int(_evt_hit_targets.get(target, 0)) + 1
				else:
					_evt_melee_targets[target] = int(_evt_melee_targets.get(target, 0)) + 1
		elif event_type == "kill":
			var id: int = int(event.get("id", -1))
			if id >= 0:
				_evt_killed[id] = int(event.get("team", BattleRules.ALLY))
		elif event_type == "gate_loss":
			var id: int = int(event.get("id", -1))
			if id >= 0:
				_evt_gate_losses[id] = int(event.get("team", BattleRules.ALLY))
		elif event_type == "shot":
			var owner: int = int(event.get("owner", -1))
			if owner >= 0:
				_recoils[owner] = RECOIL_FRAMES
				_evt_shot_owners[owner] = true
	if not _evt_killed.is_empty():
		_spawn_deaths(_evt_killed, false)
	if not _evt_gate_losses.is_empty():
		_spawn_deaths(_evt_gate_losses, true)
	if not _evt_hit_targets.is_empty() or not _evt_melee_targets.is_empty():
		_spawn_sparks(_evt_hit_targets, _evt_melee_targets)
	if not _evt_shot_owners.is_empty():
		_spawn_muzzles(_evt_shot_owners)


func _spawn_deaths(events: Dictionary, gate_loss: bool) -> void:
	for i: int in _prev_ally_count:
		var id: int = _prev_ally_ids[i]
		if events.has(id):
			_spawn_death(id, _prev_ally_xs[i], _prev_ally_zs[i], int(events[id]), BattleRules.GRUNT, gate_loss)
	for i: int in _prev_enemy_count:
		var id: int = _prev_enemy_ids[i]
		if events.has(id):
			var kind: int = clampi(_prev_enemy_kinds[i], 0, BattleRules.KIND_SIZE.size() - 1)
			_spawn_death(id, _prev_enemy_xs[i], _prev_enemy_zs[i], int(events[id]), kind, gate_loss)


func _spawn_death(id: int, x: int, z: int, team: int, kind: int, gate_loss: bool) -> void:
	while death_effects.size() >= MAX_DEATHS:
		death_effects.pop_front()
	var side: float = -1.0 if id % 2 == 0 else 1.0
	var kick: float = 0.45 + float((id * 13) % 7) * 0.08
	var peak_h: float = 0.85 + float((id * 17) % 11) * 0.05
	if gate_loss:
		peak_h = 0.65 + float((id * 17) % 7) * 0.08
		kick *= 0.65
	var direction: float = 1.0 if team == BattleRules.ALLY else -1.0
	var drift: float = (0.35 + float((id * 7) % 5) * 0.1) * direction
	var pitch_direction: float = 1.0 if id % 2 == 0 else -1.0
	death_effects.append({
		"id": id,
		"position": _map_position(x, z),
		"team": team,
		"kind": kind,
		"age": 0.0,
		"phase": float((id * 37) % 100) / 100.0,
		"gate_loss": gate_loss,
		"vx": side * kick,
		"vz": drift,
		"peak_h": peak_h,
		"pitch": (1.2 + float((id * 11) % 5) * 0.3) * pitch_direction,
		"roll": (0.9 + float((id * 19) % 5) * 0.25) * -pitch_direction,
	})


func _spawn_sparks(hit_targets: Dictionary, melee_targets: Dictionary) -> void:
	for i: int in _prev_ally_count:
		var id: int = _prev_ally_ids[i]
		if hit_targets.has(id):
			for _n: int in int(hit_targets[id]):
				_spawn_burst(id, _prev_ally_xs[i], _prev_ally_zs[i], BattleRules.GRUNT, false)
		if melee_targets.has(id):
			for _n: int in int(melee_targets[id]):
				_spawn_burst(id, _prev_ally_xs[i], _prev_ally_zs[i], BattleRules.GRUNT, true)
	for i: int in _prev_enemy_count:
		var id: int = _prev_enemy_ids[i]
		var kind: int = clampi(_prev_enemy_kinds[i], 0, BattleRules.KIND_SIZE.size() - 1)
		if hit_targets.has(id):
			for _n: int in int(hit_targets[id]):
				_spawn_burst(id, _prev_enemy_xs[i], _prev_enemy_zs[i], kind, false)
		if melee_targets.has(id):
			for _n: int in int(melee_targets[id]):
				_spawn_burst(id, _prev_enemy_xs[i], _prev_enemy_zs[i], kind, true)


func _spawn_burst(id: int, x: int, z: int, kind: int, melee: bool) -> void:
	var streak_count: int = 2 + id % 2
	var position: Vector3 = _map_position(x, z)
	position.y = SPARK_HEIGHT * float(BattleRules.KIND_SIZE[kind])
	for streak: int in streak_count:
		while spark_effects.size() >= MAX_SPARKS:
			spark_effects.pop_front()
		var hash_value: int = (id * 37 + streak * 29 + (17 if melee else 0)) % 360
		var angle: float = TAU * float(hash_value) / 360.0
		var offset: Vector3 = Vector3(cos(angle), sin(angle), float(streak) * 0.002) * 0.035
		var basis: PackedFloat32Array = _basis_to_floats(Basis(Vector3.BACK, angle))
		spark_effects.append({
			"position": position + offset,
			"frames": 0,
			"basis": basis,
			"melee": melee,
		})


func _spawn_muzzles(owners: Dictionary) -> void:
	var soldiers: Troops = _world.state.allies
	var ids: PackedInt32Array = soldiers.id
	var xs: PackedInt32Array = soldiers.x
	var zs: PackedInt32Array = soldiers.z
	var weapon: int = clampi(_world.state.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	for i: int in soldiers.size():
		if owners.has(ids[i]):
			_spawn_muzzle(xs[i], zs[i], weapon)


func _spawn_muzzle(x: int, z: int, weapon: int) -> void:
	while muzzle_effects.size() >= MAX_MUZZLES:
		muzzle_effects.pop_front()
	var position: Vector3 = _map_position(x, z)
	position.y = MUZZLE_HEIGHT
	position.z -= MUZZLE_FORWARD
	muzzle_effects.append({"position": position, "frames": 0, "weapon": weapon})


func _decay_hit_flashes() -> void:
	if _hit_flashes.is_empty():
		return
	_expired_ids.clear()
	for key: Variant in _hit_flashes.keys():
		var id: int = int(key)
		var remaining: int = int(_hit_flashes[key]) - 1
		if remaining <= 0:
			_expired_ids.append(id)
		else:
			_hit_flashes[key] = remaining
	for id: int in _expired_ids:
		_hit_flashes.erase(id)
	_expired_ids.clear()


func _decay_recoils() -> void:
	if _recoils.is_empty():
		return
	_expired_ids.clear()
	for key: Variant in _recoils.keys():
		var id: int = int(key)
		var remaining: int = int(_recoils[key]) - 1
		if remaining <= 0:
			_expired_ids.append(id)
		else:
			_recoils[key] = remaining
	for id: int in _expired_ids:
		_recoils.erase(id)
	_expired_ids.clear()


func _decay_spawn_pops() -> void:
	if _spawn_pops.is_empty():
		return
	_expired_ids.clear()
	for key: Variant in _spawn_pops.keys():
		var id: int = int(key)
		var remaining: int = int(_spawn_pops[key]) - 1
		if remaining <= 0:
			_expired_ids.append(id)
		else:
			_spawn_pops[key] = remaining
	for id: int in _expired_ids:
		_spawn_pops.erase(id)
	_expired_ids.clear()


func _write_quad_transform(buffer: PackedFloat32Array, offset: int, basis: PackedFloat32Array, origin: Vector3) -> void:
	buffer[offset + 0] = basis[0]
	buffer[offset + 1] = basis[1]
	buffer[offset + 2] = basis[2]
	buffer[offset + 3] = origin.x
	buffer[offset + 4] = basis[4]
	buffer[offset + 5] = basis[5]
	buffer[offset + 6] = basis[6]
	buffer[offset + 7] = origin.y
	buffer[offset + 8] = basis[8]
	buffer[offset + 9] = basis[9]
	buffer[offset + 10] = basis[10]
	buffer[offset + 11] = origin.z


func _write_basis_transform(buffer: PackedFloat32Array, offset: int, basis: Basis, origin: Vector3) -> void:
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


func _prepare_organic() -> void:
	var allies: Troops = _world.state.allies
	var enemy_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		enemy_count += group.soldiers.size()
	var total: int = allies.size() + enemy_count
	if _organic_next_id == _world.state.next_id and _organic_ally_count == allies.size() \
			and _organic_enemy_count == enemy_count and _organic_ids.size() >= total \
			and _organic_params.size() >= total * ORGANIC_PARAM_FLOATS:
		return
	if _organic_ids.size() < total:
		_organic_ids.resize(total)
	if _organic_params.size() < total * ORGANIC_PARAM_FLOATS:
		_organic_params.resize(total * ORGANIC_PARAM_FLOATS)
	if _organic_offsets.size() < total * 2:
		_organic_offsets.resize(total * 2)
	var index: int = 0
	for i: int in allies.size():
		var id: int = allies.id[i]
		if _organic_ids[index] != id:
			_cache_organic(id, index)
		index += 1
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		for i: int in soldiers.size():
			var id: int = soldiers.id[i]
			if _organic_ids[index] != id:
				_cache_organic(id, index)
			index += 1
	_organic_next_id = _world.state.next_id
	_organic_ally_count = allies.size()
	_organic_enemy_count = enemy_count


func _write_allies(mm: MultiMesh) -> void:
	var soldiers: Troops = _world.state.allies
	var ids: PackedInt32Array = soldiers.id
	var xs: PackedInt32Array = soldiers.x
	var zs: PackedInt32Array = soldiers.z
	var foes: PackedInt32Array = soldiers.foe
	var count: int = soldiers.size()
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_ally, needed)
	var required_offsets: int = count * 2
	if _organic_offsets.size() < required_offsets:
		_organic_offsets.resize(required_offsets)
	mm.instance_count = count
	mm.visible_instance_count = count
	var color: PackedFloat32Array = _team_colors[BattleRules.ALLY]
	var has_flashes: bool = not _hit_flashes.is_empty()
	var has_recoils: bool = not _recoils.is_empty()
	var has_pops: bool = not _spawn_pops.is_empty()
	var organic_params: PackedFloat32Array = _organic_params
	var organic_offsets: PackedFloat32Array = _organic_offsets
	var offset: int = 0
	for i: int in count:
		var id: int = ids[i]
		var p: int = i * ORGANIC_PARAM_FLOATS
		var r1: float = organic_params[p]
		var r2: float = organic_params[p + 1]
		var p1: float = organic_params[p + 2]
		var p2: float = organic_params[p + 3]
		# Inline _jostle(); shadows reuse these exact cached offsets.
		var jx: float = JOSTLE_X * sin(_time * r1 + p1)
		var jz: float = JOSTLE_Z * sin(_time * r2 + p2)
		organic_offsets[i * 2] = jx
		organic_offsets[i * 2 + 1] = jz
		var rewrite_static: bool = i >= _prev_ally_count
		if not rewrite_static:
			rewrite_static = _prev_ally_ids[i] != id
		if rewrite_static:
			var cy: float = organic_params[p + 6]
			var sy: float = organic_params[p + 7]
			var y_scale: float = FIGURE_SCALE * organic_params[p + 4]
			scratch[offset + 0] = cy * FIGURE_SCALE
			scratch[offset + 1] = 0.0
			scratch[offset + 2] = sy * FIGURE_SCALE
			scratch[offset + 4] = 0.0
			scratch[offset + 5] = y_scale
			scratch[offset + 6] = 0.0
			scratch[offset + 7] = 0.0
			scratch[offset + 8] = -sy * FIGURE_SCALE
			scratch[offset + 9] = 0.0
			scratch[offset + 10] = cy * FIGURE_SCALE
			scratch[offset + 12] = color[0]
			scratch[offset + 13] = color[1]
			scratch[offset + 14] = color[2]
			scratch[offset + 15] = color[3]
			scratch[offset + 16] = organic_params[p + 5]
		scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0 + jx
		scratch[offset + 11] = -float(zs[i]) / 1000.0 + jz
		var attack: float = 0.0
		if foes[i] >= 0:
			attack = 1.0
		elif has_recoils and _recoils.has(id):
			attack = -float(int(_recoils[id])) / float(RECOIL_FRAMES)
		scratch[offset + 17] = attack
		var flash: float = 0.0
		if has_flashes and _hit_flashes.has(id):
			flash = float(int(_hit_flashes[id])) / float(HIT_FLASH_FRAMES)
		scratch[offset + 18] = flash
		# The first snapshot establishes the starting squad without a spawn hop.
		# Ids never reuse, so id > _max_seen_ally_id is exactly "newly spawned";
		# such a soldier starts at full pop progress (POP_IN_FRAMES / POP_IN_FRAMES).
		var pop: float = 0.0
		if id > _max_seen_ally_id:
			if _initialized:
				_spawn_pops[id] = POP_IN_FRAMES
				pop = 1.0
			_max_seen_ally_id = id
		elif has_pops and _spawn_pops.has(id):
			pop = float(int(_spawn_pops[id])) / float(POP_IN_FRAMES)
		scratch[offset + 19] = pop
		offset += SOLDIER_FLOATS
	_organic_offsets = organic_offsets
	_initialized = true
	mm.buffer = scratch
	_scratch_ally = scratch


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
	var ally_count: int = _world.state.allies.size()
	var required_offsets: int = (ally_count + count) * 2
	if _organic_offsets.size() < required_offsets:
		_organic_offsets.resize(required_offsets)
	var organic_params: PackedFloat32Array = _organic_params
	var organic_offsets: PackedFloat32Array = _organic_offsets
	var enemy_index: int = 0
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
			var cache_index: int = ally_count + enemy_index
			var p: int = cache_index * ORGANIC_PARAM_FLOATS
			var r1: float = organic_params[p]
			var r2: float = organic_params[p + 1]
			var p1: float = organic_params[p + 2]
			var p2: float = organic_params[p + 3]
			# Inline _enemy_offset(); shadows reuse these exact cached offsets.
			var jx: float = JOSTLE_X * sin(_time * r1 + p1)
			var jz: float = JOSTLE_Z * sin(_time * r2 + p2)
			if kind >= BattleRules.BRUTE:
				jx *= 0.5
				jz *= 0.5
			elif kind == BattleRules.GRUNT and foes[i] < 0 and not group.engaged:
				jx += 0.18 * sin(_time * 2.2 + p1)
			organic_offsets[cache_index * 2] = jx
			organic_offsets[cache_index * 2 + 1] = jz
			var enemy_slot: int = enemy_index
			enemy_index += 1
			var flash: float = 0.0
			if has_flashes and _hit_flashes.has(id):
				flash = float(int(_hit_flashes[id])) / float(HIT_FLASH_FRAMES)
			var rewrite_static: bool = kind >= BattleRules.BRUTE or enemy_slot >= _prev_enemy_count
			if not rewrite_static:
				rewrite_static = _prev_enemy_ids[enemy_slot] != id or _prev_enemy_kinds[enemy_slot] != kind
			if rewrite_static:
				var cy: float = -organic_params[p + 6]
				var sy: float = -organic_params[p + 7]
				var kind_size: float = float(BattleRules.KIND_SIZE[kind])
				var base_scale: float = FIGURE_SCALE * kind_size
				var xz_scale: float = 1.0
				var y_scale: float = 1.0
				if kind >= BattleRules.BRUTE and flash > 0.0:
					xz_scale = 1.0 + flash * 0.10
					y_scale = 1.0 - flash * 0.06
				elif kind == BattleRules.GRUNT:
					y_scale = organic_params[p + 4]
				var x_scale: float = base_scale * xz_scale
				var y_scale_final: float = base_scale * y_scale
				scratch[offset + 0] = cy * x_scale
				scratch[offset + 1] = 0.0
				scratch[offset + 2] = sy * x_scale
				scratch[offset + 4] = 0.0
				scratch[offset + 5] = y_scale_final
				scratch[offset + 6] = 0.0
				scratch[offset + 7] = 0.0
				scratch[offset + 8] = -sy * x_scale
				scratch[offset + 9] = 0.0
				scratch[offset + 10] = cy * x_scale
				var color: PackedFloat32Array = _enemy_colors[kind]
				scratch[offset + 12] = color[0]
				scratch[offset + 13] = color[1]
				scratch[offset + 14] = color[2]
				scratch[offset + 15] = color[3]
				scratch[offset + 16] = organic_params[p + 5]
				scratch[offset + 19] = float(kind) / 3.0
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0 + jx
			scratch[offset + 11] = -float(zs[i]) / 1000.0 + jz
			scratch[offset + 17] = 1.0 if foes[i] >= 0 else 0.0
			scratch[offset + 18] = flash
			offset += SOLDIER_FLOATS
	_organic_offsets = organic_offsets
	mm.buffer = scratch
	_scratch_enemy = scratch


func _write_shadows(mm: MultiMesh) -> void:
	var allies: Troops = _world.state.allies
	var ally_count: int = allies.size()
	var enemy_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		enemy_count += group.soldiers.size()
	var count: int = ally_count + enemy_count
	var scratch: PackedFloat32Array = _grow_plain(_scratch_shadows, count * QUAD_FLOATS)
	mm.instance_count = count
	mm.visible_instance_count = count
	var ally_xs: PackedInt32Array = allies.x
	var ally_zs: PackedInt32Array = allies.z
	var ally_basis: PackedFloat32Array = _shadow_bases[0]
	# Ally shadows share one constant pattern (basis, ground height, colour); only
	# x/z change per frame. Enemy slots are rewritten in full because a slot's
	# kind shifts when groups die. Slots this frame's enemy writes may clobber
	# lose their pre-filled constants, so cap the pre-filled span at the ally area.
	var ally_slots: int = ally_count * QUAD_FLOATS
	var prefilled: int = mini(_shadow_const_filled, scratch.size())
	if enemy_count > 0 and prefilled > ally_slots:
		prefilled = ally_slots
	var offset: int = 0
	var shadow_r: float = SHADOW_COLOR.r
	var shadow_g: float = SHADOW_COLOR.g
	var shadow_b: float = SHADOW_COLOR.b
	var shadow_a: float = SHADOW_COLOR.a
	for i: int in ally_count:
		if offset >= prefilled:
			scratch[offset + 0] = ally_basis[0]
			scratch[offset + 1] = ally_basis[1]
			scratch[offset + 2] = ally_basis[2]
			scratch[offset + 4] = ally_basis[4]
			scratch[offset + 5] = ally_basis[5]
			scratch[offset + 6] = ally_basis[6]
			scratch[offset + 7] = SHADOW_Y
			scratch[offset + 8] = ally_basis[8]
			scratch[offset + 9] = ally_basis[9]
			scratch[offset + 10] = ally_basis[10]
			scratch[offset + 12] = shadow_r
			scratch[offset + 13] = shadow_g
			scratch[offset + 14] = shadow_b
			scratch[offset + 15] = shadow_a
		scratch[offset + 3] = float(ally_xs[i] - BattleRules.START_X) / 1000.0 + _organic_offsets[i * 2]
		scratch[offset + 11] = -float(ally_zs[i]) / 1000.0 + _organic_offsets[i * 2 + 1]
		offset += QUAD_FLOATS
	_shadow_const_filled = ally_slots
	var enemy_index: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			var kind: int = clampi(kinds[i], 0, BattleRules.KIND_SIZE.size() - 1)
			var basis: PackedFloat32Array = _shadow_bases[kind + 1]
			var offset_index: int = (ally_count + enemy_index) * 2
			var rewrite_slot: bool = ally_count != _prev_ally_count or enemy_index >= _prev_enemy_count
			if not rewrite_slot:
				rewrite_slot = kinds[i] != _prev_enemy_kinds[enemy_index]
			enemy_index += 1
			if rewrite_slot:
				scratch[offset + 0] = basis[0]
				scratch[offset + 1] = basis[1]
				scratch[offset + 2] = basis[2]
				scratch[offset + 4] = basis[4]
				scratch[offset + 5] = basis[5]
				scratch[offset + 6] = basis[6]
				scratch[offset + 7] = SHADOW_Y
				scratch[offset + 8] = basis[8]
				scratch[offset + 9] = basis[9]
				scratch[offset + 10] = basis[10]
				scratch[offset + 12] = shadow_r
				scratch[offset + 13] = shadow_g
				scratch[offset + 14] = shadow_b
				scratch[offset + 15] = shadow_a
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) / 1000.0 + _organic_offsets[offset_index]
			scratch[offset + 11] = -float(zs[i]) / 1000.0 + _organic_offsets[offset_index + 1]
			offset += QUAD_FLOATS
	mm.buffer = scratch
	_scratch_shadows = scratch


func _write_health_bars(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		var kinds: PackedInt32Array = group.soldiers.kind
		for i: int in group.soldiers.size():
			if kinds[i] >= BattleRules.BRUTE:
				count += 1
	var scratch: PackedFloat32Array = _grow_plain(_scratch_health, count * QUAD_FLOATS)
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
			var fraction: float = clampf(float(hps[i]) / float(BattleRules.kind_hp(kind, group.wave)), 0.0, 1.0)
			var bar_width: float = HEALTH_BAR_WIDTH * size
			var bar_height: float = HEALTH_BAR_HEIGHT * size
			var origin: Vector3 = Vector3(
				float(xs[i] - BattleRules.START_X) / 1000.0 - bar_width * (1.0 - fraction) * 0.5,
				(FIGURE_HEIGHT + HEALTH_BAR_GAP) * size, -float(zs[i]) / 1000.0)
			scratch[offset + 0] = bar_width * fraction
			scratch[offset + 1] = 0.0
			scratch[offset + 2] = 0.0
			scratch[offset + 3] = origin.x
			scratch[offset + 4] = 0.0
			scratch[offset + 5] = bar_height
			scratch[offset + 6] = 0.0
			scratch[offset + 7] = origin.y
			scratch[offset + 8] = 0.0
			scratch[offset + 9] = 0.0
			scratch[offset + 10] = 1.0
			scratch[offset + 11] = origin.z
			var color: Color = HEALTH_LOW_COLOR.lerp(HEALTH_FULL_COLOR, fraction)
			scratch[offset + 12] = color.r
			scratch[offset + 13] = color.g
			scratch[offset + 14] = color.b
			scratch[offset + 15] = color.a
			offset += QUAD_FLOATS
	mm.buffer = scratch
	_scratch_health = scratch


func _write_bullets(bullets: Shots) -> void:
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	var dmgs: PackedInt32Array = bullets.dmg
	var count: int = bullets.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_bullets, count * QUAD_FLOATS)
	bullet_mm.instance_count = count
	bullet_mm.visible_instance_count = count
	var weapon: int = clampi(_world.state.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	var offset: int = 0
	for i: int in count:
		var heavy: bool = dmgs[i] >= BULLET_HEAVY_DAMAGE
		var bullet_weapon: int = weapon
		if heavy:
			bullet_weapon = BattleRules.HEAVY
		elif bullet_weapon == BattleRules.HEAVY:
			# Damage is authoritative for heavy rounds; a heavy active weapon with
			# a light fixture bullet must not turn that bullet into a cannon slug.
			bullet_weapon = BattleRules.RIFLE
		var basis: PackedFloat32Array = _bullet_basis
		var color: Color = BULLET_COLOR
		if bullet_weapon == BattleRules.RAPID:
			basis = _bullet_basis_rapid
			color = BULLET_RAPID_COLOR
		elif bullet_weapon == BattleRules.SPREAD:
			basis = _bullet_basis_spread
			color = BULLET_SPREAD_COLOR
		elif bullet_weapon == BattleRules.HEAVY:
			basis = _bullet_basis_heavy
			color = BULLET_HEAVY_COLOR
		var origin: Vector3 = Vector3(
			float(xs[i] - BattleRules.START_X) / 1000.0, BULLET_HEIGHT, -float(zs[i]) / 1000.0)
		_write_quad_transform(scratch, offset, basis, origin)
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	bullet_mm.buffer = scratch
	_scratch_bullets = scratch


func _advance_effects(effects: Array[Dictionary], lifetime: float, delta: float) -> void:
	var index: int = effects.size() - 1
	while index >= 0:
		var age: float = float(effects[index]["age"]) + delta
		if age < lifetime:
			effects[index]["age"] = age
		else:
			effects.remove_at(index)
		index -= 1


func _write_deaths() -> void:
	var count: int = death_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_deaths, count * SOLDIER_FLOATS)
	death_mm.instance_count = count
	death_mm.visible_instance_count = count
	var offset: int = 0
	for effect: Dictionary in death_effects:
		var progress: float = clampf(float(effect["age"]) / DEATH_LIFETIME, 0.0, 1.0)
		var team: int = int(effect["team"])
		var kind: int = clampi(int(effect["kind"]), 0, BattleRules.KIND_SIZE.size() - 1)
		var origin: Vector3 = effect["position"]
		origin.x += float(effect["vx"]) * progress
		origin.z += float(effect["vz"]) * progress
		origin.y += 4.0 * progress * (1.0 - progress) * float(effect["peak_h"])
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var tumble: Basis = Basis.from_euler(Vector3(
			float(effect["pitch"]) * progress, yaw, float(effect["roll"]) * progress))
		var shrink: float = 1.0 - (0.55 if bool(effect["gate_loss"]) else 0.18) * progress
		var size: float = FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind]) * shrink
		var basis: Basis = tumble.scaled(Vector3.ONE * size)
		_write_basis_transform(scratch, offset, basis, origin)
		var color: Color = ALLY_COLOR if team == BattleRules.ALLY else ENEMY_COLOR
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		scratch[offset + 16] = float(effect["phase"])
		scratch[offset + 17] = 0.0
		scratch[offset + 18] = 0.0
		scratch[offset + 19] = float(kind) / 3.0 if team == BattleRules.ENEMY else 0.0
		offset += SOLDIER_FLOATS
	death_mm.buffer = scratch
	_scratch_deaths = scratch


func _advance_sparks() -> void:
	var index: int = spark_effects.size() - 1
	while index >= 0:
		var frames: int = int(spark_effects[index]["frames"]) + 1
		if frames < SPARK_FRAMES:
			spark_effects[index]["frames"] = frames
		else:
			spark_effects.remove_at(index)
		index -= 1


func _write_sparks() -> void:
	var count: int = spark_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_sparks, count * QUAD_FLOATS)
	spark_mm.instance_count = count
	spark_mm.visible_instance_count = count
	var offset: int = 0
	for effect: Dictionary in spark_effects:
		var progress: float = clampf(float(effect["frames"]) / float(SPARK_FRAMES), 0.0, 1.0)
		var size: float = SPARK_SIZE_START + (SPARK_SIZE_END - SPARK_SIZE_START) * progress
		var width: float = size * 0.22
		var basis: PackedFloat32Array = effect["basis"]
		var origin: Vector3 = effect["position"]
		scratch[offset + 0] = basis[0] * size
		scratch[offset + 1] = basis[1] * width
		scratch[offset + 2] = basis[2]
		scratch[offset + 3] = origin.x
		scratch[offset + 4] = basis[4] * size
		scratch[offset + 5] = basis[5] * width
		scratch[offset + 6] = basis[6]
		scratch[offset + 7] = origin.y
		scratch[offset + 8] = basis[8] * size
		scratch[offset + 9] = basis[9] * width
		scratch[offset + 10] = basis[10]
		scratch[offset + 11] = origin.z
		var color: Color
		if bool(effect["melee"]):
			color = SPARK_MELEE_START_COLOR.lerp(SPARK_MELEE_END_COLOR, progress)
		else:
			color = SPARK_START_COLOR.lerp(SPARK_END_COLOR, progress)
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	spark_mm.buffer = scratch
	_scratch_sparks = scratch


func _advance_muzzles() -> void:
	var index: int = muzzle_effects.size() - 1
	while index >= 0:
		var frames: int = int(muzzle_effects[index]["frames"]) + 1
		if frames < MUZZLE_FRAMES:
			muzzle_effects[index]["frames"] = frames
		else:
			muzzle_effects.remove_at(index)
		index -= 1


func _write_muzzles() -> void:
	var count: int = muzzle_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_muzzles, count * QUAD_FLOATS)
	muzzle_mm.instance_count = count
	muzzle_mm.visible_instance_count = count
	var offset: int = 0
	for effect: Dictionary in muzzle_effects:
		var progress: float = clampf(float(effect["frames"]) / float(MUZZLE_FRAMES), 0.0, 1.0)
		var weapon: int = clampi(int(effect["weapon"]), 0, BattleRules.WEAPON_NAMES.size() - 1)
		var size: float = MUZZLE_SIZE * (1.0 + progress * 0.25)
		if weapon == BattleRules.HEAVY:
			size *= 1.5
		var origin: Vector3 = effect["position"]
		scratch[offset + 0] = size
		scratch[offset + 1] = 0.0
		scratch[offset + 2] = 0.0
		scratch[offset + 3] = origin.x
		scratch[offset + 4] = 0.0
		scratch[offset + 5] = size
		scratch[offset + 6] = 0.0
		scratch[offset + 7] = origin.y
		scratch[offset + 8] = 0.0
		scratch[offset + 9] = 0.0
		scratch[offset + 10] = 1.0
		scratch[offset + 11] = origin.z
		var color: Color = MUZZLE_RIFLE_COLOR
		if weapon == BattleRules.RAPID:
			color = MUZZLE_RAPID_COLOR
		elif weapon == BattleRules.SPREAD:
			color = MUZZLE_SPREAD_COLOR
		elif weapon == BattleRules.HEAVY:
			color = MUZZLE_HEAVY_COLOR
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	muzzle_mm.buffer = scratch
	_scratch_muzzles = scratch


func _advance_dust() -> void:
	var index: int = dust_effects.size() - 1
	while index >= 0:
		var frames: int = int(dust_effects[index]["frames"]) + 1
		if frames < DUST_FRAMES:
			dust_effects[index]["frames"] = frames
		else:
			dust_effects.remove_at(index)
		index -= 1


func _emit_marching_dust() -> void:
	_dust_frame += 1
	var allies: Troops = _world.state.allies
	if not allies.is_empty():
		var interval: int = 3 if absf(_lateral_delta) > 0.05 else 6
		if _dust_frame % interval == 0:
			var cols: int = mini(Formation.cols_for(allies.size()), allies.size())
			_emit_dust(allies.x[0], allies.z[0], 1.0, true)
			if cols > 1:
				_emit_dust(allies.x[cols - 1], allies.z[cols - 1], 1.0, true)
	if _dust_frame == 1 or _dust_frame % 8 == 0:
		for group: EnemyGroup in _world.state.groups:
			var soldiers: Troops = group.soldiers
			var xs: PackedInt32Array = soldiers.x
			var zs: PackedInt32Array = soldiers.z
			var kinds: PackedInt32Array = soldiers.kind
			for i: int in soldiers.size():
				var kind: int = kinds[i]
				if kind >= BattleRules.GIANT:
					_emit_dust(xs[i], zs[i], float(BattleRules.KIND_SIZE[kind]), false)


func _emit_dust(x: int, z: int, size: float, behind: bool) -> void:
	while dust_effects.size() >= MAX_DUST:
		dust_effects.pop_front()
	var position: Vector3 = _map_position(x, z)
	position.y = 0.035
	if behind:
		position.z += 0.22 * size
	var basis: PackedFloat32Array = _flat_basis_floats(0.18 * size, 0.12 * size)
	var drift: Vector3 = Vector3(0.0, 0.12, 0.08 if behind else 0.0)
	dust_effects.append({"position": position, "frames": 0, "basis": basis, "drift": drift})


func _write_dust() -> void:
	var count: int = dust_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_dust, count * QUAD_FLOATS)
	dust_mm.instance_count = count
	dust_mm.visible_instance_count = count
	var offset: int = 0
	for effect: Dictionary in dust_effects:
		var progress: float = clampf(float(effect["frames"]) / float(DUST_FRAMES), 0.0, 1.0)
		var expansion: float = 1.0 + progress * 0.8
		var basis: PackedFloat32Array = effect["basis"]
		var origin: Vector3 = effect["position"] + effect["drift"] * progress
		_write_quad_transform(scratch, offset, basis, origin)
		scratch[offset + 0] *= expansion
		scratch[offset + 1] *= expansion
		scratch[offset + 2] *= expansion
		scratch[offset + 4] *= expansion
		scratch[offset + 5] *= expansion
		scratch[offset + 6] *= expansion
		scratch[offset + 8] *= expansion
		scratch[offset + 9] *= expansion
		scratch[offset + 10] *= expansion
		var color: Color = DUST_COLOR
		color.a = DUST_ALPHA * (1.0 - progress)
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	dust_mm.buffer = scratch
	_scratch_dust = scratch


func _map_position(x: int, z: int) -> Vector3:
	return Vector3(float(x - BattleRules.START_X) / 1000.0, 0.0, -float(z) / 1000.0)


func _frame_delta() -> float:
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0
