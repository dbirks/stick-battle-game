class_name UiIconButton extends BaseButton
## A 72x72 hit target with a slightly smaller moulded face and one stroked icon:
## pause, back, gear, sound. `set_on(false)` shows the muted variant for toggles.

var _icon: String = "pause"
var _tone: Color = UiTokens.PAPER
var _on: bool = true
## The face is drawn this much inside the hit box so a 72 px target does not crowd the band.
var face_inset: float = 6.0


func _init() -> void:
	custom_minimum_size = UiTokens.ICON_BUTTON
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(p_icon: String, p_tone: Variant = UiTokens.PAPER) -> UiIconButton:
	set_icon(p_icon)
	set_tone(p_tone)
	return self


func set_icon(value: String) -> void:
	_icon = value
	queue_redraw()


func get_icon() -> String:
	return _icon


func set_tone(value: Variant) -> void:
	_tone = UiTokens.color_of(value, UiTokens.PAPER)
	queue_redraw()


func set_on(value: bool) -> void:
	_on = value
	queue_redraw()


func is_on() -> bool:
	return _on


func set_enabled(value: bool) -> void:
	disabled = not value
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var down: bool = get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
	var face: Color = _tone if _on else _tone.lerp(UiTokens.FOG, 0.8)
	if disabled:
		face = _tone.lerp(UiTokens.FOG, 0.72)
	var lip: float = float(UiTokens.LIP)
	var rect: Rect2 = Rect2(Vector2.ONE * face_inset, size - Vector2.ONE * face_inset * 2.0)
	var top: Rect2 = UiTokens.draw_raised(self, rect, face, 18, 0.0 if down else lip)
	var icon: String = _icon
	if not _on and UiIcons.has(_icon + "_off"):
		icon = _icon + "_off"
	UiIcons.draw(self, icon, top.get_center(), top.size.y * 0.52, UiTokens.text_on(face))
