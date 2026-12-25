class_name Waves extends RefCounted
## Fixture and generated waves, spawning, and clear checks (contract "Waves").
## All gameplay values are integers; mutation is limited to the supplied BattleState.

## Tick-order step 3. Start a wave when the gap reaches zero, then emit due events.
static func update(state: BattleState) -> void:
	# ADR-0022: the road and the wave clock stop while a blitz group is engaged.
	if state.clashing():
		return
	_move_branch(state)
	_move_fork(state)
	if state.wave_tick == -1:
		state.gap_remaining -= 1
		if state.gap_remaining > 0:
			return
		state.gap_remaining = 0
		if state.forks and state.fork == null and state.route == -1 and state.wave >= BattleRules.FORK_FROM_WAVE:
			# A wave cleared before its fork could spawn (review): spawn it now, spaced like a strip.
			if not _strip_too_close(state):
				_spawn_fork(state, state.wave)  # check_clear already counted the wave
			return
		if state.fork != null:
			return  # the next wave waits for the army to take a route
		_start_wave(state)
	_emit_due(state)
	if state.forks and state.pending.is_empty() and state.fork == null and state.route == -1 \
			and state.wave + 1 >= BattleRules.FORK_FROM_WAVE and not _strip_too_close(state):
		_spawn_fork(state, state.wave + 1)
	state.wave_tick += 1

## ADR-0022: the fork for the next wave, 2 routes (3 from FORK_THREE_WAVE), distinct, drawn in order.
static func _spawn_fork(state: BattleState, next_wave: int) -> void:
	var k: int = 3 if next_wave >= BattleRules.FORK_THREE_WAVE else 2
	var left: Array[int] = []
	for r: int in BattleRules.ROUTE_NAMES.size():
		left.append(r)
	var routes: Array[int] = []
	for _i: int in k:
		routes.append(left.pop_at(state.rng.next() % left.size()))
	state.fork = RouteFork.new(state.new_id(), BattleRules.STRIP_SPAWN_Z, routes)
	state.emit("fork_spawn", {"id": state.fork.id, "routes": routes.duplicate()})

## ADR-0023: the branch road scrolls past; at its end it rejoins the main road.
static func _move_branch(state: BattleState) -> void:
	if state.branch == -1:
		return
	state.branch_z -= state.march_speed
	state.branch_run += state.march_speed
	if state.fork != null:
		# v7 review: the branch rejoins the main road BRANCH_REJOIN_GAP before the next fork.
		state.branch_z = mini(state.branch_z, state.fork.z - BattleRules.BRANCH_REJOIN_GAP)
	if state.branch_z <= 0:
		state.branch = -1
		state.branch_k = 0
		state.branch_z = 0
		state.branch_run = 0
		state.emit("branch_end")

## The fork moves with the road; when it reaches the army front the route under squad_x is taken.
static func _move_fork(state: BattleState) -> void:
	if state.fork == null:
		return
	state.fork.z -= state.march_speed
	if state.fork.z > BattleRules.ALLY_FRONT_Z:
		return
	var i: int = state.fork_index()
	state.route = state.fork.routes[i]
	state.emit("route", {"id": state.fork.id, "route": state.route, "index": i})
	# ADR-0023: the army takes the branch road of that sign.
	state.branch = i
	state.branch_k = state.fork.routes.size()
	state.branch_z = BattleRules.BRANCH_LEN
	state.branch_run = 0
	state.emit("branch", {"index": i, "k": state.branch_k})
	state.fork = null

