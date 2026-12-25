class_name KitCamera extends Camera3D
## The road modes' camera (docs/contracts/modes.md "Kit: view"): north-up, pitched 55 degrees down,
## never rotates. World axes: X east, Y up, Z south, so sim +z (north) is world -Z and the top of the screen.
## All projection maths is done here from fov, aspect and transform, so it gives the same answers
## headless, outside the tree and under the canvas_items stretch (results are in canvas units, the
## space input events arrive in).

const PITCH_DEG: float = 55.0
const DEFAULT_FOV: float = 32.0
const FALLBACK_VIEW: Vector2 = Vector2(540.0, 960.0)
const SHAKE_LIMIT: float = 0.35

## Metres from the eye to the followed point.
var distance: float = 22.0
## How far up the screen the followed point sits: 0 is the bottom edge, 1 the top.
var target_height: float = 0.35
## Follow stiffness in 1/s; the eye closes ~63% of the gap every 1/smoothing seconds.
var smoothing: float = 7.0
## Set to a size to pin the projection to it (tests, off-tree use); ZERO reads the viewport.
var view_size_override: Vector2 = Vector2.ZERO

var _zoom_goal: float = 22.0
var _eye: Vector3 = Vector3.ZERO
var _has_eye: bool = false
var _bounded: bool = false
var _bounds_min: Vector3 = Vector3.ZERO
var _bounds_max: Vector3 = Vector3.ZERO
var _shake: float = 0.0
var _shake_phase: float = 0.0


func _init() -> void:
	fov = DEFAULT_FOV
	keep_aspect = Camera3D.KEEP_HEIGHT
	near = 1.0
	far = 400.0
	rotation = Vector3(-deg_to_rad(PITCH_DEG), 0.0, 0.0)
	_eye = position


## The size positions are measured in: the canvas rect in the tree, 540x960 outside it.
func view_size() -> Vector2:
	if view_size_override != Vector2.ZERO:
		return view_size_override
	if is_inside_tree():
		return get_viewport().get_visible_rect().size
	return FALLBACK_VIEW


## Eases the eye so `target` sits at `target_height` up the screen, centred across it.
## Call once per frame; `dt` in seconds. The first call snaps.
func follow(target: Vector3, dt: float) -> void:
	distance = lerpf(distance, _zoom_goal, _blend(dt))
	var want: Vector3 = _eye_for(target)
	if not _has_eye:
		_eye = want
		_has_eye = true
	else:
		_eye = _eye.lerp(want, _blend(dt))
	_apply(dt)


## Puts the eye on `target` at once (start of a run, a teleport, a screenshot).
func snap_to(target: Vector3) -> void:
	distance = _zoom_goal
	_eye = _eye_for(target)
	_has_eye = true
	_shake = 0.0
	_apply(0.0)


## Eases the follow distance toward `metres`; `follow` does the easing.
func zoom_to(metres: float, instant: bool = false) -> void:
	_zoom_goal = maxf(4.0, metres)
	if instant:
		distance = _zoom_goal


## Keeps the followed view over the map: the eye stops sliding sideways once the screen edge
## reaches `min_corner.x` / `max_corner.x`. A view wider than the map just centres on it.
func set_bounds(min_corner: Vector3, max_corner: Vector3) -> void:
	_bounded = true
	_bounds_min = min_corner
	_bounds_max = max_corner


func clear_bounds() -> void:
	_bounded = false


## Places the eye so the whole box fits the portrait view, leaving `top`, `bottom` and `side`
## fractions of the screen free for HUD bands. Fixed view: do not call `follow` afterwards.
func frame_rect(min_corner: Vector3, max_corner: Vector3, top: float = 0.0, bottom: float = 0.0, side: float = 0.0) -> void:
	var size: Vector2 = view_size()
	var t_v: float = tan(deg_to_rad(fov) * 0.5)
	var t_h: float = t_v * size.x / size.y
	var l: float = t_h * maxf(0.05, 1.0 - 2.0 * side)
	var a: float = t_v * maxf(0.05, 1.0 - 2.0 * bottom)
	var b: float = t_v * maxf(0.05, 1.0 - 2.0 * top)
	# Work in the camera's rotated frame, where each corner bounds the eye by a linear inequality.
	var inv: Basis = basis.inverse()
	var xa: float = -INF
	var xb: float = INF
	var ya: float = -INF
	var yb: float = INF
	for i: int in 8:
		var corner: Vector3 = Vector3(
			max_corner.x if (i & 1) != 0 else min_corner.x,
			max_corner.y if (i & 2) != 0 else min_corner.y,
			max_corner.z if (i & 4) != 0 else min_corner.z)
		var q: Vector3 = inv * corner
		xa = maxf(xa, q.x + l * q.z)
		xb = minf(xb, q.x - l * q.z)
		ya = maxf(ya, q.y + b * q.z)
		yb = minf(yb, q.y - a * q.z)
	var cz: float = maxf((xa - xb) / (2.0 * l), (ya - yb) / (a + b))
	var cx: float = ((xa - l * cz) + (xb + l * cz)) * 0.5
	var cy: float = ((ya - b * cz) + (yb + a * cz)) * 0.5
	_eye = basis * Vector3(cx, cy, cz)
	_has_eye = true
	_shake = 0.0
	_apply(0.0)


