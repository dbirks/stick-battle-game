extends GdTest
## Deterministic formation and movement tests using hand-built battle state.

func _add_ally(state: BattleState, id: int, slot: int) -> BSoldier:
	var s: BSoldier = BSoldier.new(id, BattleRules.ALLY, 0, 0, BattleRules.ALLY_HP)
	s.slot = slot
	state.allies.append(s)
	return s

func _make_group(state: BattleState, group_id: int, count: int, z: int) -> EnemyGroup:
	var g: EnemyGroup = EnemyGroup.new(group_id, 5000, z, 100, 0)
	for i: int in count:
		var s: BSoldier = BSoldier.new(1000 + group_id * 100 + i, BattleRules.ENEMY, 0, 0, BattleRules.ENEMY_HP)
		s.slot = i
		s.group_id = group_id
		g.soldiers.append(s)
	state.groups.append(g)
	return g

func test_cols_for() -> void:
	var counts: Array[int] = [0, 1, 2, 5, 20, 300]
	var expected: Array[int] = [1, 1, 2, 3, 6, 18]
	for i: int in counts.size():
		assert_eq(Formation.cols_for(counts[i]), expected[i], "cols for n=%d" % counts[i])

func test_slot_offsets() -> void:
	assert_eq(Formation.slot_offset(0, 5), Vector2i(-450, 0), "slot 0 is on the front row")
	assert_eq(Formation.slot_offset(1, 5), Vector2i(0, 0), "middle slot is centered")
	assert_eq(Formation.slot_offset(2, 5), Vector2i(450, 0), "right front slot")
	assert_eq(Formation.slot_offset(3, 5), Vector2i(-450, 450), "second row left")
	assert_eq(Formation.slot_offset(4, 5), Vector2i(0, 450), "second row center")
	var cols: int = Formation.cols_for(20)
	for col: int in cols:
		var left: Vector2i = Formation.slot_offset(col, 20)
		var right: Vector2i = Formation.slot_offset(cols - 1 - col, 20)
		assert_eq(left.x, -right.x, "symmetric x offset for column %d" % col)
		assert_eq(left.y, right.y, "same row for mirrored columns")

func test_squad_speed_and_track_clamp() -> void:
	var state: BattleState = BattleState.new()
	_add_ally(state, 1, 0)
	state.squad_x = 5000
	state.target_x = 5300
	Formation.move_squad(state)
	assert_eq(state.squad_x, 5140, "squad moves at most SQUAD_SPEED")
	state.target_x = 5000
	Formation.move_squad(state)
	assert_eq(state.squad_x, 5000, "squad moves back without overshoot")
	state.target_x = 5001
	Formation.move_squad(state)
	assert_eq(state.squad_x, 5001, "squad reaches a nearby target exactly")
	state.target_x = -1
	state.squad_x = 1234
	Formation.move_squad(state)
	assert_eq(state.squad_x, 1234, "no target means no movement")

	var wide: BattleState = BattleState.new()
	for i: int in 20:
		_add_ally(wide, i + 1, i)
	wide.target_x = -1
	wide.squad_x = 0
	Formation.move_squad(wide)
	assert_eq(wide.squad_x, 1125, "wide army clamps to left track edge")
	wide.squad_x = 10000
	Formation.move_squad(wide)
	assert_eq(wide.squad_x, 8875, "wide army clamps to right track edge")

func test_assign_slots_recompacts_after_removal() -> void:
	var state: BattleState = BattleState.new()
	for i: int in 5:
		_add_ally(state, i + 1, i)
	state.allies.remove_at(0)
	Formation.assign_slots(state)
	assert_eq(state.allies.size(), 4, "four survivors remain")
	for i: int in state.allies.size():
		assert_eq(state.allies[i].id, i + 2, "old slot order is preserved")
		assert_eq(state.allies[i].slot, i, "slots are compact")
	assert_eq(state.allies[0].tx, 4550, "new front-left target")
	assert_eq(state.allies[0].tz, 0, "new front row z")
	assert_eq(state.allies[2].tx, 5450, "front row remains full")
	assert_eq(state.allies[2].tz, 0, "third survivor is still front row")
	assert_eq(state.allies[3].tz, -450, "last survivor moves to second row")

