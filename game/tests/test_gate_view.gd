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


func _assert_badge_layout(badge: Label3D, pixel_size: float) -> void:
	assert_true(absf(badge.pixel_size - pixel_size) < 0.0000001,
			"badge uses its team's pixel size")
	var backing: Sprite3D = badge.get_node_or_null("BadgeBacking") as Sprite3D
	var glyph: Sprite3D = badge.get_node_or_null("BadgeGlyph") as Sprite3D
	assert_true(backing != null and glyph != null, "badge has backing and procedural glyph")
	if backing == null or glyph == null:
		return
	assert_true(backing != null and backing.texture != null, "badge backing has a texture")
	assert_true(glyph.texture != null, "badge glyph has a procedural texture")
	assert_true(glyph.fixed_size and glyph.no_depth_test,
			"badge glyph is a fixed-size overlay")
	assert_eq(glyph.billboard, BaseMaterial3D.BILLBOARD_ENABLED,
			"badge glyph faces the camera")
	assert_eq(glyph.modulate, badge.modulate, "badge glyph uses the team colour")
	assert_true(glyph.render_priority > badge.render_priority,
			"badge glyph draws above the count and backing")
	assert_true(absf(backing.pixel_size - pixel_size) < 0.0000001,
			"backing shares the badge pixel size")
	var unit: float = float(badge.font_size) * pixel_size
	assert_true(absf(glyph.pixel_size * float(GateView.BADGE_GLYPH_TEXTURE_SIZE) - unit) < 0.0001,
			"glyph height matches the count font")
	var count_width: float = float(badge.text.length()) * unit * 0.56
	var glyph_width: float = unit * 0.62
	var gap: float = unit * 0.12
	var padding: float = unit * 0.18
	var width: float = count_width + glyph_width + gap + 2.0 * padding
	var height: float = unit * 1.35 + float(badge.outline_size) * pixel_size
	var texture_extent: float = float(GateView.BADGE_BACKING_TEXTURE_SIZE) * pixel_size
	assert_true(absf(backing.scale.x - width / texture_extent) < 0.0001,
			"backing width keeps stick figure and count inside the plate")
	assert_true(absf(backing.scale.y - height / texture_extent) < 0.0001,
			"backing height keeps stick figure and count inside the plate")
	var count_center: float = (glyph_width + gap) * 0.5
	var glyph_center: float = -(count_width + gap) * 0.5
	assert_true(absf(badge.offset.x - count_center / pixel_size) < 0.0001,
			"count is centred to the right of the glyph")
	assert_true(absf(float(badge.get_meta("glyph_reference_x")) - glyph_center) < 0.0001,
			"glyph reference keeps the combined content centred")


func test_badges_match_state_and_have_dark_backings() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var before: String = world.state_hash()
	view.refresh([])
	var ally: Label3D = view.get_node_or_null("AllyBadge") as Label3D
	assert_true(ally != null, "ally badge exists")
	if ally != null:
		assert_eq(ally.text, str(world.state.allies.size()), "badge text equals army size")
		assert_eq(ally.modulate, GateView.ALLY_COLOR, "ally badge is team coloured")
		assert_true(ally.no_depth_test, "ally badge draws over strip panels")
		assert_true(ally.outline_size > 0 and ally.outline_modulate == GateView.BADGE_OUTLINE_COLOR,
				"ally badge has a dark outline for contrast over blue soldiers")
		assert_true(ally.fixed_size, "ally badge keeps a constant screen size")
		_assert_badge_layout(ally, GateView.BADGE_PIXEL_SIZE)
		var ally_backing: Sprite3D = ally.get_node_or_null("BadgeBacking") as Sprite3D
		assert_true(ally_backing != null and ally_backing.visible, "ally badge has a visible backing")
		if ally_backing != null:
			assert_true(ally_backing.no_depth_test, "ally backing draws over strip panels")
			assert_true(ally_backing.fixed_size, "ally backing keeps its screen size")
			assert_true(ally_backing.modulate.a > 0.0 and ally_backing.modulate.a <= 0.7,
					"ally backing is dark and translucent")
			assert_true(ally_backing.render_priority < ally.render_priority,
					"ally backing is drawn behind its label")
		var ally_glyph: Sprite3D = ally.get_node_or_null("BadgeGlyph") as Sprite3D
		assert_true(ally_glyph != null, "ally badge has a procedural stick glyph")
		if ally_glyph != null:
			assert_true(ally_glyph.texture != null and ally_glyph.no_depth_test,
					"ally glyph draws over strip panels")
			assert_true(ally_glyph.fixed_size and ally_glyph.render_priority == 51,
					"ally glyph is a crisp fixed-size overlay")
		assert_true(ally.position.z > 1.0, "ally badge is just behind the rear centre")
	var group: EnemyGroup = world.state.groups[0]
	var enemy: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(enemy != null, "near enemy badge exists")
	if enemy != null:
		assert_eq(enemy.text, str(group.soldiers.size()), "enemy badge equals group size")
		assert_eq(enemy.modulate, GateView.ENEMY_COLOR, "enemy badge is team coloured")
		assert_true(enemy.no_depth_test, "enemy badge draws over strip panels")
		assert_true(enemy.fixed_size, "enemy badge has a constant screen size")
		assert_true(enemy.pixel_size < ally.pixel_size, "enemy badge is more compact than ally badge")
		_assert_badge_layout(enemy, GateView.ENEMY_BADGE_PIXEL_SIZE)
		var enemy_backing: Sprite3D = enemy.get_node_or_null("BadgeBacking") as Sprite3D
		assert_true(enemy_backing != null and enemy_backing.visible, "enemy badge has a visible backing")
		if enemy_backing != null:
			assert_true(enemy_backing.no_depth_test, "enemy backing draws over strip panels")
			assert_true(enemy_backing.fixed_size, "enemy backing has a constant screen size")
		var enemy_glyph: Sprite3D = enemy.get_node_or_null("BadgeGlyph") as Sprite3D
		assert_true(enemy_glyph != null, "enemy badge has a procedural stick glyph")
		if enemy_glyph != null:
			assert_true(enemy_glyph.texture != null and enemy_glyph.no_depth_test,
					"enemy glyph draws over strip panels")
		assert_true(absf(enemy.position.z + 26.0) < 0.0001, "enemy badge is above the front row")
	assert_true(view.find_child("BubbleBacking", true, false) == null, "old dark bubble backing is gone")
	assert_true(view.find_child("CountPlate", true, false) == null, "no old count plate is created")
	assert_eq(world.state_hash(), before, "refresh does not mutate simulation state")
	view.free()


