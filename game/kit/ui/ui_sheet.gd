class_name UiSheet extends Control
## A Paper bottom sheet over a dark scrim, with the title on a signboard tab that
## straddles its top edge. Pause and briefing are both this with different rows in `content`.

signal tapped(on_panel: bool)
signal opened
signal closed

const PAD: float = 28.0
const TOP_PAD: float = 46.0
## The panel runs this far past the bottom edge so the arrive overshoot never shows a gap.
const UNDERRUN: float = 48.0

## Add rows here. Children are laid out top to bottom at the sheet's width.
var content: VBoxContainer = null
var bottom_inset: float = 20.0

var _title: String = ""
var _tone: Color = UiTokens.BLUE
var _open: bool = false
var _t: float = 0.0
var _panel: Control = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_panel = Control.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	content = VBoxContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 12)
	content.minimum_size_changed.connect(_layout)
	_panel.add_child(content)


func set_title(value: String, tone: Variant = UiTokens.BLUE) -> void:
	_title = value
	_tone = UiTokens.color_of(tone, UiTokens.BLUE)
	_panel.queue_redraw()


func get_title() -> String:
	return _title


func is_open() -> bool:
	return _open


func open(instant: bool = false) -> void:
	_open = true
	visible = true
	if instant:
		_t = 1.0
	_layout()
	set_process(not instant)
	queue_redraw()
	opened.emit()


func close(instant: bool = false) -> void:
	if not _open and not visible:
		return
	_open = false
	if instant:
		_t = 0.0
		visible = false
		set_process(false)
	else:
		set_process(true)
	closed.emit()


func clear_content() -> void:
	for child: Node in content.get_children():
		content.remove_child(child)
		child.queue_free()


func panel_rect() -> Rect2:
	return Rect2(_panel.position, _panel.size)


func _panel_height() -> float:
	return TOP_PAD + content.get_combined_minimum_size().y + PAD + bottom_inset


func _layout() -> void:
	var w: float = minf(size.x, UiTokens.COLUMN_MAX)
	var h: float = _panel_height()
	var k: float = UiTokens.arrive(_t) if _open else UiTokens.leave(_t)
	# Damp the overshoot: on a 400 px sheet the full 12% would be a 50 px bounce.
	if k > 1.0:
		k = 1.0 + (k - 1.0) * 0.3
	_panel.size = Vector2(w, h + UNDERRUN)
	_panel.position = Vector2((size.x - w) * 0.5, size.y - h * k)
	content.position = Vector2(PAD, TOP_PAD)
	content.size = Vector2(w - PAD * 2.0, content.get_combined_minimum_size().y)
	_panel.queue_redraw()


func advance(delta: float) -> void:
	if _open:
		_t = minf(1.0, _t + delta / UiTokens.T_SCREEN)
		if _t >= 1.0:
			set_process(false)
	else:
		_t = maxf(0.0, _t - delta / UiTokens.T_LEAVE)
		if _t <= 0.0:
			visible = false
			set_process(false)
	_layout()
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _gui_input(event: InputEvent) -> void:
	var pos: Vector2 = Vector2.ZERO
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = mb.position
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		# Touches also arrive as emulated mouse presses; handling both would fire twice.
		if not touch.pressed or ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
			return
		pos = touch.position
	else:
		return
	if _open:
		tapped.emit(panel_rect().has_point(pos))
	accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiTokens.INK, 0.62 * clampf(_t, 0.0, 1.0)))


func _draw_panel() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, _panel.size)
	_panel.draw_style_box(UiTokens.box(UiTokens.PAPER, 28), rect)
	# A lighter inner band along the top edge gives the card a paper thickness.
	_panel.draw_style_box(UiTokens.box(Color(1.0, 1.0, 1.0, 0.55), 22, 0), Rect2(10.0, 8.0, rect.size.x - 20.0, 10.0))
	if _title == "":
		_panel.draw_style_box(UiTokens.box(Color(UiTokens.INK, 0.22), 3, 0), Rect2(rect.size.x * 0.5 - 28.0, 16.0, 56.0, 6.0))
		return
	var tw: float = UiTokens.text_width(_title, UiTokens.SIZE_HEAD)
	var tab: Rect2 = Rect2((rect.size.x - tw - 64.0) * 0.5, -24.0, tw + 64.0, 48.0)
	_panel.draw_style_box(UiTokens.box(UiTokens.lip_of(_tone), UiTokens.RADIUS_PILL), Rect2(tab.position + Vector2(0.0, 5.0), tab.size))
	_panel.draw_style_box(UiTokens.box(_tone, UiTokens.RADIUS_PILL), tab)
	var ink: Color = UiTokens.text_on(_tone)
	UiTokens.draw_text(_panel, tab, _title, UiTokens.SIZE_HEAD, ink, true, 3 if ink == UiTokens.PAPER else 0)
