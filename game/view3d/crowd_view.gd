class_name CrowdView
extends Node3D
## Read-only renderer for the battle simulation's soldiers, bullets and deaths.
## Team and death figures share the procedural mesh and its vertex-shader poses.

const FIGURE_SCALE: float = 0.48 # 1.88 m mesh -> 0.9024 m figures.
const HIT_FLASH_FRAMES: int = 6
const DEATH_LIFETIME: float = 0.6
const MAX_DEATHS: int = 64
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const BULLET_COLOR: Color = Color("#fff176")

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
var _positions: Dictionary = {}
var _hit_flashes: Dictionary = {}


func bind(world: BattleWorld) -> void:
	_world = world
	_positions.clear()
	_hit_flashes.clear()
	death_effects.clear()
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


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	# Age old flashes first, then let this frame's events start a fresh six-frame flash.
	_decay_hit_flashes()
	_process_events(events)
	var allies: Array[BSoldier] = _world.state.allies.duplicate()
	var enemies: Array[BSoldier] = []
	for group: EnemyGroup in _world.state.groups:
		enemies.append_array(group.soldiers)
	_write_soldiers(ally_mm, allies, BattleRules.ALLY)
	_write_soldiers(enemy_mm, enemies, BattleRules.ENEMY)
	_write_bullets(_world.state.bullets)
	_advance_deaths(_frame_delta())
	_write_deaths()
	# Kill events refer to the previous frame's position, so cache only after events.
	_cache_positions(allies, enemies)


func on_restart() -> void:
	_hit_flashes.clear()
	death_effects.clear()
	_positions.clear()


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
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "hit" or event_type == "melee_hit":
			# The contract calls this field target; id is accepted for small fixtures too.
			var target: int = int(event.get("target", event.get("id", -1)))
			if target >= 0:
				_hit_flashes[target] = HIT_FLASH_FRAMES
		elif event_type == "kill":
			_spawn_death(int(event.get("id", -1)), int(event.get("team", BattleRules.ALLY)))


func _decay_hit_flashes() -> void:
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


func _spawn_death(id: int, team: int) -> void:
	if not _positions.has(id):
		return
	while death_effects.size() >= MAX_DEATHS:
		death_effects.pop_front()
	death_effects.append({
		"position": _positions[id],
		"team": team,
		"age": 0.0,
		"phase": _phase_for_id(id),
	})


func _cache_positions(allies: Array[BSoldier], enemies: Array[BSoldier]) -> void:
	_positions.clear()
	for soldier: BSoldier in allies:
		_positions[soldier.id] = _map_position(soldier.x, soldier.z)
	for soldier: BSoldier in enemies:
		_positions[soldier.id] = _map_position(soldier.x, soldier.z)


func _write_soldiers(mm: MultiMesh, soldiers: Array[BSoldier], team: int) -> void:
	var count: int = soldiers.size()
	mm.instance_count = count
	mm.visible_instance_count = count
	var buffer := PackedFloat32Array()
	var color: Color = ALLY_COLOR if team == BattleRules.ALLY else ENEMY_COLOR
	for index: int in count:
		var soldier: BSoldier = soldiers[index]
		var basis: Basis = _soldier_basis(team)
		buffer.append_array(_transform_floats(basis, _map_position(soldier.x, soldier.z)))
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		buffer.append_array(PackedFloat32Array([
			_phase_for_id(soldier.id),
			1.0 if soldier.foe_id >= 0 else 0.0,
			float(int(_hit_flashes.get(soldier.id, 0))) / float(HIT_FLASH_FRAMES),
			0.0,
		]))
	mm.buffer = buffer


func _soldier_basis(team: int) -> Basis:
	# The mesh's forward is -Z: identity for allies, a half turn for enemies (+Z).
	var yaw: float = 0.0 if team == BattleRules.ALLY else PI
	return Basis(Vector3.UP, yaw).scaled(Vector3.ONE * FIGURE_SCALE)


func _map_position(x: int, z: int) -> Vector3:
	return Vector3(float(x - BattleRules.START_X) / 1000.0, 0.0, -float(z) / 1000.0)


func _phase_for_id(id: int) -> float:
	return float((id * 37) % 100) / 100.0


func _transform_floats(basis: Basis, origin: Vector3) -> PackedFloat32Array:
	# Godot 4.7 row-major buffer order, with origin in column four of each row:
	# x.x, y.x, z.x, origin.x, x.y, y.y, z.y, origin.y, x.z, y.z, z.z, origin.z.
	return PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, origin.x,
		basis.x.y, basis.y.y, basis.z.y, origin.y,
		basis.x.z, basis.y.z, basis.z.z, origin.z,
	])


func _write_bullets(bullets: Array[Bullet]) -> void:
	var count: int = bullets.size()
	bullet_mm.instance_count = count
	bullet_mm.visible_instance_count = count
	var buffer := PackedFloat32Array()
	var basis := Basis(Vector3.RIGHT, PI * 0.5)
	for bullet: Bullet in bullets:
		var origin: Vector3 = _map_position(bullet.x, bullet.z)
		origin.y = 0.55
		buffer.append_array(_transform_floats(basis, origin))
	bullet_mm.buffer = buffer


func _advance_deaths(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for effect: Dictionary in death_effects:
		var age: float = float(effect["age"]) + delta
		if age < DEATH_LIFETIME:
			effect["age"] = age
			kept.append(effect)
	death_effects = kept


func _write_deaths() -> void:
	var count: int = death_effects.size()
	death_mm.instance_count = count
	death_mm.visible_instance_count = count
	var buffer := PackedFloat32Array()
	for effect: Dictionary in death_effects:
		var progress: float = clampf(float(effect["age"]) / DEATH_LIFETIME, 0.0, 1.0)
		var team: int = int(effect["team"])
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var fall := Basis(Vector3.RIGHT, progress * PI * 0.5)
		var basis: Basis = (Basis(Vector3.UP, yaw) * fall).scaled(
			Vector3.ONE * FIGURE_SCALE * (1.0 - 0.15 * progress))
		var origin: Vector3 = effect["position"]
		buffer.append_array(_transform_floats(basis, origin))
		var color: Color = ALLY_COLOR if team == BattleRules.ALLY else ENEMY_COLOR
		color.a = 1.0 - progress
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		buffer.append_array(PackedFloat32Array([float(effect["phase"]), 0.0, 0.0, 0.0]))
	death_mm.buffer = buffer


func _frame_delta() -> float:
	# Cosmetic effects use rendered-frame time; the simulation remains tick-driven.
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0
