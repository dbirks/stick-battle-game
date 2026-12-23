class_name ArenaView extends Node3D
## Procedural battlefield and portrait chase camera. Simulation coordinates are
## converted only at the view boundary: x=5000 -> 0 m, z=0 -> 0 m.

const CAMERA_HEIGHT: float = 12.5
const CAMERA_BACK: float = 22.0
const CAMERA_PITCH: float = -15.0
const CAMERA_FOV: float = 55.0
const FOV_MIN: float = 52.0
const FOV_MAX: float = 60.0
const FOV_PUNCH: float = 1.6
const TRACK_WIDTH: float = 10.0
const TRACK_LENGTH: float = 270.0
const TRACK_CENTER_Z: float = -100.0
const FOLLOW_AMOUNT: float = 0.30
const SHAKE_LIMIT: float = 0.10

var _world: BattleWorld
var _camera: Camera3D
var _ground_material: ShaderMaterial
var _scenery: ArenaScenery
var _sky_material: ProceduralSkyMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _camera_x: float = 0.0
var _cam_vx: float = 0.0
var _scroll: float = 0.0
var _shake_frames: int = 0
var _shake_amplitude: float = 0.0
var _shake_phase: float = 0.0
var _fov_bonus: float = 0.0
var _fov_punch: float = 0.0


func _ready() -> void:
	if _camera != null:
		_camera.current = true


func bind(world: BattleWorld) -> void:
	_world = world
	_scroll = _tick_scroll()
	_cam_vx = 0.0
	_fov_punch = 0.0
	_fov_bonus = _target_fov_bonus()
	if _camera != null:
		_camera_x = _desired_camera_x()
		_camera.rotation.z = 0.0
		_update_camera()
		_update_ground()
		_scenery.refresh(_world.state.tick)
		_update_mood()
		return
	_build_environment()
	_build_ground()
	_build_scenery()
	_camera_x = _desired_camera_x()
	_build_camera()
	_update_ground()
	_update_mood()


func on_restart() -> void:
	_scroll = 0.0
	_shake_frames = 0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_cam_vx = 0.0
	_fov_punch = 0.0
	_camera_x = _desired_camera_x()
	_fov_bonus = _target_fov_bonus()
	if _world != null:
		_scroll = _tick_scroll()
		_scenery.refresh(_world.state.tick)
		_update_mood()
	_update_ground()
	_update_camera()


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_scroll = _tick_scroll()
	_update_ground()
	_scenery.refresh(_world.state.tick)
	var new_x: float = lerpf(_camera_x, _desired_camera_x(), 0.12)
	_cam_vx = new_x - _camera_x
	_camera_x = new_x
	_fov_punch = lerpf(_fov_punch, 0.0, 0.16)
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "engage":
			_add_shake(0.035)
		elif event_type == "gate":
			var op: String = String(event.get("op", ""))
			if _is_ally_event(event):
				if op == "div" or op == "sub":
					_add_shake(0.065)
				elif op == "mul":
					_add_shake(0.035)
			if op == "mul":
				_fov_punch = minf(3.2, _fov_punch + FOV_PUNCH)
		elif event_type == "group_destroyed":
			_add_shake(0.06)
		elif event_type == "pickup":
			_add_shake(0.03)
			if bool(event.get("taken", false)):
				_fov_punch = minf(3.2, _fov_punch + FOV_PUNCH)
	_fov_bonus = lerpf(_fov_bonus, _target_fov_bonus(), 0.12)
	_update_mood()
	_update_camera()


func _is_ally_event(event: Dictionary) -> bool:
	return int(event.get("team", BattleRules.ALLY)) == BattleRules.ALLY


func _add_shake(amount: float) -> void:
	if _shake_frames == 0:
		_shake_amplitude = 0.0
	_shake_amplitude = minf(SHAKE_LIMIT, _shake_amplitude + amount)
	_shake_frames = 12


func _boss_alive() -> bool:
	if _world == null:
		return false
	for group: EnemyGroup in _world.state.groups:
		if group.kind == BattleRules.BOSS and group.soldiers.size() > 0:
			return true
	return false


func _target_fov_bonus() -> float:
	if _world == null:
		return 0.0
	var army_bonus: float = 3.0 * clampf(float(_world.state.allies.size()) / 600.0, 0.0, 1.0)
	if _boss_alive():
		return maxf(army_bonus, 1.5)
	return army_bonus


