extends GdTest
## GateView v2: small badges, readable gates, event-only crosser lookups,
## capped floating text and weapon pads. The view must never mutate state.


func _add_soldier(troops: Troops, id: int, x: int, z: int, hp: int, slot: int) -> void:
	var index: int = troops.add(id, x, z, hp)
	troops.slot[index] = slot


func _make_world() -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.truncate(0)
	s.squad_x = 5000
	for i: int in 5:
		_add_soldier(s.allies, s.new_id(), 4000 + i * 500, -i * 450,
				BattleRules.ALLY_HP, i)
	var group: EnemyGroup = EnemyGroup.new(s.new_id(), 3000, 26000, 100, 0)
	for i: int in 9:
		_add_soldier(group.soldiers, s.new_id(), 2500 + (i % 3) * 500,
				26000 + (i / 3) * 450, BattleRules.ENEMY_HP, i)
	s.groups.append(group)
	s.strips.append(GateStrip.make(s.new_id(), 12000, 0, [["add", 12], ["mul", 2]]))
	return world


func _make_view(world: BattleWorld) -> GateView:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: GateView = GateView.new()
	tree.root.add_child(view)
	view.bind(world)
	return view


func _active_floats(view: GateView) -> Array[Label3D]:
	var result: Array[Label3D] = []
	for child: Node in view.get_children():
		if child is Label3D and child.name.begins_with("GateFloat_"):
			result.append(child as Label3D)
	return result


func test_badges_match_state_and_have_no_dark_plates() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var before: String = world.state_hash()
	view.refresh([])
	var ally: Label3D = view.get_node_or_null("AllyBadge") as Label3D
	assert_true(ally != null, "ally badge exists")
	if ally != null:
		assert_eq(ally.text, str(world.state.allies.size()), "badge text equals army size")
		assert_eq(ally.modulate, GateView.ALLY_COLOR, "ally badge is team coloured")
		assert_true(ally.get_node_or_null("BadgeGlyph") != null, "ally badge has a stick glyph")
		assert_true(ally.position.z > 1.0, "ally badge is just behind the rear centre")
	var group: EnemyGroup = world.state.groups[0]
	var enemy: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(enemy != null, "near enemy badge exists")
	if enemy != null:
		assert_eq(enemy.text, str(group.soldiers.size()), "enemy badge equals group size")
		assert_eq(enemy.modulate, GateView.ENEMY_COLOR, "enemy badge is team coloured")
		assert_true(enemy.get_node_or_null("BadgeGlyph") != null, "enemy badge has a stick glyph")
		assert_true(absf(enemy.position.z + 26.9) < 0.0001, "enemy badge is above the rear row")
	assert_true(view.find_child("BubbleBacking", true, false) == null, "old dark bubble backing is gone")
	assert_true(view.find_child("BadgeBacking", true, false) == null, "no badge backing plate is created")
	assert_true(view.find_child("CountPlate", true, false) == null, "no count plate is created")
	assert_eq(world.state_hash(), before, "refresh does not mutate simulation state")
	view.free()


func test_enemy_badges_only_show_near_groups() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var far: EnemyGroup = EnemyGroup.new(s.new_id(), 7000, 40001, 100, 0)
	_add_soldier(far.soldiers, s.new_id(), 7000, 40001, BattleRules.ENEMY_HP, 0)
	s.groups.append(far)
	var view: GateView = _make_view(world)
	view.refresh([])
	assert_true(view.get_node_or_null("GroupBadge_%d" % far.id) == null,
			"group above z=40000 has no badge")
	far.z = 40000
	far.soldiers.z[0] = 40000
	view.refresh([])
	assert_true(view.get_node_or_null("GroupBadge_%d" % far.id) != null,
			"group at z=40000 gets a badge")
	view.free()


