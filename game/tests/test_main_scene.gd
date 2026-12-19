extends GdTest


func test_main_scene_and_restart() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	assert_true(tree != null, "runner exposes the main loop")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var scene: Node = packed.instantiate()
	tree.root.add_child(scene)
	scene.set("harness_mode", true)

	scene.call("advance_ticks", 200)
	var world: PocWorld = scene.get("world") as PocWorld
	var state: Dictionary = world.canonical()
	assert_eq(int(state["tick"]), 200, "advance_ticks steps the world")

	var restart_button: Button = scene.get_node("UI/RestartButton") as Button
	restart_button.pressed.emit()
	state = world.canonical()
	assert_eq(int(state["tick"]), 0, "restart resets the tick")
	assert_eq(int(state["score"]), 0, "restart resets the score")
	assert_eq(int(state["target_x"]), -1, "restart clears the target")
	assert_eq(int(state["seed"]), 2, "restart advances the seed")
	var game_over_label: Label = scene.get_node("UI/GameOverLabel") as Label
	assert_true(not game_over_label.visible, "restart hides the game-over label")

	var observation: Dictionary = scene.call("observation")
	var expected_keys: Array[String] = [
		"tick", "viewport", "player_x", "collectible", "score", "misses", "remaining", "over"
	]
	assert_eq(observation.size(), expected_keys.size(), "observation has exactly eight keys")
	for key: String in expected_keys:
		assert_true(observation.has(key), "observation contains " + key)

	scene.free()
