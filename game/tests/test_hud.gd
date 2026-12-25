extends GdTest
## Hud: screens toggle node visibility, buttons emit their signals, labels
## mirror the bound state (wave 1-based, kills) and buttons stay tappable.


func _assert_embedded_text(font: FontFile, text: String, node_name: String) -> void:
	for i: int in text.length():
		var codepoint: int = text.unicode_at(i)
		# Newline is a Label layout control, not a glyph to render.
		if codepoint == 10:
			continue
		assert_true(font.has_char(codepoint),
				"%s contains missing U+%04X in %s" % [node_name, codepoint, text])


func _gate_event(strip_id: int, op: String, with_team: bool = true) -> Dictionary:
	var event: Dictionary = {
		"type": "gate", "strip": strip_id, "panel": 0,
		"op": op, "n": 2, "after": 10,
	}
	if with_team:
		event["team"] = BattleRules.ALLY
	return event


func _assert_hud_embedded_glyphs(font: FontFile, hud: Hud) -> void:
	var controls: Array[Control] = [
		hud.wave_label,
		hud.kills_label,
		hud.army_label,
		hud.weapon_label,
		hud.mute_button,
		hud.title_label,
		hud.start_button,
		hud.retry_button,
		hud.result_label,
		hud.boss_label,
		hud.callout_banner,
		hud.combo_label,
		hud.milestone_label,
		hud.streak_pips,
		hud.frenzy_banner,
		hud.speed_banner,
		hud.incoming_banner,
		hud.clash_ally_label,
		hud.clash_enemy_label,
		hud.clash_vs_label,
		hud.merge_banner,
		hud.next_route_chip,
		hud.wave_route_chip,
		hud.fork_prompt,
		hud.route_hint,
		hud.kind_hint,
		hud.baited_banner,
		hud.best_label,
		hud.new_best_label,
	]
	for control: Control in controls:
		# Toast/pip labels use a transparent text layer plus procedural children.
		if control is Label and (control as Label).self_modulate.a <= 0.0:
			continue
		_assert_embedded_text(font, String(control.get("text")), String(control.name))
	for toast: Label in hud._toast_labels:
		_assert_embedded_text(font, toast.text, toast.name)
		var row: HBoxContainer = toast.get_node("OpRow") as HBoxContainer
		for child: Node in row.get_children():
			var segment: Label = child as Label
			if segment != null:
				_assert_embedded_text(font, segment.text, segment.name)


func test_screen_visibility() -> void:
	var hud := Hud.new()
	hud.show_screen("start")
	assert_true((hud.find_child("StartScreen", true, false) as Control).visible, "start screen on")
	assert_true(not (hud.find_child("ResultScreen", true, false) as Control).visible, "result screen off")
	assert_true(not (hud.find_child("TopBar", true, false) as Control).visible, "top bar off on start")
	hud.show_screen("playing")
	assert_true((hud.find_child("TopBar", true, false) as Control).visible, "top bar on while playing")
	assert_true(not (hud.find_child("StartScreen", true, false) as Control).visible, "start screen off while playing")
	assert_true(not (hud.find_child("ResultScreen", true, false) as Control).visible, "result screen off while playing")
	hud.show_screen("result")
	assert_true((hud.find_child("ResultScreen", true, false) as Control).visible, "result screen on")
	assert_true(not (hud.find_child("TopBar", true, false) as Control).visible, "top bar off on result")
	assert_true(not (hud.find_child("StartScreen", true, false) as Control).visible, "start screen off on result")
	hud.free()


func test_buttons_emit_signals_and_stay_tappable() -> void:
	var hud := Hud.new()
	var started: Array[bool] = [false]
	var retried: Array[bool] = [false]
	hud.start_pressed.connect(func() -> void: started[0] = true)
	hud.retry_pressed.connect(func() -> void: retried[0] = true)
	var start_button: Button = hud.find_child("StartButton", true, false) as Button
	var retry_button: Button = hud.find_child("RetryButton", true, false) as Button
	assert_true(start_button != null and retry_button != null, "both buttons exist")
	if start_button == null or retry_button == null:
		hud.free()
		return
	assert_true(start_button.custom_minimum_size.x >= 120.0 and start_button.custom_minimum_size.y >= 56.0,
			"StartButton is at least 120x56: %s" % str(start_button.custom_minimum_size))
	assert_true(retry_button.custom_minimum_size.x >= 120.0 and retry_button.custom_minimum_size.y >= 56.0,
			"RetryButton is at least 120x56: %s" % str(retry_button.custom_minimum_size))
	start_button.pressed.emit()
	retry_button.pressed.emit()
	assert_true(started[0], "StartButton emits start_pressed")
	assert_true(retried[0], "RetryButton emits retry_pressed")
	hud.free()


func test_labels_show_wave_and_kills_from_state() -> void:
	var hud := Hud.new()
	var world := BattleWorld.new()
	hud.bind(world)
	world.state.wave = 2
	world.state.kills = 17
	hud.refresh([])
	assert_eq((hud.find_child("WaveLabel", true, false) as Label).text, "Wave 3", "wave is 1-based")
	assert_eq((hud.find_child("KillsLabel", true, false) as Label).text, "Kills 17", "kills come from the state")
	hud.show_screen("result")
	hud.refresh([])
	var result: String = (hud.find_child("ResultLabel", true, false) as Label).text
	assert_true(result.contains("wave 3"), "result names the wave reached: %s" % result)
	assert_true(result.contains("17"), "result shows the kills: %s" % result)
	assert_eq((hud.find_child("TitleLabel", true, false) as Label).text, "Stick Battle", "start screen title")
	hud.free()


