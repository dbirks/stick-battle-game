extends GdTest
## Hand-built deterministic fixtures for Fire (docs/contracts/battle.md "Fire (always
## firing, v2)"). Struct-of-arrays: allies a Troops, bullets a Shots. Expected numbers
## are derived by hand from the contract; the arithmetic is shown in each comment.

func _state() -> BattleState:
	var state := BattleState.new()
	state.rng = Xorshift32.new(1)
	state.next_id = 1000
	return state

func _add_allies(state: BattleState, count: int) -> void:
	for i: int in range(count):
		state.allies.add(i + 1, 5000, 0, BattleRules.ALLY_HP)

func _group(state: BattleState, group_id: int, z: int, rows: Array,
		kind: int = BattleRules.GRUNT) -> void:
	var group := EnemyGroup.new(group_id, 5000, z, 0, 0, kind)
	for row: Array in rows:
		group.soldiers.add(int(row[0]), int(row[1]), int(row[2]), int(row[3]), kind)
	state.groups.append(group)

func _hp(state: BattleState, group_index: int, soldier_id: int) -> int:
	var t: Troops = state.groups[group_index].soldiers
	return t.hp[t.index_of(soldier_id)]

## Runs Fire.update for the given ticks and collects [tick, owner] per shot event.
func _shots_over_ticks(state: BattleState, ticks: int) -> Array:
	var actual: Array = []
	for tick: int in range(ticks):
		state.tick = tick
		state.events = []
		Fire.update(state)
		for event: Dictionary in state.events:
			if event["type"] == "shot":
				actual.append([tick, int(event["owner"])])
	return actual

## Contract: an ally with foe == -1 fires when (tick + id * 7) % WEAPON_INTERVAL[weapon]
## == 0, i.e. at tick == -7 * id (mod interval), whether or not enemies are near.

func test_fires_with_no_enemies_at_all() -> void:
	# Rifle interval 40: ally id 1 fires at tick 33 because (33 + 1 * 7) % 40 == 0.
	var state := _state()
	state.tick = 33
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(state)
	assert_eq(state.events.size(), 1, "one shot with no enemies on the field")
	assert_eq(state.events[0]["type"], "shot", "shot event type")
	assert_eq(int(state.events[0]["id"]), 1000, "bullet id from next_id")
	assert_eq(int(state.events[0]["owner"]), 1, "shooter id")
	assert_eq(state.bullets.rows(), [[1000, 5000, 1200, 0, 1, BattleRules.WEAPON_DAMAGE[0]]],
		"rifle bullet spawned at the ally position (z0 = 0), moved once to z = 1200, rifle damage")

func test_firing_cadence_and_id_order() -> void:
	# Rifle interval 40: id 3 fires at (33 + 21) % 40 == 0 ticks: 19, 59;
	# id 2: 26, 66; id 1: 33, 73. Allies fire in id order when due together.
	var state := _state()
	for id: int in [3, 1, 2]:
		state.allies.add(id, 5000, 0, BattleRules.ALLY_HP)
	var actual: Array = _shots_over_ticks(state, 80)
	var expected: Array = [[19, 3], [26, 2], [33, 1], [59, 3], [66, 2], [73, 1]]
	assert_eq(actual, expected, "exact cadence for three allies over 80 ticks")

func test_only_front_four_rows_fire() -> void:
	# cols_for(100) = ceil_sqrt(150) = 13, so slots 0..51 (ids 1..52) fire.
	# Every id fires exactly once in a 40-tick rifle interval: 52 shot events.
	var state := _state()
	_add_allies(state, 100)
	assert_eq(Formation.cols_for(state.allies.size()), 13, "100 allies have 13 columns")
	var actual: Array = _shots_over_ticks(state, 40)
	assert_eq(actual.size(), 52, "only the first 52 allies fire over 40 ticks")
	var owners: Dictionary = {}
	for event: Array in actual:
		var owner: int = int(event[1])
		assert_true(owner >= 1 and owner <= 52, "only front-row-prefix owners fire")
		owners[owner] = true
	assert_eq(owners.size(), 52, "each of the first 52 allies fires once")

