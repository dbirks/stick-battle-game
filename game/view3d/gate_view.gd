class_name GateView extends Node3D
## Read-only renderer for gates, small army badges, weapon pads and gate FX.
## World -> view: X = (x - 5000) / 1000 m, Z = -z / 1000 m. Never mutates state.

const PANEL_HEIGHT: float = 2.6
const PASSED_PANEL_HEIGHT: float = 0.18
const PASSED_HEIGHT_Z: int = -900
const PASSED_FADE_Z: int = -3000
const NORMAL_PANEL_ALPHA: float = 0.60
const PASSED_PANEL_ALPHA: float = 0.12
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
## Floating gate results use the same green/red grammar as the operation:
## gains are green (including a multiplier), losses are red.
const GATE_RESULT_COLORS: Dictionary = {
	"add": Color("#22c55e"),
	"mul": Color("#22c55e"),
	"sub": Color("#ef4444"),
	"div": Color("#ef4444"),
}
const GATE_FONT_SIZE: int = 120
const GATE_PIXEL_SIZE: float = 0.009
const GATE_OUTLINE_SIZE: int = 18
const BADGE_FONT_SIZE: int = 96
const BADGE_PIXEL_SIZE: float = 0.00032
const ENEMY_BADGE_PIXEL_SIZE: float = 0.00025
const BADGE_OUTLINE_SIZE: int = 12
const BADGE_OUTLINE_COLOR: Color = Color("#101522")
const BADGE_BACKING_COLOR: Color = Color("#101522")
const BADGE_BACKING_ALPHA: float = 0.65
const BADGE_BACKING_TEXTURE_SIZE: int = 64
const BADGE_BACKING_RADIUS: int = 12
const BADGE_REAR_OFFSET: int = 900
const BADGE_SCREEN_MARGIN: float = 120.0
const BADGE_MIN_PROJECT_DEPTH: float = 14.0
const BADGE_MAX_SCREEN_Y: float = 0.90
const ALLY_BADGE_Y: float = 0.35
# The far gate labels share the badges' screen space. Ease the badge upward as
# a group approaches that range, and give bosses extra crown clearance.
const ENEMY_BADGE_Y: float = 3.3
const ENEMY_BADGE_FAR_Y: float = 5.0
const ENEMY_BADGE_FAR_Z: int = 18000
const ENEMY_BADGE_FAR_FULL_Z: int = 26000
const ENEMY_BADGE_BOSS_LIFT: float = 1.5
const ENEMY_BADGE_MAX_Z: int = 40000
# An engaged group's soldiers cluster at the melee line while the group
# anchor drifts toward squad_x, so its badge follows the front-line soldiers
# (the lowest-z row, within this many millimetres of the group's minimum z).
const ENEMY_BADGE_FRONT_EPS: int = 150
# A group walking within this many millimetres of a strip lifts its badge clear
# of the panel top and its number. The lift eases over ENEMY_BADGE_LIFT_TICKS
# (0.2 s at 60 ticks/s) and fades the backing so gate numbers stay readable.
const ENEMY_BADGE_STRIP_Z: int = 6000
const ENEMY_BADGE_LIFT_CLEARANCE: float = 1.4
const ENEMY_BADGE_LIFT_TICKS: int = 12
const ENEMY_BADGE_LIFTED_BACKING_ALPHA: float = 0.45
# Multiply panels shimmer gold between the label colour and #fff3b0. ×2 pulses
# over 1.2 s; each further multiplier step halves the period (×3 in 0.6 s).
const MUL_SHIMMER_BASE_TICKS: float = 72.0
const MUL_SHIMMER_COLOR: Color = Color("#fff3b0")
const MUL_SHIMMER_SCALE: float = 1.08
const GATE_FLOAT_POOL_SIZE: int = 3
const GATE_FLOAT_LIFE_FRAMES: int = 48
const GATE_FLOAT_FADE_FRAMES: int = 12
const GATE_FLOAT_RISE: float = 0.012
const GATE_FLOAT_Y: float = 3.2 # Legacy anchor; live feedback is panel-relative.
const GATE_FLOAT_TOP_OFFSET: float = 0.35
const GATE_FLOAT_FONT_SIZE: int = 80
const ENEMY_GATE_FLOAT_FONT_SIZE: int = 48
const GATE_FLOAT_PIXEL_SIZE: float = 0.007
const GATE_FLOAT_OUTLINE_SIZE: int = 10
const PICKUP_DEPTH: float = 2.5
const PICKUP_LABEL_Y: float = 1.45
const PICKUP_BEACON_Y: float = 1.05
const PICKUP_BEACON_BOB: float = 0.16
const PICKUP_BEACON_SPEED: float = 4.0
const PICKUP_NAME_FONT_SIZE: int = 80
# World-sized icons and labels shrink naturally with distance instead of covering nearer gates.
const PICKUP_ICON_PIXEL_SIZE: float = 0.015
const PICKUP_NAME_PIXEL_SIZE: float = 0.008
const PICKUP_ICON_Y_OFFSET: float = 0.56
const BADGE_GLYPH_TEXTURE_SIZE: int = 32
const WEAPON_ICON_TEXTURE_SIZE: int = 48
const MAX_GATE_BURSTS: int = 48
const GATE_SPARKLE_FRAMES: int = 20
const GATE_SPARKLE_TEXTURE_SIZE: int = 32
const GATE_SPARKLE_ALLY_SIZE: float = 0.20
const GATE_SPARKLE_ENEMY_SIZE: float = 0.14
const GATE_SPARKLE_ALLY_COUNT: int = 10
const GATE_SPARKLE_BAD_COUNT: int = 8
const GATE_SPARKLE_ENEMY_COUNT: int = 4
const GATE_SPARKLE_GRAVITY: float = 0.006
const SPARKLE_BUFFER_FLOATS: int = 16
const GOLD_COLOR: Color = Color("#ffd166")
const SHATTER_COLOR: Color = Color("#55596a")
const FLIP_SNAP_FRAMES: int = 9
const FLIP_SNAP_SCALE: float = 0.18
const FLIP_TIMER_THICKNESS: float = 0.18
const FLIP_NEXT_FONT_SCALE: float = 0.42
const MIN_LABEL_FONT_SCALE: float = 0.70
# ADR-0022 Crossroads: the route-fork signpost gate. Tall boards on posts,
# one per equal-width route lane; the sign under squad_x is highlighted and
# the picked sign flashes while the others fade on the "route" event. The
# boards are much larger than the v5 signs (old height 2.3 m) and their posts
# lift them above any gate panel standing in front of them (panels are
# PANEL_HEIGHT = 2.6 m tall); board height grows to fit the name and the
# two-line ALL-CAPS hint so the text stays readable at 540x960.
const FORK_BOARD_HEIGHT: float = 3.7  # base board height; content may grow it
const FORK_BOARD_DEPTH: float = 0.14
const FORK_POST_HEIGHT: float = 2.7
const FORK_SIGN_MARGIN: float = 0.25
const FORK_HIGHLIGHT_SCALE: float = 1.08
const FORK_FLASH_FRAMES: int = 30
# v6 review: the divider is a short ground stripe across the track at the sign
# line (not a long wedge that stabbed through the army), and it fades out as
# the fork comes within this many millimetres of the army front (ALLY_FRONT_Z).
const FORK_DIVIDER_FADE_Z: int = 1500
const FORK_DIVIDER_WIDTH: float = 0.9  # the stripe's depth in metres
const FORK_DIVIDER_COLOR: Color = Color("#d8c49a")
const FORK_NAME_FONT_SIZE: int = 150
const FORK_HINT_FONT_SIZE: int = 104
const FORK_LABEL_PIXEL_SIZE: float = 0.009
const FORK_HINT_PIXEL_SIZE: float = 0.0077
# Per-character width estimate in ems, used only when font metrics are
# unavailable. Deliberately wide so names fit their boards with margin (v6
# review: BOUNTY overflowed its board at the old 0.60).
const FORK_LABEL_CHAR_WIDTH: float = 0.68
# Side margin kept inside every board so text and its outline never touch the rim.
const FORK_LABEL_MARGIN: float = 0.16
const FORK_LABEL_OUTLINE_SIZE: int = 16
# Vertical layout of one board: pad, name block, gap, hint lines, pad.
const FORK_BOARD_PAD: float = 0.35
const FORK_BOARD_GAP: float = 0.30
const FORK_NAME_BLOCK: float = 1.35  # FORK_NAME_FONT_SIZE * FORK_LABEL_PIXEL_SIZE
const FORK_POST_COLOR: Color = Color("#6b4f35")
const BOUNTY_BADGE_FONT_SIZE: int = 56
const BOUNTY_BADGE_LIFT: float = 1.2
const BOUNTY_BADGE_BOB: float = 0.08
const BOUNTY_BADGE_BOB_SPEED: float = 0.09

var _world: BattleWorld
var _strips: Dictionary = {} # strip id -> Node3D
var _panel_mats: Dictionary = {} # strip id -> Array[Material] (panel shader + frame material)
var _panel_nodes: Dictionary = {} # strip id -> Array[MeshInstance3D]
var _strip_labels: Dictionary = {} # strip id -> Array[Label3D]
var _strip_glyphs: Dictionary = {} # strip id -> Array[Sprite3D] (procedural star/cross)
var _strip_op_labels: Dictionary = {} # golden panel key -> visible operation label
var _strip_flip_labels: Dictionary = {} # flip panel key -> incoming-op sub-label
var _flash: Dictionary = {} # strip id -> remaining frames
var _pop: Dictionary = {} # strip id -> remaining frames
var _flip_signatures: Dictionary = {} # panel key -> active op and n
var _flip_snap: Dictionary = {} # panel key -> remaining snap frames
var _shattered: Dictionary = {} # panel key -> enemy/shattered golden panel
var _claim_teams: Dictionary = {} # panel key -> last claimed team
var _ally_badge: Label3D
var _group_badges: Dictionary = {} # group id -> Label3D
var _badge_lift: Dictionary = {} # group id -> eased 0..1 lift above gate panels
var _anim_tick: int = 0 # last simulation tick consumed by the view
var _pickups: Dictionary = {} # pickup id -> Node3D
## ADR-0022: the route fork on the road. One node per fork id; built once when
## a fork spawns and only re-transformed afterwards (no per-frame allocation).
var _fork_node: Node3D = null
var _fork_id: int = -1
var _fork_sign_nodes: Array[Node3D] = []
var _fork_boards: Array[StandardMaterial3D] = []
var _fork_labels: Array[Array] = []  # per sign: [name_label, hint_label]
var _fork_divider_mat: StandardMaterial3D = null
var _fork_chosen: int = -1
var _fork_chosen_route: int = -1  # the route id that flashed on the "route" event
var _fork_flash: int = 0  # frames left on the post-crossing flash/fade
var _bounty_badge: Label3D = null
## Floating labels are allocated once. Inactive labels stay detached from the
## tree, so only live effects are visible and the pool can never exceed three.
var _floats: Array[Label3D] = []
var _float_life: PackedFloat32Array = PackedFloat32Array()
var _float_net: PackedInt32Array = PackedInt32Array()
var _float_keys: PackedStringArray = PackedStringArray()
var _float_teams: PackedInt32Array = PackedInt32Array()
var _float_groups: PackedInt32Array = PackedInt32Array()
var _float_colors: Array[Color] = []
var _float_in_tree: PackedByteArray = PackedByteArray()
var _float_slots: Dictionary = {} # aggregate key -> pool slot
var _next_float: int = 0
var _float_strips: PackedInt32Array = PackedInt32Array()
var _float_panels: PackedInt32Array = PackedInt32Array()
## Fixed-capacity sparkle pool. All arrays and the MultiMesh buffer are allocated
## once; a refresh only rewrites the existing buffer.
var _sparkle_instance: MultiMeshInstance3D
var _sparkle_mm: MultiMesh
var _sparkle_buffer: PackedFloat32Array = PackedFloat32Array()
var _sparkle_origin: PackedFloat32Array = PackedFloat32Array()
var _sparkle_velocity: PackedFloat32Array = PackedFloat32Array()
var _sparkle_age: PackedFloat32Array = PackedFloat32Array()
var _sparkle_life: PackedFloat32Array = PackedFloat32Array()
var _sparkle_size: PackedFloat32Array = PackedFloat32Array()
var _sparkle_strip: PackedInt32Array = PackedInt32Array()
var _sparkle_colors: Array[Color] = []
var _next_sparkle: int = 0
var _float_rise: PackedFloat32Array = PackedFloat32Array()
var _latest_ally_strip: int = -1
var _latest_enemy_strip: int = -1
var _feedback_strip: int = -1
## Reused scratch storage keeps refresh() free of per-frame dictionaries/arrays.
var _live: Dictionary = {}
var _expired_ids: Array[int] = []
static var _badge_texture_cache: ImageTexture
static var _stick_icon_texture_cache: ImageTexture
static var _weapon_icon_texture_cache: Dictionary = {}
static var _sparkle_texture_cache: ImageTexture
static var _gate_glyph_texture_cache: Dictionary = {}
static var _depth_occluder_material_cache: ShaderMaterial


