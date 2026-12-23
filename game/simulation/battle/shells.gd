class_name Shells extends RefCounted
## ADR-0021 gunner shells (contract "Shells"). Runs after Fire.update and before remove_dead:
## damage only lowers hp, so kills, losses and defeat still go through BattleState.remove_dead.

static func update(state: BattleState) -> void:
	_advance(state)
	_aim(state)

## Existing shells in id order: count the fuse down, fly, and burst at the army's front line.
static func _advance(state: BattleState) -> void:
	var s: ShellList = state.shells
	var n: int = s.size()
	if n == 0:
		return
	var keep := PackedByteArray()
	keep.resize(n)
	var removed: bool = false
	var fuse: PackedInt32Array = s.fuse
	var zs: PackedInt32Array = s.z
	var alive: Dictionary = _living_gunners(state)
	for i: int in n:
		keep[i] = 1
		if fuse[i] > 0 and not alive.has(s.owner[i]):
			# Killing a gunner while it aims cancels its shell: hunting pays.
			state.emit("shell_cancel", {"id": s.id[i]})
			keep[i] = 0
			removed = true
			continue
		if fuse[i] > 0:
			fuse[i] -= 1
			if fuse[i] == 0:
				state.emit("shell_launch", {"id": s.id[i]})
			continue
		zs[i] -= BattleRules.SHELL_SPEED
		if zs[i] > BattleRules.ALLY_FRONT_Z:
			continue
		var hits: int = _burst(state, s.x[i])
		state.emit("shell_burst", {"id": s.id[i], "x": s.x[i], "hits": hits})
		keep[i] = 0
		removed = true
	s.fuse = fuse
	s.z = zs
	if removed:
		s.compact(keep)

static func _living_gunners(state: BattleState) -> Dictionary:
	var out: Dictionary = {}
	for g: EnemyGroup in state.groups:
		if g.kind != BattleRules.GUNNER:
			continue
		for i: int in g.soldiers.size():
			if g.soldiers.hp[i] > 0:
				out[g.soldiers.id[i]] = true
	return out

## Every ally within BLAST_R in x and BLAST_DEPTH behind the front line loses SHELL_DMG.
static func _burst(state: BattleState, x: int) -> int:
	var t: Troops = state.allies
	var n: int = t.size()
	if n == 0:
		return 0
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var hp: PackedInt32Array = t.hp
	var min_z: int = BattleRules.ALLY_FRONT_Z - BattleRules.BLAST_DEPTH
	var hits: int = 0
	for i: int in n:
		if zs[i] >= min_z and absi(xs[i] - x) <= BattleRules.BLAST_R and hp[i] > 0:
			hp[i] -= BattleRules.SHELL_DMG
			hits += 1
	if hits > 0:
		t.hp = hp
	return hits

## Standing gunners aim in group order, then soldier index order, while room remains.
static func _aim(state: BattleState) -> void:
	var tick: int = state.tick
	for g: EnemyGroup in state.groups:
		if g.kind != BattleRules.GUNNER or g.z > BattleRules.GUNNER_STAND_Z:
			continue
		var t: Troops = g.soldiers
		for i: int in t.size():
			if state.shells.size() >= BattleRules.MAX_SHELLS:
				return
			if t.hp[i] <= 0 or (tick + t.id[i] * 7) % BattleRules.GUNNER_INTERVAL != 0:
				continue  # a gunner killed this tick (hp <= 0 until remove_dead) never aims
			# The shell is lobbed at where the army is now; that lane then stays fixed.
			var sid: int = state.new_id()
			state.shells.add(sid, state.squad_x, t.z[i], BattleRules.SHELL_FUSE, t.id[i])
			state.emit("shell_aim", {"id": sid, "x": state.squad_x, "z": t.z[i], "owner": t.id[i], "from_x": t.x[i]})