func test_kills_label_is_visible_inside_portrait_safe_area() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(540, 960)
	tree.root.add_child(viewport)
	var hud: Hud = Hud.new()
	viewport.add_child(hud)
	hud.show_screen("playing")
	var wave: Label = hud.find_child("WaveLabel", true, false) as Label
	var kills: Label = hud.find_child("KillsLabel", true, false) as Label
	assert_true(kills != null and kills.is_visible_in_tree(), "KillsLabel is visible on the playing screen")
	if wave != null and kills != null:
		assert_eq(kills.get_theme_font_size("font_size"), wave.get_theme_font_size("font_size"),
				"wave and kills use the same font size")
		var kills_rect: Rect2 = kills.get_global_rect()
		assert_true(kills_rect.position.x >= 0.0 and kills_rect.end.x <= 540.0,
				"KillsLabel stays inside the portrait viewport: %s" % str(kills_rect))
		assert_true(kills_rect.position.y >= 0.0 and kills_rect.end.y <= 960.0,
				"KillsLabel stays inside the vertical safe area: %s" % str(kills_rect))
	viewport.queue_free()


func test_army_label_and_weapon_bar_follow_state() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 7})
	hud.bind(world)
	var army: Label = hud.find_child("ArmyLabel", true, false) as Label
	var army_icon: TextureRect = hud.find_child("ArmyIcon", true, false) as TextureRect
	assert_true(army_icon != null and army_icon.texture != null, "ArmyIcon has a procedural texture")
	assert_eq(army.text, "7", "ArmyLabel contains only the exact ally count")
	world.state.weapon = BattleRules.RAPID
	world.state.weapon_ticks = BattleRules.WEAPON_TICKS / 2
	hud.refresh([])
	var weapon: Label = hud.find_child("WeaponLabel", true, false) as Label
	var weapon_bar: ProgressBar = hud.find_child("WeaponBar", true, false) as ProgressBar
	assert_eq(weapon.text, "rapid", "WeaponLabel names the current weapon")
	assert_true(weapon_bar.visible, "weapon timer shows the draining bar")
	assert_true(absf(weapon_bar.value - 0.5) < 0.001, "bar fill is weapon_ticks / WEAPON_TICKS")
	world.state.weapon = BattleRules.RIFLE
	world.state.weapon_ticks = 0
	hud.refresh([])
	assert_eq(weapon.text, "rifle", "weapon returns to rifle")
	assert_true(not weapon_bar.visible, "rifle has no draining bar")
	hud.free()


func test_ally_gate_event_shows_and_expires_toast() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var events: Array[Dictionary] = [{
		"type": "gate", "strip": 1, "team": BattleRules.ALLY, "panel": 0,
		"op": "mul", "n": 2, "after": 96,
	}]
	hud.refresh(events)
	var toast: Label = hud.find_child("GateToast", true, false) as Label
	assert_eq(toast.text, "×2 = 96", "gate toast uses the op and resulting army size")
	assert_true(toast.visible and hud.gate_toast_stack.visible, "ally gate toast is visible")
	hud._process(1.21)
	assert_true(not hud.gate_toast_stack.visible, "toast lasts about 1.2 seconds")
	hud.free()


func test_gate_toasts_stack_to_three_and_ignore_enemy_events() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	for i: int in 4:
		var events: Array[Dictionary] = [{
			"type": "gate", "strip": i, "team": BattleRules.ALLY, "panel": 0,
			"op": "mul", "n": 2, "after": 90 + i,
		}]
		hud.refresh(events)
	var visible_count: int = 0
	for child: Node in hud.gate_toast_stack.get_children():
		var label: Label = child as Label
		if label != null and label.visible:
			visible_count += 1
	assert_eq(visible_count, 3, "at most three gate toasts are visible")
	assert_eq(hud.gate_toast.text, "×2 = 93", "newest gate toast is first")
	assert_eq((hud.find_child("GateToast3", true, false) as Label).text, "×2 = 91",
			"the oldest strip toast drops when a fourth arrives")
	hud.refresh([{
		"type": "gate", "strip": 99, "team": BattleRules.ENEMY, "panel": 0,
		"op": "add", "n": 8, "after": 20,
	}])
	assert_eq(hud.gate_toast.text, "×2 = 93", "enemy gate events do not add ally toasts")
	hud.free()


func test_gate_events_for_one_strip_update_one_toast() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	for i: int in 30:
		world.state.tick = i
		var events: Array[Dictionary] = [{
			"type": "gate", "strip": 42, "team": BattleRules.ALLY, "panel": 0,
			"op": "div", "n": 2, "after": 900 + i,
		}]
		hud.refresh(events)
	assert_eq(hud._toast_count, 1, "repeated events for a strip reuse its toast")
	assert_eq(hud.gate_toast.text, "÷2 = 929", "the toast shows the final army size")
	hud.free()


func test_gate_toasts_keep_each_panels_op_per_strip() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	hud.refresh([
		{
			"type": "gate", "strip": 7, "team": BattleRules.ALLY, "panel": 0,
			"op": "mul", "n": 2, "after": 48,
		},
		{
			"type": "gate", "strip": 7, "team": BattleRules.ALLY, "panel": 1,
			"op": "add", "n": 12, "after": 60,
		},
	])
	assert_eq(hud.gate_toast.text, "×2 +12 = 60", "each touched panel appears once")
	var row: HBoxContainer = hud.gate_toast.get_node("OpRow") as HBoxContainer
	assert_eq((row.get_child(0) as Label).get_theme_color("font_color"), Hud._op_color("mul"),
			"the multiplier keeps its op colour")
	assert_eq((row.get_child(1) as Label).get_theme_color("font_color"), Hud._op_color("add"),
			"the addition keeps its op colour")
	hud.refresh([{
		"type": "gate", "strip": 8, "team": BattleRules.ALLY, "panel": 0,
		"op": "div", "n": 2, "after": 30,
	}])
	assert_eq(hud._toast_count, 2, "two strips have two toasts")
	assert_eq(hud.gate_toast.text, "÷2 = 30", "the new strip is newest")
	assert_eq((hud.find_child("GateToast2", true, false) as Label).text, "×2 +12 = 60",
			"the older strip keeps its own panels")
	hud.free()


