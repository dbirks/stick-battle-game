class_name GateView extends Node3D
## Read-only renderer for gates, small army badges, weapon pads and gate FX.
## World -> view: X = (x - 5000) / 1000 m, Z = -z / 1000 m. Never mutates state.

const PANEL_HEIGHT: float = 2.6
const PANEL_DEPTH: float = 0.16
const PANEL_GAP: int = 120
const FLASH_FRAMES: int = 18
const POP_FRAMES: int = 12
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const OP_COLORS: Dictionary = {
	"add": Color("#22c55e"),
	"mul": Color("#3b82f6"),
	"sub": Color("#ef4444"),
	"div": Color("#ef4444"),
}
const GATE_FONT_SIZE: int = 120
const GATE_PIXEL_SIZE: float = 0.009
const GATE_OUTLINE_SIZE: int = 18
const BADGE_FONT_SIZE: int = 96
const BADGE_PIXEL_SIZE: float = 0.006
const BADGE_OUTLINE_SIZE: int = 12
const BADGE_REAR_OFFSET: int = 900
const ALLY_BADGE_Y: float = 0.35
const ENEMY_BADGE_Y: float = 3.0
const ENEMY_BADGE_MAX_Z: int = 40000
const GATE_FLOAT_POOL_SIZE: int = 24
const GATE_FLOAT_LIFE_FRAMES: int = 60
const GATE_FLOAT_FADE_FRAMES: int = 12
const GATE_FLOAT_RISE: float = 0.055
const GATE_FLOAT_Y: float = 3.2
const GATE_FLOAT_FONT_SIZE: int = 80
const ENEMY_GATE_FLOAT_FONT_SIZE: int = 48
const GATE_FLOAT_PIXEL_SIZE: float = 0.007
const GATE_FLOAT_OUTLINE_SIZE: int = 10
const PICKUP_DEPTH: float = 2.4
const PICKUP_LABEL_Y: float = 1.25
const STICK_GLYPH: String = "♟"
const WEAPON_ICONS: Array[String] = ["•", "»", "⋔", "●"]

var _world: BattleWorld
var _strips: Dictionary = {} # strip id -> Node3D
var _panel_mats: Dictionary = {} # strip id -> Array[StandardMaterial3D]
var _panel_nodes: Dictionary = {} # strip id -> Array[MeshInstance3D]
var _strip_labels: Dictionary = {} # strip id -> Array[Label3D]
var _flash: Dictionary = {} # strip id -> remaining frames
var _pop: Dictionary = {} # strip id -> remaining frames
var _ally_badge: Label3D
var _group_badges: Dictionary = {} # group id -> Label3D
var _pickups: Dictionary = {} # pickup id -> Node3D
## Floating labels are allocated once. Inactive labels stay detached from the
## tree, so only live effects are visible and the pool can never exceed 24.
var _floats: Array[Label3D] = []
var _float_life: PackedInt32Array = PackedInt32Array()
var _float_net: PackedInt32Array = PackedInt32Array()
var _float_keys: PackedStringArray = PackedStringArray()
var _float_teams: PackedInt32Array = PackedInt32Array()
var _float_groups: PackedInt32Array = PackedInt32Array()
var _float_colors: Array[Color] = []
var _float_in_tree: PackedByteArray = PackedByteArray()
var _float_slots: Dictionary = {} # aggregate key -> pool slot
var _next_float: int = 0
## Reused scratch storage keeps refresh() free of per-frame dictionaries/arrays.
var _live: Dictionary = {}
var _expired_ids: Array[int] = []


func bind(world: BattleWorld) -> void:
	_world = world
	_clear_node_dictionary(_strips)
	_clear_node_dictionary(_group_badges)
	_clear_node_dictionary(_pickups)
	if _ally_badge != null:
		_remove_node(_ally_badge)
		_ally_badge = null
	_clear_floats()
	_flash.clear()
	_pop.clear()
	_panel_mats.clear()
	_panel_nodes.clear()
	_strip_labels.clear()
	_next_float = 0


