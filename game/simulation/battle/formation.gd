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
	var speed: int = BattleRules.FRENZY_SQUAD_SPEED if state.frenzy_ticks > 0 else BattleRules.SQUAD_SPEED
	if state.target_x != -1:
		if state.target_x > state.squad_x:
			state.squad_x += mini(speed, state.target_x - state.squad_x)
		elif state.target_x < state.squad_x:
			state.squad_x -= mini(speed, state.squad_x - state.target_x)
	var half_w: int = state.ally_half_w()
	var lo: int = 0
	var hi: int = BattleRules.TRACK_W
	if state.branch != -1:
		# ADR-0023: the army stays on its branch road.
		var span: Vector2i = BattleState.branch_span(state.branch, state.branch_k)
		lo = span.x
		hi = span.y
	if 2 * half_w > hi - lo:
		state.squad_x = (lo + hi) / 2
	else:
		state.squad_x = clampi(state.squad_x, lo + half_w, hi - half_w)

static func march_groups(state: BattleState) -> void:
	# ADR-0022: the earliest group already engaged hosts blitz merges (groups are in id order).
	var host: EnemyGroup = null
	for g: EnemyGroup in state.groups:
		if g.engaged:
			host = g
			break
	var joins: Array = []
	for g: EnemyGroup in state.groups:
		if g.kind == BattleRules.GUNNER:
			# ADR-0021: gunners march to GUNNER_STAND_Z, never engage, and there drift toward a post
			# GUNNER_OFFSET to their own side of the squad (the x clamp keeps them on the track).
			if g.z > BattleRules.GUNNER_STAND_Z:
				g.z = maxi(g.z - g.speed, BattleRules.GUNNER_STAND_Z)
			else:
				var post: int = state.squad_x + (BattleRules.GUNNER_OFFSET if g.x >= state.squad_x else -BattleRules.GUNNER_OFFSET)
				g.x += clampi(post - g.x, -BattleRules.GUNNER_DRIFT, BattleRules.GUNNER_DRIFT)
			_clamp_group_x(g)
			continue
		if g.kind == BattleRules.BOMBER:
			# ADR-0023: bombers charge the army: steer at squad_x, blow up on contact, never engage.
			g.x += clampi(state.squad_x - g.x, -BattleRules.BOMBER_STEER, BattleRules.BOMBER_STEER)
			_clamp_group_x(g)
			g.z -= g.speed
			if g.z <= BattleRules.CONTACT_Z:
				g.z = BattleRules.CONTACT_Z
				Clash.blast(state, g)
			continue
		if state.blitz and not g.engaged and g.z <= BattleRules.TRACK_START_Z and g.z > BattleRules.TRACK_STOP_Z:
			_evade(state, g)
		elif state.blitz and g.engaged:  # v7 review: every engaged group (shield walls, bosses too) closes in
			g.x += clampi(state.squad_x - g.x, -BattleRules.CLOSE_SPEED, BattleRules.CLOSE_SPEED)
		_clamp_group_x(g)
		if g.engaged:
			continue
		g.z -= g.speed
		if g.z <= BattleRules.CONTACT_Z:
			g.z = BattleRules.CONTACT_Z
			g.engaged = true
			if state.blitz and host != null:
				# ADR-0022: a horde that reaches a clash joins it: one group, one count, one callout.
				joins.append([host, g])
			else:
				if host == null:
					host = g
				state.emit("engage", {"group": g.id})
	if joins.is_empty():
		return
	for pair: Array in joins:
		Clash.merge(state, pair[0] as EnemyGroup, pair[1] as EnemyGroup)
	var kept: Array[EnemyGroup] = []
	for g: EnemyGroup in state.groups:
		var gone: bool = false
		for pair: Array in joins:
			if pair[1] == g:
				gone = true
				break
		if not gone:
			kept.append(g)
	state.groups = kept

