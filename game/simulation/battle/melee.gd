class_name Melee extends RefCounted
## Worker `soa-melee`: front-row pairing and attacks over struct-of-arrays Troops
## (contract "Melee", tick-order step 7, ADR-0015).
## Integers only. Pairs persist while both partners live; damage is immediate and
## processed in soldier id order across both teams.
## A soldier's identity inside this file is an army key: (army << INDEX_BITS) | index,
## where army 0 is state.allies and army k + 1 is state.groups[k].

## Attack reach from the contract: abs(dz) <= 2 * MELEE_GAP + SOLDIER_SPEED.
const REACH: int = 2 * BattleRules.MELEE_GAP + BattleRules.SOLDIER_SPEED
## Contact-line z for each side: CONTACT_Z / 2 ∓ MELEE_GAP (integer shift; z >= 0).
const CONTACT_MID: int = BattleRules.CONTACT_Z >> 1
const ALLY_FOE_Z: int = CONTACT_MID - BattleRules.MELEE_GAP
const ENEMY_FOE_Z: int = CONTACT_MID + BattleRules.MELEE_GAP
## No army exceeds ARMY_CAP/GROUP_CAP soldiers, so 16 bits hold any index.
const INDEX_BITS: int = 16
const INDEX_MASK: int = (1 << INDEX_BITS) - 1
## Sort keys pack one order into an int64: front rows by (x << 32 | id), fighters
## and engaged groups by (id << 32 | payload). Run ids stay far below 2^32.
const SORT_SHIFT: int = 32
const SORT_MASK: int = (1 << SORT_SHIFT) - 1

static func update(state: BattleState) -> void:
	# Pairs only form and fight against engaged groups; nothing to do before contact.
	var any_engaged: bool = false
	for g: EnemyGroup in state.groups:
		if g.engaged:
			any_engaged = true
			break
	if not any_engaged:
		return
	var by_id: Dictionary = _index(state)
	_hold_pairs(state, by_id)
	_pair(state, by_id)
	_attack(state, by_id)

## id -> army key for partner lookups. Pairs are mutual (both foe columns are set together and
## clear_foes resets the survivor when a partner leaves), so every looked-up partner has foe != -1:
## only paired soldiers are indexed (v7 perf). Built once per update; ids are unique within a run.
static func _index(state: BattleState) -> Dictionary:
	var by_id: Dictionary = {}
	var aid: PackedInt32Array = state.allies.id
	var afoe: PackedInt32Array = state.allies.foe
	for i: int in aid.size():
		if afoe[i] != -1:
			by_id[aid[i]] = i
	for gi: int in state.groups.size():
		var t: Troops = state.groups[gi].soldiers
		var gid: PackedInt32Array = t.id
		var gfoe: PackedInt32Array = t.foe
		var base: int = (gi + 1) << INDEX_BITS
		for i: int in gid.size():
			if gfoe[i] != -1:
				by_id[gid[i]] = base | i
	return by_id

## The army an army key points at.
static func _army(state: BattleState, key: int) -> Troops:
	var army: int = key >> INDEX_BITS
	if army == 0:
		return state.allies
	return state.groups[army - 1].soldiers

## Formation.assign_slots resets every target each tick, so live pairs re-take the
## contact line here.
static func _hold_pairs(state: BattleState, by_id: Dictionary) -> void:
	var t: Troops = state.allies
	var hp: PackedInt32Array = t.hp
	var foe: PackedInt32Array = t.foe
	for i: int in t.size():
		# _pairable is false only when the ally has a live partner in the index.
		if foe[i] == -1 or hp[i] <= 0 or _pairable(state, by_id, i):
			continue
		_target_pair(state, i, by_id[foe[i]])

static func _target_pair(state: BattleState, akey: int, ekey: int) -> void:
	var a: Troops = _army(state, akey)
	var e: Troops = _army(state, ekey)
	var ai: int = akey & INDEX_MASK
	var ei: int = ekey & INDEX_MASK
	var mid_x: int = (a.x[ai] + e.x[ei]) >> 1
	a.tx[ai] = mid_x
	a.tz[ai] = ALLY_FOE_Z
	a.layout_ver += 1
	e.tx[ei] = mid_x
	e.tz[ei] = ENEMY_FOE_Z