func test_badge_glyph_follows_camera_depth() -> void:
	var world: BattleWorld = _make_world()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.position = Vector3(0.0, 12.5, 22.0)
	camera.rotation_degrees = Vector3(-15.0, 0.0, 0.0)
	camera.current = true
	var view: GateView = _make_view(world)
	view.refresh([])
	var group: EnemyGroup = world.state.groups[0]
	var badge: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(badge != null, "camera fixture has an enemy badge")
	if badge != null:
		var glyph: Sprite3D = badge.get_node_or_null("BadgeGlyph") as Sprite3D
		assert_true(glyph != null, "camera fixture has a badge glyph")
		if glyph != null:
			var reference_x: float = float(badge.get_meta("glyph_reference_x"))
			var depth: float = (badge.global_position - camera.global_position).dot(
					-camera.global_transform.basis.z)
			assert_true(absf(glyph.position.x - reference_x * depth) < 0.0001,
					"glyph offset follows camera depth")
			camera.position.z += 5.0
			view.refresh([])
			depth = (badge.global_position - camera.global_position).dot(
					-camera.global_transform.basis.z)
			assert_true(absf(glyph.position.x - reference_x * depth) < 0.0001,
					"glyph stays centred after camera moves")
	view.free()
	camera.free()


func test_enemy_badge_height_clears_far_gate_and_boss_crown() -> void:
	var group: EnemyGroup = EnemyGroup.new(1, 5000, 18000, 100, 0)
	var near_y: float = GateView._enemy_badge_position(group).y
	group.z = 26000
	var far_y: float = GateView._enemy_badge_position(group).y
	assert_true(far_y > near_y, "far badge eases above the gate-label screen band")
	group.z = 24000
	group.kind = BattleRules.BOSS
	var boss_y: float = GateView._enemy_badge_position(group).y
	assert_true(boss_y > far_y, "boss badge has additional crown clearance")
	group.z = BattleRules.CONTACT_Z
	var engaged_boss_y: float = GateView._enemy_badge_position(group).y
	assert_true(engaged_boss_y > GateView.ENEMY_BADGE_Y + 1.0,
			"engaged boss badge stays above its crown")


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
	var far_badge: Label3D = view.get_node_or_null("GroupBadge_%d" % far.id) as Label3D
	assert_true(far_badge != null, "group at z=40000 gets a badge")
	if far_badge != null:
		assert_eq(far_badge.text, "1", "one-soldier group keeps its count badge")
		assert_true(far_badge.no_depth_test, "one-soldier enemy badge draws over strip panels")
		assert_true(far_badge.fixed_size, "one-soldier enemy badge has a constant screen size")
		var far_backing: Sprite3D = far_badge.get_node_or_null("BadgeBacking") as Sprite3D
		assert_true(far_backing != null and far_backing.visible and far_backing.no_depth_test,
				"one-soldier enemy badge has a visible overlay backing")
		var far_glyph: Sprite3D = far_badge.get_node_or_null("BadgeGlyph") as Sprite3D
		assert_true(far_glyph != null and far_glyph.texture != null and far_glyph.no_depth_test,
				"one-soldier enemy glyph also draws over strip panels")
	view.free()


func test_one_soldier_enemy_badge_at_38000_is_fixed_size() -> void:
	var world: BattleWorld = _make_world()
	var group: EnemyGroup = world.state.groups[0]
	group.soldiers.truncate(1)
	group.z = 38000
	group.soldiers.z[0] = 38000
	var view: GateView = _make_view(world)
	view.refresh([])
	var badge: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(badge != null, "one-soldier group at z=38000 has a badge")
	if badge != null:
		assert_eq(badge.text, "1", "badge shows the one-soldier count")
		assert_true(badge.fixed_size, "distant enemy badge is fixed to screen size")
		assert_true(badge.no_depth_test, "distant enemy badge draws over strip panels")
		assert_true(absf(badge.position.z + 38.0) < 0.0001, "badge is anchored at the group front")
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

func test_gate_event_flashes_pops_and_anchors_panel_feedback() -> void:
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
		var material: ShaderMaterial = panel.material_override as ShaderMaterial
		assert_true(material != null and float(material.get_shader_parameter("hit_pulse")) > 0.0,
				"gate event flashes the panel shader")
		assert_true(panel.scale.x > 1.0, "gate event pops the panel")
	var sparkles: MultiMeshInstance3D = view.get_node_or_null("GateSparkles") as MultiMeshInstance3D
	assert_true(sparkles != null and sparkles.multimesh.instance_count == GateView.MAX_GATE_BURSTS,
			"gate crossing has a capped pooled sparkle MultiMesh")
	if sparkles != null:
		assert_true(sparkles.multimesh.visible_instance_count >= 8,
				"ally gate crossing emits a sparkle burst")
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 1, "one gate event spawns one floating label")
	if floats.size() == 1:
		var label: Label3D = floats[0]
		assert_eq(label.text, "+12", "floating text uses the gate operation")
		assert_eq(label.modulate, GateView.OP_COLORS["add"], "floating text uses the op colour")
		assert_true(absf(label.position.x - GateView._panel_center_x(strip.panels[0])) < 0.0001,
				"floating text uses the panel centre")
		assert_true(absf(label.position.y - (GateView.PANEL_HEIGHT + GateView.GATE_FLOAT_TOP_OFFSET)) < 0.0001,
				"floating text sits just above the panel top edge")
		assert_true(absf(label.position.z - (-float(strip.z) / 1000.0 + GateView.PANEL_DEPTH * 0.5)) < 0.0001,
				"floating text stays on the strip")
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
	var enemy_floats: Array[Label3D] = _active_floats(view)
	assert_eq(enemy_floats.size(), 1, "one panel has one feedback label even for both teams")
	var enemy_float: Label3D = enemy_floats[0] if enemy_floats.size() == 1 else null
	assert_true(enemy_float != null, "enemy gate gets its small floating label")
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
	var s: BattleState = world.state
	s.strips[0] = GateStrip.make(s.strips[0].id, s.strips[0].z, 0,
			[["add", 1], ["mul", 2], ["sub", 1]])
	var view: GateView = _make_view(world)
	var strip_id: int = s.strips[0].id
	var events: Array[Dictionary] = []
	for panel: int in 3:
		events.append({"type": "gate", "strip": strip_id, "team": BattleRules.ALLY,
				"group": -1, "panel": panel, "op": "add", "n": 1, "crossers": [],
				"added": 1, "removed": []})
	view.refresh(events)
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 3, "three panels produce at most three feedback labels")
	var panels_seen: Dictionary = {}
	for label: Label3D in floats:
		assert_eq(int(label.get_meta("gate_strip", -1)), strip_id, "only the latest strip is labelled")
		panels_seen[int(label.get_meta("gate_panel", -1))] = true
	assert_eq(panels_seen.size(), 3, "each panel has one label")
	var newer: GateStrip = GateStrip.make(s.new_id(), 20000, 0,
			[["add", 2], ["mul", 2], ["div", 2]])
	s.strips.append(newer)
	view.refresh([{"type": "gate", "strip": newer.id, "team": BattleRules.ALLY,
			"group": -1, "panel": 0, "op": "add", "n": 2, "crossers": [],
			"added": 2, "removed": []}])
	floats = _active_floats(view)
	assert_eq(floats.size(), 1, "crossing a newer strip immediately removes older labels")
	if floats.size() == 1:
		assert_eq(int(floats[0].get_meta("gate_strip", -1)), newer.id, "only newer strip remains")
	for _i: int in GateView.GATE_FLOAT_LIFE_FRAMES:
		view.refresh([])
	assert_eq(_active_floats(view).size(), 0, "labels expire within about 0.8 seconds")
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
		var icon: Sprite3D = node.get_node_or_null("WeaponIcon") as Sprite3D
		var weapon_name: Label3D = node.get_node_or_null("WeaponName") as Label3D
		assert_true(icon != null and icon.texture != null, "pickup shows a procedural weapon icon")
		assert_true(weapon_name != null and weapon_name.text == "rapid",
				"pickup shows the weapon name")
		assert_true(icon != null and not icon.fixed_size and not icon.no_depth_test,
				"pickup icon scales with distance and is depth tested")
		assert_true(icon != null and icon.modulate == Color.WHITE,
				"pickup icon preserves its baked colour and outline")
		assert_true(weapon_name != null and not weapon_name.fixed_size and not weapon_name.no_depth_test,
				"pickup name scales with distance and is depth tested")
		pickup.z = 11000
		view.refresh([])
		assert_eq(node.position.z, -11.0, "pickup moves with state z")
	world.state.pickups.clear()
	view.refresh([])
	assert_true(view.get_node_or_null("Pickup_%d" % pickup.id) == null,
			"pickup node is removed when state removes it")
	view.free()