## ADR-0021 evasion: a group inside the army's fire lanes (closer in x than the two half-widths
## plus EVADE_MARGIN) slides out toward the nearer side that has room, at most KIND_TRACK_SPEED
## per tick. Standing still lets enemies through; chasing and herding them is the play.
static func _evade(state: BattleState, g: EnemyGroup) -> void:
	var ts: int = BattleRules.KIND_TRACK_SPEED[g.kind]
	if ts <= 0:
		return
	var a_half: int = state.ally_half_w()
	var g_half: int = (cols_for(g.soldiers.size()) - 1) * BattleRules.HALF_SPACING * BattleRules.KIND_SIZE[g.kind]
	var clear: int = a_half + g_half + BattleRules.EVADE_MARGIN
	var dx: int = g.x - state.squad_x
	if absi(dx) >= clear:
		return
	var right: int = state.squad_x + clear
	var left: int = state.squad_x - clear
	var right_ok: bool = right <= BattleRules.TRACK_W - g_half
	var left_ok: bool = left >= g_half
	# Own side only: a group whose side runs out of track hugs that wall rather than
	# marching across the army's whole fire zone (implementation review 2026-12-23).
	var target: int
	if dx >= 0:
		target = right if right_ok else BattleRules.TRACK_W - g_half
	else:
		target = left if left_ok else g_half
	g.x += clampi(target - g.x, -ts, ts)

static func _clamp_group_x(g: EnemyGroup) -> void:
	var g_half: int = (cols_for(g.soldiers.size()) - 1) * BattleRules.HALF_SPACING * BattleRules.KIND_SIZE[g.kind]
	g.x = BattleRules.TRACK_W / 2 if 2 * g_half > BattleRules.TRACK_W else clampi(g.x, g_half, BattleRules.TRACK_W - g_half)

## Every mutation keeps each army in slot order (remove_dead and gate losses keep order, gate gains
## append), so re-slotting is a renumbering by index with no sort. Hot path: no per-soldier calls.
static func assign_slots(state: BattleState) -> void:
	var a: Troops = state.allies
	var cols: int = state.ally_cols()
	var hs: int = state.ally_col_sp() / 2
	var sp: int = state.ally_row_sp()
	var key := PackedInt32Array([a.layout_ver, a.size(), cols, state.squad_x, hs, sp])
	if key != a.layout_key:
		# Perf: an unchanged layout (same soldiers, columns, spacing and squad_x) gives the same targets.
		_assign(a, state.squad_x, BattleRules.ALLY_FRONT_Z, -1, 1, cols, hs, sp)
		a.layout_key = key
	for g: EnemyGroup in state.groups:
		_assign(g.soldiers, g.x, g.z, 1, BattleRules.KIND_SIZE[g.kind])

static func _assign(t: Troops, center_x: int, front_z: int, z_sign: int, size: int, p_cols: int = -1,
		p_hs: int = -1, p_sp: int = -1) -> void:
	var n: int = t.size()
	var cols: int = cols_for(n) if p_cols < 0 else p_cols
	var hs: int = BattleRules.HALF_SPACING * size if p_hs < 0 else p_hs
	var sp: int = BattleRules.SPACING * size if p_sp < 0 else p_sp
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
	if state.blitz:
		# ADR-0023 flowing columns: back rows step sideways slower, so the army streams when it steers.
		_move_flow(state.allies, state.ally_cols())
		for g: EnemyGroup in state.groups:
			_move_all(g.soldiers)
		return
	_move_all(state.allies)
	for g: EnemyGroup in state.groups:
		_move_all(g.soldiers)

static func _move_flow(t: Troops, cols: int) -> void:
	var v: int = BattleRules.SOLDIER_SPEED
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var txs: PackedInt32Array = t.tx
	var tzs: PackedInt32Array = t.tz
	var n: int = t.size()
	for i: int in n:
		var dx: int = txs[i] - xs[i]
		var dz: int = tzs[i] - zs[i]
		if dx == 0 and dz == 0:
			continue  # settled: no writes
		if dx != 0:
			var lat: int = maxi(BattleRules.FLOW_MIN, v - (i / cols) * BattleRules.FLOW_DROP)
			if dx > lat: dx = lat
			elif dx < -lat: dx = -lat
			xs[i] += dx
		if dz > v: dz = v
		elif dz < -v: dz = -v
		zs[i] += dz
	t.x = xs
	t.z = zs

static func _move_all(t: Troops) -> void:
	var v: int = BattleRules.SOLDIER_SPEED
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var txs: PackedInt32Array = t.tx
	var tzs: PackedInt32Array = t.tz
	var n: int = t.size()
	var moved: bool = false
	for i: int in n:
		var dx: int = txs[i] - xs[i]
		var dz: int = tzs[i] - zs[i]
		if dx == 0 and dz == 0:
			continue  # settled: no writes
		moved = true
		if dx > v: dx = v
		elif dx < -v: dx = -v
		xs[i] += dx
		if dz > v: dz = v
		elif dz < -v: dz = -v
		zs[i] += dz
	if moved:
		t.x = xs
		t.z = zs
