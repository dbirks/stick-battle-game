class_name UiResultCard extends Control
## The end-of-run screen, rendered from a RunResult dictionary (docs/contracts/modes.md).
## Slam order: headline, the one-sentence cause, three medals with their thresholds
## printed, stats counting up, the timeline, the next-medal line; RETRY largest, MENU beside it.

signal retry_pressed
signal menu_pressed

## RETRY ignores presses this long after the card appears (36 ticks), so a thumb still
## mashing the game cannot skip the result.
const ARM_TIME: float = 0.6
const MEDAL_AT: float = 0.5
const MEDAL_STEP: float = 0.22
const SIDE: float = 20.0

var retry_button: UiChunkButton = null
var menu_button: UiChunkButton = null
var medals: Array[UiMedal] = []
var stat_rows: Array[UiStatRow] = []
var timeline: UiTimelineStrip = null

var _result: Dictionary = {}
var _won: bool = false
var _headline: String = ""
var _score: int = 0
var _medal: int = 0
var _t: float = 0.0
var _inset_top: float = 10.0
var _inset_bottom: float = 20.0

var _stack: Control = null
var _banner: Control = null
var _cause: UiLabel = null
var _card: Control = null
var _next: UiLabel = null
var _has_next: bool = false
var _card_height: float = 0.0
var _medals_popped: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_stack = Control.new()
	_stack.name = "Stack"
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack)
	_banner = Control.new()
	_banner.name = "Banner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.draw.connect(_draw_banner)
	_stack.add_child(_banner)
	_cause = UiLabel.new().setup("", 20, UiTokens.PAPER, false, UiTokens.OUTLINE, true)
	_cause.name = "Cause"
	_stack.add_child(_cause)
	_card = Control.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_stack.add_child(_card)
	for tier: int in [1, 2, 3]:
		var medal: UiMedal = UiMedal.new().setup(tier, false)
		medal.name = "Medal%d" % tier
		medals.append(medal)
		_card.add_child(medal)
	_next = UiLabel.new().setup("", 16, UiTokens.PAPER, true)
	_next.name = "NextMedal"
	_card.add_child(_next)
	timeline = UiTimelineStrip.new()
	timeline.name = "Timeline"
	_card.add_child(timeline)
	menu_button = UiChunkButton.new().setup("MENU", UiTokens.PAPER, UiChunkButton.Kind.SMALL, "menu")
	menu_button.name = "Menu"
	menu_button.custom_minimum_size = Vector2(172.0, 72.0)
	menu_button.pressed.connect(_on_menu)
	add_child(menu_button)
	retry_button = UiChunkButton.new().setup("RETRY", UiTokens.GOLD, UiChunkButton.Kind.BIG, "retry")
	retry_button.name = "Retry"
	retry_button.custom_minimum_size = Vector2(300.0, 88.0)
	retry_button.pressed.connect(_on_retry)
	add_child(retry_button)


func set_insets(top: float, bottom: float) -> void:
	_inset_top = top
	_inset_bottom = bottom
	_layout()