func bind(world: BattleWorld) -> void:
	_world = world
	_clear_node_dictionary(_strips)
	_clear_node_dictionary(_group_badges)
	_badge_lift.clear()
	_anim_tick = 0
	_clear_node_dictionary(_pickups)
	_destroy_fork_node()
	_clear_bounty_badge()
	_clear_sparkles()
	if _ally_badge != null:
		_remove_node(_ally_badge)
		_ally_badge = null
	_clear_floats()
	_flash.clear()
	_pop.clear()
	_flip_signatures.clear()
	_flip_snap.clear()
	_shattered.clear()
	_claim_teams.clear()
	_panel_mats.clear()
	_panel_nodes.clear()
	_strip_labels.clear()
	_strip_glyphs.clear()
	_strip_op_labels.clear()
	_strip_flip_labels.clear()
	_next_float = 0
	_latest_ally_strip = -1
	_latest_enemy_strip = -1
	_feedback_strip = -1
	_ensure_sparkle_pool()


func on_restart() -> void:
	_flash.clear()
	_pop.clear()
	_flip_signatures.clear()
	_flip_snap.clear()
	_shattered.clear()
	_claim_teams.clear()
	_badge_lift.clear()
	_anim_tick = 0
	_destroy_fork_node()
	_clear_bounty_badge()
	_reset_sparkles()
	for i: int in _float_life.size():
		if _float_life[i] > 0:
			_retire_float(i)
	_latest_ally_strip = -1
	_latest_enemy_strip = -1
	_feedback_strip = -1


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_ensure_float_pool()
	_ensure_sparkle_pool()
	var s: BattleState = _world.state
	# Cosmetic easing runs on simulation ticks (1 tick = 1/60 s) so the view
	# stays reproducible and deterministic in headless tests. A restart that
	# resets the tick re-anchors without easing a negative delta.
	var tick_delta: int = 0
	if s.tick >= _anim_tick:
		tick_delta = s.tick - _anim_tick
	_anim_tick = s.tick
	_refresh_latest_from_state(s)
	# Age old effects first, so a new event gets a full lifetime and starts at
	# its panel rather than one frame late.
	_age_effects()
	_apply_events(events)
	_sync_strips(s)
	_sync_fork(s)
	_sync_badges(s, tick_delta)
	_sync_bounty(s)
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


static func _panel_key(strip_id: int, panel_index: int) -> String:
	return "%d:%d" % [strip_id, panel_index]


## Inner boundaries move with the slide; the two outside edges stay on the track.
static func _visible_span(strip: GateStrip, panel_index: int, tick: int) -> Vector2i:
	var p: GatePanel = strip.panels[panel_index]
	var offset: int = strip.offset_at(tick)
	var left: int = p.x0 + (offset if panel_index > 0 else 0)
	var right: int = p.x1 + (offset if panel_index < strip.panels.size() - 1 else 0)
	return Vector2i(left, right)


static func _panel_center_x_at(strip: GateStrip, panel_index: int, tick: int) -> float:
	var span: Vector2i = _visible_span(strip, panel_index, tick)
	return (float(span.x + span.y) * 0.5 - 5000.0) / 1000.0


static func _base_panel_width(p: GatePanel) -> float:
	return maxf(0.01, float(p.x1 - p.x0 - 2 * PANEL_GAP) / 1000.0)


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
		var event_type: String = String(ev.get("type", ""))
		if event_type == "gate_claim":
			_apply_gate_claim(ev)
			continue
		if event_type == "route":
			# ADR-0022: the fork is gone from the state; keep its node for the
			# flash of the picked sign and the fade of the others.
			_fork_chosen = int(ev.get("index", -1))
			_fork_chosen_route = int(ev.get("route", -1))
			_fork_flash = FORK_FLASH_FRAMES
			continue
		if event_type != "gate":
			continue
		var strip_id: int = int(ev.get("strip", -1))
		var team: int = int(ev.get("team", BattleRules.ALLY))
		var panel_index: int = int(ev.get("panel", 0))
		if bool(ev.get("shattered", false)):
			_shattered[_panel_key(strip_id, panel_index)] = true
			_spawn_claim_burst(strip_id, panel_index, BattleRules.ENEMY)
			if _is_feedback_strip(strip_id) and _event_is_current(ev):
				_flash[strip_id] = FLASH_FRAMES
				_pop[strip_id] = POP_FRAMES
			continue
		# Sparkles belong to every valid crossing, not just the single strip
		# selected for floating-text feedback.
		_spawn_gate_sparkles(ev)
		if team == BattleRules.ALLY:
			_note_ally_strip(strip_id)
		elif team == BattleRules.ENEMY and _enemy_gate_visible(ev):
			_note_enemy_strip(strip_id)
		if not _is_feedback_strip(strip_id) or not _event_is_current(ev):
			continue
		_flash[strip_id] = FLASH_FRAMES
		_pop[strip_id] = POP_FRAMES
		_spawn_gate_float(ev)


func _apply_gate_claim(ev: Dictionary) -> void:
	var strip_id: int = int(ev.get("strip", -1))
	var panel_index: int = int(ev.get("panel", 0))
	var team: int = int(ev.get("team", BattleRules.ALLY))
	var key: String = _panel_key(strip_id, panel_index)
	_claim_teams[key] = team
	if team == BattleRules.ENEMY:
		_shattered[key] = true
	else:
		_shattered.erase(key)
	var strip: GateStrip = _find_strip(strip_id)
	if strip == null or panel_index < 0 or panel_index >= strip.panels.size():
		return
	_spawn_claim_burst(strip_id, panel_index, team)
	_flash[strip_id] = FLASH_FRAMES
	_pop[strip_id] = POP_FRAMES


func _age_effects() -> void:
	_age_sparkles()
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
	for key: Variant in _flip_snap.keys():
		var frames: int = int(_flip_snap[key]) - 1
		if frames <= 0:
			_flip_snap.erase(key)
		else:
			_flip_snap[key] = frames
	var float_delta: float = _frame_delta() * 60.0
	for i: int in _float_life.size():
		if _float_life[i] <= 0.0:
			continue
		_float_life[i] -= float_delta
		if _float_life[i] <= 0:
			_retire_float(i)
			continue
		var strip: GateStrip = _find_strip(_float_strips[i])
		if strip == null or not _is_feedback_strip(_float_strips[i]):
			_retire_float(i)
			continue
		var label: Label3D = _floats[i]
		if _float_teams[i] == BattleRules.ENEMY:
			var group: EnemyGroup = _world.state.find_group(_float_groups[i])
			if group == null or group.z > ENEMY_BADGE_MAX_Z:
				_retire_float(i)
				continue
		_float_rise[i] += GATE_FLOAT_RISE * float_delta
		var alpha: float = minf(1.0, float(_float_life[i]) / float(GATE_FLOAT_FADE_FRAMES))
		alpha *= _label_alpha_for_z(strip.z)
		label.modulate = Color(_float_colors[i], alpha)
		label.outline_modulate = Color(_float_colors[i].darkened(0.65), alpha)


func _frame_delta() -> float:
	# Cosmetic feedback lasts 0.8 seconds even on a slow rendered frame.
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0


func _refresh_latest_from_state(s: BattleState) -> void:
	var latest: int = -1
	for strip: GateStrip in s.strips:
		if strip.ally_crossed:
			latest = maxi(latest, strip.id)
	if latest > _latest_ally_strip:
		_latest_ally_strip = latest
		_set_feedback_strip(latest)


func _set_feedback_strip(strip_id: int) -> void:
	if strip_id == _feedback_strip:
		return
	_feedback_strip = strip_id
	_retire_floats_not_on_strip(strip_id)


func _note_ally_strip(strip_id: int) -> void:
	# Allies meet strips in increasing id order.
	if strip_id < 0 or strip_id < _latest_ally_strip:
		return
	if strip_id > _latest_ally_strip:
		_latest_ally_strip = strip_id
	_set_feedback_strip(strip_id)


func _note_enemy_strip(strip_id: int) -> void:
	# Enemies meet strips in decreasing id order, so a lower id is newer.
	if strip_id < 0:
		return
	if _latest_enemy_strip >= 0 and strip_id > _latest_enemy_strip:
		return
	_latest_enemy_strip = strip_id
	_set_feedback_strip(strip_id)


func _is_feedback_strip(strip_id: int) -> bool:
	return strip_id == _feedback_strip


func _event_is_current(ev: Dictionary) -> bool:
	var strip_id: int = int(ev.get("strip", -1))
	var team: int = int(ev.get("team", BattleRules.ALLY))
	if team == BattleRules.ALLY:
		return strip_id == _latest_ally_strip
	if team == BattleRules.ENEMY:
		return strip_id == _latest_enemy_strip and _enemy_gate_visible(ev)
	return false


func _find_strip(strip_id: int) -> GateStrip:
	for strip: GateStrip in _world.state.strips:
		if strip.id == strip_id:
			return strip
	return null


func _retire_floats_not_on_strip(strip_id: int) -> void:
	for i: int in _float_life.size():
		if _float_life[i] > 0 and _float_strips[i] != strip_id:
			_retire_float(i)


static func _passed_fade_t(strip_z: int) -> float:
	if strip_z >= 0:
		return 0.0
	return clampf(float(-strip_z) / float(-PASSED_FADE_Z), 0.0, 1.0)


static func _panel_height_for_z(strip_z: int) -> float:
	if strip_z >= 0:
		return PANEL_HEIGHT
	var t: float = clampf(float(-strip_z) / float(-PASSED_HEIGHT_Z), 0.0, 1.0)
	# Ease out cubically: the panel tucks into the road promptly instead of
	# lingering as a full-height wall while it fades.
	var e: float = 1.0 - pow(1.0 - t, 3.0)
	return lerpf(PANEL_HEIGHT, PASSED_PANEL_HEIGHT, e)


static func _panel_alpha_for_z(strip_z: int) -> float:
	return lerpf(NORMAL_PANEL_ALPHA, PASSED_PANEL_ALPHA, _passed_fade_t(strip_z))


static func _label_alpha_for_z(strip_z: int) -> float:
	return lerpf(1.0, PASSED_PANEL_ALPHA, _passed_fade_t(strip_z))


func _apply_effects() -> void:
	for id: int in _strips:
		var flashing: bool = _flash.has(id) and _is_feedback_strip(id)
		var mats: Array = _panel_mats[id]
		var pulse: float = 0.0
		if flashing:
			pulse = float(int(_flash[id])) / float(FLASH_FRAMES)
		for mat: Material in mats:
			if mat is ShaderMaterial:
				var shader_mat: ShaderMaterial = mat as ShaderMaterial
				shader_mat.set_shader_parameter("hit_pulse", pulse)
			elif mat is StandardMaterial3D:
				var frame_mat: StandardMaterial3D = mat as StandardMaterial3D
				frame_mat.emission_enabled = flashing
				if flashing:
					frame_mat.emission = Color.WHITE
					frame_mat.emission_energy_multiplier = 2.0
		var pop_frames: int = int(_pop.get(id, 0))
		var pop_scale: float = 1.0
		if pop_frames > 0 and _is_feedback_strip(id):
			# Include the event frame as t=1/POP_FRAMES, so the crossing is
			# immediately visible and the elastic curve returns to one at t=1.
			var t: float = clampf(float(POP_FRAMES - pop_frames + 1) / float(POP_FRAMES), 0.0, 1.0)
			pop_scale = 1.0 + sin(t * PI) * 0.22
		var panels: Array = _panel_nodes[id]
		for panel_index: int in panels.size():
			var panel: MeshInstance3D = panels[panel_index]
			var snap_scale: float = _flip_snap_scale(id, panel_index)
			var slide_scale: float = float(panel.get_meta("slide_scale_x", 1.0))
			var height_scale: float = float(panel.get_meta("height_scale", 1.0))
			panel.scale = Vector3(slide_scale * pop_scale * snap_scale,
					height_scale * pop_scale * snap_scale, pop_scale * snap_scale)
		var labels: Array = _strip_labels[id]
		var strip: GateStrip = _find_strip(id)
		var label_scale: float = 1.0
		if strip != null:
			label_scale = maxf(0.12, _panel_height_for_z(strip.z) / PANEL_HEIGHT)
		for label_index: int in labels.size():
			var label: Label3D = labels[label_index]
			var snap_scale: float = _flip_snap_scale(id, label_index)
			label.scale = Vector3.ONE * pop_scale * label_scale \
					* float(label.get_meta("shimmer_scale", 1.0)) * snap_scale
		var glyphs: Array = _strip_glyphs[id]
		for glyph_index: int in glyphs.size():
			var glyph: Sprite3D = glyphs[glyph_index]
			var snap_scale: float = _flip_snap_scale(id, glyph_index)
			glyph.scale = Vector3.ONE * pop_scale * label_scale \
					* float(glyph.get_meta("base_scale", 1.0)) * snap_scale
		var op_prefix: String = "%d:" % id
		for key: Variant in _strip_op_labels.keys():
			if not String(key).begins_with(op_prefix):
				continue
			var op_label: Label3D = _strip_op_labels[key] as Label3D
			var panel_index: int = int(String(key).get_slice(":", 1))
			var snap_scale: float = _flip_snap_scale(id, panel_index)
			op_label.scale = Vector3.ONE * pop_scale * label_scale \
					* float(op_label.get_meta("shimmer_scale", 1.0)) * snap_scale
		for key: Variant in _strip_flip_labels.keys():
			if not String(key).begins_with(op_prefix):
				continue
			var next_label: Label3D = _strip_flip_labels[key] as Label3D
			var panel_index: int = int(String(key).get_slice(":", 1))
			var snap_scale: float = _flip_snap_scale(id, panel_index)
			next_label.scale = Vector3.ONE * pop_scale * label_scale * snap_scale
	for i: int in _float_life.size():
		if _float_life[i] > 0:
			_update_float_visual(i)
	_write_sparkles()


