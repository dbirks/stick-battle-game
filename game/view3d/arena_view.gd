class_name ArenaView extends Node3D
## Procedural battlefield and portrait chase camera. Simulation coordinates are
## converted only at the view boundary: x=5000 -> 0 m, z=0 -> 0 m.

const CAMERA_HEIGHT: float = 12.5
const CAMERA_BACK: float = 22.0
const CAMERA_PITCH: float = -15.0
const CAMERA_FOV: float = 55.0
const TRACK_WIDTH: float = 10.0
const TRACK_LENGTH: float = 220.0
const TRACK_CENTER_Z: float = -75.0
const FOLLOW_AMOUNT: float = 0.30
const SHAKE_LIMIT: float = 0.10

var _world: BattleWorld
var _camera: Camera3D
var _ground_material: ShaderMaterial
var _scenery: ArenaScenery
var _camera_x: float = 0.0
var _scroll: float = 0.0
var _shake_frames: int = 0
var _shake_amplitude: float = 0.0
var _shake_phase: float = 0.0


func _ready() -> void:
	if _camera != null:
		_camera.current = true


func bind(world: BattleWorld) -> void:
	_world = world
	_scroll = _tick_scroll()
	if _camera != null:
		_camera_x = _desired_camera_x()
		_update_camera()
		_update_ground()
		_scenery.refresh(_world.state.tick)
		return
	_build_environment()
	_build_ground()
	_build_scenery()
	_camera_x = _desired_camera_x()
	_build_camera()
	_update_ground()


func on_restart() -> void:
	_scroll = 0.0
	_shake_frames = 0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_camera_x = _desired_camera_x()
	if _world != null:
		_scroll = _tick_scroll()
		_scenery.refresh(_world.state.tick)
	_update_ground()
	_update_camera()


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_scroll = _tick_scroll()
	_update_ground()
	_scenery.refresh(_world.state.tick)
	_camera_x = lerpf(_camera_x, _desired_camera_x(), 0.12)
	for event: Dictionary in events:
		if String(event.get("type", "")) == "engage":
			if _shake_frames == 0:
				_shake_amplitude = 0.0
			_shake_amplitude = minf(SHAKE_LIMIT, _shake_amplitude + 0.035)
			_shake_frames = 12
	_update_camera()


func _tick_scroll() -> float:
	if _world == null:
		return 0.0
	return float(_world.state.tick) * float(BattleRules.GATE_SPEED) / 1000.0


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


func _build_environment() -> void:
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.name = "BattleEnvironment"
	var environment: Environment = Environment.new()
	var sky_material: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#4f9fe8")
	sky_material.sky_horizon_color = Color("#d5edff")
	sky_material.sky_curve = 0.18
	sky_material.ground_bottom_color = Color("#b7d3c0")
	sky_material.ground_horizon_color = Color("#d5edff")
	sky_material.sun_angle_max = 20.0
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.fog_enabled = true
	environment.fog_light_color = Color("#c4e2f2")
	environment.fog_light_energy = 0.8
	environment.fog_density = 0.006
	environment.fog_aerial_perspective = 0.15
	environment.fog_sky_affect = 0.2
	environment.fog_depth_begin = 85.0
	environment.fog_depth_end = 220.0
	world_environment.environment = environment
	add_child(world_environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	sun.light_color = Color("#fff1cf")
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	add_child(sun)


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
	_camera.far = 240.0
	_camera.rotation_degrees = Vector3(CAMERA_PITCH, 0.0, 0.0)
	add_child(_camera)
	_update_camera()
	_camera.current = true
