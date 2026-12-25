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
const SPEED_LINE_COUNT: int = 48
const SPEED_LINE_NEAR_Z: float = 24.0
const SPEED_LINE_FAR_Z: float = -180.0
const SPEED_LINE_SPAN: float = 204.0
const SPEED_LINE_TRANSFORM_FLOATS: int = 12
const FRENZY_MOOD_BLEND: float = 0.08
# ADR-0022: while a clash stops the road the camera eases a little closer to
# the clash line, and eases back out after; route themes lerp over ~1.5 s.
const CLASH_ZOOM_TARGET: float = 0.94
const CLASH_ZOOM_BLEND: float = 0.06
const ROUTE_MOOD_BLEND: float = 0.012
# ADR-0023 branch roads: a 2-sign fork leaves one inner border between the
# branch roads, a 3-sign fork two; the median rigs are built once and only
# re-transformed every frame (no per-frame node creation). Two independent
# pools exist: one for the upcoming fork ahead (full BRANCH_LEN) and one for
# the branch the army is already on (scaled to branch_run + branch_z, so an
# early rejoin before the next fork shortens it); both can show at once.
const MEDIAN_RIG_COUNT: int = 2
const BRANCH_LEN_M: float = float(BattleRules.BRANCH_LEN) / 1000.0
# ADR-0023: white edge lines hug the median curb (just outside the 1.2 m
# footprint, flat on the dirt); the nose signpost stands on the split wedge.
const MEDIAN_LINE_OFFSET: float = 0.72
const MEDIAN_LINE_WIDTH: float = 0.09
const MEDIAN_LINE_Y: float = 0.016
const MEDIAN_NOSE_SIGN_Z: float = -1.55
const MEDIAN_TAIL_SIGN_BACK: float = 1.5
# ADR-0023 camera cue: while the army is inside a branch road the camera
# drops a little and the FOV narrows for the squeeze; both ease back out at
# branch_end. The squeeze keeps the FOV at or above FOV_MIN at full mood.
const BRANCH_MOOD_BLEND: float = 0.05
const BRANCH_HEIGHT_DROP: float = 0.05
const BRANCH_FOV_SQUEEZE: float = 2.8
# Per-route world tints (index matches BattleRules.ROUTE_NAMES): sky top,
# horizon/fog, sunlight and the ground mix colour.
const ROUTE_THEMES: Array[Dictionary] = [
	{"top": Color("#4aa8e8"), "horizon": Color("#dff2d0"), "sun": Color("#fffbe8"), "ground": Color("#6fae5f")},
	{"top": Color("#d88a4a"), "horizon": Color("#ffd9a3"), "sun": Color("#ffce85"), "ground": Color("#d9a35c")},
	# v6 review: cooler steel-grey/blue so ARMORY reads clearly apart from SAFE.
	{"top": Color("#54718f"), "horizon": Color("#c3d2e0"), "sun": Color("#dceaf7"), "ground": Color("#7590a8")},
	{"top": Color("#8f3f33"), "horizon": Color("#e08a6d"), "sun": Color("#ff9e70"), "ground": Color("#b06a4f")},
	{"top": Color("#4a3a75"), "horizon": Color("#c3a5dd"), "sun": Color("#d9c2f0"), "ground": Color("#8f7ab5")},
]
# The road keeps its dirt texture: the route theme mixes into the road
# surface by at most this fraction; sky, fog, horizon and grass carry the
# rest of the theme (v6 review: a full mix painted the road a flat colour).
const THEME_ROAD_MIX_MAX: float = 0.25