func _flip_snap_scale(strip_id: int, panel_index: int) -> float:
	var remaining: int = int(_flip_snap.get(_panel_key(strip_id, panel_index), 0))
	if remaining <= 0:
		return 1.0
	var t: float = clampf(float(FLIP_SNAP_FRAMES - remaining + 1) /
			float(FLIP_SNAP_FRAMES), 0.0, 1.0)
	return 1.0 + sin(t * PI) * FLIP_SNAP_SCALE


func _sync_strips(s: BattleState) -> void:
	_live.clear()
	for strip: GateStrip in s.strips:
		_live[strip.id] = true
		var node: Node3D = _strips.get(strip.id)
		if node == null:
			node = _make_strip(strip)
			_strips[strip.id] = node
		node.position.z = -float(strip.z) / 1000.0
		_update_strip_visual(strip)
	_expired_ids.clear()
	for id: int in _strips:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		for i: int in _float_life.size():
			if _float_life[i] > 0 and _float_strips[i] == id:
				_retire_float(i)
		_remove_node(_strips[id])
		_strips.erase(id)
		_flash.erase(id)
		_pop.erase(id)
		_panel_mats.erase(id)
		_panel_nodes.erase(id)
		_strip_labels.erase(id)
		_strip_glyphs.erase(id)
		_erase_strip_panel_state(id)
		_retire_sparkles_for_strip(id)


func _erase_strip_panel_state(strip_id: int) -> void:
	var prefix: String = "%d:" % strip_id
	for key: Variant in _flip_signatures.keys():
		if String(key).begins_with(prefix):
			_flip_signatures.erase(key)
	for key: Variant in _flip_snap.keys():
		if String(key).begins_with(prefix):
			_flip_snap.erase(key)
	for key: Variant in _shattered.keys():
		if String(key).begins_with(prefix):
			_shattered.erase(key)
	for key: Variant in _claim_teams.keys():
		if String(key).begins_with(prefix):
			_claim_teams.erase(key)
	for key: Variant in _strip_op_labels.keys():
		if String(key).begins_with(prefix):
			_strip_op_labels.erase(key)
	for key: Variant in _strip_flip_labels.keys():
		if String(key).begins_with(prefix):
			_strip_flip_labels.erase(key)


func _update_strip_visual(strip: GateStrip) -> void:
	var height: float = _panel_height_for_z(strip.z)
	var panel_alpha: float = _panel_alpha_for_z(strip.z)
	var label_alpha: float = _label_alpha_for_z(strip.z)
	if _latest_ally_strip >= 0 and strip.id < _latest_ally_strip:
		label_alpha = 0.0
	var tick: int = _world.state.tick
	var panels: Array = _panel_nodes[strip.id]
	var labels: Array = _strip_labels[strip.id]
	var glyphs: Array = _strip_glyphs[strip.id]
	for i: int in panels.size():
		var p: GatePanel = strip.panels[i]
		var active: Array = strip.active_op(i, BattleRules.ALLY, tick)
		var active_op: String = String(active[0])
		var active_n: int = int(active[1])
		var key: String = _panel_key(strip.id, i)
		var flip_tick: int = tick
		if strip.ally_cross_tick >= 0:
			flip_tick = strip.ally_cross_tick
		var flip_age: int = maxi(0, flip_tick - strip.spawn_tick)
		var next_op: String = p.alt_op
		var next_n: int = p.alt_n
		if p.flip_period > 0 and ((flip_age + p.flip_offset) / p.flip_period) % 2 == 1:
			next_op = p.op
			next_n = p.n
		var signature: String = "%s:%d" % [active_op, active_n]
		if p.flip_period > 0 and _flip_signatures.has(key) \
				and String(_flip_signatures[key]) != signature:
			_flip_snap[key] = FLIP_SNAP_FRAMES
		if p.flip_period > 0:
			_flip_signatures[key] = signature
		var claimed_team: int = p.claimed_team
		if _claim_teams.has(key):
			claimed_team = int(_claim_teams[key])
		var shattered: bool = p.golden and (claimed_team == BattleRules.ENEMY or _shattered.has(key))
		if not p.golden:
			_shattered.erase(key)
		var span: Vector2i = _visible_span(strip, i, tick)
		var visible_width: float = maxf(0.01, float(span.y - span.x - 2 * PANEL_GAP) / 1000.0)
		var base_width: float = _base_panel_width(p)
		var slide_scale: float = visible_width / base_width
		var base_color: Color = OP_COLORS.get(active_op, Color("#9e9e9e"))
		if p.golden and not shattered:
			base_color = GOLD_COLOR
		elif shattered:
			base_color = SHATTER_COLOR
		var panel: MeshInstance3D = panels[i]
		# BoxMesh dimensions are fixed at creation. Both slide width and the
		# passed-strip height ease are transforms, never per-frame mesh edits.
		var base_height: float = float(panel.get_meta("base_height", PANEL_HEIGHT))
		var height_scale: float = height / base_height
		panel.position = Vector3(_panel_center_x_at(strip, i, tick), height * 0.5, 0.0)
		panel.set_meta("height_scale", height_scale)
		panel.set_meta("slide_scale_x", slide_scale)
		panel.set_meta("base_width", base_width)
		panel.set_meta("shattered", shattered)
		var material: ShaderMaterial = panel.material_override as ShaderMaterial
		if material != null:
			material.set_shader_parameter("panel_color", Color(base_color, 1.0))
			material.set_shader_parameter("alpha", panel_alpha)
			material.set_shader_parameter("direction", -1.0 if active_op == "sub" or active_op == "div" else 1.0)
			material.set_shader_parameter("is_mul", 1.0 if active_op == "mul" and not shattered else 0.0)
			material.set_shader_parameter("golden", 1.0 if p.golden and not shattered else 0.0)
			material.set_shader_parameter("shattered", 1.0 if shattered else 0.0)
		var frame: MeshInstance3D = panel.get_node_or_null("TopFrame") as MeshInstance3D
		if frame != null:
			var desired_frame_height: float = 0.04 if strip.z < 0 else 0.16
			var frame_global_y: float = 0.03 if strip.z < 0 else height - 0.08
			var frame_base_height: float = float(frame.get_meta("base_height", desired_frame_height))
			frame.position.y = (frame_global_y - height * 0.5) / height_scale
			frame.scale = Vector3(1.0, desired_frame_height /
					(frame_base_height * height_scale), 1.0)
			var frame_material: StandardMaterial3D = frame.material_override as StandardMaterial3D
			if shattered:
				frame_material.albedo_color = Color(SHATTER_COLOR.darkened(0.35), panel_alpha)
				frame_material.metallic = 0.0
			elif p.golden:
				frame_material.albedo_color = Color(GOLD_COLOR.lightened(0.25), panel_alpha)
				frame_material.metallic = 0.85
			else:
				frame_material.albedo_color = Color(base_color.lightened(0.35),
						panel_alpha if strip.z < 0 else 1.0)
				frame_material.metallic = 0.0
		if i < labels.size():
			var label: Label3D = labels[i]
			var op_label_text: String = op_text(active_op, active_n)
			var show_star: bool = p.golden and claimed_team == -1 and not shattered
			var living_text: String = ("★ " if show_star else "") + op_label_text
			if shattered:
				living_text = "✕"
			# The embedded font has no star/cross glyphs. Keep the semantic text
			# in metadata and draw those two glyphs procedurally below.
			label.text = living_text
			label.set_meta("living_text", living_text)
			label.set_meta("golden", p.golden)
			label.set_meta("shattered", shattered)
			label.set_meta("claimed_team", claimed_team)
			var font_scale: float = clampf(float(span.y - span.x) / float(p.x1 - p.x0),
					MIN_LABEL_FONT_SCALE, 1.0)
			var font_size: int = int(float(GATE_FONT_SIZE) * font_scale)
			if shattered:
				font_size = int(float(GATE_FONT_SIZE) * 1.25 * font_scale)
			label.font_size = maxi(1, font_size)
			var center_x: float = _panel_center_x_at(strip, i, tick)
			var unit: float = float(font_size) * GATE_PIXEL_SIZE
			var op_width: float = float(op_label_text.length()) * unit * 0.60
			var glyph_width: float = unit * 0.75
			var glyph_gap: float = unit * 0.12
			var label_x: float = center_x + ((glyph_width + glyph_gap) * 0.5 if show_star else 0.0)
			label.position = Vector3(label_x, height * 0.52, PANEL_DEPTH)
			var shimmer: float = 0.0
			if active_op == "mul" and not shattered and p.flip_period <= 0:
				shimmer = 0.5 + 0.5 * sin(TAU * float(_anim_tick) / _mul_shimmer_period_ticks(p))
				label.modulate = Color(Color.WHITE.lerp(MUL_SHIMMER_COLOR, shimmer), label_alpha)
			elif shattered:
				label.modulate = Color(Color("#e5e7eb"), label_alpha)
			elif p.flip_period > 0:
				label.modulate = Color(Color.WHITE, label_alpha)
			elif p.golden:
				label.modulate = Color(base_color.lightened(0.25), label_alpha)
			else:
				label.modulate = Color(Color.WHITE, label_alpha)
			label.set_meta("shimmer_scale", lerpf(1.0, MUL_SHIMMER_SCALE, shimmer))
			label.outline_modulate = Color(Color("#101522"), label_alpha)
			label.visible = label_alpha > 0.01
			var next_label: Label3D = _strip_flip_labels.get(key) as Label3D
			if next_label != null:
				next_label.visible = label.visible and not shattered
				if next_label.visible:
					next_label.text = "next " + op_text(next_op, next_n)
					next_label.font_size = maxi(1, int(float(font_size) * FLIP_NEXT_FONT_SCALE))
					next_label.position = Vector3(center_x, height * 0.24, PANEL_DEPTH * 1.1)
					next_label.modulate = Color(Color.WHITE, label_alpha)
					next_label.outline_modulate = Color(Color("#101522"), label_alpha)
			var op_label: Label3D = _strip_op_labels.get(key) as Label3D
			if op_label != null:
				op_label.visible = label_alpha > 0.01 and show_star
				if op_label.visible:
					op_label.text = op_label_text
					op_label.font_size = label.font_size
					op_label.position = label.position
					op_label.modulate = label.modulate
					op_label.outline_modulate = label.outline_modulate
					op_label.set_meta("shimmer_scale", label.get_meta("shimmer_scale", 1.0))
			if show_star or shattered:
				# Label3D does not honour GeometryInstance3D.transparency as a
				# reliable text hide on all renderers. Alpha-hide only the
				# semantic copy; the operation/cross sibling remains visible.
				var semantic_modulate: Color = label.modulate
				semantic_modulate.a = 0.0
				label.modulate = semantic_modulate
				var semantic_outline: Color = label.outline_modulate
				semantic_outline.a = 0.0
				label.outline_modulate = semantic_outline
			if i < glyphs.size():
				var glyph: Sprite3D = glyphs[i]
				glyph.texture = _gate_glyph_texture("cross" if shattered else "star")
				glyph.pixel_size = unit / 64.0
				glyph.visible = label_alpha > 0.01 and (show_star or shattered)
				glyph.modulate = Color(GOLD_COLOR if show_star else Color("#e5e7eb"), label_alpha)
				glyph.position = Vector3(center_x - ((op_width + glyph_gap) * 0.5 if show_star else 0.0),
						height * 0.52, PANEL_DEPTH * 1.2)
				glyph.set_meta("base_scale", 1.0)
		var timer: MeshInstance3D = panel.get_node_or_null("FlipTimer") as MeshInstance3D
		if timer != null:
			timer.visible = p.flip_period > 0 and strip.z >= 0 and not shattered
			if timer.visible:
				var phase_age: int = flip_age + p.flip_offset
				var remaining: int = p.flip_period - phase_age % p.flip_period
				var fraction: float = clampf(float(remaining) / float(p.flip_period), 0.0, 1.0)
				timer.scale = Vector3(base_width * fraction, 1.0 / height_scale, 1.0)
				timer.position = Vector3(-base_width * (1.0 - fraction) * 0.5,
						(height * 0.5 - 0.14) / height_scale, PANEL_DEPTH * 0.65)
				var timer_material: StandardMaterial3D = timer.material_override as StandardMaterial3D
				if timer_material != null:
					var timer_color: Color = _flip_timer_color(next_op)
					timer_material.albedo_color = Color(timer_color, 1.0)
					timer_material.emission = timer_color


