class_name UiChunkButton extends BaseButton
## The kit's pressable: a chunky face on a darker lip that collapses under the thumb.
## Two sizes (420x88 and 200x72), an optional icon, a hold mode and a small count label.

enum Kind { BIG, SMALL }

var _text: String = ""
var _tone: Color = UiTokens.GOLD
var _icon: String = ""
var _badge: String = ""
var _hold: bool = false
var _kind: Kind = Kind.BIG


func _init() -> void:
	custom_minimum_size = UiTokens.BUTTON_BIG
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(p_text: String, p_tone: Variant = UiTokens.GOLD, p_kind: Kind = Kind.BIG,
		p_icon: String = "") -> UiChunkButton:
	set_kind(p_kind)
	set_tone(p_tone)
	set_icon(p_icon)
	set_text(p_text)
	return self


func set_text(value: String) -> void:
	if _text != value:
		_text = value
		queue_redraw()


func get_text() -> String:
	return _text


func set_tone(value: Variant) -> void:
	_tone = UiTokens.color_of(value, UiTokens.GOLD)
	queue_redraw()


func set_icon(value: String) -> void:
	_icon = value
	queue_redraw()


func set_kind(value: Kind) -> void:
	_kind = value
	custom_minimum_size = UiTokens.BUTTON_BIG if value == Kind.BIG else UiTokens.BUTTON_SMALL


func set_enabled(value: bool) -> void:
	if disabled == value:
		disabled = not value
		queue_redraw()


func is_enabled() -> bool:
	return not disabled


## A count or cost shown in a small pill on the top-right corner; "" hides it.
func set_badge(value: String) -> void:
	if _badge != value:
		_badge = value
		queue_redraw()


func get_badge() -> String:
	return _badge


## Fire on touch-down instead of on release. Game actions use this: waiting for the
## finger to lift feels late in a run. Menu buttons keep release so a slide-off cancels.
func set_instant(value: bool) -> void:
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS if value else BaseButton.ACTION_MODE_BUTTON_RELEASE


## Hold buttons fire on touch-down and their owner also reports the release ("hold to brace").
func set_hold(value: bool) -> void:
	_hold = value
	if value:
		set_instant(true)


func is_hold() -> bool:
	return _hold


func _notification(what: int) -> void:
	# BaseButton redraws on its own for press and hover, but not when the parent resizes it.
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var lip: float = float(UiTokens.LIP)
	var down: bool = get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
	var face: Color = _tone
	var lift: float = 0.0 if down else lip
	if disabled:
		# A disabled button keeps its shape but loses its colour and half its lip: visibly not ready.
		face = _tone.lerp(UiTokens.FOG, 0.72)
		lift = lip * 0.5
	var radius: int = UiTokens.RADIUS_PILL
	var top: Rect2 = UiTokens.draw_raised(self, Rect2(Vector2.ZERO, size), face, radius, lift)
	var ink: Color = UiTokens.text_on(face)
	if disabled:
		ink = UiTokens.SLATE.lerp(face, 0.35)
	var text_size: int = UiTokens.SIZE_TITLE if _kind == Kind.BIG else UiTokens.SIZE_HEAD
	var outline: int = 0 if ink == UiTokens.INK or disabled else 3
	var pad: float = 18.0
	var inner: Rect2 = Rect2(top.position.x + pad, top.position.y, top.size.x - pad * 2.0, top.size.y)
	if _icon != "":
		var icon_size: float = top.size.y * 0.46
		var s: int = UiTokens.fit_size(_text, text_size, inner.size.x - icon_size - 10.0)
		var tw: float = UiTokens.text_width(_text, s)
		var total: float = icon_size + (10.0 if _text != "" else 0.0) + tw
		var x: float = inner.position.x + (inner.size.x - total) * 0.5
		UiIcons.draw(self, _icon, Vector2(x + icon_size * 0.5, top.get_center().y), icon_size, ink)
		UiTokens.draw_text(self, Rect2(x + icon_size + 10.0, inner.position.y, tw + 2.0, inner.size.y), _text,
				s, ink, true, outline, HORIZONTAL_ALIGNMENT_LEFT, false)
	else:
		UiTokens.draw_text(self, inner, _text, text_size, ink, true, outline)
	if _badge != "":
		var bw: float = maxf(34.0, UiTokens.text_width(_badge, 18) + 18.0)
		var br: Rect2 = Rect2(size.x - bw + 6.0, -10.0, bw, 30.0)
		draw_style_box(UiTokens.box(UiTokens.PAPER if not disabled else UiTokens.FOG, 15, 3), br)
		UiTokens.draw_text(self, br, _badge, 18, UiTokens.INK)
