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


# --- ADR-0022 Crossroads: road stop, clash camera and route themes -----------


func _make_clashing_world(arena: ArenaView) -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	world.state.march_speed = 200
	var group: EnemyGroup = EnemyGroup.new(50, 5000, BattleRules.CONTACT_Z, 0, 0)
	group.soldiers.add(51, 5000, BattleRules.CONTACT_Z, BattleRules.ENEMY_HP)
	group.engaged = true
	world.state.groups.append(group)
	arena.bind(world)
	return world


func test_road_stops_while_clashing_and_resumes_after() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = _make_clashing_world(arena)
	assert_true(world.state.clashing(), "an engaged blitz group clashes")
	assert_eq(world.state.road_speed(), 0, "the road stops during the clash")
	world.state.tick = 10
	arena.refresh([])
	assert_eq(arena._scroll_units, 0, "road, scenery and ground scroll halt during the clash")
	assert_true(is_equal_approx(arena._scenery._scroll, 0.0), "roadside scenery halts too")
	var group: EnemyGroup = world.state.groups[0]
	group.engaged = false
	world.state.tick = 20
	arena.refresh([])
	assert_eq(arena._scroll_units, 2000, "the road resumes at march speed after the clash")
	viewport.queue_free()


func test_speed_lines_fade_while_the_road_stops() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world_fixture: BattleWorld = fixture["world"] as BattleWorld
	world_fixture.state.march_speed = 200
	var lines: MultiMeshInstance3D = arena.get_node("SpeedLines") as MultiMeshInstance3D
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 0.5),
		"200 march speed gives partial streak intensity")
	var world: BattleWorld = _make_clashing_world(arena)
	arena.refresh([])
	assert_true(is_equal_approx(arena.speed_line_intensity, 0.0),
		"streaks fade out while the road stops")
	if lines != null:
		assert_true(not lines.visible, "zero intensity hides the speed lines")
	viewport.queue_free()


func test_camera_eases_closer_during_clash_and_back() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var camera: Camera3D = arena.get_node("ChaseCamera") as Camera3D
	assert_true(camera != null, "camera exists")
	if camera == null:
		viewport.queue_free()
		return
	var normal_z: float = camera.position.z
	var world: BattleWorld = _make_clashing_world(arena)
	for _i: int in 120:
		arena.refresh([])
	assert_true(camera.position.z < normal_z - 0.9,
		"the camera eases ~6 percent closer to the clash line: %.3f" % camera.position.z)
	assert_true(camera.position.z > ArenaView.CAMERA_BACK * ArenaView.CLASH_ZOOM_TARGET - 0.2,
		"the clash zoom stays bounded")
	world.state.groups[0].engaged = false
	for _i: int in 240:
		arena.refresh([])
	assert_true(camera.position.z > normal_z - 0.05,
		"the camera eases back after the clash: %.3f" % camera.position.z)
	viewport.queue_free()