## Shows the card for `result`. Every key is optional; a bare {"outcome": "lost"} still renders.
func show_result(result: Dictionary) -> void:
	_result = result
	_won = str(result.get("outcome", "lost")) == "won"
	_headline = str(result.get("headline", "VICTORY!" if _won else "DEFEATED"))
	_score = int(result.get("score", 0))
	_medal = clampi(int(result.get("medal", 0)), 0, 3)
	_cause.set_text(str(result.get("cause", "")))
	var thresholds: Array = []
	var raw_thresholds: Variant = result.get("medal_thresholds", [])
	if raw_thresholds is Array or raw_thresholds is PackedInt32Array:
		thresholds = Array(raw_thresholds)
	for i: int in 3:
		medals[i].set_earned(false)
		medals[i].set_caption(str(int(thresholds[i])) if i < thresholds.size() else "")
	_medals_popped = 0
	var next_text: String = str(result.get("next_medal", ""))
	_has_next = next_text != ""
	_next.set_text(next_text)
	_next.visible = _has_next
	for row: UiStatRow in stat_rows:
		_card.remove_child(row)
		row.queue_free()
	stat_rows.clear()
	var raw_stats: Variant = result.get("stats", [])
	if raw_stats is Array:
		for item: Variant in raw_stats:
			if stat_rows.size() >= 4:
				break
			if item is Array and (item as Array).size() >= 2:
				var pair: Array = item as Array
				var row: UiStatRow = UiStatRow.new().setup(str(pair[0]), pair[1], stat_rows.size() % 2 == 0)
				row.set_progress(0.0)
				stat_rows.append(row)
				_card.add_child(row)
	timeline.set_samples(result.get("timeline", []))
	timeline.set_marks(result.get("timeline_marks", []))
	timeline.set_end_good(_won)
	timeline.set_reveal(0.0)
	timeline.visible = timeline.sample_count() >= 2
	_t = 0.0
	visible = true
	set_process(true)
	_layout()
	_apply_time()


func hide_card() -> void:
	visible = false
	set_process(false)


func is_armed() -> bool:
	return visible and _t >= ARM_TIME


func is_won() -> bool:
	return _won


func headline() -> String:
	return _headline


func cause_text() -> String:
	return _cause.text


## Jumps to the settled card: for screenshots, tests and reduced motion.
func finish_intro() -> void:
	_t = 10.0
	_apply_time()


func advance(delta: float) -> void:
	_t += delta
	_apply_time()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _on_retry() -> void:
	if is_armed():
		retry_pressed.emit()


func _on_menu() -> void:
	if visible and _t >= UiTokens.T_SCREEN:
		menu_pressed.emit()


func _column_width() -> float:
	return minf(size.x, UiTokens.COLUMN_MAX) - SIDE * 2.0


func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var w: float = _column_width()
	var buttons_w: float = retry_button.custom_minimum_size.x + 12.0 + menu_button.custom_minimum_size.x
	var buttons_y: float = size.y - _inset_bottom - 20.0 - retry_button.custom_minimum_size.y
	var bx: float = (size.x - buttons_w) * 0.5
	menu_button.size = menu_button.custom_minimum_size
	retry_button.size = retry_button.custom_minimum_size
	menu_button.position = Vector2(bx, buttons_y + (retry_button.size.y - menu_button.size.y))
	retry_button.position = Vector2(bx + menu_button.size.x + 12.0, buttons_y)
	menu_button.pivot_offset = menu_button.size * 0.5
	retry_button.pivot_offset = retry_button.size * 0.5

	var y: float = 0.0
	_banner.position = Vector2(0.0, y)
	_banner.size = Vector2(w, 92.0)
	_banner.pivot_offset = _banner.size * 0.5
	y += 92.0 + 10.0
	if _cause.text != "":
		var ch: float = _cause.height_for(w - 24.0)
		_cause.position = Vector2(12.0, y)
		_cause.size = Vector2(w - 24.0, ch)
		y += ch + 10.0
	_cause.visible = _cause.text != ""
	# The score tab straddles the card's top edge, so the card starts half a tab lower.
	y += 26.0
	var cy: float = 36.0
	var medal_gap: float = 26.0
	var medals_w: float = 96.0 * 3.0 + medal_gap * 2.0
	for i: int in 3:
		medals[i].position = Vector2((w - medals_w) * 0.5 + float(i) * (96.0 + medal_gap), cy)
		medals[i].size = Vector2(96.0, 122.0)
	cy += 122.0 + 6.0
	if _has_next:
		_next.position = Vector2(16.0, cy)
		_next.size = Vector2(w - 32.0, 34.0)
		cy += 34.0 + 8.0
	for row: UiStatRow in stat_rows:
		row.position = Vector2(14.0, cy)
		row.size = Vector2(w - 28.0, 38.0)
		cy += 38.0
	if not stat_rows.is_empty():
		cy += 8.0
	if timeline.visible:
		timeline.position = Vector2(14.0, cy)
		timeline.size = Vector2(w - 28.0, 96.0)
		cy += 96.0
	cy += 14.0
	_card_height = cy
	_card.position = Vector2(0.0, y)
	_card.size = Vector2(w, cy)
	_card.pivot_offset = _card.size * 0.5
	_card.queue_redraw()
	y += cy
	# Centre the stack in the space above the buttons; shrink it only if a small or wide
	# screen leaves less room than the content needs.
	var top: float = _inset_top + 8.0
	var room: float = maxf(100.0, buttons_y - 18.0 - top)
	var fit: float = minf(1.0, room / y)
	_stack.size = Vector2(w, y)
	_stack.scale = Vector2(fit, fit)
	_stack.position = Vector2((size.x - w * fit) * 0.5, top + (room - y * fit) * 0.42)
	queue_redraw()


