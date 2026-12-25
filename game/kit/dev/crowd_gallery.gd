extends Node3D
## Dev gallery for the kit's 3D figure layer (StickCrowd, KitFx, KitBadge3D): 300 figures in
## conga lines, posts and camps on a toy field, with badges, a gate sign, tracers and pops.
## Everything is a pure function of the tick, so a screenshot at a given tick is repeatable.
## Args after `--`: --shot=<abs png> --shot-ticks=<n> [--close] [--shots=<dir> for a strip].

const BLUE: Color = Color("2F7DFF")
const RED: Color = Color("F0433A")
const GRASS: Color = Color("7CC653")
const GRASS_DARK: Color = Color("6DB848")
const DIRT: Color = Color("D2A86C")
const DIRT_EDGE: Color = Color("B88D55")
const TICK: float = 1.0 / 60.0

var crowd: StickCrowd
var fx: KitFx
var camera: Camera3D
var tick: int = 0

var _shot_path: String = ""
var _shot_ticks: int = 120
var _close: bool = false
var _frames_after: int = -1
var _lines: Array[Dictionary] = []
var _blue_badge: KitBadge3D
var _red_badge: KitBadge3D
var _post_badge: KitBadge3D
var _gate_sign: KitBadge3D
var _lamp_sign: KitBadge3D
var _crates: Array[MeshInstance3D] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.trim_prefix("--shot=")
		elif arg.begins_with("--shot-ticks="):
			_shot_ticks = maxi(int(arg.trim_prefix("--shot-ticks=")), 1)
		elif arg == "--close":
			_close = true
	_build_world()
	crowd = StickCrowd.new()
	crowd.manual_time = true
	add_child(crowd)
	fx = KitFx.new()
	fx.manual_time = true
	add_child(fx)
	_build_lines()
	_build_badges()
	if not _shot_path.is_empty():
		# Exact stepping: play every tick up to the shot so effects are in their true state.
		for i: int in _shot_ticks:
			_step()
		_frames_after = 3
	else:
		_step()


func _process(_delta: float) -> void:
	if _frames_after < 0:
		_step()
		return
	_frames_after -= 1
	if _frames_after == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_path)
		print("SHOT ", _shot_path)
		get_tree().quit(0)


func _step() -> void:
	tick += 1
	var seconds: float = float(tick) * TICK
	crowd.set_time(seconds)
	fx.set_time(seconds)
	_layout()
	_events()
	_update_badges()


func _build_world() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9BD4F5")
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	camera = Camera3D.new()
	camera.fov = 40.0
	var distance: float = 9.0 if _close else 26.0
	var target: Vector3 = Vector3(0.6, 0.0, 3.4) if _close else Vector3(0.0, 0.0, -0.6)
	var pitch: float = deg_to_rad(55.0)
	camera.position = target + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	camera.rotation = Vector3(-pitch, 0.0, 0.0)
	add_child(camera)
	camera.make_current()
	add_child(_flat_mesh(_ground_mesh(), 0.0))
	add_child(_flat_mesh(_roads_mesh(), 0.0))


func _flat_mesh(mesh: Mesh, y: float) -> MeshInstance3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position.y = y
	return node


func _ground_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A soft checker of two greens gives the eye a scale reference under the figures.
	for gx: int in range(-10, 10):
		for gz: int in range(-12, 8):
			st.set_color(GRASS if (gx + gz) % 2 == 0 else GRASS_DARK)
			_quad(st, Vector3(float(gx) * 2.0, 0.0, float(gz) * 2.0), Vector3(float(gx + 1) * 2.0, 0.0, float(gz + 1) * 2.0))
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var p0: Vector3 = Vector3(a.x, a.y, a.z)
	var p1: Vector3 = Vector3(b.x, a.y, a.z)
	var p2: Vector3 = Vector3(b.x, a.y, b.z)
	var p3: Vector3 = Vector3(a.x, a.y, b.z)
	for p: Vector3 in [p0, p1, p2, p0, p2, p3]:
		st.set_normal(Vector3.UP)
		st.add_vertex(p)


func _roads_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: PackedVector2Array in _road_paths():
		_ribbon(st, path, 1.05, 0.012, DIRT_EDGE)
	for path: PackedVector2Array in _road_paths():
		_ribbon(st, path, 0.88, 0.02, DIRT)
	return st.commit()


func _ribbon(st: SurfaceTool, path: PackedVector2Array, half: float, y: float, color: Color) -> void:
	st.set_color(color)
	for i: int in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var side: Vector2 = (b - a).normalized().orthogonal() * half
		var corners: Array[Vector2] = [a - side, b - side, b + side, a + side]
		for k: int in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(corners[k].x, y, corners[k].y))
	for point: Vector2 in path:
		for k: int in 14:
			var a0: float = TAU * float(k) / 14.0
			var a1: float = TAU * float(k + 1) / 14.0
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(point.x, y, point.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(point.x + cos(a0) * half, y, point.y + sin(a0) * half))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(point.x + cos(a1) * half, y, point.y + sin(a1) * half))


