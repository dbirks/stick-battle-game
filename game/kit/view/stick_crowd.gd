class_name StickCrowd
extends Node3D
## Generic stick-figure crowd: up to `capacity` toy figures in one MultiMesh, animated in the
## vertex shader and written through one bulk buffer. It knows nothing about any game.
##
## Per frame:  begin(n) -> put(i, ...) for every i in 0..n-1 -> commit().
## Deaths:     pop(pos, color) plays a tumble-and-shrink from a pool of POP_CAP.
## See README_crowd.md for the whole API with examples.

## Upper-body actions (low 3 bits of `pose`).
const IDLE: int = 0
const SHOOT: int = 1
const MELEE: int = 2
const CARRY: int = 3
const CHEER: int = 4
## A kneeling firing stance for planted posts and braced columns.
const BRACE: int = 5
## Legs stride. OR it with an action: `SHOOT | MOVING` fires on the march.
const MOVING: int = 8
const WALK: int = 8

## Looks (bits 4..6 of `pose`). OR one in: `WALK | KIND_FLAG`.
const KIND_SOLDIER: int = 0
const KIND_BRUTE: int = 16
const KIND_FLAG: int = 32
const KIND_CARRIER: int = 48

const DEFAULT_CAPACITY: int = 1200
const POP_CAP: int = 64
const POP_SECONDS: float = 0.55
## Floats per instance: a 3x4 transform, a colour and a custom vector.
const STRIDE: int = 20

const _ACTION_POP: int = 7
const _SHADER: Shader = preload("res://kit/view/stick_crowd.gdshader")
const _SHADOW_SHADER: Shader = preload("res://kit/view/stick_crowd_shadow.gdshader")

static var _shared_mesh: ArrayMesh
static var _shared_shadow_mesh: ArrayMesh

## Animation clock in seconds. With `manual_time` false it follows `_process`.
var time: float = 0.0
## Set true and call set_time() yourself for exact-tick screenshots or a paused game.
var manual_time: bool = false

var _capacity: int = DEFAULT_CAPACITY
var _count: int = 0
var _buf: PackedFloat32Array = PackedFloat32Array()
var _pop_until: PackedFloat32Array = PackedFloat32Array()
var _pop_next: int = 0
var _dirty: bool = false
var _mm: MultiMesh
var _shadow_mm: MultiMesh
var _material: ShaderMaterial
var _shadow_material: ShaderMaterial
var _figures: MultiMeshInstance3D
var _shadows: MultiMeshInstance3D


func _init(capacity: int = DEFAULT_CAPACITY) -> void:
	_capacity = maxi(capacity, 1)
	if _shared_mesh == null:
		_shared_mesh = StickCrowdMesh.build()
		_shared_shadow_mesh = StickCrowdMesh.build_shadow_quad()
	_material = ShaderMaterial.new()
	_material.shader = _SHADER
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = _SHADOW_SHADER
	# Shadows draw before other transparent effects so tracers and rings sit on top.
	_shadow_material.render_priority = -4
	_buf.resize((POP_CAP + _capacity) * STRIDE)
	_buf.fill(0.0)
	_pop_until.resize(POP_CAP)
	_pop_until.fill(-1.0)
	for slot: int in POP_CAP:
		# A finished pop: the shader collapses it, so idle pool slots draw nothing.
		_buf[slot * STRIDE + 16] = float(_ACTION_POP)
		_buf[slot * STRIDE + 17] = -1000.0
		_buf[slot * STRIDE + 19] = POP_SECONDS
	_mm = _make_multimesh(_shared_mesh)
	_shadow_mm = _make_multimesh(_shared_shadow_mesh)
	_figures = _make_instance("Figures", _mm, _material)
	_shadows = _make_instance("Shadows", _shadow_mm, _shadow_material)
	_upload()


func _process(delta: float) -> void:
	if not manual_time:
		set_time(time + delta)
	# A pop spawned on a frame with no commit() still has to reach the GPU.
	if _dirty:
		_upload()


## Number of figures a begin() may ask for.
func capacity() -> int:
	return _capacity


## Figures in the current frame (the last begin()).
func count() -> int:
	return _count


## Starts a frame of `figure_count` figures. Every index below it must be put() before
## commit(), because slots keep whatever the previous frame wrote.
func begin(figure_count: int) -> void:
	_count = clampi(figure_count, 0, _capacity)


## Writes figure `i`. `pos` is where the feet stand; `yaw` 0 faces north (-Z) and grows
## clockwise seen from above (PI / 2 faces +X); `scale` is the height in metres;
## `pose` is an action, optionally OR-ed with MOVING and a KIND_*; `phase` is the
## figure's place in the stride cycle in whole cycles (any float; give each figure its
## own); `flash` 0..1 blinks it white with a small punch.
func put(i: int, pos: Vector3, yaw: float, scale: float, color: Color, pose: int,
		phase: float, flash: float = 0.0) -> void:
	if i < 0 or i >= _count:
		return
	_write((POP_CAP + i) * STRIDE, pos, yaw, scale, color, float(pose & 127), phase, flash, 0.0)