func test_panel_labels_use_readable_operator_glyphs() -> void:
	assert_eq(GateView.op_text("add", 12), "+12", "add label")
	assert_eq(GateView.op_text("sub", 8), "−8", "subtract uses a readable minus")
	assert_eq(GateView.op_text("mul", 2), "×2", "multiply label")
	assert_eq(GateView.op_text("div", 2), "÷2", "divide label")
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = world.state.strips[0]
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(node != null, "strip node exists")
	if node != null:
		var texts: Array[String] = []
		for child: Node in node.get_children():
			if child is Label3D:
				texts.append((child as Label3D).text)
		assert_true(texts.has("+12") and texts.has("×2"), "panel labels are readable: %s" % str(texts))
	view.free()

func test_gate_event_flashes_pops_and_aggregates_crosser_average_text() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = world.state.strips[0]
	var strip_node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	var panel: MeshInstance3D = null
	if strip_node != null:
		panel = strip_node.get_node_or_null("Panel0") as MeshInstance3D
	var event: Dictionary = {
		"type": "gate", "strip": strip.id, "team": BattleRules.ALLY, "group": -1,
		"panel": 0, "op": "add", "n": 12,
		"crossers": [world.state.allies.id[0], world.state.allies.id[1]],
		"before": 5, "after": 17, "added": 12, "removed": [],
	}
	view.refresh([event])
	if panel != null:
		var material: StandardMaterial3D = panel.material_override as StandardMaterial3D
		assert_true(material != null and material.emission_enabled, "gate event flashes the panel")
		assert_true(panel.scale.x > 1.0, "gate event pops the panel")
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 1, "one gate event spawns one floating label")
	if floats.size() == 1:
		var label: Label3D = floats[0]
		assert_eq(label.text, "+12", "floating text uses the gate operation")
		assert_eq(label.modulate, GateView.OP_COLORS["add"], "floating text uses the op colour")
		assert_true(absf(label.position.x + 0.75) < 0.0001, "floating text uses average crosser x")
		assert_true(absf(label.position.z - 0.225) < 0.0001, "floating text uses average crosser z")
		var old_y: float = label.position.y
		view.refresh([])
		assert_true(label.position.y > old_y, "floating text rises on later refreshes")
	var group: EnemyGroup = world.state.groups[0]
	var enemy_event: Dictionary = {
		"type": "gate", "strip": strip.id, "team": BattleRules.ENEMY, "group": group.id,
		"panel": 0, "op": "sub", "n": 8,
		"crossers": [group.soldiers.id[0], group.soldiers.id[1]],
		"before": 9, "after": 1, "added": 0, "removed": [group.soldiers.id[0]],
	}
	view.refresh([enemy_event])
	var enemy_float: Label3D = view.get_node_or_null("GateFloat_1") as Label3D
	assert_true(enemy_float != null, "enemy gate gets its own floating label")
	if enemy_float != null:
		assert_eq(enemy_float.text, "−1", "enemy floating text shows the net change")
		assert_eq(enemy_float.modulate, GateView.ENEMY_COLOR, "enemy floating text is red")
		assert_true(enemy_float.font_size < GateView.GATE_FLOAT_FONT_SIZE,
				"enemy floating text is smaller")
	for _i: int in GateView.GATE_FLOAT_LIFE_FRAMES:
		view.refresh([])
	assert_eq(_active_floats(view).size(), 0, "floating labels expire and leave the tree")
	view.free()


func test_gate_events_aggregate_net_per_panel_and_expire() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var strip_id: int = world.state.strips[0].id
	var event: Dictionary = {
		"type": "gate", "strip": strip_id, "team": BattleRules.ALLY, "group": -1,
		"panel": 0, "op": "add", "n": 2, "crossers": [],
		"added": 2, "removed": [world.state.allies.id[0]],
	}
	var aggregate: Label3D = null
	for i: int in 20:
		view.refresh([event])
		var floats: Array[Label3D] = _active_floats(view)
		assert_eq(floats.size(), 1, "20 events for one panel keep one label (event %d)" % i)
		if floats.size() == 1:
			if aggregate == null:
				aggregate = floats[0]
			else:
				assert_true(floats[0] == aggregate, "the same pooled label is reused")
	if aggregate == null:
		assert_true(false, "aggregate label exists")
	else:
		assert_eq(aggregate.text, "+20", "label text is the sum of added minus removed")
	var second_panel: Dictionary = event.duplicate()
	second_panel["panel"] = 1
	second_panel["op"] = "mul"
	second_panel["n"] = 2
	second_panel["added"] = 0
	second_panel["removed"] = []
	view.refresh([second_panel])
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 2, "two panels have two independent labels")
	var texts: Array[String] = []
	for label: Label3D in floats:
		texts.append(label.text)
	assert_true(texts.has("+20") and texts.has("×2"),
			"zero net change falls back to the panel operation: %s" % str(texts))
	for _i: int in GateView.GATE_FLOAT_LIFE_FRAMES:
		view.refresh([])
	assert_eq(_active_floats(view).size(), 0, "labels are released after fading")
	view.free()