func test_gate_toast_fades_after_its_strip_stops() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var first: Array[Dictionary] = [{
		"type": "gate", "strip": 5, "team": BattleRules.ALLY, "panel": 0,
		"op": "mul", "n": 2, "after": 96,
	}]
	hud.refresh(first)
	hud._process(1.0)
	var last: Array[Dictionary] = [{
		"type": "gate", "strip": 5, "team": BattleRules.ALLY, "panel": 0,
		"op": "mul", "n": 2, "after": 192,
	}]
	hud.refresh(last)
	hud._process(0.5)
	assert_true(hud.gate_toast_stack.visible, "a new strip event restarts the fade timer")
	hud._process(0.71)
	assert_true(not hud.gate_toast_stack.visible, "the toast fades after the strip stops")
	hud.free()


func test_boss_bar_visibility_and_value() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var boss_bar: ProgressBar = hud.find_child("BossBar", true, false) as ProgressBar
	assert_true(not boss_bar.visible, "BossBar is hidden without a boss")
	var group: EnemyGroup = EnemyGroup.new(1, 5000, 1000, 80, 0, BattleRules.BOSS)
	group.soldiers.add(1, 5000, 1000, BattleRules.KIND_HP[BattleRules.BOSS] / 2, BattleRules.BOSS)
	world.state.groups.append(group)
	hud.refresh([])
	assert_true(boss_bar.visible, "BossBar is visible with a live boss")
	assert_true(absf(boss_bar.value - 0.5) < 0.001, "BossBar value is hp / KIND_HP[BOSS]")
	group.soldiers.hp[0] = 0
	hud.refresh([])
	assert_true(not boss_bar.visible, "BossBar hides when the boss is no longer alive")
	hud.free()


func test_gate_toast_division_is_legible() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var events: Array[Dictionary] = [{
		"type": "gate", "strip": 1, "team": BattleRules.ALLY, "panel": 0,
		"op": "div", "n": 3, "after": 695,
	}]
	hud.refresh(events)
	var row: HBoxContainer = hud.gate_toast.get_node("OpRow") as HBoxContainer
	var division: Label = row.get_child(0) as Label
	assert_eq(division.text, "÷3", "division keeps the division glyph, never a slash")
	assert_true(not division.text.contains("/"), "division is not rendered as plus-like slash text")
	assert_eq(division.get_theme_font_size("font_size"), 40, "division glyph is enlarged so its dots stay distinct")
	var after: Label = row.get_child(3) as Label
	assert_eq(after.get_theme_font_size("font_size"), 32, "toast font is about 1.3x its former size")
	assert_true(division.get_theme_constant("outline_size") >= 6, "toast has a strong dark outline")
	assert_eq(division.get_theme_color("font_outline_color"), Color("#101522"), "toast outline is dark")
	assert_eq(hud.gate_toast.text, "÷3 = 695", "division toast retains its readable text representation")
	hud.free()


func test_start_screen_is_light_and_buttons_stay_dark() -> void:
	var hud: Hud = Hud.new()
	var start_bg: ColorRect = hud.start_screen.get_node("Background") as ColorRect
	assert_true(start_bg.color.a <= 0.35, "start background lets the live diorama show through")
	var start_style: StyleBoxFlat = hud.start_button.get_theme_stylebox("normal") as StyleBoxFlat
	var start_max: float = maxf(start_style.bg_color.r, maxf(start_style.bg_color.g, start_style.bg_color.b))
	assert_true(start_max <= 110.0 / 255.0, "StartButton keeps a dark fill")
	assert_eq(hud.start_button.custom_minimum_size, Vector2(220, 72), "StartButton layout size is unchanged")
	var retry_style: StyleBoxFlat = hud.retry_button.get_theme_stylebox("normal") as StyleBoxFlat
	var retry_max: float = maxf(retry_style.bg_color.r, maxf(retry_style.bg_color.g, retry_style.bg_color.b))
	assert_true(retry_max <= 110.0 / 255.0, "RetryButton keeps a dark fill")
	assert_eq(hud.retry_button.custom_minimum_size, Vector2(180, 64), "RetryButton layout size is unchanged")
	assert_eq(hud.title_label.get_theme_constant("outline_size"), 10, "title has a bold dark outline")
	hud.free()


func test_mute_button_toggles_audio_and_restores_cleanly() -> void:
	AudioServer.set_bus_mute(0, false)
	var hud: Hud = Hud.new()
	var button: Button = hud.find_child("MuteButton", true, false) as Button
	assert_true(button != null, "MuteButton exists")
	if button == null:
		AudioServer.set_bus_mute(0, false)
		hud.free()
		return
	button.pressed.emit()
	assert_true(hud.muted, "MuteButton toggles the public muted flag")
	assert_true(AudioServer.is_bus_mute(0), "MuteButton mutes the master bus")
	assert_eq(button.text, "OFF", "muted button has a reliable ASCII label")
	button.pressed.emit()
	assert_true(not hud.muted, "MuteButton toggles back on")
	assert_true(not AudioServer.is_bus_mute(0), "MuteButton restores the master bus")
	assert_eq(button.text, "SFX", "enabled button has its SFX label")
	AudioServer.set_bus_mute(0, false)
	hud.free()


func test_weapon_bar_uses_weapon_colors() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 7})
	hud.bind(world)
	var weapons: Array[int] = [BattleRules.RAPID, BattleRules.SPREAD, BattleRules.HEAVY]
	for weapon: int in weapons:
		world.state.weapon = weapon
		world.state.weapon_ticks = 100
		hud.refresh([])
		var fill: StyleBoxFlat = hud.weapon_bar.get_theme_stylebox("fill") as StyleBoxFlat
		assert_eq(fill.bg_color, Hud._weapon_color(weapon), "weapon bar uses the active weapon tint")
	hud.free()


