class_name UiTugBar extends Control
## Blue against red on one rope: 0 is all red, 1000 all blue. A Paper knot marks the
## front and chevrons beside it show who is pushing right now.

var _value: int = 500
var _shown: float = 500.0
var _left: Color = UiTokens.BLUE
var _right: Color = UiTokens.RED
## +1 blue pushing, -1 red pushing; fades to 0 when the front stops moving.
var _push: float = 0.0
var _punch_t: float = 1.0


func _init() -> void:
	custom_minimum_size = Vector2(240.0, 28.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func set_value(value: int, animate: bool = true) -> void:
	var v: int = clampi(value, 0, 1000)
	if v == _value and animate:
		return
	var dir: int = signi(v - _value)
	_value = v
	if not animate:
		_shown = float(v)
		_push = 0.0
	else:
		if dir != 0:
			_push = float(dir)
			_punch_t = 0.0
		set_process(true)
	queue_redraw()


func get_value() -> int:
	return _value


func set_colors(left: Variant, right: Variant) -> void:
	_left = UiTokens.color_of(left, UiTokens.BLUE)
	_right = UiTokens.color_of(right, UiTokens.RED)
	queue_redraw()


func advance(delta: float) -> void:
	_shown = lerpf(_shown, float(_value), 1.0 - exp(-delta * 14.0))
	if absf(_shown - float(_value)) < 0.5:
		_shown = float(_value)
	_push = move_toward(_push, 0.0, delta / 0.8)
	_punch_t = minf(1.0, _punch_t + delta / UiTokens.T_PUNCH)
	if _shown == float(_value) and is_zero_approx(_push) and _punch_t >= 1.0:
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _draw() -> void:
	var bar_h: float = 20.0
	var bar: Rect2 = Rect2(0.0, (size.y - bar_h) * 0.5, size.x, bar_h)
	var radius: int = 10
	draw_style_box(UiTokens.box(_right, radius), bar)
	var split: float = clampf(_shown / 1000.0, 0.0, 1.0) * size.x
	var left_w: float = clampf(split, 0.0, size.x)
	if left_w > 9.0:
		var left_box: StyleBoxFlat = UiTokens.box(_left, radius)
		if left_w < size.x - 9.0:
			# The blue side ends square at the front; only its outer end follows the pill.
			left_box = left_box.duplicate() as StyleBoxFlat
			left_box.corner_radius_top_right = 0
			left_box.corner_radius_bottom_right = 0
			left_box.border_width_right = 0
		draw_style_box(left_box, Rect2(bar.position, Vector2(left_w, bar_h)))
	draw_style_box(UiTokens.box(Color(1.0, 1.0, 1.0, 0.2), 4, 0),
			Rect2(bar.position + Vector2(8.0, 5.0), Vector2(bar.size.x - 16.0, 4.0)))
	# Halfway notches: the eye needs a fixed mark to judge who is ahead.
	var mid: float = size.x * 0.5
	draw_line(Vector2(mid, bar.position.y - 3.0), Vector2(mid, bar.position.y + 5.0), UiTokens.INK, 4.0)
	draw_line(Vector2(mid, bar.end.y - 5.0), Vector2(mid, bar.end.y + 3.0), UiTokens.INK, 4.0)
	var knot: Vector2 = Vector2(clampf(split, 12.0, size.x - 12.0), bar.get_center().y)
	if absf(_push) > 0.02:
		var dir: float = signf(_push)
		var col: Color = Color(UiTokens.PAPER, absf(_push) * 0.9)
		for i: int in 2:
			var c: Vector2 = knot + Vector2(dir * (20.0 + float(i) * 11.0), 0.0)
			# Chevrons sit on the side being pushed into, so they stay inside the bar's losing colour.
			if c.x > 10.0 and c.x < size.x - 10.0:
				UiIcons.draw(self, "next" if dir > 0.0 else "back", c, 12.0, col, 3.0)
	var r: float = 11.0 * UiTokens.punch(_punch_t)
	UiTokens.disc(self, knot, r + 3.0, UiTokens.INK)
	UiTokens.disc(self, knot, r, UiTokens.PAPER)
	draw_line(knot + Vector2(-3.0, -r + 3.0), knot + Vector2(-3.0, r - 3.0), UiTokens.INK.lerp(UiTokens.PAPER, 0.55), 2.0)
	draw_line(knot + Vector2(3.0, -r + 3.0), knot + Vector2(3.0, r - 3.0), UiTokens.INK.lerp(UiTokens.PAPER, 0.55), 2.0)