func test_procedural_icons_are_cached_and_colored() -> void:
	var stick: ImageTexture = GateView._stick_icon_texture()
	assert_true(stick != null, "stick icon texture exists")
	if stick != null:
		assert_eq(stick.get_width(), GateView.BADGE_GLYPH_TEXTURE_SIZE,
				"stick icon is 32 pixels wide")
		assert_eq(stick.get_height(), GateView.BADGE_GLYPH_TEXTURE_SIZE,
				"stick icon is 32 pixels tall")
		assert_true(GateView._stick_icon_texture() == stick, "stick icon texture is cached")
	for weapon: int in BattleRules.WEAPON_NAMES.size():
		var texture: ImageTexture = GateView._weapon_icon_texture(weapon)
		assert_true(texture != null, "weapon icon texture exists")
		if texture == null:
			continue
		assert_eq(texture.get_width(), GateView.WEAPON_ICON_TEXTURE_SIZE,
				"weapon icon is 48 pixels wide")
		assert_eq(texture.get_height(), GateView.WEAPON_ICON_TEXTURE_SIZE,
				"weapon icon is 48 pixels tall")
		assert_true(GateView._weapon_icon_texture(weapon) == texture,
				"weapon icon texture is cached")
		var image: Image = texture.get_image()
		var colored: bool = false
		var outlined: bool = false
		for y: int in GateView.WEAPON_ICON_TEXTURE_SIZE:
			for x: int in GateView.WEAPON_ICON_TEXTURE_SIZE:
				var pixel: Color = image.get_pixel(x, y)
				if pixel.a > 0.0 and pixel.is_equal_approx(GateView._weapon_color(weapon)):
					colored = true
				if pixel.a > 0.0 and pixel.is_equal_approx(GateView.BADGE_OUTLINE_COLOR):
					outlined = true
		assert_true(colored, "weapon icon bakes its team-independent weapon colour")
		assert_true(outlined, "weapon icon has a dark outline baked into the texture")


func test_split_gate_results_are_per_panel_green_red() -> void:
	var world: BattleWorld = _make_world()
	var strip: GateStrip = GateStrip.make(world.state.new_id(), 12000, 0,
			[["mul", 2], ["add", 4], ["div", 3]])
	world.state.strips[0] = strip
	var view: GateView = _make_view(world)
	var events: Array[Dictionary] = [
		{"type": "gate", "strip": strip.id, "team": BattleRules.ALLY, "group": -1,
			"panel": 0, "op": "mul", "n": 2, "crossers": [world.state.allies.id[0]],
			"added": 2, "removed": [], "before": 5, "after": 7},
		{"type": "gate", "strip": strip.id, "team": BattleRules.ALLY, "group": -1,
			"panel": 1, "op": "add", "n": 4, "crossers": [world.state.allies.id[1]],
			"added": 4, "removed": [], "before": 7, "after": 11},
		{"type": "gate", "strip": strip.id, "team": BattleRules.ALLY, "group": -1,
			"panel": 2, "op": "div", "n": 3, "crossers": [world.state.allies.id[2]],
			"added": 0, "removed": [world.state.allies.id[0], world.state.allies.id[1]],
			"before": 11, "after": 9},
	]
	view.refresh(events)
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 3, "each crossed panel gets its own floating result")
	var by_panel: Dictionary = {}
	for label: Label3D in floats:
		by_panel[int(label.get_meta("gate_panel", -1))] = label
	var expected_text: Array[String] = ["+2", "+4", "−2"]
	var expected_ops: Array[String] = ["mul", "add", "div"]
	for panel: int in 3:
		var label: Label3D = by_panel.get(panel) as Label3D
		assert_true(label != null, "panel %d has a result" % panel)
		if label == null:
			continue
		assert_eq(label.text, expected_text[panel], "panel %d shows its actual delta" % panel)
		assert_eq(label.modulate, GateView.GATE_RESULT_COLORS[expected_ops[panel]],
				"panel %d uses the gain/loss colour" % panel)
		assert_true(absf(label.position.x - GateView._panel_center_x(strip.panels[panel])) < 0.0001,
				"panel %d result is centred over that panel" % panel)
	view.free()


func test_laser_and_rocket_icon_masks_are_distinct() -> void:
	var laser: PackedByteArray = GateView._weapon_icon_mask(BattleRules.LASER)
	var rocket: PackedByteArray = GateView._weapon_icon_mask(BattleRules.ROCKET)
	var laser_pixels: int = 0
	var rocket_pixels: int = 0
	for i: int in laser.size():
		if laser[i] != 0:
			laser_pixels += 1
		if rocket[i] != 0:
			rocket_pixels += 1
	assert_true(laser_pixels > 0 and rocket_pixels > 0, "both new weapon icons have visible pixels")
	assert_true(laser != rocket, "laser and rocket use distinct procedural silhouettes")
	assert_true(GateView._weapon_icon_texture(BattleRules.LASER)
			!= GateView._weapon_icon_texture(BattleRules.ROCKET), "new icons have separate cache entries")


