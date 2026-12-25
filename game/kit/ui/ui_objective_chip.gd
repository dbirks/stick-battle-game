class_name UiObjectiveChip extends Control
## A pill that states the goal and how far along it is: text plus pips (up to 5) or
## `cur / max`. It turns Mint with a tick when done. Without progress it is a plain
## status chip, and `set_tone` colours it for warnings such as an incoming wave.

const PIP_MAX: int = 5

var _text: String = ""
var _cur: int = 0
var _max: int = 0
var _tone: Color = UiTokens.SLATE
var _icon: String = ""
var _pulse: bool = false
var _punch_t: float = 1.0
var _beat: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	custom_minimum_size = Vector2(0.0, 44.0)


func set_text(value: String) -> void:
	if _text != value:
		_text = value
		update_minimum_size()
		queue_redraw()


func get_text() -> String:
	return _text


## `maximum` 0 or less hides the counter.
func set_progress(current: int, maximum: int, animate: bool = true) -> void:
	if current == _cur and maximum == _max:
		return
	if animate and current != _cur:
		_punch_t = 0.0
		set_process(true)
	_cur = current
	_max = maximum
	update_minimum_size()
	queue_redraw()


func is_done() -> bool:
	return _max > 0 and _cur >= _max


func set_tone(value: Variant) -> void:
	_tone = UiTokens.color_of(value, UiTokens.SLATE)
	queue_redraw()


func set_icon(value: String) -> void:
	_icon = value
	update_minimum_size()
	queue_redraw()


## A slow beat for "this needs you now" (the hunter is 4 s behind).
func set_pulse(value: bool) -> void:
	if _pulse != value:
		_pulse = value
		_beat = 0.0
		if value:
			set_process(true)
		queue_redraw()


func advance(delta: float) -> void:
	_punch_t = minf(1.0, _punch_t + delta / UiTokens.T_PUNCH)
	if _pulse:
		_beat = fmod(_beat + delta * 2.0, 1.0)
	var s: float = UiTokens.punch(_punch_t)
	if _pulse:
		s *= 1.0 + 0.05 * sin(_beat * TAU)
	scale = Vector2.ONE * s
	if _punch_t >= 1.0 and not _pulse:
		scale = Vector2.ONE
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5


func _counter_text() -> String:
	return "%d/%d" % [_cur, _max]


func _counter_width() -> float:
	if _max <= 0:
		return 0.0
	if _max <= PIP_MAX:
		return float(_max) * 16.0 + float(_max - 1) * 4.0
	return UiTokens.text_width(_counter_text(), 20)


func _icon_name() -> String:
	if is_done():
		return "check"
	return _icon


func _get_minimum_size() -> Vector2:
	var w: float = 18.0 * 2.0 + UiTokens.text_width(_text, UiTokens.SIZE_BODY)
	if _icon_name() != "":
		w += 26.0
	if _max > 0:
		w += 12.0 + _counter_width()
	return Vector2(w, 44.0)


func _draw() -> void:
	var done: bool = is_done()
	var fill: Color = UiTokens.MINT if done else _tone
	var ink: Color = UiTokens.text_on(fill)
	var face: Rect2 = Rect2(0.0, 0.0, size.x, size.y - 4.0)
	draw_style_box(UiTokens.box(UiTokens.lip_of(fill), UiTokens.RADIUS_PILL), Rect2(Vector2.ZERO, size))
	draw_style_box(UiTokens.box(fill, UiTokens.RADIUS_PILL), face)
	var x: float = 18.0
	var right: float = size.x - 18.0
	var icon: String = _icon_name()
	if icon != "":
		UiIcons.draw(self, icon, Vector2(x + 9.0, face.get_center().y), 18.0, ink, 3.5)
		x += 26.0
	if _max > 0:
		var cw: float = _counter_width()
		var cx: float = right - cw
		if _max <= PIP_MAX:
			for i: int in _max:
				var pip: Rect2 = Rect2(cx + float(i) * 20.0, face.get_center().y - 8.0, 16.0, 16.0)
				var lit: bool = i < _cur
				var pip_fill: Color = UiTokens.GOLD if lit else UiTokens.INK
				if done:
					pip_fill = UiTokens.INK
				draw_style_box(UiTokens.box(pip_fill, 5, 3, UiTokens.INK), pip)
		else:
			UiTokens.draw_text(self, Rect2(cx, 0.0, cw, face.size.y), _counter_text(), 20,
					UiTokens.GOLD if not done and ink == UiTokens.PAPER else ink, true, 0, HORIZONTAL_ALIGNMENT_RIGHT)
		right = cx - 12.0
	UiTokens.draw_text(self, Rect2(x, 0.0, maxf(8.0, right - x), face.size.y), _text, UiTokens.SIZE_BODY, ink, true,
			0, HORIZONTAL_ALIGNMENT_LEFT if (_max > 0 or icon != "") else HORIZONTAL_ALIGNMENT_CENTER)