func test_route_theme_lerps_in_and_eases_back() -> void:
	var fixture: Dictionary = _make_view()
	var viewport: SubViewport = fixture["viewport"] as SubViewport
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var world_environment: WorldEnvironment = arena.get_node("BattleEnvironment") as WorldEnvironment
	var sky_material: ProceduralSkyMaterial = world_environment.environment.sky.sky_material as ProceduralSkyMaterial
	var plain_horizon: Color = sky_material.sky_horizon_color
	assert_true(is_equal_approx(arena._route_ground_mix, 0.0), "no route tint without a route")
	world.state.wave_route = BattleRules.RICH
	for _i: int in 120:
		arena.refresh([])
	assert_true(arena.route_mood > 0.7, "the route theme lerps in over ~1.5 s")
	assert_true(sky_material.sky_horizon_color != plain_horizon, "the route tints sky and fog")
	assert_true(is_equal_approx(arena._route_ground_mix, arena.route_mood),
		"the ground shader carries the route tint")
	# v6 review: the road keeps its dirt texture — the theme mixes in by at
	# most THEME_ROAD_MIX_MAX, and the grass (vertex-colour terrain) carries
	# the rest of the theme.
	var track: MeshInstance3D = arena.get_node("Track") as MeshInstance3D
	var track_material: ShaderMaterial = track.material_override as ShaderMaterial
	assert_true(track_material != null, "the road uses the ground shader")
	if track_material != null:
		var road_mix: float = float(track_material.get_shader_parameter("theme_amount"))
		assert_true(road_mix <= ArenaView.THEME_ROAD_MIX_MAX * arena.route_mood + 0.0001,
				"the road tint is capped at %.2f: got %.3f" % [ArenaView.THEME_ROAD_MIX_MAX, road_mix])
		assert_true(road_mix > 0.1,
				"the road still carries a visible fraction of the theme")
	var terrain: MeshInstance3D = arena.get_node("Terrain") as MeshInstance3D
	var terrain_material: StandardMaterial3D = terrain.material_override as StandardMaterial3D
	assert_true(terrain_material != null, "the terrain has a material")
	if terrain_material != null:
		var rich_ground: Color = ArenaView.ROUTE_THEMES[BattleRules.RICH]["ground"] as Color
		assert_true(terrain_material.albedo_color.is_equal_approx(
				Color.WHITE.lerp(rich_ground, arena._route_ground_mix)),
				"the grass albedo multiplies the theme ground colour")
		assert_true(terrain_material.albedo_color != Color.WHITE,
				"the tinted grass is no longer plain white")
	var rich_horizon: Color = sky_material.sky_horizon_color
	world.state.wave_route = BattleRules.BOUNTY
	for _i: int in 120:
		arena.refresh([])
	assert_true(sky_material.sky_horizon_color != rich_horizon, "each route has its own tint")
	# FRENZY keeps working on top of the route theme.
	world.state.frenzy_ticks = 120
	for _i: int in 60:
		arena.refresh([])
	assert_true(arena.frenzy_mood > 0.4, "frenzy mood still rises under a route theme")
	assert_true(arena.route_mood > 0.5, "the route theme survives frenzy")
	world.state.frenzy_ticks = 0
	world.state.wave_route = -1
	for _i: int in 240:
		arena.refresh([])
	assert_true(arena.route_mood < 0.1, "the route theme eases back out")
	assert_true(arena._route_ground_mix < 0.1, "the ground tint eases back out")
	if terrain_material != null:
		assert_true(terrain_material.albedo_color.is_equal_approx(Color.WHITE.lerp(
					arena._route_ground_color, arena._route_ground_mix)),
				"the grass tint follows the eased mix")
		var tint_delta: Color = terrain_material.albedo_color - Color.WHITE
		assert_true(absf(tint_delta.r) + absf(tint_delta.g) + absf(tint_delta.b) < 0.1,
				"the grass tint eases back to white")
	viewport.queue_free()


func test_armory_theme_is_cool_steel_and_distinct_from_safe() -> void:
	# v6 review: ARMORY was a bit close to SAFE and needed a cooler steel-grey
	# / blue world tint.
	var safe: Dictionary = ArenaView.ROUTE_THEMES[BattleRules.SAFE]
	var armory: Dictionary = ArenaView.ROUTE_THEMES[BattleRules.ARMORY]
	var safe_top: Color = safe["top"] as Color
	var armory_top: Color = armory["top"] as Color
	var safe_ground: Color = safe["ground"] as Color
	var armory_ground: Color = armory["ground"] as Color
	assert_true(armory_top.b > armory_top.g and armory_top.b > armory_top.r,
			"the armory sky leans steel blue")
	assert_true(armory_ground.b > armory_ground.g, "the armory ground is a cool blue-grey")
	var top_delta: Vector3 = Vector3(armory_top.r - safe_top.r,
			armory_top.g - safe_top.g, armory_top.b - safe_top.b)
	var ground_delta: Vector3 = Vector3(armory_ground.r - safe_ground.r,
			armory_ground.g - safe_ground.g, armory_ground.b - safe_ground.b)
	assert_true(top_delta.length() > 0.15,
			"the armory sky is clearly distinct from the safe sky")
	assert_true(ground_delta.length() > 0.1,
			"the armory ground is clearly distinct from the safe ground")


# --- ADR-0023 branch roads: physical medians and the squeeze camera ---------


func _make_branch_world(arena: ArenaView, branch: int, k: int, z: int) -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	world.state.branch = branch
	world.state.branch_k = k
	world.state.branch_z = z
	arena.bind(world)
	return world


