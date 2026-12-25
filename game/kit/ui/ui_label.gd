class_name UiLabel extends Control
## Text drawn with the kit's own measuring: tabular digits, the stroked arrow and an
## optional Ink outline. Stock Labels cannot do the first two, so kit screens use this.

var text: String = ""
var font_size: int = UiTokens.SIZE_BODY
var color: Color = UiTokens.PAPER
var bold: bool = false
var outline: int = 0
var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER
var wrap: bool = false
## Extra px between wrapped lines.
var line_gap: float = 4.0

var _lines: PackedStringArray = PackedStringArray()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_text: String, p_size: int, p_color: Color, p_bold: bool = false, p_outline: int = 0,
		p_wrap: bool = false) -> UiLabel:
	font_size = p_size
	color = p_color
	bold = p_bold
	outline = p_outline
	wrap = p_wrap
	set_text(p_text)
	return self


func set_text(value: String) -> void:
	text = value
	_reflow()


func set_color(value: Color) -> void:
	color = value
	queue_redraw()


func line_height() -> float:
	return float(font_size) + 6.0


func line_count() -> int:
	return maxi(1, _lines.size())


## Height the text needs at `width`, so a parent laying out by hand can reserve it.
func height_for(width: float) -> float:
	var n: int = UiTokens.wrap_lines(text, font_size, width, bold).size() if wrap else 1
	return float(maxi(1, n)) * line_height() + float(maxi(0, n - 1)) * line_gap


func _reflow() -> void:
	if wrap and size.x > 1.0:
		_lines = UiTokens.wrap_lines(text, font_size, size.x, bold)
	else:
		_lines = PackedStringArray([text])
	update_minimum_size()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_reflow()


func _get_minimum_size() -> Vector2:
	if wrap:
		return Vector2(0.0, float(line_count()) * line_height() + float(line_count() - 1) * line_gap)
	return Vector2(UiTokens.text_width(text, font_size, bold), line_height())


func _draw() -> void:
	var y: float = 0.0
	var total: float = float(_lines.size()) * line_height() + float(_lines.size() - 1) * line_gap
	y = maxf(0.0, (size.y - total) * 0.5)
	for line: String in _lines:
		UiTokens.draw_text(self, Rect2(0.0, y, size.x, line_height()), line, font_size, color, bold,
				outline, align, not wrap)
		y += line_height() + line_gap
