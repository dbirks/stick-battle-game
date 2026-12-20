class_name ArenaView extends Node3D
## Procedural battlefield and portrait chase camera. Simulation coordinates are
## converted only at the view boundary: x=5000 -> 0 m, z=0 -> 0 m.

const CAMERA_HEIGHT: float = 12.0
const CAMERA_BACK: float = 21.0
const CAMERA_PITCH: float = -17.0
const CAMERA_FOV: float = 55.0
const TRACK_WIDTH: float = 10.0
const TRACK_LENGTH: float = 120.0
const TRACK_CENTER_Z: float = -45.0
const FOLLOW_AMOUNT: float = 0.30
const SHAKE_LIMIT: float = 0.10

var _world: BattleWorld
var _camera: Camera3D
var _ground_material: ShaderMaterial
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
	if _camera != null:
		_camera_x = _desired_camera_x()
		_update_camera()
		return
	_build_environment()
	_build_ground()
	_build_track()
	_build_scenery()
	_camera_x = _desired_camera_x()
	_build_camera()


func on_restart() -> void:
	_scroll = 0.0
	_shake_frames = 0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_camera_x = _desired_camera_x()
	if _ground_material != null:
		_ground_material.set_shader_parameter("scroll", _scroll)
	_update_camera()


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	# This is deliberately frame-based visual motion, not simulation time.
	_scroll = fmod(_scroll + 0.04, 1000.0)
	if _ground_material != null:
		_ground_material.set_shader_parameter("scroll", _scroll)
	_camera_x = lerpf(_camera_x, _desired_camera_x(), 0.12)
	for event: Dictionary in events:
		if String(event.get("type", "")) == "engage":
			if _shake_frames == 0:
				_shake_amplitude = 0.0
			_shake_amplitude = minf(SHAKE_LIMIT, _shake_amplitude + 0.035)
			_shake_frames = 12
	_update_camera()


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
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#8fd3ff")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d9e8ff")
	environment.ambient_light_energy = 0.75
	environment.fog_enabled = true
	environment.fog_light_color = Color("#8fd3ff")
	environment.fog_density = 0.018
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
	var outside: MeshInstance3D = MeshInstance3D.new()
	outside.name = "OutsideGround"
	var outside_mesh: PlaneMesh = PlaneMesh.new()
	outside_mesh.size = Vector2(80.0, 160.0)
	outside.mesh = outside_mesh
	outside.material_override = _material(Color("#4d9b52"))
	outside.position = Vector3(0.0, -0.04, -45.0)
	add_child(outside)
	var track: MeshInstance3D = MeshInstance3D.new()
	track.name = "Track"
	var track_mesh: PlaneMesh = PlaneMesh.new()
	track_mesh.size = Vector2(TRACK_WIDTH, TRACK_LENGTH)
	track.mesh = track_mesh
	track.position = Vector3(0.0, 0.0, TRACK_CENTER_Z)
	var material: Material = _material(Color("#407a52"))
	var shader: Shader = load("res://view3d/arena_ground.gdshader") as Shader
	if shader != null:
		var shader_material: ShaderMaterial = ShaderMaterial.new()
		shader_material.shader = shader
		shader_material.set_shader_parameter("scroll", _scroll)
		_ground_material = shader_material
		material = shader_material
	track.material_override = material
	add_child(track)


func _build_track() -> void:
	for side: float in [-1.0, 1.0]:
		var rail: MeshInstance3D = MeshInstance3D.new()
		rail.name = "EdgeRail"
		var rail_mesh: BoxMesh = BoxMesh.new()
		rail_mesh.size = Vector3(0.18, 0.24, TRACK_LENGTH)
		rail.mesh = rail_mesh
		rail.material_override = _material(Color("#ffd166"))
		rail.position = Vector3(side * 5.05, 0.12, TRACK_CENTER_Z)
		add_child(rail)


func _build_scenery() -> void:
	for i: int in range(14):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var x: float = side * (7.0 + float((row * 3) % 4) * 1.3)
		var z: float = 9.0 - float(row) * 15.0 - float((i * 7) % 5)
		_make_tree(Vector3(x, 0.0, z), 0.85 + float((i * 11) % 5) * 0.07, i % 2 == 0)
	for i: int in range(10):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * (6.2 + float((i * 3) % 3) * 0.8)
		var z: float = 3.0 - float(i) * 10.0
		_make_rock(Vector3(x, 0.0, z), i)


func _make_tree(at: Vector3, scale_amount: float, alternate: bool) -> void:
	var trunk: MeshInstance3D = MeshInstance3D.new()
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.12 * scale_amount
	trunk_mesh.bottom_radius = 0.18 * scale_amount
	trunk_mesh.height = 1.4 * scale_amount
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	trunk.mesh = trunk_mesh
	trunk.material_override = _material(Color("#8b5a3c"))
	trunk.position = at + Vector3(0.0, 0.7 * scale_amount, 0.0)
	add_child(trunk)
	var crown: MeshInstance3D = MeshInstance3D.new()
	var crown_mesh: SphereMesh = SphereMesh.new()
	crown_mesh.radius = 0.85 * scale_amount
	crown_mesh.height = 1.8 * scale_amount
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 4
	crown.mesh = crown_mesh
	crown.material_override = _material(Color("#2fbf71") if alternate else Color("#73d13d"))
	crown.position = at + Vector3(0.0, 1.8 * scale_amount, 0.0)
	add_child(crown)


func _make_rock(at: Vector3, index: int) -> void:
	var rock: MeshInstance3D = MeshInstance3D.new()
	var rock_mesh: BoxMesh = BoxMesh.new()
	rock_mesh.size = Vector3(0.7 + float(index % 3) * 0.2, 0.45, 0.6 + float(index % 2) * 0.25)
	rock.mesh = rock_mesh
	rock.material_override = _material(Color("#8d99ae") if index % 2 == 0 else Color("#b0a58a"))
	rock.position = at + Vector3(0.0, 0.225, 0.0)
	rock.rotation_degrees.y = float((index * 37) % 90)
	add_child(rock)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ChaseCamera"
	_camera.fov = CAMERA_FOV
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.near = 0.1
	_camera.far = 180.0
	_camera.rotation_degrees = Vector3(CAMERA_PITCH, 0.0, 0.0)
	add_child(_camera)
	_update_camera()
	_camera.current = true


func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material