func _rigs(arena: ArenaView, prefix: String) -> Array[Node3D]:
	var rigs: Array[Node3D] = []
	for child: Node in arena.get_children():
		if child.name.begins_with(prefix):
			rigs.append(child as Node3D)
	return rigs


## The pooled medians for the fork ahead and for the branch on the road are
## independent pools (a branch and the next fork can show at once).
func _fork_rigs(arena: ArenaView) -> Array[Node3D]:
	return _rigs(arena, "ForkMedian_")


func _branch_rigs(arena: ArenaView) -> Array[Node3D]:
	return _rigs(arena, "BranchMedian_")


## MultiMesh.get_instance_transform does not round-trip on this Godot build
## (it returns zero even for buffer-written layers), so read the origins back
## from the 12-float-per-instance buffer instead.
func _instance_origin(mm: MultiMeshInstance3D, i: int) -> Vector3:
	var buffer: PackedFloat32Array = mm.multimesh.buffer
	var offset: int = i * 12
	return Vector3(buffer[offset + 3], buffer[offset + 4], buffer[offset + 5])


func test_medians_hidden_on_the_main_road() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var fork_pool: Array[Node3D] = _fork_rigs(arena)
	var branch_pool: Array[Node3D] = _branch_rigs(arena)
	assert_eq(fork_pool.size(), ArenaView.MEDIAN_RIG_COUNT,
			"two pooled fork median rigs exist")
	assert_eq(branch_pool.size(), ArenaView.MEDIAN_RIG_COUNT,
			"two pooled branch median rigs exist")
	for rig: Node3D in fork_pool + branch_pool:
		assert_true(not rig.visible, "no median on the main road")
	viewport_free(fixture)


func test_median_appears_at_the_fork_and_spans_to_the_rejoin() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.fork = RouteFork.new(3, 30000, [BattleRules.SAFE, BattleRules.RICH])
	arena.refresh([])
	var rigs: Array[Node3D] = _fork_rigs(arena)
	assert_eq(rigs.size(), 2, "two rigs pooled")
	assert_true(rigs[0].visible, "a two-sign fork shows one inner median")
	assert_true(not rigs[1].visible, "the spare rig stays hidden")
	# The fork sits at z=30 m; the median nose is there and the strip runs
	# BRANCH_LEN further, so the rig spans z in [-30 - BRANCH_LEN/1000, -30].
	assert_true(is_equal_approx(rigs[0].position.z, -30.0),
			"the median nose sits at the fork z: %.2f" % rigs[0].position.z)
	var strip: MeshInstance3D = rigs[0].get_node("MedianStrip") as MeshInstance3D
	assert_true(strip != null and strip.mesh is ArrayMesh, "the rig has a median strip mesh")
	viewport_free(fixture)


func test_median_mesh_tapers_to_nose_and_rejoin_points() -> void:
	# Geometry is checked against an explicit length so it does not depend on
	# the sim's BRANCH_LEN fixture values.
	var length: float = 30.0
	var mesh: ArrayMesh = ArenaGeometry.median_mesh(length)
	assert_eq(mesh.get_surface_count(), 1, "the median is one lightweight mesh")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_true(verts.size() > 0, "the median mesh has vertices")
	var min_z: float = 1e9
	var max_z: float = -1e9
	var max_half_width: float = 0.0
	var tip_width: float = 0.0
	var min_y: float = 1e9
	var max_y: float = -1e9
	for v: Vector3 in verts:
		min_z = minf(min_z, v.z)
		max_z = maxf(max_z, v.z)
		max_half_width = maxf(max_half_width, absf(v.x))
		min_y = minf(min_y, v.y)
		max_y = maxf(max_y, v.y)
		if absf(v.z) < 0.001 or absf(v.z + length) < 0.001:
			tip_width = maxf(tip_width, absf(v.x))
	assert_true(is_equal_approx(max_z, 0.0), "the nose tip is at local z=0")
	assert_true(is_equal_approx(min_z, -length), "the rejoin tip is at local z=-length")
	assert_true(is_equal_approx(max_half_width, ArenaGeometry.MEDIAN_WIDTH * 0.5),
			"the strip is MEDIAN_WIDTH wide (1200 sim units)")
	assert_true(tip_width < 0.001, "both ends taper to a point (wedge noses)")
	assert_true(min_y >= -0.0001 and max_y <= ArenaGeometry.MEDIAN_HEIGHT + 0.0001,
			"the median stays a low strip on the road")
	assert_eq(ArenaGeometry.MEDIAN_WIDTH * 1000.0, 1200.0, "the median is ~1200 units wide")


