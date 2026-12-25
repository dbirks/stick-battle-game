class_name UiTimelineStrip extends Control
## The run as one line: a sample a second (army size, usually), with labelled marks at
## the moments that mattered. This is where a player sees the gate where the run turned.

const SAMPLE_MAX: int = 360

var _samples: PackedInt32Array = PackedInt32Array()
var _marks: Array[Dictionary] = []
var _color: Color = UiTokens.BLUE
var _end_good: bool = true
var _reveal: float = 1.0


func _init() -> void:
	custom_minimum_size = Vector2(300.0, 96.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Accepts a PackedInt32Array or an Array of ints; anything past 360 samples is dropped.
func set_samples(samples: Variant) -> void:
	var out: PackedInt32Array = PackedInt32Array()
	if samples is PackedInt32Array or samples is Array:
		for v: Variant in samples:
			if out.size() >= SAMPLE_MAX:
				break
			out.append(maxi(0, int(v)))
	_samples = out
	queue_redraw()


func sample_count() -> int:
	return _samples.size()


## Marks are [[second, label], ...]; malformed entries are skipped.
func set_marks(marks: Variant) -> void:
	_marks.clear()
	if marks is Array:
		for item: Variant in marks:
			if item is Array and (item as Array).size() >= 2:
				var pair: Array = item as Array
				_marks.append({"second": int(pair[0]), "label": str(pair[1])})
	queue_redraw()


func mark_count() -> int:
	return _marks.size()


func set_color(value: Variant) -> void:
	_color = UiTokens.color_of(value, UiTokens.BLUE)
	queue_redraw()


## The end pip is a Gold star for a win and a Fog cross for a loss.
func set_end_good(value: bool) -> void:
	_end_good = value
	queue_redraw()


## 0..1 of the line drawn, left to right, for the result screen's draw-on.
func set_reveal(value: float) -> void:
	var r: float = clampf(value, 0.0, 1.0)
	if not is_equal_approx(r, _reveal):
		_reveal = r
		queue_redraw()


func _draw() -> void:
	draw_style_box(UiTokens.box(UiTokens.INK.lerp(UiTokens.SLATE, 0.45), UiTokens.RADIUS_CARD), Rect2(Vector2.ZERO, size))
	var plot: Rect2 = Rect2(14.0, 30.0, size.x - 28.0, size.y - 30.0 - 22.0)
	var n: int = _samples.size()
	var axis: Color = UiTokens.FOG.lerp(UiTokens.SLATE, 0.3)
	draw_line(Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), axis, 2.0)
	UiTokens.draw_text(self, Rect2(plot.position.x, plot.end.y + 2.0, 60.0, 18.0), "0:00", 12, axis, true, 0,
			HORIZONTAL_ALIGNMENT_LEFT)
	if n < 2:
		UiTokens.draw_text(self, plot, "NO TIMELINE", UiTokens.SIZE_CAPTION, axis)
		return
	UiTokens.draw_text(self, Rect2(plot.end.x - 60.0, plot.end.y + 2.0, 60.0, 18.0), UiTokens.clock_text(n - 1), 12,
			axis, true, 0, HORIZONTAL_ALIGNMENT_RIGHT)
	var peak: int = 1
	for v: int in _samples:
		peak = maxi(peak, v)
	var limit_x: float = plot.position.x + plot.size.x * _reveal
	# The filled area is drawn as thin columns: a polygon would fail to triangulate on a flat run.
	var fill: Color = Color(_color, 0.32)
	var x: float = plot.position.x
	while x < limit_x:
		var y: float = _y_at(plot, (x - plot.position.x) / plot.size.x, peak)
		draw_rect(Rect2(x, y, 2.0, plot.end.y - y), fill)
		x += 2.0
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		var px: float = plot.position.x + plot.size.x * float(i) / float(n - 1)
		if px > limit_x:
			break
		pts.append(Vector2(px, _y_of(plot, _samples[i], peak)))
	if pts.size() >= 2:
		draw_polyline(pts, UiTokens.INK, 7.0, true)
		draw_polyline(pts, _color.lightened(0.3), 3.0, true)
	var last_label_end: float = -1000.0
	for mark: Dictionary in _marks:
		var sec: int = clampi(mark["second"] as int, 0, n - 1)
		var mx: float = plot.position.x + plot.size.x * float(sec) / float(n - 1)
		if mx > limit_x:
			continue
		var my: float = _y_of(plot, _samples[sec], peak)
		var label: String = mark["label"] as String
		var lw: float = UiTokens.text_width(label, 13)
		var lx: float = clampf(mx - lw * 0.5, 8.0, size.x - lw - 8.0)
		# Labels that would collide drop to a pip only; the pip still shows something happened.
		if lx > last_label_end + 6.0:
			draw_line(Vector2(mx, 24.0), Vector2(mx, my), Color(UiTokens.PAPER, 0.35), 2.0)
			UiTokens.draw_text(self, Rect2(lx, 5.0, lw + 2.0, 20.0), label, 13, UiTokens.PAPER, true, 0,
					HORIZONTAL_ALIGNMENT_LEFT, false)
			last_label_end = lx + lw
		UiTokens.disc(self, Vector2(mx, my), 6.5, UiTokens.INK)
		UiTokens.disc(self, Vector2(mx, my), 4.0, UiTokens.GOLD)
	if _reveal >= 1.0:
		var end: Vector2 = Vector2(plot.end.x, _y_of(plot, _samples[n - 1], peak))
		UiTokens.disc(self, end, 9.0, UiTokens.INK)
		if _end_good:
			UiIcons.draw(self, "star", end, 14.0, UiTokens.GOLD)
		else:
			UiTokens.disc(self, end, 6.5, UiTokens.FOG)
			UiIcons.draw(self, "close", end, 7.0, UiTokens.INK, 2.5)


func _y_of(plot: Rect2, value: int, peak: int) -> float:
	return plot.end.y - (plot.size.y - 4.0) * float(value) / float(peak)


func _y_at(plot: Rect2, t: float, peak: int) -> float:
	var f: float = clampf(t, 0.0, 1.0) * float(_samples.size() - 1)
	var i: int = mini(int(f), _samples.size() - 2)
	var v: float = lerpf(float(_samples[i]), float(_samples[i + 1]), f - float(i))
	return plot.end.y - (plot.size.y - 4.0) * v / float(peak)
