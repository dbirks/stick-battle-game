class_name UiTimerRing extends Control
## A round clock: the arc is what is left, the text is the exact figure. Under pressure
## (`set_urgent`) it turns Gold and beats twice a second.

var _text: String = ""
## Per-mille of the ring still lit; -1 draws a full decorative ring when no span is known.
var _permille: int = -1
var _urgent: bool = false
var _beat: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(72.0, 72.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func set_text(value: String) -> void:
	if _text != value:
		_text = value
		queue_redraw()


func get_text() -> String:
	return _text


func set_fraction(permille: int) -> void:
	var v: int = clampi(permille, -1, 1000)
	if _permille != v:
		_permille = v
		queue_redraw()


func set_urgent(value: bool) -> void:
	if _urgent != value:
		_urgent = value
		_beat = 0.0
		set_process(value)
		if not value:
			scale = Vector2.ONE
		queue_redraw()


func is_urgent() -> bool:
	return _urgent


func advance(delta: float) -> void:
	_beat = fmod(_beat + delta * 2.0, 1.0)
	# A sharp swell then a rest reads as a heartbeat; a sine would read as breathing.
	scale = Vector2.ONE * (1.0 + 0.1 * maxf(0.0, sin(_beat * TAU)) * (1.0 - _beat))
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 2.0
	UiTokens.disc(self, c + Vector2(0.0, 3.0), r, UiTokens.INK)
	UiTokens.disc(self, c, r, UiTokens.INK)
	UiTokens.disc(self, c, r - float(UiTokens.BORDER), UiTokens.SLATE)
	var ring_r: float = r - float(UiTokens.BORDER) - 5.0
	var lit: Color = UiTokens.GOLD if _urgent else UiTokens.PAPER
	draw_arc(c, ring_r, 0.0, TAU, 48, UiTokens.INK, 7.0, true)
	var frac: float = 1.0 if _permille < 0 else float(_permille) / 1000.0
	if frac > 0.005:
		# The arc empties clockwise from 12 o'clock, like a kitchen timer running down.
		var from: float = -PI * 0.5 + TAU * (1.0 - frac)
		draw_arc(c, ring_r, from, -PI * 0.5 + TAU, maxi(4, int(48.0 * frac)), lit, 7.0, true)
	var inner: float = (ring_r - 6.0) * 2.0
	UiTokens.draw_text(self, Rect2(c.x - inner * 0.5 + 2.0, c.y - 14.0, inner - 4.0, 28.0), _text, 22,
			lit, true)
