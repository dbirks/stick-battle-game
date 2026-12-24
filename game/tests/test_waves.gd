extends GdTest
## Contract "Waves": deterministic recipe, spawning, holds, and enemy types.

const SEED: int = 12345

func _mk_state(p_seed: int, p_waves: Array = []) -> BattleState:
	var st: BattleState = BattleState.new()
	st.seed = p_seed
	st.rng = Xorshift32.new(p_seed)
	for _i: int in range(BattleRules.START_ALLIES):
		st.allies.add(st.new_id(), BattleRules.START_X, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
	st.fixture_waves = p_waves.duplicate(true)
	return st

func _update_only(st: BattleState) -> void:
	st.events = []
	Waves.update(st)
	st.tick += 1

func _tick(st: BattleState) -> void:
	st.events = []
	Waves.update(st)
	Waves.check_clear(st)
	st.tick += 1

## Independent hand-coding of the recipe. Each rng.next() is a required draw, even
## when a later arithmetic operation makes its value irrelevant (the first group's t).
func _expected_wave(w: int, rng: Xorshift32, army: int) -> Array:
	var events: Array = []
	var budget: int = 4 + 8 * w + 3 * w * w + rng.next() % 4 + army * (1 + mini(w, BattleRules.ARMY_BUDGET_WAVES)) / BattleRules.ARMY_BUDGET_DIV
	var group_count: int = maxi(1 + rng.next() % mini(3, 1 + w / 2),
		(budget + BattleRules.GROUP_CAP - 1) / BattleRules.GROUP_CAP)
	var base: int = budget / group_count
	var extra: int = budget % group_count
	var lead: int = BattleRules.GROUP_LEAD if w < 2 else 0
	for gi: int in range(group_count):
		var x: int = 1500 + rng.next() % 7001
		var speed: int = 130 + rng.next() % 21
		var t: int = lead + gi * (40 + rng.next() % 41)
		events.append({"t": t, "kind": "group", "count": base + (1 if gi < extra else 0),
			"x": x, "speed": speed, "enemy": "grunt"})
	if w >= 2:
		events.append({"t": 60, "kind": "group", "count": mini(12, w - 1),
			"x": 1500 + rng.next() % 7001, "speed": BattleRules.KIND_SPEED[BattleRules.BRUTE], "enemy": "brute"})
	if w >= 5:
		events.append({"t": 100, "kind": "group", "count": mini(6, (w - 2) / 3),
			"x": 1500 + rng.next() % 7001, "speed": BattleRules.KIND_SPEED[BattleRules.GIANT], "enemy": "giant"})
	if w % 5 == 4:
		events.append({"t": 140, "kind": "group", "count": 1, "x": 5000,
			"speed": BattleRules.KIND_SPEED[BattleRules.BOSS], "enemy": "boss"})
	for si: int in range(2 + mini(2, w / 2)):
		var panel_count: int = 2 if w < 2 else 3
		var panels: Array = []
		var has_mul: bool = false
		for _pi: int in range(panel_count - 1):
			var r: int = rng.next() % 10
			if r < 6 or has_mul:
				panels.append(["add", 3 + 2 * w + rng.next() % (8 + 2 * w)])
			else:
				var m3: int = rng.next() % 2
				panels.append(["mul", 2 + (m3 if w >= BattleRules.MUL3_WAVE else 0)])
				has_mul = true
		var bad_r: int = rng.next() % 3
		var bad: Array = ["div", 2]
		if bad_r == 0:
			var sub_n: int = 3 + w + rng.next() % (5 + w) + army / BattleRules.SUB_ARMY_DIV
			bad = ["sub", sub_n] if w >= 1 else ["div", 2]
		elif bad_r == 2:
			bad = ["div", 3 if w >= 4 else 2]
		panels.insert(rng.next() % panel_count, bad)
		events.append({"t": 20 + si * 80, "kind": "strip", "panels": panels})
	if w >= 1:
		var weapon_names: Array[String] = ["rapid", "spread", "heavy"]
		var weapon: String = weapon_names[rng.next() % 3]
		var x: int = 1500 + rng.next() % 7001
		events.append({"t": 60, "kind": "pickup", "x": x, "weapon": weapon})
	return events

func test_generated_waves_match_hand_recipe() -> void:
	var st: BattleState = _mk_state(SEED)
	var expected_rng: Xorshift32 = Xorshift32.new(SEED)
	# Waves 0, 2, 4, 5 and 9 are required checkpoints; checking the whole prefix also
	# verifies that skipped waves consume the same RNG stream in the real generator.
	for w: int in range(10):
		st.wave = w
		var expected: Array = _expected_wave(w, expected_rng, st.allies.size())
		assert_eq(Waves._generate(st), expected, "generated wave %d events" % w)
		assert_eq(st.rng.state, expected_rng.state, "generated wave %d RNG state" % w)

func test_generated_enemy_and_pickup_presence() -> void:
	for w: int in range(10):
		var st: BattleState = BattleState.new()
		st.wave = w
		st.rng = Xorshift32.new(77 + w)
		var groups: Dictionary = {}
		var has_pickup: bool = false
		for ev: Dictionary in Waves._generate(st):
			if ev["kind"] == "group":
				groups[String(ev["enemy"])] = int(ev["count"])
			elif ev["kind"] == "pickup":
				has_pickup = true
		assert_eq(groups.has("brute"), w >= 2, "brute presence wave %d" % w)
		assert_eq(groups.has("giant"), w >= 5, "giant presence wave %d" % w)
		assert_eq(groups.has("boss"), w % 5 == 4, "boss presence wave %d" % w)
		assert_eq(has_pickup, w >= 1, "pickup presence wave %d" % w)
		if w >= 2:
			assert_eq(int(groups["brute"]), mini(12, w - 1), "brute count wave %d" % w)
		if w >= 5:
			assert_eq(int(groups["giant"]), mini(6, (w - 2) / 3), "giant count wave %d" % w)

func test_group_kind_hp_and_big_group_spacing() -> void:
	var st: BattleState = _mk_state(1, [{"events": [
		{"t": 0, "kind": "group", "count": 4, "x": 5000, "speed": 110, "enemy": "brute"},
	]}])
	_update_only(st)
	assert_eq(st.groups.size(), 1, "one brute group")
	var g: EnemyGroup = st.groups[0]
	assert_eq(g.kind, BattleRules.BRUTE, "group kind")
	# n=4 has three columns. Size 2 makes HALF_SPACING=450 and row spacing=900.
	var expected_x: Array[int] = [4100, 5000, 5900, 4100]
	var expected_z: Array[int] = [70000, 70000, 70000, 70900]
	for i: int in range(g.soldiers.size()):
		assert_eq(g.soldiers.hp[i], BattleRules.KIND_HP[BattleRules.BRUTE], "brute hp")
		assert_eq(g.soldiers.kind[i], BattleRules.BRUTE, "soldier kind")
		assert_eq(g.soldiers.x[i], expected_x[i], "big-group x slot %d" % i)
		assert_eq(g.soldiers.z[i], expected_z[i], "big-group z slot %d" % i)

func test_pickup_spawn_is_centered_and_id_ordered() -> void:
	var st: BattleState = _mk_state(1, [{"events": [
		{"t": 0, "kind": "pickup", "x": 3000, "weapon": "rapid"},
		{"t": 0, "kind": "pickup", "x": 7000, "weapon": "heavy"},
	]}])
	_update_only(st)
	assert_eq(st.pickups.size(), 2, "two pickups")
	assert_eq(st.pickups[0].z, BattleRules.STRIP_SPAWN_Z, "pickup z")
	assert_eq(st.pickups[0].x0, 1800, "pickup left edge")
	assert_eq(st.pickups[0].x1, 4200, "pickup right edge")
	assert_eq(st.pickups[0].weapon, BattleRules.RAPID, "rapid index")
	assert_eq(st.pickups[1].weapon, BattleRules.HEAVY, "heavy index")
	assert_true(st.pickups[0].id < st.pickups[1].id, "pickups appended in id order")
	assert_eq(int(st.events[1]["weapon"]), BattleRules.RAPID, "pickup_spawn weapon index")
	assert_eq(int(st.events[2]["weapon"]), BattleRules.HEAVY, "second pickup_spawn weapon index")
	assert_eq(int(st.events[1]["id"]), st.pickups[0].id, "first pickup id event")
	assert_eq(int(st.events[2]["id"]), st.pickups[1].id, "second pickup id event")

func test_strip_spacing_hold_waits_for_later_strip() -> void:
	var st: BattleState = _mk_state(1, [{"events": [
		{"t": 0, "kind": "strip", "panels": [["add", 3], ["sub", 2]]},
		{"t": 0, "kind": "strip", "panels": [["add", 4], ["div", 2]]},
		{"t": 0, "kind": "pickup", "x": 5000, "weapon": "spread"},
	]}])
	_update_only(st)
	assert_eq(st.strips.size(), 1, "first strip spawns")
	assert_eq(st.pending.size(), 1, "second strip waits behind the newest strip")
	assert_eq(st.pickups.size(), 1, "pickup does not wait behind a held strip")
	# 54000 - 9000 = 45000; a strip above that z still blocks the next one.
	st.strips[0].z = BattleRules.STRIP_SPAWN_Z - BattleRules.STRIP_MIN_GAP + 1
	_update_only(st)
	assert_eq(st.strips.size(), 1, "strip remains held above the spacing threshold")
	st.strips[0].z = BattleRules.STRIP_SPAWN_Z - BattleRules.STRIP_MIN_GAP
	_update_only(st)
	assert_eq(st.strips.size(), 2, "second strip spawns at the threshold")
	assert_eq(st.pending.size(), 0, "both strip events emitted")
	assert_true(st.strips[0].id < st.strips[1].id, "strips remain in id order")

func test_fixture_order_and_wave_clear_gap() -> void:
	var st: BattleState = _mk_state(1, [{"events": [
		{"t": 0, "kind": "group", "count": 2, "x": 4000, "speed": 100},
		{"t": 0, "kind": "group", "count": 2, "x": 6000, "speed": 100},
	]}])
	_tick(st)
	assert_eq(st.groups.size(), 2, "both fixture groups spawn")
	assert_eq(st.groups[0].x, 4000, "first fixture event keeps pending order")
	assert_eq(st.groups[1].x, 6000, "second fixture event keeps pending order")
	for g: EnemyGroup in st.groups:
		for i: int in range(g.soldiers.size()):
			g.soldiers.hp[i] = 0
	st.remove_dead()
	_tick(st)
	assert_eq(int(st.wave), 1, "cleared wave advances")
	assert_eq(int(st.gap_remaining), BattleRules.WAVE_GAP, "gap starts after clear")
	for _i: int in range(BattleRules.WAVE_GAP - 1):
		_tick(st)
	assert_eq(int(st.gap_remaining), 1, "gap counts down exactly")
	_tick(st)
	assert_eq(int(st.wave_tick), 1, "next wave starts when gap reaches zero")
	assert_eq(String(st.events[0]["type"]), "wave_start", "next wave_start event")

func test_alive_cap_holds_groups_in_order() -> void:
	var st: BattleState = _mk_state(1, [{"events": [
		{"t": 0, "kind": "group", "count": 1, "x": 4000, "speed": 100},
		{"t": 0, "kind": "group", "count": 1, "x": 6000, "speed": 100},
	]}])
	var blockers: Array[EnemyGroup] = []
	for b: int in range(3):
		var blocker: EnemyGroup = EnemyGroup.new(6 + b, 5000, BattleRules.SPAWN_Z, 100, -1)
		for i: int in range(BattleRules.GROUP_CAP):
			blocker.soldiers.add(1000 + b * BattleRules.GROUP_CAP + i, 5000, BattleRules.SPAWN_Z,
				BattleRules.KIND_HP[BattleRules.GRUNT])
		st.groups.append(blocker)
		blockers.append(blocker)
	st.next_id = 9
	_update_only(st)
	assert_eq(st.pending.size(), 2, "both groups wait at the alive cap")
	blockers[2].soldiers.truncate(BattleRules.GROUP_CAP - 1)
	_update_only(st)
	assert_eq(st.groups.size(), 4, "first group fills the available room")
	assert_eq(st.pending.size(), 1, "later group still waits")
	blockers[2].soldiers.truncate(BattleRules.GROUP_CAP - 2)
	_update_only(st)
	assert_eq(st.groups.size(), 5, "later group spawns after more room appears")
	assert_eq(st.pending.size(), 0, "held groups eventually emit")


## ADR-0019: generated games march strips and pickups at GEN_MARCH_SPEED; fixtures keep GATE_SPEED.
func test_march_speed_defaults_and_motion() -> void:
	var gen := BattleWorld.new()
	gen.reset(3)
	assert_eq(gen.state.march_speed, BattleRules.GEN_MARCH_SPEED, "generated game marches fast")
	assert_eq(int(gen.canonical().get("march_speed", -1)), BattleRules.GEN_MARCH_SPEED, "non-default speed is serialised")
	var fix := BattleWorld.new()
	fix.reset(3, {"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [["add", 1], ["add", 2]]}]}]})
	assert_eq(fix.state.march_speed, BattleRules.GATE_SPEED, "fixture keeps GATE_SPEED")
	assert_true(not fix.canonical().has("march_speed"), "default speed is not serialised, so fixture hashes hold")
	var fast := BattleWorld.new()
	fast.reset(3, {"march_speed": 150, "waves": [{"events": [{"t": 0, "kind": "strip", "panels": [["add", 1], ["add", 2]]},
		{"t": 0, "kind": "pickup", "x": 5000, "weapon": "rapid"}]}]})
	fast.step()
	assert_eq(fast.state.strips[0].z, BattleRules.STRIP_SPAWN_Z - 150, "strip moves march_speed per tick")
	assert_eq(fast.state.pickups[0].z, BattleRules.STRIP_SPAWN_Z - 150, "pickup moves march_speed per tick")
	assert_true(BattleWorld.parse_fixture({"march_speed": 10}).has("error"), "march_speed below 30 rejected")
	assert_eq(int((BattleWorld.parse_fixture({"march_speed": 150})["fixture"] as Dictionary)["march_speed"]), 150, "march_speed parsed")
