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
				"ally count is large with a thick team outline")
		assert_true(ally_bubble.font_size * ally_bubble.pixel_size >= 2.0,
				"ally count is readable at the back of the track")
	var group: EnemyGroup = world.state.groups[0]
	var enemy_bubble: Label3D = view.find_child("GroupBubble_%d" % group.id, true, false) as Label3D
	assert_true(enemy_bubble != null, "enemy bubble exists")
	if enemy_bubble != null:
		assert_eq(enemy_bubble.text, "9", "enemy bubble shows the exact group count")
		assert_eq(enemy_bubble.position.z, -26.0, "bubble sits above the group depth")
		assert_true(enemy_bubble.font_size >= 140 and enemy_bubble.outline_size >= 12,
				"enemy count is large with a thick team outline")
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