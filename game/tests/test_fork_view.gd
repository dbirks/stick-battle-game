extends GdTest
## ADR-0022 Crossroads view: route fork signposts, the route-event flash, the
## road-split wedge and the BOUNTY badge. The view must never mutate state.


func _make_world() -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	var s: BattleState = world.state
	s.allies.truncate(0)
	s.squad_x = 5000
	for i: int in 5:
		s.allies.add(s.new_id(), 4000 + i * 500, -i * 450, BattleRules.ALLY_HP)
	return world


func _make_view(world: BattleWorld) -> GateView:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: GateView = GateView.new()
	tree.root.add_child(view)
	view.bind(world)
	return view


func _fork_node(view: GateView) -> Node3D:
	for child: Node in view.get_children():
		if child.name.begins_with("Fork_"):
			return child as Node3D
	return null


func _sign_nodes(view: GateView) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var node: Node3D = _fork_node(view)
	if node == null:
		return result
	for child: Node in node.get_children():
		if child.name.begins_with("Sign_"):
			result.append(child as Node3D)
	return result


static func _rgb(color: Color) -> Color:
	return Color(color.r, color.g, color.b, 1.0)


func test_fork_draws_one_labelled_sign_per_route_with_equal_widths() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(7, 30000, [BattleRules.RICH, BattleRules.AMBUSH])
	var view: GateView = _make_view(world)
	world.state.wave = 2
	view.refresh([])
	var node: Node3D = _fork_node(view)
	assert_true(node != null, "a fork on the road is drawn")
	assert_true(is_equal_approx(node.position.z, -30.0), "the fork sits at its state z")
	var signs: Array[Node3D] = _sign_nodes(view)
	assert_eq(signs.size(), 2, "two routes make two signs")
	# Equal widths split the 10 m track: lane centres at -2.5 m and +2.5 m.
	assert_true(is_equal_approx(signs[0].position.x, -2.5), "first sign in the left lane")
	assert_true(is_equal_approx(signs[1].position.x, 2.5), "second sign in the right lane")
	var name_label: Label3D = signs[0].get_node_or_null("RouteName") as Label3D
	var hint_label: Label3D = signs[0].get_node_or_null("RouteHint") as Label3D
	assert_true(name_label != null and hint_label != null, "each sign has name and hint labels")
	if name_label != null and hint_label != null:
		assert_eq(name_label.text, "RICH", "the sign shows the route name in caps")
		assert_eq(hint_label.text, "GOLD + SLIDING\nMORE FOES",
				"the sign shows the two-line ALL-CAPS hint")
		assert_true(name_label.font_size >= 140 and name_label.pixel_size > 0.0,
				"the name is a big readable label")
		assert_true(hint_label.font_size >= 100, "the hint font is at least ~2x the old 52")
		assert_true(name_label.outline_size >= 14
				and name_label.outline_modulate.is_equal_approx(GateView.BADGE_OUTLINE_COLOR),
				"the sign text has a dark outline")
	var three: BattleState = world.state
	three.fork = RouteFork.new(8, 30000, [BattleRules.SAFE, BattleRules.RICH, BattleRules.ARMORY])
	view.refresh([])
	signs = _sign_nodes(view)
	assert_eq(signs.size(), 3, "three routes make three signs")
	assert_true(is_equal_approx(signs[0].position.x, -10.0 / 3.0)
			and is_equal_approx(signs[1].position.x, 0.0)
			and is_equal_approx(signs[2].position.x, 10.0 / 3.0),
			"three equal-width lanes across the track")


