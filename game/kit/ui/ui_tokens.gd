class_name UiTokens extends RefCounted
## Design tokens for the UI kit: every colour, size, font and motion curve lives here so a
## widget never invents its own. One rule everywhere: colour says who, shape says what happened.

const INK: Color = Color("101522")
const SLATE: Color = Color("1C2540")
const FOG: Color = Color("8A93A6")
const PAPER: Color = Color("F6F1E4")
const BLUE: Color = Color("2F7DFF")
const RED: Color = Color("F0433A")
const GOLD: Color = Color("FFD166")
const MINT: Color = Color("3DDC97")
const VIOLET: Color = Color("9B6BFF")
## Medal metals. Gold is the reward token; bronze and silver exist only on medals.
const BRONZE: Color = Color("D98A4E")
const SILVER: Color = Color("C9D3E0")

const RADIUS_CARD: int = 14
const RADIUS_PILL: int = 22
const BORDER: int = 4
const LIP: int = 6
## Ink outline on any text that sits straight on the world.
const OUTLINE: int = 4

const SIZE_HERO: int = 56
const SIZE_TITLE: int = 36
const SIZE_HEAD: int = 24
const SIZE_BODY: int = 18
const SIZE_CAPTION: int = 14

## 72 canvas px is 48 CSS px on a 360 px wide phone: the smallest comfortable thumb target.
const HIT_MIN: float = 72.0
const BUTTON_BIG: Vector2 = Vector2(420.0, 88.0)
const BUTTON_SMALL: Vector2 = Vector2(200.0, 72.0)
const ICON_BUTTON: Vector2 = Vector2(72.0, 72.0)
const BADGE: Vector2 = Vector2(124.0, 56.0)
const CANVAS: Vector2 = Vector2(540.0, 960.0)
## Side margin of every band, and the widest the HUD column grows on a tablet.
const MARGIN: float = 12.0
const COLUMN_MAX: float = 600.0

## Digits sit in fixed cells this many em wide so a changing counter never shifts its neighbours.
const DIGIT_CELL: float = 0.6
## Baseline offset from a row's centre that centres Fredoka's capitals and digits by eye.
const CAP_CENTER: float = 0.35

## Motion, in seconds. One simulation tick is 1/60 s; the pitch counts in ticks.
const T_ARRIVE: float = 10.0 / 60.0
const T_LEAVE: float = 7.0 / 60.0
const T_PUNCH: float = 8.0 / 60.0
const T_SCREEN: float = 14.0 / 60.0
const T_COUNT: float = 12.0 / 60.0
## Same-direction deltas inside this window merge into one floater ("-30", not thirty "-1").
const T_MERGE: float = 15.0 / 60.0
const ARRIVE_OVERSHOOT: float = 1.12
const PUNCH_SCALE: float = 1.18

const FONT_BOLD_PATH: String = "res://kit/ui/fonts/Fredoka-700.ttf"
const FONT_BODY_PATH: String = "res://kit/ui/fonts/Fredoka-500.ttf"

## The font has no arrow glyph, and forecasts ("12 → 24") are everywhere, so the text
## drawer strokes this one character itself.
const ARROW: String = "→"

static var _font_bold: Font = null
static var _font_body: Font = null
static var _theme: Theme = null
static var _boxes: Dictionary = {}


static func font_bold() -> Font:
	if _font_bold == null:
		_font_bold = load(FONT_BOLD_PATH) as Font
	return _font_bold


static func font_body() -> Font:
	if _font_body == null:
		_font_body = load(FONT_BODY_PATH) as Font
	return _font_body


static func font(bold: bool) -> Font:
	return font_bold() if bold else font_body()


## One shared Theme: put it on a root Control and every stock Control below it (Label,
## Button, RichTextLabel) picks up Fredoka. Kit widgets draw their own text with the same fonts.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t: Theme = Theme.new()
	t.default_font = font_body()
	t.default_font_size = SIZE_BODY
	for type_name: String in ["Label", "Button", "RichTextLabel", "LineEdit", "CheckButton"]:
		t.set_font("font", type_name, font_body())
		t.set_font_size("font_size", type_name, SIZE_BODY)
	t.set_font("normal_font", "RichTextLabel", font_body())
	t.set_font("bold_font", "RichTextLabel", font_bold())
	t.set_color("font_color", "Label", PAPER)
	t.set_color("font_outline_color", "Label", INK)
	t.set_type_variation("UiHeading", "Label")
	t.set_font("font", "UiHeading", font_bold())
	t.set_font_size("font_size", "UiHeading", SIZE_TITLE)
	t.set_type_variation("UiCaption", "Label")
	t.set_font("font", "UiCaption", font_bold())
	t.set_font_size("font_size", "UiCaption", SIZE_CAPTION)
	t.set_color("font_color", "UiCaption", FOG)
	_theme = t
	return _theme