func on_restart() -> void:
	_flash.clear()
	_pop.clear()
	for i: int in _float_life.size():
		if _float_life[i] > 0:
			_retire_float(i)


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_ensure_float_pool()
	# Age old effects first, so a new event gets a full lifetime and starts at
	# the crossers' current average position rather than one frame late.
	_age_effects()
	_apply_events(events)
	var s: BattleState = _world.state
	_sync_strips(s)
	_sync_badges(s)
	_sync_pickups(s)
	_apply_effects()


## "+12", "−8", "×2", "÷2" per the contract's gate labels.
static func op_text(op: String, n: int) -> String:
	match op:
		"add":
			return "+%d" % n
		"sub":
			return "−%d" % n
		"mul":
			return "×%d" % n
		"div":
			return "÷%d" % n
	return "%d" % n


static func _panel_center_x(p: GatePanel) -> float:
	return (float(p.x0 + p.x1) * 0.5 - 5000.0) / 1000.0


static func _remove_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


static func _clear_node_dictionary(nodes: Dictionary) -> void:
	for id: Variant in nodes.keys():
		_remove_node(nodes[id])
	nodes.clear()


func _exit_tree() -> void:
	# Detached pool entries are not owned by the SceneTree and need explicit
	# cleanup when a view is discarded without another bind().
	for label: Label3D in _floats:
		if is_instance_valid(label) and label.get_parent() == null:
			label.free()
	_floats.clear()


func _apply_events(events: Array[Dictionary]) -> void:
	for ev: Dictionary in events:
		if String(ev.get("type", "")) != "gate":
			continue
		if ev.has("strip"):
			var strip_id: int = int(ev["strip"])
			_flash[strip_id] = FLASH_FRAMES
			_pop[strip_id] = POP_FRAMES
		_spawn_gate_float(ev)


func _age_effects() -> void:
	_expired_ids.clear()
	for id: int in _flash:
		var frames: int = int(_flash[id]) - 1
		if frames <= 0:
			_expired_ids.append(id)
		else:
			_flash[id] = frames
	for id: int in _expired_ids:
		_flash.erase(id)
	_expired_ids.clear()
	for id: int in _pop:
		var frames: int = int(_pop[id]) - 1
		if frames <= 0:
			_expired_ids.append(id)
		else:
			_pop[id] = frames
	for id: int in _expired_ids:
		_pop.erase(id)
	for i: int in _float_life.size():
		if _float_life[i] <= 0:
			continue
		_float_life[i] -= 1
		if _float_life[i] <= 0:
			_retire_float(i)
			continue
		var label: Label3D = _floats[i]
		if _float_teams[i] == BattleRules.ENEMY:
			var group: EnemyGroup = _world.state.find_group(_float_groups[i])
			if group == null or group.z > ENEMY_BADGE_MAX_Z:
				_retire_float(i)
				continue
		label.position.y += GATE_FLOAT_RISE
		var alpha: float = minf(1.0, float(_float_life[i]) / float(GATE_FLOAT_FADE_FRAMES))
		label.modulate = Color(_float_colors[i], alpha)
		label.outline_modulate = Color(_float_colors[i].darkened(0.65), alpha)


func _apply_effects() -> void:
	for id: int in _strips:
		var flashing: bool = _flash.has(id)
		var mats: Array = _panel_mats[id]
		for mat: StandardMaterial3D in mats:
			mat.emission_enabled = flashing
			if flashing:
				mat.emission = Color.WHITE
				mat.emission_energy = 2.0
		var pop_frames: int = int(_pop.get(id, 0))
		var pop_scale: float = 1.0
		if pop_frames > 0:
			pop_scale += 0.18 * float(pop_frames) / float(POP_FRAMES)
		var panels: Array = _panel_nodes[id]
		for panel: MeshInstance3D in panels:
			panel.scale = Vector3.ONE * pop_scale
		var labels: Array = _strip_labels[id]
		for label: Label3D in labels:
			label.scale = Vector3.ONE * pop_scale


