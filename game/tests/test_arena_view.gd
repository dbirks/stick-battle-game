extends GdTest
## Portrait framing is checked in an explicit 540x960 SubViewport, including
## headless runs where the main window size is not a useful testing surface.


func _make_view() -> Dictionary:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(540, 960)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tree.root.add_child(viewport)
	var arena: ArenaView = ArenaView.new()
	viewport.add_child(arena)
	var world: BattleWorld = BattleWorld.new()
	arena.bind(world)
	return {"viewport": viewport, "arena": arena, "world": world}


func test_portrait_framing_and_current_camera() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var cameras: Array[Camera3D] = []
	for child: Node in arena.get_children():
		if child is Camera3D:
			cameras.append(child as Camera3D)
	assert_eq(cameras.size(), 1, "ArenaView creates one camera")
	if cameras.size() == 1:
		var camera: Camera3D = cameras[0]
		assert_true(camera.current, "the chase camera is current")
		assert_eq(viewport.get_camera_3d(), camera, "the SubViewport uses the chase camera")
		var ally: Vector2 = camera.unproject_position(Vector3(0.0, 0.0, 0.0))
		assert_true(ally.x >= 0.0 and ally.x <= 540.0 and ally.y >= 640.0 and ally.y <= 960.0,
				"ally front is inside the lower third: %s" % str(ally))
		var enemy: Vector2 = camera.unproject_position(Vector3(0.0, 0.0, -40.0))
		assert_true(enemy.x >= 0.0 and enemy.x <= 540.0 and enemy.y >= 0.0 and enemy.y <= 960.0,
				"40 m enemy point is visible: %s" % str(enemy))
		var left: Vector2 = camera.unproject_position(Vector3(-5.0, 0.0, 0.0))
		var right: Vector2 = camera.unproject_position(Vector3(5.0, 0.0, 0.0))
		assert_true(left.x >= 0.0 and right.x <= 540.0,
				"both track edges are visible at the ally line: %s / %s" % [str(left), str(right)])
	viewport.queue_free()


func test_follow_and_engage_shake_are_bounded() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var camera: Camera3D = null
	for child: Node in arena.get_children():
		if child is Camera3D:
			camera = child as Camera3D
	assert_true(camera != null, "camera exists for follow test")
	if camera != null:
		world.state.squad_x = 10000
		arena.refresh([])
		assert_true(camera.position.x > 0.0 and camera.position.x <= 0.9,
				"one smoothed follow step stays within 30 percent: %.4f" % camera.position.x)
		for i: int in range(200):
			arena.refresh([])
		assert_true(camera.position.x <= 1.5001, "follow never exceeds 30 percent offset")
		var before: Vector3 = camera.position
		var hash_before: String = world.state_hash()
		arena.refresh([{"type": "engage", "group": 1}])
		var shake: Vector3 = camera.position - before
		assert_true(shake.length() > 0.0 and shake.length() <= 0.1001,
				"engage shake is short and capped at 0.1 m: %.4f" % shake.length())
		assert_eq(world.state_hash(), hash_before, "refresh does not mutate simulation state")
	viewport.queue_free()