## Uploads the frame. One buffer feeds both the figures and their shadows.
func commit() -> void:
	_upload()


## A short death at `pos`: the figure is knocked back along its facing, tumbles and
## shrinks away. The pool holds POP_CAP; a new pop past that replaces the oldest.
## `kind` is a KIND_* so a brute dies as a brute.
func pop(pos: Vector3, color: Color, scale: float = 1.0, yaw: float = 0.0,
		kind: int = KIND_SOLDIER) -> void:
	var slot: int = _pop_next
	_pop_next = (_pop_next + 1) % POP_CAP
	_write(slot * STRIDE, pos, yaw, scale, color,
			float(_ACTION_POP | (kind & 112)), time, 0.0, POP_SECONDS)
	_pop_until[slot] = time + POP_SECONDS
	_dirty = true


## Pops still playing at the current time.
func active_pops() -> int:
	var active: int = 0
	for slot: int in POP_CAP:
		if _pop_until[slot] > time:
			active += 1
	return active


func set_time(seconds: float) -> void:
	time = seconds
	_material.set_shader_parameter(&"anim_time", time)
	_shadow_material.set_shader_parameter(&"anim_time", time)


## Stride cycles per second added to every figure's phase. Pass 0 to make `phase` the
## only clock (for example phase = distance walked / stride length).
func set_cycle_rate(cycles_per_second: float) -> void:
	_material.set_shader_parameter(&"cycle_rate", cycles_per_second)


## Outline thickness in pixels on a 960 px tall screen.
func set_outline(pixels: float) -> void:
	_material.set_shader_parameter(&"outline_px", pixels)


func set_shadows(enabled: bool, strength: float = 0.36) -> void:
	_shadows.visible = enabled
	_shadow_material.set_shader_parameter(&"strength", strength)


## The MultiMesh never culls by default; give real bounds if a mode wants culling.
func set_bounds(bounds: AABB) -> void:
	_mm.custom_aabb = bounds
	_shadow_mm.custom_aabb = bounds


## A copy of the instance buffer (POP_CAP pop slots, then the figures), for tests.
func buffer() -> PackedFloat32Array:
	return _buf.duplicate()


## Offset of figure `i` in buffer().
static func figure_offset(i: int) -> int:
	return (POP_CAP + i) * STRIDE


static func pack_pose(action: int, moving: bool, kind: int) -> int:
	return (action & 7) | (MOVING if moving else 0) | (kind & 112)


static func pose_action(pose: int) -> int:
	return pose & 7


static func pose_moving(pose: int) -> bool:
	return (pose & MOVING) != 0


static func pose_kind(pose: int) -> int:
	return pose & 112


## Yaw for a figure walking along a simulation direction (+z is north in the sim).
static func yaw_from_sim(dir_x: float, dir_z: float) -> float:
	return atan2(dir_x, dir_z)


## Yaw for a figure facing a view-space direction (north is -Z in the view).
static func yaw_from_view(dir: Vector3) -> float:
	return atan2(dir.x, -dir.z)


func _write(o: int, pos: Vector3, yaw: float, scale: float, color: Color, bits: float,
		phase: float, flash: float, extra: float) -> void:
	var c: float = cos(yaw) * scale
	var s: float = sin(yaw) * scale
	# Row-major 3x4 transform; the four cells that stay zero are never touched.
	_buf[o] = c
	_buf[o + 2] = -s
	_buf[o + 3] = pos.x
	_buf[o + 5] = scale
	_buf[o + 7] = pos.y
	_buf[o + 8] = s
	_buf[o + 10] = c
	_buf[o + 11] = pos.z
	_buf[o + 12] = color.r
	_buf[o + 13] = color.g
	_buf[o + 14] = color.b
	_buf[o + 15] = color.a
	_buf[o + 16] = bits
	_buf[o + 17] = phase
	_buf[o + 18] = flash
	_buf[o + 19] = extra


func _upload() -> void:
	var visible_count: int = POP_CAP + _count
	_mm.visible_instance_count = visible_count
	_mm.buffer = _buf
	_shadow_mm.visible_instance_count = visible_count
	_shadow_mm.buffer = _buf
	_dirty = false


func _make_multimesh(mesh: Mesh) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = POP_CAP + _capacity
	mm.visible_instance_count = POP_CAP
	mm.custom_aabb = AABB(Vector3(-2000.0, -50.0, -2000.0), Vector3(4000.0, 200.0, 4000.0))
	return mm


func _make_instance(node_name: String, mm: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
