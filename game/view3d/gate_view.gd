class_name GateView extends Node3D
## Read-only renderer for gate strips and count bubbles (contract "View").
## World -> view: X = (x - 5000) / 1000 m, Z = -z / 1000 m. Never mutates state.

const PANEL_HEIGHT: float = 2.6
const PANEL_DEPTH: float = 0.16
const PANEL_GAP: int = 120 # track units trimmed from each side of a panel
const BUBBLE_Y: float = 4.5
const ALLY_BUBBLE_Y: float = 3.0
const BUBBLE_MIN_Y: float = 2.0
const BUBBLE_WORLD_HEIGHT: float = 3.0
const BUBBLE_MIN_SEPARATION: float = 1.5
const BUBBLE_PUSH_STEP: float = 0.25
const BUBBLE_PUSH_STEPS: int = 120
const BUBBLE_LOWER_STEP: float = 0.10
const BUBBLE_RISE_STEP: float = 0.20
const ENEMY_BUBBLE_LOWER_STEPS: int = 12
const ENEMY_BUBBLE_RISE_STEPS: int = 45
const ENEMY_BUBBLE_SIDE_STEPS: int = 1
const ENEMY_BUBBLE_SIDE_STEP: float = 0.50
const ENEMY_BUBBLE_MAX_SCREEN_DISTANCE: float = 240.0
const ALLY_BUBBLE_MIN_HEIGHT: float = 56.0
const ALLY_BUBBLE_MAX_HEIGHT: float = 96.0
const ENEMY_BUBBLE_MIN_HEIGHT: float = 30.0
const ENEMY_BUBBLE_MAX_HEIGHT: float = 64.0
const BUBBLE_MIN_PIXEL_SIZE: float = 0.002
const BUBBLE_MAX_PIXEL_SIZE: float = 0.08
const GATE_FONT_SIZE: int = 120
const GATE_PIXEL_SIZE: float = 0.009
const GATE_OUTLINE_SIZE: int = 18
const BUBBLE_FONT_SIZE: int = 160
const BUBBLE_PIXEL_SIZE: float = 0.014
const BUBBLE_OUTLINE_SIZE: int = 20
const FLASH_FRAMES: int = 18
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const OP_COLORS: Dictionary = {
	"add": Color("#22c55e"),
	"mul": Color("#3b82f6"),
	"sub": Color("#ef4444"),
	"div": Color("#ef4444"),
}

var _world: BattleWorld
var _ally_bubble: Label3D
var _strips: Dictionary = {} # strip id -> Node3D
var _group_bubbles: Dictionary = {} # group id -> Label3D
var _panel_mats: Dictionary = {} # strip id -> Array[StandardMaterial3D]
var _flash: Dictionary = {} # strip id -> remaining frames
## Temporal coherence: each bubble's offset from its anchor when it last
## cleared the placement rules. The search restarts there instead of at the
## anchor, so a settled bubble costs one rect test per frame.
var _ally_offset: Vector3 = Vector3.ZERO
var _group_offsets: Dictionary = {} # group id -> last cleared offset from anchor
## Exact memoization: bubble placement depends only on the state tick and the
## camera transform, so a render frame with unchanged tick and camera keeps
## the previous (still rule-satisfying) placement.
var _bubble_tick: int = -1
var _bubble_cam_pos: Vector3 = Vector3.ZERO
var _bubble_cam_rot: Vector3 = Vector3.ZERO
var _bubble_cam_fov: float = 0.0
var _bubble_vp_size: Vector2i = Vector2i.ZERO
var _strip_labels: Dictionary = {} # strip id -> Array[Label3D] built at creation


func bind(world: BattleWorld) -> void:
	_world = world
	for id: Variant in _strips.keys():
		_remove_node(_strips[id])
	_strips.clear()
	_flash.clear()
	_panel_mats.clear()
	for id: Variant in _group_bubbles.keys():
		_remove_node(_group_bubbles[id])
	_group_bubbles.clear()
	_group_offsets.clear()
	_strip_labels.clear()
	_ally_offset = Vector3.ZERO
	_bubble_tick = -1
	_bubble_cam_pos = Vector3.ZERO
	_bubble_cam_rot = Vector3.ZERO
	_bubble_cam_fov = 0.0
	_bubble_vp_size = Vector2i.ZERO
	if _ally_bubble != null:
		_remove_node(_ally_bubble)
		_ally_bubble = null


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	_apply_flash(events)
	_sync_strips(s)
	_sync_bubbles(s)


