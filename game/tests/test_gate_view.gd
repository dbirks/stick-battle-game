extends GdTest
## GateView reads state only: one node per strip with panels and labels,
## count bubbles for the ally squad and every enemy group, strips removed with state.


func _make_world() -> BattleWorld:
	var world := BattleWorld.new()
	var s: BattleState = world.state
	s.strips.append(GateStrip.make(s.new_id(), 12000, 0, [["add", 12], ["mul", 2]]))
	var group := EnemyGroup.new(s.new_id(), 3000, 26000, 100, 0)
	for i: int in 9:
		var e := BSoldier.new(s.new_id(), BattleRules.ENEMY, 3000, 26000, BattleRules.ENEMY_HP, group.id)
		e.slot = i
		group.soldiers.append(e)
	s.groups.append(group)
	return world


func _make_view(world: BattleWorld) -> GateView:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: GateView = GateView.new()
	tree.root.add_child(view)
	view.bind(world)
	return view


func _make_camera_view(world: BattleWorld) -> Dictionary:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(540, 960)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.fov = ArenaView.CAMERA_FOV
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.position = Vector3(0.0, ArenaView.CAMERA_HEIGHT, ArenaView.CAMERA_BACK)
	camera.rotation_degrees = Vector3(ArenaView.CAMERA_PITCH, 0.0, 0.0)
	viewport.add_child(camera)
	camera.current = true
	var view: GateView = GateView.new()
	viewport.add_child(view)
	view.bind(world)
	view.refresh([])
	return {"viewport": viewport, "view": view, "camera": camera}


func _make_engaged_world() -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.clear()
	s.squad_x = 5000
	for i: int in 12:
		var ally: BSoldier = BSoldier.new(s.new_id(), BattleRules.ALLY, 5000,
				-(i / 6) * 1000, BattleRules.ALLY_HP)
		ally.slot = i
		s.allies.append(ally)
	var group: EnemyGroup = EnemyGroup.new(s.new_id(), 5000, 600, 0, 0)
	group.engaged = true
	for i: int in 6:
		var enemy: BSoldier = BSoldier.new(s.new_id(), BattleRules.ENEMY, 5000, 600,
				BattleRules.ENEMY_HP, group.id)
		enemy.slot = i
		group.soldiers.append(enemy)
	s.groups.append(group)
	return world


func test_panels_labels_and_count_bubbles() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = world.state.strips[0]
	var node: Node = view.get_node_or_null("Strip_%d" % strip.id)
	assert_true(node != null, "a node exists for the strip")
	if node == null:
		view.queue_free()
		return
	assert_eq(node.position.z, -12.0, "strip sits at -z/1000")
	var labels: Array[String] = []
	var panels: Array[MeshInstance3D] = []
	for child: Node in node.get_children():
		if child is Label3D:
			var label: Label3D = child as Label3D
			labels.append(label.text)
			assert_true(label.font_size >= 100, "gate text uses a large font")
			assert_true(label.outline_size >= 12, "gate text has a thick dark outline")
			assert_true(label.font_size * label.pixel_size >= GateView.PANEL_HEIGHT * 0.35,
					"gate text is about 40 percent of the panel height")
			assert_eq(label.billboard, BaseMaterial3D.BILLBOARD_DISABLED, "gate labels do not billboard")
		elif child is MeshInstance3D:
			panels.append(child as MeshInstance3D)
	assert_eq(panels.size(), 2, "two panel meshes")
	assert_true(labels.has("+12") and labels.has("×2"), "labels are +12 and ×2: %s" % str(labels))
	if panels.size() == 2:
		var expected_width: float = float(strip.panels[0].x1 - strip.panels[0].x0 - 2 * GateView.PANEL_GAP) / 1000.0
		assert_true(absf(panels[0].mesh.size.x - expected_width) < 0.0001, "panel width is the span minus the gap: %f" % panels[0].mesh.size.x)
		assert_true(absf(panels[0].mesh.size.y - 2.6) < 0.0001, "panels are about 2.6 m tall: %f" % panels[0].mesh.size.y)
		assert_true(panels[1].position.x - panels[0].position.x > panels[0].mesh.size.x,
				"there is a visible gap between panels")
	var ally_bubble: Label3D = view.find_child("AllyBubble", true, false) as Label3D
	assert_true(ally_bubble != null, "ally bubble exists")
	if ally_bubble != null:
		assert_eq(ally_bubble.text, str(world.state.allies.size()), "ally bubble shows the ally count")
		assert_true(absf(ally_bubble.position.y - GateView.BUBBLE_Y) < 0.0001, "ally bubble floats above the squad")
		assert_true(ally_bubble.font_size >= 140 and ally_bubble.outline_size >= 12,
				"ally count is large with a thick outline")
		assert_true(ally_bubble.font_size * ally_bubble.pixel_size >= 2.0,
				"ally count is readable at the back of the track")
	var group: EnemyGroup = world.state.groups[0]
	var enemy_bubble: Label3D = view.find_child("GroupBubble_%d" % group.id, true, false) as Label3D
	assert_true(enemy_bubble != null, "enemy bubble exists")
	if enemy_bubble != null:
		assert_eq(enemy_bubble.text, "9", "enemy bubble shows the exact group count")
		assert_eq(enemy_bubble.position.z, -26.0, "bubble sits above the group depth")
		assert_true(enemy_bubble.font_size >= 140 and enemy_bubble.outline_size >= 12,
				"enemy count is large with a thick outline")
		assert_eq(enemy_bubble.outline_modulate, Color("#101522"), "enemy count has a dark outline")
		var backing: MeshInstance3D = enemy_bubble.get_node_or_null("BubbleBacking") as MeshInstance3D
		assert_true(backing != null, "enemy count has a dark backing")
		if backing != null:
			var material: StandardMaterial3D = backing.material_override as StandardMaterial3D
			assert_true(material != null and material.disable_fog,
					"the backing material is verified to disable fog in Godot 4.7")
	view.queue_free()