func test_callout_banner_handles_pickups_and_wave_clear() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var banner: Label = hud.callout_banner
	hud.refresh([{"type": "pickup", "weapon": BattleRules.RAPID, "taken": false}])
	assert_true(not banner.visible, "an untaken pickup does not show a callout")
	hud.refresh([{"type": "pickup", "weapon": BattleRules.SPREAD, "taken": true}])
	assert_true(banner.visible, "a taken pickup shows a callout")
	assert_eq(banner.text, "SPREAD SHOT!", "pickup callout names the weapon")
	assert_eq(banner.get_theme_color("font_color"), Color("#60a5fa"), "pickup callout uses weapon color")
	hud._process(1.11)
	assert_true(not banner.visible, "pickup callout expires after about 1.1 seconds")
	hud.refresh([{"type": "wave_cleared", "wave": 0}])
	assert_true(banner.visible, "wave clear shows a callout")
	assert_eq(banner.text, "WAVE CLEAR!", "wave clear callout text")
	hud._process(1.11)
	hud.refresh([{"type": "wave_start", "wave": 0}])
	assert_true(not banner.visible, "the initial wave does not interrupt the opening")
	hud.refresh([{"type": "wave_start", "wave": 1}])
	assert_true(banner.visible, "later waves show a callout")
	assert_eq(banner.text, "WAVE 2", "wave callout is 1-based")
	hud.free()


