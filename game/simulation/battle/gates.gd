class_name Gates extends RefCounted
## Worker `v2-gates`: strip movement, per-soldier crossings and per-panel gate math
## (contract "Gates (per soldier, ADR-0014)").
##
## Crossing (once per strip and soldier): an ally i crosses strip S when S.z <= z[i] and
## gate[i] < S.id; an enemy i crosses when z[i] <= S.z and gate[i] > S.id. Crossing sets
## gate[i] = S.id. Clones and newcomers are appended with gate = S.id, so a strip still
## sweeping the back rows never multiplies them again. Per panel and army, the running
## team counters ally_seen/enemy_seen make sub/div/add apply across ticks.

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

## Called by Waves right after a strip is added: every enemy soldier already at or below
## the strip (z <= S.z) gets gate = min(gate, S.id), so it never crosses S.
static func on_strip_spawned(state: BattleState, strip: GateStrip) -> void:
	var sid: int = strip.id
	for g: EnemyGroup in state.groups:
		var t: Troops = g.soldiers
		var zs: PackedInt32Array = t.z
		var gates: PackedInt32Array = t.gate
		var changed: bool = false
		for i: int in zs.size():
			if zs[i] <= strip.z and gates[i] > sid:
				gates[i] = sid
				changed = true
		if changed:
			t.gate = gates

static func update(state: BattleState) -> void:
	var kept: Array[GateStrip] = []
	for strip: GateStrip in state.strips:
		strip.z -= BattleRules.GATE_SPEED
		_resolve_strip(state, strip)
		# Despawn: below DESPAWN_Z and past the deepest ally, so a deep army is fully swept.
		if strip.z < BattleRules.DESPAWN_Z and _sweep_done(state, strip):
			continue
		kept.append(strip)
	state.strips = kept

static func _sweep_done(state: BattleState, strip: GateStrip) -> bool:
	if state.allies.is_empty():
		return true
	var zs: PackedInt32Array = state.allies.z
	var lowest: int = zs[0]
	for i: int in zs.size():
		if zs[i] < lowest:
			lowest = zs[i]
	return strip.z < lowest - BattleRules.SPACING

static func _resolve_strip(state: BattleState, strip: GateStrip) -> void:
	_resolve_allies(state, strip)
	var gi: int = 0
	while gi < state.groups.size():
		var destroyed: bool = _resolve_group(state, strip, state.groups[gi])
		if not destroyed:
			gi += 1

static func _resolve_allies(state: BattleState, strip: GateStrip) -> void:
	var t: Troops = state.allies
	var n: int = t.size()
	if n == 0:
		return
	var zs: PackedInt32Array = t.z
	var highest: int = zs[0]
	for i: int in n:
		if zs[i] > highest:
			highest = zs[i]
	if strip.z > highest:
		return  # no ally can cross yet
	var sid: int = strip.id
	var gates: PackedInt32Array = t.gate
	var crossers: Array[int] = []
	var panels_of: Array[int] = []
	for i: int in n:
		if strip.z <= zs[i] and gates[i] < sid:
			gates[i] = sid
			crossers.append(i)
			panels_of.append(strip.panel_index(t.x[i]))
	if crossers.is_empty():
		return
	t.gate = gates
	strip.ally_crossed = true
	_apply_panels(state, strip, t, BattleRules.ALLY, -1, BattleRules.GRUNT,
		crossers, panels_of, strip.ally_seen, false)
	if t.is_empty():
		state.set_defeat()

## Returns true when the group was destroyed (removed from state.groups).
static func _resolve_group(state: BattleState, strip: GateStrip, group: EnemyGroup) -> bool:
	var t: Troops = group.soldiers
	var n: int = t.size()
	if n == 0:
		return false
	var zs: PackedInt32Array = t.z
	var lowest: int = zs[0]
	for i: int in n:
		if zs[i] < lowest:
			lowest = zs[i]
	if strip.z < lowest:
		return false  # the strip has not reached the nearest soldier yet
	var sid: int = strip.id
	var gates: PackedInt32Array = t.gate
	var crossers: Array[int] = []
	var panels_of: Array[int] = []
	for i: int in n:
		if zs[i] <= strip.z and gates[i] > sid:
			gates[i] = sid
			crossers.append(i)
			panels_of.append(strip.panel_index(t.x[i]))
	if crossers.is_empty():
		return false
	t.gate = gates
	_apply_panels(state, strip, t, BattleRules.ENEMY, group.id, group.kind,
		crossers, panels_of, strip.enemy_seen, true)
	if t.is_empty():
		state.groups.erase(group)
		state.emit("group_destroyed", {"group": group.id})
		return true
	return false

