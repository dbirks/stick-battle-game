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

## (off_x, row * SPACING * size) for slot i of n soldiers.
static func slot_offset(i: int, n: int, size: int = 1) -> Vector2i:
	var cols: int = cols_for(n)
	var row: int = i / cols
	var col: int = i % cols
	var half_spacing: int = BattleRules.HALF_SPACING * size
	var spacing: int = BattleRules.SPACING * size
	var off_x: int
	if 2 * col < cols - 1:
		off_x = -(((cols - 1) - 2 * col) * half_spacing)
	else:
		off_x = (2 * col - (cols - 1)) * half_spacing
	return Vector2i(off_x, row * spacing)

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
		var g_half: int = (cols_for(g.soldiers.size()) - 1) * BattleRules.HALF_SPACING * BattleRules.KIND_SIZE[g.kind]
		g.x = BattleRules.TRACK_W / 2 if 2 * g_half > BattleRules.TRACK_W else clampi(g.x, g_half, BattleRules.TRACK_W - g_half)
		if g.engaged:
			continue
		g.z -= g.speed
		if g.z <= BattleRules.CONTACT_Z:
			g.z = BattleRules.CONTACT_Z
			g.engaged = true
			state.emit("engage", {"group": g.id})

## Every mutation keeps each army in slot order (remove_dead and gate losses keep order, gate gains
## append), so re-slotting is a renumbering by index with no sort. Hot path: no per-soldier calls.
static func assign_slots(state: BattleState) -> void:
	_assign(state.allies, state.squad_x, BattleRules.ALLY_FRONT_Z, -1, 1)
	for g: EnemyGroup in state.groups:
		_assign(g.soldiers, g.x, g.z, 1, BattleRules.KIND_SIZE[g.kind])

static func _assign(t: Troops, center_x: int, front_z: int, z_sign: int, size: int) -> void:
	var n: int = t.size()
	var cols: int = cols_for(n)
	var hs: int = BattleRules.HALF_SPACING * size
	var sp: int = BattleRules.SPACING * size
	var slots: PackedInt32Array = t.slot
	var txs: PackedInt32Array = t.tx
	var tzs: PackedInt32Array = t.tz
	for i: int in n:
		slots[i] = i
		var col: int = i % cols
		var d: int = 2 * col - (cols - 1)
		txs[i] = center_x + (d * hs if d >= 0 else -((-d) * hs))
		tzs[i] = front_z + z_sign * (i / cols) * sp
	t.slot = slots
	t.tx = txs
	t.tz = tzs

static func move_soldiers(state: BattleState) -> void:
	_move_all(state.allies)
	for g: EnemyGroup in state.groups:
		_move_all(g.soldiers)

static func _move_all(t: Troops) -> void:
	var v: int = BattleRules.SOLDIER_SPEED
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var txs: PackedInt32Array = t.tx
	var tzs: PackedInt32Array = t.tz
	var n: int = t.size()
	for i: int in n:
		var dx: int = txs[i] - xs[i]
		if dx > v: dx = v
		elif dx < -v: dx = -v
		xs[i] += dx
		var dz: int = tzs[i] - zs[i]
		if dz > v: dz = v
		elif dz < -v: dz = -v
		zs[i] += dz
	t.x = xs
	t.z = zs