func _apply_time() -> void:
	var t: float = _t
	# Headline: lands from large with a small overshoot and settles on a slight tilt.
	var slam: float = clampf((t - 0.03) / 0.2, 0.0, 1.0)
	var k: float = UiTokens.arrive(slam)
	_banner.scale = Vector2.ONE * lerpf(2.1, 1.0, k)
	_banner.rotation = deg_to_rad(lerpf(-9.0, -2.5, k))
	_banner.modulate.a = clampf(slam * 3.0, 0.0, 1.0)
	_cause.modulate.a = clampf((t - 0.16) / 0.12, 0.0, 1.0)
	var card_in: float = clampf((t - 0.08) / UiTokens.T_SCREEN, 0.0, 1.0)
	_card.scale = Vector2.ONE * lerpf(0.86, 1.0, UiTokens.arrive(card_in))
	_card.modulate.a = clampf(card_in * 2.0, 0.0, 1.0)
	var buttons_in: float = clampf((t - 0.12) / UiTokens.T_ARRIVE, 0.0, 1.0)
	for button: UiChunkButton in [menu_button, retry_button]:
		button.scale = Vector2.ONE * lerpf(0.7, 1.0, UiTokens.arrive(buttons_in))
		button.modulate.a = clampf(buttons_in * 2.0, 0.0, 1.0)
	# The lip only rises once RETRY is live, so "not yet" is visible, not just a dead tap.
	retry_button.set_enabled(t >= ARM_TIME)
	while _medals_popped < _medal and t >= MEDAL_AT + MEDAL_STEP * float(_medals_popped):
		medals[_medals_popped].set_earned(true)
		if t < 9.0:
			medals[_medals_popped].pop()
		_medals_popped += 1
	for i: int in stat_rows.size():
		stat_rows[i].set_progress(UiTokens.leave((t - 0.35 - 0.08 * float(i)) / 0.5))
	timeline.set_reveal(clampf((t - 0.45) / 0.7, 0.0, 1.0))
	_card.queue_redraw()
	queue_redraw()
	if t > MEDAL_AT + MEDAL_STEP * 3.0 + 1.0 and not _won:
		set_process(false)


func _draw() -> void:
	var fade: float = clampf(_t / 0.2, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiTokens.INK, 0.8 * fade))
	if not _won:
		return
	# Slow sun rays behind a win: the one screen-wide flourish the result is allowed.
	var c: Vector2 = _stack.position + (_banner.position + _banner.size * 0.5) * _stack.scale
	var spin: float = _t * 0.12
	var reach: float = maxf(size.x, size.y)
	for i: int in 12:
		var a: float = spin + float(i) * TAU / 12.0
		var pts: PackedVector2Array = PackedVector2Array([c, c + Vector2(cos(a - 0.11), sin(a - 0.11)) * reach,
				c + Vector2(cos(a + 0.11), sin(a + 0.11)) * reach])
		draw_colored_polygon(pts, Color(UiTokens.GOLD, 0.09 * fade))