## Contract steps 1-5: for each engaged group in id order, pair front rows by
## (x, id) order and override the paired soldiers' movement targets.
static func _pair(state: BattleState, by_id: Dictionary) -> void:
	var ally_cols: int = state.ally_cols()
	var engaged: Array[int] = []
	for gi: int in state.groups.size():
		var g: EnemyGroup = state.groups[gi]
		if g.engaged:
			engaged.append((g.id << SORT_SHIFT) | gi)
	engaged.sort()
	for p: int in engaged:
		var gi: int = p & SORT_MASK
		var g: EnemyGroup = state.groups[gi]
		var foes: Array[int] = _front_row(state, by_id, g.soldiers, Formation.cols_for(g.soldiers.size()), gi + 1)
		var allies: Array[int] = _front_row(state, by_id, state.allies, ally_cols, 0)
		var allies_t: Troops = state.allies
		var n: int = mini(foes.size(), allies.size())
		for i: int in n:
			var akey: int = allies[i]
			var ekey: int = foes[i]
			var ai: int = akey & INDEX_MASK
			var ei: int = ekey & INDEX_MASK
			var aid: int = allies_t.id[ai]
			allies_t.foe[ai] = g.soldiers.id[ei]
			g.soldiers.foe[ei] = aid
			# The index holds paired soldiers only: add the new pair for later groups and attacks.
			by_id[aid] = akey
			by_id[g.soldiers.id[ei]] = ekey
			_target_pair(state, akey, ekey)

## Alive soldiers of the front row (slot < cols) that may pair (foe == -1, partner
## gone from the index, or partner dead), as army keys sorted by (x, id). The sort
## key packs (x, id) into one int64, so there is no per-soldier comparator.
static func _front_row(state: BattleState, by_id: Dictionary, t: Troops, cols: int, army: int) -> Array[int]:
	var hp: PackedInt32Array = t.hp
	var slot: PackedInt32Array = t.slot
	var foe: PackedInt32Array = t.foe
	var xs: PackedInt32Array = t.x
	var ids: PackedInt32Array = t.id
	var base: int = army << INDEX_BITS
	var by_key: Dictionary = {}
	for i: int in t.size():
		if hp[i] <= 0 or slot[i] >= cols:
			continue
		var f: int = foe[i]
		var ok: bool = true
		if f != -1:
			var fkey: int = by_id.get(f, -1)
			if fkey != -1:
				ok = _army(state, fkey).hp[fkey & INDEX_MASK] <= 0
		if ok:
			by_key[(xs[i] << SORT_SHIFT) | ids[i]] = base | i
	var packed: Array = by_key.keys()
	packed.sort()
	var keys: Array[int] = []
	for p: Variant in packed:
		keys.append(by_key[p])
	return keys

static func _pairable(state: BattleState, by_id: Dictionary, key: int) -> bool:
	var t: Troops = _army(state, key)
	var f: int = t.foe[key & INDEX_MASK]
	if f == -1:
		return true
	var fkey: int = by_id.get(f, -1)
	if fkey == -1:
		return true
	return _army(state, fkey).hp[fkey & INDEX_MASK] <= 0

## Contract steps 6-7: attacks in soldier id order across both teams. A soldier
## at hp <= 0 deals no damage later in the same tick; a dead partner is not hit.
## The order key packs (id, army key) into one int64. Writes go through each army
## directly, since hp/cd updates are scattered across both teams mid-loop.
static func _attack(state: BattleState, by_id: Dictionary) -> void:
	var packed: Array[int] = []
	var a: Troops = state.allies
	var aids: PackedInt32Array = a.id
	var afoe: PackedInt32Array = a.foe
	for i: int in a.size():
		if afoe[i] >= 0:
			packed.append((aids[i] << SORT_SHIFT) | i)
	for gi: int in state.groups.size():
		var t: Troops = state.groups[gi].soldiers
		var gids: PackedInt32Array = t.id
		var gfoe: PackedInt32Array = t.foe
		var base: int = (gi + 1) << INDEX_BITS
		for i: int in t.size():
			if gfoe[i] >= 0:
				packed.append((gids[i] << SORT_SHIFT) | (base | i))
	packed.sort()
	for p: int in packed:
		var key: int = p & SORT_MASK
		var s: Troops = _army(state, key)
		var si: int = key & INDEX_MASK
		if s.hp[si] <= 0:
			continue
		var fid: int = s.foe[si]
		var fkey: int = by_id.get(fid, -1)
		if fkey == -1:
			continue
		var f: Troops = _army(state, fkey)
		var fi: int = fkey & INDEX_MASK
		if f.hp[fi] <= 0:
			continue
		if s.cd[si] == 0 and absi(s.z[si] - f.z[fi]) <= REACH:
			f.hp[fi] -= _damage(s.team, s.kind[si])
			s.cd[si] = _interval(s.team, s.kind[si])
			state.emit("melee_hit", {"attacker": p >> SORT_SHIFT, "target": fid})
		elif s.cd[si] > 0:
			s.cd[si] -= 1

static func _damage(team: int, kind: int) -> int:
	return BattleRules.ALLY_DAMAGE if team == BattleRules.ALLY else BattleRules.KIND_DAMAGE[kind]

static func _interval(team: int, kind: int) -> int:
	return BattleRules.ALLY_ATTACK_INTERVAL if team == BattleRules.ALLY else BattleRules.KIND_INTERVAL[kind]