func _update_mood() -> void:
	if _world == null or _sky_material == null or _environment == null or _sun == null:
		return
	var top: Color = Color("#4295e8")
	var horizon: Color = Color("#cfeaff")
	var sun_color: Color = Color("#fff3d6")
	var wave: int = _world.state.wave
	if wave >= 4 or _boss_alive():
		top = Color("#4c5b9e")
		horizon = Color("#f7b28a")
		sun_color = Color("#ffbe85")
	elif wave >= 2:
		top = Color("#3d82d6")
		horizon = Color("#f5d8b2")
		sun_color = Color("#ffe0a8")
	var blend: float = 0.08
	_sky_material.sky_top_color = _sky_material.sky_top_color.lerp(top, blend)
	_sky_material.sky_horizon_color = _sky_material.sky_horizon_color.lerp(horizon, blend)
	_sky_material.ground_horizon_color = _sky_material.ground_horizon_color.lerp(horizon, blend)
	_environment.fog_light_color = _environment.fog_light_color.lerp(horizon, blend)
	_sun.light_color = _sun.light_color.lerp(sun_color, blend)


func _tick_scroll() -> float:
	if _world == null:
		return 0.0
	return float(_world.state.tick) * float(_world.state.march_speed) / 1000.0


func _update_ground() -> void:
	if _ground_material != null:
		_ground_material.set_shader_parameter("scroll", _scroll)


func _desired_camera_x() -> float:
	if _world == null:
		return 0.0
	var offset: float = (float(_world.state.squad_x) - 5000.0) / 1000.0
	return clampf(offset * FOLLOW_AMOUNT, -1.5, 1.5)


func _update_camera() -> void:
	if _camera == null:
		return
	var shake: Vector3 = Vector3.ZERO
	if _shake_frames > 0:
		# Unit circle in Y/Z keeps displacement capped without affecting lateral follow.
		shake = Vector3(0.0, sin(_shake_phase), cos(_shake_phase)) * _shake_amplitude
		_shake_phase += 1.7
		_shake_frames -= 1
		if _shake_frames == 0:
			_shake_amplitude = 0.0
	_camera.position = Vector3(_camera_x, CAMERA_HEIGHT, CAMERA_BACK) + shake
	var target_roll: float = clampf(-_cam_vx * 0.55, -0.028, 0.028)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, 0.18)
	_camera.fov = clampf(CAMERA_FOV + _fov_bonus + _fov_punch, FOV_MIN, FOV_MAX)


func _build_environment() -> void:
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.name = "BattleEnvironment"
	_environment = Environment.new()
	_sky_material = ProceduralSkyMaterial.new()
	_sky_material.sky_top_color = Color("#4295e8")
	_sky_material.sky_horizon_color = Color("#cfeaff")
	_sky_material.sky_curve = 0.18
	_sky_material.ground_bottom_color = Color("#b7d3c0")
	_sky_material.ground_horizon_color = Color("#cfeaff")
	_sky_material.sun_angle_max = 20.0
	var sky: Sky = Sky.new()
	sky.sky_material = _sky_material
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_energy = 0.65
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	# Keep the fog beyond the 60 m enemy visibility line.
	_environment.fog_light_color = Color("#cfeaff")
	_environment.fog_light_energy = 0.8
	# Depth fog uses density as its strength multiplier; keep it at full strength.
	_environment.fog_density = 1.0
	_environment.fog_aerial_perspective = 0.25
	_environment.fog_sky_affect = 0.3
	_environment.fog_depth_begin = 125.0
	_environment.fog_depth_end = 265.0
	world_environment.environment = _environment
	add_child(world_environment)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	_sun.light_color = Color("#fff3d6")
	_sun.light_energy = 1.1
	_sun.shadow_enabled = false
	add_child(_sun)


func _build_ground() -> void:
	var terrain: MeshInstance3D = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = ArenaGeometry.terrain_mesh()
	terrain.material_override = ArenaGeometry.terrain_material()
	add_child(terrain)
	var track: MeshInstance3D = MeshInstance3D.new()
	track.name = "Track"
	var track_mesh: PlaneMesh = PlaneMesh.new()
	track_mesh.size = Vector2(TRACK_WIDTH, TRACK_LENGTH)
	track.mesh = track_mesh
	track.position = Vector3(0.0, 0.0, TRACK_CENTER_Z)
	var material: Material = ArenaGeometry.solid_material(Color("#8b7355"))
	var shader: Shader = load("res://view3d/arena_ground.gdshader") as Shader
	if shader != null:
		var shader_material: ShaderMaterial = ShaderMaterial.new()
		shader_material.shader = shader
		shader_material.set_shader_parameter("road_length", TRACK_LENGTH)
		shader_material.set_shader_parameter("scroll", _scroll)
		_ground_material = shader_material
		material = shader_material
	track.material_override = material
	add_child(track)


func _build_scenery() -> void:
	_scenery = ArenaScenery.new()
	_scenery.setup(self)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = CAMERA_FOV
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.near = 0.1
	_camera.far = 320.0
	_camera.rotation_degrees = Vector3(CAMERA_PITCH, 0.0, 0.0)
	add_child(_camera)
	_update_camera()
	_camera.current = true