func test_army_pop_and_boss_hit_flash() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 7})
	hud.bind(world)
	world.state.allies.add(100, 5000, 0, BattleRules.ALLY_HP)
	hud.refresh([])
	assert_eq(hud.army_backing.scale, Vector2.ONE * 1.24, "army growth punches the counter")
	world.state.allies.truncate(3)
	hud.refresh([])
	assert_eq(hud.army_backing.scale, Vector2.ONE * 1.14, "sharp army loss punches the counter")
	var group: EnemyGroup = EnemyGroup.new(1, 5000, 1000, 80, 0, BattleRules.BOSS)
	group.soldiers.add(200, 5000, 1000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(group)
	hud.refresh([])
	group.soldiers.hp[0] = BattleRules.KIND_HP[BattleRules.BOSS] / 2
	hud.refresh([])
	var boss_fill: StyleBoxFlat = hud.boss_bar.get_theme_stylebox("fill") as StyleBoxFlat
	assert_true(boss_fill.bg_color != Hud.BOSS_FILL_COLOR, "boss damage flashes the fill")
	hud._process(0.25)
	assert_eq(boss_fill.bg_color, Hud.BOSS_FILL_COLOR, "boss fill decays back to red")
	hud.free()


func test_status_row_and_mute_button_stay_inside_portrait_safe_area() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(540, 960)
	tree.root.add_child(viewport)
	var hud: Hud = Hud.new()
	viewport.add_child(hud)
	hud.show_screen("playing")
	var status_row: HBoxContainer = hud.find_child("StatusRow", true, false) as HBoxContainer
	var mute_button: Button = hud.find_child("MuteButton", true, false) as Button
	assert_true(status_row != null and mute_button != null, "status row and mute button exist")
	if status_row != null and mute_button != null:
		var status_rect: Rect2 = status_row.get_global_rect()
		var mute_rect: Rect2 = mute_button.get_global_rect()
		assert_true(status_rect.position.x >= 0.0 and status_rect.end.x <= 540.0,
				"StatusRow stays inside the 540px safe area: %s" % str(status_rect))
		assert_true(mute_rect.position.x >= 0.0 and mute_rect.end.x <= 540.0,
				"MuteButton stays inside the 540px safe area: %s" % str(mute_rect))
		assert_true(mute_rect.position.y >= 0.0 and mute_rect.end.y <= 960.0,
				"MuteButton stays inside the vertical safe area: %s" % str(mute_rect))
	viewport.queue_free()


func test_screen_flash_is_subtle_for_ally_gates() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	var ops: Array[String] = ["mul", "div"]
	for op: String in ops:
		hud.refresh([{
			"type": "gate", "strip": 1, "team": BattleRules.ALLY, "panel": 0,
			"op": op, "n": 2, "after": 96,
		}])
		assert_true(hud.screen_flash.color.a > 0.0, "ally gate triggers a screen flash")
		assert_true(hud.screen_flash.color.a <= 0.20, "screen flash stays subtle")
		hud._process(0.31)
		assert_eq(hud.screen_flash.color.a, 0.0, "screen flash fades out")
	hud.free()


func test_all_hud_glyphs_exist_in_embedded_font() -> void:
	var font: FontFile = ThemeDB.fallback_font.duplicate() as FontFile
	assert_true(font != null, "the embedded fallback font can be duplicated")
	if font == null:
		return
	font.allow_system_fallback = false
	AudioServer.set_bus_mute(0, false)
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 7})
	hud.bind(world)
	hud.show_screen("playing")
	var group: EnemyGroup = EnemyGroup.new(1, 5000, 1000, 80, 0, BattleRules.BOSS)
	group.soldiers.add(1, 5000, 1000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(group)
	hud.refresh([{"type": "pickup", "weapon": BattleRules.RAPID, "taken": true}])
	_assert_hud_embedded_glyphs(font, hud)
	var ops: Array[String] = ["add", "sub", "mul", "div"]
	for i: int in ops.size():
		hud.refresh([{
			"type": "gate", "strip": 100 + i, "team": BattleRules.ALLY, "panel": 0,
			"op": ops[i], "n": 2, "after": 20 + i,
		}])
		_assert_hud_embedded_glyphs(font, hud)
	hud.show_screen("result")
	hud.refresh([])
	_assert_hud_embedded_glyphs(font, hud)
	hud.free()
	AudioServer.set_bus_mute(0, false)


func test_combo_counts_each_strip_once_and_resets() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	# This legacy non-blitz combo test keeps its original gate-count contract.
	world.reset(1, {"allies": 5, "waves": []})
	hud.bind(world)
	world.state.tick = 0
	hud.refresh([_gate_event(10, "mul"), _gate_event(10, "add"), _gate_event(10, "mul", false)])
	assert_eq(hud.combo, 1, "many events from one strip start only one combo")
	assert_true(not hud.combo_label.visible, "the first good strip does not show a combo banner")
	world.state.tick = 60
	hud.refresh([_gate_event(11, "add", false)])
	assert_eq(hud.combo, 2, "a good strip one second later raises the combo")
	assert_eq(hud.combo_label.text, "COMBO ×2", "combo banner names the streak")
	assert_eq(hud.combo_label.get_theme_color("font_color"), Color("#4ade80"), "combo two is green")
	hud.refresh([_gate_event(11, "mul")])
	assert_eq(hud.combo, 2, "repeated events for the same strip do not raise it again")
	world.state.tick = 120
	hud.refresh([_gate_event(12, "sub")])
	assert_eq(hud.combo, 0, "a bad strip resets the combo")
	assert_true(not hud.combo_label.visible, "a bad strip hides the old combo banner")
	world.state.tick = 180
	hud.refresh([_gate_event(13, "mul")])
	assert_eq(hud.combo, 1, "a good strip after a bad one starts a new streak")
	world.state.tick = 480
	hud.refresh([_gate_event(14, "add")])
	assert_eq(hud.combo, 1, "a five second gap starts a new streak")
	var enemy_event: Dictionary = _gate_event(15, "add")
	enemy_event["team"] = BattleRules.ENEMY
	world.state.tick = 481
	hud.refresh([enemy_event])
	assert_eq(hud.combo, 1, "enemy gates do not affect the ally combo")
	world.state.tick = 540
	hud.refresh([_gate_event(16, "mul"), _gate_event(16, "div")])
	assert_eq(hud.combo, 0, "a bad panel makes a mixed strip bad without another increment")
	hud.free()


func test_combo_banner_tiers_and_punch() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	# Blitz combos are covered separately through authoritative streak events.
	world.reset(1, {"allies": 5, "waves": []})
	hud.bind(world)
	for i: int in 5:
		world.state.tick = i * 60
		hud.refresh([_gate_event(20 + i, "mul")])
	assert_eq(hud.combo, 5, "five quick good strips reach the legendary tier")
	assert_eq(hud.combo_label.text, "COMBO ×5 - LEGENDARY!", "legendary combo text is ASCII-safe")
	assert_eq(hud.combo_label.get_theme_color("font_color"), Color("#fbbf24"), "legendary combo is gold")
	assert_eq(hud.combo_label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART,
			"the longest combo banner wraps instead of clipping on portrait screens")
	hud._process(0.125)
	assert_true(absf(hud.combo_label.scale.x - 1.35) < 0.01, "combo punches to 1.35 at half the punch")
	hud._process(0.125)
	assert_true(absf(hud.combo_label.scale.x - 1.0) < 0.01, "combo punch returns to normal")
	hud.free()


func test_milestones_are_recorded_once_and_restart_clears() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 7})
	hud.bind(world)
	for i: int in 43:
		world.state.allies.add(1000 + i, 5000, 0, BattleRules.ALLY_HP)
	hud.refresh([])
	var expected_first: Array[int] = [50]
	assert_eq(hud.milestones_hit, expected_first, "fifty allies records the first milestone")
	assert_eq(hud.milestone_label.text, "50 STRONG!", "fifty milestone has its celebration text")
	for i: int in 50:
		world.state.allies.add(2000 + i, 5000, 0, BattleRules.ALLY_HP)
	hud.refresh([])
	var expected_second: Array[int] = [50, 100]
	assert_eq(hud.milestones_hit, expected_second, "one hundred allies records the second milestone")
	hud.refresh([])
	assert_eq(hud.milestones_hit, expected_second, "staying above a milestone does not record it twice")
	world.reset(1, {"allies": 7})
	hud.on_restart()
	var expected_empty: Array[int] = []
	assert_eq(hud.milestones_hit, expected_empty, "restart clears milestone history")
	hud.free()


func test_best_score_saves_only_a_beaten_run() -> void:
	var path: String = OS.get_temp_dir().path_join("stick-battle-hud-best-%d.cfg" % OS.get_process_id())
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 1})
	hud.best_path = path
	hud.bind(world)
	world.state.wave = 2
	world.state.kills = 12
	hud.show_screen("result")
	assert_true(hud.new_best_label.visible, "the first result is a new best")
	assert_eq(hud.best_label.text, "Best: Wave 3 - 12 kills", "best label shows wave and kills")
	var saved: ConfigFile = ConfigFile.new()
	assert_eq(saved.load(path), OK, "the best ConfigFile was saved")
	assert_eq(int(saved.get_value("best", "wave", 0)), 3, "saved wave is one-based")
	assert_eq(int(saved.get_value("best", "kills", 0)), 12, "saved kills match the run")
	world.state.wave = 1
	world.state.kills = 999
	hud.show_screen("result")
	assert_true(not hud.new_best_label.visible, "a lower wave is not a new best")
	assert_eq(hud.best_label.text, "Best: Wave 3 - 12 kills", "a lower run does not overwrite the best")
	assert_eq(int(saved.get_value("best", "wave", 0)), 3, "the saved wave remains unchanged")
	hud.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func test_confetti_pool_is_bounded_and_expires() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 5})
	hud.bind(world)
	assert_eq(hud.confetti.get_child_count(), 60, "confetti owns exactly sixty pieces")
	assert_eq(hud.confetti_pieces.size(), 60, "the confetti pool has sixty entries")
	hud.refresh([{"type": "wave_cleared", "wave": 0}])
	var visible_count: int = 0
	for piece: ColorRect in hud.confetti_pieces:
		if piece.visible:
			visible_count += 1
	assert_eq(visible_count, 30, "wave clear launches thirty confetti pieces")
	hud._process(1.61)
	for piece: ColorRect in hud.confetti_pieces:
		assert_true(not piece.visible, "confetti pieces are hidden after their lifetime")
	hud.free()