func test_median_borders_match_the_sim_branch_spans() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	# A three-sign fork: two inner medians on the two branch borders.
	world.state.fork = RouteFork.new(4, 20000,
			[BattleRules.SAFE, BattleRules.RICH, BattleRules.AMBUSH])
	arena.refresh([])
	var rigs: Array[Node3D] = _fork_rigs(arena)
	assert_true(rigs[0].visible and rigs[1].visible, "a three-sign fork shows two medians")
	for i: int in 2:
		# The median island is centred ON the inner border (x = (i+1)*TRACK_W/k):
		# the branch roads' spans stop half a median width short of it, so the
		# 1.2 m island fits exactly between them and nobody stands on it.
		var border: int = (i + 1) * BattleRules.TRACK_W / 3
		var expected_x: float = float(border) / 1000.0 - float(BattleRules.TRACK_W) * 0.5 / 1000.0
		assert_true(is_equal_approx(rigs[i].position.x, expected_x),
				"median %d is centred on the branch border x=%d: %.3f vs %.3f"
				% [i, border, rigs[i].position.x, expected_x])
		var left_span: Vector2i = BattleState.branch_span(i, 3)
		var right_span: Vector2i = BattleState.branch_span(i + 1, 3)
		assert_eq(left_span.y, border - BattleRules.BRANCH_MEDIAN_W / 2,
				"the road left of the median stops at its left curb")
		assert_eq(right_span.x, border + BattleRules.BRANCH_MEDIAN_W / 2,
				"the road right of the median starts at its right curb")
		assert_true(is_equal_approx(rigs[i].position.z, -20.0), "the nose sits at the fork z")
	viewport_free(fixture)


func test_medians_scroll_with_the_branch_and_hide_at_the_rejoin() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.branch = 1
	world.state.branch_k = 2
	world.state.branch_z = BattleRules.BRANCH_LEN
	arena.refresh([])
	var rigs: Array[Node3D] = _branch_rigs(arena)
	assert_true(rigs[0].visible, "the median shows while in a branch")
	# At entry the nose is at the army front (z=0); the rejoin is BRANCH_LEN ahead.
	assert_true(is_equal_approx(rigs[0].position.z, 0.0),
			"the nose starts at the army front: %.2f" % rigs[0].position.z)
	assert_true(is_equal_approx(rigs[0].scale.z, 1.0),
			"a full-length branch median is not scaled")
	# As branch_z counts down the whole median (nose and rejoin together) moves
	# toward the army with the road: nose z = branch_run / 1000, and the sim
	# keeps branch_run + branch_z = BRANCH_LEN while the branch scrolls.
	world.state.branch_run = BattleRules.BRANCH_LEN - 12000
	world.state.branch_z = 12000
	arena.refresh([])
	var expected_z: float = float(BattleRules.BRANCH_LEN - 12000) / 1000.0
	assert_true(is_equal_approx(rigs[0].position.z, expected_z),
			"the median scrolls with the road: %.2f" % rigs[0].position.z)
	world.state.branch = -1
	world.state.branch_k = 0
	world.state.branch_z = 0
	world.state.branch_run = 0
	arena.refresh([])
	assert_true(not rigs[0].visible, "the road is whole again after branch_end")
	assert_true(not _fork_rigs(arena)[0].visible,
			"the fork pool stays hidden without a fork ahead")
	viewport_free(fixture)


