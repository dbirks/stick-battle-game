class_name Hud extends CanvasLayer
## Top bar, gate feedback, Crossroads clash/route feedback and start/result
## screens. Read-only: every displayed number comes from the bound BattleState
## or the current frame's events.

signal start_pressed
signal retry_pressed

const BUTTON_MIN_SIZE: Vector2 = Vector2(120, 56)
const TOP_LABEL_FONT_SIZE: int = 24
const TOAST_SECONDS: float = 1.2
const TOAST_TICKS: int = 72
const TOAST_FONT_SIZE: int = 32
const TOAST_DIV_FONT_SIZE: int = 40
const TOAST_OUTLINE_SIZE: int = 7
const MAX_TOASTS: int = 3
const MAX_GATE_PANELS: int = 3
const TOP_BAR_HEIGHT: float = 224.0
const START_BG_COLOR: Color = Color(0.86, 0.93, 1.0, 0.22)
const RESULT_BG_COLOR: Color = Color(0.10, 0.025, 0.035, 0.68)
const START_FILL_COLOR: Color = Color("#0f2447")
const START_BORDER_COLOR: Color = Color("#38bdf8")
const RETRY_FILL_COLOR: Color = Color("#3b1620")
const RETRY_BORDER_COLOR: Color = Color("#f87171")
const ARMY_BASE_BORDER: Color = Color("#2f7dff")
const ARMY_GAIN_FLASH: Color = Color("#7dffd4")
const ARMY_LOSS_FLASH: Color = Color("#ff6b6b")
const BOSS_FILL_COLOR: Color = Color("#ff3b3b")
const BOSS_HIT_COLOR: Color = Color("#fff0f0")
const ARMY_POP_SECONDS: float = 0.36
const BOSS_HIT_SECONDS: float = 0.24
const CALLOUT_SECONDS: float = 1.1
const SCREEN_FLASH_SECONDS: float = 0.3
const SCREEN_FLASH_ALPHA: float = 0.12
const COMBO_WINDOW_TICKS: int = 240
const COMBO_SECONDS: float = 1.2
const COMBO_PUNCH_SECONDS: float = 0.25
const COMBO_FONT_SIZE: int = 44
const COMBO_OUTLINE_SIZE: int = 8
const MILESTONE_SECONDS: float = 1.6
const MILESTONE_FONT_SIZE: int = 52
const MILESTONE_VALUES: Array[int] = [50, 100, 250, 500, 1000]
const CONFETTI_POOL_SIZE: int = 60
const CONFETTI_LIFETIME: float = 1.6
const CONFETTI_GRAVITY: float = 900.0
const CONFETTI_PIECE_SIZE: Vector2 = Vector2(8, 14)
const FRENZY_BANNER_SECONDS: float = 1.4
const FRENZY_PUNCH_SECONDS: float = 0.22
const SMALL_BANNER_SECONDS: float = 1.15
const INCOMING_SECONDS: float = 0.55
const INCOMING_INTERVAL_TICKS: int = 90
const STREAK_PULSE_SECONDS: float = 0.30
const STREAK_PIP_FONT_SIZE: int = 20
const CLASH_METER_HEIGHT: float = 72.0
const CLASH_BAR_HEIGHT: float = 26.0
const CLASH_SLIDE_SPEED: float = 6.0
const MERGE_WINDOW_TICKS: int = 36
const MERGE_LINE_TICKS: int = 54
const FORK_PROMPT_TICKS: int = 90
const ROUTE_HINT_TICKS: int = 108
const KIND_HINT_TICKS: int = 180
const KIND_BOMBER_HINT: String = "BOMBERS! shoot them before they reach you"
const KIND_SHIELD_HINT: String = "SHIELDS: heavy, laser and rocket punch through"
const AUX_BANNER_HEIGHT: float = 36.0
const CAT_CALLOUT: int = 1
const CAT_CROSSROADS: int = 2
const CAT_GATE: int = 4
const CAT_BLITZ: int = 8
const CAT_CONFETTI: int = 16
const CAT_FLASH: int = 32
# v6 review: the same punchy ALL-CAPS copy as the fork signs (GateView
# .route_hint joins the two sign lines with ", "); one line here.
const ROUTE_HINTS: Array[String] = [
	"FEWER FOES, SOFT GATES", "GOLD + SLIDING, MORE FOES", "LONG BIG GUN, BRUTES",
	"STARTS IN FRENZY, GUNNERS", "SLAY THE BOSS, +RECRUITS",
]

var _world: BattleWorld
var top_bar: VBoxContainer
var wave_label: Label
var kills_label: Label
var army_label: Label
var army_icon: TextureRect
var army_backing: PanelContainer
var weapon_label: Label
var weapon_bar: ProgressBar
var mute_button: Button
var callout_banner: Label
var screen_flash: ColorRect
var gate_toast: Label
var gate_toast_stack: VBoxContainer
var boss_bar: ProgressBar
var boss_label: Label
var start_screen: Control
var title_label: Label
var start_button: Button
var result_screen: Control
var result_label: Label
var retry_button: Button
var muted: bool = false
var combo_label: Label
var milestone_label: Label
var streak_pips: Label
var blitz_cluster: VBoxContainer
var frenzy_bar: ProgressBar
var frenzy_banner: Label
var speed_banner: Label
var incoming_banner: Label
var clash_meter_slot: Control
var clash_meter: Control
var clash_bar_bg: ColorRect
var clash_left_fill: ColorRect
var clash_right_fill: ColorRect
var clash_split: ColorRect
var clash_ally_label: Label
var clash_enemy_label: Label
var clash_vs_label: Label
var merge_banner: Label
var route_chip_row: HBoxContainer
var next_route_chip: Label
var wave_route_chip: Label
var fork_prompt: Label
var route_hint: Label
var kind_hint: Label
## BAITED uses the established callout lane, so it cannot overlap pickups/waves.
var baited_banner: Label
var confetti: Control
var confetti_pieces: Array[ColorRect] = []
var best_label: Label
var new_best_label: Label
var combo: int = 0
var milestones_hit: Array[int] = []
var best_path: String = "user://best.cfg"
var best_wave: int = 0
var best_kills: int = 0

var army_style: StyleBoxFlat
var weapon_fill_style: StyleBoxFlat
var boss_fill_style: StyleBoxFlat
var _last_army_count: int = -1
var _last_wave_number: int = -1
var _last_kills: int = -1
var _last_army_label_count: int = -1
var _last_weapon_index: int = -1
var _last_pip_streak: int = -1
var _last_pip_frenzy: int = -1
var _last_boss_max_hp: int = -1
var _last_boss_hp: int = -1
var _army_pop_remaining: float = 0.0
var _army_pop_peak: float = 1.0
var _army_flash_color: Color = ARMY_GAIN_FLASH
var _boss_hit_remaining: float = 0.0
var _callout_remaining: float = 0.0
var _screen_flash_remaining: float = 0.0
var _screen_flash_color: Color = Color.WHITE
var _idle_time: float = 0.0
var _title_base_y: float = 0.0
var _title_bob_ready: bool = false
var _combo_remaining: float = 0.0
var _combo_elapsed: float = 0.0
var _last_good_strip_tick: int = -1
var _combo_strips: Dictionary = {}
var _milestone_remaining: float = 0.0
var _streak_pulse_remaining: float = 0.0
var _streak_pulse_elapsed: float = 0.0
var _frenzy_banner_remaining: float = 0.0
var _frenzy_banner_elapsed: float = 0.0
var _speed_remaining: float = 0.0
var _incoming_remaining: float = 0.0
var _last_wave_speed: int = -1
var _last_incoming_tick: int = -1
var _confetti_x: PackedFloat32Array = PackedFloat32Array()
var _confetti_y: PackedFloat32Array = PackedFloat32Array()
var _confetti_vx: PackedFloat32Array = PackedFloat32Array()
var _confetti_vy: PackedFloat32Array = PackedFloat32Array()
var _confetti_rotation: PackedFloat32Array = PackedFloat32Array()
var _confetti_spin: PackedFloat32Array = PackedFloat32Array()
var _confetti_life: PackedFloat32Array = PackedFloat32Array()
var _confetti_active: int = 0
var _confetti_seed: int = 0
var _confetti_bursts: int = 0
var _result_signature: String = ""
var _best_valid: bool = false
var _clash_active: bool = false
var _clash_slide: float = 0.0
var _clash_ratio: float = 0.5
var _merge_count: int = 0
var _merge_window_start_tick: int = -1
var _merge_until_tick: int = -1
var _fork_until_tick: int = -1
var _route_hint_until_tick: int = -1
var _kind_hint_queue: PackedInt32Array = PackedInt32Array()
var _kind_hint_until_tick: int = -1
var _seen_kinds: PackedByteArray = PackedByteArray()
var _layout_ready: bool = false
var _layout_viewport_size: Vector2 = Vector2.ZERO
var _layout_safe_rect: Rect2i = Rect2i()
var _layout_content_height: float = -1.0
var _layout_auxiliary: bool = false
var _layout_clash_ratio: float = -1.0
var _layout_clash_width: float = -1.0

## Three reusable labels keep toast churn off the per-frame path. GateToast is
## always the newest toast; GateToast2 and GateToast3 are older entries.
var _toast_labels: Array[Label] = []
var _toast_colors: Array[Color] = []
var _toast_strips: PackedInt32Array = PackedInt32Array()
var _toast_panels: Array[Dictionary] = []
var _toast_after: PackedInt32Array = PackedInt32Array()
var _toast_remaining: PackedFloat32Array = PackedFloat32Array()
var _toast_ticks: PackedInt32Array = PackedInt32Array()
var _toast_count: int = 0
static var _stick_icon_texture_cache: ImageTexture
static var _pip_texture_cache: Dictionary = {}


func _init() -> void:
	_build()


func _ready() -> void:
	_layout_safe_area()