var speed_line_intensity: float = 0.0
var frenzy_mood: float = 0.0
var route_mood: float = 0.0  # ADR-0022: eased 0..1 weight of the current route theme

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
var _scroll_units: int = 0
var _last_tick: int = 0
var _speed_lines: MultiMeshInstance3D
var _speed_line_material: StandardMaterial3D
var _speed_line_buffer: PackedFloat32Array = PackedFloat32Array()
var _shake_frames: int = 0
var _shake_amplitude: float = 0.0
var _shake_phase: float = 0.0
var _fov_bonus: float = 0.0
var _fov_punch: float = 0.0
var _clash_zoom: float = 1.0
var _branch_mood: float = 0.0  # ADR-0023: eased 0..1 weight of the branch squeeze cue
var _fork_rigs: Array[Node3D] = []  # ADR-0023: pooled medians for the fork ahead
var _branch_rigs: Array[Node3D] = []  # ADR-0023: pooled medians for the branch on the road
var _route_ground_color: Color = Color.WHITE
var _route_ground_mix: float = 0.0
var _terrain_material: StandardMaterial3D


func _ready() -> void:
	if _camera != null:
		_camera.current = true


func bind(world: BattleWorld) -> void:
	_world = world
	_reset_scroll()
	frenzy_mood = 0.0
	route_mood = 0.0
	_route_ground_mix = 0.0
	_clash_zoom = 1.0
	_cam_vx = 0.0
	_fov_punch = 0.0
	_branch_mood = 0.0
	_fov_bonus = _target_fov_bonus()
	if _camera != null:
		_camera_x = _desired_camera_x()
		_camera.rotation.z = 0.0
		_update_camera()
		_update_ground()
		_scenery.refresh(_world.state.tick, _scroll)
		_update_medians(_world.state)
		_update_branch_dim(_world.state)
		_update_speed_lines()
		_update_frenzy_mood()
		_update_mood()
		return
	_build_environment()
	_build_ground()
	_build_scenery()
	_build_medians()
	_update_medians(_world.state)
	_update_branch_dim(_world.state)
	_build_speed_lines()
	_camera_x = _desired_camera_x()
	_build_camera()
	_update_ground()
	_update_speed_lines()
	_update_frenzy_mood()
	_update_mood()


func on_restart() -> void:
	_reset_scroll()
	frenzy_mood = 0.0
	route_mood = 0.0
	_route_ground_mix = 0.0
	_clash_zoom = 1.0
	_shake_frames = 0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_cam_vx = 0.0
	_fov_punch = 0.0
	_branch_mood = 0.0
	_camera_x = _desired_camera_x()
	_fov_bonus = _target_fov_bonus()
	if _world != null:
		_scenery.refresh(_world.state.tick, _scroll)
		_update_medians(_world.state)
		_update_branch_dim(_world.state)
	_update_speed_lines()
	_update_frenzy_mood()
	_update_mood()
	_update_ground()
	_update_camera()


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_advance_scroll()
	_update_speed_lines()
	# Moods first so the ground and grass tint below uses this frame's blend.
	_update_frenzy_mood()
	_update_mood()
	_update_ground()
	_scenery.refresh(_world.state.tick, _scroll)
	_update_medians(_world.state)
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
	# ADR-0022: ease the camera ~6 % closer to the clash line while the road
	# stops, then ease back out once the armies break apart.
	var clash_target: float = CLASH_ZOOM_TARGET if _world.state.clashing() else 1.0
	_clash_zoom = lerpf(_clash_zoom, clash_target, CLASH_ZOOM_BLEND)
	# ADR-0023: the squeeze cue rises while the army is inside a branch road
	# and eases back out when the branch rejoins the main road.
	var branch_target: float = 1.0 if _world.state.branch != -1 else 0.0
	_branch_mood = clampf(lerpf(_branch_mood, branch_target, BRANCH_MOOD_BLEND), 0.0, 1.0)
	_update_branch_dim(_world.state)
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
		if group.mixed and group.soldiers.kind.has(BattleRules.BOSS):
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
	var frenzy_weight: float = frenzy_mood * 0.85
	# ADR-0022: blend the running wave's route theme in over ~1.5 s; FRENZY
	# then blends on top so both moods can coexist.
	var route: int = _world.state.wave_route
	var route_valid: bool = route >= 0 and route < ROUTE_THEMES.size()
	var route_target: float = 1.0 if route_valid else 0.0
	route_mood = clampf(lerpf(route_mood, route_target, ROUTE_MOOD_BLEND), 0.0, 1.0)
	if route_valid and route_mood > 0.0:
		var theme: Dictionary = ROUTE_THEMES[route]
		top = top.lerp(theme["top"] as Color, route_mood)
		horizon = horizon.lerp(theme["horizon"] as Color, route_mood)
		sun_color = sun_color.lerp(theme["sun"] as Color, route_mood)
		_route_ground_color = theme["ground"] as Color
		_route_ground_mix = route_mood
	else:
		# Ease the ground tint back out when the wave ends or forks are off.
		_route_ground_mix = lerpf(_route_ground_mix, 0.0, ROUTE_MOOD_BLEND)
	if frenzy_weight > 0.0:
		top = top.lerp(Color("#8a3d18"), frenzy_weight)
		horizon = horizon.lerp(Color("#ffb13b"), frenzy_weight)
		sun_color = sun_color.lerp(Color("#ffd36a"), frenzy_weight)
	var blend: float = 0.08
	_sky_material.sky_top_color = _sky_material.sky_top_color.lerp(top, blend)
	_sky_material.sky_horizon_color = _sky_material.sky_horizon_color.lerp(horizon, blend)
	_sky_material.ground_horizon_color = _sky_material.ground_horizon_color.lerp(horizon, blend)
	_environment.fog_light_color = _environment.fog_light_color.lerp(horizon, blend)
	_sun.light_color = _sun.light_color.lerp(sun_color, blend)