func test_blitz_streak_pips_fill_and_hide_outside_blitz() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.state.blitz = true
	hud.bind(world)
	var pip_row: HBoxContainer = hud.streak_pips.get_node("PipRow") as HBoxContainer
	var expected: Array[String] = ["○○○○", "●○○○", "●●○○", "●●●○"]
	for streak: int in 4:
		world.state.streak = streak
		hud.refresh([])
		assert_eq(hud.streak_pips.text, expected[streak], "streak pips show %d filled" % streak)
		assert_true(hud.streak_pips.visible and hud.blitz_cluster.visible,
				"pips are visible in blitz")
		for i: int in pip_row.get_child_count():
			var pip: TextureRect = pip_row.get_child(i) as TextureRect
			assert_eq(pip.texture, Hud._pip_texture(i < streak),
					"visible PipRow texture follows streak %d" % streak)
	world.state.streak = 0
	hud.refresh([{"type": "streak", "streak": 2}])
	assert_eq(hud.streak_pips.text, "●●○○", "streak event updates accessible text")
	assert_eq((pip_row.get_child(1) as TextureRect).texture, Hud._pip_texture(true),
			"streak event updates the visible PipRow textures")
	world.state.frenzy_ticks = BattleRules.FRENZY_TICKS
	hud.refresh([])
	assert_eq(hud.streak_pips.text, "●●●●", "all four pips are lit during frenzy")
	for i: int in pip_row.get_child_count():
		var frenzy_pip: TextureRect = pip_row.get_child(i) as TextureRect
		assert_eq(frenzy_pip.texture, Hud._pip_texture(true), "frenzy fills every pip texture")
		assert_eq(frenzy_pip.modulate, Color("#ffd166"), "frenzy pips are gold")
	world.state.blitz = false
	hud.refresh([])
	assert_true(not hud.streak_pips.visible and not hud.blitz_cluster.visible,
			"pips are hidden outside blitz")
	hud.free()


func test_frenzy_banner_and_timer_follow_state_and_end_event() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.state.blitz = true
	world.state.frenzy_ticks = BattleRules.FRENZY_TICKS
	hud.bind(world)
	hud.refresh([{"type": "frenzy", "ticks": BattleRules.FRENZY_TICKS}])
	assert_true(hud.frenzy_banner.visible, "frenzy event shows the big banner")
	assert_eq(hud.frenzy_banner.text, "FRENZY!", "frenzy banner text")
	assert_true(hud.frenzy_bar.visible, "frenzy timer is visible")
	assert_true(absf(hud.frenzy_bar.value - 1.0) < 0.001, "timer starts full")
	world.state.frenzy_ticks = BattleRules.FRENZY_TICKS / 2
	hud.refresh([])
	assert_true(absf(hud.frenzy_bar.value - 0.5) < 0.001, "timer tracks remaining ticks")
	world.state.frenzy_ticks = 0
	hud.refresh([{"type": "frenzy_end"}])
	assert_true(not hud.frenzy_banner.visible and not hud.frenzy_bar.visible,
			"frenzy_end hides banner and timer")
	hud.free()


func test_speed_up_only_on_rise_and_baited_shows_removed() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.state.blitz = true
	world.state.march_speed = BattleRules.MARCH_START
	hud.bind(world)
	hud.refresh([{"type": "wave_start", "wave": 1}])
	assert_true(not hud.speed_banner.visible, "first wave does not show a speed rise")
	world.state.march_speed = 180
	hud.refresh([{"type": "wave_start", "wave": 2}])
	assert_true(hud.speed_banner.visible, "higher march speed shows SPEED UP")
	assert_true(hud.callout_banner.visible, "SPEED UP does not erase the wave callout")
	assert_eq(hud.callout_banner.text, "WAVE 3", "wave callout survives the same-frame speed event")
	assert_true(hud.speed_banner.text.contains("SPEED 120%"), "speed is shown as percent of 150")
	hud._process(1.2)
	hud.refresh([{"type": "wave_start", "wave": 3}])
	assert_true(not hud.speed_banner.visible, "unchanged speed does not show SPEED UP again")
	hud.refresh([{"type": "gate_sabotage", "removed": 7}])
	assert_true(hud.baited_banner.visible, "sabotage shows the gold callout")
	assert_eq(hud.baited_banner.text, "BAITED! -7", "baited callout includes removed count")
	assert_eq(hud.baited_banner.get_theme_color("font_color"), Color("#ffd166"),
			"baited callout is gold")
	hud.free()


func test_incoming_warning_is_rate_limited_by_simulation_ticks() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	hud.refresh([{"type": "shell_aim", "tick": 100}])
	assert_true(hud.incoming_banner.visible, "first shell aim warns the player")
	hud._process(0.6)
	hud.refresh([{"type": "shell_aim", "tick": 101}])
	assert_true(not hud.incoming_banner.visible, "warnings inside 1.5 seconds are suppressed")
	hud.refresh([{"type": "shell_aim", "tick": 190}])
	assert_true(hud.incoming_banner.visible, "warning returns after 90 ticks")
	hud.free()


