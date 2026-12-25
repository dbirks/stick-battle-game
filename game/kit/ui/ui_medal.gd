class_name UiMedal extends Control
## One medal slot: bronze, silver or gold on a ribbon, with the score it needs printed
## under it. An unearned slot is a dark blank of the same shape, so the player sees
## exactly what is still on offer.

var _tier: int = 1
var _earned: bool = false
var _caption: String = ""
var _pop_t: float = 1.0
var _shine: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(96.0, 122.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func setup(tier: int, earned: bool, caption: String = "") -> UiMedal:
	set_tier(tier)
	set_earned(earned)
	set_caption(caption)
	return self


func set_tier(value: int) -> void:
	_tier = clampi(value, 1, 3)
	queue_redraw()


func get_tier() -> int:
	return _tier


func set_earned(value: bool) -> void:
	_earned = value
	queue_redraw()


func is_earned() -> bool:
	return _earned


func set_caption(value: String) -> void:
	_caption = value
	queue_redraw()


func get_caption() -> String:
	return _caption


## Plays the award slam; the result card calls it once per earned medal, in order.
func pop() -> void:
	_pop_t = 0.0
	_shine = 1.0
	set_process(true)


func advance(delta: float) -> void:
	_pop_t = minf(1.0, _pop_t + delta / (UiTokens.T_ARRIVE * 1.4))
	_shine = move_toward(_shine, 0.0, delta / 0.6)
	if _pop_t >= 1.0 and is_zero_approx(_shine):
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _draw() -> void:
	var c: Vector2 = Vector2(size.x * 0.5, 58.0)
	var r: float = 32.0
	var metal: Color = UiTokens.medal_color(_tier) if _earned else UiTokens.SLATE
	var ribbon_a: Color = UiTokens.BLUE if _earned else UiTokens.SLATE.lightened(0.06)
	var ribbon_b: Color = UiTokens.BLUE.darkened(0.25) if _earned else UiTokens.SLATE
	var ink: Color = UiTokens.INK
	# Ribbon tails first, so the disc overlaps them.
	var left: PackedVector2Array = PackedVector2Array([Vector2(c.x - 26.0, 2.0), Vector2(c.x - 4.0, 2.0),
			Vector2(c.x + 8.0, 44.0), Vector2(c.x - 14.0, 44.0)])
	var right: PackedVector2Array = PackedVector2Array([Vector2(c.x + 26.0, 2.0), Vector2(c.x + 4.0, 2.0),
			Vector2(c.x - 8.0, 44.0), Vector2(c.x + 14.0, 44.0)])
	UiIcons.draw_filled(self, right, ribbon_b, ink, 4.0)
	UiIcons.draw_filled(self, left, ribbon_a, ink, 4.0)
	var grow: float = 1.0
	if _pop_t < 1.0:
		# Lands from large: a medal is slammed on, it does not fade in.
		grow = lerpf(1.7, 1.0, UiTokens.arrive(_pop_t))
	draw_set_transform(c, 0.0, Vector2(grow, grow))
	UiTokens.disc(self, Vector2(0.0, 4.0), r + 4.0, ink)
	UiTokens.disc(self, Vector2.ZERO, r + 4.0, ink)
	UiTokens.disc(self, Vector2.ZERO, r, UiTokens.lip_of(metal) if _earned else UiTokens.INK.lerp(UiTokens.SLATE, 0.5))
	UiTokens.disc(self, Vector2(0.0, -2.0), r - 6.0, metal)
	if _earned:
		draw_arc(Vector2(0.0, -2.0), r - 10.0, PI * 1.05, PI * 1.6, 12, metal.lightened(0.55), 4.0, true)
		var star: PackedVector2Array = UiIcons.star_points(Vector2(0.0, -1.0), 16.0, 7.5)
		UiIcons.draw_filled(self, star, metal.lightened(0.45), UiTokens.lip_of(metal), 3.0)
		# Pips under the star tell the tiers apart without relying on colour alone.
		for i: int in _tier:
			UiTokens.disc(self, Vector2((float(i) - float(_tier - 1) * 0.5) * 9.0, 20.0), 2.6, UiTokens.lip_of(metal))
	else:
		var hollow: PackedVector2Array = UiIcons.star_points(Vector2(0.0, -1.0), 15.0, 7.0)
		hollow.append(hollow[0])
		draw_polyline(hollow, UiTokens.FOG.lerp(UiTokens.SLATE, 0.45), 3.0, true)
	if _shine > 0.0:
		draw_arc(Vector2.ZERO, r + 8.0 + (1.0 - _shine) * 16.0, 0.0, TAU, 40, Color(UiTokens.PAPER, _shine * 0.8), 4.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _caption != "":
		UiTokens.draw_text(self, Rect2(0.0, 98.0, size.x, 24.0), _caption, UiTokens.SIZE_BODY,
				UiTokens.medal_color(_tier).lightened(0.15) if _earned else UiTokens.FOG, true)
