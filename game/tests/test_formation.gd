extends GdTest
## Deterministic formation and movement tests using hand-built battle state.

func _add_ally(state: BattleState, id: int, slot: int) -> int:
	var i: int = state.allies.add(id, 0, 0, BattleRules.ALLY_HP)
	state.allies.slot[i] = slot
	return i

func _make_group(state: BattleState, group_id: int, count: int, z: int, reverse_order: bool = false, kind: int = BattleRules.GRUNT) -> EnemyGroup:
	var g: EnemyGroup = EnemyGroup.new(group_id, 5000, z, 100, 0, kind)
	for i: int in count:
		var source_i: int = count - 1 - i if reverse_order else i
		var j: int = g.soldiers.add(1000 + group_id * 100 + source_i, 0, 0, BattleRules.KIND_HP[kind], kind)
		g.soldiers.slot[j] = source_i
	state.groups.append(g)
	return g

func test_cols_for() -> void:
	var counts: Array[int] = [0, 1, 2, 5, 20, 300]
	var expected: Array[int] = [1, 1, 2, 3, 6, BattleRules.MAX_COLS]  # 300 hits the cap (ADR-0021: 14)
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
	assert_eq(state.squad_x, 5000 + BattleRules.SQUAD_SPEED, "squad moves at most SQUAD_SPEED")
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
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(state.allies.size())
	for i: int in state.allies.size():
		keep[i] = 0 if i == 0 else 1
	state.allies.compact(keep)
	Formation.assign_slots(state)
	assert_eq(state.allies.size(), 4, "four survivors remain")
	for i: int in state.allies.size():
		assert_eq(state.allies.id[i], i + 2, "old slot order is preserved")
		assert_eq(state.allies.slot[i], i, "slots are compact")
	assert_eq(state.allies.tx[0], 4550, "new front-left target")
	assert_eq(state.allies.tz[0], 0, "new front row z")
	assert_eq(state.allies.tx[2], 5450, "front row remains full")
	assert_eq(state.allies.tz[2], 0, "third survivor is still front row")
	assert_eq(state.allies.tz[3], -450, "last survivor moves to second row")

## Orchestrator: assign_slots no longer sorts; it relies on every mutation keeping slot order.
## This proves that invariant over long seeded runs with gates, melee, fire and deaths.
func test_slot_order_invariant_holds_in_play() -> void:
	# Plain (non-blitz) games: blitz fills holes from the back (ADR-0023 stable spots), see test_feel.gd.
	for seed: int in [1, 2, 3, 4]:
		var w: BattleWorld = BattleWorld.new()
		w.reset(seed, {"allies": 40, "blitz": false})
		for i: int in 2500:
			if i % 200 == 0:
				w.set_target_x((i * 53 + seed * 1700) % 10001)
			w.step()
			if i % 50 != 0:
				continue
			# Between ticks slots may have gaps (the dead left), but order must be strictly increasing.
			for k: int in range(1, w.state.allies.size()):
				if w.state.allies.slot[k] <= w.state.allies.slot[k - 1]:
					assert_true(false, "seed %d tick %d ally index %d out of slot order" % [seed, i, k])
					return
			for g: EnemyGroup in w.state.groups:
				for k: int in range(1, g.soldiers.size()):
					if g.soldiers.slot[k] <= g.soldiers.slot[k - 1]:
						assert_true(false, "seed %d tick %d group %d index %d out of slot order" % [seed, i, g.id, k])
						return
	assert_true(true)