func test_all_gate_view_glyphs_exist_in_embedded_font() -> void:
	var font: FontFile = ThemeDB.fallback_font.duplicate() as FontFile
	assert_true(font != null, "fallback font can be duplicated as a FontFile")
	if font == null:
		return
	font.allow_system_fallback = false
	for op: String in BattleRules.OPS:
		var text: String = GateView.op_text(op, 12)
		for i: int in text.length():
			var cp: int = text.unicode_at(i)
			assert_true(font.has_char(cp), "embedded font contains operator character U+%04X" % cp)
	for kind: String in ["star", "cross"]:
		var glyph_texture: ImageTexture = GateView._gate_glyph_texture(kind)
		assert_true(glyph_texture != null and glyph_texture.get_width() == 64,
				"procedural %s glyph exists without relying on missing font glyphs" % kind)
	for weapon_name: String in BattleRules.WEAPON_NAMES:
		for i: int in weapon_name.length():
			var cp: int = weapon_name.unicode_at(i)
			assert_true(font.has_char(cp), "embedded font contains weapon character U+%04X" % cp)


func test_ally_badge_stays_on_screen_with_600_allies() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	s.allies.truncate(0)
	var cols: int = 18
	for i: int in 600:
		var row: int = i / cols
		var col: int = i % cols
		var x: int = 5000 + (2 * col - (cols - 1)) * BattleRules.HALF_SPACING
		_add_soldier(s.allies, s.new_id(), x, -row * BattleRules.SPACING,
				BattleRules.ALLY_HP, i)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var old_size: Vector2i = tree.root.size
	tree.root.size = Vector2i(540, 960)
	var camera: Camera3D = Camera3D.new()
	tree.root.add_child(camera)
	camera.fov = 55.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.position = Vector3(0.0, 12.5, 22.0)
	camera.rotation_degrees = Vector3(-15.0, 0.0, 0.0)
	camera.current = true
	var view: GateView = _make_view(world)
	view.refresh([])
	var badge: Label3D = view.get_node_or_null("AllyBadge") as Label3D
	assert_true(badge != null, "600-allies badge exists")
	if badge != null:
		var viewport_size: Vector2 = tree.root.get_visible_rect().size
		var raw_screen: Vector2 = camera.unproject_position(GateView._ally_badge_position(s.allies))
		assert_true(raw_screen.y > viewport_size.y * GateView.BADGE_MAX_SCREEN_Y,
				"600-allies fixture exercises the lower-screen clamp")
		var screen: Vector2 = camera.unproject_position(badge.position)
		assert_true(screen.x >= 0.0 and screen.x <= viewport_size.x, "badge stays horizontally on screen")
		assert_true(screen.y >= 0.0 and screen.y <= viewport_size.y * GateView.BADGE_MAX_SCREEN_Y + 0.5,
				"badge is clamped to the lower 90 percent of the view")
		assert_true(badge.no_depth_test, "badge draws over strip panels")
		assert_true(badge.render_priority >= 50, "badge has a high render priority")
	for i: int in range(600, 1000):
		var row: int = i / cols
		var col: int = i % cols
		var x: int = 5000 + (2 * col - (cols - 1)) * BattleRules.HALF_SPACING
		_add_soldier(s.allies, s.new_id(), x, -row * BattleRules.SPACING,
				BattleRules.ALLY_HP, i)
	view.refresh([])
	if badge != null:
		var rear_anchor: Vector3 = GateView._ally_badge_position(s.allies)
		assert_true(camera.is_position_behind(rear_anchor), "1000-allies fixture puts the rear anchor behind the camera")
		var clamped_screen: Vector2 = camera.unproject_position(badge.position)
		var clamped_viewport: Vector2 = tree.root.get_visible_rect().size
		assert_true(clamped_screen.x >= 0.0 and clamped_screen.x <= clamped_viewport.x,
				"badge remains horizontally visible with 1000 allies")
		assert_true(clamped_screen.y >= 0.0 and clamped_screen.y <= clamped_viewport.y * GateView.BADGE_MAX_SCREEN_Y + 0.5,
				"badge remains vertically visible with 1000 allies")
	view.free()
	camera.free()
	tree.root.size = old_size


func test_passed_strip_shrinks_and_fades_to_a_ground_line() -> void:
	var world: BattleWorld = _make_world()
	var strip: GateStrip = world.state.strips[0]
	strip.z = -3000
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(node != null, "passed strip remains until despawn")
	if node != null:
		var panel: MeshInstance3D = node.get_node_or_null("Panel0") as MeshInstance3D
		assert_true(panel != null, "passed strip has a panel line")
		if panel != null:
			var mesh: BoxMesh = panel.mesh as BoxMesh
			assert_true(absf(mesh.size.y - GateView.PASSED_PANEL_HEIGHT) < 0.0001,
					"passed panel is reduced to a thin line")
			var material: ShaderMaterial = panel.material_override as ShaderMaterial
			assert_true(material != null, "passed panel uses the holographic shader")
			if material != null:
				assert_true(absf(float(material.get_shader_parameter("alpha")) - GateView.PASSED_PANEL_ALPHA) < 0.0001,
						"passed panel fades to alpha 0.12")
			var frame: MeshInstance3D = panel.get_node_or_null("TopFrame") as MeshInstance3D
			assert_true(frame != null and frame.mesh.size.y <= 0.05, "passed strip leaves a ground line")
		var label: Label3D = node.get_node_or_null("GateLabel0") as Label3D
		assert_true(label != null and label.modulate.a <= GateView.PASSED_PANEL_ALPHA + 0.0001,
				"passed panel label fades with the strip")
	view.free()


