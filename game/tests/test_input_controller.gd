extends GdTest


func test_touch_mapping_and_release() -> void:
	var controller: InputController = InputController.new()
	var emissions: Array[int] = []
	controller.target_changed.connect(func(target_x: int) -> void: emissions.append(target_x))
	var visible_size: Vector2 = Vector2(540.0, 960.0)

	var press: InputEventScreenTouch = InputEventScreenTouch.new()
	press.position = Vector2(135.0, 800.0)
	press.pressed = true
	controller.process_event(press, visible_size)
	assert_eq(emissions, [2500], "touch press maps to target units")

	var drag_right: InputEventScreenDrag = InputEventScreenDrag.new()
	drag_right.position = Vector2(540.0, 800.0)
	controller.process_event(drag_right, visible_size)
	assert_eq(emissions, [2500, 10000], "drag clamps to the right edge")

	var drag_left: InputEventScreenDrag = InputEventScreenDrag.new()
	drag_left.position = Vector2(-20.0, 800.0)
	controller.process_event(drag_left, visible_size)
	assert_eq(emissions, [2500, 10000, 0], "drag clamps to the left edge")

	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.position = Vector2(-20.0, 800.0)
	release.pressed = false
	controller.process_event(release, visible_size)
	assert_eq(emissions, [2500, 10000, 0, -1], "touch release clears the target")

	var top_bar_press: InputEventScreenTouch = InputEventScreenTouch.new()
	top_bar_press.position = Vector2(135.0, 40.0)
	top_bar_press.pressed = true
	controller.process_event(top_bar_press, visible_size)
	assert_eq(emissions.size(), 4, "top-bar press is ignored")

	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(270.0, 800.0)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	controller.process_event(motion, visible_size)
	assert_eq(emissions.size(), 4, "motion without an active press is ignored")

	controller.free()