func test_fork_signs_are_colour_coded_per_route() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(9, 30000, [BattleRules.SAFE, BattleRules.BOUNTY])
	var view: GateView = _make_view(world)
	view.refresh([])
	var signs: Array[Node3D] = _sign_nodes(view)
	assert_eq(signs.size(), 2, "both signs exist")
	if signs.size() == 2:
		var safe_board: MeshInstance3D = signs[0].get_node_or_null("Board") as MeshInstance3D
		var bounty_board: MeshInstance3D = signs[1].get_node_or_null("Board") as MeshInstance3D
		var safe_mat: StandardMaterial3D = safe_board.material_override as StandardMaterial3D
		var bounty_mat: StandardMaterial3D = bounty_board.material_override as StandardMaterial3D
		assert_true(safe_mat != null and bounty_mat != null, "boards have materials")
		if safe_mat != null and bounty_mat != null:
			assert_true(_rgb(safe_mat.albedo_color).is_equal_approx(GateView.route_color(BattleRules.SAFE)),
					"SAFE is green")
			assert_true(_rgb(bounty_mat.albedo_color).is_equal_approx(GateView.route_color(BattleRules.BOUNTY)),
					"BOUNTY is purple")
			assert_true(GateView.route_color(BattleRules.RICH) == GateView.GOLD_COLOR,
					"RICH is gold")


func test_fork_highlight_follows_squad_x() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(10, 30000, [BattleRules.RICH, BattleRules.AMBUSH])
	var view: GateView = _make_view(world)
	world.state.squad_x = 2000
	view.refresh([])
	var signs: Array[Node3D] = _sign_nodes(view)
	assert_eq(signs.size(), 2, "both signs exist")
	if signs.size() != 2:
		return
	assert_true(is_equal_approx(signs[0].scale.x, GateView.FORK_HIGHLIGHT_SCALE),
			"the sign under squad_x is highlighted")
	assert_true(is_equal_approx(signs[1].scale.x, 1.0), "the other sign stays normal")
	world.state.squad_x = 8000
	view.refresh([])
	assert_true(is_equal_approx(signs[0].scale.x, 1.0), "highlight moves off the old sign")
	assert_true(is_equal_approx(signs[1].scale.x, GateView.FORK_HIGHLIGHT_SCALE),
			"the sign under the new squad_x is highlighted")


func test_fork_divider_is_a_ground_stripe_that_fades_near_the_army() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(11, 30000, [BattleRules.SAFE, BattleRules.RICH, BattleRules.ARMORY])
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = _fork_node(view)
	assert_true(node != null, "the fork is drawn")
	if node == null:
		return
	var divider: MeshInstance3D = node.get_node_or_null("Divider") as MeshInstance3D
	assert_true(divider != null and divider.mesh is PlaneMesh,
			"the divider is a flat ground stripe, not a wedge")
	if divider == null or not (divider.mesh is PlaneMesh):
		return
	var size: Vector2 = (divider.mesh as PlaneMesh).size
	# v6 review: the stripe spans the track between the posts and ends at the
	# sign line instead of stabbing through the army.
	assert_true(is_equal_approx(size.x, float(BattleRules.TRACK_W) / 1000.0),
			"the stripe spans the whole track")
	assert_true(is_equal_approx(size.y, GateView.FORK_DIVIDER_WIDTH),
			"the stripe keeps its readable width")
	assert_true(is_equal_approx(divider.position.z, 0.0),
			"the stripe ends at the sign line")
	var mat: StandardMaterial3D = divider.material_override as StandardMaterial3D
	assert_true(mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
			"the stripe material can fade")
	# It fades out as the fork comes within FORK_DIVIDER_FADE_Z of the army.
	world.state.fork.z = GateView.FORK_DIVIDER_FADE_Z * 3
	view.refresh([])
	assert_true(mat != null and mat.albedo_color.a > 0.99, "a far fork keeps a solid stripe")
	world.state.fork.z = GateView.FORK_DIVIDER_FADE_Z / 2
	view.refresh([])
	assert_true(mat != null and absf(mat.albedo_color.a - 0.5) < 0.001,
			"the stripe is half faded at half the fade range")
	world.state.fork.z = 0
	view.refresh([])
	assert_true(mat != null and mat.albedo_color.a < 0.01,
			"the stripe is gone by the army front")