func test_pickup_pad_uses_full_lane_width_and_world_sized_labels() -> void:
	var world: BattleWorld = _make_world()
	var pickup: Pickup = Pickup.new(world.state.new_id(), 12000, 5000, BattleRules.RAPID)
	pickup.x0 = 1000
	pickup.x1 = 7000
	world.state.pickups.append(pickup)
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Pickup_%d" % pickup.id) as Node3D
	assert_true(node != null, "pickup exists")
	if node != null:
		var pad: MeshInstance3D = node.get_node_or_null("Pad") as MeshInstance3D
		assert_true(pad != null, "pickup has a pad")
		if pad != null:
			var mesh: BoxMesh = pad.mesh as BoxMesh
			assert_true(absf(mesh.size.x - 6.0) < 0.0001, "pad spans the full x0..x1 lane width")
			assert_true(absf(mesh.size.z - 2.5) < 0.0001, "pad is about 2.5 metres deep")
			var material: StandardMaterial3D = pad.material_override as StandardMaterial3D
			assert_true(material != null and not material.no_depth_test and material.render_priority == 0,
					"pad is depth tested and does not override closer panels")
			assert_true(material != null and material.emission_enabled and material.emission_energy_multiplier > 0.0,
					"pad retains a subtle ground glow")
		var icon: Sprite3D = node.get_node_or_null("WeaponIcon") as Sprite3D
		var weapon_name: Label3D = node.get_node_or_null("WeaponName") as Label3D
		assert_true(icon != null and icon.texture != null, "weapon icon has a procedural texture")
		assert_true(weapon_name != null and weapon_name.font_size >= GateView.PICKUP_NAME_FONT_SIZE,
				"weapon name is large")
		assert_true(icon != null and not icon.no_depth_test and not icon.fixed_size and icon.render_priority == 5,
				"pickup icon is world-sized, depth tested, and below gate labels")
		assert_true(icon != null and absf(icon.pixel_size - GateView.PICKUP_ICON_PIXEL_SIZE) < 0.0001,
				"pickup icon uses its world-size pixel scale")
		assert_true(weapon_name != null and not weapon_name.no_depth_test and not weapon_name.fixed_size
				and weapon_name.render_priority == 5, "pickup name is world-sized, depth tested, and below gate labels")
		assert_true(icon != null and absf(icon.position.y - (GateView.PICKUP_LABEL_Y + GateView.PICKUP_ICON_Y_OFFSET)) < 0.0001,
				"pickup icon sits cleanly above its name")
		assert_true(weapon_name != null and absf(weapon_name.position.y - GateView.PICKUP_LABEL_Y) < 0.0001,
				"weapon name sits cleanly above the beacon")
		var beacon: MeshInstance3D = node.get_node_or_null("Beacon") as MeshInstance3D
		assert_true(beacon != null and beacon.mesh is BoxMesh, "pickup has a floating 3D beacon")
		if beacon != null:
			var beacon_material: StandardMaterial3D = beacon.material_override as StandardMaterial3D
			assert_true(beacon_material != null and not beacon_material.no_depth_test,
					"beacon is depth tested")
			var first_y: float = beacon.position.y
			assert_true(absf(first_y - GateView.PICKUP_BEACON_Y) < 0.0001,
					"beacon starts at its reproducible tick-zero height")
			world.state.tick += 15
			view.refresh([])
			assert_true(absf(beacon.position.y - first_y) > 0.0001,
					"beacon bob is driven by simulation ticks")
	view.free()


func test_enemy_feedback_only_uses_latest_strip() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var low_id_strip: GateStrip = s.strips[0]
	var high_id_strip: GateStrip = GateStrip.make(s.new_id(), 20000, 0,
			[["add", 2], ["mul", 2]])
	s.strips.append(high_id_strip)
	var view: GateView = _make_view(world)
	var group: EnemyGroup = s.groups[0]
	var high_event: Dictionary = {
		"type": "gate", "strip": high_id_strip.id, "team": BattleRules.ENEMY,
		"group": group.id, "panel": 0, "op": "add", "n": 2,
		"crossers": [], "added": 2, "removed": [],
	}
	var low_event: Dictionary = high_event.duplicate()
	low_event["strip"] = low_id_strip.id
	view.refresh([high_event])
	assert_eq(_active_floats(view).size(), 1, "first near enemy strip gets feedback")
	view.refresh([low_event])
	var floats: Array[Label3D] = _active_floats(view)
	assert_eq(floats.size(), 1, "a newer enemy strip replaces the older label")
	if floats.size() == 1:
		assert_eq(int(floats[0].get_meta("gate_strip", -1)), low_id_strip.id,
				"lower strip id is newer for enemies")
		assert_eq(int(floats[0].get_meta("gate_team", -1)), BattleRules.ENEMY,
				"enemy feedback remains enemy coloured")
		assert_true(floats[0].font_size < GateView.GATE_FLOAT_FONT_SIZE,
				"enemy feedback is small")
	view.refresh([high_event])
	floats = _active_floats(view)
	assert_eq(floats.size(), 1, "an older enemy strip cannot take feedback back")
	if floats.size() == 1:
		assert_eq(int(floats[0].get_meta("gate_strip", -1)), low_id_strip.id,
				"older enemy strip stays hidden")
	view.free()


func test_holographic_panels_have_directions_and_depth_companions() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = world.state.strips[0]
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(node != null, "holographic strip exists")
	if node != null:
		var first: MeshInstance3D = node.get_node_or_null("Panel0") as MeshInstance3D
		var second: MeshInstance3D = node.get_node_or_null("Panel1") as MeshInstance3D
		assert_true(first != null and second != null, "both panels exist")
		if first != null and second != null:
			var first_mat: ShaderMaterial = first.material_override as ShaderMaterial
			var second_mat: ShaderMaterial = second.material_override as ShaderMaterial
			assert_true(first_mat != null and second_mat != null, "panels use ShaderMaterial")
			if first_mat != null and second_mat != null:
				assert_eq(float(first_mat.get_shader_parameter("direction")), 1.0,
						"good panels flow upward")
				assert_eq(float(second_mat.get_shader_parameter("is_mul")), 1.0,
						"multiply panel enables cyan-gold shimmer")
			var occluder: MeshInstance3D = first.get_node_or_null("DepthOccluder") as MeshInstance3D
			assert_true(occluder != null, "panel has a depth-only occlusion companion")
			if occluder != null:
				var occluder_mat: ShaderMaterial = occluder.material_override as ShaderMaterial
				assert_true(occluder_mat != null and occluder_mat.render_priority < 0,
						"depth companion draws before labels")
				assert_true(occluder_mat != null and occluder_mat.shader.code.contains("depth_draw_always"),
						"depth companion writes depth without a visible slab")
	view.free()