static func _flip_timer_color(op: String) -> Color:
	if op == "sub" or op == "div":
		return Color("#ff3b3b")
	if op == "mul":
		return Color("#3b82f6")
	return GOLD_COLOR


static func _mul_shimmer_period_ticks(p: GatePanel) -> float:
	return MUL_SHIMMER_BASE_TICKS / maxf(1.0, float(p.n - 1))


func _update_float_visual(slot: int) -> void:
	var strip: GateStrip = _find_strip(_float_strips[slot])
	if strip == null:
		return
	var panel_index: int = _float_panels[slot]
	if panel_index < 0 or panel_index >= strip.panels.size():
		return
	var label: Label3D = _floats[slot]
	var alpha: float = minf(1.0, float(_float_life[slot]) / float(GATE_FLOAT_FADE_FRAMES))
	alpha *= _label_alpha_for_z(strip.z)
	label.modulate = Color(_float_colors[slot], alpha)
	label.outline_modulate = Color(_float_colors[slot].darkened(0.65), alpha)
	var height: float = _panel_height_for_z(strip.z)
	label.scale = Vector3.ONE * maxf(0.18, height / PANEL_HEIGHT)
	label.position = Vector3(_panel_center_x_at(strip, panel_index, _world.state.tick),
			height + GATE_FLOAT_TOP_OFFSET + _float_rise[slot],
			-float(strip.z) / 1000.0 + PANEL_DEPTH * 0.5)