func test_route_hints_are_two_short_all_caps_lines() -> void:
	var expected: Dictionary = {
			BattleRules.SAFE: ["FEWER FOES", "SOFT GATES"],
			BattleRules.RICH: ["GOLD + SLIDING", "MORE FOES"],
			BattleRules.ARMORY: ["LONG BIG GUN", "BRUTES"],
			BattleRules.AMBUSH: ["STARTS IN FRENZY", "GUNNERS"],
			BattleRules.BOUNTY: ["SLAY THE BOSS", "+RECRUITS"],
	}
	for route: int in expected:
		var lines: Array[String] = GateView.route_hint_lines(route)
		assert_eq(lines.size(), 2, "route %d wraps its hint onto exactly two lines" % route)
		assert_eq(", ".join(lines), GateView.route_hint(route),
				"route %d hint joins the sign lines for the HUD" % route)
		for line: String in lines:
			assert_eq(line, line.to_upper(), "route %d line '%s' is ALL CAPS" % [route, line])
			assert_true(line.length() <= 16, "route %d line '%s' stays short" % [route, line])
	# The HUD route hint uses the same strings.
	for route: int in expected:
		assert_eq(Hud.ROUTE_HINTS[route], GateView.route_hint(route),
				"route %d HUD hint matches the sign copy" % route)


func test_sign_names_fit_their_boards_at_two_and_three_signs() -> void:
	var font: Font = ThemeDB.fallback_font
	assert_true(font != null, "the fallback font is available")
	if font == null:
		return
	var two_signs: Array[int] = [BattleRules.RICH, BattleRules.BOUNTY]
	var three_signs: Array[int] = [BattleRules.BOUNTY, BattleRules.RICH, BattleRules.ARMORY]
	var route_sets: Array = [two_signs, three_signs]
	for routes: Array in route_sets:
		var world: BattleWorld = _make_world()
		world.state.fork = RouteFork.new(16, 30000, routes)
		var view: GateView = _make_view(world)
		view.refresh([])
		var signs: Array[Node3D] = _sign_nodes(view)
		assert_eq(signs.size(), routes.size(), "every route gets a sign")
		var lane_w: float = float(BattleRules.TRACK_W) / 1000.0 / float(routes.size())
		var board_w: float = lane_w - 2.0 * GateView.FORK_SIGN_MARGIN
		for i: int in signs.size():
			var name_label: Label3D = signs[i].get_node_or_null("RouteName") as Label3D
			assert_true(name_label != null, "the sign has a name label")
			if name_label == null:
				continue
			# v6 review: BOUNTY overflowed its board; every name must fit the
			# measured board width with margin, shrinking the font if needed.
			var text_px: float = font.get_string_size(name_label.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.font_size).x
			var width_m: float = text_px * name_label.pixel_size
			var available: float = board_w - GateView.FORK_LABEL_MARGIN
			assert_true(width_m <= available + 0.0001,
					"'%s' fits its board with margin (%.3f m <= %.3f m)"
					% [name_label.text, width_m, available])


func test_fork_boards_are_large_and_stand_above_gate_panels() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(15, 30000, [BattleRules.SAFE, BattleRules.RICH])
	var view: GateView = _make_view(world)
	view.refresh([])
	var signs: Array[Node3D] = _sign_nodes(view)
	assert_eq(signs.size(), 2, "both signs exist")
	if signs.size() != 2:
		return
	var board: MeshInstance3D = signs[0].get_node_or_null("Board") as MeshInstance3D
	assert_true(board != null and board.mesh is BoxMesh, "the sign has a box board")
	if board == null or not (board.mesh is BoxMesh):
		return
	var size: Vector3 = (board.mesh as BoxMesh).size
	# v6 review: boards much larger than the old 2.3 m (at least ~1.6x) and
	# raised above any gate panel (PANEL_HEIGHT 2.6) standing in front of them.
	assert_true(size.y >= GateView.FORK_BOARD_HEIGHT * 0.99,
			"the board keeps its full height: %.2f" % size.y)
	assert_true(size.y >= 2.3 * 1.6 and GateView.FORK_BOARD_HEIGHT >= 2.3 * 1.55,
			"the board is at least ~1.6x the old 2.3 m height")
	var board_bottom: float = board.position.y - size.y * 0.5
	assert_true(board_bottom >= GateView.PANEL_HEIGHT,
			"the board bottom (%.2f) clears the 2.6 m gate panels" % board_bottom)
	# The ground divider is wide enough to read between the lanes.
	assert_true(GateView.FORK_DIVIDER_WIDTH >= 0.8, "the divider wedge is clearly wide")


