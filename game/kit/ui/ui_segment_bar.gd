class_name UiSegmentBar extends Control
## One bar split into labelled parts, for showing where an army is (with you, posted,
## hauling, in camp). The bar is proportional; the legend under it has equal columns so
## a tiny segment still has a readable number.

var _segments: Array[Dictionary] = []
var _shown: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	custom_minimum_size = Vector2(300.0, 50.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Each segment is {"label": String, "value": int, "color": Color | token name | hex}.
func set_segments(segments: Array, animate: bool = true) -> void:
	var next: Array[Dictionary] = []
	for item: Variant in segments:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			next.append({
				"label": str(d.get("label", "")),
				"value": maxi(0, int(d.get("value", 0))),
				"color": UiTokens.color_of(d.get("color", "fog"), UiTokens.FOG),
			})
	var reshape: bool = next.size() != _segments.size()
	_segments = next
	if reshape or not animate:
		_shown.resize(_segments.size())
		for i: int in _segments.size():
			_shown[i] = float(_segments[i]["value"] as int)
	else:
		set_process(true)
	queue_redraw()


func segment_count() -> int:
	return _segments.size()


func total() -> int:
	var sum: int = 0
	for seg: Dictionary in _segments:
		sum += seg["value"] as int
	return sum


func advance(delta: float) -> void:
	var settled: bool = true
	for i: int in _segments.size():
		var target: float = float(_segments[i]["value"] as int)
		_shown[i] = lerpf(_shown[i], target, 1.0 - exp(-delta * 16.0))
		if absf(_shown[i] - target) < 0.05:
			_shown[i] = target
		else:
			settled = false
	if settled:
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _draw() -> void:
	var n: int = _segments.size()
	if n == 0:
		return
	var bar: Rect2 = Rect2(0.0, 0.0, size.x, 22.0)
	draw_style_box(UiTokens.box(UiTokens.SLATE, 11), bar)
	var sum: float = 0.0
	for v: float in _shown:
		sum += v
	var inner: Rect2 = bar.grow(-float(UiTokens.BORDER))
	if sum > 0.0:
		var x: float = inner.position.x
		for i: int in n:
			var w: float = inner.size.x * _shown[i] / sum
			if w <= 0.0:
				continue
			var col: Color = _segments[i]["color"] as Color
			draw_rect(Rect2(x, inner.position.y, w, inner.size.y), col)
			draw_rect(Rect2(x, inner.position.y, w, 4.0), col.lightened(0.25))
			x += w
			if x < inner.end.x - 1.0:
				draw_rect(Rect2(x - 1.5, inner.position.y, 3.0, inner.size.y), UiTokens.INK)
		# Re-stroke the pill so the square segment ends are trimmed to the rounded border.
		var frame: StyleBoxFlat = UiTokens.box(Color(0.0, 0.0, 0.0, 0.0), 11)
		draw_style_box(frame, bar)
	var col_w: float = size.x / float(n)
	for i: int in n:
		var seg: Dictionary = _segments[i]
		var value: String = str(seg["value"] as int)
		var label: String = seg["label"] as String
		var vw: float = UiTokens.text_width(value, 20)
		var label_size: int = UiTokens.fit_size(label, UiTokens.SIZE_CAPTION, col_w - vw - 12.0)
		var lw: float = UiTokens.text_width(label, label_size)
		var x0: float = col_w * float(i) + (col_w - vw - 5.0 - lw) * 0.5
		var row: Rect2 = Rect2(x0, 26.0, vw + 2.0, 24.0)
		UiTokens.draw_text(self, row, value, 20, (seg["color"] as Color).lightened(0.2), true, UiTokens.OUTLINE,
				HORIZONTAL_ALIGNMENT_LEFT, false)
		UiTokens.draw_text(self, Rect2(x0 + vw + 5.0, 27.0, lw + 2.0, 24.0), label, label_size, UiTokens.PAPER, true,
				UiTokens.OUTLINE, HORIZONTAL_ALIGNMENT_LEFT, false)