func test_next_row_fires_after_front_losses() -> void:
	# Remove the first 13-slot row. The remaining 87 allies have cols_for(87) = 12,
	# so the new prefix is 48 allies: original ids 14..61, including the next row.
	var state := _state()
	_add_allies(state, 100)
	var keep := PackedByteArray()
	keep.resize(100)
	for i: int in range(100):
		keep[i] = 0 if i < 13 else 1
	state.allies.compact(keep)
	Formation.assign_slots(state)
	assert_eq(state.allies.size(), 87, "first row removed")
	assert_eq(Formation.cols_for(state.allies.size()), 12, "remaining army has 12 columns")
	var actual: Array = _shots_over_ticks(state, 40)
	assert_eq(actual.size(), 48, "next front prefix fires after losses")
	var owners: Dictionary = {}
	for event: Array in actual:
		var owner: int = int(event[1])
		assert_true(owner >= 14 and owner <= 61, "survivors step into the firing prefix")
		owners[owner] = true
	assert_eq(owners.size(), 48, "each remaining front-rank ally fires once")

func test_small_two_row_army_fires_entirely() -> void:
	# cols_for(5) = 3, so five allies occupy two rows and all are in the front ranks.
	# Over one rifle interval their due ticks are 5, 12, 19, 26 and 33 respectively.
	var state := _state()
	_add_allies(state, 5)
	assert_eq(Formation.cols_for(state.allies.size()), 3, "five allies have three columns")
	var actual: Array = _shots_over_ticks(state, 40)
	assert_eq(actual, [[5, 5], [12, 4], [19, 3], [26, 2], [33, 1]],
		"all five allies in two rows fire once")

func test_simultaneous_shots_use_ally_id_order() -> void:
	# tick 33: (33 + 1 * 7) % 40 == 0 and (33 + 41 * 7) % 40 == 320 % 40 == 0.
	var state := _state()
	state.tick = 33
	state.next_id = 100
	state.allies.add(41, 5000, 0, BattleRules.ALLY_HP)
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(state)
	assert_eq(state.events.size(), 2, "both due allies fire")
	assert_eq(state.events[0]["owner"], 1, "lower ally id fires first")
	assert_eq(state.events[1]["owner"], 41, "higher ally id fires second")
	assert_eq(state.events[0]["id"], 100, "first shot bullet id")
	assert_eq(state.events[1]["id"], 101, "second shot bullet id")

func test_rapid_cadence() -> void:
	# Rapid interval 16: id 1 fires at tick == -7 mod 16 == 9: 9, 25, 41, 57, 73.
	var state := _state()
	state.weapon = BattleRules.RAPID
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	var actual: Array = _shots_over_ticks(state, 80)
	var expected: Array = [[9, 1], [25, 1], [41, 1], [57, 1], [73, 1]]
	assert_eq(actual, expected, "rapid fires every 16 ticks")

func test_heavy_cadence_and_damage() -> void:
	# Heavy interval 60: id 1 fires at tick == -7 mod 60 == 53; next would be 113 > 79.
	var state := _state()
	state.weapon = BattleRules.HEAVY
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	var actual: Array = _shots_over_ticks(state, 80)
	assert_eq(actual, [[53, 1]], "heavy fires every 60 ticks")
	# Damage check on a fresh state: fired once at tick 53, moved once to z = 1200.
	var dmg_state := _state()
	dmg_state.weapon = BattleRules.HEAVY
	dmg_state.tick = 53
	dmg_state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(dmg_state)
	assert_eq(dmg_state.bullets.rows(), [[1000, 5000, 1200, 0, 1, BattleRules.WEAPON_DAMAGE[3], 0, 0, 100]],
		"heavy bullet carries WEAPON_DAMAGE[heavy] = 40")

