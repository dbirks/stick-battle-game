extends GdTest
## Hud: screens toggle node visibility, buttons emit their signals, labels
## mirror the bound state (wave 1-based, kills) and buttons stay tappable.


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