static func _start_wave(state: BattleState) -> void:
	var wave_def: Dictionary
	if not state.fixture_waves.is_empty():
		wave_def = state.fixture_waves.pop_front()
	else:
		if state.blitz:
			# ADR-0021: each generated wave of a blitz game marches faster.
			state.march_speed = mini(BattleRules.MARCH_START + BattleRules.MARCH_RAMP * state.wave, BattleRules.MARCH_MAX)
		# ADR-0022: the route picked at the last fork shapes this wave.
		state.wave_route = state.route
		state.route = -1
		if state.wave_route == BattleRules.AMBUSH:
			# ADR-0022 (review): the ambush road opens in a long FRENZY.
			state.streak = 0
			state.frenzy_ticks = BattleRules.FRENZY_TICKS * 3 / 2
			state.emit("frenzy", {"ticks": state.frenzy_ticks})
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
				_spawn_strip(state, ev["panels"] as Array, ev.get("slide", []) as Array)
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
	if bool(ev.get("bounty", false)):
		state.bounty_id = group.soldiers.id[0]
	state.emit("group_spawn", {"id": gid, "count": count, "x": x})

static func _spawn_strip(state: BattleState, panels: Array, slide: Array = []) -> void:
	var sid: int = state.new_id()
	var span := Vector2i(0, BattleRules.TRACK_W)
	if _meets_in_branch(state):
		# ADR-0023: a strip that meets the army on its branch road is built across that road only.
		span = BattleState.branch_span(state.branch, state.branch_k)
		slide = []
	var strip: GateStrip = GateStrip.make(sid, BattleRules.STRIP_SPAWN_Z, state.wave, panels, span.x, span.y)
	strip.spawn_tick = state.tick
	if slide.size() == 2:
		strip.slide_amp = int(slide[0])
		strip.slide_period = int(slide[1])
	state.strips.append(strip)
	Gates.on_strip_spawned(state, strip)
	state.emit("strip_spawn", {"id": sid})

## ADR-0023: something spawned at STRIP_SPAWN_Z now reaches the army before its branch rejoins.
static func _meets_in_branch(state: BattleState) -> bool:
	return state.blitz and state.branch != -1 \
		and state.branch_z >= BattleRules.STRIP_SPAWN_Z + BattleRules.BRANCH_STRIP_SLACK