## Orchestrator: assign_slots no longer sorts; it relies on every mutation keeping slot order.
## This proves that invariant over long seeded runs with gates, melee, fire and deaths.
func test_slot_order_invariant_holds_in_play() -> void:
	for seed: int in [1, 2, 3, 4]:
		var w := BattleWorld.new()
		w.reset(seed, {"allies": 40})
		for i: int in 2500:
			if i % 200 == 0:
				w.set_target_x((i * 53 + seed * 1700) % 10001)
			w.step()
			if i % 50 != 0:
				continue
			# Between ticks slots may have gaps (the dead left), but order must be strictly increasing.
			for k: int in range(1, w.state.allies.size()):
				if w.state.allies[k].slot <= w.state.allies[k - 1].slot:
					assert_true(false, "seed %d tick %d ally index %d out of slot order" % [seed, i, k])
					return
			for g: EnemyGroup in w.state.groups:
				for k: int in range(1, g.soldiers.size()):
					if g.soldiers[k].slot <= g.soldiers[k - 1].slot:
						assert_true(false, "seed %d tick %d group %d index %d out of slot order" % [seed, i, g.id, k])
						return
	assert_true(true)

func test_assign_slots_enemy_targets() -> void:
	var state: BattleState = BattleState.new()
	var g: EnemyGroup = _make_group(state, 7, 4, 600)
	g.soldiers.reverse()
	Formation.assign_slots(state)
	var expected_x: Array[int] = [4550, 5000, 5450, 4550]
	var expected_z: Array[int] = [600, 600, 600, 1050]
	for i: int in g.soldiers.size():
		assert_eq(g.soldiers[i].slot, i, "enemy slots are compact")
		assert_eq(g.soldiers[i].tx, expected_x[i], "enemy target x for slot %d" % i)
		assert_eq(g.soldiers[i].tz, expected_z[i], "enemy target z for slot %d" % i)

func test_march_groups_engages_once() -> void:
	var state: BattleState = BattleState.new()
	var g: EnemyGroup = EnemyGroup.new(9, 5000, 1000, 150, 0)
	state.groups.append(g)
	Formation.march_groups(state)
	assert_eq(g.z, 850, "non-engaged group marches by speed")
	assert_true(not g.engaged, "group is still marching")
	Formation.march_groups(state)
	assert_eq(g.z, 700, "group continues marching")
	Formation.march_groups(state)
	assert_eq(g.z, BattleRules.CONTACT_Z, "contact overshoot is clamped")
	assert_true(g.engaged, "group engages at contact")
	for i: int in 8:
		Formation.march_groups(state)
	assert_eq(g.z, BattleRules.CONTACT_Z, "engaged group stays at contact")
	var engages: int = 0
	for event: Dictionary in state.events:
		if event["type"] == "engage":
			engages += 1
			assert_eq(event["group"], 9, "engage event identifies group")
	assert_eq(engages, 1, "engage is emitted exactly once")

func test_move_soldiers_converges_without_overshoot() -> void:
	var state: BattleState = BattleState.new()
	var ally: BSoldier = _add_ally(state, 1, 0)
	ally.x = 0
	ally.z = 1000
	ally.tx = 250
	ally.tz = -100
	var g: EnemyGroup = EnemyGroup.new(1, 5000, 1000, 100, 0)
	var enemy: BSoldier = BSoldier.new(2, BattleRules.ENEMY, 1000, 0, BattleRules.ENEMY_HP)
	enemy.tx = 700
	enemy.tz = 400
	g.soldiers.append(enemy)
	state.groups.append(g)
	Formation.move_soldiers(state)
	assert_eq(ally.x, 200, "ally x moves by SOLDIER_SPEED")
	assert_eq(ally.z, 800, "ally z moves by SOLDIER_SPEED")
	assert_eq(enemy.x, 800, "enemy x moves by SOLDIER_SPEED")
	assert_eq(enemy.z, 200, "enemy z moves by SOLDIER_SPEED")
	for i: int in 5:
		Formation.move_soldiers(state)
		assert_true(ally.x >= 0 and ally.x <= 250, "ally x does not overshoot")
		assert_true(ally.z >= -100 and ally.z <= 1000, "ally z does not overshoot")
		assert_true(enemy.x >= 700 and enemy.x <= 1000, "enemy x does not overshoot")
		assert_true(enemy.z >= 0 and enemy.z <= 400, "enemy z does not overshoot")
	assert_eq(ally.x, 250, "ally reaches target x")
	assert_eq(ally.z, -100, "ally reaches target z")
	assert_eq(enemy.x, 700, "enemy reaches target x")
	assert_eq(enemy.z, 400, "enemy reaches target z")
