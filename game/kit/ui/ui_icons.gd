class_name UiIcons extends RefCounted
## Every icon in the kit, drawn as strokes and simple fills. The embedded font has no
## symbol glyphs and a font icon would not match the 4 px Ink line weight anyway.

const NAMES: PackedStringArray = [
	"pause", "play", "back", "gear", "sound", "sound_off", "music", "music_off", "retry",
	"menu", "check", "up", "down", "flag", "warn", "thumb", "stick", "wall", "heart",
	"flame", "star", "clock", "close", "next", "skull", "plus",
]


static func has(icon: String) -> bool:
	return NAMES.has(icon)


static func _stroke(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	ci.draw_polyline(pts, color, width, true)
	# Round caps and joints: polylines end square, which looks sharp next to rounded cards.
	for p: Vector2 in pts:
		UiTokens.disc(ci, p, width * 0.5, color)


static func _poly(pts: Array, center: Vector2, half: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Variant in pts:
		out.append(center + (p as Vector2) * half)
	return out


static func star_points(center: Vector2, outer: float, inner: float, points: int = 5,
		spin: float = 0.0) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in points * 2:
		var r: float = outer if i % 2 == 0 else inner
		var a: float = spin - PI * 0.5 + float(i) * PI / float(points)
		out.append(center + Vector2(cos(a), sin(a)) * r)
	return out


static func heart_points(center: Vector2, half: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in 28:
		var t: float = float(i) / 28.0 * TAU
		var x: float = 16.0 * pow(sin(t), 3.0)
		var y: float = 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		out.append(center + Vector2(x, -y + 2.5) / 17.0 * half)
	return out


## A filled shape with the kit's Ink edge.
static func draw_filled(ci: CanvasItem, pts: PackedVector2Array, fill: Color, edge: Color,
		edge_width: float) -> void:
	ci.draw_colored_polygon(pts, fill)
	if edge_width > 0.0:
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		_stroke(ci, closed, edge, edge_width)


## Draws `icon` centred on `center` inside a square `size` px wide, in one colour.
static func draw(ci: CanvasItem, icon: String, center: Vector2, size: float, color: Color,
		width: float = -1.0) -> void:
	var h: float = size * 0.5
	var w: float = width if width > 0.0 else maxf(3.0, size * 0.14)
	match icon:
		"pause":
			var bar: Vector2 = Vector2(h * 0.36, h * 1.3)
			for sx: float in [-0.42, 0.42]:
				var r: Rect2 = Rect2(center + Vector2(sx * h, 0.0) - bar * 0.5, bar)
				ci.draw_style_box(UiTokens.box(color, int(bar.x * 0.4), 0), r)
		"play":
			draw_filled(ci, _poly([Vector2(-0.5, -0.7), Vector2(0.75, 0.0), Vector2(-0.5, 0.7)], center, h),
					color, color, w * 0.6)
		"back":
			_stroke(ci, _poly([Vector2(0.3, -0.7), Vector2(-0.45, 0.0), Vector2(0.3, 0.7)], center, h), color, w)
		"next":
			_stroke(ci, _poly([Vector2(-0.3, -0.7), Vector2(0.45, 0.0), Vector2(-0.3, 0.7)], center, h), color, w)
		"up":
			_stroke(ci, _poly([Vector2(-0.7, 0.35), Vector2(0.0, -0.4), Vector2(0.7, 0.35)], center, h), color, w)
		"down":
			_stroke(ci, _poly([Vector2(-0.7, -0.35), Vector2(0.0, 0.4), Vector2(0.7, -0.35)], center, h), color, w)
		"check":
			_stroke(ci, _poly([Vector2(-0.7, 0.05), Vector2(-0.2, 0.55), Vector2(0.75, -0.5)], center, h), color, w)
		"close":
			_stroke(ci, _poly([Vector2(-0.6, -0.6), Vector2(0.6, 0.6)], center, h), color, w)
			_stroke(ci, _poly([Vector2(0.6, -0.6), Vector2(-0.6, 0.6)], center, h), color, w)
		"plus":
			_stroke(ci, _poly([Vector2(-0.7, 0.0), Vector2(0.7, 0.0)], center, h), color, w)
			_stroke(ci, _poly([Vector2(0.0, -0.7), Vector2(0.0, 0.7)], center, h), color, w)
		"gear":
			for i: int in 8:
				var a: float = float(i) * TAU / 8.0
				var d: Vector2 = Vector2(cos(a), sin(a))
				_stroke(ci, PackedVector2Array([center + d * h * 0.55, center + d * h * 0.9]), color, w)
			ci.draw_arc(center, h * 0.5, 0.0, TAU, 24, color, w, true)
		"sound", "sound_off":
			draw_filled(ci, _poly([Vector2(-0.85, -0.25), Vector2(-0.5, -0.25), Vector2(-0.05, -0.65),
					Vector2(-0.05, 0.65), Vector2(-0.5, 0.25), Vector2(-0.85, 0.25)], center, h), color, color, w * 0.5)
			if icon == "sound":
				ci.draw_arc(center + Vector2(h * 0.05, 0.0), h * 0.45, -0.85, 0.85, 10, color, w, true)
				ci.draw_arc(center + Vector2(h * 0.05, 0.0), h * 0.85, -0.75, 0.75, 12, color, w, true)
			else:
				_stroke(ci, _poly([Vector2(0.3, -0.35), Vector2(0.9, 0.35)], center, h), color, w)
				_stroke(ci, _poly([Vector2(0.9, -0.35), Vector2(0.3, 0.35)], center, h), color, w)
		"music", "music_off":
			_stroke(ci, _poly([Vector2(-0.3, 0.5), Vector2(-0.3, -0.65), Vector2(0.6, -0.8),
					Vector2(0.6, 0.3)], center, h), color, w)
			UiTokens.disc(ci, center + Vector2(-0.52, 0.5) * h, h * 0.28, color)
			UiTokens.disc(ci, center + Vector2(0.38, 0.3) * h, h * 0.28, color)
			if icon == "music_off":
				_stroke(ci, _poly([Vector2(-0.85, -0.85), Vector2(0.85, 0.85)], center, h), color, w)
		"retry":
			ci.draw_arc(center, h * 0.68, -PI * 0.35, PI * 1.25, 24, color, w, true)
			var tip: Vector2 = center + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * h * 0.68
			_stroke(ci, PackedVector2Array([tip + Vector2(-0.5, -0.12) * h, tip,
					tip + Vector2(0.1, -0.52) * h]), color, w)
			UiTokens.disc(ci, center + Vector2(cos(PI * 1.25), sin(PI * 1.25)) * h * 0.68, w * 0.5, color)
		"menu":
			for sy: float in [-0.55, 0.0, 0.55]:
				_stroke(ci, _poly([Vector2(-0.7, sy), Vector2(0.7, sy)], center, h), color, w)
		"flag":
			_stroke(ci, _poly([Vector2(-0.5, -0.85), Vector2(-0.5, 0.9)], center, h), color, w)
			draw_filled(ci, _poly([Vector2(-0.5, -0.8), Vector2(0.75, -0.42), Vector2(-0.5, 0.0)], center, h),
					color, color, w * 0.5)
		"warn":
			_stroke(ci, _poly([Vector2(0.0, -0.8), Vector2(0.85, 0.7), Vector2(-0.85, 0.7),
					Vector2(0.0, -0.8)], center, h), color, w)
			_stroke(ci, _poly([Vector2(0.0, -0.22), Vector2(0.0, 0.16)], center, h), color, w)
			UiTokens.disc(ci, center + Vector2(0.0, 0.44) * h, w * 0.55, color)
		"thumb":
			UiTokens.disc(ci, center + Vector2(0.0, -0.3) * h, h * 0.3, color)
			_stroke(ci, _poly([Vector2(0.0, -0.1), Vector2(0.0, 0.7)], center, h), color, w * 1.7)
			ci.draw_arc(center + Vector2(0.0, -0.3) * h, h * 0.62, -PI * 0.85, -PI * 0.15, 10, color, w * 0.7, true)
		"stick":
			UiTokens.disc(ci, center + Vector2(0.0, -0.52) * h, h * 0.3, color)
			_stroke(ci, _poly([Vector2(0.0, -0.2), Vector2(0.0, 0.3)], center, h), color, w)
			_stroke(ci, _poly([Vector2(-0.5, -0.1), Vector2(0.0, 0.05), Vector2(0.5, -0.1)], center, h), color, w)
			_stroke(ci, _poly([Vector2(-0.4, 0.85), Vector2(0.0, 0.3), Vector2(0.4, 0.85)], center, h), color, w)
		"wall":
			_stroke(ci, _poly([Vector2(-0.8, 0.75), Vector2(-0.8, -0.6), Vector2(-0.4, -0.6),
					Vector2(-0.4, -0.25), Vector2(-0.15, -0.25), Vector2(-0.15, -0.6), Vector2(0.15, -0.6),
					Vector2(0.15, -0.25), Vector2(0.4, -0.25), Vector2(0.4, -0.6), Vector2(0.8, -0.6),
					Vector2(0.8, 0.75), Vector2(-0.8, 0.75)], center, h), color, w)
		"heart":
			draw_filled(ci, heart_points(center, h * 0.95), color, color, 0.0)
		"flame":
			draw_filled(ci, _poly([Vector2(0.0, -0.9), Vector2(0.55, -0.1), Vector2(0.6, 0.4),
					Vector2(0.3, 0.8), Vector2(-0.3, 0.8), Vector2(-0.6, 0.4), Vector2(-0.45, -0.15),
					Vector2(-0.15, 0.1)], center, h), color, color, w * 0.4)
		"star":
			draw_filled(ci, star_points(center, h * 0.92, h * 0.42), color, color, w * 0.4)
		"clock":
			ci.draw_arc(center, h * 0.78, 0.0, TAU, 28, color, w, true)
			_stroke(ci, _poly([Vector2(0.0, -0.42), Vector2(0.0, 0.0), Vector2(0.32, 0.2)], center, h), color, w)
		"skull":
			ci.draw_arc(center + Vector2(0.0, -0.12) * h, h * 0.66, PI * 0.82, PI * 2.18, 20, color, w, true)
			_stroke(ci, _poly([Vector2(-0.42, 0.36), Vector2(-0.42, 0.74), Vector2(0.42, 0.74),
					Vector2(0.42, 0.36)], center, h), color, w)
			UiTokens.disc(ci, center + Vector2(-0.26, -0.12) * h, h * 0.16, color)
			UiTokens.disc(ci, center + Vector2(0.26, -0.12) * h, h * 0.16, color)
		_:
			ci.draw_arc(center, h * 0.6, 0.0, TAU, 20, color, w, true)