## Roads in view space (x east, y = view Z, so smaller y is further north).
func _road_paths() -> Array[PackedVector2Array]:
	return [
		PackedVector2Array([Vector2(-3.4, 12.0), Vector2(-3.4, 4.2), Vector2(0.2, 1.0), Vector2(0.2, -4.6), Vector2(3.2, -7.4), Vector2(3.2, -16.0)]),
		PackedVector2Array([Vector2(-9.0, -6.2), Vector2(-3.6, -6.2), Vector2(0.2, -4.6)]),
		PackedVector2Array([Vector2(9.0, 4.4), Vector2(3.6, 4.4), Vector2(0.2, 1.0)]),
		PackedVector2Array([Vector2(-3.4, 4.2), Vector2(-9.0, 4.2)]),
	]


func _build_lines() -> void:
	var roads: Array[PackedVector2Array] = _road_paths()
	# Blue column marching north up the main road behind its flag.
	_lines.append({"path": roads[0], "color": BLUE, "count": 92, "lanes": 2, "gap": 0.58,
			"speed": 1.5, "pose": StickCrowd.WALK, "head_kind": StickCrowd.KIND_FLAG,
			"brute_every": 0, "wrap": 30.0, "offset": 0.0})
	# Red raid coming in from the west with a brute every so often.
	_lines.append({"path": roads[1], "color": RED, "count": 54, "lanes": 2, "gap": 0.62,
			"speed": 0.9, "pose": StickCrowd.WALK, "head_kind": StickCrowd.KIND_FLAG,
			"brute_every": 9, "wrap": 26.0, "offset": 0.0})
	# Carriers hauling east to west along the south road.
	var haul: PackedVector2Array = roads[2].duplicate()
	haul.reverse()
	haul.append(Vector2(-3.4, 4.2))
	haul.append(Vector2(-9.0, 4.2))
	_lines.append({"path": haul, "color": BLUE, "count": 32, "lanes": 2, "gap": 0.55,
			"speed": 0.8, "pose": StickCrowd.WALK | StickCrowd.KIND_CARRIER, "head_kind": -1,
			"brute_every": 0, "wrap": 24.0, "offset": 0.0, "crates": true})


func _build_badges() -> void:
	pass


func _update_badges() -> void:
	pass


func _events() -> void:
	pass


func _layout() -> void:
	var seconds: float = float(tick) * TICK
	var total: int = 0
	for line: Dictionary in _lines:
		total += int(line["count"])
	var statics: int = 10 + 22 + 24 + 16
	if _close:
		statics += 12
	crowd.begin(total + statics)
	var i: int = 0
	for line: Dictionary in _lines:
		i = _put_line(i, line, seconds)
	i = _put_post(i, seconds)
	i = _put_cheer_camp(i)
	i = _put_melee(i)
	i = _put_guards(i)
	if _close:
		i = _put_lineup(i)
	crowd.commit()


func _put_line(start: int, line: Dictionary, seconds: float) -> int:
	var path: PackedVector2Array = line["path"]
	var count: int = int(line["count"])
	var lanes: int = int(line["lanes"])
	var gap: float = float(line["gap"])
	var wrap: float = float(line["wrap"])
	var color: Color = line["color"]
	var head: float = fposmod(float(line["speed"]) * seconds + float(line["offset"]), wrap)
	var i: int = start
	for n: int in count:
		var row: int = n / lanes
		var lane: int = n % lanes
		var dist: float = fposmod(head - float(row) * gap, wrap)
		var sample: Array = _sample_path(path, dist)
		var point: Vector2 = sample[0]
		var dir: Vector2 = sample[1]
		var side: Vector2 = dir.orthogonal() * ((float(lane) - float(lanes - 1) * 0.5) * 0.52)
		# A little per-figure wobble keeps the line from looking ruled.
		var wobble: Vector2 = Vector2(sin(float(n) * 12.9898), cos(float(n) * 78.233)) * 0.07
		var pose: int = int(line["pose"])
		var scale: float = 1.0
		if n == 0 and int(line["head_kind"]) >= 0:
			pose = (pose & 15) | int(line["head_kind"])
			side = Vector2.ZERO
		elif int(line["brute_every"]) > 0 and n % int(line["brute_every"]) == 4:
			pose = (pose & 15) | StickCrowd.KIND_BRUTE
			scale = 1.15
		var p: Vector2 = point + side + wobble
		crowd.put(i, Vector3(p.x, 0.0, p.y), StickCrowd.yaw_from_view(Vector3(dir.x, 0.0, dir.y)),
				scale, color, pose, _hash01(i), 0.0)
		i += 1
	return i