func test_branch_and_next_fork_medians_show_at_once() -> void:
	# v7 bugfix (seed 1, tick ~960): the army is on its branch road and the
	# NEXT fork is already ahead on the road. The branch median must stay on
	# the current branch instead of jumping to the fork, and both splits show
	# at once from two independent pools.
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.branch = 1
	world.state.branch_k = 2
	world.state.branch_z = 22680
	world.state.branch_run = 52320
	world.state.fork = RouteFork.new(31, 52880, [BattleRules.SAFE, BattleRules.RICH])
	arena.refresh([])
	var branch: Array[Node3D] = _branch_rigs(arena)
	var fork: Array[Node3D] = _fork_rigs(arena)
	assert_true(branch[0].visible, "the current branch keeps its median")
	assert_true(fork[0].visible, "the next fork shows its own median ahead")
	assert_true(not branch[1].visible and not fork[1].visible,
			"the spare rigs of both pools stay hidden")
	# The branch nose is branch_run behind the army front; the fork split sits
	# at the fork z ahead.
	assert_true(is_equal_approx(branch[0].position.z, 52.32),
			"the branch median nose sits branch_run behind: %.2f" % branch[0].position.z)
	assert_true(is_equal_approx(fork[0].position.z, -52.88),
			"the fork median nose sits at the fork z: %.2f" % fork[0].position.z)
	# Both medians sit centred on the same inner border (x = TRACK_W / 2 for a
	# two-sign fork), the island the two branch roads stop short of.
	var border_x: float = float(BattleRules.TRACK_W / 2) / 1000.0 - 5.0
	assert_true(is_equal_approx(branch[0].position.x, border_x)
			and is_equal_approx(fork[0].position.x, border_x),
			"both medians are centred on the inner border x=%.2f" % border_x)
	assert_true(is_equal_approx(branch[0].scale.z, 1.0)
			and is_equal_approx(fork[0].scale.z, 1.0),
			"both splits run the full BRANCH_LEN in this state")
	viewport_free(fixture)


func test_branch_median_shortens_when_a_fork_caps_the_rejoin() -> void:
	# v7: while a fork exists the sim caps branch_z at fork.z - BRANCH_REJOIN_GAP,
	# so the branch can end early. The median must scale to branch_run +
	# branch_z instead of keeping a BRANCH_LEN-long strip that overshoots the
	# early rejoin.
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.branch = 0
	world.state.branch_k = 3
	world.state.branch_run = 30000
	world.state.branch_z = 26000  # capped by a fork ahead at z = 34000
	world.state.fork = RouteFork.new(32, 34000,
			[BattleRules.SAFE, BattleRules.RICH, BattleRules.AMBUSH])
	arena.refresh([])
	var rigs: Array[Node3D] = _branch_rigs(arena)
	assert_eq(rigs.size(), ArenaView.MEDIAN_RIG_COUNT, "two branch rigs pooled")
	assert_true(rigs[0].visible and rigs[1].visible, "a three-road branch shows two medians")
	var expected_scale: float = float(30000 + 26000) / float(BattleRules.BRANCH_LEN)
	assert_true(is_equal_approx(rigs[0].scale.z, expected_scale),
			"the median scales to branch_run + branch_z: %.3f vs %.3f"
			% [rigs[0].scale.z, expected_scale])
	assert_true(is_equal_approx(rigs[0].position.z, 30.0),
			"the nose sits branch_run behind the army front")
	# The rejoin taper lands at -branch_z / 1000 in view space: nose minus the
	# scaled BRANCH_LEN reach.
	var tail_z: float = rigs[0].position.z - ArenaView.BRANCH_LEN_M * rigs[0].scale.z
	assert_true(is_equal_approx(tail_z, -26.0),
			"the rejoin taper lands branch_z ahead: %.2f" % tail_z)
	viewport_free(fixture)


func test_median_props_are_physical_and_ride_the_rig() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.fork = RouteFork.new(5, 15000, [BattleRules.SAFE, BattleRules.RICH])
	arena.refresh([])
	var rigs: Array[Node3D] = _fork_rigs(arena)
	var rig: Node3D = rigs[0]
	var layers: Array[String] = ["Fences", "Rocks", "Hedges", "Bushes", "Pines"]
	var total: int = 0
	for layer_name: String in layers:
		var mm: MultiMeshInstance3D = rig.get_node_or_null(layer_name) as MultiMeshInstance3D
		assert_true(mm != null, "the median carries %s" % layer_name)
		if mm == null:
			continue
		total += mm.multimesh.instance_count
		var deepest: float = 0.0
		for i: int in mm.multimesh.instance_count:
			var origin: Vector3 = _instance_origin(mm, i)
			assert_true(absf(origin.x) < 0.6 and origin.z <= 0.0 and origin.z >= -30.0,
					"%s stays on the median strip" % layer_name)
			deepest = minf(deepest, origin.z)
		# Not stacked at the nose: the layer reaches down the strip.
		assert_true(deepest <= -4.0, "%s spreads along the median: %.1f" % [layer_name, deepest])
	assert_true(total >= 12, "the median is dressed with physical props: %d" % total)
	# Props are static children of the rig: moving the rig moves them all.
	var before: Vector3 = rig.position
	rig.position += Vector3(0.0, 0.0, -1.0)
	var fence: MultiMeshInstance3D = rig.get_node("Fences") as MultiMeshInstance3D
	assert_true(fence != null and is_equal_approx(fence.global_transform.origin.z,
			fence.transform.origin.z + before.z - 1.0),
			"props ride the rig transform")
	rig.position = before
	viewport_free(fixture)