## "+12", "-8", "×2", "÷2" per the contract's gate labels.
static func op_text(op: String, n: int) -> String:
	match op:
		"add":
			return "+%d" % n
		"sub":
			return "-%d" % n
		"mul":
			return "×%d" % n
		"div":
			return "÷%d" % n
	return "%d" % n


static func _panel_center_x(p: GatePanel) -> float:
	return (float(p.x0 + p.x1) * 0.5 - 5000.0) / 1000.0


static func _remove_node(node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _apply_flash(events: Array[Dictionary]) -> void:
	for ev: Dictionary in events:
		if String(ev.get("type", "")) == "gate" and ev.has("strip"):
			_flash[int(ev["strip"])] = FLASH_FRAMES
	var expired: Array = []
	for id: Variant in _flash.keys():
		var frames: int = int(_flash[id]) - 1
		if frames <= 0:
			expired.append(id)
		else:
			_flash[id] = frames
	for id: Variant in expired:
		_flash.erase(id)
	for id: Variant in _strips.keys():
		var flashing: bool = _flash.has(id)
		var mats: Array = _panel_mats.get(id, [])
		for mat: StandardMaterial3D in mats:
			mat.emission_enabled = flashing
			if flashing:
				mat.emission = Color(1.0, 1.0, 1.0)
				mat.emission_energy = 2.0


func _sync_strips(s: BattleState) -> void:
	var live: Dictionary = {}
	for strip: GateStrip in s.strips:
		live[strip.id] = true
		var node: Node3D = _strips.get(strip.id)
		if node == null:
			node = _make_strip(strip)
			_strips[strip.id] = node
		node.position.z = -float(strip.z) / 1000.0
	for id: Variant in _strips.keys():
		if not live.has(id):
			_remove_node(_strips[id])
			_strips.erase(id)
			_flash.erase(id)
			_panel_mats.erase(id)
			_strip_labels.erase(id)


func _make_strip(strip: GateStrip) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Strip_%d" % strip.id
	var mats: Array[StandardMaterial3D] = []
	var strip_labels: Array[Label3D] = []
	for i: int in strip.panels.size():
		var p: GatePanel = strip.panels[i]
		var width: float = float(p.x1 - p.x0 - 2 * PANEL_GAP) / 1000.0
		var base_color: Color = OP_COLORS.get(p.op, Color("#9e9e9e"))
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3(width, PANEL_HEIGHT, PANEL_DEPTH)
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.disable_fog = true
		mat.albedo_color = Color(base_color, 0.60)
		var panel: MeshInstance3D = MeshInstance3D.new()
		panel.name = "Panel%d" % i
		panel.mesh = mesh
		panel.material_override = mat
		panel.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.5, 0.0)
		node.add_child(panel)
		mats.append(mat)
		# A nested, opaque top rail keeps the panel itself translucent while
		# giving every gate a crisp, readable silhouette.
		var frame_mesh: BoxMesh = BoxMesh.new()
		frame_mesh.size = Vector3(width, 0.16, PANEL_DEPTH * 1.4)
		var frame_mat: StandardMaterial3D = StandardMaterial3D.new()
		frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		frame_mat.disable_fog = true
		frame_mat.albedo_color = base_color.lightened(0.35)
		var frame: MeshInstance3D = MeshInstance3D.new()
		frame.name = "TopFrame"
		frame.mesh = frame_mesh
		frame.material_override = frame_mat
		frame.position = Vector3(0.0, PANEL_HEIGHT * 0.5 - 0.08, 0.0)
		panel.add_child(frame)
		var label: Label3D = Label3D.new()
		label.name = "GateLabel%d" % i
		label.text = op_text(p.op, p.n)
		label.font_size = GATE_FONT_SIZE
		label.pixel_size = GATE_PIXEL_SIZE
		label.outline_size = GATE_OUTLINE_SIZE
		label.modulate = Color.WHITE
		label.outline_modulate = Color("#101522")
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.rotation_degrees = Vector3(-17.0, 0.0, 0.0)
		label.no_depth_test = false
		label.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.52, PANEL_DEPTH)
		node.add_child(label)
		strip_labels.append(label)
	_panel_mats[strip.id] = mats
	_strip_labels[strip.id] = strip_labels
	add_child(node)
	return node


