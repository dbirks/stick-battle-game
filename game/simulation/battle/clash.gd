class_name Clash extends RefCounted
## ADR-0022 Crossroads (blitz only): whole-army clash attrition and horde merging.
## Integers only; pools are centi-hp and their remainders carry in BattleState.

## Tick-order step 7b (after Melee): while any group is engaged, every ally and every engaged
## enemy soldier adds to its side's pool; the ally pool damages engaged groups in id order and
## the enemy pool damages allies, each front-first (slot order). Dead soldiers leave in remove_dead.
static func update(state: BattleState) -> void:
	if not state.blitz:
		return
	var engaged: Array[EnemyGroup] = []
	for g: EnemyGroup in state.groups:
		if g.engaged:
			engaged.append(g)
	if engaged.is_empty() or state.allies.is_empty():
		state.clash_ally_pool = 0
		state.clash_enemy_pool = 0
		return
	var per: int = BattleRules.CLASH_ALLY
	if state.frenzy_ticks > 0:
		per = per * 3 / 2
	state.clash_ally_pool += _alive(state.allies) * per
	for g: EnemyGroup in engaged:
		var hp: PackedInt32Array = g.soldiers.hp
		var kinds: PackedInt32Array = g.soldiers.kind
		for i: int in hp.size():
			if hp[i] > 0:
				state.clash_enemy_pool += BattleRules.KIND_CLASH[kinds[i]]
	# Groups are kept in id order (spawn order; merges keep the host), so this is id order.
	for g: EnemyGroup in engaged:
		state.clash_ally_pool = _apply(g.soldiers, state.clash_ally_pool)
		if state.clash_ally_pool < 100:
			break
	state.clash_enemy_pool = _apply(state.allies, state.clash_enemy_pool)
	# A pool that outlived every target does not carry into the next fight.
	if state.clash_ally_pool >= 100:
		state.clash_ally_pool = 0
	if state.clash_enemy_pool >= 100 and _alive(state.allies) == 0:
		state.clash_enemy_pool = 0

static func _alive(t: Troops) -> int:
	var n: int = 0
	for v: int in t.hp:
		if v > 0:
			n += 1
	return n

## Spends pool (centi-hp) on t's living soldiers in index order; returns the remainder.
static func _apply(t: Troops, pool: int) -> int:
	if pool < 100:
		return pool
	var hp: PackedInt32Array = t.hp
	for i: int in hp.size():
		if hp[i] <= 0:
			continue
		var dmg: int = mini(pool / 100, hp[i])
		hp[i] -= dmg
		pool -= dmg * 100
		if pool < 100:
			break
	t.hp = hp
	return pool

## ADR-0023 bomber blast: every living bomber of g hits the allies with |x - its x| <= BOMB_R and
## z >= ALLY_FRONT_Z - BOMB_DEPTH for BOMB_DMG, then dies (removed in remove_dead with a kill event).
static func blast(state: BattleState, g: EnemyGroup) -> void:
	var b: Troops = g.soldiers
	var a: Troops = state.allies
	var ahp: PackedInt32Array = a.hp
	var axs: PackedInt32Array = a.x
	var azs: PackedInt32Array = a.z
	var bhp: PackedInt32Array = b.hp
	var hits: int = 0
	for k: int in bhp.size():
		if bhp[k] <= 0 or b.kind[k] != BattleRules.BOMBER:
			continue
		var bx: int = b.x[k]
		for i: int in ahp.size():
			if ahp[i] > 0 and absi(axs[i] - bx) <= BattleRules.BOMB_R \
					and azs[i] >= BattleRules.ALLY_FRONT_Z - BattleRules.BOMB_DEPTH:
				ahp[i] -= BattleRules.BOMB_DMG
				hits += 1
		bhp[k] = 0
	a.hp = ahp
	b.hp = bhp
	state.emit("bomb", {"group": g.id, "x": g.x, "hits": hits})

## Moves every soldier of `from` into `into` (ids, positions, hp, cd, foe, kind, gate kept),
## keeps the wave bookkeeping on the host and gives it the larger formation size. The caller
## removes `from` from state.groups.
static func merge(state: BattleState, into: EnemyGroup, from: EnemyGroup) -> void:
	var a: Troops = into.soldiers
	var b: Troops = from.soldiers
	for i: int in b.size():
		var k: int = a.add(b.id[i], b.x[i], b.z[i], b.hp[i], b.kind[i], b.gate[i])
		a.cd[k] = b.cd[i]
		a.foe[k] = b.foe[i]
	if from.mixed or from.kind != into.kind:
		into.mixed = true
	# The host takes the larger formation size only while the merged formation still fits the road
	# (review: 1 boss + 100 grunts at size 4 would be twice the track's width).
	if BattleRules.KIND_SIZE[from.kind] > BattleRules.KIND_SIZE[into.kind]:
		var width: int = 2 * (Formation.cols_for(a.size()) - 1) * BattleRules.HALF_SPACING * BattleRules.KIND_SIZE[from.kind]
		if width <= BattleRules.TRACK_W - 800:
			into.kind = from.kind
	if state.wave_group_ids.has(from.id):
		state.wave_group_ids.erase(from.id)
		if not state.wave_group_ids.has(into.id):
			state.wave_group_ids.append(into.id)
	state.emit("merge", {"into": into.id, "from": from.id, "count": b.size()})
