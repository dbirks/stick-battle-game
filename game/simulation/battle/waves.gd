class_name Waves extends RefCounted
## Worker `waves`: fixture and generated waves, spawning, clear check (contract "Waves").
## Integers only. Static functions only; all mutation happens on the passed BattleState.

## Tick-order step 3. In the gap, counts gap_remaining down and starts the next wave
## when it hits 0. While a wave runs, emits every pending event whose t equals
## wave_tick, then advances wave_tick by one.
static func update(state: BattleState) -> void:
	if state.wave_tick == -1:
		state.gap_remaining -= 1
		if state.gap_remaining > 0:
			return
		state.gap_remaining = 0
		_start_wave(state)
	_emit_due(state)
	state.wave_tick += 1

static func _start_wave(state: BattleState) -> void:
	var wave_def: Dictionary
	if not state.fixture_waves.is_empty():
		wave_def = state.fixture_waves.pop_front()
	else:
		wave_def = {"events": _generate(state)}
	var new_pending: Array[Dictionary] = []
	for ev: Variant in wave_def["events"]:
		new_pending.append((ev as Dictionary).duplicate(true))
	state.pending = new_pending
	_sort_pending_by_t(state)
	state.wave_group_ids = []
	state.wave_tick = 0
	state.emit("wave_start", {"wave": state.wave})

## Stable sort by t: events with equal t keep their original order (contract draw order).
static func _sort_pending_by_t(state: BattleState) -> void:
	var n: int = state.pending.size()
	for i: int in range(1, n):
		var ev: Dictionary = state.pending[i]
		var j: int = i - 1
		while j >= 0 and int(state.pending[j]["t"]) > int(ev["t"]):
			state.pending[j + 1] = state.pending[j]
			j -= 1
		state.pending[j + 1] = ev

## Emits every pending event that is due (t <= wave_tick), in pending order. A due group
## that would take the living enemies above MAX_ALIVE_ENEMIES waits, and so does every
## later group (order is kept); strips never wait (ADR-0013). With nothing waiting this is
## exactly "emit when t == wave_tick", since wave_tick advances by one.
static func _emit_due(state: BattleState) -> void:
	var t: int = state.wave_tick
	var alive: int = -1
	var groups_held: bool = false
	var i: int = 0
	while i < state.pending.size():
		var ev: Dictionary = state.pending[i]
		if int(ev["t"]) > t:
			i += 1
			continue
		match String(ev["kind"]):
			"group":
				var count: int = int(ev["count"])
				if not groups_held:
					if alive < 0:
						alive = state.alive_enemy_count()
					groups_held = alive + count > BattleRules.MAX_ALIVE_ENEMIES
				if groups_held:
					i += 1
					continue
				state.pending.remove_at(i)
				_spawn_group(state, count, int(ev["x"]), int(ev["speed"]))
				alive += count
			"strip":
				state.pending.remove_at(i)
				_spawn_strip(state, ev["panels"] as Array)
			_:
				state.pending.remove_at(i)

static func _spawn_group(state: BattleState, count: int, x: int, speed: int) -> void:
	var gid: int = state.new_id()
	var group := EnemyGroup.new(gid, x, BattleRules.SPAWN_Z, speed, state.wave)
	state.groups.append(group)
	state.wave_group_ids.append(gid)
	for i: int in range(count):
		var off: Vector2i = Formation.slot_offset(i, count)
		var s := BSoldier.new(state.new_id(), BattleRules.ENEMY, x + off.x, BattleRules.SPAWN_Z + off.y, BattleRules.ENEMY_HP, gid)
		s.slot = i
		s.tx = s.x
		s.tz = s.z
		group.soldiers.append(s)
	state.emit("group_spawn", {"id": gid, "count": count, "x": x})

static func _spawn_strip(state: BattleState, panels: Array) -> void:
	var sid: int = state.new_id()
	var strip := GateStrip.make(sid, BattleRules.STRIP_SPAWN_Z, state.wave, panels)
	state.strips.append(strip)
	Gates.on_strip_spawned(state, strip)
	state.emit("strip_spawn", {"id": sid})

## Tick-order step 11. The wave is cleared once every event is emitted and no group
## from this wave survives. Emits wave_cleared, increments wave and starts the gap.
static func check_clear(state: BattleState) -> void:
	if state.wave_tick < 0 or not state.pending.is_empty():
		return
	for gid: int in state.wave_group_ids:
		if state.find_group(gid) != null:
			return
	state.emit("wave_cleared", {"wave": state.wave})
	state.wave += 1
	state.wave_tick = -1
	state.gap_remaining = BattleRules.WAVE_GAP

## Generated wave w (0-based). Every value is drawn with rng.next() % range in the
## contract's exact order: budget, group count, per group (x, speed, t), then strips.
static func _generate(state: BattleState) -> Array:
	var w: int = state.wave
	var budget: int = 6 + 5 * w + 2 * w * w + state.rng.next() % 4
	# At least enough groups that none exceeds GROUP_CAP; the rng draw is kept either way.
	var group_count: int = maxi(1 + state.rng.next() % mini(3, 1 + w / 2),
			(budget + BattleRules.GROUP_CAP - 1) / BattleRules.GROUP_CAP)
	var events: Array = []
	var base: int = budget / group_count
	var extra: int = budget % group_count
	for gi: int in range(group_count):
		var x: int = 1500 + state.rng.next() % 7001
		var speed: int = 80 + state.rng.next() % 41
		# In waves 0 and 1 (one strip) groups start GROUP_LEAD later, so the allies reach
		# the strip before the first fight and the first gate choice decides the start.
		var lead: int = BattleRules.GROUP_LEAD if w < 2 else 0
		var t: int = lead + gi * (60 + state.rng.next() % 61)
		var count: int = base + (1 if gi < extra else 0)
		events.append({"t": t, "kind": "group", "count": count, "x": x, "speed": speed})
	var strip_count: int = 1 + (1 if w >= 2 else 0)
	for si: int in range(strip_count):
		var t: int = 30 + si * 240
		var panel_count: int = 3 if w >= 3 else 2
		var panels: Array = []
		# Panels from {add 5..15, mul 2..3} first; exactly one panel from
		# {sub 3..12, div 2} inserted at index rng % panel_count, so its side is not predictable.
		for pi: int in range(panel_count - 1):
			if state.rng.next() % 2 == 0:
				panels.append(["add", 5 + state.rng.next() % 11])
			else:
				panels.append(["mul", 2 + state.rng.next() % 2])
		var bad: Array
		if state.rng.next() % 2 == 0:
			bad = ["sub", 3 + state.rng.next() % 10]
		else:
			bad = ["div", 2]
		panels.insert(state.rng.next() % panel_count, bad)
		events.append({"t": t, "kind": "strip", "panels": panels})
	return events