func test_incoming_warning_keeps_frenzy_banner_visible() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.state.blitz = true
	world.state.frenzy_ticks = BattleRules.FRENZY_TICKS
	hud.bind(world)
	hud.refresh([{"type": "frenzy", "ticks": BattleRules.FRENZY_TICKS}])
	hud.refresh([{"type": "shell_aim", "tick": 100}])
	assert_true(hud.frenzy_banner.visible, "INCOMING does not erase FRENZY")
	assert_true(hud.incoming_banner.visible, "shell warning remains visible")
	hud._layout_safe_area()
	assert_true(hud.incoming_banner.offset_top >= hud.frenzy_banner.offset_bottom,
			"INCOMING has its own row below FRENZY")
	hud.free()


func test_blitz_combo_uses_streak_events_not_gate_count() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.state.blitz = true
	hud.bind(world)
	hud.refresh([{"type": "streak", "streak": 1}])
	assert_eq(hud.combo, 1, "first authoritative streak is one")
	assert_true(not hud.combo_label.visible, "one does not show combo banner")
	hud.refresh([{"type": "streak", "streak": 2}])
	assert_eq(hud.combo_label.text, "COMBO ×2", "streak two drives combo banner")
	hud.refresh([_gate_event(99, "mul")])
	assert_eq(hud.combo, 2, "gate events cannot increment an authoritative blitz combo")
	hud.refresh([{"type": "streak", "streak": 3}])
	assert_eq(hud.combo_label.text, "COMBO ×3", "streak three drives combo banner")
	hud.refresh([{"type": "streak", "streak": 0}])
	assert_eq(hud.combo, 0, "bad gate streak resets combo")
	assert_true(not hud.combo_label.visible, "reset hides combo banner")
	hud.free()


func _add_engaged_group(world: BattleWorld, group_id: int, count: int) -> EnemyGroup:
	var group: EnemyGroup = EnemyGroup.new(group_id, 5000, BattleRules.CONTACT_Z, 150, 0)
	group.engaged = true
	for i: int in count:
		group.soldiers.add(world.state.new_id(), 5000, BattleRules.CONTACT_Z,
				BattleRules.ENEMY_HP)
	world.state.groups.append(group)
	return group


func test_clash_meter_tracks_counts_ratio_and_slides() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 40, "blitz": true, "waves": []})
	hud.bind(world)
	_add_engaged_group(world, 91, 20)
	hud.refresh([{"type": "engage", "tick": 1, "group": 91}])
	assert_eq(hud.callout_banner.text, "HOLD THE LINE!", "first clash has one big callout")
	assert_true(hud.clash_meter_slot.visible, "clash meter slides in with the clash")
	assert_eq(hud.clash_ally_label.text, "YOU 40", "ally side uses the live army count")
	assert_eq(hud.clash_enemy_label.text, "20", "enemy side sums engaged groups")
	assert_true(absf(hud._clash_ratio - 40.0 / 60.0) < 0.001,
			"split point is allies / (allies + enemies)")
	hud._process(0.2)
	assert_eq(hud.clash_meter.offset_top, 0.0, "meter finishes its slide-in")
	hud._process(0.2)
	assert_eq(hud.clash_meter.offset_top, 0.0, "fully open meter does not oscillate")
	world.state.groups.clear()
	hud.refresh([])
	# v6 review: the bar freezes its last non-zero split and counts while it
	# slides out instead of sticking "0 VS" at the right edge.
	assert_eq(hud.clash_ally_label.text, "YOU 40", "the ally count freezes while sliding out")
	assert_eq(hud.clash_enemy_label.text, "20", "the enemy count never snaps to 0")
	assert_true(absf(hud._clash_ratio - 40.0 / 60.0) < 0.001,
			"the split freezes at its last non-zero value")
	hud._process(0.35)
	assert_true(not hud.clash_meter_slot.visible,
			"the meter is hidden within ~0.3 s of the clash ending")
	hud.free()


func test_clash_callout_once_and_merge_accumulates() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 40, "blitz": true, "waves": []})
	hud.bind(world)
	_add_engaged_group(world, 92, 10)
	hud.refresh([{"type": "engage", "tick": 1, "group": 92}])
	world.state.tick = 10
	hud.refresh([{"type": "merge", "tick": 10, "into": 92, "from": 93, "count": 5}])
	assert_eq(hud.merge_banner.text, "+5 JOIN THE FIGHT", "first merge gets a small line")
	assert_eq(hud.callout_banner.text, "HOLD THE LINE!", "merge never replaces the big banner")
	world.state.tick = 20
	hud.refresh([{"type": "merge", "tick": 20, "into": 92, "from": 94, "count": 7}])
	assert_eq(hud.merge_banner.text, "+12 JOIN THE FIGHT", "merges inside 0.6 s accumulate")
	world.state.tick = 100
	hud.refresh([{"type": "merge", "tick": 100, "into": 92, "from": 95, "count": 3}])
	assert_eq(hud.merge_banner.text, "+3 JOIN THE FIGHT", "a later merge starts a new line")
	hud.refresh([{"type": "engage", "tick": 101, "group": 96}])
	assert_eq(hud.callout_banner.text, "HOLD THE LINE!", "later engagements do not banner again")
	world.state.tick += 55
	hud.refresh([])
	assert_true(not hud.merge_banner.visible, "merge line expires after its simulation-tick lifetime")
	hud.free()