## Accepts a Color, a token name ("blue", "gold"...) or a hex string, so sims can send plain strings.
static func color_of(value: Variant, fallback: Color = PAPER) -> Color:
	if value is Color:
		return value as Color
	if value is String or value is StringName:
		var name: String = String(value).to_lower()
		match name:
			"ink": return INK
			"slate", "info": return SLATE
			"fog": return FOG
			"paper": return PAPER
			"blue", "ally", "you": return BLUE
			"red", "enemy": return RED
			"gold", "warn": return GOLD
			"mint", "good": return MINT
			"violet", "neutral", "bad", "hazard": return VIOLET
			"bronze": return BRONZE
			"silver": return SILVER
		if Color.html_is_valid(name):
			return Color.html(name)
	return fallback


static func team_color(team: String) -> Color:
	return color_of(team, VIOLET)


## Paper on dark faces, Ink on light ones: the only two text colours on a filled shape.
static func text_on(face: Color) -> Color:
	return INK if face.get_luminance() > 0.55 else PAPER


## The darker lip under a pressable, and the shade side of any raised shape.
static func lip_of(face: Color) -> Color:
	return face.darkened(0.38)


static func medal_color(tier: int) -> Color:
	match tier:
		1: return BRONZE
		2: return SILVER
		3: return GOLD
	return SLATE


## Cached flat boxes: widgets draw the same few shapes thousands of times.
static func box(fill: Color, radius: int = RADIUS_CARD, border: int = BORDER,
		border_color: Color = INK) -> StyleBoxFlat:
	var key: String = "%s|%d|%d|%s" % [fill.to_html(), radius, border, border_color.to_html()]
	if _boxes.has(key):
		return _boxes[key] as StyleBoxFlat
	# Colours animate (drain, flash), so the cache would grow without a cap.
	if _boxes.size() > 512:
		_boxes.clear()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_color
	sb.anti_aliasing = true
	sb.corner_detail = 8
	_boxes[key] = sb
	return sb


## A raised shape: lip-coloured base, then the face `lift` px above it. `lift` 0 is pressed flat.
static func draw_raised(ci: CanvasItem, rect: Rect2, face: Color, radius: int, lift: float,
		lip: float = float(LIP)) -> Rect2:
	var base: Rect2 = Rect2(rect.position.x, rect.position.y + lip, rect.size.x, rect.size.y - lip)
	ci.draw_style_box(box(lip_of(face), radius), base)
	var top: Rect2 = Rect2(rect.position.x, rect.position.y + lip - lift, rect.size.x, rect.size.y - lip)
	ci.draw_style_box(box(face, radius), top)
	# A soft top highlight is what makes the face read as moulded plastic instead of flat fill.
	var gloss: Rect2 = Rect2(top.position.x + 7.0, top.position.y + 7.0, top.size.x - 14.0,
			maxf(4.0, top.size.y * 0.34))
	if gloss.size.x > 8.0:
		ci.draw_style_box(box(Color(1.0, 1.0, 1.0, 0.16), maxi(2, radius - 8), 0), gloss)
	return top


