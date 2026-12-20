extends GdTest
## Deterministic gate arithmetic, crossing, membership and event tests.

func _make_state(ally_count: int = 5) -> BattleState:
	var state: BattleState = BattleState.new()
	state.rng = Xorshift32.new(7)
	state.squad_x = BattleRules.START_X
	for i: int in ally_count:
		var soldier: BSoldier = BSoldier.new(state.new_id(), BattleRules.ALLY,
			state.squad_x, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
		soldier.slot = i
		state.allies.append(soldier)
	return state

func _add_group(state: BattleState, count: int, x: int, z: int) -> EnemyGroup:
	var group: EnemyGroup = EnemyGroup.new(state.new_id(), x, z, 0, 0)
	for i: int in count:
		var soldier: BSoldier = BSoldier.new(state.new_id(), BattleRules.ENEMY,
			x, z, BattleRules.ENEMY_HP, group.id)
		soldier.slot = i
		group.soldiers.append(soldier)
	state.groups.append(group)
	return group

func _add_strip(state: BattleState, z: int, specs: Array) -> GateStrip:
	var strip: GateStrip = GateStrip.make(state.new_id(), z, 0, specs)
	state.strips.append(strip)
	return strip

func _events(state: BattleState, type: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in state.events:
		if String(event.get("type", "")) == type:
			result.append(event)
	return result

func _ally_count_after(count: int, x: int, specs: Array) -> int:
	var state: BattleState = _make_state(count)
	state.squad_x = x
	_add_strip(state, 50, specs)
	Gates.update(state)
	return state.allies.size()

func test_apply_op_math() -> void:
	assert_eq(Gates.apply_op(5, "add", 12, BattleRules.ARMY_CAP), 17, "add")
	assert_eq(Gates.apply_op(5, "sub", 8, BattleRules.ARMY_CAP), 0, "sub floor")
	assert_eq(Gates.apply_op(200, "mul", 2, BattleRules.ARMY_CAP), BattleRules.ARMY_CAP, "multiply cap")
	assert_eq(Gates.apply_op(7, "div", 2, BattleRules.ARMY_CAP), 3, "divide floor")
	assert_eq(Gates.apply_op(0, "div", 2, BattleRules.ARMY_CAP), 0, "divide zero")

func test_ally_multiply_crosses_once() -> void:
	var state: BattleState = _make_state(10)
	state.squad_x = 2500
	var strip: GateStrip = _add_strip(state, 50, [["mul", 2], ["add", 12]])
	Gates.update(state)
	assert_eq(state.allies.size(), 20, "10 x2")
	assert_eq(strip.z, 0, "strip movement")
	assert_true(strip.ally_crossed, "ally crossing marked")
	var gates: Array[Dictionary] = _events(state, "gate")
	assert_eq(gates.size(), 1, "one ally gate event")
	assert_eq(gates[0]["before"], 10, "gate before")
	assert_eq(gates[0]["after"], 20, "gate after")
	for i: int in 8:
		Gates.update(state)
	assert_eq(state.allies.size(), 20, "no repeated ally gate")
	assert_eq(_events(state, "gate").size(), 1, "no repeated gate event")

func test_enemy_divide_crosses_once() -> void:
	var state: BattleState = _make_state(5)
	state.squad_x = 7500
	var group: EnemyGroup = _add_group(state, 40, 2500, -1000)
	_add_strip(state, 50, [["div", 2], ["add", 12]])
	Gates.update(state)
	assert_eq(group.soldiers.size(), 20, "40 /2")
	for i: int in 6:
		Gates.update(state)
	assert_eq(group.soldiers.size(), 20, "no repeated enemy gate")
	var enemy_gates: Array[Dictionary] = []
	for event: Dictionary in _events(state, "gate"):
		if int(event["team"]) == BattleRules.ENEMY:
			enemy_gates.append(event)
	assert_eq(enemy_gates.size(), 1, "one enemy gate event")

func test_fairness_examples_and_caps() -> void:
	assert_eq(_ally_count_after(5, 2500, [["add", 12], ["mul", 2]]), 17, "5 +12")
	assert_eq(_ally_count_after(5, 7500, [["add", 12], ["mul", 2]]), 10, "5 x2")
	assert_eq(_ally_count_after(20, 2500, [["add", 12], ["mul", 2]]), 32, "20 +12")
	assert_eq(_ally_count_after(20, 7500, [["add", 12], ["mul", 2]]), 40, "20 x2")
	assert_eq(_ally_count_after(7, 2500, [["div", 2], ["add", 12]]), 3, "7 /2")
	assert_eq(_ally_count_after(200, 2500, [["mul", 2], ["add", 12]]), BattleRules.ARMY_CAP, "ally cap")
	var state: BattleState = _make_state(5)
	state.squad_x = 7500
	var group: EnemyGroup = _add_group(state, 100, 2500, -1000)
	_add_strip(state, 50, [["mul", 2], ["add", 12]])
	Gates.update(state)
	assert_eq(group.soldiers.size(), BattleRules.GROUP_CAP, "enemy cap")

func test_panel_edge_and_squad_change() -> void:
	var edge_state: BattleState = _make_state(20)
	edge_state.squad_x = BattleRules.TRACK_W
	_add_strip(edge_state, 50, [["add", 12], ["mul", 2]])
	Gates.update(edge_state)
	assert_eq(edge_state.allies.size(), 40, "track edge uses last panel")
	var state: BattleState = _make_state(10)
	state.squad_x = 2500
	_add_strip(state, 50, [["mul", 2], ["add", 12]])
	Gates.update(state)
	state.squad_x = 7500
	for i: int in 5:
		Gates.update(state)
	assert_eq(state.allies.size(), 20, "squad movement does not retrigger")
	assert_eq(_events(state, "gate").size(), 1, "one gate after squad movement")

func test_group_ahead_is_premarked() -> void:
	var state: BattleState = _make_state(5)
	state.squad_x = 7500
	var group: EnemyGroup = _add_group(state, 7, 2500, -100)
	var strip: GateStrip = _add_strip(state, 50, [["div", 2], ["add", 12]])
	Gates.on_strip_spawned(state, strip)
	assert_eq(strip.crossed.size(), 1, "ahead group marked")
	assert_eq(strip.crossed[0], group.id, "ahead group id")
	Gates.update(state)
	assert_eq(group.soldiers.size(), 7, "premarked group unchanged")
	var enemy_gates: Array[Dictionary] = []
	for event: Dictionary in _events(state, "gate"):
		if int(event["team"]) == BattleRules.ENEMY:
			enemy_gates.append(event)
	assert_eq(enemy_gates.size(), 0, "no gate for premarked group")

func test_new_soldiers_and_highest_slot_losses() -> void:
	var state: BattleState = _make_state(3)
	state.squad_x = 2500
	var old_ids: Dictionary = {}
	for soldier: BSoldier in state.allies:
		old_ids[soldier.id] = true
	_add_strip(state, 50, [["add", 12], ["mul", 2]])
	Gates.update(state)
	assert_eq(state.allies.size(), 15, "added soldier count")
	var ids: Dictionary = {}
	for i: int in state.allies.size():
		var soldier: BSoldier = state.allies[i]
		assert_eq(soldier.slot, i, "compact slots")
		assert_eq(soldier.hp, BattleRules.ALLY_HP, "full hp")
		assert_true(not ids.has(soldier.id), "unique soldier id")
		ids[soldier.id] = true
	assert_eq(ids.size(), 15, "all ids retained")
	var removing: BattleState = _make_state(10)
	removing.squad_x = 2500
	var removed_ids: Dictionary = {}
	for i: int in range(7, 10):
		removed_ids[removing.allies[i].id] = true
	_add_strip(removing, 50, [["sub", 3], ["mul", 2]])
	Gates.update(removing)
	assert_eq(removing.allies.size(), 7, "removed soldier count")
	var losses: Array[Dictionary] = _events(removing, "gate_loss")
	assert_eq(losses.size(), 3, "one loss event per removed soldier")
	for event: Dictionary in losses:
		assert_true(removed_ids.has(int(event["id"])), "highest slots removed")
	assert_eq(removing.ally_losses, 0, "gate losses are not deaths")

func test_zero_counts_destroy_or_defeat() -> void:
	var allies: BattleState = _make_state(5)
	allies.squad_x = 2500
	_add_strip(allies, 50, [["sub", 8], ["add", 12]])
	Gates.update(allies)
	assert_eq(allies.allies.size(), 0, "ally subtraction floors at zero")
	assert_eq(allies.phase, "defeat", "empty allies defeat")
	assert_eq(allies.ally_losses, 0, "ally gate losses are not deaths")
	assert_eq(_events(allies, "defeat").size(), 1, "defeat event")
	var enemies: BattleState = _make_state(5)
	enemies.squad_x = 2500
	_add_group(enemies, 3, 7500, -1000)
	_add_strip(enemies, 50, [["add", 12], ["sub", 8]])
	Gates.update(enemies)
	assert_eq(enemies.groups.size(), 0, "empty enemy group removed")
	assert_eq(_events(enemies, "group_destroyed").size(), 1, "group destroyed event")
	assert_eq(_events(enemies, "gate_loss").size(), 3, "enemy gate losses")

func test_strip_despawns_below_limit() -> void:
	var state: BattleState = _make_state(5)
	state.squad_x = 2500
	var strip: GateStrip = _add_strip(state, BattleRules.DESPAWN_Z + 50, [["add", 1], ["add", 1]])
	Gates.update(state)
	assert_eq(state.strips.size(), 1, "strip retained at despawn boundary")
	assert_eq(strip.z, BattleRules.DESPAWN_Z, "boundary z")
	Gates.update(state)
	assert_eq(state.strips.size(), 0, "strip removed below boundary")