func test_spread_bullet_pattern() -> void:
	# Spread: interval 40, 3 bullets, SPREAD_DX 400, damage 10. Ally id 1 at (5000, 0)
	# fires at tick 33. Offsets (b - (3 - 1) / 2) * 400 = (b - 1) * 400:
	# b=0 -> -400, b=1 -> 0, b=2 -> +400, so x = 4600, 5000, 5400.
	var state := _state()
	state.weapon = BattleRules.SPREAD
	state.tick = 33
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(state)
	assert_eq(state.events.size(), 3, "one shot event per bullet")
	assert_eq(state.bullets.rows(), [
		[1000, 4600, 1200, 0, 1, 10],
		[1001, 5000, 1200, 0, 1, 10],
		[1002, 5400, 1200, 0, 1, 10],
	], "spread bullets at x-400, x, x+400, each with its own id and damage")
	for event: Dictionary in state.events:
		assert_eq(event["type"], "shot", "spread events are shots")
		assert_eq(int(event["owner"]), 1, "spread bullets belong to the ally")

func test_spread_clamped_at_track_edges() -> void:
	# Ally at x=100: 100 - 400 = -300 clamps to 0; 100 and 500 stay.
	var low := _state()
	low.weapon = BattleRules.SPREAD
	low.tick = 33
	low.allies.add(1, 100, 0, BattleRules.ALLY_HP)
	Fire.update(low)
	assert_eq(low.bullets.rows(), [
		[1000, 0, 1200, 0, 1, 10],
		[1001, 100, 1200, 0, 1, 10],
		[1002, 500, 1200, 0, 1, 10],
	], "left spread bullet clamps to x=0")
	# Ally at x=9900: 9500 and 9900 stay; 9900 + 400 = 10300 clamps to TRACK_W = 10000.
	var high := _state()
	high.weapon = BattleRules.SPREAD
	high.tick = 33
	high.allies.add(1, 9900, 0, BattleRules.ALLY_HP)
	Fire.update(high)
	assert_eq(high.bullets.rows(), [
		[1000, 9500, 1200, 0, 1, 10],
		[1001, 9900, 1200, 0, 1, 10],
		[1002, 10000, 1200, 0, 1, 10],
	], "right spread bullet clamps to TRACK_W")

func test_brute_needs_exactly_30_rifle_hits() -> void:
	# KIND_HP[BRUTE] = 300; WEAPON_DAMAGE[RIFLE] = 10; 300 / 10 = 30 hits exactly.
	# A 31st bullet must pass the dead soldier (hp <= 0 is only removed in step 10).
	var state := _state()
	_group(state, 7, 1200, [[5, 5000, 1200, BattleRules.KIND_HP[1]]], BattleRules.BRUTE)
	for i: int in range(31):
		state.bullets.add(i + 1, 5000, 1000, 1, BattleRules.WEAPON_DAMAGE[0])
	Fire.update(state)
	assert_eq(_hp(state, 0, 5), 0, "30 rifle bullets bring the brute to 0 hp")
	assert_eq(state.events.size(), 30, "exactly 30 hit events")
	assert_eq(state.bullets.size(), 1, "the 31st bullet passes the dead brute")
	assert_eq(state.bullets.id[0], 31, "the surviving bullet is the last one")

func test_brute_needs_exactly_8_heavy_hits() -> void:
	# ceil(300 / 40) = 8 heavy hits: 7 * 40 = 280 < 300 <= 320 = 8 * 40.
	# After 8 hits hp = 300 - 320 = -20; a 9th bullet passes the dead soldier.
	var state := _state()
	_group(state, 7, 1200, [[5, 5000, 1200, BattleRules.KIND_HP[1]]], BattleRules.BRUTE)
	for i: int in range(9):
		state.bullets.add(i + 1, 5000, 1000, 1, BattleRules.WEAPON_DAMAGE[3])
	Fire.update(state)
	assert_eq(_hp(state, 0, 5), -20, "8 heavy bullets leave hp = 300 - 8 * 40 = -20")
	assert_eq(state.events.size(), 8, "exactly 8 hit events")
	assert_eq(state.bullets.size(), 1, "the 9th bullet passes the dead brute")
	assert_eq(state.bullets.id[0], 9, "the surviving bullet is the last one")