func bind(world: BattleWorld) -> void:
	_world = world
	_clear_toasts()
	_reset_kind_hints()
	_reset_effects()
	_last_army_count = world.state.allies.size()
	_last_wave_number = -1
	_last_kills = -1
	_last_army_label_count = -1
	_last_weapon_index = -1
	_last_pip_streak = -1
	_last_pip_frenzy = -1
	_last_boss_max_hp = -1
	_last_boss_hp = -1
	_last_wave_speed = world.state.march_speed
	_last_incoming_tick = -1
	refresh([])


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	var was_clashing: bool = _clash_active
	_clash_active = s.clashing()
	_expire_crossroads_ticks(s.tick)
	_expire_toasts()
	_update_army_pop(s.allies.size())
	var wave_number: int = s.wave + 1
	if wave_number != _last_wave_number:
		wave_label.text = "Wave %d" % wave_number
		_last_wave_number = wave_number
	if s.kills != _last_kills:
		kills_label.text = "Kills %d" % s.kills
		_last_kills = s.kills
	var army_count: int = s.allies.size()
	if army_count != _last_army_label_count:
		army_label.text = "%d" % army_count
		_last_army_label_count = army_count
	var weapon_index: int = clampi(s.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	if weapon_index != _last_weapon_index:
		weapon_label.text = BattleRules.WEAPON_NAMES[weapon_index]
		weapon_fill_style.bg_color = _weapon_color(weapon_index)
		_last_weapon_index = weapon_index
	var show_weapon_bar: bool = s.weapon_ticks > 0
	if weapon_bar.visible != show_weapon_bar:
		weapon_bar.visible = show_weapon_bar
	if show_weapon_bar:
		weapon_bar.value = clampf(float(s.weapon_ticks) / float(BattleRules.WEAPON_TICKS), 0.0, 1.0)
	_update_boss_bar(s)
	_update_blitz_state(s)
	_update_clash_meter(s)
	_update_route_chips(s)
	_check_milestones(s.allies.size())
	var event_categories: int = _event_categories(events)
	if (event_categories & CAT_CALLOUT) != 0:
		_apply_callout_events(events)
	if (event_categories & CAT_GATE) != 0:
		_apply_combo_events(events)
	if (event_categories & CAT_BLITZ) != 0:
		_apply_blitz_events(events)
	if (event_categories & CAT_GATE) != 0:
		_apply_gate_events(events)
	if (event_categories & CAT_CONFETTI) != 0:
		_apply_confetti_events(events)
	if (event_categories & CAT_FLASH) != 0:
		_apply_screen_flash_events(events)
	if (event_categories & CAT_CROSSROADS) != 0:
		_apply_crossroads_events(events, was_clashing)
	_apply_kind_hints()
	if result_screen.visible:
		_update_result()
	_layout_safe_area()


static func _event_categories(events: Array[Dictionary]) -> int:
	var categories: int = 0
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		match event_type:
			"pickup":
				categories |= CAT_CALLOUT | CAT_FLASH
			"wave_start":
				categories |= CAT_CALLOUT | CAT_BLITZ
			"wave_cleared":
				categories |= CAT_CALLOUT | CAT_CONFETTI
			"engage", "merge", "fork_spawn", "route", "bounty":
				categories |= CAT_CROSSROADS
			"gate":
				categories |= CAT_GATE | CAT_FLASH
			"streak":
				categories |= CAT_BLITZ | CAT_GATE
			"frenzy", "frenzy_end", "gate_sabotage", "shell_aim":
				categories |= CAT_BLITZ
	return categories


func _process(delta: float) -> void:
	_idle_time += delta
	_animate_effects(delta)
	_animate_blitz(delta)
	_animate_celebrations(delta)
	_animate_clash(delta)
	_animate_crossroads(delta)
	_layout_safe_area()
	if _toast_count > 0:
		for i: int in _toast_count:
			_toast_remaining[i] = maxf(0.0, _toast_remaining[i] - delta)
		_expire_toasts()


func on_restart() -> void:
	_clear_toasts()
	_reset_kind_hints()
	_reset_effects()
	_last_army_count = -1
	_last_boss_hp = -1
	if _world != null:
		_last_army_count = _world.state.allies.size()
		_last_wave_speed = _world.state.march_speed
	_last_wave_number = -1
	_last_kills = -1
	_last_army_label_count = -1
	_last_weapon_index = -1
	_last_pip_streak = -1
	_last_pip_frenzy = -1
	_last_boss_max_hp = -1
	_last_incoming_tick = -1


func show_screen(screen: String) -> void:
	start_screen.visible = screen == "start"
	result_screen.visible = screen == "result"
	top_bar.visible = screen == "playing"
	callout_banner.visible = screen == "playing" and _callout_remaining > 0.0
	if screen != "playing":
		_clear_toasts()
		_clear_callout()
		_clear_screen_flash()
		_clear_combo_banner()
		_clear_milestone_banner()
		_clear_frenzy_banner()
		_clear_speed_banner()
		_clear_incoming_banner()
		_hide_kind_hint()
		if streak_pips != null:
			streak_pips.visible = false
		if frenzy_bar != null:
			frenzy_bar.visible = false
		_clear_crossroads_effects()
	if screen == "start":
		_clear_confetti()
	if screen == "result":
		_update_best_score()
		_update_result()
	if combo_label != null:
		combo_label.visible = screen == "playing" and _combo_remaining > 0.0
	if milestone_label != null:
		milestone_label.visible = screen == "playing" and _milestone_remaining > 0.0
	if screen == "playing" and _world != null:
		_update_blitz_state(_world.state)
		_update_route_chips(_world.state)
		_apply_kind_hints()
	_layout_safe_area()


func _build() -> void:
	layer = 1
	top_bar = VBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 4)
	add_child(top_bar)

	boss_bar = ProgressBar.new()
	boss_bar.name = "BossBar"
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.custom_minimum_size = Vector2(0, 28)
	boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_bar.max_value = 1.0
	boss_bar.value = 0.0
	boss_bar.show_percentage = false
	boss_bar.visible = false
	boss_bar.add_theme_stylebox_override("background", _make_bar_style(Color("#241522")))
	boss_fill_style = _make_bar_style(BOSS_FILL_COLOR)
	boss_bar.add_theme_stylebox_override("fill", boss_fill_style)
	boss_label = Label.new()
	boss_label.name = "BossLabel"
	boss_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_label.add_theme_font_size_override("font_size", 20)
	boss_label.add_theme_color_override("font_color", Color.WHITE)
	boss_label.add_theme_color_override("font_outline_color", Color("#101522"))
	boss_label.add_theme_constant_override("outline_size", 3)
	boss_bar.add_child(boss_label)
	top_bar.add_child(boss_bar)

	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.name = "StatusRow"
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 8)
	wave_label = _make_top_label("WaveLabel", "Wave 1")
	var wave_backing: PanelContainer = _make_top_backing("WaveBacking")
	wave_backing.add_child(wave_label)
	status_row.add_child(wave_backing)
	army_label = _make_top_label("ArmyLabel", "0")
	army_backing = _make_top_backing("ArmyBacking")
	var army_row: HBoxContainer = HBoxContainer.new()
	army_row.name = "ArmyRow"
	army_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_row.add_theme_constant_override("separation", 5)
	army_icon = TextureRect.new()
	army_icon.name = "ArmyIcon"
	army_icon.texture = _stick_icon_texture()
	army_icon.custom_minimum_size = Vector2(20, 20)
	army_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	army_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	army_icon.modulate = Color("#60a5fa")
	army_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_row.add_child(army_icon)
	army_row.add_child(army_label)
	army_backing.add_child(army_row)
	army_style = army_backing.get_theme_stylebox("panel") as StyleBoxFlat
	if army_style != null:
		army_style.border_width_left = 2
		army_style.border_width_top = 2
		army_style.border_width_right = 2
		army_style.border_width_bottom = 2
		army_style.border_color = ARMY_BASE_BORDER
	status_row.add_child(army_backing)
	var spacer: Control = Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(spacer)
	blitz_cluster = VBoxContainer.new()
	blitz_cluster.name = "BlitzCluster"
	blitz_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blitz_cluster.add_theme_constant_override("separation", 2)
	streak_pips = _make_top_label("StreakPips", "●●○○")
	streak_pips.add_theme_font_size_override("font_size", STREAK_PIP_FONT_SIZE)
	streak_pips.add_theme_constant_override("outline_size", 4)
	streak_pips.add_theme_color_override("font_color", Color("#ffd166"))
	streak_pips.custom_minimum_size = Vector2(112, 28)
	blitz_cluster.add_child(streak_pips)
	# Keep Unicode text as the accessible/testable representation, while the
	# child row draws circles with textures (the embedded font lacks ○/●).
	streak_pips.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	var pip_row: HBoxContainer = HBoxContainer.new()
	pip_row.name = "PipRow"
	pip_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	pip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pip_row.add_theme_constant_override("separation", 4)
	for i: int in BattleRules.FRENZY_STREAK:
		var pip: TextureRect = TextureRect.new()
		pip.name = "Pip%d" % i
		pip.texture = _pip_texture(false)
		pip.custom_minimum_size = Vector2(22, 22)
		pip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pip.modulate = Color("#59617a")
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip_row.add_child(pip)
	streak_pips.add_child(pip_row)
	frenzy_bar = ProgressBar.new()
	frenzy_bar.name = "FrenzyBar"
	frenzy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frenzy_bar.custom_minimum_size = Vector2(112, 10)
	frenzy_bar.max_value = 1.0
	frenzy_bar.value = 0.0
	frenzy_bar.show_percentage = false
	frenzy_bar.visible = false
	frenzy_bar.add_theme_stylebox_override("background", _make_bar_style(Color("#101522")))
	frenzy_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#ffd166")))
	blitz_cluster.add_child(frenzy_bar)
	status_row.add_child(blitz_cluster)
	kills_label = _make_top_label("KillsLabel", "Kills 0")
	var kills_backing: PanelContainer = _make_top_backing("KillsBacking")
	kills_backing.add_child(kills_label)
	status_row.add_child(kills_backing)
	mute_button = _make_mute_button()
	status_row.add_child(mute_button)
	top_bar.add_child(status_row)

	var weapon_row: HBoxContainer = HBoxContainer.new()
	weapon_row.name = "WeaponRow"
	weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_row.add_theme_constant_override("separation", 10)
	weapon_label = _make_top_label("WeaponLabel", "rifle")
	weapon_label.add_theme_font_size_override("font_size", 22)
	var weapon_backing: PanelContainer = _make_top_backing("WeaponBacking")
	weapon_backing.add_child(weapon_label)
	weapon_row.add_child(weapon_backing)
	weapon_bar = ProgressBar.new()
	weapon_bar.name = "WeaponBar"
	weapon_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_bar.custom_minimum_size = Vector2(120, 16)
	weapon_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_bar.max_value = 1.0
	weapon_bar.value = 0.0
	weapon_bar.show_percentage = false
	weapon_bar.visible = false
	weapon_bar.add_theme_stylebox_override("background", _make_bar_style(Color("#101522")))
	weapon_fill_style = _make_bar_style(Color("#55d6ff"))
	weapon_bar.add_theme_stylebox_override("fill", weapon_fill_style)
	weapon_row.add_child(weapon_bar)
	top_bar.add_child(weapon_row)

	route_chip_row = HBoxContainer.new()
	route_chip_row.name = "RouteChips"
	route_chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route_chip_row.add_theme_constant_override("separation", 8)
	route_chip_row.custom_minimum_size = Vector2(0, 26)
	route_chip_row.visible = false
	next_route_chip = _make_route_chip("NextRouteChip")
	wave_route_chip = _make_route_chip("WaveRouteChip")
	# Current-wave route sits under the wave counter; NEXT sits at the right.
	route_chip_row.add_child(wave_route_chip)
	var route_spacer: Control = Control.new()
	route_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_chip_row.add_child(route_spacer)
	route_chip_row.add_child(next_route_chip)
	top_bar.add_child(route_chip_row)

	gate_toast_stack = VBoxContainer.new()
	gate_toast_stack.name = "GateToastStack"
	gate_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate_toast_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gate_toast_stack.add_theme_constant_override("separation", 2)
	gate_toast_stack.visible = false
	for i: int in MAX_TOASTS:
		var toast_name: String = "GateToast"
		if i > 0:
			toast_name = "GateToast%d" % (i + 1)
		var toast_label: Label = _make_toast_label(toast_name)
		toast_label.visible = false
		gate_toast_stack.add_child(toast_label)
		_toast_labels.append(toast_label)
		_toast_colors.append(Color.WHITE)
		_toast_strips.append(0)
		_toast_panels.append({})
		_toast_after.append(0)
		_toast_remaining.append(0.0)
		_toast_ticks.append(0)
	gate_toast = _toast_labels[0]
	top_bar.add_child(gate_toast_stack)

	clash_meter_slot = Control.new()
	clash_meter_slot.name = "ClashMeterSlot"
	clash_meter_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_meter_slot.custom_minimum_size = Vector2(0, CLASH_METER_HEIGHT)
	clash_meter_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clash_meter_slot.clip_contents = true
	clash_meter_slot.visible = false
	clash_meter = Control.new()
	clash_meter.name = "ClashMeter"
	clash_meter.set_anchors_preset(Control.PRESET_TOP_WIDE)
	clash_meter.offset_left = 0.0
	clash_meter.offset_right = 0.0
	clash_meter.offset_top = 0.0
	clash_meter.offset_bottom = CLASH_METER_HEIGHT
	clash_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_meter_slot.add_child(clash_meter)
	var clash_bg: ColorRect = ColorRect.new()
	clash_bg.name = "ClashBackground"
	clash_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	clash_bg.offset_bottom = 26.0 + CLASH_BAR_HEIGHT  # the merge line below floats on the scene
	clash_bg.color = Color(0.025, 0.035, 0.07, 0.88)
	clash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_meter.add_child(clash_bg)
	clash_bar_bg = ColorRect.new()
	clash_bar_bg.name = "ClashBar"
	clash_bar_bg.anchor_right = 1.0
	clash_bar_bg.offset_left = 0.0
	clash_bar_bg.offset_right = 0.0
	clash_bar_bg.offset_top = 22.0
	clash_bar_bg.offset_bottom = 22.0 + CLASH_BAR_HEIGHT
	clash_bar_bg.color = Color("#101522")
	clash_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_meter.add_child(clash_bar_bg)
	clash_left_fill = ColorRect.new()
	clash_left_fill.name = "ClashAllyFill"
	clash_left_fill.color = Color("#2f7dff")
	clash_left_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_bar_bg.add_child(clash_left_fill)
	clash_right_fill = ColorRect.new()
	clash_right_fill.name = "ClashEnemyFill"
	clash_right_fill.color = Color("#ff3b3b")
	clash_right_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_bar_bg.add_child(clash_right_fill)
	clash_split = ColorRect.new()
	clash_split.name = "ClashSplit"
	clash_split.color = Color("#fff4d6")
	clash_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clash_bar_bg.add_child(clash_split)
	clash_ally_label = _make_top_label("ClashAllyLabel", "YOU 0")
	clash_ally_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	clash_ally_label.add_theme_font_size_override("font_size", 18)
	clash_ally_label.add_theme_color_override("font_color", Color("#60a5fa"))
	clash_meter.add_child(clash_ally_label)
	clash_enemy_label = _make_top_label("ClashEnemyLabel", "0")
	clash_enemy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clash_enemy_label.add_theme_font_size_override("font_size", 18)
	clash_enemy_label.add_theme_color_override("font_color", Color("#ff6b6b"))
	clash_meter.add_child(clash_enemy_label)
	clash_vs_label = _make_top_label("ClashVsLabel", "VS")
	clash_vs_label.add_theme_font_size_override("font_size", 16)
	clash_vs_label.add_theme_constant_override("outline_size", 4)
	clash_meter.add_child(clash_vs_label)
	merge_banner = _make_celebration_label("MergeBanner", "+0 JOIN THE FIGHT",
			18, 4, Color("#ffd166"))
	merge_banner.offset_left = 8.0
	merge_banner.offset_right = -8.0
	merge_banner.offset_top = 50.0
	merge_banner.offset_bottom = CLASH_METER_HEIGHT
	clash_meter.add_child(merge_banner)
	top_bar.add_child(clash_meter_slot)

	callout_banner = Label.new()
	callout_banner.name = "CalloutBanner"
	callout_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	callout_banner.offset_left = 12.0
	callout_banner.offset_right = -12.0
	callout_banner.offset_top = float(top_bar.offset_top) + TOP_BAR_HEIGHT + 4.0
	callout_banner.offset_bottom = callout_banner.offset_top + 48.0
	callout_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callout_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# v6 review: the callout sits in the upper lane below the clash meter and
	# stays small (<= 34 px) so HOLD THE LINE! never covers the fork signs or
	# the front gates.
	callout_banner.add_theme_font_size_override("font_size", 34)
	callout_banner.add_theme_color_override("font_color", Color.WHITE)
	callout_banner.add_theme_color_override("font_outline_color", Color("#101522"))
	callout_banner.add_theme_constant_override("outline_size", 7)
	callout_banner.visible = false
	add_child(callout_banner)
	baited_banner = callout_banner

	screen_flash = ColorRect.new()
	screen_flash.name = "ScreenFlash"
	screen_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_flash.color = Color(0, 0, 0, 0)
	screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_flash)

	start_screen = Control.new()
	start_screen.name = "StartScreen"
	start_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var start_bg: ColorRect = ColorRect.new()
	start_bg.name = "Background"
	start_bg.color = START_BG_COLOR
	start_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_screen.add_child(start_bg)
	var start_panel: VBoxContainer = VBoxContainer.new()
	start_panel.name = "StartPanel"
	start_panel.set_anchors_preset(Control.PRESET_CENTER)
	start_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	start_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	start_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	start_panel.add_theme_constant_override("separation", 40)
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "Stick Battle"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 64)
	title_label.add_theme_color_override("font_color", Color("#fff4d6"))
	title_label.add_theme_color_override("font_outline_color", Color("#0c1428"))
	title_label.add_theme_constant_override("outline_size", 10)
	start_button = _make_button("StartButton", "Start", Vector2(220, 72), 34)
	start_panel.add_child(title_label)
	start_panel.add_child(start_button)
	start_screen.add_child(start_panel)
	add_child(start_screen)

	result_screen = Control.new()
	result_screen.name = "ResultScreen"
	result_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var result_bg: ColorRect = ColorRect.new()
	result_bg.name = "Background"
	result_bg.color = RESULT_BG_COLOR
	result_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_screen.add_child(result_bg)
	var result_panel: VBoxContainer = VBoxContainer.new()
	result_panel.name = "ResultPanel"
	result_panel.set_anchors_preset(Control.PRESET_CENTER)
	result_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	result_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	result_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	result_panel.add_theme_constant_override("separation", 40)
	result_label = Label.new()
	result_label.name = "ResultLabel"
	result_label.text = "Defeated on wave 1\nKills: 0"
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 36)
	result_label.add_theme_color_override("font_color", Color("#fff4d6"))
	result_label.add_theme_color_override("font_outline_color", Color("#0c1428"))
	result_label.add_theme_constant_override("outline_size", 5)
	retry_button = _make_button("RetryButton", "Retry", Vector2(180, 64), 30)
	result_panel.add_child(result_label)
	new_best_label = _make_top_label("NewBestLabel", "NEW BEST!")
	new_best_label.add_theme_font_size_override("font_size", 30)
	new_best_label.add_theme_color_override("font_color", Color("#ffd166"))
	new_best_label.add_theme_constant_override("outline_size", 5)
	new_best_label.visible = false
	best_label = _make_top_label("BestLabel", "Best: Wave 0 - 0 kills")
	best_label.add_theme_font_size_override("font_size", 26)
	best_label.add_theme_color_override("font_color", Color("#fff4d6"))
	best_label.add_theme_constant_override("outline_size", 4)
	result_panel.add_child(retry_button)
	result_screen.add_child(result_panel)
	# The best-score lines sit in their own box below the panel, so ResultLabel + RetryButton keep the
	# layout (and Retry its touch position) they had before the best score existed.
	var best_box := VBoxContainer.new()
	best_box.name = "BestBox"
	best_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	best_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	best_box.anchor_top = 0.5
	best_box.anchor_bottom = 0.5
	best_box.offset_top = 140.0
	best_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	best_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	best_box.add_theme_constant_override("separation", 10)
	best_box.add_child(new_best_label)
	best_box.add_child(best_label)
	result_screen.add_child(best_box)
	add_child(result_screen)

	confetti = Control.new()
	confetti.name = "Confetti"
	confetti.set_anchors_preset(Control.PRESET_FULL_RECT)
	confetti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(confetti)
	_confetti_x.resize(CONFETTI_POOL_SIZE)
	_confetti_y.resize(CONFETTI_POOL_SIZE)
	_confetti_vx.resize(CONFETTI_POOL_SIZE)
	_confetti_vy.resize(CONFETTI_POOL_SIZE)
	_confetti_rotation.resize(CONFETTI_POOL_SIZE)
	_confetti_spin.resize(CONFETTI_POOL_SIZE)
	_confetti_life.resize(CONFETTI_POOL_SIZE)
	for i: int in CONFETTI_POOL_SIZE:
		var piece: ColorRect = ColorRect.new()
		piece.name = "ConfettiPiece%d" % i
		piece.size = CONFETTI_PIECE_SIZE
		piece.pivot_offset = CONFETTI_PIECE_SIZE * 0.5
		piece.color = _confetti_color(i)
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		piece.visible = false
		confetti.add_child(piece)
		confetti_pieces.append(piece)

	combo_label = _make_celebration_label("ComboLabel", "COMBO ×2",
			COMBO_FONT_SIZE, COMBO_OUTLINE_SIZE, Color("#4ade80"))
	add_child(combo_label)
	milestone_label = _make_celebration_label("MilestoneLabel", "50 STRONG!",
			MILESTONE_FONT_SIZE, COMBO_OUTLINE_SIZE, Color("#ffd166"))
	add_child(milestone_label)
	frenzy_banner = _make_celebration_label("FrenzyBanner", "FRENZY!",
			64, 10, Color("#ffd166"))
	add_child(frenzy_banner)
	speed_banner = _make_celebration_label("SpeedUpBanner", "SPEED UP!",
			28, 6, Color("#4ade80"))
	add_child(speed_banner)
	incoming_banner = _make_celebration_label("IncomingBanner", "INCOMING!",
			30, 6, Color("#facc15"))
	add_child(incoming_banner)
	fork_prompt = _make_celebration_label("ForkPrompt", "CHOOSE YOUR ROAD",
			24, 5, Color("#55d6ff"))
	add_child(fork_prompt)
	# A dark outline (v6 review: the low-contrast hint text needed one).
	route_hint = _make_celebration_label("RouteHint", "", 20, 6, Color.WHITE)
	add_child(route_hint)
	kind_hint = _make_celebration_label("KindHint", "", 20, 6, Color.WHITE)
	add_child(kind_hint)

	show_screen("playing")


