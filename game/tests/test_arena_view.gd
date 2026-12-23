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


func test_scroll_is_continuous_across_march_speed_change() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.march_speed = 150
	arena.bind(world)
	world.state.tick = 60
	arena.refresh([])
	assert_eq(arena._scroll_units, 9000, "60 ticks at 150 accumulate 9000 scroll units")
	assert_true(is_equal_approx(arena._scenery._scroll, arena._scroll),
			"roadside scenery uses the road's cumulative scroll")
	var before: float = arena._scroll
	world.state.march_speed = 250
	arena.refresh([])
	assert_eq(arena._scroll, before, "changing speed without a tick does not jump the road")
	world.state.tick = 100
	arena.refresh([])
	assert_eq(arena._scroll_units, 19000, "40 ticks at 250 add exactly 10000 units")
	assert_true(is_equal_approx(arena._scroll - before, 10.0), "scroll grows by ticks * speed / 1000")
	arena.on_restart()
	assert_eq(arena._scroll_units, 0, "restart resets cumulative scroll")
	assert_eq(arena._scroll, 0.0, "restart clears the shader scroll")
	world.state.tick = 20
	arena.refresh([])
	assert_eq(arena._scroll_units, 0, "a backwards tick reset cannot create negative scroll")
	viewport.queue_free()


func test_speed_line_intensity_and_visibility() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var lines: MultiMeshInstance3D = arena.get_node("SpeedLines") as MultiMeshInstance3D
	assert_true(lines != null, "speed lines use one MultiMesh instance")
	world.state.march_speed = 150
	world.state.frenzy_ticks = 0
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 0.0), "150 without frenzy is invisible")
	if lines != null:
		assert_true(not lines.visible, "zero intensity hides the speed-line node")
		assert_eq(lines.multimesh.visible_instance_count, 0, "zero intensity shows no streaks")
	world.state.march_speed = 250
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 1.0), "250 reaches full base intensity")
	if lines != null:
		assert_true(lines.visible, "positive intensity shows speed lines")
		assert_eq(lines.multimesh.visible_instance_count, 48, "full intensity uses the capped pool")
		for i: int in lines.multimesh.instance_count:
			var streak_basis: Basis = _buffer_transform(lines.multimesh, i).basis
			assert_true(absf(streak_basis.y.y) < 0.0001 and absf(streak_basis.y.z) > 0.0,
					"every speed-line long axis follows track Z, including air bands")
	world.state.frenzy_ticks = 120
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 1.0), "250 with frenzy clamps to full intensity")
	world.state.march_speed = 150
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 0.6), "frenzy adds 0.6 intensity")
	viewport.queue_free()


func test_frenzy_mood_rises_and_eases_back() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var world_environment: WorldEnvironment = arena.get_node("BattleEnvironment") as WorldEnvironment
	if world_environment == null:
		viewport.queue_free()
		return
	var sky_material: ProceduralSkyMaterial = world_environment.environment.sky.sky_material as ProceduralSkyMaterial
	var morning_horizon: Color = sky_material.sky_horizon_color
	world.state.march_speed = 250
	world.state.frenzy_ticks = 120
	for i: int in range(45):
		arena.refresh([])
	var risen: float = arena.frenzy_mood
	assert_true(risen > 0.5, "frenzy mood rises while the timer is active")
	assert_true(sky_material.sky_horizon_color != morning_horizon, "frenzy warms the sky and fog")
	world.state.frenzy_ticks = 0
	for i: int in range(120):
		arena.refresh([])
	assert_true(arena.frenzy_mood < risen, "frenzy mood falls after the timer ends")
	assert_true(arena.frenzy_mood < 0.01, "frenzy mood eases back to the normal mood")
	viewport.queue_free()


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