func test_giant_hit_radius_is_widened() -> void:
	# Giant KIND_RADIUS = 600, so the hit radius is HIT_RADIUS + 600 = 900.
	# dx = |5900 - 5000| = 900 <= 900 hits; dx = 901 misses.
	var hit := _state()
	_group(hit, 8, 1200, [[6, 5900, 1200, BattleRules.KIND_HP[2]]], BattleRules.GIANT)
	hit.bullets.add(1, 5000, 1000, 1)
	Fire.update(hit)
	assert_eq(_hp(hit, 0, 6), BattleRules.KIND_HP[2] - 10, "giant at dx = 900 is hit")
	var miss := _state()
	_group(miss, 8, 1200, [[6, 5901, 1200, BattleRules.KIND_HP[2]]], BattleRules.GIANT)
	miss.bullets.add(1, 5000, 1000, 1)
	Fire.update(miss)
	assert_eq(_hp(miss, 0, 6), BattleRules.KIND_HP[2], "giant at dx = 901 is not hit")
	assert_eq(miss.bullets.size(), 1, "missing bullet remains")
	assert_eq(miss.events.size(), 0, "no hit event")

func test_weapon_timer_expiry_back_to_rifle() -> void:
	# weapon_ticks 1 decrements to 0, so the weapon becomes RIFLE before firing.
	# At tick 33 rapid would not fire ((33 + 7) % 16 == 8) but the rifle does
	# ((33 + 7) % 40 == 0), so the shot proves the army switched back to the rifle.
	var state := _state()
	state.weapon = BattleRules.RAPID
	state.weapon_ticks = 1
	state.tick = 33
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(state)
	assert_eq(state.weapon_ticks, 0, "timer reaches 0")
	assert_eq(state.weapon, BattleRules.RIFLE, "weapon resets to rifle")
	assert_eq(state.events.size(), 1, "the army fires with the rifle")
	assert_eq(state.bullets.rows(), [[1000, 5000, 1200, 0, 1, BattleRules.WEAPON_DAMAGE[0]]],
		"rifle bullet with rifle damage")

func test_weapon_timer_decrements_without_expiry() -> void:
	# weapon_ticks 5 decrements to 4; the weapon stays rapid. At tick 33 rapid does
	# not fire ((33 + 7) % 16 == 8), so no shot.
	var state := _state()
	state.weapon = BattleRules.RAPID
	state.weapon_ticks = 5
	state.tick = 33
	state.allies.add(1, 5000, 0, BattleRules.ALLY_HP)
	Fire.update(state)
	assert_eq(state.weapon_ticks, 4, "timer decrements by one")
	assert_eq(state.weapon, BattleRules.RAPID, "weapon unchanged while the timer runs")
	assert_eq(state.events.size(), 0, "no shot while rapid is not due")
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
	# Grunt KIND_RADIUS = 0, so the radius is exactly HIT_RADIUS = 300.
	var state := _state()
	_group(state, 3, 1200, [[2, 5000 + BattleRules.HIT_RADIUS + 1, 1200, 30]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 30, "enemy outside radius is unchanged")
	assert_eq(state.bullets.size(), 1, "missing bullet remains")
	assert_eq(state.events.size(), 0, "no hit event")

func test_hit_at_exact_hit_radius() -> void:
	var state := _state()
	_group(state, 3, 1200, [[2, 5000 + BattleRules.HIT_RADIUS, 1200, 30]])
	state.bullets.add(1, 5000, 1000, 1)
	Fire.update(state)
	assert_eq(_hp(state, 0, 2), 30 - BattleRules.WEAPON_DAMAGE[BattleRules.RIFLE],
		"enemy at exactly HIT_RADIUS is hit")

func test_bullet_expires_after_fire_range() -> void:
	# A bullet is removed when it is more than FIRE_RANGE (45000) from its spawn z:
	# z_after - z0 > 45000. With z0 = 0 and BULLET_SPEED = 1200: z_after = 45000 is
	# kept, the next step to 46200 removes it.
	var state := _state()
	state.bullets.add(1, 5000, 0, 1)
	state.bullets.z[0] = 43800
	Fire.update(state)
	assert_eq(state.bullets.z[0], 45000, "bullet reaches exactly FIRE_RANGE from spawn z")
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