static func _stick_circle_coverage(px: float, py: float, cx: float, cy: float, radius: float) -> float:
	var dx: float = px - cx
	var dy: float = py - cy
	return clampf(radius + 0.5 - sqrt(dx * dx + dy * dy), 0.0, 1.0)


static func _stick_segment_coverage(px: float, py: float, ax: float, ay: float,
		bx: float, by: float, start_radius: float, end_radius: float) -> float:
	var vx: float = bx - ax
	var vy: float = by - ay
	var wx: float = px - ax
	var wy: float = py - ay
	var length_squared: float = vx * vx + vy * vy
	var t: float = 0.0
	if length_squared > 0.0:
		t = clampf((wx * vx + wy * vy) / length_squared, 0.0, 1.0)
	var dx: float = px - (ax + vx * t)
	var dy: float = py - (ay + vy * t)
	var radius: float = lerpf(start_radius, end_radius, t)
	return clampf(radius + 0.5 - sqrt(dx * dx + dy * dy), 0.0, 1.0)


static func _stick_icon_texture() -> ImageTexture:
	if _stick_icon_texture_cache != null:
		return _stick_icon_texture_cache
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var border: Color = Color("#101522")
	for y: int in 32:
		for x: int in 32:
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			# Round head, a tapered torso, and four bold limbs form the icon.
			var outer: float = _stick_circle_coverage(px, py, 16.0, 6.0, 5.0)
			var inner: float = _stick_circle_coverage(px, py, 16.0, 6.0, 3.6)
			outer = maxf(outer, _stick_segment_coverage(px, py,
					16.0, 10.5, 16.0, 21.5, 3.2, 2.2))
			inner = maxf(inner, _stick_segment_coverage(px, py,
					16.0, 10.5, 16.0, 21.5, 2.0, 1.2))
			outer = maxf(outer, _stick_segment_coverage(px, py,
					15.5, 13.0, 7.0, 19.0, 2.0, 1.6))
			inner = maxf(inner, _stick_segment_coverage(px, py,
					15.5, 13.0, 7.0, 19.0, 1.0, 0.8))
			outer = maxf(outer, _stick_segment_coverage(px, py,
					16.5, 13.0, 25.0, 19.0, 2.0, 1.6))
			inner = maxf(inner, _stick_segment_coverage(px, py,
					16.5, 13.0, 25.0, 19.0, 1.0, 0.8))
			outer = maxf(outer, _stick_segment_coverage(px, py,
					15.5, 21.0, 10.0, 29.0, 2.1, 1.8))
			inner = maxf(inner, _stick_segment_coverage(px, py,
					15.5, 21.0, 10.0, 29.0, 1.1, 0.9))
			outer = maxf(outer, _stick_segment_coverage(px, py,
					16.5, 21.0, 22.0, 29.0, 2.1, 1.8))
			inner = maxf(inner, _stick_segment_coverage(px, py,
					16.5, 21.0, 22.0, 29.0, 1.1, 0.9))
			inner = minf(inner, outer)
			if outer <= 0.0:
				continue
			var color: Color = Color(border.r, border.g, border.b, outer)
			if inner > 0.0:
				var output_alpha: float = inner + outer * (1.0 - inner)
				var border_weight: float = outer * (1.0 - inner)
				if output_alpha > 0.0:
					color = Color(
							(inner + border.r * border_weight) / output_alpha,
							(inner + border.g * border_weight) / output_alpha,
							(inner + border.b * border_weight) / output_alpha,
							output_alpha)
			image.set_pixel(x, y, color)
	_stick_icon_texture_cache = ImageTexture.create_from_image(image)
	return _stick_icon_texture_cache