func test_engaged_bubble_uses_depth_and_stays_separated() -> void:
	var world: BattleWorld = _make_engaged_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var ally: Label3D = view.find_child("AllyBubble", true, false) as Label3D
	var group: EnemyGroup = world.state.groups[0]
	var enemy: Label3D = view.find_child("GroupBubble_%d" % group.id, true, false) as Label3D
	assert_true(ally != null and enemy != null, "both clash count bubbles exist")
	if ally != null and enemy != null:
		assert_true(absf(ally.position.z - 0.5) < 0.0001, "ally bubble is above the formation middle")
		assert_true(enemy.position.z < -0.6, "close enemy bubble is pushed farther away")
		assert_true(ally.position.distance_to(enemy.position) >= 1.5,
				"clash bubbles are at least 1.5 m apart in world space")
		assert_eq(ally.text, "12", "ally bubble uses the exact state count")
		assert_eq(enemy.text, "6", "enemy bubble uses the exact state count")
	view.queue_free()


func test_large_ally_bubble_clears_nearest_gate_labels() -> void:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.clear()
	s.squad_x = 5000
	for i: int in 300:
		var offset: Vector2i = Formation.slot_offset(i, 300)
		var ally: BSoldier = BSoldier.new(s.new_id(), BattleRules.ALLY, 5000 + offset.x,
				-offset.y, BattleRules.ALLY_HP)
		ally.slot = i
		s.allies.append(ally)
	var strip: GateStrip = GateStrip.make(s.new_id(), 2300, 0,
			[["add", 3], ["add", 14], ["sub", 7]])
	s.strips.append(strip)
	var rig: Dictionary = _make_camera_view(world)
	var viewport: SubViewport = rig["viewport"]
	var view: GateView = rig["view"]
	var camera: Camera3D = rig["camera"]
	assert_eq(view.get_viewport().get_camera_3d(), camera, "the battle camera is active in the test viewport")
	var ally_bubble: Label3D = view.find_child("AllyBubble", true, false) as Label3D
	var strip_node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(ally_bubble != null and strip_node != null, "large-army fixture created both views")
	if ally_bubble != null and strip_node != null:
		var bubble_rect: Rect2 = GateView._bubble_screen_rect(ally_bubble,
				ally_bubble.global_position, camera)
		var overlaps: bool = false
		for child: Node in strip_node.get_children():
			if child is Label3D:
				var panel_label: Label3D = child as Label3D
				var panel_rect: Rect2 = GateView._bubble_screen_rect(panel_label,
						panel_label.global_position, camera)
				if GateView._screen_rects_overlap(bubble_rect, panel_rect):
					overlaps = true
		assert_true(not overlaps, "AllyBubble screen rect clears every nearest-strip panel label")
	viewport.queue_free()


func _strip_label_rects(view: GateView, strip_id: int, camera: Camera3D) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip_id) as Node3D
	if node == null:
		return rects
	for child: Node in node.get_children():
		if child is Label3D:
			var label: Label3D = child as Label3D
			rects.append(GateView._bubble_screen_rect(label, label.global_position, camera))
	return rects