func test_median_is_a_raised_curbed_island() -> void:
	# v7: the median reads as a physical island: a stone curb ring with a
	# grass crown inside it, 0.25-0.4 m tall, not a flat painted strip.
	var mesh: ArrayMesh = ArenaGeometry.median_mesh(30.0)
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var stone: int = 0
	var grass: int = 0
	for i: int in verts.size():
		var c: Color = colors[i]
		if c.g > c.r + 0.02:
			grass += 1
		elif absf(c.r - c.g) < 0.15 and c.r > 0.05:
			stone += 1
	assert_true(grass > 20, "the median carries a grass crown: %d verts" % grass)
	assert_true(stone > 20, "the median has a visible stone curb: %d verts" % stone)
	assert_true(ArenaGeometry.MEDIAN_HEIGHT >= 0.25 and ArenaGeometry.MEDIAN_HEIGHT <= 0.4,
			"the island is 0.25-0.4 m tall: %.2f" % ArenaGeometry.MEDIAN_HEIGHT)
	assert_true(ArenaGeometry.MEDIAN_CURB_H < ArenaGeometry.MEDIAN_HEIGHT,
			"the curb ring sits below the grass crown")
	assert_true(ArenaGeometry.MEDIAN_GRASS_INSET > 0.0
			and ArenaGeometry._median_grass_half(ArenaGeometry.MEDIAN_WIDTH * 0.5)
				< ArenaGeometry.MEDIAN_WIDTH * 0.5,
			"the crown is inset inside the curb")


func test_median_carries_white_edge_lines_for_each_road() -> void:
	# v7: every branch road gets its own painted edge line along the median,
	# flat on the dirt and just outside the 1.2 m footprint.
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.fork = RouteFork.new(21, 20000, [BattleRules.SAFE, BattleRules.RICH])
	arena.refresh([])
	var rig: Node3D = _fork_rigs(arena)[0]
	var lines: Node3D = rig.get_node_or_null("MedianLines") as Node3D
	assert_true(lines != null, "the rig carries road edge lines")
	if lines == null:
		viewport_free(fixture)
		return
	assert_eq(lines.get_child_count(), 2, "one edge line per side of the median")
	var min_abs_x: float = 1e9
	for child: Node in lines.get_children():
		var line: MeshInstance3D = child as MeshInstance3D
		assert_true(line != null and line.mesh is PlaneMesh, "the edge line is flat paint")
		if line == null or not (line.mesh is PlaneMesh):
			continue
		min_abs_x = minf(min_abs_x, absf(line.position.x))
		var quad: PlaneMesh = line.mesh as PlaneMesh
		assert_true(is_equal_approx(quad.size.y,
				float(BattleRules.BRANCH_LEN) / 1000.0 - 2.0 * ArenaGeometry.MEDIAN_NOSE_LEN),
				"the line runs along the straight section")
		assert_true(line.position.y <= 0.05, "the paint stays flat on the road")
	assert_true(min_abs_x > ArenaGeometry.MEDIAN_WIDTH * 0.5,
			"the lines sit just outside the median footprint")
	assert_true(min_abs_x < 0.85, "the lines hug the curb: %.2f" % min_abs_x)
	viewport_free(fixture)