static func _pip_texture(filled: bool) -> ImageTexture:
	var key: String = "filled" if filled else "empty"
	if _pip_texture_cache.has(key):
		return _pip_texture_cache[key] as ImageTexture
	var size: int = 24
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var center: float = 11.5
	var radius: float = 8.5
	for y: int in size:
		for x: int in size:
			var distance: float = sqrt(pow(float(x) + 0.5 - center, 2.0) +
					pow(float(y) + 0.5 - center, 2.0))
			var alpha: float = clampf(radius + 0.5 - distance, 0.0, 1.0) if filled \
					else clampf(1.6 - absf(distance - radius), 0.0, 1.0)
			if alpha > 0.0:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_pip_texture_cache[key] = texture
	return texture


func _make_button(button_name: String, text: String, min_size: Vector2, font_size: int) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = min_size.max(BUTTON_MIN_SIZE)
	button.pivot_offset = button.custom_minimum_size * 0.5
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color("#fffdf4"))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_outline_color", Color("#0c1428"))
	button.add_theme_constant_override("outline_size", 3)
	var fill_color: Color = START_FILL_COLOR
	var border_color: Color = START_BORDER_COLOR
	if button_name == "RetryButton":
		fill_color = RETRY_FILL_COLOR
		border_color = RETRY_BORDER_COLOR
	var normal_style: StyleBoxFlat = _make_button_style(fill_color, border_color)
	var hover_style: StyleBoxFlat = _make_button_style(fill_color.lightened(0.06), border_color)
	var pressed_style: StyleBoxFlat = _make_button_style(fill_color.darkened(0.10), border_color)
	button.add_theme_stylebox_override("normal", normal_style)
	button.add_theme_stylebox_override("hover", hover_style)
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_stylebox_override("focus", normal_style)
	if button_name == "StartButton":
		button.pressed.connect(func() -> void: start_pressed.emit())
	else:
		button.pressed.connect(func() -> void: retry_pressed.emit())
	return button