## Crowd geometry helpers. Kept as separate tight loops on purpose: a single
## pass with per-soldier branches measured ~3x slower per element than these
## branch-free scans on the busy dev host.
static func _formation_center_z(soldiers: Troops) -> float:
	if soldiers.is_empty():
		return 0.0
	var zs: PackedInt32Array = soldiers.z
	var min_z: int = zs[0]
	var max_z: int = zs[0]
	for i: int in soldiers.size():
		min_z = mini(min_z, zs[i])
		max_z = maxi(max_z, zs[i])
	return float(min_z + max_z) * 0.5


static func _formation_center_x(soldiers: Troops) -> float:
	if soldiers.is_empty():
		return 5000.0
	var xs: PackedInt32Array = soldiers.x
	var total_x: int = 0
	for i: int in soldiers.size():
		total_x += xs[i]
	return float(total_x) / float(soldiers.size())


static func _rear_half_center_z(soldiers: Troops) -> float:
	if soldiers.is_empty():
		return 0.0
	var zs: PackedInt32Array = soldiers.z
	var first_rear: int = soldiers.size() / 2
	var total_z: int = 0
	for i: int in range(first_rear, soldiers.size()):
		total_z += zs[i]
	return float(total_z) / float(soldiers.size() - first_rear)


static func _ensure_world_separation(at: Vector3, ally_at: Vector3) -> Vector3:
	if at.distance_to(ally_at) >= BUBBLE_MIN_SEPARATION:
		return at
	var dx: float = at.x - ally_at.x
	var dy: float = at.y - ally_at.y
	var needed_z: float = sqrt(maxf(0.0, BUBBLE_MIN_SEPARATION * BUBBLE_MIN_SEPARATION - dx * dx - dy * dy))
	# Enemy side is -Z in the view; moving to a more negative Z is the
	# simulation's +Z direction and puts the bubble farther away from allies.
	return Vector3(at.x, at.y, ally_at.z - needed_z - 0.05)


static func _bubble_world_height(label: Label3D) -> float:
	# Include the outline so the collision rect also covers the dark backing.
	return maxf(0.05, (float(label.font_size) + float(label.outline_size) * 2.0)
			* label.pixel_size * 1.10)


static func _bubble_world_width(label: Label3D) -> float:
	var glyphs: float = maxf(1.0, float(label.text.length()))
	return maxf(0.05, (glyphs * float(label.font_size) * 0.62
			+ float(label.outline_size) * 2.0) * label.pixel_size)


static func _bubble_screen_rect(label: Label3D, at: Vector3, camera: Camera3D) -> Rect2:
	if camera == null:
		return Rect2()
	var center: Vector2 = camera.unproject_position(at)
	var world_height: float = _bubble_world_height(label)
	var top: Vector2 = camera.unproject_position(at + Vector3(0.0, world_height * 0.5, 0.0))
	var bottom: Vector2 = camera.unproject_position(at - Vector3(0.0, world_height * 0.5, 0.0))
	var height: float = maxf(1.0, absf(top.y - bottom.y))
	var world_width: float = _bubble_world_width(label)
	var width: float = maxf(1.0, height * world_width / world_height)
	return Rect2(center - Vector2(width, height) * 0.5, Vector2(width, height))


static func _screen_rects_overlap(a: Rect2, b: Rect2) -> bool:
	var a_center: Vector2 = a.position + a.size * 0.5
	var b_center: Vector2 = b.position + b.size * 0.5
	var padding: float = 12.0
	var overlap_x: bool = absf(a_center.x - b_center.x) < (a.size.x + b.size.x) * 0.5 + padding
	var overlap_y: bool = absf(a_center.y - b_center.y) < (a.size.y + b.size.y) * 0.5 + padding
	return overlap_x and overlap_y


