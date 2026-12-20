extends GdTest
## Hand-built deterministic fixtures for Fire (docs/contracts/battle.md).
## Struct-of-arrays (ADR-0015): allies are a Troops, bullets a Shots. Same test names,
## assertions and expected values as the object-based version; only the fixtures changed.

func _state() -> BattleState:
	var state := BattleState.new()
	state.rng = Xorshift32.new(1)
	state.next_id = 1000
	return state

func _group(state: BattleState, group_id: int, z: int, rows: Array) -> void:
	var group := EnemyGroup.new(group_id, 5000, z, 0, 0)
	for row: Array in rows:
		group.soldiers.add(int(row[0]), int(row[1]), int(row[2]), int(row[3]))
	state.groups.append(group)

func _hp(state: BattleState, group_index: int, soldier_id: int) -> int:
	var t: Troops = state.groups[group_index].soldiers
	return t.hp[t.index_of(soldier_id)]

func test_no_group_in_range_means_no_shots() -> void:
	var state := _state()
	state.tick = 33
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	_group(state, 2, BattleRules.FIRE_RANGE + 1, [])
	Fire.update(state)
	assert_eq(state.events.size(), 0, "no shot events")
	assert_eq(state.bullets.size(), 0, "no bullets")

func test_firing_cadence_and_id_order() -> void:
	var state := _state()
	for id: int in [3, 1, 2]:
		state.allies.add(id, 5000, 0, BattleRules.ALLY_HP)
	_group(state, 10, 0, [])
	var actual: Array = []
	for tick: int in range(80):
		state.tick = tick
		state.events = []
		Fire.update(state)
		for event: Dictionary in state.events:
			if event["type"] == "shot":
				actual.append([tick, int(event["owner"])])
	var expected: Array = [[19, 3], [26, 2], [33, 1], [59, 3], [66, 2], [73, 1]]
	assert_eq(actual, expected, "exact cadence for three allies over 80 ticks")

func test_simultaneous_shots_use_ally_id_order() -> void:
	var state := _state()
	state.tick = 33
	state.next_id = 100
	state.allies.add(41, 5000, 0, BattleRules.ALLY_HP)
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	_group(state, 50, 0, [])
	Fire.update(state)
	assert_eq(state.events.size(), 2, "both due allies fire")
	assert_eq(state.events[0]["owner"], 1, "lower ally id fires first")
	assert_eq(state.events[1]["owner"], 41, "higher ally id fires second")
	assert_eq(state.events[0]["id"], 100, "first shot bullet id")
	assert_eq(state.events[1]["id"], 101, "second shot bullet id")

func test_bullet_hits_once_and_is_removed() -> void:
	var state := _state()
	_group(state, 3, 1200, [[2, 5000, 1200, 30]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 20, "one bullet deals one damage")
	assert_eq(state.bullets.size(), 0, "hitting bullet is removed")
	assert_eq(state.events.size(), 1, "one hit event")
	assert_eq(state.events[0]["type"], "hit", "hit event type")
	assert_eq(state.events[0]["bullet"], 1, "hit event bullet id")
	assert_eq(state.events[0]["target"], 2, "hit event target id")
	state.events = []
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 20, "removed bullet cannot hit again")
	assert_eq(state.events.size(), 0, "no second hit")

func test_simultaneous_bullets_cannot_double_kill() -> void:
	var state := _state()
	_group(state, 4, 1200, [[3, 5000, 1200, 10]])
	state.bullets.add(2, 5000, 1000, 1)
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 3), 0, "first bullet kills the enemy")
	assert_eq(state.events.size(), 1, "only one hit is emitted")
	assert_eq(state.events[0]["bullet"], 1, "bullets are processed in id order")
	assert_eq(state.bullets.size(), 1, "second bullet passes the dead target")
	assert_eq(state.bullets.id[0], 2, "remaining bullet id")