static func _depth_occluder_material() -> ShaderMaterial:
	if _depth_occluder_material_cache != null:
		return _depth_occluder_material_cache
	# The visible hologram intentionally uses depth_draw_never. A transparent,
	# invisible companion writes the same silhouette so depth-tested pickup
	# labels behind a nearer gate cannot be drawn through it.
	var shader: Shader = Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled;
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
"""
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -10
	_depth_occluder_material_cache = material
	return material


func _make_strip(strip: GateStrip) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Strip_%d" % strip.id
	var mats: Array[Material] = []
	var panels: Array[MeshInstance3D] = []
	var strip_labels: Array[Label3D] = []
	var strip_glyphs: Array[Sprite3D] = []
	for i: int in strip.panels.size():
		var p: GatePanel = strip.panels[i]
		var width: float = _base_panel_width(p)
		var base_height: float = _panel_height_for_z(strip.z)
		var base_color: Color = GOLD_COLOR if p.golden else OP_COLORS.get(p.op, Color("#9e9e9e"))
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3(width, base_height, PANEL_DEPTH)
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load("res://view3d/gate_panel.gdshader") as Shader
		mat.set_shader_parameter("panel_color", Color(base_color, 1.0))
		mat.set_shader_parameter("alpha", NORMAL_PANEL_ALPHA)
		mat.set_shader_parameter("direction", -1.0 if p.op == "sub" or p.op == "div" else 1.0)
		mat.set_shader_parameter("is_mul", 1.0 if p.op == "mul" else 0.0)
		mat.set_shader_parameter("golden", 1.0 if p.golden else 0.0)
		mat.set_shader_parameter("shattered", 0.0)
		mat.set_shader_parameter("hit_pulse", 0.0)
		var panel: MeshInstance3D = MeshInstance3D.new()
		panel.name = "Panel%d" % i
		panel.mesh = mesh
		panel.material_override = mat
		panel.set_meta("base_height", base_height)
		panel.position = Vector3(_panel_center_x(p), base_height * 0.5, 0.0)
		node.add_child(panel)
		var occluder: MeshInstance3D = MeshInstance3D.new()
		occluder.name = "DepthOccluder"
		occluder.mesh = mesh
		occluder.material_override = _depth_occluder_material()
		# Stay a hair behind the visible front face so the translucent panel
		# still passes the depth test while the occluder protects its rear.
		occluder.position.z = -0.01
		panel.add_child(occluder)
		mats.append(mat)
		panels.append(panel)
		var frame_mesh: BoxMesh = BoxMesh.new()
		var frame_height: float = 0.16 if strip.z >= 0 else 0.04
		frame_mesh.size = Vector3(width, frame_height, PANEL_DEPTH * 1.4)
		var frame_mat: StandardMaterial3D = StandardMaterial3D.new()
		frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		frame_mat.disable_fog = true
		frame_mat.albedo_color = base_color.lightened(0.35)
		frame_mat.metallic = 0.85 if p.golden else 0.0
		var frame: MeshInstance3D = MeshInstance3D.new()
		frame.name = "TopFrame"
		frame.mesh = frame_mesh
		frame.material_override = frame_mat
		frame.set_meta("base_height", frame_height)
		var initial_frame_y: float = 0.03 - base_height * 0.5 if strip.z < 0 \
				else base_height * 0.5 - 0.08
		frame.position = Vector3(0.0, initial_frame_y, 0.0)
		panel.add_child(frame)
		mats.append(frame_mat)
		if p.flip_period > 0:
			var timer_mesh: BoxMesh = BoxMesh.new()
			timer_mesh.size = Vector3(1.0, FLIP_TIMER_THICKNESS, PANEL_DEPTH * 0.45)
			var timer_mat: StandardMaterial3D = StandardMaterial3D.new()
			timer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			timer_mat.albedo_color = _flip_timer_color(p.alt_op)
			timer_mat.emission_enabled = true
			timer_mat.emission = _flip_timer_color(p.alt_op)
			timer_mat.emission_energy_multiplier = 1.5
			timer_mat.render_priority = 7
			var timer: MeshInstance3D = MeshInstance3D.new()
			timer.name = "FlipTimer"
			timer.mesh = timer_mesh
			timer.material_override = timer_mat
			timer.visible = false
			panel.add_child(timer)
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
		# Keep gate operations legible over pickup overlay labels; badges and
		# floating feedback still render above this layer.
		label.render_priority = 6
		label.outline_render_priority = 5
		label.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.52, PANEL_DEPTH)
		node.add_child(label)
		strip_labels.append(label)
		if p.flip_period > 0:
			var next_label: Label3D = Label3D.new()
			next_label.name = "FlipNext%d" % i
			next_label.text = "next " + op_text(p.alt_op, p.alt_n)
			next_label.font_size = int(float(GATE_FONT_SIZE) * FLIP_NEXT_FONT_SCALE)
			next_label.pixel_size = GATE_PIXEL_SIZE
			next_label.outline_size = 12
			next_label.modulate = Color.WHITE
			next_label.outline_modulate = Color("#101522")
			next_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			next_label.rotation_degrees = Vector3(-17.0, 0.0, 0.0)
			next_label.no_depth_test = false
			next_label.render_priority = 6
			next_label.outline_render_priority = 5
			next_label.position = Vector3(_panel_center_x(p), PANEL_HEIGHT * 0.24, PANEL_DEPTH * 1.1)
			next_label.visible = false
			node.add_child(next_label)
			_strip_flip_labels[_panel_key(strip.id, i)] = next_label
		if p.golden:
			# The semantic label keeps the Unicode star/cross for tests and
			# accessibility; this sibling draws the operation without a missing
			# glyph while the procedural star/cross is visible.
			var op_label: Label3D = label.duplicate() as Label3D
			op_label.name = "GateOpLabel%d" % i
			op_label.text = op_text(p.op, p.n)
			op_label.visible = false
			op_label.transparency = 0.0
			node.add_child(op_label)
			_strip_op_labels[_panel_key(strip.id, i)] = op_label
		var glyph: Sprite3D = Sprite3D.new()
		glyph.name = "LivingGlyph%d" % i
		glyph.texture = _gate_glyph_texture("star")
		glyph.pixel_size = GATE_PIXEL_SIZE
		glyph.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		glyph.rotation_degrees = Vector3(-17.0, 0.0, 0.0)
		glyph.no_depth_test = false
		glyph.render_priority = 7
		glyph.visible = false
		node.add_child(glyph)
		strip_glyphs.append(glyph)
	_panel_mats[strip.id] = mats
	_panel_nodes[strip.id] = panels
	_strip_labels[strip.id] = strip_labels
	_strip_glyphs[strip.id] = strip_glyphs
	add_child(node)
	return node

func _sync_badges(s: BattleState, tick_delta: int) -> void:
	if s.allies.is_empty():
		if _ally_badge != null:
			_remove_node(_ally_badge)
			_ally_badge = null
	else:
		if _ally_badge == null:
			_ally_badge = _make_badge("AllyBadge", ALLY_COLOR, BADGE_PIXEL_SIZE)
		var ally_text: String = str(s.allies.size())
		if _ally_badge.text != ally_text:
			_ally_badge.text = ally_text
			_layout_badge(_ally_badge)
		_ally_badge.position = _clamp_badge_to_view(_ally_badge_position(s.allies))
		_fit_badge_to_camera(_ally_badge)
	_live.clear()
	for g: EnemyGroup in s.groups:
		if g.z > ENEMY_BADGE_MAX_Z or g.soldiers.is_empty():
			continue
		_live[g.id] = true
		var badge: Label3D = _group_badges.get(g.id)
		if badge == null:
			badge = _make_badge("GroupBadge_%d" % g.id, ENEMY_COLOR, ENEMY_BADGE_PIXEL_SIZE)
			_group_badges[g.id] = badge
		var group_text: String = str(g.soldiers.size())
		if badge.text != group_text:
			badge.text = group_text
			_layout_badge(badge)
		# Groups walking through a gate strip lift their badge above the panel
		# numbers, easing over ENEMY_BADGE_LIFT_TICKS so it never pops.
		var near_strip: bool = _group_near_strip(g, s.strips)
		var target_lift: float = 1.0 if near_strip else 0.0
		var lift: float = float(_badge_lift.get(g.id, 0.0))
		var lift_step: float = float(tick_delta) / float(ENEMY_BADGE_LIFT_TICKS)
		if lift < target_lift:
			lift = minf(lift + lift_step, target_lift)
		elif lift > target_lift:
			lift = maxf(lift - lift_step, target_lift)
		_badge_lift[g.id] = lift
		badge.position = _enemy_badge_position(g, near_strip, lift)
		# While lifted, fade the backing so the gate panel number wins the tie.
		var backing: Sprite3D = badge.get_node_or_null("BadgeBacking") as Sprite3D
		if backing != null:
			backing.modulate.a = lerpf(BADGE_BACKING_ALPHA, ENEMY_BADGE_LIFTED_BACKING_ALPHA, lift)
		_fit_badge_to_camera(badge)
	_expired_ids.clear()
	for id: int in _group_badges:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		_remove_node(_group_badges[id])
		_group_badges.erase(id)
		_badge_lift.erase(id)


func _make_badge(badge_name: String, color: Color, pixel_size: float = BADGE_PIXEL_SIZE) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = badge_name
	label.text = "0"
	label.font_size = BADGE_FONT_SIZE
	label.pixel_size = pixel_size
	label.fixed_size = true
	label.outline_size = BADGE_OUTLINE_SIZE
	label.modulate = color
	label.outline_modulate = BADGE_OUTLINE_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.no_depth_test = true
	label.render_priority = 50
	label.outline_render_priority = 49
	label.set_meta("badge_color", color)
	var backing: Sprite3D = Sprite3D.new()
	backing.name = "BadgeBacking"
	backing.texture = _badge_texture()
	backing.pixel_size = pixel_size
	backing.fixed_size = true
	backing.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	backing.no_depth_test = true
	backing.render_priority = 48
	backing.modulate = Color(BADGE_BACKING_COLOR, BADGE_BACKING_ALPHA)
	backing.position = Vector3(0.0, 0.0, -0.01)
	label.add_child(backing)
	var glyph: Sprite3D = Sprite3D.new()
	glyph.name = "BadgeGlyph"
	glyph.texture = _stick_icon_texture()
	glyph.fixed_size = true
	glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	glyph.no_depth_test = true
	glyph.render_priority = 51
	glyph.modulate = color
	glyph.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	glyph.position = Vector3.ZERO
	label.add_child(glyph)
	_layout_badge(label)
	add_child(label)
	return label


func _layout_badge(label: Label3D) -> void:
	var glyph: Sprite3D = label.get_node_or_null("BadgeGlyph") as Sprite3D
	var backing: Sprite3D = label.get_node_or_null("BadgeBacking") as Sprite3D
	if glyph == null or backing == null:
		return
	# These are reference-distance metres. fixed_size scales the geometry, while
	# _fit_badge_to_camera scales the glyph's local offset with camera depth.
	# Use the badge's own metrics: enemy badges are compact without changing the
	# ally badge, and the backing must scale with the same units as the text.
	var pixel_size: float = label.pixel_size
	var unit: float = float(label.font_size) * pixel_size
	backing.pixel_size = pixel_size
	# A 32-pixel icon is scaled to the same reference height as the count font.
	glyph.pixel_size = unit / float(BADGE_GLYPH_TEXTURE_SIZE)
	var count_width: float = float(label.text.length()) * unit * 0.56
	var glyph_width: float = unit * 0.62
	var gap: float = unit * 0.12
	var padding: float = unit * 0.18
	var width: float = count_width + glyph_width + gap + 2.0 * padding
	var height: float = unit * 1.35 + float(label.outline_size) * pixel_size
	var texture_extent: float = float(BADGE_BACKING_TEXTURE_SIZE) * pixel_size
	backing.scale = Vector3(width / texture_extent, height / texture_extent, 1.0)
	# Centre the combined stick-figure-and-count content inside the rounded plate.
	var count_center: float = (glyph_width + gap) * 0.5
	var glyph_center: float = -(count_width + gap) * 0.5
	label.offset = Vector2(count_center / pixel_size, 0.0)
	label.set_meta("glyph_reference_x", glyph_center)
	glyph.position.x = glyph_center


func _fit_badge_to_camera(label: Label3D) -> void:
	var glyph: Sprite3D = label.get_node_or_null("BadgeGlyph") as Sprite3D
	if glyph == null:
		return
	var depth: float = 1.0
	var viewport: Viewport = get_viewport()
	if viewport != null:
		var camera: Camera3D = viewport.get_camera_3d()
		if camera != null:
			depth = (label.global_position - camera.global_position).dot(-camera.global_transform.basis.z)
			if depth <= 0.0:
				depth = BADGE_MIN_PROJECT_DEPTH
	var reference_x: float = float(label.get_meta("glyph_reference_x", 0.0))
	glyph.position.x = reference_x * depth


static func _badge_texture() -> ImageTexture:
	if _badge_texture_cache != null:
		return _badge_texture_cache
	var image: Image = Image.create(BADGE_BACKING_TEXTURE_SIZE, BADGE_BACKING_TEXTURE_SIZE,
			false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	var radius: float = float(BADGE_BACKING_RADIUS)
	var extent: float = float(BADGE_BACKING_TEXTURE_SIZE)
	for y: int in BADGE_BACKING_TEXTURE_SIZE:
		for x: int in BADGE_BACKING_TEXTURE_SIZE:
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			var nearest_x: float = clampf(px, radius, extent - radius)
			var nearest_y: float = clampf(py, radius, extent - radius)
			var dx: float = px - nearest_x
			var dy: float = py - nearest_y
			if dx * dx + dy * dy <= radius * radius:
				image.set_pixel(x, y, Color.WHITE)
	_badge_texture_cache = ImageTexture.create_from_image(image)
	return _badge_texture_cache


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


static func clamp_screen_position(screen: Vector2, viewport_size: Vector2) -> Vector2:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return screen
	var margin: float = minf(BADGE_SCREEN_MARGIN, viewport_size.x * 0.25)
	var min_y: float = viewport_size.y * 0.35
	var max_y: float = maxf(min_y, viewport_size.y * BADGE_MAX_SCREEN_Y)
	return Vector2(clampf(screen.x, margin, viewport_size.x - margin),
			clampf(screen.y, min_y, max_y))


func _clamp_badge_to_view(at: Vector3) -> Vector3:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return at
	var camera: Camera3D = viewport.get_camera_3d()
	if camera == null:
		return at
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	var screen: Vector2 = Vector2(viewport_size.x * 0.5, viewport_size.y)
	if not camera.is_position_behind(at):
		screen = camera.unproject_position(at)
	var clamped: Vector2 = clamp_screen_position(screen, viewport_size)
	if clamped.is_equal_approx(screen):
		return at
	var depth: float = (at - camera.global_position).dot(-camera.global_transform.basis.z)
	# A deep rear row can be almost against the chase camera. Re-project at a
	# safe depth as well as clamping the screen point, so the badge stays small.
	return camera.project_position(clamped, maxf(BADGE_MIN_PROJECT_DEPTH, depth))


static func _group_near_strip(g: EnemyGroup, strips: Array) -> bool:
	for strip: GateStrip in strips:
		if absi(strip.z - g.z) <= ENEMY_BADGE_STRIP_Z:
			return true
	return false


## Centroid of a group's front-line soldiers: the lowest-z row (the melee
## line during a clash), within ENEMY_BADGE_FRONT_EPS of the group's minimum
## soldier z. Read-only over columns copied into typed locals.
static func _group_front(g: EnemyGroup) -> Vector2:
	var zs: PackedInt32Array = g.soldiers.z
	var xs: PackedInt32Array = g.soldiers.x
	if zs.is_empty():
		return Vector2(float(g.x), float(g.z))
	var min_z: int = zs[0]
	for i: int in zs.size():
		min_z = mini(min_z, zs[i])
	var total_x: int = 0
	var count: int = 0
	for i: int in zs.size():
		if zs[i] <= min_z + ENEMY_BADGE_FRONT_EPS:
			total_x += xs[i]
			count += 1
	if count == 0:
		return Vector2(float(g.x), float(g.z))
	return Vector2(float(total_x) / float(count), float(min_z))


## The anchor a group badge follows. An engaged group's soldiers cluster at
## the melee line while the group anchor drifts toward squad_x (CLOSE_SPEED),
## so the badge of an engaged group sits above its own front-line soldiers
## instead of the drifting anchor.
static func _group_anchor(g: EnemyGroup) -> Vector2:
	if not g.engaged:
		return Vector2(float(g.x), float(g.z))
	return _group_front(g)


static func _enemy_badge_y(g: EnemyGroup, near_strip: bool,
		lift: float = 0.0) -> float:
	var far_t: float = clampf((float(g.z) - float(ENEMY_BADGE_FAR_Z)) /
			float(ENEMY_BADGE_FAR_FULL_Z - ENEMY_BADGE_FAR_Z), 0.0, 1.0)
	var badge_y: float = lerpf(ENEMY_BADGE_Y, ENEMY_BADGE_FAR_Y, far_t)
	if g.kind == BattleRules.BOSS:
		badge_y += ENEMY_BADGE_BOSS_LIFT
	if near_strip:
		# Clear the gate panel top and its number; never lower a badge that
		# already sits higher (far groups, boss crowns).
		var lifted_y: float = maxf(badge_y, PANEL_HEIGHT + ENEMY_BADGE_LIFT_CLEARANCE)
		badge_y = lerpf(badge_y, lifted_y, lift)
	return badge_y


static func _enemy_badge_position(g: EnemyGroup, near_strip: bool = false,
		lift: float = 0.0) -> Vector3:
	var anchor: Vector2 = _group_anchor(g)
	return Vector3((anchor.x - 5000.0) / 1000.0, _enemy_badge_y(g, near_strip, lift),
			-anchor.y / 1000.0)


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
		var beacon: MeshInstance3D = node.get_node_or_null("Beacon") as MeshInstance3D
		if beacon != null:
			var phase: float = _pickup_bob_phase()
			beacon.position.y = PICKUP_BEACON_Y + sin(phase) * PICKUP_BEACON_BOB
			beacon.rotation = Vector3(0.35, phase * 0.5, PI * 0.25)
	_expired_ids.clear()
	for id: int in _pickups:
		if not _live.has(id):
			_expired_ids.append(id)
	for id: int in _expired_ids:
		_remove_node(_pickups[id])
		_pickups.erase(id)


static func _pickup_center_x(pickup: Pickup) -> float:
	return (float(pickup.x0 + pickup.x1) * 0.5 - 5000.0) / 1000.0


func _pickup_bob_phase(tick: int = -1) -> float:
	var value: int = _world.state.tick if _world != null else 0
	if tick >= 0:
		value = tick
	return float(value) * PICKUP_BEACON_SPEED / 60.0


static func _weapon_color(weapon: int) -> Color:
	match weapon:
		BattleRules.RAPID:
			return Color("#4ade80")
		BattleRules.SPREAD:
			return Color("#60a5fa")
		BattleRules.HEAVY:
			return Color("#fb923c")
		BattleRules.LASER:
			return Color("#22d3ee")
		BattleRules.ROCKET:
			return Color("#f87171")
	return Color("#ffd166")


static func _new_icon_mask(size: int) -> PackedByteArray:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(size * size)
	mask.fill(0)
	return mask


static func _mask_pixel(mask: PackedByteArray, size: int, x: int, y: int) -> void:
	if x < 0 or y < 0 or x >= size or y >= size:
		return
	mask[y * size + x] = 1


static func _mask_disc(mask: PackedByteArray, size: int, center: Vector2, radius: float) -> void:
	var min_x: int = floori(center.x - radius)
	var max_x: int = ceili(center.x + radius)
	var min_y: int = floori(center.y - radius)
	var max_y: int = ceili(center.y + radius)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var dx: float = float(x) + 0.5 - center.x
			var dy: float = float(y) + 0.5 - center.y
			if dx * dx + dy * dy <= radius * radius:
				_mask_pixel(mask, size, x, y)


static func _mask_line(mask: PackedByteArray, size: int, from: Vector2, to: Vector2,
		width: float) -> void:
	var radius: float = width * 0.5
	var min_x: int = floori(minf(from.x, to.x) - radius)
	var max_x: int = ceili(maxf(from.x, to.x) + radius)
	var min_y: int = floori(minf(from.y, to.y) - radius)
	var max_y: int = ceili(maxf(from.y, to.y) + radius)
	var dx: float = to.x - from.x
	var dy: float = to.y - from.y
	var length_squared: float = dx * dx + dy * dy
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			var t: float = 0.0
			if length_squared > 0.0:
				t = clampf(((px - from.x) * dx + (py - from.y) * dy) / length_squared, 0.0, 1.0)
			var closest_x: float = from.x + dx * t
			var closest_y: float = from.y + dy * t
			var distance_x: float = px - closest_x
			var distance_y: float = py - closest_y
			if distance_x * distance_x + distance_y * distance_y <= radius * radius:
				_mask_pixel(mask, size, x, y)


static func _mask_polygon(mask: PackedByteArray, size: int, points: PackedVector2Array) -> void:
	if points.size() < 3:
		return
	for y: int in size:
		for x: int in size:
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			var inside: bool = false
			var previous: int = points.size() - 1
			for i: int in points.size():
				var a: Vector2 = points[i]
				var b: Vector2 = points[previous]
				if (a.y > py) != (b.y > py):
					var crossing_x: float = (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x
					if px < crossing_x:
						inside = not inside
				previous = i
			if inside:
				_mask_pixel(mask, size, x, y)


static func _mask_near(mask: PackedByteArray, size: int, x: int, y: int, radius: int) -> bool:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var nx: int = x + dx
			var ny: int = y + dy
			if nx >= 0 and ny >= 0 and nx < size and ny < size and mask[ny * size + nx] != 0:
				return true
	return false


static func _stick_icon_texture() -> ImageTexture:
	if _stick_icon_texture_cache != null:
		return _stick_icon_texture_cache
	var size: int = BADGE_GLYPH_TEXTURE_SIZE
	var mask: PackedByteArray = _new_icon_mask(size)
	_mask_disc(mask, size, Vector2(16.0, 6.0), 4.2)
	_mask_line(mask, size, Vector2(16.0, 11.0), Vector2(16.0, 20.0), 4.0)
	_mask_line(mask, size, Vector2(16.0, 13.0), Vector2(7.0, 20.0), 3.2)
	_mask_line(mask, size, Vector2(16.0, 13.0), Vector2(25.0, 20.0), 3.2)
	_mask_line(mask, size, Vector2(16.0, 20.0), Vector2(8.0, 29.0), 4.0)
	_mask_line(mask, size, Vector2(16.0, 20.0), Vector2(24.0, 29.0), 4.0)
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y: int in size:
		for x: int in size:
			if mask[y * size + x] != 0:
				image.set_pixel(x, y, Color.WHITE)
	_stick_icon_texture_cache = ImageTexture.create_from_image(image)
	return _stick_icon_texture_cache


static func _mask_arrow(mask: PackedByteArray, size: int, from: Vector2, to: Vector2,
		width: float) -> void:
	_mask_line(mask, size, from, to, width)
	var direction: Vector2 = (to - from).normalized()
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x)
	var base: Vector2 = to - direction * (width * 2.2)
	var left: Vector2 = base + perpendicular * (width * 1.25)
	var right: Vector2 = base - perpendicular * (width * 1.25)
	_mask_polygon(mask, size, PackedVector2Array([to, left, right]))


static func _weapon_icon_mask(weapon: int) -> PackedByteArray:
	var size: int = WEAPON_ICON_TEXTURE_SIZE
	var mask: PackedByteArray = _new_icon_mask(size)
	match weapon:
		BattleRules.RIFLE:
			_mask_polygon(mask, size, PackedVector2Array([
				Vector2(24.0, 4.0), Vector2(18.0, 15.0), Vector2(30.0, 15.0),
			]))
			_mask_line(mask, size, Vector2(24.0, 12.0), Vector2(24.0, 35.0), 8.0)
			_mask_line(mask, size, Vector2(19.0, 37.0), Vector2(29.0, 37.0), 4.0)
		BattleRules.RAPID:
			for i: int in 3:
				var y: float = 16.0 + float(i) * 10.0
				_mask_line(mask, size, Vector2(12.0, y), Vector2(24.0, y - 8.0), 4.0)
				_mask_line(mask, size, Vector2(24.0, y - 8.0), Vector2(36.0, y), 4.0)
		BattleRules.SPREAD:
			_mask_arrow(mask, size, Vector2(24.0, 41.0), Vector2(24.0, 5.0), 5.0)
			_mask_arrow(mask, size, Vector2(24.0, 41.0), Vector2(7.0, 14.0), 5.0)
			_mask_arrow(mask, size, Vector2(24.0, 41.0), Vector2(41.0, 14.0), 5.0)
		BattleRules.HEAVY:
			_mask_polygon(mask, size, PackedVector2Array([
				Vector2(24.0, 3.0), Vector2(29.0, 15.0), Vector2(42.0, 10.0),
				Vector2(35.0, 23.0), Vector2(45.0, 24.0), Vector2(35.0, 27.0),
				Vector2(42.0, 38.0), Vector2(29.0, 33.0), Vector2(24.0, 45.0),
				Vector2(19.0, 33.0), Vector2(6.0, 38.0), Vector2(13.0, 27.0),
				Vector2(3.0, 24.0), Vector2(13.0, 21.0), Vector2(6.0, 10.0),
				Vector2(19.0, 15.0),
			]))
		BattleRules.LASER:
			# A piercing beam: thin bright line through a small emitter.
			_mask_line(mask, size, Vector2(24.0, 6.0), Vector2(24.0, 42.0), 3.0)
			_mask_line(mask, size, Vector2(16.0, 42.0), Vector2(32.0, 42.0), 4.0)
			_mask_polygon(mask, size, PackedVector2Array([
				Vector2(24.0, 2.0), Vector2(29.0, 10.0), Vector2(19.0, 10.0),
			]))
		BattleRules.ROCKET:
			# A rocket: nose, body, two fins and an engine flame.
			_mask_polygon(mask, size, PackedVector2Array([
				Vector2(24.0, 3.0), Vector2(29.0, 13.0), Vector2(29.0, 30.0),
				Vector2(36.0, 40.0), Vector2(28.0, 36.0), Vector2(28.0, 42.0),
				Vector2(20.0, 42.0), Vector2(20.0, 36.0), Vector2(12.0, 40.0),
				Vector2(19.0, 30.0), Vector2(19.0, 13.0),
			]))
	return mask


static func _weapon_icon_texture(weapon: int) -> ImageTexture:
	var index: int = clampi(weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	if _weapon_icon_texture_cache.has(index):
		return _weapon_icon_texture_cache[index] as ImageTexture
	var size: int = WEAPON_ICON_TEXTURE_SIZE
	var mask: PackedByteArray = _weapon_icon_mask(index)
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var interior: Color = _weapon_color(index)
	for y: int in size:
		for x: int in size:
			if mask[y * size + x] != 0:
				image.set_pixel(x, y, interior)
			elif _mask_near(mask, size, x, y, 2):
				image.set_pixel(x, y, BADGE_OUTLINE_COLOR)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_weapon_icon_texture_cache[index] = texture
	return texture


func _make_pickup(pickup: Pickup) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Pickup_%d" % pickup.id
	node.set_meta("weapon", pickup.weapon)
	var weapon: int = clampi(pickup.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	var color: Color = _weapon_color(weapon)
	var width: float = maxf(0.01, float(pickup.x1 - pickup.x0) / 1000.0)
	var pad: MeshInstance3D = MeshInstance3D.new()
	pad.name = "Pad"
	var pad_mesh: BoxMesh = BoxMesh.new()
	pad_mesh.size = Vector3(width, 0.08, PICKUP_DEPTH)
	pad.mesh = pad_mesh
	pad.material_override = _pickup_material(color, 0.78, 3.2)
	node.add_child(pad)
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.name = "GlowPad"
	var glow_mesh: BoxMesh = BoxMesh.new()
	glow_mesh.size = Vector3(width + 0.12, 0.03, PICKUP_DEPTH + 0.12)
	glow.mesh = glow_mesh
	glow.material_override = _pickup_material(color, 0.30, 4.0)
	glow.position.y = -0.02
	node.add_child(glow)
	var beacon: MeshInstance3D = MeshInstance3D.new()
	beacon.name = "Beacon"
	var beacon_mesh: BoxMesh = BoxMesh.new()
	beacon_mesh.size = Vector3(0.34, 0.34, 0.34)
	beacon.mesh = beacon_mesh
	beacon.material_override = _pickup_material(color, 0.95, 4.0)
	beacon.position = Vector3(0.0, PICKUP_BEACON_Y, 0.0)
	beacon.rotation = Vector3(0.35, 0.0, PI * 0.25)
	node.add_child(beacon)
	var icon: Sprite3D = Sprite3D.new()
	icon.name = "WeaponIcon"
	icon.texture = _weapon_icon_texture(weapon)
	# The texture contains the weapon colour and its dark outline, so multiplying
	# it by white preserves both instead of tinting the outline.
	icon.modulate = Color.WHITE
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.no_depth_test = false
	icon.fixed_size = false
	icon.pixel_size = PICKUP_ICON_PIXEL_SIZE
	icon.render_priority = 5
	icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	icon.position = Vector3(0.0, PICKUP_LABEL_Y + PICKUP_ICON_Y_OFFSET, 0.0)
	node.add_child(icon)
	var weapon_name: String = String(BattleRules.WEAPON_NAMES[weapon])
	var name_label: Label3D = _make_pickup_label("WeaponName", weapon_name,
			PICKUP_NAME_FONT_SIZE, PICKUP_NAME_PIXEL_SIZE, Color.WHITE, Vector3(0.0, PICKUP_LABEL_Y, 0.0))
	name_label.set_meta("weapon_name", weapon_name)
	node.add_child(name_label)
	add_child(node)
	return node


static func _pickup_material(color: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog = true
	material.no_depth_test = false
	material.render_priority = 0
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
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
	label.no_depth_test = false
	label.fixed_size = false
	label.render_priority = 5
	label.outline_render_priority = 4
	label.position = at
	return label

static func _gate_glyph_texture(kind: String) -> ImageTexture:
	if _gate_glyph_texture_cache.has(kind):
		return _gate_glyph_texture_cache[kind] as ImageTexture
	var size: int = 64
	var mask: PackedByteArray = _new_icon_mask(size)
	if kind == "star":
		var points: PackedVector2Array = PackedVector2Array()
		for i: int in 10:
			var angle: float = -PI * 0.5 + float(i) * PI / 5.0
			var radius: float = 28.0 if i % 2 == 0 else 12.0
			points.append(Vector2(32.0 + cos(angle) * radius, 32.0 + sin(angle) * radius))
		_mask_polygon(mask, size, points)
	else:
		_mask_line(mask, size, Vector2(13.0, 13.0), Vector2(51.0, 51.0), 10.0)
		_mask_line(mask, size, Vector2(51.0, 13.0), Vector2(13.0, 51.0), 10.0)
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in size:
		for x: int in size:
			if mask[y * size + x] != 0:
				image.set_pixel(x, y, Color.WHITE)
			elif _mask_near(mask, size, x, y, 1):
				image.set_pixel(x, y, Color(BADGE_OUTLINE_COLOR, 1.0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_gate_glyph_texture_cache[kind] = texture
	return texture


static func _sparkle_texture() -> ImageTexture:
	if _sparkle_texture_cache != null:
		return _sparkle_texture_cache
	var image: Image = Image.create(GATE_SPARKLE_TEXTURE_SIZE, GATE_SPARKLE_TEXTURE_SIZE,
			false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	var center: float = (float(GATE_SPARKLE_TEXTURE_SIZE) - 1.0) * 0.5
	for y: int in GATE_SPARKLE_TEXTURE_SIZE:
		for x: int in GATE_SPARKLE_TEXTURE_SIZE:
			var nx: float = (float(x) - center) / center
			var ny: float = (float(y) - center) / center
			var diamond: float = absf(nx) + absf(ny)
			var soft: float = clampf(1.0 - diamond, 0.0, 1.0)
			soft = soft * soft * (3.0 - 2.0 * soft)
			var core: float = clampf(1.0 - diamond * 2.5, 0.0, 1.0)
			core = core * core * (3.0 - 2.0 * core)
			var alpha: float = maxf(core, soft * 0.70)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_sparkle_texture_cache = ImageTexture.create_from_image(image)
	return _sparkle_texture_cache


func _ensure_sparkle_pool() -> void:
	if _sparkle_instance != null and is_instance_valid(_sparkle_instance):
		return
	_sparkle_instance = MultiMeshInstance3D.new()
	_sparkle_instance.name = "GateSparkles"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.albedo_texture = _sparkle_texture()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	material.disable_fog = true
	material.render_priority = 6
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_GATE_BURSTS
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-10.0, -5.0, -100.0), Vector3(20.0, 15.0, 110.0))
	_sparkle_instance.multimesh = mm
	_sparkle_instance.material_override = material
	add_child(_sparkle_instance)
	_sparkle_mm = mm
	_sparkle_buffer.resize(MAX_GATE_BURSTS * SPARKLE_BUFFER_FLOATS)
	_sparkle_origin.resize(MAX_GATE_BURSTS * 3)
	_sparkle_velocity.resize(MAX_GATE_BURSTS * 3)
	_sparkle_age.resize(MAX_GATE_BURSTS)
	_sparkle_life.resize(MAX_GATE_BURSTS)
	_sparkle_size.resize(MAX_GATE_BURSTS)
	_sparkle_strip.resize(MAX_GATE_BURSTS)
	_sparkle_colors.resize(MAX_GATE_BURSTS)
	for i: int in MAX_GATE_BURSTS:
		_sparkle_colors[i] = Color.WHITE
		_sparkle_strip[i] = -1
	mm.buffer = _sparkle_buffer


func _clear_sparkles() -> void:
	if _sparkle_instance != null:
		_remove_node(_sparkle_instance)
	_sparkle_instance = null
	_sparkle_mm = null
	_sparkle_buffer.clear()
	_sparkle_origin.clear()
	_sparkle_velocity.clear()
	_sparkle_age.clear()
	_sparkle_life.clear()
	_sparkle_size.clear()
	_sparkle_strip.clear()
	_sparkle_colors.clear()
	_next_sparkle = 0


func _reset_sparkles() -> void:
	for i: int in _sparkle_life.size():
		_sparkle_life[i] = 0.0
		_sparkle_age[i] = 0.0
		_sparkle_strip[i] = -1
	if _sparkle_mm != null:
		_sparkle_mm.visible_instance_count = 0
	_next_sparkle = 0


func _age_sparkles() -> void:
	for i: int in _sparkle_life.size():
		if _sparkle_life[i] <= 0.0:
			continue
		_sparkle_age[i] += 1.0
		_sparkle_life[i] -= 1.0
		if _sparkle_life[i] <= 0.0:
			_sparkle_life[i] = 0.0
			_sparkle_strip[i] = -1


func _retire_sparkles_for_strip(strip_id: int) -> void:
	for i: int in _sparkle_strip.size():
		if _sparkle_life[i] > 0.0 and _sparkle_strip[i] == strip_id:
			_sparkle_life[i] = 0.0
			_sparkle_strip[i] = -1


func _spawn_claim_burst(strip_id: int, panel_index: int, team: int) -> void:
	if _sparkle_mm == null:
		return
	var strip: GateStrip = _find_strip(strip_id)
	if strip == null or panel_index < 0 or panel_index >= strip.panels.size():
		return
	var count: int = 16 if team == BattleRules.ENEMY else 14
	var base_color: Color = Color("#a7abb8") if team == BattleRules.ENEMY else GOLD_COLOR
	for i: int in count:
		var slot: int = _next_sparkle
		_next_sparkle = (_next_sparkle + 1) % MAX_GATE_BURSTS
		var offset: int = slot * 3
		var angle: float = float((i * 41 + strip_id * 17 + panel_index * 31) % 360) * PI / 180.0
		var spread: float = 0.065
		_sparkle_origin[offset] = _panel_center_x_at(strip, panel_index, _world.state.tick)
		_sparkle_origin[offset + 1] = 1.15
		_sparkle_origin[offset + 2] = -float(strip.z) / 1000.0 + PANEL_DEPTH * 1.3
		_sparkle_velocity[offset] = cos(angle) * spread
		_sparkle_velocity[offset + 1] = 0.09 + float(i % 3) * 0.015
		_sparkle_velocity[offset + 2] = sin(angle) * spread * 0.45
		_sparkle_age[slot] = 0.0
		_sparkle_life[slot] = float(GATE_SPARKLE_FRAMES)
		_sparkle_size[slot] = 0.22 if team == BattleRules.ALLY else 0.18
		_sparkle_strip[slot] = strip_id
		_sparkle_colors[slot] = Color.WHITE if i % 4 == 0 else base_color


func _spawn_gate_sparkles(ev: Dictionary) -> void:
	if _sparkle_mm == null:
		return
	var strip_id: int = int(ev.get("strip", -1))
	var team: int = int(ev.get("team", BattleRules.ALLY))
	if team == BattleRules.ENEMY and not _enemy_gate_visible(ev):
		return
	var strip: GateStrip = _find_strip(strip_id)
	if strip == null:
		return
	var panel_index: int = int(ev.get("panel", 0))
	if panel_index < 0 or panel_index >= strip.panels.size():
		return
	var panel: GatePanel = strip.panels[panel_index]
	var op: String = String(ev.get("op", panel.op))
	var enemy: bool = team == BattleRules.ENEMY
	var bad: bool = op == "sub" or op == "div"
	var count: int = GATE_SPARKLE_ENEMY_COUNT if enemy else (GATE_SPARKLE_BAD_COUNT if bad else GATE_SPARKLE_ALLY_COUNT)
	var base_color: Color = ENEMY_COLOR if enemy else OP_COLORS.get(op, Color.WHITE)
	for i: int in count:
		var slot: int = _next_sparkle
		_next_sparkle = (_next_sparkle + 1) % MAX_GATE_BURSTS
		var offset: int = slot * 3
		var angle: float = float((i * 47 + strip_id * 13 + panel_index * 29) % 360) * PI / 180.0
		var spread: float = 0.035 if enemy else 0.055
		var lift: float = 0.035 if bad else 0.075
		if enemy:
			lift *= 0.65
		_sparkle_origin[offset] = _panel_center_x_at(strip, panel_index, _world.state.tick)
		_sparkle_origin[offset + 1] = 0.55 if bad else 0.85
		# Start just in front of the hologram/depth companion so the burst is
		# visible while it travels upward from the crossing panel.
		_sparkle_origin[offset + 2] = -float(strip.z) / 1000.0 + PANEL_DEPTH * 1.25
		_sparkle_velocity[offset] = cos(angle) * spread
		_sparkle_velocity[offset + 1] = lift + float(i % 3) * 0.012
		_sparkle_velocity[offset + 2] = sin(angle) * spread * 0.45
		_sparkle_age[slot] = 0.0
		_sparkle_life[slot] = float(GATE_SPARKLE_FRAMES)
		_sparkle_size[slot] = GATE_SPARKLE_ENEMY_SIZE if enemy else GATE_SPARKLE_ALLY_SIZE
		if bad:
			_sparkle_size[slot] *= 1.15
		_sparkle_strip[slot] = strip_id
		var color: Color = base_color
		if not enemy and not bad and i % 4 == 0:
			color = Color.WHITE
		if not enemy and op == "mul" and i % 3 == 0:
			color = Color("#ffd166")
		if bad:
			color = base_color
			if i % 2 == 1:
				color = Color("#ff6b6b")
		_sparkle_colors[slot] = color


func _write_sparkles() -> void:
	if _sparkle_mm == null:
		return
	var count: int = 0
	for i: int in MAX_GATE_BURSTS:
		if _sparkle_life[i] <= 0.0:
			continue
		var offset: int = count * SPARKLE_BUFFER_FLOATS
		var source: int = i * 3
		var age: float = _sparkle_age[i]
		var progress: float = clampf(age / float(GATE_SPARKLE_FRAMES), 0.0, 1.0)
		var x: float = _sparkle_origin[source] + _sparkle_velocity[source] * age
		var y: float = _sparkle_origin[source + 1] + _sparkle_velocity[source + 1] * age \
				- 0.5 * GATE_SPARKLE_GRAVITY * age * age
		var z: float = _sparkle_origin[source + 2] + _sparkle_velocity[source + 2] * age
		var rotation: float = PI * 0.25 + age * 0.08 * (1.0 if i % 2 == 0 else -1.0)
		var c: float = cos(rotation)
		var s: float = sin(rotation)
		var size: float = _sparkle_size[i]
		var tall: float = size
		_sparkle_buffer[offset + 0] = c * size
		_sparkle_buffer[offset + 1] = -s * tall
		_sparkle_buffer[offset + 2] = 0.0
		_sparkle_buffer[offset + 3] = x
		_sparkle_buffer[offset + 4] = s * size
		_sparkle_buffer[offset + 5] = c * tall
		_sparkle_buffer[offset + 6] = 0.0
		_sparkle_buffer[offset + 7] = y
		_sparkle_buffer[offset + 8] = 0.0
		_sparkle_buffer[offset + 9] = 0.0
		_sparkle_buffer[offset + 10] = 1.0
		_sparkle_buffer[offset + 11] = z
		var color: Color = Color(_sparkle_colors[i], 1.0 - progress)
		_sparkle_buffer[offset + 12] = color.r
		_sparkle_buffer[offset + 13] = color.g
		_sparkle_buffer[offset + 14] = color.b
		_sparkle_buffer[offset + 15] = color.a
		count += 1
	_sparkle_mm.visible_instance_count = count
	_sparkle_mm.buffer = _sparkle_buffer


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
	_float_strips.resize(GATE_FLOAT_POOL_SIZE)
	_float_panels.resize(GATE_FLOAT_POOL_SIZE)
	_float_rise.resize(GATE_FLOAT_POOL_SIZE)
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
		label.render_priority = 55
		label.outline_render_priority = 54
		label.visible = false
		_floats.append(label)
		_float_net[i] = 0
		_float_keys[i] = ""
		_float_teams[i] = BattleRules.ALLY
		_float_groups[i] = -1
		_float_colors[i] = Color.WHITE
		_float_in_tree[i] = 0
		_float_strips[i] = -1
		_float_panels[i] = -1
		_float_rise[i] = 0.0


func _clear_floats() -> void:
	for label: Label3D in _floats:
		_remove_node(label)
	_floats.clear()
	_float_life = PackedFloat32Array()
	_float_net = PackedInt32Array()
	_float_keys = PackedStringArray()
	_float_teams = PackedInt32Array()
	_float_groups = PackedInt32Array()
	_float_colors.clear()
	_float_in_tree = PackedByteArray()
	_float_strips = PackedInt32Array()
	_float_panels = PackedInt32Array()
	_float_rise = PackedFloat32Array()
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
	_float_strips[slot] = -1
	_float_panels[slot] = -1
	_float_rise[slot] = 0.0
	var label: Label3D = _floats[slot]
	if label.get_parent() != null:
		label.get_parent().remove_child(label)
	_float_in_tree[slot] = 0
	label.visible = false


static func _gate_float_key(ev: Dictionary) -> String:
	# One feedback label per panel, shared by both teams so three panels never
	# become a pile of ally and enemy labels at once.
	return "%d:%d" % [int(ev.get("strip", -1)), int(ev.get("panel", 0))]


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


## One pooled label per (strip, panel), anchored to that panel's top edge.
func _spawn_gate_float(ev: Dictionary) -> void:
	var team: int = int(ev.get("team", BattleRules.ALLY))
	var strip_id: int = int(ev.get("strip", -1))
	if not _is_feedback_strip(strip_id):
		return
	if team == BattleRules.ENEMY and not _enemy_gate_visible(ev):
		return
	var strip: GateStrip = _find_strip(strip_id)
	if strip == null:
		return
	var panel_index: int = int(ev.get("panel", 0))
	if panel_index < 0 or panel_index >= strip.panels.size():
		return
	var key: String = _gate_float_key(ev)
	var slot: int = -1
	var same_source: bool = false
	if _float_slots.has(key):
		slot = int(_float_slots[key])
		if slot < 0 or slot >= _float_life.size() or _float_life[slot] <= 0:
			_float_slots.erase(key)
			slot = -1
		else:
			same_source = _float_teams[slot] == team and _float_groups[slot] == int(ev.get("group", -1))
	if slot < 0:
		slot = _take_float_slot()
		_float_slots[key] = slot
		_float_keys[slot] = key
		_float_net[slot] = 0
	if not same_source:
		_float_net[slot] = 0
	_float_teams[slot] = team
	_float_groups[slot] = int(ev.get("group", -1))
	_float_strips[slot] = strip_id
	_float_panels[slot] = panel_index
	_float_rise[slot] = 0.0
	var label: Label3D = _floats[slot]
	var enemy: bool = team == BattleRules.ENEMY
	var op: String = String(ev.get("op", ""))
	var color: Color = ENEMY_COLOR if enemy else GATE_RESULT_COLORS.get(op, Color("#9e9e9e"))
	_float_net[slot] = _float_net[slot] + int(ev.get("added", 0)) - _removed_count(ev)
	label.text = _aggregate_text(_float_net[slot], op, int(ev.get("n", 0)))
	label.font_size = ENEMY_GATE_FLOAT_FONT_SIZE if enemy else GATE_FLOAT_FONT_SIZE
	label.pixel_size = GATE_FLOAT_PIXEL_SIZE * (0.75 if enemy else 1.0)
	label.outline_size = GATE_FLOAT_OUTLINE_SIZE
	label.modulate = color
	label.outline_modulate = color.darkened(0.65)
	label.visible = true
	_float_life[slot] = GATE_FLOAT_LIFE_FRAMES
	_float_colors[slot] = color
	if _float_in_tree[slot] == 0:
		add_child(label)
		_float_in_tree[slot] = 1
	label.set_meta("gate_key", key)
	label.set_meta("gate_team", team)
	label.set_meta("gate_op", op)
	label.set_meta("gate_strip", strip_id)
	label.set_meta("gate_panel", panel_index)
	_update_float_visual(slot)
	_next_float = (slot + 1) % _float_life.size()


# --- ADR-0022 Crossroads: route forks, route labels and the bounty badge ------

## Route sign data (shared with tests): name in caps and the one-line hint.
static func route_label(route: int) -> String:
	if route < 0 or route >= BattleRules.ROUTE_NAMES.size():
		return ""
	return String(BattleRules.ROUTE_NAMES[route]).to_upper()


## The contract's player hints (docs/contracts/battle.md, Crossroads routes)
## as punchy ALL-CAPS copy: two short lines per sign (v6 review: the old long
## lowercase hints overflowed their boards and smeared into unreadable lines
## on 3-way forks). The HUD route hint joins the same lines with ", ".
static func route_hint(route: int) -> String:
	return ", ".join(route_hint_lines(route))


## Exactly two short ALL-CAPS lines per route; joining them with ", " rebuilds
## route_hint exactly (the strings Hud.ROUTE_HINTS must match).
static func route_hint_lines(route: int) -> Array[String]:
	match route:
		BattleRules.SAFE:
			return ["FEWER FOES", "SOFT GATES"]
		BattleRules.RICH:
			return ["GOLD + SLIDING", "MORE FOES"]
		BattleRules.ARMORY:
			return ["LONG BIG GUN", "BRUTES"]
		BattleRules.AMBUSH:
			return ["STARTS IN FRENZY", "GUNNERS"]
		BattleRules.BOUNTY:
			return ["SLAY THE BOSS", "+RECRUITS"]
	return []


static func route_color(route: int) -> Color:
	match route:
		BattleRules.SAFE:
			return Color("#22c55e")
		BattleRules.RICH:
			return GOLD_COLOR
		BattleRules.ARMORY:
			return Color("#5f87a8")
		BattleRules.AMBUSH:
			return Color("#ef4444")
		BattleRules.BOUNTY:
			return Color("#a78bfa")
	return Color("#9e9e9e")


## The fork is one node per fork id: sign boards on posts over equal-width
## lanes plus a ground wedge marking the split. Built once, then only
## re-transformed; the post-crossing flash eases it out without allocation.
func _sync_fork(s: BattleState) -> void:
	var fork: RouteFork = s.fork
	if fork != null:
		if _fork_node == null or _fork_id != fork.id:
			_destroy_fork_node()
			_fork_node = _make_fork(fork)
			_fork_id = fork.id
		_fork_node.position.z = -float(fork.z) / 1000.0
		_apply_fork_highlight(fork)
		_apply_fork_divider_fade(fork)
		return
	if _fork_node == null:
		_fork_flash = 0
		return
	if _fork_flash > 0:
		_fork_flash -= 1
		if _fork_flash <= 0:
			_destroy_fork_node()
			return
		_apply_fork_flash()
	else:
		_destroy_fork_node()


func _destroy_fork_node() -> void:
	_remove_node(_fork_node)
	_fork_node = null
	_fork_id = -1
	_fork_sign_nodes.clear()
	_fork_boards.clear()
	_fork_labels.clear()
	_fork_divider_mat = null
	_fork_chosen = -1
	_fork_chosen_route = -1
	_fork_flash = 0


func _make_fork(fork: RouteFork) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Fork_%d" % fork.id
	var k: int = fork.routes.size()
	var lane_w: float = float(BattleRules.TRACK_W) / 1000.0 / float(k)
	var track_half: float = float(BattleRules.TRACK_W) / 2000.0
	# One uniform board height fits the tallest name + hint stack of the fork.
	var max_lines: int = 0
	var all_lines: Array[Array] = []
	for i: int in k:
		var route_lines: Array[String] = route_hint_lines(fork.routes[i])
		all_lines.append(route_lines)
		max_lines = maxi(max_lines, route_lines.size())
	var hint_em: float = float(FORK_HINT_FONT_SIZE) * FORK_HINT_PIXEL_SIZE
	var board_h: float = maxf(FORK_BOARD_HEIGHT, FORK_BOARD_PAD * 2.0 + FORK_NAME_BLOCK
			+ FORK_BOARD_GAP + float(max_lines) * hint_em)
	for i: int in k:
		var route: int = fork.routes[i]
		var sign_node: Node3D = Node3D.new()
		sign_node.name = "Sign_%d" % i
		sign_node.position.x = float(i) * lane_w + lane_w * 0.5 - track_half
		node.add_child(sign_node)
		var board_w: float = maxf(0.6, lane_w - 2.0 * FORK_SIGN_MARGIN)
		for side: float in [-1.0, 1.0]:
			var post: MeshInstance3D = MeshInstance3D.new()
			var post_mesh: BoxMesh = BoxMesh.new()
			post_mesh.size = Vector3(0.14, FORK_POST_HEIGHT, 0.14)
			post.mesh = post_mesh
			post.material_override = ArenaGeometry.solid_material(FORK_POST_COLOR)
			post.position = Vector3(side * (board_w * 0.5 - 0.16), FORK_POST_HEIGHT * 0.5, 0.0)
			sign_node.add_child(post)
		var board_mat: StandardMaterial3D = StandardMaterial3D.new()
		board_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		board_mat.albedo_color = Color(route_color(route), 0.88)
		board_mat.roughness = 0.85
		var board: MeshInstance3D = MeshInstance3D.new()
		board.name = "Board"
		var board_mesh: BoxMesh = BoxMesh.new()
		board_mesh.size = Vector3(board_w, board_h, FORK_BOARD_DEPTH)
		board.mesh = board_mesh
		board.material_override = board_mat
		board.position = Vector3(0.0, FORK_POST_HEIGHT + board_h * 0.5, 0.0)
		sign_node.add_child(board)
		_fork_boards.append(board_mat)
		var name_label: Label3D = _make_fork_label("RouteName", route_label(route),
				FORK_NAME_FONT_SIZE, board_w, FORK_LABEL_PIXEL_SIZE,
				FORK_POST_HEIGHT + board_h - FORK_BOARD_PAD - FORK_NAME_BLOCK * 0.5)
		var hint_label: Label3D = _make_fork_label("RouteHint", "\n".join(all_lines[i]),
				FORK_HINT_FONT_SIZE, board_w, FORK_HINT_PIXEL_SIZE,
				FORK_POST_HEIGHT + FORK_BOARD_PAD + float(max_lines) * hint_em * 0.5)
		sign_node.add_child(name_label)
		sign_node.add_child(hint_label)
		_fork_labels.append([name_label, hint_label])
		_fork_sign_nodes.append(sign_node)
	# v6 review: a flat ground stripe across the track at the sign line between
	# the posts (not a wedge reaching toward the army), fading out as the fork
	# nears the army front (_apply_fork_divider_fade).
	var divider: MeshInstance3D = MeshInstance3D.new()
	divider.name = "Divider"
	var stripe: PlaneMesh = PlaneMesh.new()
	stripe.size = Vector2(float(BattleRules.TRACK_W) / 1000.0, FORK_DIVIDER_WIDTH)
	divider.mesh = stripe
	var divider_mat: StandardMaterial3D = StandardMaterial3D.new()
	divider_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	divider_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	divider_mat.albedo_color = Color(FORK_DIVIDER_COLOR, 1.0)
	divider_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	divider.material_override = divider_mat
	divider.position = Vector3(0.0, 0.03, 0.0)
	_fork_divider_mat = divider_mat
	node.add_child(divider)
	add_child(node)
	return node


## Fade the ground stripe out over the last FORK_DIVIDER_FADE_Z millimetres so
## it never stabs through the army while the fork is crossed.
func _apply_fork_divider_fade(fork: RouteFork) -> void:
	if _fork_divider_mat == null:
		return
	var fade: float = clampf(float(fork.z) / float(FORK_DIVIDER_FADE_Z), 0.0, 1.0)
	_fork_divider_mat.albedo_color = Color(FORK_DIVIDER_COLOR, fade)


## Equal-width lanes, so the boards divide the track like the route signs do.
## Text fits by its longest line; the dark outline keeps the text readable over
## any board colour. pixel_cap bounds the label's metre-per-pixel scale, and
## _fork_label_max_pixel_size shrinks it further so the longest line fits the
## board with margin at both 2 and 3 signs (v6 review: BOUNTY overflowed).
func _make_fork_label(label_name: String, text: String, font_size: int,
		board_w: float, pixel_cap: float, y: float) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.font_size = font_size
	label.pixel_size = minf(pixel_cap, _fork_label_max_pixel_size(text, font_size, board_w))
	label.outline_size = FORK_LABEL_OUTLINE_SIZE
	label.modulate = Color.WHITE
	label.outline_modulate = BADGE_OUTLINE_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	label.no_depth_test = false
	label.render_priority = 8
	label.outline_render_priority = 7
	label.position = Vector3(0.0, y, FORK_BOARD_DEPTH * 0.5 + 0.02)
	return label


## The largest metre-per-pixel scale at which the label's longest line still
## fits its board with FORK_LABEL_MARGIN on both sides. Measures the real font
## when available (deterministic in headless tests); falls back to a wide
## per-character estimate otherwise.
static func _fork_label_max_pixel_size(text: String, font_size: int,
		board_w: float) -> float:
	var available: float = maxf(0.01, board_w - FORK_LABEL_MARGIN)
	var longest: String = ""
	for line: String in text.split("\n"):
		if line.length() > longest.length():
			longest = line
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var text_px: float = font.get_string_size(longest,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if text_px > 0.0:
			return available / text_px
	return available / maxf(1.0, float(longest.length()) * float(font_size)
			* FORK_LABEL_CHAR_WIDTH)


## Brighter and slightly larger under squad_x, so the player sees the way they
## are heading before the fork is crossed.
func _apply_fork_highlight(fork: RouteFork) -> void:
	var highlight: int = _world.state.fork_index()
	for i: int in _fork_sign_nodes.size():
		var sign_node: Node3D = _fork_sign_nodes[i]
		var board: StandardMaterial3D = _fork_boards[i]
		if i == highlight:
			sign_node.scale = Vector3.ONE * FORK_HIGHLIGHT_SCALE
			board.emission_enabled = true
			board.emission = route_color(fork.routes[i])
			board.emission_energy_multiplier = 0.35
		else:
			sign_node.scale = Vector3.ONE
			board.emission_enabled = false


## On the "route" event: the picked sign flashes and the others fade out. The
## flash brightens the sign's own colour (v6 review: solid white erased the
## route's identity); the white text stays readable over it.
func _apply_fork_flash() -> void:
	var t: float = clampf(float(_fork_flash) / float(FORK_FLASH_FRAMES), 0.0, 1.0)
	for i: int in _fork_sign_nodes.size():
		var sign_node: Node3D = _fork_sign_nodes[i]
		var board: StandardMaterial3D = _fork_boards[i]
		var labels: Array = _fork_labels[i]
		var color: Color = board.albedo_color
		if i == _fork_chosen:
			var own: Color = route_color(_fork_chosen_route)
			sign_node.scale = Vector3.ONE * (FORK_HIGHLIGHT_SCALE + 0.10 * t)
			board.emission_enabled = true
			board.emission = own
			board.emission_energy_multiplier = 2.2 * t
			color = own.lerp(Color.WHITE, 0.35 * t)
			color.a = 0.95
			for label: Label3D in labels:
				label.modulate = Color.WHITE
		else:
			sign_node.scale = Vector3.ONE * lerpf(0.92, 1.0, t)
			board.emission_enabled = false
			color.a = 0.88 * t
			for label: Label3D in labels:
				label.modulate = Color(Color.WHITE, t)
		board.albedo_color = color


## ADR-0022: the BOUNTY target wears a floating gold badge with its reward.
func _sync_bounty(s: BattleState) -> void:
	if s.bounty_id == -1:
		_clear_bounty_badge()
		return
	var group: EnemyGroup = _find_bounty_group(s)
	if group == null or group.z > ENEMY_BADGE_MAX_Z or group.soldiers.is_empty():
		_clear_bounty_badge()
		return
	if _bounty_badge == null:
		_bounty_badge = _make_bounty_badge()
	# Contract reward: min(max(BOUNTY_ALLIES, allies / 3), ARMY_CAP - allies).
	var allies: int = s.allies.size()
	var reward: int = mini(maxi(BattleRules.BOUNTY_ALLIES, allies / 3),
			BattleRules.ARMY_CAP - allies)
	var text: String = "BOUNTY +%d" % reward
	if _bounty_badge.text != text:
		_bounty_badge.text = text
	var anchor: Vector2 = _group_anchor(group)
	var base_y: float = _enemy_badge_y(group, false, 0.0) + BOUNTY_BADGE_LIFT
	var bob: float = sin(float(_anim_tick) * BOUNTY_BADGE_BOB_SPEED) * BOUNTY_BADGE_BOB
	_bounty_badge.position = Vector3((anchor.x - 5000.0) / 1000.0, base_y + bob,
			-anchor.y / 1000.0)


func _find_bounty_group(s: BattleState) -> EnemyGroup:
	for g: EnemyGroup in s.groups:
		if g.soldiers.id.has(s.bounty_id):
			return g
	return null


func _make_bounty_badge() -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = "BountyBadge"
	label.text = "BOUNTY"
	label.font_size = BOUNTY_BADGE_FONT_SIZE
	label.pixel_size = ENEMY_BADGE_PIXEL_SIZE
	label.fixed_size = true
	label.outline_size = BADGE_OUTLINE_SIZE
	label.modulate = Color("#ffe08a")
	label.outline_modulate = BADGE_OUTLINE_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.no_depth_test = true
	label.render_priority = 52
	label.outline_render_priority = 51
	add_child(label)
	return label


func _clear_bounty_badge() -> void:
	_remove_node(_bounty_badge)
	_bounty_badge = null