func _reset_scroll() -> void:
	_scroll_units = 0
	_scroll = 0.0
	_last_tick = 0
	if _world != null:
		_last_tick = _world.state.tick


func _advance_scroll() -> void:
	if _world == null:
		return
	var tick: int = _world.state.tick
	if tick < _last_tick:
		_reset_scroll()
		return
	var elapsed: int = tick - _last_tick
	if elapsed > 0:
		# ADR-0022: the road (and everything scrolling on it) halts during a
		# clash; road_speed() is 0 then and march_speed() otherwise.
		_scroll_units += elapsed * _world.state.road_speed()
		_last_tick = tick
	_scroll = float(_scroll_units) / 1000.0


func _update_frenzy_mood() -> void:
	var target: float = 0.0
	if _world != null and _world.state.frenzy_ticks > 0:
		target = 1.0
	frenzy_mood = clampf(lerpf(frenzy_mood, target, FRENZY_MOOD_BLEND), 0.0, 1.0)


func _update_speed_lines() -> void:
	var target: float = 0.0
	if _world != null:
		# Streaks follow the road speed so they fade out while a clash stops it.
		target = clampf((float(_world.state.road_speed()) - 150.0) / 100.0, 0.0, 1.0)
		if _world.state.frenzy_ticks > 0:
			target = clampf(target + 0.6, 0.0, 1.0)
	speed_line_intensity = target
	if _speed_lines == null or _speed_line_material == null:
		return
	_speed_lines.visible = speed_line_intensity > 0.0
	_speed_lines.multimesh.visible_instance_count = int(ceil(SPEED_LINE_COUNT * speed_line_intensity))
	_speed_line_material.albedo_color = Color(1.0, 0.93, 0.72, 0.30 + 0.70 * speed_line_intensity)
	for i: int in range(SPEED_LINE_COUNT):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: int = i / 2
		var band: int = row % 3
		var x: float = side * 5.18
		var y: float = 0.055
		if band == 1:
			x = side * (5.8 + float((row * 7) % 5) * 0.35)
			y = 2.0 + float((row * 3) % 4) * 0.65
		elif band == 2:
			x = side * (6.5 + float((row * 5) % 4) * 0.5)
			y = 4.5 + float((row * 7) % 3) * 0.8
		var base_z: float = SPEED_LINE_NEAR_Z - float(row) * 8.7 - float((i * 13) % 11) * 1.7
		var z: float = fposmod(base_z + _scroll - SPEED_LINE_FAR_Z, SPEED_LINE_SPAN) + SPEED_LINE_FAR_Z
		var length: float = 1.2 + float((i * 17) % 5) * 0.55
		var offset: int = i * SPEED_LINE_TRANSFORM_FLOATS
		# QuadMesh's long axis is local Y. Map it to world Z for every band;
		# air streaks stay horizontal instead of becoming vertical poles.
		_speed_line_buffer[offset + 0] = 1.0
		_speed_line_buffer[offset + 1] = 0.0
		_speed_line_buffer[offset + 2] = 0.0
		_speed_line_buffer[offset + 3] = x
		_speed_line_buffer[offset + 4] = 0.0
		_speed_line_buffer[offset + 5] = 0.0
		_speed_line_buffer[offset + 6] = -1.0
		_speed_line_buffer[offset + 7] = y
		_speed_line_buffer[offset + 8] = 0.0
		_speed_line_buffer[offset + 9] = length
		_speed_line_buffer[offset + 10] = 0.0
		_speed_line_buffer[offset + 11] = z
	_speed_lines.multimesh.buffer = _speed_line_buffer


