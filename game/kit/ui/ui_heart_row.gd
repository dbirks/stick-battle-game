class_name UiHeartRow extends Control
## Lives. Up to six are drawn one by one; more than that collapses to one heart and a
## number so twenty hearts still fit the band. Filled in the owner's colour; a lost heart
## empties, it does not turn red.

const SINGLE_MAX: int = 6
const HEART: float = 26.0
const GAP: float = 4.0

var _cur: int = 3
var _max: int = 3
var _color: Color = UiTokens.BLUE
var _punch_t: float = 1.0
var _lost_flash: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	update_minimum_size()


func set_hearts(current: int, maximum: int, animate: bool = true) -> void:
	var cur: int = clampi(current, 0, maxi(0, maximum))
	if cur == _cur and maximum == _max:
		return
	if animate and cur != _cur:
		_punch_t = 0.0
		_lost_flash = 1.0 if cur < _cur else 0.0
		set_process(true)
	_cur = cur
	_max = maxi(0, maximum)
	update_minimum_size()
	queue_redraw()


func get_hearts() -> int:
	return _cur


func is_compact() -> bool:
	return _max > SINGLE_MAX


func set_team(value: Variant) -> void:
	_color = UiTokens.color_of(value, UiTokens.BLUE)
	queue_redraw()


func advance(delta: float) -> void:
	_punch_t = minf(1.0, _punch_t + delta / UiTokens.T_PUNCH)
	_lost_flash = move_toward(_lost_flash, 0.0, delta / 0.4)
	scale = Vector2.ONE * UiTokens.punch(_punch_t)
	if _punch_t >= 1.0 and is_zero_approx(_lost_flash):
		scale = Vector2.ONE
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5


func _get_minimum_size() -> Vector2:
	if is_compact():
		return Vector2(HEART + 8.0 + UiTokens.text_width("%d" % _max, 30) + 6.0, 44.0)
	return Vector2(float(_max) * HEART + float(maxi(0, _max - 1)) * GAP, 44.0)


func _draw_heart(center: Vector2, half: float, full: bool) -> void:
	var edge: PackedVector2Array = UiIcons.heart_points(center, half + 3.5)
	draw_colored_polygon(edge, UiTokens.INK)
	var fill: Color = _color if full else UiTokens.SLATE
	if not full and _lost_flash > 0.0:
		fill = UiTokens.SLATE.lerp(UiTokens.FOG, _lost_flash)
	draw_colored_polygon(UiIcons.heart_points(center, half), fill)
	if full:
		UiTokens.disc(self, center + Vector2(-half * 0.38, -half * 0.36), half * 0.2, Color(1.0, 1.0, 1.0, 0.55))


func _draw() -> void:
	var cy: float = size.y * 0.5
	if is_compact():
		_draw_heart(Vector2(HEART * 0.5, cy), HEART * 0.5 - 2.0, _cur > 0)
		UiTokens.draw_text(self, Rect2(HEART + 8.0, 0.0, size.x - HEART - 8.0, size.y), str(_cur), 30,
				UiTokens.PAPER, true, UiTokens.OUTLINE, HORIZONTAL_ALIGNMENT_LEFT)
		return
	for i: int in _max:
		_draw_heart(Vector2(HEART * 0.5 + float(i) * (HEART + GAP), cy), HEART * 0.5 - 2.0, i < _cur)
