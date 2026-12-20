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
	wave_label = Label.new()
	wave_label.name = "WaveLabel"
	wave_label.text = "Wave 1"
	wave_label.add_theme_font_size_override("font_size", 28)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kills_label = Label.new()
	kills_label.name = "KillsLabel"
	kills_label.text = "Kills 0"
	kills_label.add_theme_font_size_override("font_size", 28)
	top_bar.add_child(wave_label)
	top_bar.add_child(spacer)
	top_bar.add_child(kills_label)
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


func _layout_safe_area() -> void:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		var viewport: Viewport = get_viewport()
		var size: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2(540, 960)
		safe = Rect2i(0, 0, int(size.x), int(size.y))
	top_bar.position = Vector2(safe.position) + Vector2(12, 8)
	top_bar.size = Vector2(maxi(0, safe.size.x - 24), 44)