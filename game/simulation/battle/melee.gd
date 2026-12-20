class_name Melee extends RefCounted
## Worker `melee`: front-row pairing and attacks (contract "Melee", tick-order step 7).
## Integers only. Pairs persist while both partners live; damage is immediate and
## processed in soldier id order across both teams.

## Attack reach from the contract: abs(dz) <= 2 * MELEE_GAP + SOLDIER_SPEED.
const REACH: int = 2 * BattleRules.MELEE_GAP + BattleRules.SOLDIER_SPEED
## Contact-line z for each side: CONTACT_Z / 2 ∓ MELEE_GAP (integer shift; z >= 0).
const CONTACT_MID: int = BattleRules.CONTACT_Z >> 1
const ALLY_FOE_Z: int = CONTACT_MID - BattleRules.MELEE_GAP
const ENEMY_FOE_Z: int = CONTACT_MID + BattleRules.MELEE_GAP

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

## Formation.assign_slots resets every target each tick, so live pairs re-take the contact line here.
static func _hold_pairs(state: BattleState, by_id: Dictionary) -> void:
	for a: BSoldier in state.allies:
		if a.hp <= 0 or _pairable(a, by_id):
			continue
		var e: BSoldier = by_id[a.foe_id]
		_target_pair(a, e)

static func _target_pair(a: BSoldier, e: BSoldier) -> void:
	var mid_x: int = (a.x + e.x) >> 1
	a.tx = mid_x
	a.tz = ALLY_FOE_Z
	e.tx = mid_x
	e.tz = ENEMY_FOE_Z

## id -> soldier over allies and all group soldiers, for partner lookups.
static func _index(state: BattleState) -> Dictionary:
	var by_id: Dictionary = {}
	for s: BSoldier in state.allies:
		by_id[s.id] = s
	for g: EnemyGroup in state.groups:
		for s: BSoldier in g.soldiers:
			by_id[s.id] = s
	return by_id

## Contract steps 1-5: for each engaged group in id order, pair front rows by
## (x, id) order and override the paired soldiers' movement targets.
static func _pair(state: BattleState, by_id: Dictionary) -> void:
	var ally_cols: int = Formation.cols_for(state.allies.size())
	var engaged: Array[EnemyGroup] = []
	for g: EnemyGroup in state.groups:
		if g.engaged:
			engaged.append(g)
	engaged.sort_custom(func(a: EnemyGroup, b: EnemyGroup) -> bool: return a.id < b.id)
	for g: EnemyGroup in engaged:
		var foes: Array[BSoldier] = _front_row(g.soldiers, Formation.cols_for(g.soldiers.size()), by_id)
		var allies: Array[BSoldier] = _front_row(state.allies, ally_cols, by_id)
		var n: int = mini(foes.size(), allies.size())
		for i: int in n:
			var a: BSoldier = allies[i]
			var e: BSoldier = foes[i]
			a.foe_id = e.id
			e.foe_id = a.id
			_target_pair(a, e)

## Alive soldiers of the front row (slot < cols) that may pair (foe_id == -1 or
## partner died), sorted by (x, id).
static func _front_row(soldiers: Array[BSoldier], cols: int, by_id: Dictionary) -> Array[BSoldier]:
	var row: Array[BSoldier] = []
	for s: BSoldier in soldiers:
		if s.hp > 0 and s.slot < cols and _pairable(s, by_id):
			row.append(s)
	row.sort_custom(func(a: BSoldier, b: BSoldier) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.id < b.id)
	return row

static func _pairable(s: BSoldier, by_id: Dictionary) -> bool:
	if s.foe_id == -1:
		return true
	var foe: BSoldier = by_id.get(s.foe_id)
	if foe == null:
		return true
	return foe.hp <= 0

## Contract steps 6-7: attacks in soldier id order across both teams. A soldier
## at hp <= 0 deals no damage later in the same tick; a dead partner is not hit.
static func _attack(state: BattleState, by_id: Dictionary) -> void:
	var fighters: Array[BSoldier] = []
	for s: BSoldier in state.allies:
		if s.foe_id >= 0:
			fighters.append(s)
	for g: EnemyGroup in state.groups:
		for s: BSoldier in g.soldiers:
			if s.foe_id >= 0:
				fighters.append(s)
	fighters.sort_custom(func(a: BSoldier, b: BSoldier) -> bool: return a.id < b.id)
	for s: BSoldier in fighters:
		if s.hp <= 0:
			continue
		var foe: BSoldier = by_id.get(s.foe_id)
		if foe == null or foe.hp <= 0:
			continue
		if s.cd == 0 and absi(s.z - foe.z) <= REACH:
			foe.hp -= _damage(s.team)
			s.cd = _interval(s.team)
			state.emit("melee_hit", {"attacker": s.id, "target": foe.id})
		elif s.cd > 0:
			s.cd -= 1

static func _damage(team: int) -> int:
	return BattleRules.ALLY_DAMAGE if team == BattleRules.ALLY else BattleRules.ENEMY_DAMAGE

static func _interval(team: int) -> int:
	return BattleRules.ALLY_ATTACK_INTERVAL if team == BattleRules.ALLY else BattleRules.ENEMY_ATTACK_INTERVAL