func _sync_strips(s: BattleState) -> void:
	_live.clear()
	for strip: GateStrip in s.strips:
		_live[strip.id] = true
		var node: Node3D = _strips.get(strip.id)
		if node == null:
			node = _make_strip(strip)
			_strips[strip.id] = node
		node.position.z = -float(strip.z) / 1000.0
	_expired_ids.clear()
	for id: int in _strips:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		_remove_node(_strips[id])
		_strips.erase(id)
		_flash.erase(id)
		_pop.erase(id)
		_panel_mats.erase(id)
		_panel_nodes.erase(id)
		_strip_labels.erase(id)


func _make_strip(strip: GateStrip) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Strip_%d" % strip.id
	var mats: Array[StandardMaterial3D] = []
	var panels: Array[MeshInstance3D] = []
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
		panels.append(panel)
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
		mats.append(frame_mat)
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
	_panel_nodes[strip.id] = panels
	_strip_labels[strip.id] = strip_labels
	add_child(node)
	return node

func _sync_badges(s: BattleState) -> void:
	if s.allies.is_empty():
		if _ally_badge != null:
			_remove_node(_ally_badge)
			_ally_badge = null
	else:
		if _ally_badge == null:
			_ally_badge = _make_badge("AllyBadge", ALLY_COLOR)
		_ally_badge.text = str(s.allies.size())
		_ally_badge.position = _ally_badge_position(s.allies)
	_live.clear()
	for g: EnemyGroup in s.groups:
		if g.z > ENEMY_BADGE_MAX_Z or g.soldiers.is_empty():
			continue
		_live[g.id] = true
		var badge: Label3D = _group_badges.get(g.id)
		if badge == null:
			badge = _make_badge("GroupBadge_%d" % g.id, ENEMY_COLOR)
			_group_badges[g.id] = badge
		badge.text = str(g.soldiers.size())
		badge.position = _enemy_badge_position(g)
	_expired_ids.clear()
	for id: int in _group_badges:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		_remove_node(_group_badges[id])
		_group_badges.erase(id)


