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
	_resize_soldiers(state, state.allies, before, after,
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
	_resize_soldiers(state, group.soldiers, before, after, group.x, group.z, false)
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

static func _resize_soldiers(state: BattleState, t: Troops, before: int,
		after: int, center_x: int, front_z: int, ally: bool) -> void:
	if after > before:
		for i: int in range(before, after):
			var offset: Vector2i = Formation.slot_offset(i, after)
			var x: int = center_x + offset.x
			var z: int = front_z - offset.y if ally else front_z + offset.y
			var hp: int = BattleRules.ALLY_HP if t.team == BattleRules.ALLY else BattleRules.ENEMY_HP
			t.add(state.new_id(), x, z, hp)
	elif after < before:
		var paired_removed: Dictionary = {}
		var ids: PackedInt32Array = t.id
		var foes: PackedInt32Array = t.foe
		for i: int in range(before - 1, after - 1, -1):
			var removed_id: int = ids[i]
			if foes[i] != -1:
				paired_removed[removed_id] = true
			state.emit("gate_loss", {"id": removed_id, "team": t.team})
		t.truncate(after)
		if not paired_removed.is_empty():
			if ally:
				for g: EnemyGroup in state.groups:
					BattleState.clear_foes(g.soldiers, paired_removed)
			else:
				BattleState.clear_foes(state.allies, paired_removed)
	var slots: PackedInt32Array = t.slot
	for i: int in t.size():
		slots[i] = i
	t.slot = slots