func test_gate_sparkles_are_capped_and_restartable() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var strip: GateStrip = world.state.strips[0]
	var event: Dictionary = {
		"type": "gate", "strip": strip.id, "team": BattleRules.ALLY, "group": -1,
		"panel": 0, "op": "add", "n": 2, "crossers": [], "added": 2, "removed": [],
	}
	for _i: int in 6:
		view.refresh([event])
	var sparkles: MultiMeshInstance3D = view.get_node_or_null("GateSparkles") as MultiMeshInstance3D
	assert_true(sparkles != null, "sparkle pool exists")
	if sparkles != null:
		assert_eq(sparkles.multimesh.instance_count, GateView.MAX_GATE_BURSTS,
				"pool has exactly 48 quad slots")
		assert_eq(sparkles.multimesh.visible_instance_count, GateView.MAX_GATE_BURSTS,
				"repeated bursts never exceed the quad cap")
		var material: StandardMaterial3D = sparkles.material_override as StandardMaterial3D
		assert_true(material != null, "sparkles have a standard material")
		if material != null:
			assert_true(material.billboard_mode != BaseMaterial3D.BILLBOARD_PARTICLES,
					"particle billboarding cannot override sparkle instance scales")
			assert_eq(material.billboard_mode, BaseMaterial3D.BILLBOARD_DISABLED,
					"sparkles keep their authored camera-facing quad transforms")
			assert_true(material.albedo_texture != null, "sparkles have a soft star texture")
			assert_true(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
					and material.vertex_color_use_as_albedo and not material.no_depth_test
					and material.cull_mode == BaseMaterial3D.CULL_DISABLED,
					"sparkle material preserves alpha, vertex colour, and depth testing")
			if material.albedo_texture != null:
				assert_eq(material.albedo_texture.get_width(), GateView.GATE_SPARKLE_TEXTURE_SIZE,
						"sparkle texture is 32 pixels wide")
				assert_eq(material.albedo_texture.get_height(), GateView.GATE_SPARKLE_TEXTURE_SIZE,
						"sparkle texture is 32 pixels tall")
				var image: Image = material.albedo_texture.get_image()
				assert_eq(image.get_pixel(0, 0).a, 0.0, "sparkle texture corners are transparent")
				assert_true(image.get_pixel(15, 15).a > 0.8, "sparkle texture has a white core")
				assert_true(GateView._sparkle_texture() == material.albedo_texture,
						"sparkle texture is cached and reused")
	view.on_restart()
	if sparkles != null:
		assert_eq(sparkles.multimesh.visible_instance_count, 0, "restart clears active sparkles")
	var group: EnemyGroup = world.state.groups[0]
	var enemy_event: Dictionary = event.duplicate()
	enemy_event["team"] = BattleRules.ENEMY
	enemy_event["group"] = group.id
	enemy_event["op"] = "sub"
	view.refresh([enemy_event])
	if sparkles != null:
		assert_eq(sparkles.multimesh.visible_instance_count, GateView.GATE_SPARKLE_ENEMY_COUNT,
				"visible enemy gate gets a smaller warning burst")
	view.free()


func test_enemy_badge_lifts_above_gate_numbers_near_strips() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	var strip: GateStrip = world.state.strips[0]
	var group: EnemyGroup = world.state.groups[0]
	group.z = strip.z
	view.refresh([])
	var badge: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(badge != null, "group on a strip has a badge")
	if badge == null:
		view.free()
		return
	assert_true(absf(badge.position.y - GateView.ENEMY_BADGE_Y) < 0.0001,
			"lift starts eased from the base badge height instead of popping")
	for _i: int in 6:
		world.state.tick += 1
		view.refresh([])
	assert_true(badge.position.y > GateView.ENEMY_BADGE_Y
			and badge.position.y < GateView.PANEL_HEIGHT + GateView.ENEMY_BADGE_LIFT_CLEARANCE,
			"lift eases partway after 0.1 s")
	for _i: int in GateView.ENEMY_BADGE_LIFT_TICKS:
		world.state.tick += 1
		view.refresh([])
	assert_true(badge.position.y >= GateView.PANEL_HEIGHT + 1.0,
			"badge clears the gate panel number zone near a strip")
	var backing: Sprite3D = badge.get_node_or_null("BadgeBacking") as Sprite3D
	assert_true(backing != null
			and absf(backing.modulate.a - GateView.ENEMY_BADGE_LIFTED_BACKING_ALPHA) < 0.001,
			"lifted badge backing fades so the gate number wins the tie")
	# A group 20 m from any strip keeps its un-lifted height.
	var far_group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, strip.z + 20000, 100, 0)
	_add_soldier(far_group.soldiers, world.state.new_id(), 5000, strip.z + 20000,
			BattleRules.ENEMY_HP, 0)
	world.state.groups.append(far_group)
	world.state.tick += 1
	view.refresh([])
	var far_badge: Label3D = view.get_node_or_null("GroupBadge_%d" % far_group.id) as Label3D
	assert_true(far_badge != null, "group 20 m from a strip has a badge")
	if far_badge != null:
		assert_true(absf(far_badge.position.y - GateView.ENEMY_BADGE_FAR_Y) < 0.0001,
				"group far from strips keeps its un-lifted badge height")
		var far_backing: Sprite3D = far_badge.get_node_or_null("BadgeBacking") as Sprite3D
		assert_true(far_backing != null
				and absf(far_backing.modulate.a - GateView.BADGE_BACKING_ALPHA) < 0.001,
				"un-lifted badge keeps its full backing")
	view.free()


func test_engaged_group_badge_sits_above_its_front_line_soldiers() -> void:
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	# An engaged group's anchor drifts toward squad_x during a clash while its
	# soldiers cluster at the melee line; the badge must sit above its own
	# front-line soldiers, not the drifting anchor (v6 review).
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 8000,
			BattleRules.CONTACT_Z, 0, 0)
	group.engaged = true
	_add_soldier(group.soldiers, world.state.new_id(), 6500, 450,
			BattleRules.ENEMY_HP, 0)
	_add_soldier(group.soldiers, world.state.new_id(), 6700, 460,
			BattleRules.ENEMY_HP, 1)
	_add_soldier(group.soldiers, world.state.new_id(), 8000, 1400,
			BattleRules.ENEMY_HP, 2)
	world.state.groups.append(group)
	world.state.tick += 1
	view.refresh([])
	var badge: Label3D = view.get_node_or_null("GroupBadge_%d" % group.id) as Label3D
	assert_true(badge != null, "the engaged group has a badge")
	if badge == null:
		view.free()
		return
	assert_true(absf(badge.position.x - (6600.0 - 5000.0) / 1000.0) < 0.0001,
			"the badge follows the front-line soldiers in x, not the anchor: %.2f" % badge.position.x)
	assert_true(absf(badge.position.z - -0.45) < 0.0001,
			"the badge follows the front-line soldiers in z")
	# A marching group keeps its group anchor.
	var walker: EnemyGroup = EnemyGroup.new(world.state.new_id(), 2000, 20000, 100, 0)
	_add_soldier(walker.soldiers, world.state.new_id(), 2000, 20000,
			BattleRules.ENEMY_HP, 0)
	world.state.groups.append(walker)
	world.state.tick += 1
	view.refresh([])
	var walker_badge: Label3D = view.get_node_or_null("GroupBadge_%d" % walker.id) as Label3D
	assert_true(walker_badge != null
			and absf(walker_badge.position.x - (2000.0 - 5000.0) / 1000.0) < 0.0001
			and absf(walker_badge.position.z - -20.0) < 0.0001,
			"a marching group's badge keeps the group anchor")
	view.free()