## A short positional rattle (metres, capped); decays on its own while `follow` runs.
func kick(amount: float) -> void:
	_shake = minf(SHAKE_LIMIT, _shake + amount)


## Canvas position of a world point. Points behind the eye come back mirrored, as with any projection.
func world_to_screen(world: Vector3) -> Vector2:
	var size: Vector2 = view_size()
	var local: Vector3 = _xf().affine_inverse() * world
	var depth: float = maxf(0.0001, -local.z)
	var t_v: float = tan(deg_to_rad(fov) * 0.5)
	var t_h: float = t_v * size.x / size.y
	return Vector2((local.x / (depth * t_h) + 1.0) * 0.5 * size.x, (1.0 - local.y / (depth * t_v)) * 0.5 * size.y)


## World direction of the ray through a canvas position.
func screen_ray(screen: Vector2) -> Vector3:
	var size: Vector2 = view_size()
	var t_v: float = tan(deg_to_rad(fov) * 0.5)
	var t_h: float = t_v * size.x / size.y
	var nx: float = screen.x / size.x * 2.0 - 1.0
	var ny: float = 1.0 - screen.y / size.y * 2.0
	return (_xf().basis * Vector3(nx * t_h, ny * t_v, -1.0)).normalized()


## Where the ray through a canvas position meets the plane y = `ground_y`.
func screen_to_ground(screen: Vector2, ground_y: float = 0.0) -> Vector3:
	var origin: Vector3 = _xf().origin
	var dir: Vector3 = screen_ray(screen)
	# The pitch keeps every on-screen ray pointing down; the guard only covers odd custom fovs.
	if dir.y > -0.0001:
		return Vector3(origin.x, ground_y, origin.z)
	return origin + dir * ((ground_y - origin.y) / dir.y)


## A drag on the screen as a sim direction of length 1000 (x east, y = sim z north): up the screen
## is (0, 1000). The vertical part is stretched by the pitch so a drag along a road as drawn picks
## that road. ZERO for a drag too short to have a direction.
func screen_dir_to_sim(drag: Vector2) -> Vector2i:
	var ground: Vector2 = Vector2(drag.x, -drag.y / sin(deg_to_rad(PITCH_DEG)))
	if ground.length_squared() < 0.000001:
		return Vector2i.ZERO
	ground = ground.normalized() * 1000.0
	return Vector2i(roundi(ground.x), roundi(ground.y))


## The same drag as a unit world direction on the ground (north is -Z).
func screen_dir_to_world(drag: Vector2) -> Vector3:
	var sim: Vector2i = screen_dir_to_sim(drag)
	return Vector3(float(sim.x), 0.0, -float(sim.y)) / 1000.0


## The on-screen direction (unit, y down) of a sim direction: for drawing an arrow that matches a road.
func sim_dir_to_screen(dir: Vector2i) -> Vector2:
	var screen: Vector2 = Vector2(float(dir.x), -float(dir.y) * sin(deg_to_rad(PITCH_DEG)))
	return screen.normalized() if screen.length_squared() > 0.0 else Vector2.ZERO


func _blend(dt: float) -> float:
	return 1.0 - exp(-maxf(0.0, dt) * smoothing)


func _xf() -> Transform3D:
	return global_transform if is_inside_tree() else transform


func _eye_for(target: Vector3) -> Vector3:
	var size: Vector2 = view_size()
	var ray: Vector3 = screen_ray(Vector2(size.x * 0.5, size.y * (1.0 - target_height)))
	var eye: Vector3 = target - ray * distance
	if _bounded:
		var t_h: float = tan(deg_to_rad(fov) * 0.5) * size.x / size.y
		var half: float = distance * t_h
		var lo: float = _bounds_min.x + half
		var hi: float = _bounds_max.x - half
		eye.x = (_bounds_min.x + _bounds_max.x) * 0.5 if lo > hi else clampf(eye.x, lo, hi)
	return eye


func _apply(dt: float) -> void:
	var offset: Vector3 = Vector3.ZERO
	if _shake > 0.001:
		_shake_phase += dt * 55.0
		offset = Vector3(sin(_shake_phase * 1.3), 0.0, cos(_shake_phase * 1.7)) * _shake
		_shake *= exp(-dt * 9.0)
	else:
		_shake = 0.0
	position = _eye + offset