func test_median_nose_and_tail_carry_signposts() -> void:
	# v7: the split nose is a wedge island with a signpost and one arrow board
	# per adjacent road; the rejoin wedge gets a matching signpost. The tall
	# route boards (GateView) stay above the lanes, above the signposts too.
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.fork = RouteFork.new(22, 20000,
			[BattleRules.SAFE, BattleRules.RICH, BattleRules.AMBUSH])
	arena.refresh([])
	var rig: Node3D = _fork_rigs(arena)[0]
	var nose: Node3D = rig.get_node_or_null("NoseSign") as Node3D
	assert_true(nose != null, "the split nose carries a signpost")
	var tail: Node3D = rig.get_node_or_null("TailSign") as Node3D
	assert_true(tail != null, "the rejoin wedge carries a matching signpost")
	if nose == null or tail == null:
		viewport_free(fixture)
		return
	assert_true(is_equal_approx(nose.position.z, ArenaView.MEDIAN_NOSE_SIGN_Z),
			"the nose sign stands on the split wedge")
	assert_true(is_equal_approx(tail.position.z,
			-(float(BattleRules.BRANCH_LEN) / 1000.0 - ArenaView.MEDIAN_TAIL_SIGN_BACK)),
			"the tail sign stands on the rejoin wedge")
	var arrows: int = 0
	for child: Node in nose.get_children():
		if child.name.begins_with("Arrow_"):
			arrows += 1
	assert_eq(arrows, 2, "one arrow board per adjacent branch road")
	var tail_arrows: int = 0
	for child: Node in tail.get_children():
		if child.name.begins_with("Arrow_"):
			tail_arrows += 1
	assert_eq(tail_arrows, 1, "the rejoin sign points the road on")
	var post: MeshInstance3D = nose.get_node_or_null("Post") as MeshInstance3D
	assert_true(post != null and post.mesh is BoxMesh, "the signpost has a pole")
	if post != null and post.mesh is BoxMesh:
		var top: float = post.position.y + (post.mesh as BoxMesh).size.y * 0.5
		assert_true(top < 2.0, "the nose sign stays below the tall route boards: %.2f" % top)
	viewport_free(fixture)


func test_median_hedges_are_dense_near_the_nose() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	world.state.fork = RouteFork.new(23, 20000, [BattleRules.SAFE, BattleRules.RICH])
	arena.refresh([])
	var rig: Node3D = _fork_rigs(arena)[0]
	var hedges: MultiMeshInstance3D = rig.get_node_or_null("Hedges") as MultiMeshInstance3D
	assert_true(hedges != null, "the median carries a hedge row")
	if hedges == null:
		viewport_free(fixture)
		return
	var near: int = 0
	var far: int = 0
	for i: int in hedges.multimesh.instance_count:
		var z: float = _instance_origin(hedges, i).z
		if z >= -12.0:
			near += 1
		else:
			far += 1
	assert_true(near >= 6, "the hedge is dense near the nose: %d" % near)
	assert_true(far > 0, "and thins toward the rejoin: %d" % far)
	viewport_free(fixture)


func test_unpicked_branch_roads_dim_while_the_chosen_stays_bright() -> void:
	# v7: after the army picks, the ground shader dims and desaturates the
	# roads it did not take; the chosen lane stays bright. Uniforms only.
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	var track: MeshInstance3D = arena.get_node("Track") as MeshInstance3D
	var mat: ShaderMaterial = track.material_override as ShaderMaterial
	assert_true(mat != null, "the road carries the ground shader")
	if mat == null:
		viewport_free(fixture)
		return
	arena.refresh([])
	assert_true(is_equal_approx(float(mat.get_shader_parameter("branch_dim")), 0.0),
			"no dimming on the main road")
	world.state.branch = 1
	world.state.branch_k = 2
	world.state.branch_z = BattleRules.BRANCH_LEN
	world.state.branch_run = 0
	for _i: int in 40:
		arena.refresh([])
	var dim: float = float(mat.get_shader_parameter("branch_dim"))
	assert_true(dim > 0.8, "the dim eases in with the branch mood: %.2f" % dim)
	var lane: Vector2 = mat.get_shader_parameter("branch_lane")
	assert_true(is_equal_approx(lane.x, 0.0) and is_equal_approx(lane.y, 5.0),
			"the chosen lane is road 1 of 2: %s" % str(lane))
	var span: Vector2 = mat.get_shader_parameter("branch_z")
	var len_m: float = float(BattleRules.BRANCH_LEN) / 1000.0
	assert_true(is_equal_approx(span.x, 0.0) and is_equal_approx(span.y, -len_m),
			"the dimmed span runs from the nose to the rejoin: %s" % str(span))
	# As the branch scrolls, the dimmed span moves with the road: the nose is
	# branch_run behind the army front, the rejoin branch_z ahead.
	world.state.branch_run = 50000
	world.state.branch_z = 25000
	arena.refresh([])
	span = mat.get_shader_parameter("branch_z")
	assert_true(is_equal_approx(span.x, 50.0) and is_equal_approx(span.y, -25.0),
			"the span scrolls with the branch: %s" % str(span))
	# An early rejoin (the fork cap) shortens the dimmed span instead of
	# keeping it BRANCH_LEN long.
	world.state.branch_run = 10000
	world.state.branch_z = 9000
	arena.refresh([])
	span = mat.get_shader_parameter("branch_z")
	assert_true(is_equal_approx(span.x, 10.0) and is_equal_approx(span.y, -9.0),
			"an early rejoin shortens the dimmed span: %s" % str(span))
	# After the rejoin everything is bright again.
	world.state.branch = -1
	world.state.branch_k = 0
	world.state.branch_z = 0
	for _i: int in 120:
		arena.refresh([])
	dim = float(mat.get_shader_parameter("branch_dim"))
	assert_true(dim < 0.1, "the dim eases back out after branch_end: %.2f" % dim)
	viewport_free(fixture)