static func _spawn_pickup(state: BattleState, ev: Dictionary) -> void:
	var weapon: int = BattleRules.WEAPON_NAMES.find(String(ev["weapon"]))
	var id: int = state.new_id()
	var px: int = int(ev["x"])
	if _meets_in_branch(state):
		# ADR-0023: a pickup that meets the army on its branch road lies on that road.
		var sp: Vector2i = BattleState.branch_span(state.branch, state.branch_k)
		if sp.y - sp.x <= BattleRules.PICKUP_W:
			px = (sp.x + sp.y) / 2
		else:
			px = clampi(px, sp.x + BattleRules.PICKUP_W / 2, sp.y - BattleRules.PICKUP_W / 2)
	var pickup: Pickup = Pickup.new(id, BattleRules.STRIP_SPAWN_Z, px, weapon)
	pickup.ticks = int(ev.get("ticks", BattleRules.WEAPON_TICKS))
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
## ADR-0021 (blitz): enemy speed is relative to the march, more and faster strips, gunners,
## two-bad strips, flip, golden and sliding gates.
static func _generate(state: BattleState) -> Array:
	var w: int = state.wave
	var army: int = state.allies.size()
	var blitz: bool = state.blitz
	var march: int = state.march_speed
	var budget: int = 4 + 8 * w + 3 * w * w + state.rng.next() % 4 + army * (1 + mini(w, BattleRules.ARMY_BUDGET_WAVES)) / BattleRules.ARMY_BUDGET_DIV
	var route: int = state.wave_route
	if route >= 0:
		budget = maxi(4, budget * BattleRules.ROUTE_BUDGET_PCT[route] / 100)
	var group_count: int = maxi(1 + state.rng.next() % mini(3, 1 + w / 2),
		(budget + BattleRules.GROUP_CAP - 1) / BattleRules.GROUP_CAP)
	var events: Array = []
	var base: int = budget / group_count
	var extra: int = budget % group_count
	var lead: int = BattleRules.GROUP_LEAD if w < 2 else 0
	for gi: int in range(group_count):
		var x: int = 1500 + state.rng.next() % 7001
		var speed: int
		if blitz:
			speed = mini(march + BattleRules.KIND_REL_SPEED[BattleRules.GRUNT] + state.rng.next() % 26, BattleRules.ENEMY_MAX_SPEED)
		else:
			speed = 130 + state.rng.next() % 21  # ADR-0019 (was 110 + % 41)
		var t: int = lead + gi * (40 + state.rng.next() % 41)  # ADR-0019 (was 60 + % 61)
		var count: int = base + (1 if gi < extra else 0)
		events.append({"t": t, "kind": "group", "count": count, "x": x, "speed": speed, "enemy": "grunt"})
	if w >= 2 or route == BattleRules.ARMORY:
		var brute_x: int = 1500 + state.rng.next() % 7001
		var brutes: int = maxi(1, w - 1) * (2 if route == BattleRules.ARMORY else 1)
		events.append({"t": 60, "kind": "group", "count": mini(BattleRules.KIND_GROUP_CAP[BattleRules.BRUTE], brutes),
			"x": brute_x, "speed": _kind_speed(BattleRules.BRUTE, march, blitz), "enemy": "brute"})
	if blitz and w >= 3:
		# ADR-0023: a pack of bombers charges the army; shoot them before they arrive.
		var bomber_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 50 + state.rng.next() % 60, "kind": "group", "count": mini(BattleRules.KIND_GROUP_CAP[BattleRules.BOMBER], 1 + w / 3),
			"x": bomber_x, "speed": _kind_speed(BattleRules.BOMBER, march, blitz), "enemy": "bomber"})
	if blitz and w >= 4 and route != BattleRules.SAFE:
		# ADR-0023: a shield wall shrugs off bullets; break it in a clash or with heavy weapons.
		var shield_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 30, "kind": "group", "count": mini(BattleRules.KIND_GROUP_CAP[BattleRules.SHIELD], 3 + 2 * (w - 4)),
			"x": shield_x, "speed": _kind_speed(BattleRules.SHIELD, march, blitz), "enemy": "shield"})
	if w >= 5:
		var giant_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 100, "kind": "group", "count": mini(6, (w - 2) / 3),
			"x": giant_x, "speed": _kind_speed(BattleRules.GIANT, march, blitz), "enemy": "giant"})
	if w % 5 == 4:
		events.append({"t": 140, "kind": "group", "count": 1, "x": 5000,
			"speed": _kind_speed(BattleRules.BOSS, march, blitz), "enemy": "boss"})
	if route == BattleRules.BOUNTY:
		# ADR-0022: the bounty target leads the wave; killing it pays BOUNTY_ALLIES.
		var target: int = BattleRules.BRUTE if w < 3 else (BattleRules.GIANT if w < 6 else BattleRules.BOSS)
		events.append({"t": 30, "kind": "group", "count": 1, "x": 5000,
			"speed": _kind_speed(target, march, blitz), "enemy": BattleRules.KIND_NAMES[target], "bounty": true})
	if route == BattleRules.AMBUSH:
		var ambush_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 40, "kind": "group", "count": mini(BattleRules.KIND_GROUP_CAP[BattleRules.GUNNER], 2 + w / 3),
			"x": ambush_x, "speed": _kind_speed(BattleRules.GUNNER, march, blitz), "enemy": "gunner"})
	if blitz and w >= 2 and route != BattleRules.SAFE:
		var gunner_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 80, "kind": "group", "count": mini(BattleRules.KIND_GROUP_CAP[BattleRules.GUNNER], 1 + w / 3),
			"x": gunner_x, "speed": _kind_speed(BattleRules.GUNNER, march, blitz), "enemy": "gunner"})
	var strip_count: int = 2 + mini(2, w / 2)
	var strip_gap: int = 80
	var flip_si: int = -1
	var golden_si: int = -1
	if blitz:
		strip_count = 3 + mini(3, w / 2)
		if route == BattleRules.SAFE:
			strip_count -= 1
		elif route == BattleRules.RICH:
			strip_count += 1
		strip_gap = maxi(52, 84 - 3 * w)
		if w >= 2 and route != BattleRules.SAFE:
			flip_si = state.rng.next() % strip_count
			if state.rng.next() % 2 == 0:
				golden_si = (flip_si + 1) % strip_count
		if (route == BattleRules.RICH or route == BattleRules.AMBUSH) and golden_si == -1:
			golden_si = strip_count - 1 if flip_si != strip_count - 1 else 0
	for si: int in range(strip_count):
		var t: int = 20 + si * strip_gap  # ADR-0019 (was 30 + si * 150); ADR-0021 blitz cadence
		var panel_count: int = 2 if w < 2 else 3
		var panels: Array = []
		var has_mul: bool = false
		for _pi: int in range(panel_count - 1):
			var r: int = state.rng.next() % 10
			if r < 6 or has_mul or route == BattleRules.SAFE:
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
		if route == BattleRules.SAFE:
			bad = ["sub", 2 + w]  # ADR-0022: the safe road's wrong pick only nicks the army
		if blitz and w >= 4 and panel_count == 3 and route != BattleRules.SAFE and state.rng.next() % 3 == 0 and si != flip_si and si != golden_si:
			# ADR-0021: two bad panels, never two divisions: the second good panel becomes a sub.
			# Never on the flip or golden strip, whose good panel can turn bad or be stolen.
			panels[1] = ["sub", 3 + w + army / BattleRules.SUB_ARMY_DIV]
		panels.insert(state.rng.next() % panel_count, bad)
		if si == flip_si:
			var period: int = maxi(60, 100 - 4 * w)
			var j: int = _first_good(panels)
			panels[j] = {"op": "mul" if w >= 3 else "add", "n": 3 if w >= 3 else 12 + 4 * w,
				"alt": ["div", 2], "flip": period, "flip_offset": (state.rng.next() % 2) * period}
		elif si == golden_si:
			var j: int = _strongest_good(panels)
			var op: String = String(panels[j][0])
			panels[j] = {"op": op, "n": 3 if op == "mul" else int(panels[j][1]) * 3 / 2, "golden": true}
		var ev: Dictionary = {"t": t, "kind": "strip", "panels": panels}
		if blitz and route == BattleRules.RICH:
			ev["slide"] = [mini(1300, 700 + 100 * w), maxi(130, 200 - 8 * w)]  # the rich road's gates move
		elif blitz and w >= 3 and state.rng.next() % 2 == 0:
			ev["slide"] = [mini(1300, 600 + 100 * (w - 3)), maxi(130, 200 - 8 * (w - 3))]
		events.append(ev)
	if route == BattleRules.ARMORY:
		var armory_weapon: String = ["heavy", "spread", "laser", "rocket"][state.rng.next() % 4]
		events.append({"t": 20, "kind": "pickup", "x": 3500 + state.rng.next() % 3001, "weapon": armory_weapon, "ticks": BattleRules.ARMORY_WEAPON_TICKS})
	if w >= 1:
		var weapon: String = String(BattleRules.WEAPON_NAMES[1 + state.rng.next() % (5 if blitz else 3)])  # ADR-0023: laser and rocket in blitz
		var pickup_x: int = 1500 + state.rng.next() % 7001
		events.append({"t": 60, "kind": "pickup", "x": pickup_x, "weapon": weapon})
	return events

static func _kind_speed(kind: int, march: int, blitz: bool) -> int:
	if blitz:
		return mini(march + BattleRules.KIND_REL_SPEED[kind], BattleRules.ENEMY_MAX_SPEED)
	return BattleRules.KIND_SPEED[kind]

static func _first_good(panels: Array) -> int:
	for j: int in panels.size():
		if typeof(panels[j]) == TYPE_ARRAY and GatePanel.is_good(String(panels[j][0])):
			return j
	return 0

## The mul panel if any, else the largest add (first on ties).
static func _strongest_good(panels: Array) -> int:
	var best: int = -1
	for j: int in panels.size():
		if typeof(panels[j]) != TYPE_ARRAY:
			continue
		var op: String = String(panels[j][0])
		if op == "mul":
			return j
		if op == "add" and (best < 0 or int(panels[j][1]) > int(panels[best][1])):
			best = j
	return maxi(best, 0)
