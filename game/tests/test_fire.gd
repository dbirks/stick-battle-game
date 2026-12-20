extends GdTest
## Hand-built deterministic fixtures for Fire (docs/contracts/battle.md).

func _state() -> BattleState:
	var state := BattleState.new()
	state.rng = Xorshift32.new(1)
	state.next_id = 1000
	return state

func _ally(id: int, x: int = 5000, z: int = 0) -> BSoldier:
	return BSoldier.new(id, BattleRules.ALLY, x, z, BattleRules.ALLY_HP)

func _enemy(id: int, x: int, z: int, hp: int = 30) -> BSoldier:
	return BSoldier.new(id, BattleRules.ENEMY, x, z, hp)

func _group(state: BattleState, id: int, z: int, soldiers: Array) -> void:
	var group := EnemyGroup.new(id, 5000, z, 0, 0)
	for soldier: BSoldier in soldiers:
		soldier.group_id = id
		group.soldiers.append(soldier)
	state.groups.append(group)

func _bullet(id: int, x: int, z: int) -> Bullet:
	return Bullet.new(id, x, z, 1)

func test_no_group_in_range_means_no_shots() -> void:
	var state := _state()
	state.tick = 33
	state.allies.append(_ally(1))
	_group(state, 2, BattleRules.FIRE_RANGE + 1, [])
	Fire.update(state)
	assert_eq(state.events.size(), 0, "no shot events")
	assert_eq(state.bullets.size(), 0, "no bullets")

func test_firing_cadence_and_id_order() -> void:
	var state := _state()
	for id: int in [3, 1, 2]:
		state.allies.append(_ally(id))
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
	state.allies.append(_ally(41))
	state.allies.append(_ally(1))
	_group(state, 50, 0, [])
	Fire.update(state)
	assert_eq(state.events.size(), 2, "both due allies fire")
	assert_eq(state.events[0]["owner"], 1, "lower ally id fires first")
	assert_eq(state.events[1]["owner"], 41, "higher ally id fires second")
	assert_eq(state.events[0]["id"], 100, "first shot bullet id")
	assert_eq(state.events[1]["id"], 101, "second shot bullet id")

func test_bullet_hits_once_and_is_removed() -> void:
	var state := _state()
	var enemy := _enemy(2, 5000, 1200)
	_group(state, 3, 1200, [enemy])
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(enemy.hp, 20, "one bullet deals one damage")
	assert_eq(state.bullets.size(), 0, "hitting bullet is removed")
	assert_eq(state.events.size(), 1, "one hit event")
	assert_eq(state.events[0]["type"], "hit", "hit event type")
	assert_eq(state.events[0]["bullet"], 1, "hit event bullet id")
	assert_eq(state.events[0]["target"], 2, "hit event target id")
	state.events = []
	Fire.update(state)
	assert_eq(enemy.hp, 20, "removed bullet cannot hit again")
	assert_eq(state.events.size(), 0, "no second hit")

func test_simultaneous_bullets_cannot_double_kill() -> void:
	var state := _state()
	var enemy := _enemy(3, 5000, 1200, 10)
	_group(state, 4, 1200, [enemy])
	state.bullets.append(_bullet(2, 5000, 1000))
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(enemy.hp, 0, "first bullet kills the enemy")
	assert_eq(state.events.size(), 1, "only one hit is emitted")
	assert_eq(state.events[0]["bullet"], 1, "bullets are processed in id order")
	assert_eq(state.bullets.size(), 1, "second bullet passes the dead target")
	assert_eq(state.bullets[0].id, 2, "remaining bullet id")

func test_dead_enemy_is_never_hit() -> void:
	var state := _state()
	var dead := _enemy(2, 5000, 1200, 0)
	_group(state, 3, 1200, [dead])
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(dead.hp, 0, "dead soldier remains untouched")
	assert_eq(state.bullets.size(), 1, "bullet passes through dead soldier")
	assert_eq(state.events.size(), 0, "no hit for dead soldier")

func test_nearest_then_lowest_id_is_hit() -> void:
	var by_z := _state()
	var far := _enemy(20, 5000, 1200)
	var near := _enemy(30, 5000, 1100)
	_group(by_z, 3, 1200, [far])
	_group(by_z, 4, 1100, [near])
	by_z.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(by_z)
	assert_eq(far.hp, 30, "farther enemy is not hit")
	assert_eq(near.hp, 20, "lower z enemy is hit")

	var by_id := _state()
	var high_id := _enemy(20, 5000, 1200)
	var low_id := _enemy(10, 5000, 1200)
	_group(by_id, 3, 1200, [high_id])
	_group(by_id, 4, 1200, [low_id])
	by_id.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(by_id)
	assert_eq(high_id.hp, 30, "higher id at equal z is not hit")
	assert_eq(low_id.hp, 20, "lower id at equal z is hit")

func test_miss_outside_hit_radius_passes_by() -> void:
	var state := _state()
	var enemy := _enemy(2, 5000 + BattleRules.HIT_RADIUS + 1, 1200)
	_group(state, 3, 1200, [enemy])
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(enemy.hp, 30, "enemy outside radius is unchanged")
	assert_eq(state.bullets.size(), 1, "missing bullet remains")
	assert_eq(state.events.size(), 0, "no hit event")

func test_bullet_expires_after_fire_range() -> void:
	var state := _state()
	var bullet := _bullet(1, 5000, 0)
	bullet.z = 38800
	state.bullets.append(bullet)
	Fire.update(state)
	assert_eq(bullet.z, 40000, "bullet reaches exactly the range")
	assert_eq(state.bullets.size(), 1, "exactly FIRE_RANGE is kept")
	Fire.update(state)
	assert_eq(state.bullets.size(), 0, "bullet beyond FIRE_RANGE is removed")

func test_unordered_enemy_bucket_uses_z_id_min() -> void:
	var state := _state()
	var far := _enemy(20, 5000, 1200)
	var near_high_id := _enemy(30, 5000, 1100)
	var near_low_id := _enemy(10, 5000, 1100)
	_group(state, 3, 1200, [far, near_high_id, near_low_id])
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(far.hp, 30, "farther enemy is unchanged")
	assert_eq(near_high_id.hp, 30, "higher id at equal z is unchanged")
	assert_eq(near_low_id.hp, 20, "unordered bucket still selects minimum (z, id)")

func test_fire_performance() -> void:
	var state := _state()
	state.next_id = 10000
	for i: int in range(300):
		state.allies.append(_ally(i + 1, 5000 + (i % 18) * 100))
	for group_index: int in range(2):
		var soldiers: Array[BSoldier] = []
		for i: int in range(200):
			var x: int = 5000 + (i % 18 - 8) * 225
			var z: int = 39000 + (i / 18) * 450
			soldiers.append(_enemy(2000 + group_index * 1000 + i, x, z))
		_group(state, 1000 + group_index, 39000, soldiers)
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
	var enemy := _enemy(2, 5000 + BattleRules.HIT_RADIUS, 1200)
	_group(state, 3, 1200, [enemy])
	state.bullets.append(_bullet(1, 5000, 1000))
	Fire.update(state)
	assert_eq(enemy.hp, 30 - BattleRules.BULLET_DAMAGE, "enemy at exactly HIT_RADIUS is hit")