## Ten blue shooters braced in an arc at the junction, firing at the raid.
func _put_post(start: int, _seconds: float) -> int:
	var centre: Vector2 = Vector2(0.2, -4.6)
	var i: int = start
	for n: int in 10:
		var angle: float = PI * 0.95 + float(n) * 0.20
		var radius: float = 1.25 + 0.45 * float(n % 2)
		var p: Vector2 = centre + Vector2(cos(angle), sin(angle) * 0.9) * radius + Vector2(0.9, 0.3)
		var aim: Vector2 = (Vector2(-3.6, -6.2) - p).normalized()
		var flash: float = 1.0 - clampf(float((tick + n * 7) % 40) / 5.0, 0.0, 1.0)
		crowd.put(i, Vector3(p.x, 0.0, p.y), StickCrowd.yaw_from_view(Vector3(aim.x, 0.0, aim.y)),
				1.0, BLUE, StickCrowd.BRACE, _hash01(i), flash * 0.5)
		i += 1
	return i


func _put_cheer_camp(start: int) -> int:
	var centre: Vector2 = Vector2(3.4, 7.6)
	var i: int = start
	for n: int in 22:
		var ring: int = 0 if n < 8 else 1
		var around: float = TAU * float(n) / (8.0 if ring == 0 else 14.0)
		var p: Vector2 = centre + Vector2(cos(around), sin(around) * 0.85) * (0.75 + float(ring) * 0.7)
		var pose: int = StickCrowd.CHEER
		if n == 0:
			pose = StickCrowd.CHEER | StickCrowd.KIND_FLAG
			p = centre
		crowd.put(i, Vector3(p.x, 0.0, p.y), PI + sin(float(n)) * 0.5, 1.0, BLUE, pose, _hash01(i), 0.0)
		i += 1
	return i


## A scrum where a red patrol has met blue stragglers on the west spur.
func _put_melee(start: int) -> int:
	var centre: Vector2 = Vector2(-6.6, 4.2)
	var i: int = start
	for n: int in 24:
		var blue: bool = n % 2 == 0
		var row: int = n / 6
		var col: int = n % 6
		var p: Vector2 = centre + Vector2((float(row) - 1.5) * 0.52, (float(col) - 2.5) * 0.36)
		p.x += 0.30 if blue else -0.30
		p += Vector2(sin(float(n) * 3.1), cos(float(n) * 5.3)) * 0.08
		var pose: int = StickCrowd.MELEE
		var scale: float = 1.0
		if n == 7:
			pose |= StickCrowd.KIND_BRUTE
			scale = 1.15
		crowd.put(i, Vector3(p.x, 0.0, p.y), -PI * 0.5 if blue else PI * 0.5, scale,
				BLUE if blue else RED, pose, _hash01(i), 0.0)
		i += 1
	return i


func _put_guards(start: int) -> int:
	var centre: Vector2 = Vector2(-2.6, -10.6)
	var i: int = start
	for n: int in 16:
		var p: Vector2 = centre + Vector2(float(n % 4) * 0.62 - 0.9, float(n / 4) * 0.62 - 0.9)
		var pose: int = StickCrowd.IDLE
		var scale: float = 1.0
		if n == 5 or n == 6:
			pose |= StickCrowd.KIND_BRUTE
			scale = 1.2
		elif n == 0:
			pose |= StickCrowd.KIND_FLAG
		crowd.put(i, Vector3(p.x, 0.0, p.y), PI, scale, RED, pose, _hash01(i), 0.0)
		i += 1
	return i


## One of each look and action side by side, for the close-up shot.
func _put_lineup(start: int) -> int:
	var poses: Array[int] = [
		StickCrowd.IDLE, StickCrowd.WALK, StickCrowd.SHOOT, StickCrowd.BRACE,
		StickCrowd.MELEE, StickCrowd.CARRY | StickCrowd.MOVING, StickCrowd.CHEER,
		StickCrowd.WALK | StickCrowd.KIND_BRUTE, StickCrowd.WALK | StickCrowd.KIND_FLAG,
		StickCrowd.WALK | StickCrowd.KIND_CARRIER, StickCrowd.MELEE | StickCrowd.KIND_BRUTE,
		StickCrowd.SHOOT | StickCrowd.MOVING,
	]
	var i: int = start
	for n: int in poses.size():
		var x: float = -1.9 + float(n % 6) * 1.0
		var z: float = 2.2 + float(n / 6) * 1.7
		crowd.put(i, Vector3(x, 0.0, z), PI + 0.5, 1.0, BLUE if n % 2 == 0 else RED, poses[n], 0.13 * float(n), 0.0)
		i += 1
	return i


## Point and direction `dist` metres along a polyline.
func _sample_path(path: PackedVector2Array, dist: float) -> Array:
	var remaining: float = dist
	for k: int in path.size() - 1:
		var a: Vector2 = path[k]
		var b: Vector2 = path[k + 1]
		var length: float = a.distance_to(b)
		if remaining <= length or k == path.size() - 2:
			var dir: Vector2 = (b - a) / maxf(length, 0.0001)
			return [a + dir * remaining, dir]
		remaining -= length
	return [path[0], Vector2.UP]


func _hash01(n: int) -> float:
	return fposmod(sin(float(n) * 127.1 + 311.7) * 43758.5453, 1.0)