func _make_badge(badge_name: String, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = badge_name
	label.text = "0"
	label.font_size = BADGE_FONT_SIZE
	label.pixel_size = BADGE_PIXEL_SIZE
	label.outline_size = BADGE_OUTLINE_SIZE
	label.modulate = color
	label.outline_modulate = color.darkened(0.65)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 20
	label.outline_render_priority = 19
	label.set_meta("badge_color", color)
	var glyph: Label3D = Label3D.new()
	glyph.name = "BadgeGlyph"
	# A chess-pawn silhouette is a compact stick-figure glyph at phone size.
	glyph.text = STICK_GLYPH
	glyph.font_size = BADGE_FONT_SIZE
	glyph.pixel_size = BADGE_PIXEL_SIZE
	glyph.outline_size = BADGE_OUTLINE_SIZE
	glyph.modulate = color
	glyph.outline_modulate = color.darkened(0.65)
	glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	glyph.no_depth_test = true
	glyph.render_priority = 21
	glyph.outline_render_priority = 20
	glyph.position = Vector3(-0.55, 0.0, -0.02)
	label.add_child(glyph)
	add_child(label)
	return label


static func _rear_centre(t: Troops, ally: bool) -> Vector2:
	if t.is_empty():
		return Vector2(5000.0, 0.0)
	var rear_z: int = t.z[0]
	for i: int in t.size():
		if ally:
			rear_z = mini(rear_z, t.z[i])
		else:
			rear_z = maxi(rear_z, t.z[i])
	var total_x: int = 0
	var count: int = 0
	for i: int in t.size():
		if t.z[i] == rear_z:
			total_x += t.x[i]
			count += 1
	# All rear-row z values are equal. Keeping z as the integer also avoids
	# dividing a negative ally coordinate in this view helper.
	return Vector2(float(total_x) / float(count), float(rear_z))


static func _ally_badge_position(t: Troops) -> Vector3:
	var rear: Vector2 = _rear_centre(t, true)
	return Vector3((rear.x - 5000.0) / 1000.0, ALLY_BADGE_Y,
			-(rear.y - float(BADGE_REAR_OFFSET)) / 1000.0)


static func _enemy_badge_position(g: EnemyGroup) -> Vector3:
	var rear: Vector2 = _rear_centre(g.soldiers, false)
	return Vector3((rear.x - 5000.0) / 1000.0, ENEMY_BADGE_Y, -rear.y / 1000.0)


func _sync_pickups(s: BattleState) -> void:
	_live.clear()
	for pickup: Pickup in s.pickups:
		_live[pickup.id] = true
		var node: Node3D = _pickups.get(pickup.id)
		if node != null and int(node.get_meta("weapon", -1)) != pickup.weapon:
			_remove_node(node)
			node = null
		if node == null:
			node = _make_pickup(pickup)
			_pickups[pickup.id] = node
		node.position = Vector3(_pickup_center_x(pickup), 0.04, -float(pickup.z) / 1000.0)
	_expired_ids.clear()
	for id: int in _pickups:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		_remove_node(_pickups[id])
		_pickups.erase(id)


static func _pickup_center_x(pickup: Pickup) -> float:
	return (float(pickup.x0 + pickup.x1) * 0.5 - 5000.0) / 1000.0


static func _weapon_color(weapon: int) -> Color:
	match weapon:
		BattleRules.RAPID:
			return Color("#4ade80")
		BattleRules.SPREAD:
			return Color("#60a5fa")
		BattleRules.HEAVY:
			return Color("#fb923c")
	return Color("#ffd166")


func _make_pickup(pickup: Pickup) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Pickup_%d" % pickup.id
	node.set_meta("weapon", pickup.weapon)
	var weapon: int = clampi(pickup.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	var color: Color = _weapon_color(weapon)
	var width: float = maxf(0.2, float(pickup.x1 - pickup.x0) / 1000.0)
	var pad: MeshInstance3D = MeshInstance3D.new()
	pad.name = "Pad"
	var pad_mesh: BoxMesh = BoxMesh.new()
	pad_mesh.size = Vector3(width, 0.05, PICKUP_DEPTH)
	pad.mesh = pad_mesh
	pad.material_override = _pickup_material(color, 0.52, 1.8)
	node.add_child(pad)
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.name = "GlowPad"
	var glow_mesh: BoxMesh = BoxMesh.new()
	glow_mesh.size = Vector3(width + 0.18, 0.025, PICKUP_DEPTH + 0.18)
	glow.mesh = glow_mesh
	glow.material_override = _pickup_material(color, 0.18, 2.4)
	glow.position.y = -0.02
	node.add_child(glow)
	var icon: Label3D = _make_pickup_label("WeaponIcon", WEAPON_ICONS[weapon], 80, 0.007, color,
			Vector3(-0.55, PICKUP_LABEL_Y, 0.0))
	icon.set_meta("weapon_icon", WEAPON_ICONS[weapon])
	node.add_child(icon)
	var weapon_name: String = String(BattleRules.WEAPON_NAMES[weapon])
	var name_label: Label3D = _make_pickup_label("WeaponName", weapon_name, 64, 0.006,
			Color.WHITE, Vector3(0.35, PICKUP_LABEL_Y, 0.0))
	name_label.set_meta("weapon_name", weapon_name)
	node.add_child(name_label)
	add_child(node)
	return node


static func _pickup_material(color: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy = energy
	return material


static func _make_pickup_label(label_name: String, text: String, font_size: int,
		pixel_size: float, color: Color, at: Vector3) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color("#101522")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 20
	label.outline_render_priority = 19
	label.position = at
	return label

func _ensure_float_pool() -> void:
	if not _floats.is_empty():
		return
	_float_life.resize(GATE_FLOAT_POOL_SIZE)
	_float_net.resize(GATE_FLOAT_POOL_SIZE)
	_float_keys.resize(GATE_FLOAT_POOL_SIZE)
	_float_teams.resize(GATE_FLOAT_POOL_SIZE)
	_float_groups.resize(GATE_FLOAT_POOL_SIZE)
	_float_colors.resize(GATE_FLOAT_POOL_SIZE)
	_float_in_tree.resize(GATE_FLOAT_POOL_SIZE)
	for i: int in GATE_FLOAT_POOL_SIZE:
		var label: Label3D = Label3D.new()
		label.name = "GateFloat_%d" % i
		label.font_size = GATE_FLOAT_FONT_SIZE
		label.pixel_size = GATE_FLOAT_PIXEL_SIZE
		label.outline_size = GATE_FLOAT_OUTLINE_SIZE
		label.modulate = Color.WHITE
		label.outline_modulate = Color("#101522")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.render_priority = 30
		label.outline_render_priority = 29
		label.visible = false
		_floats.append(label)
		_float_net[i] = 0
		_float_keys[i] = ""
		_float_teams[i] = BattleRules.ALLY
		_float_groups[i] = -1
		_float_colors[i] = Color.WHITE
		_float_in_tree[i] = 0


func _clear_floats() -> void:
	for label: Label3D in _floats:
		_remove_node(label)
	_floats.clear()
	_float_life = PackedInt32Array()
	_float_net = PackedInt32Array()
	_float_keys = PackedStringArray()
	_float_teams = PackedInt32Array()
	_float_groups = PackedInt32Array()
	_float_colors.clear()
	_float_in_tree = PackedByteArray()
	_float_slots.clear()
	_next_float = 0


func _take_float_slot() -> int:
	for i: int in _float_life.size():
		if _float_life[i] <= 0:
			return i
	var slot: int = _next_float % _float_life.size()
	_retire_float(slot)
	return slot


func _retire_float(slot: int) -> void:
	if slot < 0 or slot >= _float_life.size():
		return
	_float_life[slot] = 0
	var key: String = _float_keys[slot]
	if int(_float_slots.get(key, -1)) == slot:
		_float_slots.erase(key)
	_float_keys[slot] = ""
	_float_net[slot] = 0
	_float_teams[slot] = BattleRules.ALLY
	_float_groups[slot] = -1
	var label: Label3D = _floats[slot]
	if label.get_parent() != null:
		label.get_parent().remove_child(label)
	_float_in_tree[slot] = 0
	label.visible = false


static func _gate_float_key(ev: Dictionary) -> String:
	return "%d:%d:%d:%d" % [
		int(ev.get("strip", -1)), int(ev.get("panel", 0)),
		int(ev.get("team", BattleRules.ALLY)), int(ev.get("group", -1)),
	]


static func _removed_count(ev: Dictionary) -> int:
	var removed: Variant = ev.get("removed", [])
	if typeof(removed) == TYPE_ARRAY:
		var values: Array = removed
		return values.size()
	if typeof(removed) == TYPE_PACKED_INT32_ARRAY:
		var packed_values: PackedInt32Array = removed
		return packed_values.size()
	return int(removed)


static func _aggregate_text(net: int, op: String, n: int) -> String:
	if net > 0:
		return "+%d" % net
	if net < 0:
		return str(net).replace("-", "−")
	return op_text(op, n)


func _enemy_gate_visible(ev: Dictionary) -> bool:
	var group: EnemyGroup = _world.state.find_group(int(ev.get("group", -1)))
	return group != null and group.z <= ENEMY_BADGE_MAX_Z


## One pooled label per (strip, panel, team, group), with a running net change.
func _spawn_gate_float(ev: Dictionary) -> void:
	var team: int = int(ev.get("team", BattleRules.ALLY))
	if team == BattleRules.ENEMY and not _enemy_gate_visible(ev):
		return
	var key: String = _gate_float_key(ev)
	var slot: int = -1
	if _float_slots.has(key):
		slot = int(_float_slots[key])
		if slot < 0 or slot >= _float_life.size() or _float_life[slot] <= 0:
			_float_slots.erase(key)
			slot = -1
	if slot < 0:
		slot = _take_float_slot()
		_float_slots[key] = slot
		_float_keys[slot] = key
		_float_net[slot] = 0
		_float_teams[slot] = team
		_float_groups[slot] = int(ev.get("group", -1))
	var label: Label3D = _floats[slot]
	var enemy: bool = team == BattleRules.ENEMY
	var op: String = String(ev.get("op", ""))
	var color: Color = ENEMY_COLOR if enemy else OP_COLORS.get(op, Color("#9e9e9e"))
	_float_net[slot] = _float_net[slot] + int(ev.get("added", 0)) - _removed_count(ev)
	label.text = _aggregate_text(_float_net[slot], op, int(ev.get("n", 0)))
	label.font_size = ENEMY_GATE_FLOAT_FONT_SIZE if enemy else GATE_FLOAT_FONT_SIZE
	label.pixel_size = GATE_FLOAT_PIXEL_SIZE * (0.75 if enemy else 1.0)
	label.outline_size = GATE_FLOAT_OUTLINE_SIZE
	label.modulate = color
	label.outline_modulate = color.darkened(0.65)
	label.position = _gate_float_position(ev)
	label.visible = true
	_float_life[slot] = GATE_FLOAT_LIFE_FRAMES
	_float_colors[slot] = color
	if _float_in_tree[slot] == 0:
		add_child(label)
		_float_in_tree[slot] = 1
	label.set_meta("gate_key", key)
	label.set_meta("gate_team", team)
	label.set_meta("gate_op", op)
	_next_float = (slot + 1) % _float_life.size()


func _event_army(ev: Dictionary) -> Troops:
	var s: BattleState = _world.state
	if int(ev.get("team", BattleRules.ALLY)) == BattleRules.ENEMY:
		var group: EnemyGroup = s.find_group(int(ev.get("group", -1)))
		if group != null:
			return group.soldiers
		return null
	return s.allies


func _gate_float_position(ev: Dictionary) -> Vector3:
	var army: Troops = _event_army(ev)
	var crossers: Array = ev.get("crossers", [])
	var total_x: float = 0.0
	var total_z: float = 0.0
	var count: int = 0
	if army != null:
		# This linear lookup is intentionally event-only. Labels are repositioned
		# only by new events; refresh() never searches soldier ids every frame.
		for id: Variant in crossers:
			var index: int = army.index_of(int(id))
			if index < 0:
				continue
			total_x += (float(army.x[index]) - 5000.0) / 1000.0
			total_z += -float(army.z[index]) / 1000.0
			count += 1
	if count > 0:
		return Vector3(total_x / float(count), GATE_FLOAT_Y, total_z / float(count))
	# Removed crossers may already have left the army. A panel anchor is a
	# truthful fallback for that rare event; never search ids every frame.
	var strip_id: int = int(ev.get("strip", -1))
	for strip: GateStrip in _world.state.strips:
		if strip.id != strip_id:
			continue
		var panel_index: int = int(ev.get("panel", 0))
		if panel_index >= 0 and panel_index < strip.panels.size():
			var p: GatePanel = strip.panels[panel_index]
			return Vector3(_panel_center_x(p), GATE_FLOAT_Y, -float(strip.z) / 1000.0)
		break
	if army != null and not army.is_empty():
		return _army_average_position(army)
	return Vector3(0.0, GATE_FLOAT_Y, 0.0)


static func _army_average_position(t: Troops) -> Vector3:
	if t.is_empty():
		return Vector3(0.0, GATE_FLOAT_Y, 0.0)
	var total_x: float = 0.0
	var total_z: float = 0.0
	for i: int in t.size():
		total_x += (float(t.x[i]) - 5000.0) / 1000.0
		total_z += -float(t.z[i]) / 1000.0
	return Vector3(total_x / float(t.size()), GATE_FLOAT_Y, total_z / float(t.size()))