func test_branch_camera_squeeze_drops_and_eases_back() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var camera: Camera3D = arena.get_node("ChaseCamera") as Camera3D
	var world: BattleWorld = fixture["world"] as BattleWorld
	var normal_height: float = camera.position.y
	world.state.branch = 0
	world.state.branch_k = 2
	world.state.branch_z = BattleRules.BRANCH_LEN
	for _i: int in 90:
		arena.refresh([])
	assert_true(camera.position.y < normal_height - 0.2,
			"the camera drops for the branch squeeze: %.3f" % camera.position.y)
	assert_true(camera.position.y > normal_height * 0.9, "the drop stays gentle")
	assert_true(camera.fov < ArenaView.CAMERA_FOV, "the FOV narrows inside the branch")
	assert_true(camera.fov >= ArenaView.FOV_MIN, "the squeezed FOV stays in bounds")
	world.state.branch = -1
	for _i: int in 180:
		arena.refresh([])
	assert_true(camera.position.y > normal_height - 0.05,
			"the camera eases back after branch_end: %.3f" % camera.position.y)
	assert_true(camera.fov > ArenaView.CAMERA_FOV - 0.5, "the FOV eases back out")
	viewport_free(fixture)


func test_median_rigs_are_built_once_and_never_replaced() -> void:
	var fixture: Dictionary = _make_view()
	var arena: ArenaView = fixture["arena"] as ArenaView
	var world: BattleWorld = fixture["world"] as BattleWorld
	arena.refresh([])
	var forks: Array[Node3D] = _fork_rigs(arena)
	var branches: Array[Node3D] = _branch_rigs(arena)
	assert_eq(forks.size(), ArenaView.MEDIAN_RIG_COUNT, "fork rigs exist after bind")
	assert_eq(branches.size(), ArenaView.MEDIAN_RIG_COUNT, "branch rigs exist after bind")
	# Run a whole fork + branch episode; the same rig nodes must be reused.
	world.state.fork = RouteFork.new(6, 30000, [BattleRules.SAFE, BattleRules.RICH])
	for _i: int in 60:
		arena.refresh([])
	world.state.fork = null
	world.state.branch = 0
	world.state.branch_k = 2
	world.state.branch_z = 20000
	for _i: int in 60:
		arena.refresh([])
	assert_eq(_fork_rigs(arena), forks, "the same pooled fork rigs are reused across the episode")
	assert_eq(_branch_rigs(arena), branches,
			"the same pooled branch rigs are reused across the episode")
	var node_count: int = arena.get_child_count()
	for _i: int in 120:
		arena.refresh([])
	assert_eq(arena.get_child_count(), node_count, "refresh never adds nodes")
	viewport_free(fixture)


func viewport_free(fixture: Dictionary) -> void:
	(fixture["viewport"] as SubViewport).queue_free()
