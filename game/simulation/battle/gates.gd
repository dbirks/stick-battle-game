class_name Gates extends RefCounted
## Worker `v2-gates`: strip movement, per-soldier crossings and per-panel gate math
## (contract "Gates (per soldier, ADR-0014)").
##
## Crossing (once per strip and soldier): an ally i crosses strip S when S.z <= z[i] and
## gate[i] < S.id; an enemy i crosses when z[i] <= S.z and gate[i] > S.id. Crossing sets
## gate[i] = S.id. Clones and newcomers are appended with gate = S.id, so a strip still
## sweeping the back rows never multiplies them again. Per panel and army, the running
## team counters ally_seen/enemy_seen make sub/div/add apply across ticks.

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
	# ADR-0022 (review): the road is stopped in a clash; parked strips resolve nothing until it moves.
	if state.clashing():
		return
	var kept: Array[GateStrip] = []
	var road: int = state.road_speed()  # ADR-0022: 0 while clashing
	for strip: GateStrip in state.strips:
		strip.z -= road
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
	var first: bool = not strip.ally_crossed
	var hps: PackedInt32Array = t.hp
	for i: int in n:
		if hps[i] <= 0:
			continue  # v7 review: a soldier killed earlier this tick (a bomb blast) crosses nothing
		if strip.z <= zs[i] and gates[i] < sid:
			if first and crossers.is_empty():
				# ADR-0021: the first ally crossing freezes the slide offset and the allies' flip phase.
				strip.ally_cross_tick = state.tick
			gates[i] = sid
			var pi_a: int = strip.panel_index_at(t.x[i], state.tick)
			if pi_a < 0:
				continue  # ADR-0023: beside a branch strip
			crossers.append(i)
			panels_of.append(pi_a)
	t.gate = gates
	if crossers.is_empty():
		return
	strip.ally_crossed = true
	var judged: int = _judge_panel(state, strip, panels_of) if first and state.blitz else -1
	_apply_panels(state, strip, t, BattleRules.ALLY, -1, BattleRules.GRUNT,
		crossers, panels_of, strip.ally_seen, false)
	if judged >= 0:
		var act: Array = strip.active_op(judged, BattleRules.ALLY, state.tick)
		var jp: GatePanel = strip.panels[judged]
		if jp.golden and jp.claimed_team != BattleRules.ALLY:
			pass  # a golden panel the enemy stole is dead: neither credit nor reset
		elif GatePanel.is_good(String(act[0])):
			credit_streak(state)
		elif state.frenzy_ticks == 0 and state.streak > 0:
			state.streak = 0
			state.emit("streak", {"streak": 0})
	if t.is_empty():
		state.set_defeat()

## ADR-0021: the panel holding the most first-tick ally crossers; a tie goes to the panel under
## squad_x when it is one of the tied panels, otherwise to the lowest index.
static func _judge_panel(state: BattleState, strip: GateStrip, panels_of: Array[int]) -> int:
	var counts := PackedInt32Array()
	counts.resize(strip.panels.size())
	for p: int in panels_of:
		counts[p] += 1
	var best: int = 0
	for j: int in counts.size():
		if counts[j] > counts[best]:
			best = j
	var under: int = strip.panel_index_at(state.squad_x, state.tick)
	if under >= 0 and counts[under] == counts[best]:
		return under
	return best