func test_multiply_panel_labels_shimmer_and_add_labels_stay_still() -> void:
	var mul2: GatePanel = GatePanel.new(0, 1000, "mul", 2)
	var mul3: GatePanel = GatePanel.new(0, 1000, "mul", 3)
	assert_true(absf(GateView._mul_shimmer_period_ticks(mul3) * 2.0
			- GateView._mul_shimmer_period_ticks(mul2)) < 0.0001,
			"x3 panels pulse twice as fast as x2")
	var world: BattleWorld = _make_world()
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = world.state.strips[0]
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(node != null, "strip node exists")
	if node == null:
		view.free()
		return
	var add_label: Label3D = node.get_node_or_null("GateLabel0") as Label3D
	var mul_label: Label3D = node.get_node_or_null("GateLabel1") as Label3D
	assert_true(add_label != null and add_label.text == "+12", "panel 0 is the add label")
	assert_true(mul_label != null and mul_label.text == "×2", "panel 1 is the multiply label")
	if add_label == null or mul_label == null:
		view.free()
		return
	var add_before: Color = add_label.modulate
	var add_scale_before: Vector3 = add_label.scale
	var mul_before: Color = mul_label.modulate
	var mul_scale_before: Vector3 = mul_label.scale
	world.state.tick += 18 # 0.3 s between the two refreshes
	view.refresh([])
	assert_eq(add_label.modulate, add_before, "add panel label modulate stays still")
	assert_eq(add_label.scale, add_scale_before, "add panel label scale stays still")
	assert_true(mul_label.modulate != mul_before, "multiply panel label shimmers gold")
	assert_true(mul_label.scale != mul_scale_before, "multiply panel number pulses in scale")
	# After a full x2 period (72 ticks = 1.2 s) the shimmer returns to its start.
	world.state.tick += 54
	view.refresh([])
	assert_true(absf(mul_label.modulate.g - mul_before.g) < 0.0001
			and absf(mul_label.modulate.b - mul_before.b) < 0.0001,
			"x2 shimmer repeats after its 1.2 s period")
	view.free()


func test_living_slide_moves_middle_but_keeps_outer_edges() -> void:
	var world: BattleWorld = _make_world()
	var strip: GateStrip = GateStrip.make(world.state.new_id(), 12000, 0,
			[["add", 1], ["mul", 2], ["sub", 1]])
	strip.slide_amp = 1000
	strip.slide_period = 100
	world.state.strips[0] = strip
	var view: GateView = _make_view(world)
	world.state.tick = 10
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(node != null, "sliding strip exists")
	if node == null:
		view.free()
		return
	var middle: MeshInstance3D = node.get_node_or_null("Panel1") as MeshInstance3D
	var first: MeshInstance3D = node.get_node_or_null("Panel0") as MeshInstance3D
	var last: MeshInstance3D = node.get_node_or_null("Panel2") as MeshInstance3D
	assert_true(middle != null and first != null and last != null, "three panels exist")
	if middle == null or first == null or last == null:
		view.free()
		return
	var middle_x: float = middle.position.x
	var first_width: float = (first.mesh as BoxMesh).size.x
	var middle_width: float = (middle.mesh as BoxMesh).size.x
	var last_width: float = (last.mesh as BoxMesh).size.x
	var old_offset: int = strip.offset_at(world.state.tick)
	var old_middle_left: int = GateView._visible_span(strip, 1, world.state.tick).x
	world.state.tick = 30
	view.refresh([])
	var new_offset: int = strip.offset_at(world.state.tick)
	assert_true(old_offset != new_offset, "fixture exercises two slide offsets")
	assert_eq(GateView._visible_span(strip, 1, world.state.tick).x - old_middle_left,
			new_offset - old_offset, "middle panel follows offset_at")
	assert_true(absf((middle.position.x - middle_x) - float(new_offset - old_offset) / 1000.0) < 0.0001,
			"middle mesh transforms instead of rebuilding its width")
	assert_eq(GateView._visible_span(strip, 0, world.state.tick).x, 0,
			"first panel keeps the left track edge")
	assert_eq(GateView._visible_span(strip, 2, world.state.tick).y, BattleRules.TRACK_W,
			"last panel keeps the right track edge")
	assert_eq((first.mesh as BoxMesh).size.x, first_width, "first mesh width is stable")
	assert_eq((middle.mesh as BoxMesh).size.x, middle_width, "middle mesh width is stable")
	assert_eq((last.mesh as BoxMesh).size.x, last_width, "last mesh width is stable")
	var middle_size: Vector3 = (middle.mesh as BoxMesh).size
	strip.z = -1000
	view.refresh([])
	assert_eq((middle.mesh as BoxMesh).size, middle_size,
			"height easing also uses transforms, never BoxMesh.size writes")
	view.free()


func test_flip_label_timer_and_snap_follow_active_op() -> void:
	var world: BattleWorld = _make_world()
	var strip: GateStrip = GateStrip.make(world.state.new_id(), 12000, 0, [
		{"op": "add", "n": 12, "alt": ["div", 2], "flip": 10, "flip_offset": 0},
		["mul", 2],
	])
	world.state.strips[0] = strip
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	var label: Label3D = node.get_node_or_null("GateLabel0") as Label3D if node != null else null
	var panel: MeshInstance3D = node.get_node_or_null("Panel0") as MeshInstance3D if node != null else null
	assert_true(label != null and panel != null, "flip panel and label exist")
	if label == null or panel == null:
		view.free()
		return
	assert_eq(label.text, "+12", "initial flip phase shows the base op")
	assert_eq(label.modulate, Color.WHITE, "flip label stays crisp white instead of panel-tinted")
	var next_label: Label3D = node.get_node_or_null("FlipNext0") as Label3D if node != null else null
	assert_true(next_label != null and next_label.visible, "flip panel has a visible incoming-op sub-label")
	if next_label != null:
		assert_eq(next_label.text, "next ÷2", "sub-label names the alternate operation")
	var timer: MeshInstance3D = panel.get_node_or_null("FlipTimer") as MeshInstance3D
	assert_true(timer != null and timer.visible, "flip panel has a visible draining timer")
	if timer != null:
		assert_true(absf((timer.mesh as BoxMesh).size.y - GateView.FLIP_TIMER_THICKNESS) < 0.0001,
				"flip timer is a readable 0.18 m thick")
		var timer_material: StandardMaterial3D = timer.material_override as StandardMaterial3D
		assert_eq(timer_material.albedo_color, Color("#ff3b3b"),
				"timer starts red because the incoming op is bad")
	var full_timer_width: float = timer.scale.x if timer != null else 0.0
	world.state.tick = 5
	view.refresh([])
	assert_true(timer != null and timer.scale.x < full_timer_width, "timer drains before the flip")
	world.state.tick = 10
	view.refresh([])
	assert_eq(label.text, "÷2", "flip period switches to the alternate op")
	assert_eq(label.modulate, Color.WHITE, "alternate flip label also stays white")
	if next_label != null:
		assert_eq(next_label.text, "next +12", "sub-label follows the upcoming base op")
	if timer != null:
		var timer_material: StandardMaterial3D = timer.material_override as StandardMaterial3D
		assert_eq(timer_material.albedo_color, GateView.GOLD_COLOR,
				"timer turns gold when the incoming op is good")
	var material: ShaderMaterial = panel.material_override as ShaderMaterial
	assert_eq(float(material.get_shader_parameter("direction")), -1.0,
			"alternate bad op swaps the panel colour direction")
	assert_true(panel.scale.x > 1.0, "flip gets a quick snap pulse")
	view.free()