func test_assign_slots_enemy_targets() -> void:
	var state: BattleState = BattleState.new()
	var g: EnemyGroup = _make_group(state, 7, 4, 600, true)
	Formation.assign_slots(state)
	var expected_x: Array[int] = [4550, 5000, 5450, 4550]
	var expected_z: Array[int] = [600, 600, 600, 1050]
	for i: int in g.soldiers.size():
		assert_eq(g.soldiers.slot[i], i, "enemy slots are compact")
		assert_eq(g.soldiers.tx[i], expected_x[i], "enemy target x for slot %d" % i)
		assert_eq(g.soldiers.tz[i], expected_z[i], "enemy target z for slot %d" % i)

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
	var ally: int = _add_ally(state, 1, 0)
	state.allies.x[ally] = 0
	state.allies.z[ally] = 1000
	state.allies.tx[ally] = 250
	state.allies.tz[ally] = -100
	var g: EnemyGroup = EnemyGroup.new(1, 5000, 1000, 100, 0)
	var enemy: int = g.soldiers.add(2, 1000, 0, BattleRules.ENEMY_HP)
	g.soldiers.tx[enemy] = 700
	g.soldiers.tz[enemy] = 400
	state.groups.append(g)
	Formation.move_soldiers(state)
	assert_eq(state.allies.x[ally], BattleRules.SOLDIER_SPEED, "ally x moves by SOLDIER_SPEED")
	assert_eq(state.allies.z[ally], 1000 - BattleRules.SOLDIER_SPEED, "ally z moves by SOLDIER_SPEED")
	assert_eq(g.soldiers.x[enemy], 1000 - BattleRules.SOLDIER_SPEED, "enemy x moves by SOLDIER_SPEED")
	assert_eq(g.soldiers.z[enemy], BattleRules.SOLDIER_SPEED, "enemy z moves by SOLDIER_SPEED")
	for i: int in 5:
		Formation.move_soldiers(state)
		assert_true(state.allies.x[ally] >= 0 and state.allies.x[ally] <= 250, "ally x does not overshoot")
		assert_true(state.allies.z[ally] >= -100 and state.allies.z[ally] <= 1000, "ally z does not overshoot")
		assert_true(g.soldiers.x[enemy] >= 700 and g.soldiers.x[enemy] <= 1000, "enemy x does not overshoot")
		assert_true(g.soldiers.z[enemy] >= 0 and g.soldiers.z[enemy] <= 400, "enemy z does not overshoot")
	assert_eq(state.allies.x[ally], 250, "ally reaches target x")
	assert_eq(state.allies.z[ally], -100, "ally reaches target z")
	assert_eq(g.soldiers.x[enemy], 700, "enemy reaches target x")
	assert_eq(g.soldiers.z[enemy], 400, "enemy reaches target z")

func test_slot_offsets_scale_with_kind_size() -> void:
	# n=5 has three columns; size 2 doubles both 225 and 450.
	assert_eq(Formation.slot_offset(0, 5, 2), Vector2i(-900, 0), "scaled left offset")
	assert_eq(Formation.slot_offset(3, 5, 2), Vector2i(-900, 900), "scaled second row")
	assert_eq(Formation.slot_offset(4, 5, 3), Vector2i(0, 1350), "size 3 row spacing")

func test_big_group_targets_and_center_clamp_use_kind_size() -> void:
	var state: BattleState = BattleState.new()
	var giant: EnemyGroup = _make_group(state, 7, 4, 600, false, BattleRules.GIANT)
	Formation.assign_slots(state)
	# Giant size 3: columns are -1350, 0, 1350 and the second row is 1350 behind.
	var expected_x: Array[int] = [3650, 5000, 6350, 3650]
	var expected_z: Array[int] = [600, 600, 600, 1950]
	for i: int in range(giant.soldiers.size()):
		assert_eq(giant.soldiers.tx[i], expected_x[i], "giant target x %d" % i)
		assert_eq(giant.soldiers.tz[i], expected_z[i], "giant target z %d" % i)

	var brute: EnemyGroup = _make_group(state, 8, 5, 600, false, BattleRules.BRUTE)
	brute.engaged = true
	# Five soldiers have three columns: half-width = 2 * 225 * size 2 = 900.
	brute.x = 0
	Formation.march_groups(state)
	assert_eq(brute.x, 900, "brute left clamp uses scaled half-width")
	brute.x = 10000
	Formation.march_groups(state)
	assert_eq(brute.x, 9100, "brute right clamp uses scaled half-width")