static func _fit_bubble(label: Label3D, at: Vector3, camera: Camera3D,
		min_height: float, max_height: float) -> void:
	if camera == null:
		return
	var rect: Rect2 = _bubble_screen_rect(label, at, camera)
	if rect.size.y <= 0.0:
		return
	var target_height: float = clampf(rect.size.y, min_height, max_height)
	if absf(target_height - rect.size.y) < 0.25:
		return
	label.pixel_size = clampf(label.pixel_size * target_height / rect.size.y,
			BUBBLE_MIN_PIXEL_SIZE, BUBBLE_MAX_PIXEL_SIZE)


## Fits once and returns the resulting screen rect, so the first overlap test
## reuses it instead of unprojecting the same position twice. The rect is
## recomputed only when the fit actually changes the size.
static func _fit_and_rect(label: Label3D, at: Vector3, camera: Camera3D,
		min_height: float, max_height: float) -> Rect2:
	var rect: Rect2 = _bubble_screen_rect(label, at, camera)
	if camera != null and rect.size.y > 0.0:
		var target_height: float = clampf(rect.size.y, min_height, max_height)
		if absf(target_height - rect.size.y) >= 0.25:
			label.pixel_size = clampf(label.pixel_size * target_height / rect.size.y,
					BUBBLE_MIN_PIXEL_SIZE, BUBBLE_MAX_PIXEL_SIZE)
			rect = _bubble_screen_rect(label, at, camera)
	return rect


static func _update_bubble_backing(label: Label3D) -> void:
	var backing: MeshInstance3D = label.get_meta("backing") as MeshInstance3D
	if backing == null:
		return
	var quad: QuadMesh = backing.mesh as QuadMesh
	if quad == null:
		return
	var size: Vector2 = Vector2(_bubble_world_width(label) * 1.18,
			_bubble_world_height(label) * 1.12)
	if quad.size != size:
		quad.size = size


## Screen rects for every label of one strip's panels. Computed once per frame
## so bubble searches never unproject the same panel rect per step.
func _strip_label_rects(strip_id: int, camera: Camera3D) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var labels: Array = _strip_labels.get(strip_id, [])
	for label: Label3D in labels:
		rects.append(_bubble_screen_rect(label, label.global_position, camera))
	return rects


static func _overlaps_strip_labels(rect: Rect2, strip_rects: Dictionary,
		ids: Array[int]) -> bool:
	for id: int in ids:
		var labels: Array = strip_rects.get(id, [])
		for other: Rect2 in labels:
			if _screen_rects_overlap(rect, other):
				return true
	return false


static func _nearest_ally_strip(s: BattleState) -> GateStrip:
	var nearest: GateStrip = null
	for strip: GateStrip in s.strips:
		if not strip.ally_crossed and (nearest == null or strip.z < nearest.z):
			nearest = strip
	return nearest


## Same clearance rules as before, but cheap: the size is fitted once at the
## search start (last frame's offset, or the anchor), the panel-label rects
## come from the per-frame cache, and only the bubble's own rect is
## unprojected per step. Returns [position, screen rect at that position].
static func _place_ally_bubble(label: Label3D, start: Vector3,
		strip_rects: Dictionary, ids: Array[int], camera: Camera3D, count: int) -> Array:
	if camera == null:
		return [start, Rect2()]
	var result: Vector3 = start
	var max_height: float = clampf(112.0 - float(count) * 0.12, 72.0,
			ALLY_BUBBLE_MAX_HEIGHT)
	var min_height: float = minf(ALLY_BUBBLE_MIN_HEIGHT, max_height)
	var rect: Rect2 = _fit_and_rect(label, result, camera, min_height, max_height)
	for _step: int in BUBBLE_PUSH_STEPS:
		if not _overlaps_strip_labels(rect, strip_rects, ids):
			return [result, rect]
		# The rear rows are closer to the chase camera. Move down and toward
		# it, rather than floating the count up into the gate labels.
		result.z = minf(result.z + BUBBLE_PUSH_STEP, camera.global_position.z - 0.75)
		result.y = maxf(BUBBLE_MIN_Y, result.y - BUBBLE_LOWER_STEP)
		rect = _bubble_screen_rect(label, result, camera)
	# A final small-size fallback keeps the count over the crowd even in an
	# unusually dense projection; normal battle poses clear in the loop above.
	_fit_bubble(label, result, camera, 32.0, 32.0)
	return [result, _bubble_screen_rect(label, result, camera)]


