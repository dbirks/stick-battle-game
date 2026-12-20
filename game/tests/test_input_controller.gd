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


func _key_event(key: int, pressed: bool, echo: bool = false, physical: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	if physical:
		event.physical_keycode = key
	else:
		event.keycode = key
	event.pressed = pressed
	event.echo = echo
	return event


func _process_key(controller: InputController, key: int, pressed: bool, echo: bool = false, physical: bool = false) -> void:
	controller.process_event(_key_event(key, pressed, echo, physical), Vector2(540.0, 960.0))


func _assert_single_key(key: int, expected: int, physical: bool = false) -> void:
	var controller: InputController = InputController.new()
	var emissions: Array[int] = []
	controller.target_changed.connect(func(target_x: int) -> void: emissions.append(target_x))
	_process_key(controller, key, true, false, physical)
	assert_eq(emissions, [expected], "key %d press emits its direction" % key)
	_process_key(controller, key, false, false, physical)
	assert_eq(emissions, [expected, -1], "key %d release clears the target" % key)
	controller.free()


func test_keyboard_each_key() -> void:
	_assert_single_key(KEY_LEFT, 0)
	_assert_single_key(KEY_A, 0)
	_assert_single_key(KEY_RIGHT, 10000)
	_assert_single_key(KEY_D, 10000)


func test_keyboard_physical_keycodes() -> void:
	_assert_single_key(KEY_LEFT, 0, true)
	_assert_single_key(KEY_A, 0, true)
	_assert_single_key(KEY_RIGHT, 10000, true)
	_assert_single_key(KEY_D, 10000, true)


func test_keyboard_release_with_other_direction_held() -> void:
	var controller: InputController = InputController.new()
	var emissions: Array[int] = []
	controller.target_changed.connect(func(target_x: int) -> void: emissions.append(target_x))
	_process_key(controller, KEY_LEFT, true)
	_process_key(controller, KEY_RIGHT, true)
	_process_key(controller, KEY_LEFT, false)
	assert_eq(emissions, [0, 10000, 10000], "releasing left keeps the held right target")
	_process_key(controller, KEY_RIGHT, false)
	assert_eq(emissions, [0, 10000, 10000, -1], "releasing the last key clears the target")
	controller.free()


func test_keyboard_most_recent_press_wins() -> void:
	var controller: InputController = InputController.new()
	var emissions: Array[int] = []
	controller.target_changed.connect(func(target_x: int) -> void: emissions.append(target_x))
	_process_key(controller, KEY_LEFT, true)
	_process_key(controller, KEY_RIGHT, true)
	assert_eq(emissions, [0, 10000], "the most recently pressed direction wins")
	_process_key(controller, KEY_RIGHT, false)
	assert_eq(emissions, [0, 10000, 0], "releasing the winner falls back to the other held direction")
	_process_key(controller, KEY_RIGHT, true)
	_process_key(controller, KEY_LEFT, true)
	assert_eq(emissions, [0, 10000, 0, 10000, 0], "a newer left press takes over again")
	_process_key(controller, KEY_LEFT, false)
	assert_eq(emissions, [0, 10000, 0, 10000, 0, 10000], "releasing left falls back to right")
	_process_key(controller, KEY_RIGHT, false)
	assert_eq(emissions, [0, 10000, 0, 10000, 0, 10000, -1], "the final release stops the squad")
	controller.free()


func test_keyboard_echo_ignored() -> void:
	var controller: InputController = InputController.new()
	var emissions: Array[int] = []
	controller.target_changed.connect(func(target_x: int) -> void: emissions.append(target_x))
	_process_key(controller, KEY_LEFT, true)
	_process_key(controller, KEY_LEFT, true, true)
	_process_key(controller, KEY_RIGHT, true, true)
	_process_key(controller, KEY_LEFT, false, true)
	assert_eq(emissions, [0], "key echo events neither emit nor change held keys")
	_process_key(controller, KEY_LEFT, false)
	assert_eq(emissions, [0, -1], "a real release is still handled after echoes")
	controller.free()
