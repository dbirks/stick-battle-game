class_name GateView extends Node3D
## Read-only renderer for gate strips and count bubbles (contract "View").
## World -> view: X = (x - 5000) / 1000 m, Z = -z / 1000 m. Never mutates state.

const PANEL_HEIGHT: float = 2.6
const PANEL_DEPTH: float = 0.16
const PANEL_GAP: int = 40 # track units trimmed from each side of a panel
const BUBBLE_Y: float = 2.5
const FLASH_FRAMES: int = 18
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const OP_COLORS: Dictionary = {
	"add": Color("#00bfa5"),
	"mul": Color("#26c6da"),
	"sub": Color("#ff7043"),
	"div": Color("#ef5350"),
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
	var node := Node3D.new()
	node.name = "Strip_%d" % strip.id
	var mats: Array[StandardMaterial3D] = []
	for i: int in strip.panels.size():
		var p: GatePanel = strip.panels[i]
		var width: float = float(p.x1 - p.x0 - 2 * PANEL_GAP) / 1000.0
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, PANEL_HEIGHT, PANEL_DEPTH)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(OP_COLORS.get(p.op, Color("#9e9e9e")), 0.38)
		var panel := MeshInstance3D.new()
		panel.name = "Panel%d" % i
		panel.mesh = mesh
		panel.material_override = mat
		panel.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.5, 0.0)
		node.add_child(panel)
		mats.append(mat)
		var label := Label3D.new()
		label.name = "GateLabel%d" % i
		label.text = op_text(p.op, p.n)
		label.font_size = 120
		label.outline_size = 28
		label.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.62, PANEL_DEPTH)
		node.add_child(label)
	_panel_mats[strip.id] = mats
	add_child(node)
	return node


func _sync_bubbles(s: BattleState) -> void:
	if _ally_bubble == null:
		_ally_bubble = _make_bubble("AllyBubble", ALLY_COLOR)
	_ally_bubble.text = str(s.allies.size())
	_ally_bubble.position = Vector3((float(s.squad_x) - 5000.0) / 1000.0, BUBBLE_Y, 0.0)
	var live: Dictionary = {}
	for g: EnemyGroup in s.groups:
		live[g.id] = true
		var label: Label3D = _group_bubbles.get(g.id)
		if label == null:
			label = _make_bubble("GroupBubble_%d" % g.id, ENEMY_COLOR)
			_group_bubbles[g.id] = label
		label.text = str(g.soldiers.size())
		label.position = Vector3((float(g.x) - 5000.0) / 1000.0, BUBBLE_Y, -float(g.z) / 1000.0)
	for id: Variant in _group_bubbles.keys():
		if not live.has(id):
			_remove_node(_group_bubbles[id])
			_group_bubbles.erase(id)


func _make_bubble(bubble_name: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = bubble_name
	label.text = "0"
	label.font_size = 110
	label.outline_size = 32
	label.outline_modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	return label