static func _enemy_bubble_clear(rect: Rect2, ally_rect: Rect2,
		obstacle_rects: Array[Rect2], placed_rects: Array[Rect2]) -> bool:
	for obstacle: Rect2 in obstacle_rects:
		if _screen_rects_overlap(rect, obstacle):
			return false
	if _screen_rects_overlap(rect, ally_rect):
		return false
	for other_rect: Rect2 in placed_rects:
		if _screen_rects_overlap(rect, other_rect):
			return false
	return true


static func _enemy_candidate_rect(label: Label3D, anchor_screen: Vector2, at: Vector3,
		camera: Camera3D) -> Rect2:
	if camera.is_position_behind(at):
		return Rect2()
	var rect: Rect2 = _bubble_screen_rect(label, at, camera)
	var candidate_screen: Vector2 = rect.position + rect.size * 0.5
	if anchor_screen.distance_to(candidate_screen) > ENEMY_BUBBLE_MAX_SCREEN_DISTANCE:
		return Rect2()
	return rect


static func _enemy_lower_candidate(anchor: Vector3, step: int) -> Vector3:
	return Vector3(anchor.x, maxf(BUBBLE_MIN_Y, anchor.y - float(step) * BUBBLE_LOWER_STEP),
			anchor.z + float(step) * BUBBLE_PUSH_STEP * 0.35)


static func _enemy_rise_candidate(anchor: Vector3, step: int) -> Vector3:
	return Vector3(anchor.x, anchor.y + float(step) * BUBBLE_RISE_STEP,
			anchor.z - float(step) * BUBBLE_PUSH_STEP * 0.35)


static func _enemy_search_candidate(anchor: Vector3, first: Vector3, phase: int,
		index: int) -> Vector3:
	if phase == 0:
		return first
	if phase == 1:
		return _enemy_lower_candidate(anchor, index + 1)
	if phase == 2:
		return _enemy_rise_candidate(anchor, index + 1)
	# Sideways candidates are tried around the anchor and around both vertical
	# searches, so a vertical move alone does not have to clear every label.
	var side_count: int = ENEMY_BUBBLE_SIDE_STEPS * 2
	var vertical_index: int = index / side_count
	var side_index: int = index % side_count
	var vertical: Vector3 = anchor
	if vertical_index > 0 and vertical_index <= ENEMY_BUBBLE_LOWER_STEPS:
		vertical = _enemy_lower_candidate(anchor, vertical_index)
	elif vertical_index > ENEMY_BUBBLE_LOWER_STEPS:
		vertical = _enemy_rise_candidate(anchor, vertical_index - ENEMY_BUBBLE_LOWER_STEPS)
	var side_step: int = side_index / 2 + 1
	var side_sign: float = -1.0 if side_index % 2 == 0 else 1.0
	return Vector3(vertical.x + side_sign * float(side_step) * ENEMY_BUBBLE_SIDE_STEP,
			vertical.y, vertical.z)