func test_dead_enemy_is_never_hit() -> void:
	var state := _state()
	_group(state, 3, 1200, [[2, 5000, 1200, 0]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 0, "dead soldier remains untouched")
	assert_eq(state.bullets.size(), 1, "bullet passes through dead soldier")
	assert_eq(state.events.size(), 0, "no hit for dead soldier")

func test_nearest_then_lowest_id_is_hit() -> void:
	var by_z := _state()
	_group(by_z, 3, 1200, [[20, 5000, 1200, 30]])
	_group(by_z, 4, 1100, [[30, 5000, 1100, 30]])
	by_z.bullets.add(1, 5000, 1000, 1)
	Fire.update(by_z)
	assert_eq(_hp(by_z, 0, 20), 30, "farther enemy is not hit")
	assert_eq(_hp(by_z, 1, 30), 20, "lower z enemy is hit")

	var by_id := _state()
	_group(by_id, 3, 1200, [[20, 5000, 1200, 30]])
	_group(by_id, 4, 1200, [[10, 5000, 1200, 30]])
	by_id.bullets.add(1, 5000, 1000, 1)
	Fire.update(by_id)
	assert_eq(_hp(by_id, 0, 20), 30, "higher id at equal z is not hit")
	assert_eq(_hp(by_id, 1, 10), 20, "lower id at equal z is hit")

func test_miss_outside_hit_radius_passes_by() -> void:
	var state := _state()
	_group(state, 3, 1200, [[2, 5000 + BattleRules.HIT_RADIUS + 1, 1200, 30]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 30, "enemy outside radius is unchanged")
	assert_eq(state.bullets.size(), 1, "missing bullet remains")
	assert_eq(state.events.size(), 0, "no hit event")

func test_bullet_expires_after_fire_range() -> void:
	var state := _state()
	state.bullets.add(1, 5000, 0, 1)
	state.bullets.z[0] = 38800
	Fire.update(state)
	assert_eq(state.bullets.z[0], 40000, "bullet reaches exactly the range")
	assert_eq(state.bullets.size(), 1, "exactly FIRE_RANGE is kept")
	Fire.update(state)
	assert_eq(state.bullets.size(), 0, "bullet beyond FIRE_RANGE is removed")

func test_unordered_enemy_bucket_uses_z_id_min() -> void:
	var state := _state()
	_group(state, 3, 1200, [
		[20, 5000, 1200, 30],
		[30, 5000, 1100, 30],
		[10, 5000, 1100, 30],
	])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 20), 30, "farther enemy is unchanged")
	assert_eq(_hp(state, 0, 30), 30, "higher id at equal z is unchanged")
	assert_eq(_hp(state, 0, 10), 20, "unordered bucket still selects minimum (z, id)")

func test_fire_performance() -> void:
	var state := _state()
	state.next_id = 10000
	for i: int in range(300):
		state.allies.add(i + 1, 5000 + (i % 18) * 100, 0, BattleRules.ALLY_HP)
	for group_index: int in range(2):
		var rows: Array = []
		for i: int in range(200):
			var x: int = 5000 + (i % 18 - 8) * 225
			var z: int = 39000 + (i / 18) * 450
			rows.append([2000 + group_index * 1000 + i, x, z, 30])
		_group(state, 1000 + group_index, 39000, rows)
	var started: int = Time.get_ticks_usec()
	for tick: int in range(600):
		state.tick = tick
		state.events = []
		Fire.update(state)
	var elapsed_us: int = Time.get_ticks_usec() - started
	var ms_per_tick: float = float(elapsed_us) / 600000.0
	print("PERF fire: 300 allies, 400 enemies, 600 ticks, %.3f ms/tick" % ms_per_tick)
	assert_eq(state.allies.size(), 300, "performance fixture ally count")
	assert_eq(state.groups.size(), 2, "performance fixture group count")

func test_hit_at_exact_hit_radius() -> void:
	var state := _state()
	_group(state, 3, 1200, [[2, 5000 + BattleRules.HIT_RADIUS, 1200, 30]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 30 - BattleRules.BULLET_DAMAGE,
		"enemy at exactly HIT_RADIUS is hit")