## ADR-0021: one step toward FRENZY (a good gate or a sabotage). Paused during FRENZY.
static func credit_streak(state: BattleState) -> void:
	if not state.blitz or state.frenzy_ticks > 0:
		return
	state.streak += 1
	state.emit("streak", {"streak": state.streak})
	if state.streak >= BattleRules.FRENZY_STREAK:
		state.streak = 0
		state.frenzy_ticks = BattleRules.FRENZY_TICKS
		state.emit("frenzy", {"ticks": BattleRules.FRENZY_TICKS})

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
	var hps: PackedInt32Array = t.hp
	for i: int in n:
		if hps[i] <= 0:
			continue  # v7 review: a blasted bomber crosses nothing (no zombie clones)
		if zs[i] <= strip.z and gates[i] > sid:
			gates[i] = sid
			var pi_e: int = strip.panel_index_at(t.x[i], state.tick)
			if pi_e < 0:
				continue  # ADR-0023: beside a branch strip
			crossers.append(i)
			panels_of.append(pi_e)
	t.gate = gates
	if crossers.is_empty():
		return false
	if state.blitz and not strip.sab_track.has(group.id):
		strip.sab_track[group.id] = [n, 0]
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
	var hp: int = BattleRules.kind_hp(kind, state.wave) if enemy else BattleRules.ALLY_HP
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
			cap = mini(BattleRules.KIND_GROUP_CAP[kind],
				before + maxi(0, BattleRules.MAX_ALIVE_ENEMIES - state.alive_enemy_count()))
		else:
			cap = BattleRules.ARMY_CAP
		var room: int = maxi(0, cap - before)
		var panel: GatePanel = strip.panels[p]
		var act: Array = strip.active_op(p, team, state.tick)
		var op: String = String(act[0])
		var n: int = int(act[1])
		var shattered: bool = false
		if panel.golden:
			# ADR-0021: the first team across claims a golden panel; for the other team it is shattered.
			if panel.claimed_team == -1:
				panel.claimed_team = team
				state.emit("gate_claim", {"strip": strip.id, "panel": p, "team": team})
			elif panel.claimed_team != team:
				shattered = true
				op = "none"
		var removed_idx: Array[int] = []
		if op == "sub":
			for j: int in pc.size():
				if seen_before + j < n:
					removed_idx.append(pc[j])
		elif op == "div" and n > 0:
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
				if state.bounty_id != -1 and gone.has(state.bounty_id):
					state.pay_bounty()  # herding the bounty target into a bad gate still pays
			else:
				for g: EnemyGroup in state.groups:
					BattleState.clear_foes(g.soldiers, gone)
			var remap := PackedInt32Array()
			if state.blitz:
				var cols: int = state.ally_cols() if not enemy else Formation.cols_for(n0)
				remap = t.compact_cols(keep, cols)  # ADR-0023 stable spots
			else:
				t.compact(keep)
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
			if state.blitz:
				# v7 review: compact_cols moves soldiers to lower indices; keep crossers in index order.
				var pairs: Array = []
				for c2: int in kept_crossers.size():
					pairs.append([kept_crossers[c2], kept_panels[c2]])
				pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
				kept_crossers.clear()
				kept_panels.clear()
				for pr: Array in pairs:
					kept_crossers.append(int(pr[0]))
					kept_panels.append(int(pr[1]))
			crossers = kept_crossers
			panels_of = kept_panels
		var added: int = 0
		if op == "mul":
			var room_left: int = room
			for idx: int in pc:
				var clones: int = mini(n - 1, room_left)
				if clones <= 0:
					break  # the cap's room ran out; later crossers gain nothing
				var cx: int = t.x[idx]
				var cz: int = t.z[idx]
				# ADR-0022: a merged group can mix kinds; a clone copies its crosser's kind.
				var ck: int = t.kind[idx]
				var chp: int = BattleRules.kind_hp(ck, state.wave) if enemy else hp
				for c: int in clones:
					t.add(state.new_id(), cx, cz, chp, ck, strip.id)
				added += clones
				room_left -= clones
		elif op == "add":
			# ADR-0022 (blitz): big enemies gain grunt-hp worth of soldiers (a brute through +17 gains 1).
			var gain: int = n
			var ak: int = t.kind[pc[0]]
			if enemy and state.blitz and ak != BattleRules.GRUNT:
				gain = n * BattleRules.KIND_HP[BattleRules.GRUNT] / BattleRules.KIND_HP[ak]
			if seen_before == 0 and room > 0 and gain > 0:
				added = mini(gain, room)
				var first: int = pc[0]
				var ax: int = t.x[first]
				var az: int = t.z[first]
				var ahp: int = BattleRules.kind_hp(ak, state.wave) if enemy else hp
				for a: int in added:
					t.add(state.new_id(), ax, az, ahp, ak, strip.id)
		seen[p] = seen_before + pc.size()
		var after: int = before + added - removed_ids.size()
		var gate_event: Dictionary = {
			"strip": strip.id, "team": team, "group": group_id, "panel": p,
			"op": String(act[0]), "n": n, "seen": seen_before, "crossers": pc_ids,
			"added": added, "removed": removed_ids, "before": before, "after": after, "cap": cap,
		}
		if shattered:
			gate_event["shattered"] = true
		state.emit("gate", gate_event)
		# ADR-0021 sabotage: an enemy group has lost >= 25 % of its size at first contact to this
		# strip's bad panels, summed over all its rows (once per strip).
		if enemy and state.blitz and (op == "sub" or op == "div") and strip.sab_track.has(group_id):
			var track: Array = strip.sab_track[group_id]
			track[1] = int(track[1]) + removed_ids.size()
			if not strip.sabotaged and int(track[0]) > 0 and int(track[1]) * 4 >= int(track[0]):
				strip.sabotaged = true
				state.emit("gate_sabotage", {"strip": strip.id, "group": group_id, "removed": int(track[1])})
				credit_streak(state)
	if enemy:
		strip.enemy_seen = seen
	else:
		strip.ally_seen = seen
