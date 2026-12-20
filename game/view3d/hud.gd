class_name Hud extends CanvasLayer
## Top bar and start/result screens (contract "View"). Read-only: every displayed
## number comes from the bound BattleState. Never mutates state.

signal start_pressed
signal retry_pressed

const BUTTON_MIN_SIZE: Vector2 = Vector2(120, 56)

var _world: BattleWorld
var top_bar: HBoxContainer
var wave_label: Label
var kills_label: Label
var start_screen: Control
var title_label: Label
var start_button: Button
var result_screen: Control
var result_label: Label
var retry_button: Button


func _init() -> void:
	_build()


func _ready() -> void:
	_layout_safe_area()


func bind(world: BattleWorld) -> void:
	_world = world
	refresh([])


func refresh(_events: Array[Dictionary]) -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	wave_label.text = "Wave %d" % (s.wave + 1)
	kills_label.text = "Kills %d" % s.kills
	if result_screen.visible:
		_update_result()


func show_screen(screen: String) -> void:
	start_screen.visible = screen == "start"
	result_screen.visible = screen == "result"
	top_bar.visible = screen == "playing"
	if screen == "result":
		_update_result()


func _build() -> void:
	layer = 1
	top_bar = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 8)
	wave_label = _make_top_label("WaveLabel", "Wave 1")
	var wave_backing: PanelContainer = _make_top_backing("WaveBacking")
	wave_backing.add_child(wave_label)
	top_bar.add_child(wave_backing)
	var spacer: Control = Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)
	kills_label = _make_top_label("KillsLabel", "Kills 0")
	var kills_backing: PanelContainer = _make_top_backing("KillsBacking")
	kills_backing.add_child(kills_label)
	top_bar.add_child(kills_backing)
	add_child(top_bar)

	start_screen = Control.new()
	start_screen.name = "StartScreen"
	start_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var start_bg := ColorRect.new()
	start_bg.name = "Background"
	start_bg.color = Color(0.04, 0.05, 0.10, 0.88)
	start_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	start_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_screen.add_child(start_bg)
	var start_panel := VBoxContainer.new()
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
	start_button = _make_button("StartButton", "Start", Vector2(220, 72), 34)
	start_panel.add_child(title_label)
	start_panel.add_child(start_button)
	start_screen.add_child(start_panel)
	add_child(start_screen)

	result_screen = Control.new()
	result_screen.name = "ResultScreen"
	result_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var result_bg := ColorRect.new()
	result_bg.name = "Background"
	result_bg.color = Color(0.10, 0.04, 0.04, 0.88)
	result_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_screen.add_child(result_bg)
	var result_panel := VBoxContainer.new()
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
	retry_button = _make_button("RetryButton", "Retry", Vector2(180, 64), 30)
	result_panel.add_child(result_label)
	result_panel.add_child(retry_button)
	result_screen.add_child(result_panel)
	add_child(result_screen)

	show_screen("playing")


func _make_button(button_name: String, text: String, min_size: Vector2, font_size: int) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = min_size.max(BUTTON_MIN_SIZE)
	button.add_theme_font_size_override("font_size", font_size)
	if button_name == "StartButton":
		button.pressed.connect(func() -> void: start_pressed.emit())
	else:
		button.pressed.connect(func() -> void: retry_pressed.emit())
	return button


func _update_result() -> void:
	if _world == null:
		return
	var s: BattleState = _world.state
	result_label.text = "Defeated on wave %d\nKills: %d" % [s.wave + 1, s.kills]


func _make_top_label(label_name: String, text: String) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color("#101522"))
	label.add_theme_constant_override("outline_size", 3)
	return label


func _make_top_backing(backing_name: String) -> PanelContainer:
	var backing: PanelContainer = PanelContainer.new()
	backing.name = backing_name
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.07, 0.62)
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
		# Xvfb and desktop windows can report a larger display safe area than
		# the actual game viewport. Never use that larger width for the HUD.
		var clipped: Rect2i = safe.intersection(viewport_rect)
		if clipped.size.x > 0 and clipped.size.y > 0:
			safe = clipped
	var left: int = safe.position.x + 12
	var right: int = maxi(left + 1, safe.position.x + safe.size.x - 12)
	var top: int = safe.position.y + 8
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = float(left)
	# TOP_WIDE's right anchor is the viewport's right edge, so the
	# offset is relative to that edge rather than an absolute screen x.
	top_bar.offset_right = float(right - int(viewport_size.x))
	top_bar.offset_top = float(top)
	top_bar.offset_bottom = float(top + 52)