func _update_ground() -> void:
	if _ground_material != null:
		_ground_material.set_shader_parameter("scroll", _scroll)
		# ADR-0022: the running wave's route tints the road surface, capped at
		# THEME_ROAD_MIX_MAX so the dirt texture, ruts and edges stay readable.
		_ground_material.set_shader_parameter("theme_color", _route_ground_color)
		_ground_material.set_shader_parameter("theme_amount",
				_route_ground_mix * THEME_ROAD_MIX_MAX)
	if _terrain_material != null:
		# The grass carries the theme: albedo_color multiplies the terrain's
		# vertex colours, so the tint keeps the meadow's variation.
		_terrain_material.albedo_color = Color.WHITE.lerp(_route_ground_color,
				_route_ground_mix)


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
	# ADR-0023: inside a branch road the camera drops a little for the squeeze.
	_camera.position = Vector3(_camera_x,
			CAMERA_HEIGHT * _clash_zoom * (1.0 - BRANCH_HEIGHT_DROP * _branch_mood),
			CAMERA_BACK * _clash_zoom) + shake
	var target_roll: float = clampf(-_cam_vx * 0.55, -0.028, 0.028)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, 0.18)
	_camera.fov = clampf(CAMERA_FOV + _fov_bonus + _fov_punch
			- BRANCH_FOV_SQUEEZE * _branch_mood, FOV_MIN, FOV_MAX)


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
	var terrain_mat: StandardMaterial3D = ArenaGeometry.terrain_material()
	terrain.material_override = terrain_mat
	_terrain_material = terrain_mat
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


## ADR-0023: one pooled rig per possible inner branch border, for the fork
## ahead and for the branch on the road. Each rig is the whole median (nose
## wedge, straight strip, rejoin wedge), the white edge lines hugging it, the
## nose signpost and tail sign, plus static prop layers; only the rig's
## transform is rewritten while a fork or branch is on the road, so there is
## no per-frame node creation.
func _build_medians() -> void:
	_build_median_pool(_fork_rigs, "ForkMedian")
	_build_median_pool(_branch_rigs, "BranchMedian")


## Builds MEDIAN_RIG_COUNT pooled median rigs into `rigs` under `prefix`.
func _build_median_pool(rigs: Array[Node3D], prefix: String) -> void:
	var material: StandardMaterial3D = ArenaGeometry.median_material()
	var length: float = BRANCH_LEN_M
	var median: ArrayMesh = ArenaGeometry.median_mesh(length)
	var sign_material: StandardMaterial3D = ArenaGeometry.sign_material()
	var arrow_mesh: ArrayMesh = ArenaGeometry.arrow_board_mesh()
	var line_material: StandardMaterial3D = ArenaGeometry.line_material()
	for i: int in MEDIAN_RIG_COUNT:
		var rig: Node3D = Node3D.new()
		rig.name = "%s_%d" % [prefix, i]
		rig.visible = false
		var strip: MeshInstance3D = MeshInstance3D.new()
		strip.name = "MedianStrip"
		strip.mesh = median
		strip.material_override = material
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(strip)
		_build_median_props(rig, i + 1)
		_build_median_lines(rig, length, line_material)
		_build_nose_sign(rig, arrow_mesh, sign_material)
		_build_tail_sign(rig, length, arrow_mesh, sign_material)
		add_child(rig)
		rigs.append(rig)


