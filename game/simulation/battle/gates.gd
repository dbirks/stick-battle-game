class_name Gates extends RefCounted
## Worker `gates`: strip movement, crossings, gate math (contract "Gates").

static func apply_op(count: int, op: String, n: int, cap: int) -> int:
	match op:
		"add":
			return mini(cap, count + n)
		"sub":
			return maxi(0, count - n)
		"mul":
			return mini(cap, count * n)
		"div":
			if n <= 0:
				return count
			return maxi(count, 0) / n
	return count

## Called by Waves right after a strip is added: groups already past it (z < strip.z) are marked crossed.
static func on_strip_spawned(state: BattleState, strip: GateStrip) -> void:
	for group: EnemyGroup in state.groups:
		if group.z < strip.z and not strip.crossed.has(group.id):
			strip.crossed.append(group.id)
	strip.crossed.sort()

static func update(state: BattleState) -> void:
	var kept_strips: Array[GateStrip] = []
	for strip: GateStrip in state.strips:
		strip.z -= BattleRules.GATE_SPEED
		# Use a snapshot because a gate can destroy a group while groups are crossed.
		var groups_snapshot: Array[EnemyGroup] = state.groups.duplicate()
		for group: EnemyGroup in groups_snapshot:
			if group.z <= strip.z and not strip.crossed.has(group.id):
				strip.crossed.append(group.id)
				strip.crossed.sort()
				_apply_enemy(state, strip, group)
		if strip.z <= BattleRules.ALLY_FRONT_Z and not strip.ally_crossed:
			_apply_allies(state, strip)
		if strip.z >= BattleRules.DESPAWN_Z:
			kept_strips.append(strip)
	state.strips = kept_strips

static func _apply_allies(state: BattleState, strip: GateStrip) -> void:
	strip.ally_crossed = true
	var panel: GatePanel = strip.panel_at(state.squad_x)
	var before: int = state.allies.size()
	var after: int = apply_op(before, panel.op, panel.n, BattleRules.ARMY_CAP)
	_resize_soldiers(state, state.allies, before, after, BattleRules.ALLY, -1,
		state.squad_x, BattleRules.ALLY_FRONT_Z, true)
	_emit_gate(state, strip, panel, BattleRules.ALLY, -1, before, after, BattleRules.ARMY_CAP)
	if state.allies.is_empty():
		state.set_defeat()

static func _apply_enemy(state: BattleState, strip: GateStrip, group: EnemyGroup) -> void:
	var panel: GatePanel = strip.panel_at(group.x)
	var before: int = group.soldiers.size()
	# ADR-0013: growth is clamped to the room left under MAX_ALIVE_ENEMIES.
	var room: int = maxi(0, BattleRules.MAX_ALIVE_ENEMIES - state.alive_enemy_count())
	var cap: int = mini(BattleRules.GROUP_CAP, before + room)
	var after: int = apply_op(before, panel.op, panel.n, cap)
	_resize_soldiers(state, group.soldiers, before, after, BattleRules.ENEMY, group.id,
		group.x, group.z, false)
	_emit_gate(state, strip, panel, BattleRules.ENEMY, group.id, before, after, cap)
	if group.soldiers.is_empty():
		state.emit("group_destroyed", {"group": group.id})
		state.groups.erase(group)

static func _emit_gate(state: BattleState, strip: GateStrip, panel: GatePanel, team: int,
		group_id: int, before: int, after: int, cap: int) -> void:
	state.emit("gate", {
		"strip": strip.id,
		"team": team,
		"group": group_id,
		"op": panel.op,
		"n": panel.n,
		"before": before,
		"after": after,
		"cap": cap,
	})

## Like remove_dead: soldiers whose partner left at a gate get foe_id = -1.
static func _clear_partners(state: BattleState, removed_ids: Dictionary, removed_allies: bool) -> void:
	if removed_allies:
		for g: EnemyGroup in state.groups:
			for e: BSoldier in g.soldiers:
				if removed_ids.has(e.foe_id):
					e.foe_id = -1
	else:
		for a: BSoldier in state.allies:
			if removed_ids.has(a.foe_id):
				a.foe_id = -1


static func _resize_soldiers(state: BattleState, soldiers: Array[BSoldier], before: int,
		after: int, team: int, group_id: int, center_x: int, front_z: int, ally: bool) -> void:
	if after > before:
		for i: int in range(before, after):
			var offset: Vector2i = Formation.slot_offset(i, after)
			var x: int = center_x + offset.x
			var z: int = front_z - offset.y if ally else front_z + offset.y
			var hp: int = BattleRules.ALLY_HP if team == BattleRules.ALLY else BattleRules.ENEMY_HP
			var soldier: BSoldier = BSoldier.new(state.new_id(), team, x, z, hp, group_id)
			soldier.slot = i
			soldier.cd = 0
			soldier.foe_id = -1
			soldiers.append(soldier)
	elif after < before:
		var paired_removed: Dictionary = {}
		while soldiers.size() > after:
			var index: int = soldiers.size() - 1
			var removed: BSoldier = soldiers[index]
			if removed.foe_id >= 0:
				paired_removed[removed.id] = true
			state.emit("gate_loss", {"id": removed.id, "team": team})
			soldiers.remove_at(index)
		if not paired_removed.is_empty():
			_clear_partners(state, paired_removed, ally)
	for i: int in soldiers.size():
		soldiers[i].slot = i