static func _make_button_style(fill_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill_color
	style.border_color = border_color
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	style.shadow_color = Color(border_color.r, border_color.g, border_color.b, 0.28)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	return style


func _make_mute_button() -> Button:
	var button: Button = Button.new()
	button.name = "MuteButton"
	button.text = "SFX"
	button.custom_minimum_size = Vector2(48, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_outline_color", Color("#101522"))
	button.add_theme_constant_override("outline_size", 2)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color("#101522")
	style.border_color = Color("#38bdf8")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_stylebox_override("focus", style)
	button.pressed.connect(_toggle_mute)
	muted = AudioServer.is_bus_mute(0)
	_update_mute_visuals(button)
	return button


func _toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	_update_mute_visuals(mute_button)


func _update_mute_visuals(button: Button) -> void:
	if button == null:
		return
	button.text = "OFF" if muted else "SFX"
	button.modulate = Color(0.62, 0.65, 0.72, 1.0) if muted else Color.WHITE


func _update_best_score() -> void:
	if _world == null or best_label == null or new_best_label == null:
		return
	var wave: int = maxi(0, _world.state.wave + 1)
	var kills: int = maxi(0, _world.state.kills)
	var signature: String = "%d:%d" % [wave, kills]
	if signature == _result_signature:
		return
	_result_signature = signature
	_load_best()
	var beaten: bool = not _best_valid or wave > best_wave \
			or (wave == best_wave and kills > best_kills)
	if beaten:
		best_wave = wave
		best_kills = kills
		_best_valid = true
		_save_best()
		new_best_label.visible = true
		_burst_confetti(40)
	else:
		new_best_label.visible = false
	best_label.text = "Best: Wave %d - %d kills" % [best_wave, best_kills]


func _load_best() -> void:
	best_wave = 0
	best_kills = 0
	_best_valid = false
	var config: ConfigFile = ConfigFile.new()
	var load_error: int = config.load(best_path)
	if load_error != OK:
		return
	var loaded_wave: int = _best_config_int(config, "wave")
	var loaded_kills: int = _best_config_int(config, "kills")
	if loaded_wave < 0 or loaded_kills < 0:
		return
	best_wave = loaded_wave
	best_kills = loaded_kills
	_best_valid = true


func _best_config_int(config: ConfigFile, key: String) -> int:
	var value: Variant = config.get_value("best", key, 0)
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			return int(value)
		TYPE_STRING:
			if value.is_valid_int():
				return int(value)
	return -1


func _save_best() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("best", "wave", best_wave)
	config.set_value("best", "kills", best_kills)
	config.save(best_path)


func _update_result() -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	result_label.text = "Defeated on wave %d\nKills: %d" % [s.wave + 1, s.kills]


func _make_celebration_label(label_name: String, text: String, font_size: int,
		outline_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	label.text = text
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 12.0
	label.offset_right = -12.0
	label.offset_top = 0.0
	label.offset_bottom = 64.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#101522"))
	label.add_theme_constant_override("outline_size", outline_size)
	label.visible = false
	return label


func _make_top_label(label_name: String, text: String) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", TOP_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color("#101522"))
	label.add_theme_constant_override("outline_size", 3)
	return label


func _make_top_backing(backing_name: String) -> PanelContainer:
	var backing: PanelContainer = PanelContainer.new()
	backing.name = backing_name
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.07, 0.72)
	style.border_color = Color("#263b5c")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	backing.add_theme_stylebox_override("panel", style)
	return backing


func _make_route_chip(node_name: String) -> Label:
	var label: Label = _make_top_label(node_name, "")
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_constant_override("outline_size", 2)
	label.custom_minimum_size = Vector2(0, 24)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.07, 0.88)
	style.border_color = Color("#ffd166")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	label.add_theme_stylebox_override("normal", style)
	return label


func _make_bar_style(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style


func _make_toast_label(label_name: String) -> Label:
	var label: Label = _make_toast_segment_label(label_name)
	label.custom_minimum_size = Vector2(0, 40)
	# Keep Label.text as the plain, testable representation. The child row
	# draws the same text so every operation retains its own colour.
	label.self_modulate = Color(1, 1, 1, 0)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "OpRow"
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	label.add_child(row)
	for i: int in MAX_GATE_PANELS:
		var segment: Label = _make_toast_segment_label("Op%d" % i)
		segment.visible = false
		row.add_child(segment)
	var after_segment: Label = _make_toast_segment_label("After")
	row.add_child(after_segment)
	return label


func _make_toast_segment_label(segment_name: String) -> Label:
	var label: Label = Label.new()
	label.name = segment_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", TOAST_FONT_SIZE)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color("#101522"))
	label.add_theme_constant_override("outline_size", TOAST_OUTLINE_SIZE)
	return label


func _update_army_pop(count: int) -> void:
	if _last_army_count >= 0:
		if count > _last_army_count:
			_trigger_army_pop(1.24, ARMY_GAIN_FLASH)
		elif count <= _last_army_count - 2:
			_trigger_army_pop(1.14, ARMY_LOSS_FLASH)
	_last_army_count = count


func _trigger_army_pop(peak: float, flash_color: Color) -> void:
	_army_pop_peak = peak
	_army_pop_remaining = ARMY_POP_SECONDS
	_army_flash_color = flash_color
	if army_backing != null:
		army_backing.pivot_offset = army_backing.size * 0.5
		army_backing.scale = Vector2.ONE * peak
	if army_style != null:
		army_style.border_color = flash_color


func _animate_effects(delta: float) -> void:
	if start_button != null:
		start_button.pivot_offset = start_button.size * 0.5
	if start_screen != null and start_screen.visible:
		if not _title_bob_ready:
			_title_base_y = title_label.position.y
			_title_bob_ready = true
		var title_position: Vector2 = title_label.position
		title_position.y = _title_base_y + sin(_idle_time * 2.2) * 4.0
		title_label.position = title_position
		if start_button != null:
			start_button.scale = Vector2.ONE * (1.0 + sin(_idle_time * 3.0) * 0.03)
	elif start_button != null:
		start_button.scale = Vector2.ONE

	if army_backing != null:
		army_backing.pivot_offset = army_backing.size * 0.5
		if _army_pop_remaining > 0.0:
			_army_pop_remaining = maxf(0.0, _army_pop_remaining - delta)
			var army_strength: float = _army_pop_remaining / ARMY_POP_SECONDS
			var army_eased: float = army_strength * army_strength
			army_backing.scale = Vector2.ONE * (1.0 + (_army_pop_peak - 1.0) * army_eased)
			if army_style != null:
				army_style.border_color = ARMY_BASE_BORDER.lerp(_army_flash_color, army_eased)
		else:
			army_backing.scale = Vector2.ONE
			if army_style != null:
				army_style.border_color = ARMY_BASE_BORDER

	if boss_fill_style != null:
		if _boss_hit_remaining > 0.0:
			_boss_hit_remaining = maxf(0.0, _boss_hit_remaining - delta)
		_apply_boss_flash()

	if callout_banner != null:
		if _callout_remaining > 0.0:
			_callout_remaining = maxf(0.0, _callout_remaining - delta)
			var callout_progress: float = clampf(1.0 - _callout_remaining / CALLOUT_SECONDS, 0.0, 1.0)
			var callout_envelope: float = 1.0 - callout_progress
			var elastic_scale: float = 1.0 + 0.28 * callout_envelope * cos(callout_progress * PI * 3.0)
			callout_banner.pivot_offset = callout_banner.size * 0.5
			callout_banner.scale = Vector2.ONE * maxf(0.75, elastic_scale)
			var callout_modulate: Color = callout_banner.modulate
			callout_modulate.a = clampf(_callout_remaining / 0.25, 0.0, 1.0)
			callout_banner.modulate = callout_modulate
			if _callout_remaining <= 0.0:
				_clear_callout()
		else:
			_clear_callout()

	if screen_flash != null and _screen_flash_remaining > 0.0:
		_screen_flash_remaining = maxf(0.0, _screen_flash_remaining - delta)
		var flash_strength: float = _screen_flash_remaining / SCREEN_FLASH_SECONDS
		var flash_color: Color = _screen_flash_color
		flash_color.a = SCREEN_FLASH_ALPHA * flash_strength
		screen_flash.color = flash_color
		if _screen_flash_remaining <= 0.0:
			_clear_screen_flash()


func _animate_blitz(delta: float) -> void:
	if streak_pips != null:
		var pip_scale: float = 1.0
		if _streak_pulse_remaining > 0.0:
			_streak_pulse_remaining = maxf(0.0, _streak_pulse_remaining - delta)
			_streak_pulse_elapsed += delta
			var pulse_progress: float = clampf(_streak_pulse_elapsed / STREAK_PULSE_SECONDS, 0.0, 1.0)
			streak_pips.pivot_offset = streak_pips.size * 0.5
			pip_scale = 1.0 + sin(pulse_progress * PI) * 0.25
		if _world != null and _world.state.frenzy_ticks > 0:
			pip_scale = 1.0 + sin(_idle_time * 8.0) * 0.08
		streak_pips.scale = Vector2.ONE * pip_scale
	if frenzy_banner != null and _frenzy_banner_remaining > 0.0:
		_frenzy_banner_remaining = maxf(0.0, _frenzy_banner_remaining - delta)
		_frenzy_banner_elapsed += delta
		var punch_progress: float = clampf(_frenzy_banner_elapsed / FRENZY_PUNCH_SECONDS, 0.0, 1.0)
		var punch_scale: float = 1.0
		if punch_progress < 1.0:
			punch_scale = lerpf(0.65, 1.35, punch_progress)
		else:
			punch_scale = lerpf(1.35, 1.0, clampf((_frenzy_banner_elapsed - FRENZY_PUNCH_SECONDS) / 0.18, 0.0, 1.0))
		frenzy_banner.pivot_offset = frenzy_banner.size * 0.5
		frenzy_banner.scale = Vector2.ONE * punch_scale
		var frenzy_tint: Color = frenzy_banner.modulate
		frenzy_tint.a = clampf(_frenzy_banner_remaining / 0.25, 0.0, 1.0)
		frenzy_banner.modulate = frenzy_tint
		if _frenzy_banner_remaining <= 0.0:
			_clear_frenzy_banner()
	if speed_banner != null and _speed_remaining > 0.0:
		_speed_remaining = maxf(0.0, _speed_remaining - delta)
		var speed_tint: Color = speed_banner.modulate
		speed_tint.a = clampf(_speed_remaining / 0.25, 0.0, 1.0)
		speed_banner.modulate = speed_tint
		if _speed_remaining <= 0.0:
			_clear_speed_banner()
	if incoming_banner != null and _incoming_remaining > 0.0:
		_incoming_remaining = maxf(0.0, _incoming_remaining - delta)
		var incoming_tint: Color = incoming_banner.modulate
		incoming_tint.a = clampf(_incoming_remaining / 0.18, 0.0, 1.0)
		incoming_banner.modulate = incoming_tint
		if _incoming_remaining <= 0.0:
			_clear_incoming_banner()


func _animate_celebrations(delta: float) -> void:
	if _combo_remaining > 0.0 and combo_label != null:
		_combo_remaining = maxf(0.0, _combo_remaining - delta)
		_combo_elapsed += delta
		var punch_progress: float = clampf(_combo_elapsed / COMBO_PUNCH_SECONDS, 0.0, 1.0)
		var punch_scale: float = 1.0
		if punch_progress < 0.5:
			punch_scale = lerpf(1.0, 1.35, punch_progress * 2.0)
		else:
			punch_scale = lerpf(1.35, 1.0, (punch_progress - 0.5) * 2.0)
		combo_label.pivot_offset = combo_label.size * 0.5
		combo_label.scale = Vector2.ONE * punch_scale
		var wiggle: float = sin(_combo_elapsed * 42.0) * deg_to_rad(4.0)
		combo_label.rotation = wiggle * (1.0 - punch_progress)
		var combo_tint: Color = combo_label.modulate
		combo_tint.a = clampf(_combo_remaining / 0.25, 0.0, 1.0)
		combo_label.modulate = combo_tint
		if _combo_remaining <= 0.0:
			_clear_combo_banner()
	if _milestone_remaining > 0.0 and milestone_label != null:
		_milestone_remaining = maxf(0.0, _milestone_remaining - delta)
		var milestone_tint: Color = milestone_label.modulate
		milestone_tint.a = clampf(_milestone_remaining / 0.25, 0.0, 1.0)
		milestone_label.modulate = milestone_tint
		if _milestone_remaining <= 0.0:
			_clear_milestone_banner()
	_animate_confetti(delta)


func _show_frenzy() -> void:
	if frenzy_banner == null:
		return
	frenzy_banner.text = "FRENZY!"
	frenzy_banner.visible = true
	frenzy_banner.pivot_offset = frenzy_banner.size * 0.5
	frenzy_banner.scale = Vector2.ONE * 0.65
	frenzy_banner.rotation = 0.0
	frenzy_banner.modulate = Color.WHITE
	_frenzy_banner_remaining = FRENZY_BANNER_SECONDS
	_frenzy_banner_elapsed = 0.0


func _clear_frenzy_banner() -> void:
	_frenzy_banner_remaining = 0.0
	_frenzy_banner_elapsed = 0.0
	if frenzy_banner == null:
		return
	frenzy_banner.visible = false
	frenzy_banner.scale = Vector2.ONE
	frenzy_banner.rotation = 0.0
	frenzy_banner.modulate = Color.WHITE


func _show_speed(speed: int) -> void:
	if speed_banner == null:
		return
	var percent: int = speed * 100 / BattleRules.MARCH_START
	speed_banner.text = "SPEED UP!  SPEED %d%%" % percent
	speed_banner.visible = true
	speed_banner.scale = Vector2.ONE
	speed_banner.modulate = Color.WHITE
	_speed_remaining = SMALL_BANNER_SECONDS


func _clear_speed_banner() -> void:
	_speed_remaining = 0.0
	if speed_banner != null:
		speed_banner.visible = false
		speed_banner.scale = Vector2.ONE
		speed_banner.modulate = Color.WHITE


func _show_baited(removed: int) -> void:
	_show_callout("BAITED! -%d" % removed, Color("#ffd166"))


func _show_incoming() -> void:
	if incoming_banner == null:
		return
	incoming_banner.text = "INCOMING!"
	incoming_banner.visible = true
	incoming_banner.scale = Vector2.ONE
	incoming_banner.modulate = Color.WHITE
	_incoming_remaining = INCOMING_SECONDS


func _clear_incoming_banner() -> void:
	_incoming_remaining = 0.0
	if incoming_banner != null:
		incoming_banner.visible = false
		incoming_banner.scale = Vector2.ONE
		incoming_banner.modulate = Color.WHITE


func _show_combo(value: int) -> void:
	if combo_label == null:
		return
	combo_label.text = _combo_text(value)
	combo_label.add_theme_color_override("font_color", _combo_color(value))
	combo_label.visible = true
	combo_label.pivot_offset = combo_label.size * 0.5
	combo_label.scale = Vector2.ONE
	combo_label.rotation = 0.0
	combo_label.modulate = Color.WHITE
	_combo_remaining = COMBO_SECONDS
	_combo_elapsed = 0.0


func _clear_combo_banner() -> void:
	_combo_remaining = 0.0
	_combo_elapsed = 0.0
	if combo_label == null:
		return
	combo_label.visible = false
	combo_label.scale = Vector2.ONE
	combo_label.rotation = 0.0
	combo_label.modulate = Color.WHITE


static func _combo_text(value: int) -> String:
	if value == 2:
		return "COMBO ×2"
	if value == 3:
		return "COMBO ×3"
	if value == 4:
		return "COMBO ×4 - UNSTOPPABLE!"
	return "COMBO ×%d - LEGENDARY!" % value


static func _combo_color(value: int) -> Color:
	if value == 2:
		return Color("#4ade80")
	if value == 3:
		return Color("#60a5fa")
	if value == 4:
		return Color("#c084fc")
	return Color("#fbbf24")


func _apply_combo_events(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "streak":
			var streak_value: int = clampi(int(event.get("streak", 0)), 0,
					BattleRules.FRENZY_STREAK - 1)
			combo = streak_value
			_streak_pulse_remaining = STREAK_PULSE_SECONDS
			_streak_pulse_elapsed = 0.0
			if streak_value >= 2:
				_show_combo(streak_value)
			else:
				_clear_combo_banner()
			continue
		# Non-blitz fixtures retain their original cosmetic combo. Blitz uses
		# only the simulation's authoritative streak events above.
		if _world.state.blitz or event_type != "gate":
			continue
		if event.has("team") and int(event["team"]) != BattleRules.ALLY:
			continue
		var op: String = String(event.get("op", ""))
		var good: bool = op == "add" or op == "mul"
		var bad: bool = op == "sub" or op == "div"
		if not good and not bad:
			continue
		var strip_id: int = int(event.get("strip", -1))
		# Per-soldier and per-panel events are one strip for combo purposes.
		# A bad panel can correct a provisional good classification, but a strip
		# never raises the combo more than once.
		if _combo_strips.has(strip_id):
			if bad and bool(_combo_strips[strip_id]):
				_combo_strips[strip_id] = false
				combo = 0
				_last_good_strip_tick = -1
				_clear_combo_banner()
			continue
		_combo_strips[strip_id] = good
		if bad:
			combo = 0
			_last_good_strip_tick = -1
			_clear_combo_banner()
			continue
		var current_tick: int = _world.state.tick
		if combo > 0 and _last_good_strip_tick >= 0 \
				and current_tick >= _last_good_strip_tick \
				and current_tick - _last_good_strip_tick <= COMBO_WINDOW_TICKS:
			combo += 1
		else:
			combo = 1
		_last_good_strip_tick = current_tick
		if combo >= 2:
			_show_combo(combo)
		else:
			_clear_combo_banner()


static func _pip_filled(streak: int, frenzy_ticks: int = 0) -> int:
	if frenzy_ticks > 0:
		return BattleRules.FRENZY_STREAK
	return clampi(streak, 0, BattleRules.FRENZY_STREAK - 1)


static func _pips_text(streak: int, frenzy_ticks: int = 0) -> String:
	var filled: int = _pip_filled(streak, frenzy_ticks)
	var text: String = ""
	for i: int in BattleRules.FRENZY_STREAK:
		text += "●" if i < filled else "○"
	return text


func _set_pip_row(streak: int, frenzy_ticks: int) -> void:
	if streak_pips == null:
		return
	if streak == _last_pip_streak and frenzy_ticks == _last_pip_frenzy:
		return
	_last_pip_streak = streak
	_last_pip_frenzy = frenzy_ticks
	var filled: int = _pip_filled(streak, frenzy_ticks)
	streak_pips.text = _pips_text(streak, frenzy_ticks)
	var pip_row: HBoxContainer = streak_pips.get_node_or_null("PipRow") as HBoxContainer
	if pip_row == null:
		return
	for i: int in mini(BattleRules.FRENZY_STREAK, pip_row.get_child_count()):
		var pip: TextureRect = pip_row.get_child(i) as TextureRect
		if pip != null:
			var lit: bool = i < filled
			pip.texture = _pip_texture(lit)
			pip.modulate = Color("#ffd166") if lit else Color("#59617a")


static func _set_visible(control: Control, value: bool) -> void:
	if control != null and control.visible != value:
		control.visible = value


func _update_clash_meter(s: BattleState) -> void:
	var enemies: int = 0
	for group: EnemyGroup in s.groups:
		if group.engaged:
			enemies += group.soldiers.size()
	var allies: int = s.allies.size()
	# v6 review: while the meter slides out after the clash, freeze the last
	# non-zero split and counts instead of snapping to a stuck "0 VS" at the
	# right edge. Only a live clash updates the bar.
	if s.clashing():
		var total: int = allies + enemies
		_clash_ratio = 0.5 if total <= 0 else clampf(float(allies) / float(total), 0.0, 1.0)
		if clash_ally_label != null:
			clash_ally_label.text = "YOU %d" % allies
		if clash_enemy_label != null:
			clash_enemy_label.text = "%d" % enemies
	var active: bool = s.clashing() and top_bar != null and top_bar.visible
	if clash_meter_slot != null:
		_set_visible(clash_meter_slot, active or _clash_slide > 0.0)
		_set_visible(clash_meter, clash_meter_slot.visible)


func _layout_clash_bar() -> void:
	if clash_bar_bg == null or clash_meter == null:
		return
	var width: float = clash_bar_bg.size.x
	if width <= 0.0:
		width = clash_meter.size.x
	if width <= 0.0:
		width = 500.0
	var split_x: float = width * _clash_ratio
	clash_left_fill.position = Vector2.ZERO
	clash_left_fill.size = Vector2(split_x, CLASH_BAR_HEIGHT)
	clash_right_fill.position = Vector2(split_x, 0.0)
	clash_right_fill.size = Vector2(maxf(0.0, width - split_x), CLASH_BAR_HEIGHT)
	clash_split.position = Vector2(clampf(split_x - 1.0, 0.0, maxf(0.0, width - 2.0)), 0.0)
	clash_split.size = Vector2(2.0, CLASH_BAR_HEIGHT)
	clash_ally_label.position = Vector2(8.0, 0.0)
	clash_ally_label.size = Vector2(maxf(0.0, width * 0.45), 20.0)
	clash_enemy_label.position = Vector2(width * 0.55, 0.0)
	clash_enemy_label.size = Vector2(maxf(0.0, width * 0.45), 20.0)
	clash_vs_label.size = Vector2(36.0, 28.0)
	clash_vs_label.position = Vector2(clampf(split_x - 18.0, 0.0, maxf(0.0, width - 36.0)), 20.0)


func _animate_clash(delta: float) -> void:
	var target: float = 1.0 if _world != null and _world.state.clashing() \
			and top_bar != null and top_bar.visible else 0.0
	if _clash_slide < target:
		_clash_slide = minf(1.0, _clash_slide + delta * CLASH_SLIDE_SPEED)
	elif _clash_slide > target:
		_clash_slide = maxf(0.0, _clash_slide - delta * CLASH_SLIDE_SPEED)
	var active: bool = target > 0.0 or _clash_slide > 0.0
	if clash_meter_slot != null:
		_set_visible(clash_meter_slot, active and top_bar != null and top_bar.visible)
		_set_visible(clash_meter, clash_meter_slot.visible)
		clash_meter.offset_top = (1.0 - _clash_slide) * CLASH_METER_HEIGHT
		clash_meter.offset_bottom = clash_meter.offset_top + CLASH_METER_HEIGHT
		clash_meter.modulate = Color(1.0, 1.0, 1.0, _clash_slide)
	if not active:
		_clear_merge()


func _animate_crossroads(_delta: float) -> void:
	if _world != null:
		_expire_crossroads_ticks(_world.state.tick)


func _expire_crossroads_ticks(tick: int) -> void:
	if _merge_until_tick >= 0 and tick >= _merge_until_tick:
		_clear_merge()
	if _fork_until_tick >= 0 and tick >= _fork_until_tick:
		_clear_fork_prompt()
	if _route_hint_until_tick >= 0 and tick >= _route_hint_until_tick:
		_clear_route_hint()


func _crossroads_tick() -> int:
	return _world.state.tick if _world != null else 0


func _update_route_chips(s: BattleState) -> void:
	if next_route_chip == null or wave_route_chip == null or route_chip_row == null:
		return
	var playing: bool = top_bar != null and top_bar.visible
	var show_next: bool = playing and s.route >= 0 and s.route < BattleRules.ROUTE_NAMES.size()
	var show_wave: bool = playing and s.wave_route >= 0 and s.wave_route < BattleRules.ROUTE_NAMES.size()
	_set_visible(next_route_chip, show_next)
	_set_visible(wave_route_chip, show_wave)
	if show_next:
		next_route_chip.text = "NEXT: %s" % _route_label(s.route)
	if show_wave:
		wave_route_chip.text = _route_label(s.wave_route)
	_set_visible(route_chip_row, show_next or show_wave)


static func _route_label(route: int) -> String:
	if route < 0 or route >= BattleRules.ROUTE_NAMES.size():
		return "ROAD"
	return BattleRules.ROUTE_NAMES[route].to_upper()


static func _route_hint_text(route: int) -> String:
	if route < 0 or route >= ROUTE_HINTS.size():
		return ""
	return ROUTE_HINTS[route]


static func _route_color(route: int) -> Color:
	match route:
		BattleRules.SAFE:
			return Color("#4ade80")
		BattleRules.RICH:
			return Color("#ffd166")
		BattleRules.ARMORY:
			return Color("#60a5fa")
		BattleRules.AMBUSH:
			return Color("#ff6b6b")
		BattleRules.BOUNTY:
			return Color("#fbbf24")
	return Color.WHITE


func _update_blitz_state(s: BattleState) -> void:
	var show_blitz: bool = s.blitz and top_bar != null and top_bar.visible
	if blitz_cluster != null:
		_set_visible(blitz_cluster, show_blitz)
	if streak_pips != null:
		_set_visible(streak_pips, show_blitz)
		_set_pip_row(s.streak, s.frenzy_ticks)
	if frenzy_bar != null:
		_set_visible(frenzy_bar, show_blitz and s.frenzy_ticks > 0)
		if frenzy_bar.visible:
			frenzy_bar.value = clampf(float(s.frenzy_ticks) / float(BattleRules.FRENZY_TICKS), 0.0, 1.0)


func _apply_blitz_events(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "streak" and streak_pips != null and s.blitz:
			_set_pip_row(int(event.get("streak", s.streak)), s.frenzy_ticks)
		elif event_type == "frenzy":
			combo = 0
			_clear_combo_banner()
			_show_frenzy()
			_set_pip_row(0, BattleRules.FRENZY_TICKS)
			# The event is a useful fallback for a view refreshed before the
			# simulation state is copied; subsequent refreshes use state.
			if frenzy_bar != null and s.frenzy_ticks <= 0:
				frenzy_bar.visible = s.blitz and top_bar != null and top_bar.visible
				frenzy_bar.value = clampf(float(event.get("ticks", BattleRules.FRENZY_TICKS)) /
						float(BattleRules.FRENZY_TICKS), 0.0, 1.0)
		elif event_type == "frenzy_end":
			_clear_frenzy_banner()
			_set_pip_row(s.streak, 0)
			if frenzy_bar != null:
				frenzy_bar.visible = false
		elif event_type == "wave_start":
			var speed: int = s.march_speed
			if _last_wave_speed >= 0 and speed > _last_wave_speed:
				_show_speed(speed)
			_last_wave_speed = speed
		elif event_type == "gate_sabotage":
			_show_baited(maxi(0, int(event.get("removed", 0))))
		elif event_type == "shell_aim":
			var event_tick: int = int(event.get("tick", s.tick))
			if _last_incoming_tick >= 0 and event_tick >= _last_incoming_tick \
					and event_tick - _last_incoming_tick < INCOMING_INTERVAL_TICKS:
				continue
			_last_incoming_tick = event_tick
			_show_incoming()


func _check_milestones(count: int) -> void:
	var reached: int = 0
	for threshold: int in MILESTONE_VALUES:
		if count >= threshold and not milestones_hit.has(threshold):
			milestones_hit.append(threshold)
			reached = threshold
	if reached > 0:
		_show_milestone(reached)


func _show_milestone(threshold: int) -> void:
	if milestone_label == null:
		return
	milestone_label.text = _milestone_text(threshold)
	milestone_label.add_theme_color_override("font_color", Color("#ffd166"))
	milestone_label.visible = true
	milestone_label.pivot_offset = milestone_label.size * 0.5
	milestone_label.scale = Vector2.ONE
	milestone_label.rotation = 0.0
	milestone_label.modulate = Color.WHITE
	_milestone_remaining = MILESTONE_SECONDS
	_burst_confetti(CONFETTI_POOL_SIZE)


func _clear_milestone_banner() -> void:
	_milestone_remaining = 0.0
	if milestone_label == null:
		return
	milestone_label.visible = false
	milestone_label.scale = Vector2.ONE
	milestone_label.rotation = 0.0
	milestone_label.modulate = Color.WHITE


static func _milestone_text(threshold: int) -> String:
	match threshold:
		50:
			return "50 STRONG!"
		100:
			return "100 STRONG!"
		250:
			return "250 - A REAL ARMY!"
		500:
			return "500 - UNSTOPPABLE HORDE!"
		1000:
			return "1000 - MAXIMUM ARMY!"
	return "%d STRONG!" % threshold


func _apply_confetti_events(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		if String(event.get("type", "")) == "wave_cleared":
			_burst_confetti(30)


static func _confetti_color(index: int) -> Color:
	match index % 5:
		0:
			return Color("#ff3b3b")
		1:
			return Color("#ffd166")
		2:
			return Color("#4ade80")
		3:
			return Color("#60a5fa")
	return Color("#c084fc")


func _burst_confetti(requested_count: int) -> void:
	if confetti == null:
		return
	_clear_confetti()
	var count: int = clampi(requested_count, 0, CONFETTI_POOL_SIZE)
	if count == 0:
		return
	_confetti_seed = (0x9E3779B9 + _confetti_bursts * 1013904223) & 0xFFFFFFFF
	_confetti_bursts += 1
	var viewport_size: Vector2 = _confetti_viewport_size()
	var center_x: float = viewport_size.x * 0.5
	for i: int in count:
		var piece: ColorRect = confetti_pieces[i]
		_confetti_x[i] = center_x + float(_confetti_random() % 121) - 60.0
		_confetti_y[i] = -CONFETTI_PIECE_SIZE.y
		_confetti_vx[i] = float(_confetti_random() % 701 - 350)
		_confetti_vy[i] = float(-520 + _confetti_random() % 281)
		_confetti_rotation[i] = float(_confetti_random() % 360) * PI / 180.0
		_confetti_spin[i] = float(_confetti_random() % 1081 - 540) * PI / 180.0
		_confetti_life[i] = CONFETTI_LIFETIME
		piece.position = Vector2(_confetti_x[i], _confetti_y[i])
		piece.rotation = _confetti_rotation[i]
		piece.modulate = Color.WHITE
		piece.color = _confetti_color(i)
		piece.visible = true
	_confetti_active = count


func _confetti_random() -> int:
	_confetti_seed = (_confetti_seed * 1664525 + 1013904223) & 0xFFFFFFFF
	return _confetti_seed


func _confetti_viewport_size() -> Vector2:
	var viewport: Viewport = get_viewport()
	if viewport != null:
		var visible_size: Vector2 = viewport.get_visible_rect().size
		if visible_size.x > 0.0 and visible_size.y > 0.0:
			return visible_size
	return Vector2(540, 960)


func _animate_confetti(delta: float) -> void:
	if _confetti_active <= 0:
		return
	var any_active: bool = false
	for i: int in _confetti_active:
		var piece: ColorRect = confetti_pieces[i]
		_confetti_life[i] = maxf(0.0, _confetti_life[i] - delta)
		if _confetti_life[i] <= 0.0:
			piece.visible = false
			continue
		any_active = true
		_confetti_vy[i] += CONFETTI_GRAVITY * delta
		_confetti_x[i] += _confetti_vx[i] * delta
		_confetti_y[i] += _confetti_vy[i] * delta
		_confetti_rotation[i] += _confetti_spin[i] * delta
		piece.position = Vector2(_confetti_x[i], _confetti_y[i])
		piece.rotation = _confetti_rotation[i]
		var tint: Color = piece.modulate
		tint.a = clampf(_confetti_life[i] / CONFETTI_LIFETIME, 0.0, 1.0)
		piece.modulate = tint
	if not any_active:
		_confetti_active = 0


func _clear_confetti() -> void:
	_confetti_active = 0
	for piece: ColorRect in confetti_pieces:
		piece.visible = false


func _reset_effects() -> void:
	_clear_crossroads_effects()
	_army_pop_remaining = 0.0
	_army_pop_peak = 1.0
	if army_backing != null:
		army_backing.scale = Vector2.ONE
		army_backing.pivot_offset = army_backing.size * 0.5
	if army_style != null:
		army_style.border_color = ARMY_BASE_BORDER
	_boss_hit_remaining = 0.0
	if boss_fill_style != null:
		boss_fill_style.bg_color = BOSS_FILL_COLOR
	_clear_callout()
	_clear_screen_flash()
	combo = 0
	_last_good_strip_tick = -1
	_combo_strips.clear()
	_clear_combo_banner()
	milestones_hit.clear()
	_clear_milestone_banner()
	_streak_pulse_remaining = 0.0
	_streak_pulse_elapsed = 0.0
	_clear_frenzy_banner()
	_clear_speed_banner()
	_clear_incoming_banner()
	_last_wave_speed = -1
	_last_incoming_tick = -1
	if blitz_cluster != null:
		blitz_cluster.visible = false
	_clear_confetti()
	_confetti_bursts = 0
	_result_signature = ""
	_best_valid = false
	best_wave = 0
	best_kills = 0
	if new_best_label != null:
		new_best_label.visible = false
	if best_label != null:
		best_label.text = "Best: Wave 0 - 0 kills"


func _clear_callout() -> void:
	_callout_remaining = 0.0
	if callout_banner == null:
		return
	callout_banner.visible = false
	callout_banner.scale = Vector2.ONE
	callout_banner.modulate = Color.WHITE


func _clear_screen_flash() -> void:
	_screen_flash_remaining = 0.0
	if screen_flash != null:
		screen_flash.color = Color(0, 0, 0, 0)


func _trigger_screen_flash(flash_color: Color) -> void:
	_screen_flash_color = flash_color
	_screen_flash_remaining = SCREEN_FLASH_SECONDS
	if screen_flash != null:
		var initial_color: Color = flash_color
		initial_color.a = SCREEN_FLASH_ALPHA
		screen_flash.color = initial_color


func _apply_boss_flash() -> void:
	if boss_fill_style == null:
		return
	var strength: float = clampf(_boss_hit_remaining / BOSS_HIT_SECONDS, 0.0, 1.0)
	boss_fill_style.bg_color = BOSS_FILL_COLOR.lerp(BOSS_HIT_COLOR, strength)


static func _weapon_color(weapon_index: int) -> Color:
	if weapon_index == BattleRules.RAPID:
		return Color("#4ade80")
	if weapon_index == BattleRules.SPREAD:
		return Color("#60a5fa")
	if weapon_index == BattleRules.HEAVY:
		return Color("#fb923c")
	if weapon_index == BattleRules.LASER:
		return Color("#22d3ee")
	if weapon_index == BattleRules.ROCKET:
		return Color("#fb7185")
	return Color("#55d6ff")


func _show_callout(text: String, color: Color) -> void:
	if callout_banner == null:
		return
	callout_banner.text = text
	callout_banner.add_theme_color_override("font_color", color)
	callout_banner.visible = true
	callout_banner.pivot_offset = callout_banner.size * 0.5
	callout_banner.scale = Vector2.ONE * 1.28
	callout_banner.modulate = Color.WHITE
	_callout_remaining = CALLOUT_SECONDS


static func _pickup_callout(weapon_index: int) -> String:
	if weapon_index == BattleRules.RAPID:
		return "RAPID FIRE!"
	if weapon_index == BattleRules.SPREAD:
		return "SPREAD SHOT!"
	if weapon_index == BattleRules.HEAVY:
		return "HEAVY CANNON!"
	if weapon_index == BattleRules.LASER:
		return "LASER PIERCE!"
	if weapon_index == BattleRules.ROCKET:
		return "ROCKET SPLASH!"
	return "WEAPON!"


func _apply_callout_events(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "pickup":
			if bool(event.get("taken", false)):
				var weapon_index: int = int(event.get("weapon", BattleRules.RIFLE))
				_show_callout(_pickup_callout(weapon_index), _weapon_color(weapon_index))
		elif event_type == "wave_start":
			var wave: int = int(event.get("wave", -1))
			if wave > 0:
				_show_callout("WAVE %d" % (wave + 1), Color("#ffd166"))
		elif event_type == "wave_cleared":
			_show_callout("WAVE CLEAR!", Color("#4ade80"))


func _reset_kind_hints() -> void:
	_kind_hint_queue.clear()
	_kind_hint_until_tick = -1
	_seen_kinds.resize(BattleRules.KIND_SIZE.size())
	_seen_kinds.fill(0)
	_hide_kind_hint()


func _hide_kind_hint() -> void:
	_kind_hint_until_tick = -1
	if kind_hint != null:
		kind_hint.visible = false


## ADR-0023: teach each new enemy once per run. The small queue prevents a
## bomber and shield arriving together from overwriting one another's hint.
func _apply_kind_hints() -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	if _kind_hint_until_tick >= 0 and s.tick >= _kind_hint_until_tick:
		_hide_kind_hint()
	if not top_bar.visible:
		_hide_kind_hint()
		return
	var should_scan: bool = _seen_kinds[BattleRules.SHIELD] == 0 \
			or _seen_kinds[BattleRules.BOMBER] == 0
	if should_scan:
		for group: EnemyGroup in s.groups:
			var kinds: PackedInt32Array = group.soldiers.kind
			for i: int in kinds.size():
				_queue_kind_hint(kinds[i])
		# At wave start the kind can still be only in pending wave events.
		if s.wave_tick <= 1:
			for pending: Dictionary in s.pending:
				if String(pending.get("kind", "")) != "group":
					continue
				var kind: int = BattleRules.KIND_NAMES.find(String(pending.get("enemy", "grunt")))
				_queue_kind_hint(kind)
	if _kind_hint_until_tick < 0 and not _kind_hint_queue.is_empty():
		var next_kind: int = _kind_hint_queue[0]
		_kind_hint_queue.remove_at(0)
		_show_kind_hint(next_kind)


func _queue_kind_hint(kind: int) -> void:
	if kind != BattleRules.SHIELD and kind != BattleRules.BOMBER:
		return
	if _seen_kinds[kind] != 0:
		return
	_seen_kinds[kind] = 1
	_kind_hint_queue.append(kind)


func _show_kind_hint(kind: int) -> void:
	if kind_hint == null or _world == null:
		return
	var text: String = ""
	var color: Color = Color.WHITE
	if kind == BattleRules.BOMBER:
		text = KIND_BOMBER_HINT
		color = Color("#fb923c")
	elif kind == BattleRules.SHIELD:
		text = KIND_SHIELD_HINT
		color = Color("#67e8f9")
	else:
		return
	_clear_route_hint()
	_clear_fork_prompt()
	kind_hint.text = text
	kind_hint.add_theme_color_override("font_color", color)
	kind_hint.modulate = Color.WHITE
	kind_hint.visible = true
	_kind_hint_until_tick = _world.state.tick + KIND_HINT_TICKS


func _apply_crossroads_events(events: Array[Dictionary], was_clashing: bool) -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	var clash_banner_shown: bool = false
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "engage":
			if s.blitz and not was_clashing and not clash_banner_shown:
				_show_callout("HOLD THE LINE!", Color("#ff8a5b"))
				clash_banner_shown = true
		elif event_type == "merge":
			# Merge is emitted only by the clash subsystem. Keep this small line
			# out of the big callout lane, even when several merges arrive together.
			_accumulate_merge(maxi(0, int(event.get("count", 0))),
					int(event.get("tick", s.tick)))
		elif event_type == "fork_spawn":
			_show_fork_prompt()
		elif event_type == "route":
			_show_route(int(event.get("route", -1)))
		elif event_type == "bounty":
			_show_bounty(maxi(0, int(event.get("allies", 0))))


func _accumulate_merge(count: int, event_tick: int) -> void:
	if count <= 0 or merge_banner == null:
		return
	var now: int = event_tick
	if now < 0:
		now = _world.state.tick if _world != null else 0
	if _merge_window_start_tick < 0 or now < _merge_window_start_tick \
			or now - _merge_window_start_tick > MERGE_WINDOW_TICKS:
		_merge_count = 0
		_merge_window_start_tick = now
	_merge_count += count
	_merge_until_tick = now + MERGE_LINE_TICKS
	merge_banner.text = "+%d JOIN THE FIGHT" % _merge_count
	merge_banner.visible = true
	merge_banner.modulate = Color.WHITE


func _clear_merge() -> void:
	_merge_count = 0
	_merge_window_start_tick = -1
	_merge_until_tick = -1
	if merge_banner != null:
		merge_banner.visible = false


func _show_fork_prompt() -> void:
	if fork_prompt == null:
		return
	_clear_route_hint()
	fork_prompt.text = "CHOOSE YOUR ROAD"
	fork_prompt.visible = true
	fork_prompt.modulate = Color.WHITE
	_fork_until_tick = _crossroads_tick() + FORK_PROMPT_TICKS


func _clear_fork_prompt() -> void:
	_fork_until_tick = -1
	if fork_prompt != null:
		fork_prompt.visible = false


func _show_route(route: int) -> void:
	var hint: String = _route_hint_text(route)
	if hint.is_empty():
		return
	_clear_fork_prompt()
	_show_callout("%s ROAD!" % _route_label(route), _route_color(route))
	if route_hint != null:
		route_hint.text = hint
		route_hint.add_theme_color_override("font_color", _route_color(route))
		route_hint.visible = true
		route_hint.modulate = Color.WHITE
	_route_hint_until_tick = _crossroads_tick() + ROUTE_HINT_TICKS


func _clear_route_hint() -> void:
	_route_hint_until_tick = -1
	if route_hint != null:
		route_hint.visible = false


func _show_bounty(allies: int) -> void:
	_clear_route_hint()
	_show_callout("BOUNTY! +%d" % allies, Color("#ffd166"))


func _clear_crossroads_effects() -> void:
	_clash_slide = 0.0
	_clash_active = false
	if clash_meter_slot != null:
		clash_meter_slot.visible = false
	if clash_meter != null:
		clash_meter.visible = false
	_clear_merge()
	_clear_fork_prompt()
	_clear_route_hint()
	if route_chip_row != null:
		route_chip_row.visible = false
	if next_route_chip != null:
		next_route_chip.visible = false
	if wave_route_chip != null:
		wave_route_chip.visible = false


func _apply_screen_flash_events(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "gate":
			if event.has("team") and int(event["team"]) != BattleRules.ALLY:
				continue
			var op: String = String(event.get("op", ""))
			var flash_color: Color = Color("#ff3b3b")
			if op == "mul":
				flash_color = Color("#55d6ff")
			elif op == "add":
				flash_color = Color("#4ade80")
			_trigger_screen_flash(flash_color)
		elif event_type == "pickup" and bool(event.get("taken", false)):
			var weapon_index: int = int(event.get("weapon", BattleRules.RIFLE))
			_trigger_screen_flash(_weapon_color(weapon_index))


func _update_boss_bar(s: BattleState) -> void:
	var total_hp: int = 0
	var total_max_hp: int = 0
	for group: EnemyGroup in s.groups:
		if group.kind != BattleRules.BOSS and not group.mixed:
			continue
		var soldiers: Troops = group.soldiers
		for i: int in soldiers.size():
			var hp: int = soldiers.hp[i]
			# ADR-0022: a merged group mixes kinds; only boss soldiers fill the bar.
			if hp <= 0 or soldiers.kind[i] != BattleRules.BOSS:
				continue
			total_hp += hp
			total_max_hp += BattleRules.kind_hp(BattleRules.BOSS, group.wave)
	if _last_boss_hp >= 0 and total_hp < _last_boss_hp:
		_boss_hit_remaining = BOSS_HIT_SECONDS
	_apply_boss_flash()
	_set_visible(boss_bar, total_max_hp > 0)
	if total_max_hp > 0:
		boss_bar.value = clampf(float(total_hp) / float(total_max_hp), 0.0, 1.0)
		if total_hp != _last_boss_hp or total_max_hp != _last_boss_max_hp:
			boss_label.text = "BOSS %d / %d" % [total_hp, total_max_hp]
	_last_boss_max_hp = total_max_hp
	_last_boss_hp = total_hp


func _apply_gate_events(events: Array[Dictionary]) -> void:
	for event: Dictionary in events:
		if String(event.get("type", "")) != "gate":
			continue
		if event.has("team") and int(event["team"]) != BattleRules.ALLY:
			continue
		if bool(event.get("shattered", false)):
			continue
		var op: String = String(event.get("op", ""))
		var n: int = int(event.get("n", 0))
		var after: int = int(event.get("after", _world.state.allies.size()))
		var strip_id: int = int(event.get("strip", -1))
		var panel_id: int = int(event.get("panel", 0))
		var toast_index: int = _find_toast(strip_id)
		if toast_index < 0:
			toast_index = _push_toast(strip_id)
		_update_toast(toast_index, panel_id, op, n, after)


static func _op_text(op: String, n: int) -> String:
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


static func _op_color(op: String) -> Color:
	match op:
		"add":
			return Color("#4ade80")
		"mul":
			return Color("#60a5fa")
		"sub":
			return Color("#f87171")
		"div":
			return Color("#fb923c")
	return Color.WHITE


func _find_toast(strip_id: int) -> int:
	for i: int in _toast_count:
		if _toast_strips[i] == strip_id:
			return i
	return -1


func _push_toast(strip_id: int) -> int:
	if _toast_count < MAX_TOASTS:
		_toast_count += 1
	for i: int in range(_toast_count - 1, 0, -1):
		_copy_toast(i - 1, i)
	_toast_strips[0] = strip_id
	_toast_panels[0] = {}
	_toast_after[0] = 0
	_toast_remaining[0] = TOAST_SECONDS
	_toast_ticks[0] = _world.state.tick
	_toast_colors[0] = Color.WHITE
	_toast_labels[0].text = ""
	return 0


func _update_toast(toast_index: int, panel_id: int, op: String, n: int, after: int) -> void:
	var panels: Dictionary = _toast_panels[toast_index]
	panels[panel_id] = {"text": _op_text(op, n), "op": op}
	_toast_panels[toast_index] = panels
	_toast_after[toast_index] = after
	_toast_remaining[toast_index] = TOAST_SECONDS
	_toast_ticks[toast_index] = _world.state.tick
	_toast_colors[toast_index] = _op_color(op)
	_set_toast_text(toast_index, panels, after)
	_sync_toasts()


func _set_toast_text(toast_index: int, panels: Dictionary, after: int) -> void:
	var label: Label = _toast_labels[toast_index]
	label.text = _format_toast(panels, after)
	var row: HBoxContainer = label.get_node("OpRow") as HBoxContainer
	var panel_ids: Array[int] = _sorted_panel_ids(panels)
	for i: int in MAX_GATE_PANELS:
		var segment: Label = row.get_child(i) as Label
		if i < panel_ids.size():
			var panel: Dictionary = panels[panel_ids[i]]
			var op: String = String(panel["op"])
			segment.text = String(panel["text"])
			segment.add_theme_font_size_override("font_size", TOAST_FONT_SIZE)
			if op == "div":
				segment.add_theme_font_size_override("font_size", TOAST_DIV_FONT_SIZE)
			segment.add_theme_color_override("font_color", _op_color(op))
			segment.visible = true
		else:
			segment.visible = false
	var after_segment: Label = row.get_child(MAX_GATE_PANELS) as Label
	after_segment.text = "= %d" % after
	after_segment.add_theme_color_override("font_color", Color.WHITE)


func _sorted_panel_ids(panels: Dictionary) -> Array[int]:
	var panel_ids: Array[int] = []
	for panel_key: Variant in panels.keys():
		panel_ids.append(int(panel_key))
	panel_ids.sort()
	return panel_ids


func _format_toast(panels: Dictionary, after: int) -> String:
	var parts: Array[String] = []
	for panel_id: int in _sorted_panel_ids(panels):
		var panel: Dictionary = panels[panel_id]
		parts.append(String(panel["text"]))
	parts.append("= %d" % after)
	return " ".join(parts)


func _copy_toast(from_index: int, to_index: int) -> void:
	_toast_strips[to_index] = _toast_strips[from_index]
	var panels: Dictionary = _toast_panels[from_index]
	_toast_panels[to_index] = panels.duplicate(true)
	_toast_after[to_index] = _toast_after[from_index]
	_toast_remaining[to_index] = _toast_remaining[from_index]
	_toast_ticks[to_index] = _toast_ticks[from_index]
	_toast_colors[to_index] = _toast_colors[from_index]
	_set_toast_text(to_index, _toast_panels[to_index], _toast_after[to_index])


func _sync_toasts() -> void:
	if gate_toast_stack == null:
		return
	for i: int in _toast_labels.size():
		var label: Label = _toast_labels[i]
		label.visible = i < _toast_count
		if i < _toast_count:
			label.add_theme_color_override("font_color", _toast_colors[i])
	gate_toast_stack.visible = _toast_count > 0


func _clear_toasts() -> void:
	_toast_count = 0
	_sync_toasts()


func _expire_toasts() -> void:
	if _toast_count == 0:
		return
	var write_index: int = 0
	var current_tick: int = 0
	if _world != null:
		current_tick = _world.state.tick
	for read_index: int in _toast_count:
		var expired: bool = _toast_remaining[read_index] <= 0.0
		if _world != null and current_tick - _toast_ticks[read_index] >= TOAST_TICKS:
			expired = true
		if expired:
			continue
		if write_index != read_index:
			_copy_toast(read_index, write_index)
		write_index += 1
	if write_index != _toast_count:
		_toast_count = write_index
		_sync_toasts()


func _layout_safe_area() -> void:
	var viewport_size: Vector2 = Vector2(540, 960)
	var viewport: Viewport = get_viewport()
	if viewport != null:
		var visible_size: Vector2 = viewport.get_visible_rect().size
		if visible_size.x > 0.0 and visible_size.y > 0.0:
			viewport_size = visible_size
	var viewport_rect: Rect2i = Rect2i(Vector2i.ZERO,
			Vector2i(int(viewport_size.x), int(viewport_size.y)))
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		safe = viewport_rect
	else:
		# Desktop safe areas can be larger than the actual game viewport.
		var clipped: Rect2i = safe.intersection(viewport_rect)
		if clipped.size.x > 0 and clipped.size.y > 0:
			safe = clipped
	var left: int = safe.position.x + 12
	var right: int = maxi(left + 1, safe.position.x + safe.size.x - 12)
	var top: int = safe.position.y + 8
	var content_height: float = top_bar.get_combined_minimum_size().y
	var auxiliary_visible: bool = (fork_prompt != null and fork_prompt.visible) \
			or (route_hint != null and route_hint.visible) \
			or (kind_hint != null and kind_hint.visible)
	var clash_width: float = 0.0
	if clash_bar_bg != null and clash_meter != null:
		clash_width = clash_bar_bg.size.x
		if clash_width <= 0.0:
			clash_width = clash_meter.size.x
		if clash_width <= 0.0:
			clash_width = 500.0
	if _layout_ready and viewport_size == _layout_viewport_size and safe == _layout_safe_rect \
			and is_equal_approx(content_height, _layout_content_height) \
			and auxiliary_visible == _layout_auxiliary and is_equal_approx(_clash_ratio, _layout_clash_ratio) \
			and is_equal_approx(clash_width, _layout_clash_width):
		return
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = float(left)
	# TOP_WIDE's right anchor is the viewport's right edge.
	top_bar.offset_right = float(right - int(viewport_size.x))
	top_bar.offset_top = float(top)
	top_bar.offset_bottom = float(top) + TOP_BAR_HEIGHT
	# The top bar grows only while route chips or the clash meter are visible.
	# Keep the original lanes at their old positions when those rows are absent.
	var message_top: float = maxf(float(top) + TOP_BAR_HEIGHT + 4.0,
			float(top) + content_height + 4.0)
	# v6 review: the callout banner owns the upper lane right below the top bar
	# (and the clash meter inside it), so HOLD THE LINE! / RICH ROAD! never
	# cover the fork signs or the front gates; the combo lane moves below it.
	if callout_banner != null:
		callout_banner.offset_left = float(left)
		callout_banner.offset_right = float(right - int(viewport_size.x))
		callout_banner.offset_top = message_top + 4.0
		callout_banner.offset_bottom = callout_banner.offset_top + 48.0
	if combo_label != null:
		combo_label.offset_left = float(left)
		combo_label.offset_right = float(right - int(viewport_size.x))
		combo_label.offset_top = message_top + 52.0
		combo_label.offset_bottom = message_top + 172.0
	# Fork/route hints share the small auxiliary row. SPEED UP and every lower
	# banner move down together when that row is occupied, so no lanes overlap.
	var auxiliary_shift: float = AUX_BANNER_HEIGHT if auxiliary_visible else 0.0
	for banner: Label in [frenzy_banner, speed_banner, incoming_banner, fork_prompt, route_hint, kind_hint]:
		if banner != null:
			banner.offset_left = float(left)
			banner.offset_right = float(right - int(viewport_size.x))
	if speed_banner != null:
		speed_banner.offset_top = message_top + 192.0 + auxiliary_shift
		speed_banner.offset_bottom = speed_banner.offset_top + 32.0
	if frenzy_banner != null:
		frenzy_banner.offset_top = message_top + 228.0 + auxiliary_shift
		frenzy_banner.offset_bottom = frenzy_banner.offset_top + 72.0
	if incoming_banner != null:
		incoming_banner.offset_top = message_top + 304.0 + auxiliary_shift
		incoming_banner.offset_bottom = incoming_banner.offset_top + 32.0
	if milestone_label != null:
		milestone_label.offset_left = float(left)
		milestone_label.offset_right = float(right - int(viewport_size.x))
		milestone_label.offset_top = message_top + 344.0 + auxiliary_shift
		milestone_label.offset_bottom = milestone_label.offset_top + 100.0
	if fork_prompt != null:
		fork_prompt.offset_top = message_top + 192.0
		fork_prompt.offset_bottom = fork_prompt.offset_top + 32.0
	if route_hint != null:
		route_hint.offset_top = message_top + 192.0
		route_hint.offset_bottom = route_hint.offset_top + 32.0
	if kind_hint != null:
		kind_hint.offset_top = message_top + 192.0
		kind_hint.offset_bottom = kind_hint.offset_top + 40.0
	_layout_viewport_size = viewport_size
	_layout_safe_rect = safe
	_layout_content_height = content_height
	_layout_auxiliary = auxiliary_visible
	_layout_clash_ratio = _clash_ratio
	_layout_clash_width = clash_width
	_layout_ready = true
	_layout_clash_bar()