func test_fork_route_chips_hint_and_bounty() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 40, "blitz": true, "waves": []})
	hud.bind(world)
	world.state.route = BattleRules.RICH
	hud.refresh([{"type": "fork_spawn", "tick": 1, "id": 80, "routes": [0, 1]}])
	assert_true(hud.fork_prompt.visible, "fork spawn shows the small prompt")
	assert_eq(hud.fork_prompt.text, "CHOOSE YOUR ROAD", "fork prompt text")
	assert_true(hud.next_route_chip.visible, "picked route shows NEXT chip")
	assert_eq(hud.next_route_chip.text, "NEXT: RICH", "NEXT chip names the route")
	world.state.tick = 91
	hud.refresh([])
	assert_true(not hud.fork_prompt.visible, "fork prompt lasts about 1.5 s")
	world.state.route = -1
	world.state.wave_route = BattleRules.RICH
	hud.refresh([{"type": "route", "tick": 2, "id": 80, "route": BattleRules.RICH, "index": 1}])
	assert_eq(hud.callout_banner.text, "RICH ROAD!", "route callout names the road")
	assert_eq(hud.route_hint.text, "GOLD + SLIDING, MORE FOES",
			"route hint uses the same ALL-CAPS copy as the fork signs")
	assert_true(hud.route_hint.visible, "route hint is visible")
	assert_true(not hud.next_route_chip.visible, "consumed route leaves NEXT chip")
	assert_true(hud.wave_route_chip.visible, "running wave shows its route chip")
	assert_eq(hud.wave_route_chip.text, "RICH", "wave chip names the active route")
	hud.refresh([{"type": "bounty", "tick": 3, "allies": 44}])
	assert_eq(hud.callout_banner.text, "BOUNTY! +44", "bounty callout includes recruits")
	assert_eq(hud.callout_banner.get_theme_color("font_color"), Color("#ffd166"),
			"bounty callout is gold")
	assert_true(not hud.route_hint.visible, "bounty does not leave a stale route hint")
	hud.free()


func test_every_route_hint_and_chip_uses_embedded_glyphs() -> void:
	var font: FontFile = ThemeDB.fallback_font.duplicate() as FontFile
	assert_true(font != null, "fallback font is available")
	if font == null:
		return
	font.allow_system_fallback = false
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(1, {"allies": 40, "blitz": true, "waves": []})
	hud.bind(world)
	for route: int in BattleRules.ROUTE_NAMES.size():
		hud.refresh([{"type": "route", "tick": route, "route": route, "index": 0}])
		_assert_embedded_text(font, hud.callout_banner.text, "route callout")
		_assert_embedded_text(font, hud.route_hint.text, "route hint")
		_assert_embedded_text(font, Hud._route_label(route), "route chip")
		assert_eq(hud.route_hint.text, Hud.ROUTE_HINTS[route], "contract hint for route %d" % route)
	_assert_embedded_text(font, hud.clash_vs_label.text, "clash VS")
	hud.free()


func test_laser_and_rocket_weapon_chip_names() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	for weapon: int in [BattleRules.LASER, BattleRules.ROCKET]:
		world.state.weapon = weapon
		world.state.weapon_ticks = BattleRules.WEAPON_TICKS
		hud.refresh([])
		assert_eq(hud.weapon_label.text, BattleRules.WEAPON_NAMES[weapon],
				"weapon chip names %s" % BattleRules.WEAPON_NAMES[weapon])
		assert_eq(hud.weapon_fill_style.bg_color, hud._weapon_color(weapon),
				"weapon chip uses the weapon colour")
	hud.free()


func test_new_kind_hints_are_queued_once_per_game() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(23, {"allies": 8})
	hud.bind(world)
	var bomber: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 12000, 160, 0, BattleRules.BOMBER)
	bomber.soldiers.add(world.state.new_id(), 5000, 12000,
			BattleRules.KIND_HP[BattleRules.BOMBER], BattleRules.BOMBER)
	world.state.groups.append(bomber)
	hud.refresh([{"type": "group_spawn", "id": bomber.id}])
	assert_true(hud.kind_hint.visible, "first bomber shows its wave-start hint")
	assert_eq(hud.kind_hint.text, Hud.KIND_BOMBER_HINT, "bomber hint copy")
	hud.refresh([])
	assert_eq(hud._kind_hint_queue.size(), 0, "the same bomber does not repeat the hint")
	var shield: EnemyGroup = EnemyGroup.new(world.state.new_id(), 6000, 14000, 120, 0, BattleRules.SHIELD)
	shield.soldiers.add(world.state.new_id(), 6000, 14000,
			BattleRules.KIND_HP[BattleRules.SHIELD], BattleRules.SHIELD)
	world.state.groups.append(shield)
	hud.refresh([{"type": "group_spawn", "id": shield.id}])
	assert_eq(hud._kind_hint_queue.size(), 1, "a simultaneous new kind waits its turn")
	world.state.tick = Hud.KIND_HINT_TICKS
	hud.refresh([])
	assert_true(hud.kind_hint.visible and hud.kind_hint.text == Hud.KIND_SHIELD_HINT,
			"shield hint appears after the bomber hint")
	world.state.tick += Hud.KIND_HINT_TICKS
	hud.refresh([])
	assert_true(not hud.kind_hint.visible, "kind hints expire")
	hud.on_restart()
	hud.refresh([])
	assert_true(hud.kind_hint.visible and hud.kind_hint.text == Hud.KIND_BOMBER_HINT,
			"restart starts a fresh once-per-game hint set")
	hud.free()


func test_wave_start_pending_kind_gets_hint_before_spawn() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	world.reset(24, {"allies": 5, "waves": []})
	hud.bind(world)
	world.state.pending.append({"kind": "group", "enemy": "bomber"})
	hud.refresh([{"type": "wave_start", "wave": 3}])
	assert_true(hud.kind_hint.visible and hud.kind_hint.text == Hud.KIND_BOMBER_HINT,
			"pending bomber is taught at wave start before its group spawns")
	hud.free()


func test_retry_position_is_unchanged_by_blitz_hud() -> void:
	var hud: Hud = Hud.new()
	var world: BattleWorld = BattleWorld.new()
	hud.bind(world)
	hud.show_screen("result")
	var before: Vector2 = hud.retry_button.position
	world.state.blitz = true
	world.state.streak = 3
	hud.refresh([{"type": "frenzy", "ticks": BattleRules.FRENZY_TICKS}])
	hud.show_screen("result")
	assert_eq(hud.retry_button.position, before, "blitz HUD does not move RetryButton")
	hud.free()
