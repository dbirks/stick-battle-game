class_name UiStatRow extends Control
## A label on the left, a value on the right, dots between. Whole numbers count up when
## `count_to` is driven, so the result screen pays the score out instead of stating it.

var _label: String = ""
var _value: Variant = ""
## 0..1 share of an integer value currently shown.
var _progress: float = 1.0
var _stripe: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(300.0, 40.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(label: String, value: Variant, stripe: bool = false) -> UiStatRow:
	_stripe = stripe
	set_label(label)
	set_value(value)
	return self


func set_label(value: String) -> void:
	_label = value
	queue_redraw()


func get_label() -> String:
	return _label


## An int counts up with `set_progress`; anything else ("1:42", "x3") is shown as it is.
func set_value(value: Variant) -> void:
	_value = value
	queue_redraw()


func set_progress(value: float) -> void:
	var p: float = clampf(value, 0.0, 1.0)
	if not is_equal_approx(p, _progress):
		_progress = p
		queue_redraw()


func value_text() -> String:
	if _value is int:
		return str(int(roundf(float(_value as int) * _progress)))
	if _value is float:
		return str(int(roundf((_value as float) * _progress)))
	return str(_value)


func _draw() -> void:
	if _stripe:
		draw_style_box(UiTokens.box(Color(1.0, 1.0, 1.0, 0.05), 8, 0), Rect2(Vector2.ZERO, size))
	var pad: float = 12.0
	var value: String = value_text()
	# Reserve the width of the final value so counting up does not slide the dots about.
	var final_text: String = str(_value)
	var vw: float = maxf(UiTokens.text_width(final_text, UiTokens.SIZE_HEAD), UiTokens.text_width(value, UiTokens.SIZE_HEAD))
	var label_size: int = UiTokens.fit_size(_label, UiTokens.SIZE_BODY, size.x - pad * 2.0 - vw - 30.0, false)
	var lw: float = UiTokens.text_width(_label, label_size, false)
	UiTokens.draw_text(self, Rect2(pad, 0.0, lw + 2.0, size.y), _label, label_size, UiTokens.PAPER.lerp(UiTokens.FOG, 0.35),
			false, 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	UiTokens.draw_text(self, Rect2(size.x - pad - vw, 0.0, vw, size.y), value, UiTokens.SIZE_HEAD, UiTokens.PAPER, true,
			0, HORIZONTAL_ALIGNMENT_RIGHT, false)
	var x: float = pad + lw + 10.0
	var stop: float = size.x - pad - vw - 10.0
	while x < stop:
		UiTokens.disc(self, Vector2(x, size.y * 0.5 + 6.0), 1.5, UiTokens.FOG.lerp(UiTokens.SLATE, 0.4))
		x += 8.0