func _draw_banner() -> void:
	var w: float = _banner.size.x
	var body: Rect2 = Rect2(22.0, 6.0, w - 44.0, 74.0)
	var face: Color = UiTokens.BLUE if _won else UiTokens.FOG.lerp(UiTokens.SLATE, 0.45)
	var shade: Color = UiTokens.lip_of(face)
	# Folded ribbon tails with a notch, tucked behind and below the body.
	for side: float in [-1.0, 1.0]:
		var edge: float = body.position.x if side < 0.0 else body.end.x
		var tail: PackedVector2Array = PackedVector2Array([
			Vector2(edge + side * -18.0, 22.0), Vector2(edge + side * 20.0, 22.0),
			Vector2(edge + side * 8.0, 55.0), Vector2(edge + side * 20.0, 88.0),
			Vector2(edge + side * -18.0, 88.0)])
		UiIcons.draw_filled(_banner, tail, shade, UiTokens.INK, 4.0)
	_banner.draw_style_box(UiTokens.box(shade, 16), Rect2(body.position + Vector2(0.0, 6.0), body.size))
	_banner.draw_style_box(UiTokens.box(face, 16), body)
	_banner.draw_style_box(UiTokens.box(Color(1.0, 1.0, 1.0, 0.16), 8, 0),
			Rect2(body.position + Vector2(9.0, 8.0), Vector2(body.size.x - 18.0, 18.0)))
	UiTokens.draw_text(_banner, Rect2(body.position.x + 18.0, body.position.y, body.size.x - 36.0, body.size.y),
			_headline, UiTokens.SIZE_HERO, UiTokens.GOLD if _won else UiTokens.PAPER, true, 6)


func _draw_card() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, _card.size)
	_card.draw_style_box(UiTokens.box(UiTokens.INK, UiTokens.RADIUS_CARD + 4), Rect2(rect.position + Vector2(0.0, 6.0), rect.size))
	_card.draw_style_box(UiTokens.box(UiTokens.SLATE, UiTokens.RADIUS_CARD + 4), rect)
	var shown: int = int(roundf(float(_score) * UiTokens.leave((_t - 0.3) / 0.7)))
	var digits: String = str(shown)
	var final_w: float = UiTokens.text_width(str(_score), UiTokens.SIZE_TITLE)
	var label_w: float = UiTokens.text_width("SCORE", UiTokens.SIZE_CAPTION)
	var tab_w: float = 22.0 + label_w + 10.0 + final_w + 22.0
	var tab: Rect2 = Rect2((rect.size.x - tab_w) * 0.5, -26.0, tab_w, 52.0)
	_card.draw_style_box(UiTokens.box(UiTokens.lip_of(UiTokens.GOLD), UiTokens.RADIUS_PILL), Rect2(tab.position + Vector2(0.0, 5.0), tab.size))
	_card.draw_style_box(UiTokens.box(UiTokens.GOLD, UiTokens.RADIUS_PILL), tab)
	UiTokens.draw_text(_card, Rect2(tab.position.x + 22.0, tab.position.y + 3.0, label_w + 2.0, tab.size.y), "SCORE",
			UiTokens.SIZE_CAPTION, UiTokens.lip_of(UiTokens.GOLD).darkened(0.3), true, 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	UiTokens.draw_text(_card, Rect2(tab.end.x - 22.0 - final_w, tab.position.y, final_w, tab.size.y), digits,
			UiTokens.SIZE_TITLE, UiTokens.INK, true, 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
	if _has_next:
		var strip: Rect2 = Rect2(_next.position, _next.size)
		_card.draw_style_box(UiTokens.box(UiTokens.INK.lerp(UiTokens.SLATE, 0.3), 17, 0), strip)