func _assert_clears(rect: Rect2, others: Array[Rect2], msg: String) -> void:
	for other: Rect2 in others:
		assert_true(not GateView._screen_rects_overlap(rect, other), msg)


## 14 enemy groups behind two strips with a real camera. The placement rules
## must still hold on consecutive refreshes, i.e. the temporal-coherence path
## (search restarts from last frame's offset) never settles into an overlap.
func test_fourteen_groups_behind_two_strips_hold_rules_across_refreshes() -> void:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.clear()
	s.squad_x = 5000
	for i: int in 60:
		var offset: Vector2i = Formation.slot_offset(i, 60)
		var ally: BSoldier = BSoldier.new(s.new_id(), BattleRules.ALLY, 5000 + offset.x,
				-offset.y, BattleRules.ALLY_HP)
		ally.slot = i
		s.allies.append(ally)
	for strip_z: int in [3000, 1500]:
		s.strips.append(GateStrip.make(s.new_id(), strip_z, 0,
				[["add", 5], ["mul", 2], ["sub", 3]]))
	for gi: int in 14:
		var gx: int = 1200 + gi * 560
		var gz: int = 11000 + gi * 600
		var group: EnemyGroup = EnemyGroup.new(s.new_id(), gx, gz, 0, 0)
		for i: int in 8:
			var enemy: BSoldier = BSoldier.new(s.new_id(), BattleRules.ENEMY, gx, gz,
					BattleRules.ENEMY_HP, group.id)
			enemy.slot = i
			group.soldiers.append(enemy)
		s.groups.append(group)
	var rig: Dictionary = _make_camera_view(world)
	var viewport: SubViewport = rig["viewport"]
	var view: GateView = rig["view"]
	var camera: Camera3D = rig["camera"]
	var ally_bubble: Label3D = view.find_child("AllyBubble", true, false) as Label3D
	assert_true(ally_bubble != null, "ally bubble exists")
	if ally_bubble == null:
		viewport.queue_free()
		return
	var nearest_strip: GateStrip = null
	for strip: GateStrip in s.strips:
		if not strip.ally_crossed and (nearest_strip == null or strip.z < nearest_strip.z):
			nearest_strip = strip
	assert_true(nearest_strip != null, "an uncleared strip exists")
	for frame: int in 3:
		# Nudge the camera so the placement memo cannot skip this frame: the
		# temporal path (search restarts from last frame's offset) must run.
		camera.position = Vector3(0.0, ArenaView.CAMERA_HEIGHT,
				ArenaView.CAMERA_BACK - 0.05 * float(frame))
		view.refresh([])
		assert_eq(ally_bubble.text, "60", "ally bubble shows the exact state count (frame %d)" % frame)
		var ally_rect: Rect2 = GateView._bubble_screen_rect(ally_bubble,
				ally_bubble.global_position, camera)
		if nearest_strip != null:
			_assert_clears(ally_rect, _strip_label_rects(view, nearest_strip.id, camera),
					"ally bubble clears the nearest strip labels (frame %d)" % frame)
		var group_rects: Array[Rect2] = []
		for g: EnemyGroup in s.groups:
			var bubble: Label3D = view.find_child("GroupBubble_%d" % g.id, true, false) as Label3D
			assert_true(bubble != null, "a bubble exists for every group (frame %d)" % frame)
			if bubble == null:
				continue
			assert_eq(bubble.text, "8", "enemy bubble shows the exact group count (frame %d)" % frame)
			var backing: MeshInstance3D = bubble.get_node_or_null("BubbleBacking") as MeshInstance3D
			var material: StandardMaterial3D = null
			if backing != null:
				material = backing.material_override as StandardMaterial3D
			assert_true(material != null and material.disable_fog,
					"the count plate disables fog (frame %d)" % frame)
			var rect: Rect2 = GateView._bubble_screen_rect(bubble, bubble.global_position, camera)
			var nearer: Array[Rect2] = []
			for strip: GateStrip in s.strips:
				if strip.z < g.z:
					nearer.append_array(_strip_label_rects(view, strip.id, camera))
			_assert_clears(rect, nearer, "enemy bubble clears nearer strip labels (frame %d)" % frame)
			_assert_clears(rect, [ally_rect], "enemy bubble clears the ally bubble (frame %d)" % frame)
			for other: Rect2 in group_rects:
				assert_true(not GateView._screen_rects_overlap(rect, other),
						"enemy bubbles clear each other (frame %d)" % frame)
			group_rects.append(rect)
		assert_eq(group_rects.size(), 14, "all 14 group bubbles were checked")
	viewport.queue_free()