func test_golden_star_and_enemy_shatter_state() -> void:
	var world: BattleWorld = _make_world()
	var strip: GateStrip = GateStrip.make(world.state.new_id(), 12000, 0, [
		{"op": "mul", "n": 3, "golden": true}, ["add", 4],
	])
	world.state.strips[0] = strip
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	var label: Label3D = node.get_node_or_null("GateLabel0") as Label3D if node != null else null
	assert_true(label != null and label.text.begins_with("★"),
			"unclaimed golden panel has semantic star text")
	var star: Sprite3D = node.get_node_or_null("LivingGlyph0") as Sprite3D if node != null else null
	assert_true(star != null and star.visible and star.texture != null,
			"unclaimed golden panel draws a procedural star")
	var op_label: Label3D = node.get_node_or_null("GateOpLabel0") as Label3D if node != null else null
	assert_true(op_label != null and op_label.visible and op_label.text == "×3",
			"golden operation remains visible beside the procedural star")
	if label == null:
		view.free()
		return
	var panel: MeshInstance3D = node.get_node_or_null("Panel0") as MeshInstance3D
	var frame: MeshInstance3D = panel.get_node_or_null("TopFrame") as MeshInstance3D if panel != null else null
	assert_true(frame != null and (frame.material_override as StandardMaterial3D).metallic > 0.0,
			"unclaimed golden panel has a metallic gold frame")
	strip.panels[0].claimed_team = BattleRules.ENEMY
	view.refresh([{"type": "gate_claim", "strip": strip.id, "panel": 0, "team": BattleRules.ENEMY}])
	assert_eq(label.text, "✕", "enemy claim replaces the operation with a big cross")
	assert_true(star != null and star.visible and star.texture == GateView._gate_glyph_texture("cross"),
			"shattered golden panel draws the procedural cross")
	assert_true(op_label == null or not op_label.visible,
			"shattered state hides the golden operation label")
	assert_true(bool(label.get_meta("shattered", false)), "label exposes shattered state")
	var material: ShaderMaterial = panel.material_override as ShaderMaterial
	assert_eq(float(material.get_shader_parameter("shattered")), 1.0,
			"panel shader draws the dark cracked state")
	var sparkles: MultiMeshInstance3D = view.get_node_or_null("GateSparkles") as MultiMeshInstance3D
	assert_true(sparkles != null and sparkles.multimesh.visible_instance_count > 0,
			"enemy golden claim emits a shatter burst")
	view.free()


func test_narrow_branch_strip_draws_only_over_its_span() -> void:
	# ADR-0023: a strip built on one branch road divides branch_span only.
	# Its panels and frames must stay inside that span; no full-width frame or
	# post may poke onto the road the army did not take.
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var span: Vector2i = BattleState.branch_span(1, 2)
	s.strips[0] = GateStrip.make(s.new_id(), 12000, 0,
			[["add", 12], ["mul", 2]], span.x, span.y)
	var view: GateView = _make_view(world)
	view.refresh([])
	var strip: GateStrip = s.strips[0]
	var strip_node: Node3D = view.get_node_or_null("Strip_%d" % strip.id) as Node3D
	assert_true(strip_node != null, "the branch strip is drawn")
	if strip_node == null:
		view.free()
		return
	var x0: float = (float(span.x) - 5000.0) / 1000.0
	var x1: float = (float(span.y) - 5000.0) / 1000.0
	# Every direct mesh child of the strip node is a panel: no strip-level
	# full-width frame or post exists to poke onto the other road.
	for child: Node in strip_node.get_children():
		if child is MeshInstance3D:
			assert_true(String(child.name).begins_with("Panel"),
					"strip-level mesh %s would span the whole track" % child.name)
	var checked: int = 0
	for i: int in strip.panels.size():
		var panel: MeshInstance3D = strip_node.get_node_or_null("Panel%d" % i) as MeshInstance3D
		assert_true(panel != null and panel.mesh is BoxMesh, "panel %d is drawn" % i)
		if panel == null or not (panel.mesh is BoxMesh):
			continue
		checked += 1
		var mesh: BoxMesh = panel.mesh as BoxMesh
		var half: float = mesh.size.x * panel.scale.x * 0.5
		assert_true(panel.position.x - half >= x0 - 0.001
				and panel.position.x + half <= x1 + 0.001,
				"panel %d stays inside the branch span [%.2f, %.2f]: [%.2f, %.2f]"
				% [i, x0, x1, panel.position.x - half, panel.position.x + half])
		var frame: MeshInstance3D = panel.get_node_or_null("TopFrame") as MeshInstance3D
		if frame != null and frame.mesh is BoxMesh:
			var frame_mesh: BoxMesh = frame.mesh as BoxMesh
			var frame_half: float = frame_mesh.size.x * frame.scale.x * 0.5
			var frame_x: float = panel.position.x + frame.position.x * panel.scale.x
			assert_true(frame_x - frame_half >= x0 - 0.001
					and frame_x + frame_half <= x1 + 0.001,
					"the frame of panel %d stays inside the branch span" % i)
	assert_eq(checked, strip.panels.size(), "every panel was checked")
	# The panels divide the span: the row starts at the span's left border and
	# ends at its right border (panel gaps aside).
	var first: MeshInstance3D = strip_node.get_node_or_null("Panel0") as MeshInstance3D
	var last: MeshInstance3D = strip_node.get_node_or_null(
			"Panel%d" % (strip.panels.size() - 1)) as MeshInstance3D
	if first != null and last != null:
		var gap_m: float = float(GateView.PANEL_GAP) / 1000.0
		var first_left: float = (first.position.x
				- (first.mesh as BoxMesh).size.x * first.scale.x * 0.5 - gap_m)
		var last_right: float = (last.position.x
				+ (last.mesh as BoxMesh).size.x * last.scale.x * 0.5 + gap_m)
		assert_true(absf(first_left - x0) < 0.05 and absf(last_right - x1) < 0.05,
				"the panels divide branch_span exactly: [%.2f, %.2f] vs [%.2f, %.2f]"
				% [first_left, last_right, x0, x1])
	view.free()