func test_terrain_foothills_and_endless_road() -> void:
	for x: float in [-5.2, -5.0, 0.0, 5.0, 5.2, 12.0, 18.0]:
		assert_true(absf(ArenaGeometry.terrain_height(x) + 0.12) < 0.0001,
				"road bed remains flat at x=%.1f" % x)
	assert_true(ArenaGeometry.terrain_height(78.0) > 0.0, "outer foothills rise above the old sunken edge")
	assert_true(ArenaGeometry.terrain_height(90.0) > 1.0, "wide terrain supports the mountain feet")
	var mesh: ArrayMesh = ArenaGeometry.terrain_mesh()
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var min_x: float = 90.0
	var max_x: float = -90.0
	var min_z: float = 35.0
	var max_z: float = -235.0
	var road_flat: bool = true
	for vertex: Vector3 in vertices:
		min_x = minf(min_x, vertex.x)
		max_x = maxf(max_x, vertex.x)
		min_z = minf(min_z, vertex.z)
		max_z = maxf(max_z, vertex.z)
		if absf(vertex.x) <= 5.2:
			road_flat = road_flat and absf(vertex.y + 0.12) < 0.0001
	assert_true(is_equal_approx(min_x, -90.0) and is_equal_approx(max_x, 90.0), "terrain spans the wide valley")
	assert_true(is_equal_approx(min_z, -235.0) and is_equal_approx(max_z, 35.0), "terrain reaches the distant pass")
	assert_true(road_flat, "mesh road bed stays below the road")
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var track: MeshInstance3D = arena.get_node("Track") as MeshInstance3D
	var plane: PlaneMesh = track.mesh as PlaneMesh
	assert_true(track.position.z - plane.size.y * 0.5 <= -235.0, "road reaches the distant pass")
	var world_environment: WorldEnvironment = arena.get_node("BattleEnvironment") as WorldEnvironment
	assert_true(world_environment.environment.fog_depth_begin > 90.0, "near enemies remain outside distance fog")
	assert_true(world_environment.environment.fog_mode == Environment.FOG_MODE_DEPTH, "distant road uses depth fog")
	assert_true(is_equal_approx(world_environment.environment.fog_density, 1.0), "depth fog has a visible strength")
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