## ADR-0023: white edge lines along both sides of the median, one per
## adjacent branch road, so the split reads as two or three separately
## painted roads. Flat paint on the dirt, no physical height.
func _build_median_lines(rig: Node3D, length: float, material: StandardMaterial3D) -> void:
	var lines: Node3D = Node3D.new()
	lines.name = "MedianLines"
	var line_length: float = length - 2.0 * ArenaGeometry.MEDIAN_NOSE_LEN
	for side: float in [-1.0, 1.0]:
		var line: MeshInstance3D = MeshInstance3D.new()
		line.name = "Line_%d" % int(side)
		var quad: PlaneMesh = PlaneMesh.new()
		quad.size = Vector2(MEDIAN_LINE_WIDTH, line_length)
		line.mesh = quad
		line.material_override = material
		line.position = Vector3(side * MEDIAN_LINE_OFFSET, MEDIAN_LINE_Y,
				-(ArenaGeometry.MEDIAN_NOSE_LEN + line_length * 0.5))
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.add_child(line)
	rig.add_child(lines)


## ADR-0023: the split nose is a big wedge island carrying a signpost with an
## arrow board per adjacent road (the tall route boards in GateView stay
## above the lanes).
func _build_nose_sign(rig: Node3D, arrow_mesh: Mesh, material: StandardMaterial3D) -> void:
	var sign_node: Node3D = Node3D.new()
	sign_node.name = "NoseSign"
	sign_node.position = Vector3(0.0, 0.0, MEDIAN_NOSE_SIGN_Z)
	var post: MeshInstance3D = _median_sign_post(1.6, material)
	post.position.y = 0.95
	sign_node.add_child(post)
	for side: float in [-1.0, 1.0]:
		var board: MeshInstance3D = MeshInstance3D.new()
		board.name = "Arrow_%d" % int(side)
		board.mesh = arrow_mesh
		board.material_override = material
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.position = Vector3(side * 0.14, 1.42 if side > 0.0 else 1.14, 0.0)
		board.basis = Basis.from_euler(Vector3(0.0, (PI - 0.5) if side < 0.0 else 0.5, 0.0))
		sign_node.add_child(board)
	rig.add_child(sign_node)


## ADR-0023: the rejoin gets a matching wedge with a small signpost whose
## arrow points on, marking where the branch roads merge back.
func _build_tail_sign(rig: Node3D, length: float, arrow_mesh: Mesh,
		material: StandardMaterial3D) -> void:
	var sign_node: Node3D = Node3D.new()
	sign_node.name = "TailSign"
	sign_node.position = Vector3(0.0, 0.0, -(length - MEDIAN_TAIL_SIGN_BACK))
	var post: MeshInstance3D = _median_sign_post(1.05, material)
	post.position.y = 0.62
	sign_node.add_child(post)
	var board: MeshInstance3D = MeshInstance3D.new()
	board.name = "Arrow_Fwd"
	board.mesh = arrow_mesh
	board.material_override = material
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.position = Vector3(0.0, 1.0, 0.0)
	board.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
	sign_node.add_child(board)
	rig.add_child(sign_node)


func _median_sign_post(height: float, material: StandardMaterial3D) -> MeshInstance3D:
	var post: MeshInstance3D = MeshInstance3D.new()
	post.name = "Post"
	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.09, height, 0.09)
	post.mesh = post_mesh
	post.material_override = material
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return post