func test_engaged_enemy_bubble_clears_every_uncrossed_strip() -> void:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.clear()
	s.squad_x = 5000
	for i: int in 96:
		var offset: Vector2i = Formation.slot_offset(i, 96)
		var ally: BSoldier = BSoldier.new(s.new_id(), BattleRules.ALLY, 5000 + offset.x,
				-offset.y, BattleRules.ALLY_HP)
		ally.slot = i
		s.allies.append(ally)
	var group: EnemyGroup = EnemyGroup.new(s.new_id(), 2572, 600, 0, 3)
	group.engaged = true
	for i: int in 19:
		var offset: Vector2i = Formation.slot_offset(i, 19)
		var enemy: BSoldier = BSoldier.new(s.new_id(), BattleRules.ENEMY, 2572 + offset.x,
				600 + offset.y, BattleRules.ENEMY_HP, group.id)
		enemy.slot = i
		group.soldiers.append(enemy)
	s.groups.append(group)
	s.strips.append(GateStrip.make(s.new_id(), 7100, 3,
			[["mul", 3], ["mul", 3], ["div", 2]]))
	s.strips.append(GateStrip.make(s.new_id(), 19100, 4,
			[["sub", 10], ["mul", 3], ["mul", 3]]))
	var rig: Dictionary = _make_camera_view(world)
	var viewport: SubViewport = rig["viewport"]
	var view: GateView = rig["view"]
	var camera: Camera3D = rig["camera"]
	var ally_bubble: Label3D = view.find_child("AllyBubble", true, false) as Label3D
	var enemy_bubble: Label3D = view.find_child("GroupBubble_%d" % group.id, true, false) as Label3D
	assert_true(ally_bubble != null and enemy_bubble != null, "the battle camera creates both count bubbles")
	if ally_bubble == null or enemy_bubble == null:
		viewport.queue_free()
		return
	assert_eq(ally_bubble.text, "96", "the ally count matches the reproduced frame")
	assert_eq(enemy_bubble.text, "19", "the enemy count matches the reproduced frame")
	var ally_rect: Rect2 = GateView._bubble_screen_rect(ally_bubble,
			ally_bubble.global_position, camera)
	var enemy_rect: Rect2 = GateView._bubble_screen_rect(enemy_bubble,
			enemy_bubble.global_position, camera)
	var upcoming_rects: Array[Rect2] = []
	for strip: GateStrip in s.strips:
		if not strip.ally_crossed:
			upcoming_rects.append_array(_strip_label_rects(view, strip.id, camera))
	_assert_clears(enemy_rect, upcoming_rects,
			"engaged enemy bubble clears every strip the allies have not crossed")
	_assert_clears(enemy_rect, [ally_rect], "engaged enemy bubble clears the ally bubble")
	viewport.queue_free()


func test_gate_event_flashes_the_strip() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip_id: int = world.state.strips[0].id
	var node: Node = view.get_node_or_null("Strip_%d" % strip_id)
	var panel: MeshInstance3D = null
	if node != null:
		for child: Node in node.get_children():
			if child is MeshInstance3D:
				panel = child as MeshInstance3D
				break
	var event: Dictionary = {"type": "gate", "tick": 5, "strip": strip_id, "team": BattleRules.ALLY,
			"group": -1, "op": "add", "n": 12, "before": 5, "after": 17}
	view.refresh([event])
	var mat: StandardMaterial3D = null
	if panel != null:
		mat = panel.material_override as StandardMaterial3D
	assert_true(mat != null and mat.emission_enabled, "a gate event flashes the panels")
	for _i: int in GateView.FLASH_FRAMES + 2:
		view.refresh([])
	mat = null
	if panel != null:
		mat = panel.material_override as StandardMaterial3D
	assert_true(mat != null and not mat.emission_enabled, "the flash expires after a few frames")
	view.queue_free()


func test_strips_and_groups_leave_with_the_state() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip_id: int = world.state.strips[0].id
	var group_id: int = world.state.groups[0].id
	assert_true(view.get_node_or_null("Strip_%d" % strip_id) != null, "strip node exists before removal")
	world.state.strips.clear()
	world.state.groups.clear()
	view.refresh([])
	assert_true(view.get_node_or_null("Strip_%d" % strip_id) == null, "strip node is gone with the state")
	assert_true(view.find_child("GroupBubble_%d" % group_id, true, false) == null, "enemy bubble is gone with the group")
	view.queue_free()