## Returns [position, screen rect at that position]. The previous offset is
## always considered first; fresh candidates stay within a screen-space
## distance of the crowd so the count remains attributable to its group.
static func _place_enemy_bubble(label: Label3D, anchor: Vector3, start: Vector3,
		ally_at: Vector3, ally_label: Label3D, ally_rect: Rect2,
		obstacle_rects: Array[Rect2], placed_rects: Array[Rect2], camera: Camera3D) -> Array:
	if camera == null:
		return [_avoid_ally_overlap(label, start, ally_at, ally_label, camera), Rect2()]
	var base: Vector3 = _ensure_world_separation(anchor, ally_at)
	var first: Vector3 = _ensure_world_separation(start, ally_at)
	var search_base: Vector3 = Vector3(anchor.x, first.y, first.z)
	var anchor_screen: Vector2 = camera.unproject_position(anchor)
	var first_rect: Rect2 = _fit_and_rect(label, first, camera, ENEMY_BUBBLE_MIN_HEIGHT,
			ENEMY_BUBBLE_MAX_HEIGHT)
	for phase: int in 4:
		var count: int = 1
		if phase == 1:
			count = ENEMY_BUBBLE_LOWER_STEPS
		elif phase == 2:
			count = ENEMY_BUBBLE_RISE_STEPS
		elif phase == 3:
			count = (ENEMY_BUBBLE_LOWER_STEPS + ENEMY_BUBBLE_RISE_STEPS + 1) \
					* ENEMY_BUBBLE_SIDE_STEPS * 2
		for index: int in count:
			var candidate: Vector3 = _enemy_search_candidate(search_base, first, phase, index)
			candidate = _ensure_world_separation(candidate, ally_at)
			var candidate_rect: Rect2 = Rect2()
			if phase == 0:
				if not camera.is_position_behind(candidate):
					candidate_rect = first_rect
				if anchor_screen.distance_to(candidate_rect.position + candidate_rect.size * 0.5) \
						> ENEMY_BUBBLE_MAX_SCREEN_DISTANCE:
					continue
			else:
				candidate_rect = _enemy_candidate_rect(label, anchor_screen, candidate, camera)
			if candidate_rect.size.x <= 0.0:
				continue
			if _enemy_bubble_clear(candidate_rect, ally_rect, obstacle_rects, placed_rects):
				return [candidate, candidate_rect]
	# Do not escape a dense projection by floating the count into the sky.
	# The smallest readable bubble stays at the crowd anchor instead.
	var fallback: Vector3 = base
	_fit_bubble(label, fallback, camera, ENEMY_BUBBLE_MIN_HEIGHT, ENEMY_BUBBLE_MIN_HEIGHT)
	return [fallback, _bubble_screen_rect(label, fallback, camera)]


static func _avoid_ally_overlap(label: Label3D, at: Vector3, ally_at: Vector3,
		ally_label: Label3D, camera: Camera3D) -> Vector3:
	var result: Vector3 = _ensure_world_separation(at, ally_at)
	if camera == null:
		return result
	for _step: int in BUBBLE_PUSH_STEPS:
		var enemy_rect: Rect2 = _bubble_screen_rect(label, result, camera)
		var ally_rect: Rect2 = _bubble_screen_rect(ally_label, ally_at, camera)
		if not _screen_rects_overlap(enemy_rect, ally_rect):
			return _ensure_world_separation(result, ally_at)
		result.z -= BUBBLE_PUSH_STEP
	return _ensure_world_separation(result, ally_at)


