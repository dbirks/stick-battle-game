class_name Formation extends RefCounted
## Worker `formation`: squad movement, enemy march, slots, soldier movement (contract "Formation").

static func _ceil_sqrt(value: int) -> int:
	var c: int = 1
	while c * c < value:
		c += 1
	return c

static func cols_for(n: int) -> int:
	if n <= 0:
		return 1
	var value: int = n * 3 / 2
	return clampi(_ceil_sqrt(value), 1, BattleRules.MAX_COLS)

## (off_x, row * SPACING) for slot i of n soldiers.
static func slot_offset(i: int, n: int) -> Vector2i:
	var cols: int = cols_for(n)
	var row: int = i / cols
	var col: int = i % cols
	var off_x: int
	if 2 * col < cols - 1:
		off_x = -(((cols - 1) - 2 * col) * BattleRules.HALF_SPACING)
	else:
		off_x = (2 * col - (cols - 1)) * BattleRules.HALF_SPACING
	return Vector2i(off_x, row * BattleRules.SPACING)

static func move_squad(state: BattleState) -> void:
	if state.target_x != -1:
		if state.target_x > state.squad_x:
			state.squad_x += mini(BattleRules.SQUAD_SPEED, state.target_x - state.squad_x)
		elif state.target_x < state.squad_x:
			state.squad_x -= mini(BattleRules.SQUAD_SPEED, state.squad_x - state.target_x)
	var half_w: int = (cols_for(state.allies.size()) - 1) * BattleRules.HALF_SPACING
	if 2 * half_w > BattleRules.TRACK_W:
		state.squad_x = BattleRules.TRACK_W / 2
	else:
		state.squad_x = clampi(state.squad_x, half_w, BattleRules.TRACK_W - half_w)

static func march_groups(state: BattleState) -> void:
	for g: EnemyGroup in state.groups:
		var g_half: int = (cols_for(g.soldiers.size()) - 1) * BattleRules.HALF_SPACING
		g.x = BattleRules.TRACK_W / 2 if 2 * g_half > BattleRules.TRACK_W else clampi(g.x, g_half, BattleRules.TRACK_W - g_half)
		if g.engaged:
			continue
		g.z -= g.speed
		if g.z <= BattleRules.CONTACT_Z:
			g.z = BattleRules.CONTACT_Z
			g.engaged = true
			state.emit("engage", {"group": g.id})

static func _soldier_before(a: BSoldier, b: BSoldier) -> bool:
	if a.slot == b.slot:
		return a.id < b.id
	return a.slot < b.slot

static func _sort_soldiers(soldiers: Array[BSoldier]) -> void:
	soldiers.sort_custom(_soldier_before)

static func assign_slots(state: BattleState) -> void:
	_sort_soldiers(state.allies)
	var ally_count: int = state.allies.size()
	for i: int in ally_count:
		var s: BSoldier = state.allies[i]
		s.slot = i
		var off: Vector2i = slot_offset(i, ally_count)
		s.tx = state.squad_x + off.x
		s.tz = BattleRules.ALLY_FRONT_Z - off.y
	for g: EnemyGroup in state.groups:
		_sort_soldiers(g.soldiers)
		var count: int = g.soldiers.size()
		for i: int in count:
			var s: BSoldier = g.soldiers[i]
			s.slot = i
			var off: Vector2i = slot_offset(i, count)
			s.tx = g.x + off.x
			s.tz = g.z + off.y

static func _move_axis(value: int, target: int) -> int:
	if target > value:
		return value + mini(BattleRules.SOLDIER_SPEED, target - value)
	if target < value:
		return value - mini(BattleRules.SOLDIER_SPEED, value - target)
	return value

static func _move_soldier(s: BSoldier) -> void:
	s.x = _move_axis(s.x, s.tx)
	s.z = _move_axis(s.z, s.tz)

static func move_soldiers(state: BattleState) -> void:
	for s: BSoldier in state.allies:
		_move_soldier(s)
	for g: EnemyGroup in state.groups:
		for s: BSoldier in g.soldiers:
			_move_soldier(s)
