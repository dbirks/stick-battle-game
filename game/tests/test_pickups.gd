extends GdTest
## Deterministic pickup movement, front-row collection, events and weapon tests.

func _state(ally_x: int = 5000) -> BattleState:
	var state: BattleState = BattleState.new()
	state.allies.add(1, ally_x, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
	return state

func _pickup(p_id: int, p_z: int, p_weapon: int = BattleRules.RAPID) -> Pickup:
	# Center x = 5000 and PICKUP_W = 2400 give [5000 - 1200, 5000 + 1200)
	# = [3800, 6200), which lets the tests exercise both exact boundaries.
	return Pickup.new(p_id, p_z, 5000, p_weapon)

func test_pickup_moves_before_reaching_ally_line() -> void:
	var state: BattleState = _state()
	var pickup: Pickup = _pickup(10, BattleRules.GATE_SPEED + 1)
	state.pickups.append(pickup)
	Pickups.update(state)
	assert_eq(pickup.z, 1, "90 units of movement leaves z = 91 - 90 = 1")
	assert_eq(state.pickups.size(), 1, "pickup above the ally line remains")
	assert_eq(state.events.size(), 0, "no resolution event before reaching z = 0")
	assert_eq(state.weapon, BattleRules.RIFLE, "weapon unchanged while pickup is approaching")
	assert_eq(state.weapon_ticks, 0, "timer unchanged while pickup is approaching")

func test_front_row_ally_at_x0_takes_pickup() -> void:
	var state: BattleState = _state(3800)
	state.tick = 7
	state.pickups.append(_pickup(10, BattleRules.GATE_SPEED, BattleRules.RAPID))
	Pickups.update(state)
	assert_eq(state.weapon, BattleRules.RAPID, "taken pickup sets the weapon")
	assert_eq(state.weapon_ticks, BattleRules.WEAPON_TICKS, "taken pickup sets timer to 900")
	assert_eq(state.pickups.size(), 0, "taken pickup is removed")
	assert_eq(state.events, [{"type": "pickup", "tick": 7, "id": 10,
		"weapon": BattleRules.RAPID, "taken": true}], "exact taken event")

func test_x1_is_exclusive_and_missed_pickup_is_removed() -> void:
	var state: BattleState = _state(6200)
	state.weapon = BattleRules.HEAVY
	state.weapon_ticks = 123
	state.pickups.append(_pickup(11, BattleRules.GATE_SPEED, BattleRules.SPREAD))
	Pickups.update(state)
	assert_eq(state.weapon, BattleRules.HEAVY, "miss does not replace the current weapon")
	assert_eq(state.weapon_ticks, 123, "miss does not restart the timer")
	assert_eq(state.pickups.size(), 0, "missed pickup is removed too")
	assert_eq(state.events, [{"type": "pickup", "tick": 0, "id": 11,
		"weapon": BattleRules.SPREAD, "taken": false}], "exact missed event")

func test_back_row_ally_inside_lane_does_not_take_pickup() -> void:
	var state: BattleState = BattleState.new()
	for i: int in 5:
		# cols_for(5) = ceil_sqrt(5 * 3 / 2) = ceil_sqrt(7) = 3.
		# Slots 0..2 are front row at x = 0; slots 3..4 are back row at x = 5000.
		state.allies.add(i + 1, 5000 if i >= 3 else 0, BattleRules.ALLY_FRONT_Z,
			BattleRules.ALLY_HP)
	state.pickups.append(_pickup(12, BattleRules.GATE_SPEED, BattleRules.HEAVY))
	Pickups.update(state)
	assert_eq(state.weapon, BattleRules.RIFLE, "back-row overlap does not take the pickup")
	assert_eq(state.weapon_ticks, 0, "back-row overlap leaves the timer at zero")
	assert_eq(state.pickups.size(), 0, "pickup is removed after the miss")
	assert_eq(state.events.size(), 1, "one missed event")
	assert_eq(state.events[0]["taken"], false, "back-row overlap event is a miss")

func test_second_pickup_replaces_weapon_and_restarts_timer() -> void:
	var state: BattleState = _state()
	state.pickups.append(_pickup(20, BattleRules.GATE_SPEED, BattleRules.RAPID))
	Pickups.update(state)
	assert_eq(state.weapon, BattleRules.RAPID, "first pickup equipped")
	state.weapon_ticks = 37
	state.events = []
	state.tick = 1
	state.pickups.append(_pickup(21, BattleRules.GATE_SPEED, BattleRules.HEAVY))
	Pickups.update(state)
	assert_eq(state.weapon, BattleRules.HEAVY, "second pickup replaces rapid with heavy")
	assert_eq(state.weapon_ticks, 900, "second pickup restarts the timer from 37 to 900")
	assert_eq(state.pickups.size(), 0, "both resolved pickups are gone")
	assert_eq(state.events, [{"type": "pickup", "tick": 1, "id": 21,
		"weapon": BattleRules.HEAVY, "taken": true}], "second pickup emits its own event")