## Applies the panels in index order to one army's crossers. crossers/panels_of are army
## indices in index order; they are remapped through each compact. seen is the team's
## per-panel counter (a value copy; it is written back to the strip at the end).
static func _apply_panels(state: BattleState, strip: GateStrip, t: Troops, team: int,
		group_id: int, kind: int, crossers: Array[int], panels_of: Array[int],
		seen: PackedInt32Array, enemy: bool) -> void:
	var hp: int = BattleRules.KIND_HP[kind] if enemy else BattleRules.ALLY_HP
	for p: int in strip.panels.size():
		var pc: Array[int] = []
		var pc_ids: Array = []
		for c: int in crossers.size():
			if panels_of[c] == p:
				pc.append(crossers[c])
				pc_ids.append(t.id[crossers[c]])
		if pc.is_empty():
			continue
		var seen_before: int = seen[p]
		var before: int = t.size()
		var cap: int
		if enemy:
			cap = mini(BattleRules.GROUP_CAP,
				before + maxi(0, BattleRules.MAX_ALIVE_ENEMIES - state.alive_enemy_count()))
		else:
			cap = BattleRules.ARMY_CAP
		var room: int = maxi(0, cap - before)
		var panel: GatePanel = strip.panels[p]
		var n: int = panel.n
		var removed_idx: Array[int] = []
		if panel.op == "sub":
			for j: int in pc.size():
				if seen_before + j < n:
					removed_idx.append(pc[j])
		elif panel.op == "div" and n > 0:
			for j: int in pc.size():
				if (seen_before + j) % n != 0:
					removed_idx.append(pc[j])
		var removed_ids: Array = []
		if not removed_idx.is_empty():
			var gone: Dictionary = {}
			var n0: int = t.size()
			var keep := PackedByteArray()
			keep.resize(n0)
			for i: int in n0:
				keep[i] = 1
			for idx: int in removed_idx:
				var rid: int = t.id[idx]
				gone[rid] = true
				removed_ids.append(rid)
				state.emit("gate_loss", {"id": rid, "team": team})
			for idx: int in removed_idx:
				keep[idx] = 0
			if enemy:
				BattleState.clear_foes(state.allies, gone)
			else:
				for g: EnemyGroup in state.groups:
					BattleState.clear_foes(g.soldiers, gone)
			t.compact(keep)
			var remap := PackedInt32Array()
			remap.resize(n0)
			var w: int = 0
			for i: int in n0:
				if keep[i] != 0:
					remap[i] = w
					w += 1
				else:
					remap[i] = -1
			var kept_crossers: Array[int] = []
			var kept_panels: Array[int] = []
			for c: int in crossers.size():
				var ni: int = remap[crossers[c]]
				if ni >= 0:
					kept_crossers.append(ni)
					kept_panels.append(panels_of[c])
			crossers = kept_crossers
			panels_of = kept_panels
		var added: int = 0
		if panel.op == "mul":
			var room_left: int = room
			for idx: int in pc:
				var clones: int = mini(n - 1, room_left)
				if clones <= 0:
					break  # the cap's room ran out; later crossers gain nothing
				var cx: int = t.x[idx]
				var cz: int = t.z[idx]
				for c: int in clones:
					t.add(state.new_id(), cx, cz, hp, kind, strip.id)
				added += clones
				room_left -= clones
		elif panel.op == "add":
			if seen_before == 0 and room > 0:
				added = mini(n, room)
				var first: int = pc[0]
				var ax: int = t.x[first]
				var az: int = t.z[first]
				for a: int in added:
					t.add(state.new_id(), ax, az, hp, kind, strip.id)
		seen[p] = seen_before + pc.size()
		var after: int = before + added - removed_ids.size()
		state.emit("gate", {
			"strip": strip.id, "team": team, "group": group_id, "panel": p,
			"op": panel.op, "n": n, "seen": seen_before, "crossers": pc_ids,
			"added": added, "removed": removed_ids, "before": before, "after": after, "cap": cap,
		})
	if enemy:
		strip.enemy_seen = seen
	else:
		strip.ally_seen = seen
