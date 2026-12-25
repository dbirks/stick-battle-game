class_name UiCountBadge extends Control
## A team token and a count in a pill. The count punches when it changes, the pill flashes
## toward Paper on a gain and drains toward Fog on a loss, and a merged "+12" / "-30"
## floater with a chevron drifts off it. Colour says who; the chevron says what happened.

var _count: int = 0
var _shown: float = 0.0
var _team: String = "blue"
var _color: Color = UiTokens.BLUE
var _label: String = ""
var _icon: String = "stick"
var _after: int = -1
var _mirrored: bool = false

var _punch_t: float = 1.0
## -1 draining (loss), +1 flashing (gain), fading back to 0.
var _tint: float = 0.0
var _float_amount: int = 0
var _float_age: float = 99.0
const FLOAT_LIFE: float = 0.95


func _init() -> void:
	custom_minimum_size = UiTokens.BADGE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func setup(p_team: String, p_count: int, p_label: String = "", p_icon: String = "stick") -> UiCountBadge:
	set_team(p_team)
	set_label(p_label)
	set_icon(p_icon)
	set_count(p_count, false)
	return self


## `animate` false snaps without punch or floater: use it for the first frame of a run.
func set_count(value: int, animate: bool = true) -> void:
	if value == _count and animate:
		return
	var delta: int = value - _count
	_count = value
	if not animate:
		_shown = float(value)
		_tint = 0.0
		_punch_t = 1.0
		_float_age = 99.0
		queue_redraw()
		return
	_punch_t = 0.0
	_tint = 1.0 if delta > 0 else -1.0
	# Same-direction changes close together read as one event, not a stutter of tiny numbers.
	if _float_age < UiTokens.T_MERGE and signi(_float_amount) == signi(delta):
		_float_amount += delta
	else:
		_float_amount = delta
	_float_age = 0.0
	set_process(true)
	queue_redraw()


func get_count() -> int:
	return _count


## The delta the floater currently shows; 0 when none is alive.
func floater_amount() -> int:
	return _float_amount if _float_age < FLOAT_LIFE else 0


func set_team(value: String) -> void:
	_team = value
	_color = UiTokens.team_color(value)
	queue_redraw()


func get_team() -> String:
	return _team


func set_label(value: String) -> void:
	_label = value
	queue_redraw()


func set_icon(value: String) -> void:
	_icon = value if value != "" else "stick"
	queue_redraw()


## A forecast shown as "12 → 24"; -1 hides it.
func set_forecast(after: int) -> void:
	if _after != after:
		_after = after
		queue_redraw()


## Token on the right, for the badge on the right side of the band.
func set_mirrored(value: bool) -> void:
	_mirrored = value
	queue_redraw()


## Advances the badge's motion; `_process` calls it, and tests and screenshots can too.
func advance(delta: float) -> void:
	_punch_t = minf(1.0, _punch_t + delta / UiTokens.T_PUNCH)
	_tint = move_toward(_tint, 0.0, delta / 0.35)
	_float_age += delta
	# Displayed counts reach the truth within T_COUNT whatever the size of the jump.
	var gap: float = float(_count) - _shown
	var rate: float = maxf(absf(gap), 1.0) / UiTokens.T_COUNT
	_shown = move_toward(_shown, float(_count), rate * delta + 0.5)
	scale = Vector2.ONE * UiTokens.punch(_punch_t)
	if _punch_t >= 1.0 and is_zero_approx(_tint) and _float_age >= FLOAT_LIFE and is_equal_approx(_shown, float(_count)):
		scale = Vector2.ONE
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5


func _draw() -> void:
	var fill: Color = _color
	if _tint > 0.0:
		fill = _color.lerp(UiTokens.PAPER, _tint * 0.7)
	elif _tint < 0.0:
		fill = _color.lerp(UiTokens.FOG, -_tint * 0.8)
	var pill: Rect2 = Rect2(0.0, 0.0, size.x, minf(size.y, UiTokens.BADGE.y))
	# A fixed shade edge under the pill gives it the same toy depth as a button, without a press.
	draw_style_box(UiTokens.box(UiTokens.lip_of(fill), UiTokens.RADIUS_PILL), pill)
	var face: Rect2 = Rect2(pill.position, Vector2(pill.size.x, pill.size.y - 4.0))
	draw_style_box(UiTokens.box(fill, UiTokens.RADIUS_PILL), face)
	draw_style_box(UiTokens.box(Color(1.0, 1.0, 1.0, 0.16), 12, 0),
			Rect2(face.position + Vector2(8.0, 7.0), Vector2(face.size.x - 16.0, face.size.y * 0.3)))
	var token_r: float = face.size.y * 0.5 - 8.0
	var token_x: float = (face.size.x - 8.0 - token_r) if _mirrored else (8.0 + token_r)
	var token: Vector2 = Vector2(token_x, face.get_center().y)
	UiTokens.disc(self, token, token_r + 3.0, UiTokens.INK)
	UiTokens.disc(self, token, token_r, UiTokens.PAPER)
	UiIcons.draw(self, _icon, token, token_r * 1.35, UiTokens.lip_of(_color), 3.0)
	var text_left: float = 12.0 if _mirrored else (token_x + token_r + 6.0)
	var text_right: float = (token_x - token_r - 6.0) if _mirrored else (face.size.x - 12.0)
	var text: String = str(int(roundf(_shown)))
	if _after >= 0:
		text = "%s%s%d" % [text, UiTokens.ARROW, _after]
	UiTokens.draw_text(self, Rect2(text_left, face.position.y, text_right - text_left, face.size.y), text,
			30, UiTokens.PAPER, true, UiTokens.OUTLINE)
	if _label != "":
		UiTokens.draw_text(self, Rect2(-20.0, pill.end.y + 1.0, size.x + 40.0, 20.0), _label,
				UiTokens.SIZE_CAPTION, UiTokens.PAPER, true, UiTokens.OUTLINE)
	if _float_age < FLOAT_LIFE and _float_amount != 0:
		_draw_floater(pill)


func _draw_floater(pill: Rect2) -> void:
	var gain: bool = _float_amount > 0
	var k: float = _float_age / FLOAT_LIFE
	var alpha: float = 1.0 - clampf((k - 0.65) / 0.35, 0.0, 1.0)
	var drift: float = UiTokens.leave(k) * 18.0
	var col: Color = UiTokens.PAPER if gain else UiTokens.FOG.lightened(0.25)
	col.a = alpha
	var y: float = pill.end.y + (24.0 if _label != "" else 6.0) + (-drift if gain else drift) + (10.0 if gain else 0.0)
	var text: String = ("+%d" % _float_amount) if gain else str(_float_amount)
	var tw: float = UiTokens.text_width(text, UiTokens.SIZE_HEAD)
	var x: float = (size.x - tw - 22.0) * 0.5
	var ink: Color = Color(UiTokens.INK, alpha)
	var chevron: Vector2 = Vector2(x + 9.0, y + 15.0)
	UiIcons.draw(self, "up" if gain else "down", chevron, 18.0, ink, 8.0)
	UiIcons.draw(self, "up" if gain else "down", chevron, 18.0, col, 3.5)
	UiTokens.draw_text(self, Rect2(x + 22.0, y, tw + 4.0, 30.0), text, UiTokens.SIZE_HEAD, col, true,
			UiTokens.OUTLINE, HORIZONTAL_ALIGNMENT_LEFT, false, UiTokens.INK)