func test_route_event_flashes_chosen_sign_then_clears_the_fork() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(12, 30000, [BattleRules.RICH, BattleRules.AMBUSH])
	var view: GateView = _make_view(world)
	view.refresh([])
	var node: Node3D = _fork_node(view)
	assert_true(node != null, "the fork is drawn before crossing")
	world.state.fork = null
	view.refresh([{"type": "route", "id": 12, "route": BattleRules.RICH, "index": 0}])
	node = _fork_node(view)
	assert_true(node != null, "the fork node survives the crossing for the flash")
	if node == null:
		return
	var signs: Array[Node3D] = _sign_nodes(view)
	assert_eq(signs.size(), 2, "both signs still exist while flashing")
	if signs.size() == 2:
		assert_true(signs[0].scale.x > GateView.FORK_HIGHLIGHT_SCALE,
				"the picked sign flashes brighter/larger")
		# v6 review: the flash brightens the sign's own colour, never solid white.
		var chosen_board: MeshInstance3D = signs[0].get_node_or_null("Board") as MeshInstance3D
		var chosen_mat: StandardMaterial3D = null
		if chosen_board != null:
			chosen_mat = chosen_board.material_override as StandardMaterial3D
		assert_true(chosen_mat != null and chosen_mat.emission_enabled
				and chosen_mat.emission.is_equal_approx(GateView.route_color(BattleRules.RICH)),
				"the flash emits the chosen sign's own colour")
		assert_true(chosen_mat != null and chosen_mat.albedo_color != Color.WHITE,
				"the chosen board never turns solid white")
		var hint: Label3D = signs[1].get_node_or_null("RouteHint") as Label3D
		assert_true(hint != null and hint.modulate.a < 1.0, "the other sign fades out")
	for _i: int in GateView.FORK_FLASH_FRAMES:
		view.refresh([])
	assert_true(_fork_node(view) == null, "the fork node is removed after the flash")


func test_fork_node_is_rebuilt_only_when_the_fork_changes() -> void:
	var world: BattleWorld = _make_world()
	world.state.fork = RouteFork.new(13, 30000, [BattleRules.SAFE, BattleRules.RICH])
	var view: GateView = _make_view(world)
	view.refresh([])
	var first: Node3D = _fork_node(view)
	assert_true(first != null, "the fork is drawn")
	for _i: int in 30:
		view.refresh([])
	assert_eq(_fork_node(view), first, "refreshing the same fork reuses its node")
	world.state.fork = RouteFork.new(14, 30000, [BattleRules.AMBUSH, BattleRules.BOUNTY])
	view.refresh([])
	assert_true(_fork_node(view) != null and _fork_node(view) != first,
			"a new fork id builds a new node")
	world.state.fork = null
	for _i: int in GateView.FORK_FLASH_FRAMES + 2:
		view.refresh([])
	assert_true(_fork_node(view) == null, "a removed fork without a route event is cleaned up")


