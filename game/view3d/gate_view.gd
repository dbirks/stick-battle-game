class_name GateView extends Node3D
## Read-only renderer for gate strips and count bubbles (contract "View").
## World -> view: X = (x - 5000) / 1000 m, Z = -z / 1000 m. Never mutates state.

const PANEL_HEIGHT: float = 2.6
const PANEL_DEPTH: float = 0.16
const PANEL_GAP: int = 120 # track units trimmed from each side of a panel
const BUBBLE_Y: float = 4.5
const BUBBLE_WORLD_HEIGHT: float = 3.0
const BUBBLE_MIN_SEPARATION: float = 1.5
const BUBBLE_PUSH_STEP: float = 0.25
const BUBBLE_PUSH_STEPS: int = 120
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


func _make_strip(strip: GateStrip) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Strip_%d" % strip.id
	var mats: Array[StandardMaterial3D] = []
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
	_panel_mats[strip.id] = mats
	add_child(node)
	return node


static func _formation_center_z(soldiers: Array[BSoldier]) -> float:
	if soldiers.is_empty():
		return 0.0
	var min_z: int = soldiers[0].z
	var max_z: int = soldiers[0].z
	for soldier: BSoldier in soldiers:
		min_z = mini(min_z, soldier.z)
		max_z = maxi(max_z, soldier.z)
	return float(min_z + max_z) * 0.5


static func _ensure_world_separation(at: Vector3, ally_at: Vector3) -> Vector3:
	if at.distance_to(ally_at) >= BUBBLE_MIN_SEPARATION:
		return at
	var dx: float = at.x - ally_at.x
	var dy: float = at.y - ally_at.y
	var needed_z: float = sqrt(maxf(0.0, BUBBLE_MIN_SEPARATION * BUBBLE_MIN_SEPARATION - dx * dx - dy * dy))
	# Enemy side is -Z in the view; moving to a more negative Z is the
	# simulation's +Z direction and puts the bubble farther away from allies.
	return Vector3(at.x, at.y, ally_at.z - needed_z - 0.05)


static func _bubble_screen_rect(label: Label3D, at: Vector3, camera: Camera3D) -> Rect2:
	var center: Vector2 = camera.unproject_position(at)
	var top: Vector2 = camera.unproject_position(at + Vector3(0.0, BUBBLE_WORLD_HEIGHT * 0.5, 0.0))
	var bottom: Vector2 = camera.unproject_position(at - Vector3(0.0, BUBBLE_WORLD_HEIGHT * 0.5, 0.0))
	var height: float = maxf(1.0, absf(top.y - bottom.y))
	# A conservative width estimate includes the thick team-colored outline.
	var width: float = height * maxf(0.8, float(label.text.length()) * 0.85)
	return Rect2(center - Vector2(width, height) * 0.5, Vector2(width, height))


static func _screen_rects_overlap(a: Rect2, b: Rect2) -> bool:
	var a_center: Vector2 = a.position + a.size * 0.5
	var b_center: Vector2 = b.position + b.size * 0.5
	var padding: float = 12.0
	var overlap_x: bool = absf(a_center.x - b_center.x) < (a.size.x + b.size.x) * 0.5 + padding
	var overlap_y: bool = absf(a_center.y - b_center.y) < (a.size.y + b.size.y) * 0.5 + padding
	return overlap_x and overlap_y


func _avoid_ally_overlap(label: Label3D, at: Vector3, ally_at: Vector3,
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
	var ally_z: float = _formation_center_z(s.allies)
	var ally_at: Vector3 = Vector3((float(s.squad_x) - 5000.0) / 1000.0, BUBBLE_Y, -ally_z / 1000.0)
	_ally_bubble.position = ally_at
	var camera: Camera3D = null
	var viewport: Viewport = get_viewport()
	if viewport != null:
		camera = viewport.get_camera_3d()
	var live: Dictionary = {}
	for g: EnemyGroup in s.groups:
		live[g.id] = true
		var label: Label3D = _group_bubbles.get(g.id)
		if label == null:
			label = _make_bubble("GroupBubble_%d" % g.id, ENEMY_COLOR)
			_group_bubbles[g.id] = label
		label.text = str(g.soldiers.size())
		var enemy_z: float = _formation_center_z(g.soldiers)
		var enemy_at: Vector3 = Vector3((float(g.x) - 5000.0) / 1000.0, BUBBLE_Y, -enemy_z / 1000.0)
		label.position = _avoid_ally_overlap(label, enemy_at, ally_at, _ally_bubble, camera)
	for id: Variant in _group_bubbles.keys():
		if not live.has(id):
			_remove_node(_group_bubbles[id])
			_group_bubbles.erase(id)


func _make_bubble(bubble_name: String, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = bubble_name
	label.text = "0"
	label.font_size = BUBBLE_FONT_SIZE
	label.pixel_size = BUBBLE_PIXEL_SIZE
	label.outline_size = BUBBLE_OUTLINE_SIZE
	label.modulate = Color.WHITE
	label.outline_modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	return label