## Physical median dressing: a hedge row dense near the nose, low fences,
## rocks, bushes and a few small pines at fixed road offsets inside the
## straight section, so the borders read as "separate roads" and not painted
## lines. Built once, deterministic.
func _build_median_props(rig: Node3D, salt: int) -> void:
	_add_median_props(rig, "Fences", ArenaGeometry.fence_mesh(), salt, 1,
			[-4.5, -11.0, -17.5, -24.0], 0.08, 0.80, 0.95, 0.24)
	_add_median_props(rig, "Rocks", ArenaGeometry.rock_mesh(), salt, 2,
			[-2.2, -6.5, -9.5, -14.0, -20.0, -25.5], 0.22, 0.40, 0.60, TAU)
	_add_median_props(rig, "Hedges", ArenaGeometry.bush_mesh(), salt, 5,
			[-2.9, -4.1, -5.4, -6.8, -8.4, -10.2, -12.3, -14.7, -17.4, -20.5, -24.0],
			0.20, 0.42, 0.62, TAU)
	_add_median_props(rig, "Bushes", ArenaGeometry.bush_mesh(), salt, 3,
			[-3.5, -12.5, -16.5, -22.0], 0.18, 0.45, 0.65, TAU)
	_add_median_props(rig, "Pines", ArenaGeometry.pine_mesh(), salt, 4,
			[-8.5, -15.0, -21.0], 0.12, 0.40, 0.55, TAU)


func _add_median_props(rig: Node3D, layer_name: String, mesh: Mesh, salt: int,
		layer_salt: int, offsets: Array[float], jitter: float,
		scale_lo: float, scale_hi: float, yaw_spread: float) -> void:
	var count: int = offsets.size()
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = count
	multimesh.visible_instance_count = count
	multimesh.custom_aabb = AABB(Vector3(-1.0, 0.0, -31.0), Vector3(2.0, 3.4, 32.0))
	# MultiMesh.set_instance_transform does not round-trip on this Godot
	# build; write the 12-float-per-instance buffer directly, the same layout
	# ArenaScenery._write_transform uses.
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(count * 12)
	for i: int in count:
		var seed_index: int = salt * 1000 + layer_salt * 100 + i
		var x: float = (ArenaGeometry.noise01(seed_index, layer_salt + 7) - 0.5) * 2.0 * jitter
		var yaw: float = (ArenaGeometry.noise01(seed_index, layer_salt + 13) - 0.5) * yaw_spread
		var scale_amount: float = lerpf(scale_lo, scale_hi,
				ArenaGeometry.noise01(seed_index, layer_salt + 29))
		var basis: Basis = Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3.ONE * scale_amount)
		var offset: int = i * 12
		buffer[offset + 0] = basis.x.x
		buffer[offset + 1] = basis.y.x
		buffer[offset + 2] = basis.z.x
		buffer[offset + 3] = x
		buffer[offset + 4] = ArenaGeometry.MEDIAN_HEIGHT
		buffer[offset + 5] = offsets[i]
		buffer[offset + 6] = basis.x.y
		buffer[offset + 7] = basis.y.y
		buffer[offset + 8] = basis.z.y
		buffer[offset + 9] = basis.x.z
		buffer[offset + 10] = basis.y.z
		buffer[offset + 11] = basis.z.z
	multimesh.buffer = buffer
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material_override = ArenaGeometry.prop_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(instance)


## ADR-0023: place the rigs on the branch borders. The fork pool and the
## branch pool are independent: while the army is on a branch road the NEXT
## fork can already be ahead on the road, and both splits show at once.
## Both pools sit exactly on the sim's branch borders (x = i * TRACK_W / k).
func _update_medians(s: BattleState) -> void:
	_update_fork_medians(s)
	_update_branch_medians(s)


## ADR-0023: the upcoming fork splits the road at the fork's z; its medians
## always run the full BRANCH_LEN from there (into the fog if need be).
func _update_fork_medians(s: BattleState) -> void:
	var z0: int = 0
	var k: int = 0
	if s.fork != null:
		z0 = s.fork.z
		k = s.fork.routes.size()
	for i: int in _fork_rigs.size():
		var rig: Node3D = _fork_rigs[i]
		var active: bool = i < k - 1
		rig.visible = active
		if active:
			rig.position = Vector3(_border_x(i + 1, k), 0.0, -float(z0) / 1000.0)
			rig.scale = Vector3.ONE