func test_camera_juice_and_wave_mood() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var camera: Camera3D = arena.get_node("ChaseCamera") as Camera3D
	var world_environment: WorldEnvironment = arena.get_node("BattleEnvironment") as WorldEnvironment
	var sun: DirectionalLight3D = arena.get_node("Sun") as DirectionalLight3D
	assert_true(camera != null and world_environment != null and sun != null, "camera and mood nodes exist")
	if camera == null or world_environment == null or sun == null:
		viewport.queue_free()
		return
	var sky_material: ProceduralSkyMaterial = world_environment.environment.sky.sky_material as ProceduralSkyMaterial
	var morning_top: Color = sky_material.sky_top_color
	var morning_horizon: Color = sky_material.sky_horizon_color
	var morning_sun: Color = sun.light_color
	var morning_fog: Color = world_environment.environment.fog_light_color

	world.state.squad_x = 10000
	arena.refresh([])
	var banked_roll: float = camera.rotation.z
	assert_true(absf(banked_roll) > 0.0001, "lateral follow produces camera banking")
	for i: int in range(240):
		arena.refresh([])
	assert_true(absf(camera.rotation.z) < 0.001, "banking returns toward level")

	world.state.allies = Troops.new(BattleRules.ALLY, -1)
	for i: int in range(600):
		world.state.allies.add(i + 1, 5000, 0, BattleRules.ALLY_HP)
	for i: int in range(120):
		arena.refresh([])
	assert_true(camera.fov >= 52.0 and camera.fov <= 60.0, "army FOV remains bounded")
	assert_true(camera.fov > 55.0, "large army gently widens FOV")
	var before_punch: float = camera.fov
	arena.refresh([{"type": "gate", "team": BattleRules.ALLY, "op": "mul"}])
	assert_true(camera.fov > before_punch and camera.fov <= 60.0, "mul gate gives a bounded FOV punch")

	var boss: EnemyGroup = EnemyGroup.new(9999, 5000, 60000, 80, 4, BattleRules.BOSS)
	boss.soldiers.add(10000, 5000, 60000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(boss)
	world.state.wave = 4
	var hash_before: String = world.state_hash()
	for i: int in range(120):
		arena.refresh([])
	assert_true(sky_material.sky_top_color != morning_top, "boss wave shifts sky top color")
	assert_true(sky_material.sky_horizon_color != morning_horizon, "boss wave shifts horizon color")
	assert_true(sun.light_color != morning_sun, "boss wave shifts sunlight color")
	assert_true(world_environment.environment.fog_light_color != morning_fog, "boss wave shifts fog color")
	assert_eq(world.state_hash(), hash_before, "camera and mood refresh do not mutate simulation state")
	viewport.queue_free()


func test_wildflower_and_pine_meshes() -> void:
	var flowers: ArrayMesh = ArenaGeometry.wildflower_mesh()
	var pines: ArrayMesh = ArenaGeometry.pine_mesh()
	assert_eq(flowers.get_surface_count(), 1, "wildflowers are one lightweight mesh")
	assert_eq(pines.get_surface_count(), 1, "pines are one lightweight mesh")
	var flower_arrays: Array = flowers.surface_get_arrays(0)
	var flower_vertices: PackedVector3Array = flower_arrays[Mesh.ARRAY_VERTEX]
	var min_flower_y: float = 1000.0
	for vertex: Vector3 in flower_vertices:
		min_flower_y = minf(min_flower_y, vertex.y)
	assert_true(flower_vertices.size() > 0 and absf(min_flower_y) < 0.0001, "wildflower blades start at y=0")
	for color: Color in [Color("#ffd95a"), Color("#fffdf5"), Color("#ff8c7a")]:
		assert_true(_mesh_has_color(flowers, color), "wildflower blossom color %s is present" % color.to_html())
	for color: Color in [Color("#2d6a4f"), Color("#3b8059"), Color("#4f9468")]:
		assert_true(_mesh_has_color(pines, color), "pine cone color %s is present" % color.to_html())
	var pine_arrays: Array = pines.surface_get_arrays(0)
	var pine_vertices: PackedVector3Array = pine_arrays[Mesh.ARRAY_VERTEX]
	var min_pine_y: float = 1000.0
	for vertex: Vector3 in pine_vertices:
		min_pine_y = minf(min_pine_y, vertex.y)
	assert_true(pine_vertices.size() > 0 and absf(min_pine_y) < 0.0001, "pine trunk starts at y=0")


func test_wildflower_and_pine_layers_scroll_and_stay_grounded() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var scenery: ArenaScenery = ArenaScenery.new()
	scenery.setup(root)
	var flowers: MultiMeshInstance3D = root.get_node("Wildflowers") as MultiMeshInstance3D
	var pines: MultiMeshInstance3D = root.get_node("Pines") as MultiMeshInstance3D
	assert_true(flowers != null and pines != null, "both scenery layers are MultiMesh instances")
	if flowers == null or pines == null:
		root.queue_free()
		return
	assert_eq(flowers.multimesh.instance_count, 96, "wildflower layer has 96 instances")
	assert_eq(pines.multimesh.instance_count, 28, "pine layer has 28 instances")
	var flower_before: Transform3D = _buffer_transform(flowers.multimesh, 0)
	var pine_before: Transform3D = _buffer_transform(pines.multimesh, 0)
	var min_pine_scale: float = 1000.0
	var max_pine_scale: float = 0.0
	for i: int in range(flowers.multimesh.instance_count):
		var origin: Vector3 = _buffer_transform(flowers.multimesh, i).origin
		var distance: float = absf(origin.x)
		assert_true(distance >= 6.19 and distance <= 24.01, "wildflowers stay off the road")
		assert_true(absf(origin.y - ArenaGeometry.terrain_height(origin.x)) < 0.05, "wildflowers follow terrain height")
	for i: int in range(pines.multimesh.instance_count):
		var transform: Transform3D = _buffer_transform(pines.multimesh, i)
		var origin: Vector3 = transform.origin
		var distance: float = absf(origin.x)
		assert_true(distance >= 13.49 and distance <= 38.01, "pines stay on the outer foothills")
		assert_true(absf(origin.y - ArenaGeometry.terrain_height(origin.x)) < 0.05, "pines follow terrain height")
		var pine_scale: float = transform.basis.get_scale().x
		min_pine_scale = minf(min_pine_scale, pine_scale)
		max_pine_scale = maxf(max_pine_scale, pine_scale)
	assert_true(min_pine_scale >= 0.89 and max_pine_scale <= 1.61 and max_pine_scale - min_pine_scale > 0.1,
			"pine scales vary within 0.9..1.6")
	var pine_material: ShaderMaterial = pines.material_override as ShaderMaterial
	assert_true(pine_material != null and pine_material.shader.resource_path == "res://view3d/prop_sway.gdshader",
			"pines use the shared sway shader")
	scenery.refresh(10, 2.5)
	var flower_after: Transform3D = _buffer_transform(flowers.multimesh, 0)
	var pine_after: Transform3D = _buffer_transform(pines.multimesh, 0)
	assert_true(is_equal_approx(flower_after.origin.z - flower_before.origin.z, 2.5),
			"wildflowers use the supplied cumulative road scroll")
	assert_true(is_equal_approx(pine_after.origin.z - pine_before.origin.z, 2.5),
			"pines use the supplied cumulative road scroll")
	root.queue_free()


func _buffer_transform(multimesh: MultiMesh, index: int) -> Transform3D:
	var buffer: PackedFloat32Array = multimesh.buffer
	var offset: int = index * 12
	var basis: Basis = Basis(
			Vector3(buffer[offset + 0], buffer[offset + 4], buffer[offset + 8]),
			Vector3(buffer[offset + 1], buffer[offset + 5], buffer[offset + 9]),
			Vector3(buffer[offset + 2], buffer[offset + 6], buffer[offset + 10]))
	var origin: Vector3 = Vector3(buffer[offset + 3], buffer[offset + 7], buffer[offset + 11])
	return Transform3D(basis, origin)


func _mesh_has_color(mesh: ArrayMesh, color: Color) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for candidate: Color in colors:
		if candidate == color:
			return true
	return false
