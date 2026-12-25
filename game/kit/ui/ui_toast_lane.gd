class_name UiToastLane extends Control
## One callout at a time under the status band, with up to three waiting. Pushing the
## text that is already showing refreshes it instead of queueing a repeat.

const QUEUE_MAX: int = 3
const HOLD: float = 1.5
## Hold is shorter while something waits, so a burst of events does not lag behind the game.
const HOLD_BUSY: float = 0.8

var _queue: Array[Dictionary] = []
var _text: String = ""
var _tone: Color = UiTokens.SLATE
## 0 idle, 1 arriving, 2 holding, 3 leaving.
var _phase: int = 0
var _t: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(400.0, 48.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func push(text: String, tone: Variant = "info") -> void:
	if text == "":
		return
	if _phase != 0 and text == _text:
		if _phase == 3:
			_phase = 2
		_t = 0.0 if _phase == 2 else _t
		return
	for entry: Dictionary in _queue:
		if entry["text"] == text:
			return
	_queue.append({"text": text, "tone": UiTokens.color_of(tone, UiTokens.SLATE)})
	# Oldest news goes first: the player needs what is happening now.
	while _queue.size() > QUEUE_MAX:
		_queue.pop_front()
	if _phase == 0:
		_next()
	set_process(true)


func clear() -> void:
	_queue.clear()
	_phase = 0
	_text = ""
	set_process(false)
	queue_redraw()


func visible_text() -> String:
	return _text if _phase != 0 else ""


func queued_count() -> int:
	return _queue.size()


func _next() -> void:
	if _queue.is_empty():
		_phase = 0
		_text = ""
		set_process(false)
	else:
		var entry: Dictionary = _queue.pop_front()
		_text = entry["text"] as String
		_tone = entry["tone"] as Color
		_phase = 1
		_t = 0.0
	queue_redraw()


func advance(delta: float) -> void:
	_t += delta
	match _phase:
		1:
			if _t >= UiTokens.T_ARRIVE:
				_phase = 2
				_t = 0.0
		2:
			if _t >= (HOLD_BUSY if not _queue.is_empty() else HOLD):
				_phase = 3
				_t = 0.0
		3:
			if _t >= UiTokens.T_LEAVE:
				_next()
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _draw() -> void:
	if _phase == 0 or _text == "":
		return
	var grow: float = 1.0
	var alpha: float = 1.0
	var dy: float = 0.0
	if _phase == 1:
		grow = UiTokens.arrive(_t / UiTokens.T_ARRIVE)
	elif _phase == 3:
		var k: float = UiTokens.leave(_t / UiTokens.T_LEAVE)
		alpha = 1.0 - k
		dy = -10.0 * k
	var max_w: float = size.x
	var text_size: int = UiTokens.fit_size(_text, UiTokens.SIZE_HEAD, max_w - 44.0)
	var w: float = minf(max_w, UiTokens.text_width(_text, text_size) + 44.0)
	var h: float = size.y - 4.0
	var rect: Rect2 = Rect2((size.x - w) * 0.5, dy, w, h)
	draw_set_transform(rect.get_center(), 0.0, Vector2(grow, grow))
	var local: Rect2 = Rect2(-rect.size * 0.5, rect.size)
	var fill: Color = Color(_tone, alpha)
	var edge: Color = Color(UiTokens.INK, alpha)
	draw_style_box(UiTokens.box(Color(UiTokens.lip_of(_tone), alpha), UiTokens.RADIUS_PILL, UiTokens.BORDER, edge),
			Rect2(local.position + Vector2(0.0, 4.0), local.size))
	draw_style_box(UiTokens.box(fill, UiTokens.RADIUS_PILL, UiTokens.BORDER, edge), local)
	var ink: Color = UiTokens.text_on(_tone)
	UiTokens.draw_text(self, Rect2(local.position.x + 20.0, local.position.y, local.size.x - 40.0, local.size.y),
			_text, text_size, Color(ink, alpha), true, 0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