## ADR-0023: the branch the army is on. The split nose has scrolled past the
## army and sits branch_run behind it (view z = +branch_run / 1000); the
## rejoin taper lands branch_z ahead (view z = -branch_z / 1000). The sim can
## end a branch early (branch_z = min(branch_z, fork.z - BRANCH_REJOIN_GAP)
## while the next fork is ahead), so the strip length is branch_run +
## branch_z, not BRANCH_LEN: the rig is built once at BRANCH_LEN and scaled
## along z to the current length every frame.
func _update_branch_medians(s: BattleState) -> void:
	var k: int = 0
	var nose_z: float = 0.0
	var length_m: float = 0.0
	if s.branch != -1 and s.branch_k > 0:
		k = s.branch_k
		nose_z = float(s.branch_run) / 1000.0
		length_m = float(s.branch_run + s.branch_z) / 1000.0
	for i: int in _branch_rigs.size():
		var rig: Node3D = _branch_rigs[i]
		var active: bool = i < k - 1
		rig.visible = active
		if active:
			rig.position = Vector3(_border_x(i + 1, k), 0.0, nose_z)
			rig.scale.z = maxf(length_m / BRANCH_LEN_M, 0.001)


## ADR-0023: the median rig for border `border_index` of a k-way split is
## centred ON the sim's inner border (x = border_index * TRACK_W / k), the
## BRANCH_MEDIAN_W-wide island the two branch roads' spans stop short of:
## branch_span already excludes half a median width at each inner border, so
## nobody stands on the median and the white edge lines (just outside the
## 1.2 m footprint) hug the curb from both roads.
func _border_x(border_index: int, k: int) -> float:
	return float(border_index * BattleRules.TRACK_W / k) / 1000.0 - TRACK_WIDTH * 0.5


## ADR-0023: once the army has picked a branch road, the roads it did not
## take dim and desaturate while the branch is on the road ("this is your
## road"); the chosen lane stays bright. Only shader uniforms change per
## frame; the span is the picked road's full share of the track.
func _update_branch_dim(s: BattleState) -> void:
	if _ground_material == null:
		return
	var dim: float = 0.0
	var lane_x0: float = -TRACK_WIDTH * 0.5
	var lane_x1: float = TRACK_WIDTH * 0.5
	var nose_z: float = 0.0
	var rejoin_z: float = -float(BattleRules.BRANCH_LEN) / 1000.0
	if s.branch != -1 and s.branch_k > 0:
		dim = _branch_mood
		lane_x0 = float(s.branch * BattleRules.TRACK_W / s.branch_k) / 1000.0 - TRACK_WIDTH * 0.5
		lane_x1 = float((s.branch + 1) * BattleRules.TRACK_W / s.branch_k) / 1000.0 - TRACK_WIDTH * 0.5
		# ADR-0023: the nose is branch_run behind the army front and the rejoin
		# branch_z ahead; an early rejoin (fork cap) shortens the span instead
		# of keeping it BRANCH_LEN long.
		nose_z = float(s.branch_run) / 1000.0
		rejoin_z = -float(s.branch_z) / 1000.0
	_ground_material.set_shader_parameter("branch_dim", dim)
	_ground_material.set_shader_parameter("branch_lane", Vector2(lane_x0, lane_x1))
	_ground_material.set_shader_parameter("branch_z", Vector2(nose_z, rejoin_z))


func _build_speed_lines() -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.05, 1.0)
	_speed_line_material = StandardMaterial3D.new()
	_speed_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_speed_line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_speed_line_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_speed_line_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_speed_line_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_speed_line_material.albedo_color = Color(1.0, 0.93, 0.72, 0.30)
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = SPEED_LINE_COUNT
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-12.0, -1.0, -190.0), Vector3(24.0, 12.0, 230.0))
	_speed_lines = MultiMeshInstance3D.new()
	_speed_lines.name = "SpeedLines"
	_speed_lines.multimesh = multimesh
	_speed_lines.material_override = _speed_line_material
	_speed_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_speed_lines)
	_speed_line_buffer.resize(SPEED_LINE_COUNT * SPEED_LINE_TRANSFORM_FLOATS)
	_update_speed_lines()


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