func _sync_bubbles(s: BattleState) -> void:
	if _ally_bubble == null:
		_ally_bubble = _make_bubble("AllyBubble", ALLY_COLOR)
	_ally_bubble.text = str(s.allies.size())
	var camera: Camera3D = null
	var viewport: Viewport = get_viewport()
	if viewport != null:
		camera = viewport.get_camera_3d()
	# Exact memoization: with the same state tick and the same projection
	# (camera pose, fov, viewport size) the previous placement is still the
	# placement this frame would compute.
	var cam_pos: Vector3 = Vector3.ZERO
	var cam_rot: Vector3 = Vector3.ZERO
	var cam_fov: float = 0.0
	var vp_size: Vector2i = Vector2i.ZERO
	if camera != null:
		cam_pos = camera.global_position
		cam_rot = camera.global_rotation
		cam_fov = camera.fov
		vp_size = viewport.get_visible_rect().size
	if camera != null and s.tick == _bubble_tick and cam_pos == _bubble_cam_pos \
			and cam_rot == _bubble_cam_rot and cam_fov == _bubble_cam_fov \
			and vp_size == _bubble_vp_size:
		return
	_bubble_tick = s.tick
	if camera != null:
		_bubble_cam_pos = cam_pos
		_bubble_cam_rot = cam_rot
		_bubble_cam_fov = cam_fov
		_bubble_vp_size = vp_size
	# Per-frame caches: each strip's panel-label rects are unprojected once
	# here, not again at every bubble search step.
	var strip_rects: Dictionary = {}
	if camera != null:
		for strip: GateStrip in s.strips:
			strip_rects[strip.id] = _strip_label_rects(strip.id, camera)
	var ally_center_x: float = _formation_center_x(s.allies)
	if s.allies.is_empty():
		ally_center_x = float(s.squad_x)
	var ally_at: Vector3
	if camera != null and not s.allies.is_empty():
		ally_at = Vector3((ally_center_x - 5000.0) / 1000.0, ALLY_BUBBLE_Y,
				-_rear_half_center_z(s.allies) / 1000.0)
	else:
		ally_at = Vector3((ally_center_x - 5000.0) / 1000.0, BUBBLE_Y,
				-_formation_center_z(s.allies) / 1000.0)
	var nearest_ids: Array[int] = []
	var uncrossed_rects: Array[Rect2] = []
	if camera != null:
		var nearest: GateStrip = _nearest_ally_strip(s)
		if nearest != null:
			nearest_ids.append(nearest.id)
		for strip: GateStrip in s.strips:
			if not strip.ally_crossed and strip_rects.has(strip.id):
				uncrossed_rects.append_array(strip_rects[strip.id])
	# Temporal coherence: start from last frame's cleared offset from the anchor.
	var ally_start: Vector3 = ally_at + _ally_offset
	var ally_result: Array = _place_ally_bubble(_ally_bubble, ally_start,
			strip_rects, nearest_ids, camera, s.allies.size())
	_ally_bubble.position = ally_result[0]
	if camera != null:
		_ally_offset = _ally_bubble.position - ally_at
	_update_bubble_backing(_ally_bubble)
	var ally_rect: Rect2 = ally_result[1]
	var live: Dictionary = {}
	var placed_rects: Array[Rect2] = []
	for g: EnemyGroup in s.groups:
		live[g.id] = true
		var label: Label3D = _group_bubbles.get(g.id)
		if label == null:
			label = _make_bubble("GroupBubble_%d" % g.id, ENEMY_COLOR)
			_group_bubbles[g.id] = label
		label.text = str(g.soldiers.size())
		var enemy_center_x: float = _formation_center_x(g.soldiers)
		if g.soldiers.is_empty():
			enemy_center_x = float(g.x)
		var enemy_at: Vector3 = Vector3((enemy_center_x - 5000.0) / 1000.0, BUBBLE_Y,
				-_formation_center_z(g.soldiers) / 1000.0)
		var prev_offset: Vector3 = _group_offsets.get(g.id, Vector3.ZERO)
		var placed: Array = _place_enemy_bubble(label, enemy_at, enemy_at + prev_offset,
				_ally_bubble.position, _ally_bubble, ally_rect, uncrossed_rects,
				placed_rects, camera)
		label.position = placed[0]
		if camera != null:
			_group_offsets[g.id] = label.position - enemy_at
			placed_rects.append(placed[1])
		_update_bubble_backing(label)
	for id: Variant in _group_bubbles.keys():
		if not live.has(id):
			_remove_node(_group_bubbles[id])
			_group_bubbles.erase(id)
			_group_offsets.erase(id)


func _make_bubble(bubble_name: String, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = bubble_name
	label.text = "0"
	label.font_size = BUBBLE_FONT_SIZE
	label.pixel_size = BUBBLE_PIXEL_SIZE
	label.outline_size = BUBBLE_OUTLINE_SIZE
	label.modulate = Color.WHITE
	label.outline_modulate = Color("#101522")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 20
	label.outline_render_priority = 19
	add_child(label)
	# Label3D has no disable_fog property in Godot 4.7. This unshaded
	# billboard backing does, so the dark pill remains readable in fog.
	var backing: MeshInstance3D = MeshInstance3D.new()
	backing.name = "BubbleBacking"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	backing.mesh = quad
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.no_depth_test = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color.darkened(0.82)
	material.render_priority = 10
	backing.material_override = material
	backing.position = Vector3(0.0, 0.0, -0.03)
	label.add_child(backing)
	label.set_meta("backing", backing)
	return label