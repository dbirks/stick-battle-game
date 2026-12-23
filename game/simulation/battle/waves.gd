class_name Waves extends RefCounted
## Fixture and generated waves, spawning, and clear checks (contract "Waves").
## All gameplay values are integers; mutation is limited to the supplied BattleState.

## Tick-order step 3. Start a wave when the gap reaches zero, then emit due events.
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

## Stable sort by t: events with equal t keep their fixture/draw order.
static func _sort_pending_by_t(state: BattleState) -> void:
	var n: int = state.pending.size()
	for i: int in range(1, n):
		var ev: Dictionary = state.pending[i]
		var j: int = i - 1
		while j >= 0 and int(state.pending[j]["t"]) > int(ev["t"]):
			state.pending[j + 1] = state.pending[j]
			j -= 1
		state.pending[j + 1] = ev

## Emit due events in pending order. Group and strip holds are independent: a held
## group holds later groups, and a held strip holds later strips, but pickups never wait.
static func _emit_due(state: BattleState) -> void:
	var t: int = state.wave_tick
	var alive: int = state.alive_enemy_count()
	var groups_held: bool = false
	var strips_held: bool = false
	var i: int = 0
	while i < state.pending.size():
		var ev: Dictionary = state.pending[i]
		if int(ev["t"]) > t:
			i += 1
			continue
		match String(ev["kind"]):
			"group":
				var count: int = int(ev["count"])
				if groups_held or alive + count > BattleRules.MAX_ALIVE_ENEMIES:
					groups_held = true
					i += 1
					continue
				state.pending.remove_at(i)
				_spawn_group(state, ev)
				alive += count
			"strip":
				if strips_held or _strip_too_close(state):
					strips_held = true
					i += 1
					continue
				state.pending.remove_at(i)
				_spawn_strip(state, ev["panels"] as Array)
			"pickup":
				state.pending.remove_at(i)
				_spawn_pickup(state, ev)
			_:
				state.pending.remove_at(i)

static func _strip_too_close(state: BattleState) -> bool:
	if state.strips.is_empty():
		return false
	var newest: GateStrip = state.strips[state.strips.size() - 1]
	return newest.z > BattleRules.STRIP_SPAWN_Z - BattleRules.STRIP_MIN_GAP

static func _spawn_group(state: BattleState, ev: Dictionary) -> void:
	var count: int = int(ev["count"])
	var x: int = int(ev["x"])
	var kind: int = BattleRules.KIND_NAMES.find(String(ev.get("enemy", "grunt")))
	var gid: int = state.new_id()
	var group: EnemyGroup = EnemyGroup.new(gid, x, BattleRules.SPAWN_Z, int(ev["speed"]), state.wave, kind)
	state.groups.append(group)
	state.wave_group_ids.append(gid)
	var size: int = BattleRules.KIND_SIZE[kind]
	for i: int in range(count):
		var off: Vector2i = Formation.slot_offset(i, count, size)
		group.soldiers.add(state.new_id(), x + off.x, BattleRules.SPAWN_Z + off.y,
			BattleRules.kind_hp(kind, state.wave), kind)
	state.emit("group_spawn", {"id": gid, "count": count, "x": x})

static func _spawn_strip(state: BattleState, panels: Array) -> void:
	var sid: int = state.new_id()
	var strip: GateStrip = GateStrip.make(sid, BattleRules.STRIP_SPAWN_Z, state.wave, panels)
	state.strips.append(strip)
	Gates.on_strip_spawned(state, strip)
	state.emit("strip_spawn", {"id": sid})

static func _spawn_pickup(state: BattleState, ev: Dictionary) -> void:
	var weapon: int = BattleRules.WEAPON_NAMES.find(String(ev["weapon"]))
	var id: int = state.new_id()
	var pickup: Pickup = Pickup.new(id, BattleRules.STRIP_SPAWN_Z, int(ev["x"]), weapon)
	state.pickups.append(pickup)
	state.emit("pickup_spawn", {"id": id, "weapon": weapon})

## Tick-order step 11: no pending events and no surviving group from this wave.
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

## Generated wave w (0-based). RNG draws deliberately follow the contract recipe order.
static func _generate(state: BattleState) -> Array:
	var w: int = state.wave
	var army: int = state.allies.size()
	var budget: int = 8 + 6 * w + 3 * w * w + state.rng.next() % 4 + army * (1 + w) / BattleRules.ARMY_BUDGET_DIV
	var group_count: int = maxi(1 + state.rng.next() % mini(3, 1 + w / 2),
		(budget + BattleRules.GROUP_CAP - 1) / BattleRules.GROUP_CAP)
	var events: Array = []
	var base: int = budget / group_count
	var extra: int = budget % group_count
	var lead: int = BattleRules.GROUP_LEAD if w < 2 else 0
	for gi: int in range(group_count):
		var x: int = 1500 + state.rng.next() % 7001
		var speed: int = 130 + state.rng.next() % 21  # ADR-0019 (was 110 + % 41)
		var t: int = lead + gi * (40 + state.rng.next() % 41)  # ADR-0019 (was 60 + % 61)
		var count: int = base + (1 if gi < extra else 0)
		events.append({"t": t, "kind": "group", "count": count, "x": x, "speed": speed, "enemy": "grunt"})
	if w >= 2:
		var brute_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 60, "kind": "group", "count": mini(12, w - 1),
			"x": brute_x, "speed": BattleRules.KIND_SPEED[BattleRules.BRUTE], "enemy": "brute"})
	if w >= 5:
		var giant_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 100, "kind": "group", "count": mini(6, (w - 2) / 3),
			"x": giant_x, "speed": BattleRules.KIND_SPEED[BattleRules.GIANT], "enemy": "giant"})
	if w % 5 == 4:
		events.append({"t": 140, "kind": "group", "count": 1, "x": 5000,
			"speed": BattleRules.KIND_SPEED[BattleRules.BOSS], "enemy": "boss"})
	var strip_count: int = 2 + mini(2, w / 2)
	for si: int in range(strip_count):
		var t: int = 20 + si * 80  # ADR-0019 (was 30 + si * 150)
		var panel_count: int = 2 if w < 2 else 3
		var panels: Array = []
		var has_mul: bool = false
		for _pi: int in range(panel_count - 1):
			var r: int = state.rng.next() % 10
			if r < 6 or has_mul:
				panels.append(["add", 3 + 2 * w + state.rng.next() % (8 + 2 * w)])
			else:
				var m3: int = state.rng.next() % 2  # drawn every time, so the RNG order doesn't depend on the wave
				panels.append(["mul", 2 + (m3 if w >= BattleRules.MUL3_WAVE else 0)])
				has_mul = true
		var bad: Array = []
		var bad_r: int = state.rng.next() % 3
		if bad_r == 0:
			var sub_n: int = 3 + w + state.rng.next() % (5 + w) + army / BattleRules.SUB_ARMY_DIV
			# ADR-0020: in the first wave a bad panel halves the army but never wipes it.
			bad = ["sub", sub_n] if w >= 1 else ["div", 2]
		elif bad_r == 1:
			bad = ["div", 2]
		else:
			bad = ["div", 3 if w >= 4 else 2]
		panels.insert(state.rng.next() % panel_count, bad)
		events.append({"t": t, "kind": "strip", "panels": panels})
	if w >= 1:
		var weapon: String = String(BattleRules.WEAPON_NAMES[1 + state.rng.next() % 3])
		var pickup_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 60, "kind": "pickup", "x": pickup_x, "weapon": weapon})
	return events