func test_bounty_badge_shows_reward_and_follows_its_group() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var group: EnemyGroup = EnemyGroup.new(s.new_id(), 5500, 20000, 100, 0, BattleRules.BOSS)
	group.soldiers.add(s.new_id(), 5500, 20000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	s.groups.append(group)
	s.bounty_id = group.soldiers.id[0]
	s.wave = 3
	var view: GateView = _make_view(world)
	view.refresh([])
	var badge: Label3D = null
	for child: Node in view.get_children():
		if child.name == "BountyBadge":
			badge = child as Label3D
	assert_true(badge != null, "the bounty target wears a badge")
	if badge == null:
		return
	# Contract reward: min(max(BOUNTY_ALLIES, allies / 3), ARMY_CAP - allies).
	# _make_world starts with 5 allies: max(25, 1) = 25, cap room 995 -> 25.
	var expected: int = mini(maxi(BattleRules.BOUNTY_ALLIES, 5 / 3),
			BattleRules.ARMY_CAP - 5)
	assert_eq(badge.text, "BOUNTY +%d" % expected, "the badge shows the contract reward")
	assert_true(is_equal_approx(badge.position.x, (5500.0 - 5000.0) / 1000.0),
			"the badge follows its group in x")
	assert_true(is_equal_approx(badge.position.z, -20.0), "the badge follows its group in z")
	assert_true(badge.position.y > 3.0, "the badge floats above the group badge")
	# The reward scales with the army size, not the wave.
	for _i: int in 295:
		s.allies.add(s.new_id(), 5000, -1000, BattleRules.ALLY_HP)
	assert_eq(s.allies.size(), 300, "the test army is 300 strong")
	view.refresh([])
	assert_eq(badge.text, "BOUNTY +100", "300 allies pay max(25, 100) = 100")
	for _i: int in 690:
		s.allies.add(s.new_id(), 5000, -1000, BattleRules.ALLY_HP)
	view.refresh([])
	assert_eq(badge.text, "BOUNTY +10",
			"the reward never exceeds the army cap room (1000 - 990)")
	s.bounty_id = -1
	view.refresh([])
	badge = null
	for child: Node in view.get_children():
		if child.name == "BountyBadge":
			badge = child as Label3D
	assert_true(badge == null, "the badge disappears when the bounty is paid")


func test_bounty_badge_hides_when_the_target_is_gone() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var group: EnemyGroup = EnemyGroup.new(s.new_id(), 5500, 20000, 100, 0)
	group.soldiers.add(s.new_id(), 5500, 20000, BattleRules.ENEMY_HP)
	s.groups.append(group)
	s.bounty_id = 99999  # an id no soldier carries
	var view: GateView = _make_view(world)
	view.refresh([])
	var badge: Label3D = null
	for child: Node in view.get_children():
		if child.name == "BountyBadge":
			badge = child as Label3D
	assert_true(badge == null, "no badge without a matching soldier")


func test_merged_group_shows_one_count_badge() -> void:
	var world: BattleWorld = _make_world()
	var s: BattleState = world.state
	var host: EnemyGroup = EnemyGroup.new(s.new_id(), 3000, 26000, 100, 0)
	for i: int in 9:
		host.soldiers.add(s.new_id(), 2500 + (i % 3) * 500, 26000 + (i / 3) * 450,
				BattleRules.ENEMY_HP)
	var joiner: EnemyGroup = EnemyGroup.new(s.new_id(), 3200, 26200, 100, 0)
	for i: int in 4:
		joiner.soldiers.add(s.new_id(), 2700 + i * 400, 26200, BattleRules.ENEMY_HP)
	s.groups.append(host)
	s.groups.append(joiner)
	var view: GateView = _make_view(world)
	view.refresh([])
	var badges: Array[Label3D] = []
	for child: Node in view.get_children():
		if child is Label3D and child.name.begins_with("GroupBadge_"):
			badges.append(child as Label3D)
	assert_eq(badges.size(), 2, "two groups start with two badges")
	Clash.merge(s, host, joiner)
	s.groups.erase(joiner)
	view.refresh([])
	badges.clear()
	for child: Node in view.get_children():
		if child is Label3D and child.name.begins_with("GroupBadge_"):
			badges.append(child as Label3D)
	assert_eq(badges.size(), 1, "the merged group keeps one badge")
	if badges.size() == 1:
		assert_eq(badges[0].text, "13", "the merged badge counts every soldier once")


func test_route_labels_and_hints_exist_in_the_embedded_font() -> void:
	var font: FontFile = ThemeDB.fallback_font.duplicate() as FontFile
	assert_true(font != null, "fallback font can be duplicated as a FontFile")
	if font == null:
		return
	font.allow_system_fallback = false
	for route: int in BattleRules.ROUTE_NAMES.size():
		var text: String = GateView.route_label(route) + " " + GateView.route_hint(route)
		assert_true(not text.is_empty(), "route %d has a label and a hint" % route)
		for i: int in text.length():
			var cp: int = text.unicode_at(i)
			assert_true(font.has_char(cp),
					"route %d character U+%04X exists in the embedded font" % [route, cp])