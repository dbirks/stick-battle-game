class_name UiBriefRow extends Control
## One line of a briefing: an icon disc, a small tag (GOAL, DANGER, THUMB) and one
## sentence. The thumb row's disc animates a drag so the gesture is shown, not described.

const DISC: float = 56.0

var _tag: String = ""
var _text: String = ""
var _icon: String = "flag"
var _tone: Color = UiTokens.MINT
var _lines: PackedStringArray = PackedStringArray()
var _t: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300.0, 64.0)


func setup(tag: String, text: String, icon: String, tone: Variant) -> UiBriefRow:
	_tag = tag
	_text = text
	_icon = icon
	_tone = UiTokens.color_of(tone, UiTokens.MINT)
	set_process(icon == "thumb")
	_reflow()
	return self


func get_tag() -> String:
	return _tag


func get_text() -> String:
	return _text


func _text_width() -> float:
	return maxf(60.0, size.x - DISC - 14.0)


func _reflow() -> void:
	_lines = UiTokens.wrap_lines(_text, 20, _text_width(), false)
	custom_minimum_size.y = maxf(64.0, 20.0 + float(_lines.size()) * 26.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_reflow()


func _process(delta: float) -> void:
	_t = fmod(_t + delta, 1.8)
	queue_redraw()


func _draw() -> void:
	var c: Vector2 = Vector2(DISC * 0.5, size.y * 0.5)
	UiTokens.disc(self, c + Vector2(0.0, 3.0), DISC * 0.5, UiTokens.INK)
	UiTokens.disc(self, c, DISC * 0.5, UiTokens.INK)
	UiTokens.disc(self, c, DISC * 0.5 - 4.0, _tone)
	var ink: Color = UiTokens.text_on(_tone)
	if _icon == "thumb":
		# A fingertip sliding side to side with a fading trail: the one-finger drag, in a loop.
		var k: float = sin(_t / 1.8 * TAU)
		var tip: Vector2 = c + Vector2(k * 12.0, 2.0)
		for i: int in 4:
			var back: float = sin((_t - float(i + 1) * 0.07) / 1.8 * TAU)
			UiTokens.disc(self, c + Vector2(back * 12.0, 2.0), 6.0 - float(i), Color(ink, 0.22 - float(i) * 0.04))
		UiTokens.disc(self, tip, 8.5, UiTokens.INK)
		UiTokens.disc(self, tip, 6.0, UiTokens.PAPER)
		UiIcons.draw(self, "back", c + Vector2(-20.0, 2.0), 9.0, ink, 3.0)
		UiIcons.draw(self, "next", c + Vector2(20.0, 2.0), 9.0, ink, 3.0)
	else:
		UiIcons.draw(self, _icon, c, DISC * 0.46, ink)
	var x: float = DISC + 14.0
	var block: float = 18.0 + float(_lines.size()) * 26.0
	var y: float = (size.y - block) * 0.5
	UiTokens.draw_text(self, Rect2(x, y, _text_width(), 18.0), _tag, UiTokens.SIZE_CAPTION,
			UiTokens.lip_of(_tone) if ink == UiTokens.INK else _tone.darkened(0.15), true, 0, HORIZONTAL_ALIGNMENT_LEFT)
	y += 18.0
	for line: String in _lines:
		UiTokens.draw_text(self, Rect2(x, y, _text_width(), 26.0), line, 20, UiTokens.INK, false, 0,
				HORIZONTAL_ALIGNMENT_LEFT)
		y += 26.0