func test_enemy_gate_aggregates_only_near_groups() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var far: EnemyGroup = EnemyGroup.new(s.new_id(), 7000, 40001, 100, 0)
	_add_soldier(far.soldiers, s.new_id(), 7000, 40001, BattleRules.ENEMY_HP, 0)
	s.groups.append(far)
	var view: GateView = _make_view(world)
	var event: Dictionary = {
		"type": "gate", "strip": s.strips[0].id, "team": BattleRules.ENEMY,
		"group": far.id, "panel": 0, "op": "add", "n": 1,
		"crossers": [], "added": 1, "removed": [],
	}
	view.refresh([event])
	assert_eq(_active_floats(view).size(), 0, "far enemy groups do not emit gate aggregates")
	far.z = 40000
	view.refresh([event])
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 1, "an enemy group at z=40000 emits one aggregate")
	if floats.size() == 1:
		assert_eq(floats[0].modulate, GateView.ENEMY_COLOR, "enemy aggregate is red")
		assert_true(floats[0].font_size < GateView.GATE_FLOAT_FONT_SIZE,
				"enemy aggregate is smaller")
	view.free()


func test_float_pool_is_capped() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var strip_id: int = world.state.strips[0].id
	var events: Array[Dictionary] = []
	for i: int in GateView.GATE_FLOAT_POOL_SIZE + 6:
		events.append({"type": "gate", "strip": strip_id + i, "team": BattleRules.ALLY,
				"group": -1, "panel": 0, "op": "add", "n": 1, "crossers": [],
				"added": 1, "removed": []})
	view.refresh(events)
	assert_eq(_active_floats(view).size(), GateView.GATE_FLOAT_POOL_SIZE,
			"floating label pool never exceeds its cap")
	view.free()


func test_pickups_move_show_weapon_and_leave_with_state() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var pickup: Pickup = Pickup.new(world.state.new_id(), 12000, 5000, BattleRules.RAPID)
	world.state.pickups.append(pickup)
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Pickup_%d" % pickup.id) as Node3D
	assert_true(node != null, "pickup appears with state")
	if node != null:
		assert_eq(node.position.z, -12.0, "pickup starts at -z/1000")
		var pad: MeshInstance3D = node.get_node_or_null("Pad") as MeshInstance3D
		assert_true(pad != null, "pickup has a road pad")
		if pad != null:
			var material: StandardMaterial3D = pad.material_override as StandardMaterial3D
			assert_true(material != null and material.emission_enabled, "pickup pad glows")
		var icon: Label3D = node.get_node_or_null("WeaponIcon") as Label3D
		var weapon_name: Label3D = node.get_node_or_null("WeaponName") as Label3D
		assert_true(icon != null and icon.text == GateView.WEAPON_ICONS[BattleRules.RAPID],
				"pickup shows the weapon icon")
		assert_true(weapon_name != null and weapon_name.text == "rapid",
				"pickup shows the weapon name")
		pickup.z = 11000
		view.refresh([])
		assert_eq(node.position.z, -11.0, "pickup moves with state z")
	world.state.pickups.clear()
	view.refresh([])
	assert_true(view.get_node_or_null("Pickup_%d" % pickup.id) == null,
			"pickup node is removed when state removes it")
	view.free()