## An antialiased filled circle; the stock default is aliased and shows at token size.
static func disc(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	ci.draw_circle(center, radius, color, true, -1.0, true)


# --- motion curves: arrive, leave, punch. Nothing else moves. ---

## 0..1 with a small overshoot past 1 before settling.
static func arrive(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0) - 1.0
	var s: float = 1.9
	return 1.0 + x * x * ((s + 1.0) * x + s)


## 0..1 cubic-out.
static func leave(t: float) -> float:
	var x: float = 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - x * x * x


## Scale factor for a value-change punch: 1 up to PUNCH_SCALE and back to 1.
static func punch(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return 1.0 + (PUNCH_SCALE - 1.0) * sin(x * PI)


# --- text. Runs of ordinary characters keep the font's kerning; digits get fixed cells. ---

static func _is_digit(code: int) -> bool:
	return code >= 48 and code <= 57


static func _digit_cell(size: int) -> float:
	return roundf(float(size) * DIGIT_CELL)


static func _arrow_width(size: int) -> float:
	return roundf(float(size) * 0.9)


## Splits text into drawable runs: "d" one digit, "a" the stroked arrow, "t" kerned text.
static func _runs(text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var buf: String = ""
	for i: int in text.length():
		var ch: String = text[i]
		var code: int = text.unicode_at(i)
		if _is_digit(code) or ch == ARROW:
			if buf != "":
				out.append({"k": "t", "s": buf})
				buf = ""
			out.append({"k": "d" if ch != ARROW else "a", "s": ch})
		else:
			buf += ch
	if buf != "":
		out.append({"k": "t", "s": buf})
	return out


static func text_width(text: String, size: int, bold: bool = true) -> float:
	var f: Font = font(bold)
	var w: float = 0.0
	for run: Dictionary in _runs(text):
		match run["k"] as String:
			"d": w += _digit_cell(size)
			"a": w += _arrow_width(size)
			_: w += f.get_string_size(run["s"] as String, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	return w


## Largest size not above `size` at which `text` fits `max_width`.
static func fit_size(text: String, size: int, max_width: float, bold: bool = true,
		min_size: int = 10) -> int:
	var s: int = size
	while s > min_size and text_width(text, s, bold) > max_width:
		s -= 1
	return s


## Draws one line centred vertically in `rect`. Returns the width drawn. With `fit` the
## size shrinks until the line fits the rect, so a long label never clips.
static func draw_text(ci: CanvasItem, rect: Rect2, text: String, size: int, color: Color,
		bold: bool = true, outline: int = 0, halign: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER,
		fit: bool = true, outline_color: Color = INK) -> float:
	if text == "":
		return 0.0
	var s: int = fit_size(text, size, rect.size.x, bold) if fit else size
	var f: Font = font(bold)
	var runs: Array[Dictionary] = _runs(text)
	var w: float = text_width(text, s, bold)
	var x: float = rect.position.x
	match halign:
		HORIZONTAL_ALIGNMENT_CENTER: x += (rect.size.x - w) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT: x += rect.size.x - w
	var base: float = roundf(rect.position.y + rect.size.y * 0.5 + float(s) * CAP_CENTER)
	x = roundf(x)
	# Two passes: every outline first, so one character's outline never covers its neighbour's fill.
	var passes: Array[int] = [0, 1] if outline > 0 else [1]
	for pass_id: int in passes:
		var cx: float = x
		var col: Color = outline_color if pass_id == 0 else color
		if pass_id == 0:
			col.a *= color.a
		for run: Dictionary in runs:
			var str_part: String = run["s"] as String
			match run["k"] as String:
				"d":
					var cell: float = _digit_cell(s)
					var gw: float = f.get_char_size(str_part.unicode_at(0), s).x
					var gp: Vector2 = Vector2(cx + (cell - gw) * 0.5, base)
					if pass_id == 0:
						ci.draw_char_outline(f, gp, str_part, s, outline, col)
					else:
						ci.draw_char(f, gp, str_part, s, col)
					cx += cell
				"a":
					var aw: float = _arrow_width(s)
					_draw_arrow(ci, Rect2(cx, base - float(s) * 0.72, aw, float(s) * 0.72), s, col,
							float(outline) if pass_id == 0 else 0.0)
					cx += aw
				_:
					var p: Vector2 = Vector2(cx, base)
					if pass_id == 0:
						ci.draw_string_outline(f, p, str_part, HORIZONTAL_ALIGNMENT_LEFT, -1.0, s, outline, col)
					else:
						ci.draw_string(f, p, str_part, HORIZONTAL_ALIGNMENT_LEFT, -1.0, s, col)
					cx += f.get_string_size(str_part, HORIZONTAL_ALIGNMENT_LEFT, -1.0, s).x
	return w


static func _draw_arrow(ci: CanvasItem, cell: Rect2, size: int, color: Color, grow: float) -> void:
	var w: float = maxf(2.0, float(size) * 0.14) + grow
	var mid: float = cell.position.y + cell.size.y * 0.5
	var x0: float = cell.position.x + cell.size.x * 0.16
	var x1: float = cell.position.x + cell.size.x * 0.84
	var head: float = cell.size.y * 0.26
	ci.draw_line(Vector2(x0, mid), Vector2(x1, mid), color, w, true)
	ci.draw_polyline(PackedVector2Array([Vector2(x1 - head, mid - head), Vector2(x1, mid),
			Vector2(x1 - head, mid + head)]), color, w, true)
	for p: Vector2 in [Vector2(x0, mid), Vector2(x1, mid), Vector2(x1 - head, mid - head),
			Vector2(x1 - head, mid + head)]:
		disc(ci, p, w * 0.5, color)


## Greedy word wrap with the kit's own measuring, so wrapped text and drawn text always agree.
static func wrap_lines(text: String, size: int, max_width: float, bold: bool = false) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for paragraph: String in text.split("\n"):
		var line: String = ""
		for word: String in paragraph.split(" ", false):
			var candidate: String = word if line == "" else line + " " + word
			if line != "" and text_width(candidate, size, bold) > max_width:
				lines.append(line)
				line = word
			else:
				line = candidate
		lines.append(line)
	return lines


## Time as m:ss for timeline axes and stat values.
static func clock_text(seconds: int) -> String:
	var s: int = maxi(0, seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [s / 60, s % 60]
