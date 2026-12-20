extends GdTest
## Worker `waves`: wave sequencing, spawning and clear check (contract "Waves").
## Drives Waves directly (tick-order steps 3 and 11) so the tests do not depend on
## the formation, gates, melee or fire subsystems or their stub results.

const FX_A: Dictionary = {"events": [
	{"t": 0, "kind": "group", "count": 3, "x": 5000, "speed": 100},
	{"t": 30, "kind": "strip", "panels": [["add", 10], ["mul", 2]]},
]}
const FX_B1: Dictionary = {"events": [
	{"t": 0, "kind": "group", "count": 7, "x": 3000, "speed": 90},
]}
const FX_B2: Dictionary = {"events": [
	{"t": 5, "kind": "strip", "panels": [["div", 2], ["add", 9]]},
]}

func _mk_state(p_seed: int, p_waves: Array = []) -> BattleState:
	var st := BattleState.new()
	st.seed = p_seed
	st.rng = Xorshift32.new(p_seed)
	for _i: int in range(BattleRules.START_ALLIES):
		st.allies.add(st.new_id(), BattleRules.START_X, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
	st.fixture_waves = p_waves.duplicate(true)
	return st

## One tick of the wave-relevant tick-order steps (3 and 11) plus the tick increment.
func _tick(st: BattleState) -> void:
	st.events = []
	Waves.update(st)
	Waves.check_clear(st)
	st.tick += 1

func _kill_all(st: BattleState) -> void:
	for g: EnemyGroup in st.groups:
		for i: int in g.soldiers.size():
			g.soldiers.hp[i] = 0
	st.remove_dead()
	st.events = []

func test_fixture_wave_spawns_on_exact_ticks() -> void:
	var st := _mk_state(1, [FX_A])
	_tick(st)  # tick 0: wave 0 starts; the t=0 group spawns
	assert_eq(st.events.size(), 2, "tick 0 event count")
	assert_eq(String(st.events[0]["type"]), "wave_start", "tick 0 first event")
	assert_eq(int(st.events[0]["wave"]), 0, "wave_start wave")
	assert_eq(int(st.events[0]["tick"]), 0, "wave_start tick")
	assert_eq(String(st.events[1]["type"]), "group_spawn", "tick 0 second event")
	assert_eq(int(st.events[1]["count"]), 3, "group count")
	assert_eq(int(st.events[1]["x"]), 5000, "group x")
	assert_eq(st.groups.size(), 1, "groups in state")
	var g: EnemyGroup = st.groups[0]
	assert_eq(g.z, BattleRules.SPAWN_Z, "group spawn z")
	assert_eq(g.speed, 100, "group speed")
	assert_eq(g.wave, 0, "group wave")
	assert_eq(g.id, int(st.events[1]["id"]), "group_spawn id matches")
	assert_eq(g.soldiers.size(), 3, "soldier count")
	var ally_ids: Dictionary = {}
	for id: int in st.allies.id:
		ally_ids[id] = true
	for i: int in range(g.soldiers.size()):
		assert_eq(g.soldiers.team, BattleRules.ENEMY, "enemy team")
		assert_eq(g.soldiers.hp[i], BattleRules.ENEMY_HP, "enemy hp")
		assert_eq(g.soldiers.slot[i], i, "slot index")
		assert_eq(g.soldiers.group_id, g.id, "group id link")
		assert_true(not ally_ids.has(g.soldiers.id[i]), "fresh unique soldier id")
	assert_eq(int(st.wave_tick), 1, "wave_tick advanced")
	for i: int in range(29):
		_tick(st)  # ticks 1..29: nothing due
	assert_true(st.strips.is_empty(), "strip not spawned before t=30")
	_tick(st)  # tick 30: the strip spawns
	assert_eq(st.events.size(), 1, "tick 30 event count")
	assert_eq(String(st.events[0]["type"]), "strip_spawn", "strip_spawn")
	assert_eq(int(st.events[0]["tick"]), 30, "strip_spawn tick")
	assert_eq(st.strips.size(), 1, "strip count")
	var strip: GateStrip = st.strips[0]
	assert_eq(int(strip.id), int(st.events[0]["id"]), "strip_spawn id matches")
	assert_eq(strip.z, BattleRules.STRIP_SPAWN_Z, "strip spawn z")
	assert_eq(strip.wave, 0, "strip wave")
	assert_eq(strip.panels.size(), 2, "panel count")
	assert_eq(strip.panels[0].op, "add", "panel 0 op")
	assert_eq(strip.panels[0].n, 10, "panel 0 n")
	assert_eq(strip.panels[1].op, "mul", "panel 1 op")
	assert_eq(strip.panels[1].n, 2, "panel 1 n")

func test_wave0_starts_on_first_tick() -> void:
	var st := BattleState.new()
	assert_eq(st.wave_tick, -1, "fresh state wave_tick")
	assert_eq(st.gap_remaining, 0, "fresh state gap_remaining")
	st.rng = Xorshift32.new(1)
	Waves.update(st)
	assert_eq(String(st.events[0]["type"]), "wave_start", "wave 0 starts on the first tick")
	assert_eq(int(st.events[0]["wave"]), 0, "wave 0")
	assert_eq(int(st.wave), 0, "wave index")
	assert_eq(int(st.gap_remaining), 0, "gap reset at start")
	assert_eq(int(st.wave_tick), 1, "wave_tick after start")

func test_generated_seed1_identical_across_two_runs() -> void:
	var a := _mk_state(1)
	var b := _mk_state(1)
	var ea: Array = []
	var eb: Array = []
	for i: int in range(60):
		_tick(a)
		_tick(b)
		ea.append_array(a.events)
		eb.append_array(b.events)
	_kill_all(a)
	_kill_all(b)
	for i: int in range(BattleRules.WAVE_GAP + 60):
		_tick(a)
		_tick(b)
		ea.append_array(a.events)
		eb.append_array(b.events)
	assert_true(not ea.is_empty(), "events were produced")
	assert_eq(ea, eb, "event streams identical")
	assert_eq(a.rng.state, b.rng.state, "rng state identical")
	assert_eq(a.canonical(), b.canonical(), "canonical state identical")

func test_generated_budgets_w0_to_w4() -> void:
	var st := _mk_state(1)
	var budgets: Array[int] = []
	for w: int in range(5):
		assert_eq(int(st.wave), w, "wave index before start")
		var probe := Xorshift32.new(st.rng.state)
		var expected: int = 6 + 5 * w + 2 * w * w + probe.next() % 4
		budgets.append(expected)
		Waves.update(st)  # the gap hits 0 here: wave w starts
		assert_eq(int(st.wave_tick), 1, "wave %d started" % w)
		var guard: int = 0
		while not st.pending.is_empty() and guard < 500:
			_tick(st)
			guard += 1
		assert_true(st.pending.is_empty(), "wave %d events emitted" % w)
		var total: int = 0
		for g: EnemyGroup in st.groups:
			total += g.soldiers.size()
		assert_eq(total, expected, "wave %d budget" % w)
		_kill_all(st)
		Waves.check_clear(st)
		assert_eq(int(st.gap_remaining), BattleRules.WAVE_GAP, "gap after clear")
		for i: int in range(BattleRules.WAVE_GAP - 1):
			Waves.update(st)
		assert_eq(int(st.gap_remaining), 1, "gap before next start")
	print("test_waves: seed 1 generated budgets w0..w4 = ", budgets)
func test_generated_strip_panels() -> void:
	var st := _mk_state(1)
	for w: int in range(5):
		Waves.update(st)  # start wave w
		var guard: int = 0
		while not st.pending.is_empty() and guard < 500:
			_tick(st)
			guard += 1
		assert_true(st.pending.is_empty(), "wave %d events emitted" % w)
		var strips: Array = []
		for s: GateStrip in st.strips:
			if s.wave == w:
				strips.append(s)
		assert_eq(strips.size(), 2 if w >= 2 else 1, "wave %d strip count" % w)
		for s: GateStrip in strips:
			assert_eq(s.panels.size(), 3 if w >= 3 else 2, "wave %d panel count" % w)
			var has_add_mul: bool = false
			for p: GatePanel in s.panels:
				assert_true(p.op in ["add", "sub", "mul", "div"], "valid op")
				if p.op == "add" or p.op == "mul":
					has_add_mul = true
				match p.op:
					"add":
						assert_true(p.n >= 5 and p.n <= 15, "add n range")
					"mul":
						assert_true(p.n >= 2 and p.n <= 3, "mul n range")
					"sub":
						assert_true(p.n >= 3 and p.n <= 12, "sub n range")
					"div":
						assert_eq(p.n, 2, "div n")
			assert_true(has_add_mul, "wave %d strip has an add/mul panel" % w)
		_kill_all(st)
		Waves.check_clear(st)
		for i: int in range(BattleRules.WAVE_GAP - 1):
			Waves.update(st)

func test_wave_clears_only_after_last_group_dies() -> void:
	var st := _mk_state(1, [{"events": [
		{"t": 0, "kind": "group", "count": 2, "x": 4000, "speed": 100},
		{"t": 0, "kind": "group", "count": 2, "x": 6000, "speed": 120},
	]}])
	_tick(st)  # tick 0: both groups spawn; equal t keeps fixture order
	assert_eq(st.groups.size(), 2, "two groups spawned")
	assert_eq(st.groups[0].x, 4000, "stable order: first fixture group first")
	assert_eq(st.groups[1].x, 6000, "stable order: second fixture group second")
	assert_eq(st.wave_group_ids.size(), 2, "wave group ids tracked")
	for i: int in st.groups[0].soldiers.size():
		st.groups[0].soldiers.hp[i] = 0
	st.remove_dead()
	st.events = []
	Waves.check_clear(st)
	assert_true(st.events.is_empty(), "no wave_cleared while one group lives")
	assert_eq(int(st.wave_tick), 1, "wave still running")
	assert_eq(int(st.wave), 0, "wave not incremented yet")
	for i: int in st.groups[0].soldiers.size():
		st.groups[0].soldiers.hp[i] = 0
	st.remove_dead()
	st.events = []
	Waves.check_clear(st)
	assert_eq(st.events.size(), 1, "wave_cleared after the last group dies")
	assert_eq(String(st.events[0]["type"]), "wave_cleared", "event type")
	assert_eq(int(st.events[0]["wave"]), 0, "cleared wave")
	assert_eq(int(st.wave), 1, "wave incremented")
	assert_eq(int(st.wave_tick), -1, "gap mode after clear")
	assert_eq(int(st.gap_remaining), BattleRules.WAVE_GAP, "gap set to WAVE_GAP")

func test_next_wave_starts_exactly_wave_gap_ticks_later() -> void:
	var st := _mk_state(1, [{"events": [
		{"t": 0, "kind": "group", "count": 2, "x": 4000, "speed": 100},
	]}])
	_tick(st)  # tick 0: wave 0 starts, group spawns
	for i: int in st.groups[0].soldiers.size():
		st.groups[0].soldiers.hp[i] = 0
	st.remove_dead()
	st.events = []
	_tick(st)  # tick 1: wave_cleared
	assert_eq(st.events.size(), 1, "wave_cleared at tick 1")
	assert_eq(String(st.events[0]["type"]), "wave_cleared", "cleared")
	assert_eq(int(st.events[0]["tick"]), 1, "cleared tick")
	var cleared_tick: int = int(st.events[0]["tick"])
	var started_tick: int = -1
	for i: int in range(BattleRules.WAVE_GAP + 2):
		_tick(st)
		for ev: Dictionary in st.events:
			if String(ev["type"]) == "wave_start":
				started_tick = int(ev["tick"])
	assert_eq(started_tick, cleared_tick + BattleRules.WAVE_GAP, "next wave starts WAVE_GAP ticks later")
	assert_eq(int(st.wave), 1, "wave 1 is running")

func test_fixture_waves_used_before_generated() -> void:
	var st := _mk_state(1, [FX_B1, FX_B2])
	_tick(st)  # tick 0: wave 0 = first fixture (group of 7 at t=0)
	assert_eq(st.events.size(), 2, "wave 0 events")
	assert_eq(int(st.events[0]["wave"]), 0, "wave 0 started")
	assert_eq(st.groups.size(), 1, "fixture group")
	assert_eq(st.groups[0].soldiers.size(), 7, "fixture count 7")
	assert_eq(st.groups[0].x, 3000, "fixture x")
	assert_eq(int(st.fixture_waves.size()), 1, "one fixture left")
	for i: int in st.groups[0].soldiers.size():
		st.groups[0].soldiers.hp[i] = 0
	st.remove_dead()
	st.events = []
	_tick(st)  # tick 1: wave_cleared
	assert_eq(String(st.events[0]["type"]), "wave_cleared", "cleared wave 0")
	assert_eq(int(st.wave), 1, "wave 1")
	var saw_wave1_start: bool = false
	var strip_spawn: Dictionary = {}
	for i: int in range(130):
		_tick(st)  # ticks 2..131
		for ev: Dictionary in st.events:
			var ty: String = String(ev["type"])
			if ty == "wave_start" and int(ev["wave"]) == 1:
				saw_wave1_start = true
				assert_eq(int(ev["tick"]), 121, "wave 1 starts at tick 121")
			elif ty == "strip_spawn":
				strip_spawn = ev
	assert_true(saw_wave1_start, "wave 1 started (second fixture)")
	assert_true(strip_spawn.has("id"), "fixture strip spawned")
	assert_eq(int(strip_spawn["tick"]), 126, "fixture strip at wave t=5 -> tick 126")
	assert_eq(st.strips.size(), 1, "one strip")
	assert_eq(st.strips[0].wave, 1, "strip belongs to wave 1")
	assert_eq(st.strips[0].panels.size(), 2, "fixture panel count")
	assert_eq(st.strips[0].panels[0].op, "div", "fixture panel 0 op")
	assert_eq(st.strips[0].panels[0].n, 2, "fixture panel 0 n")
	assert_eq(st.strips[0].panels[1].op, "add", "fixture panel 1 op")
	assert_eq(st.strips[0].panels[1].n, 9, "fixture panel 1 n")
	assert_eq(int(st.fixture_waves.size()), 0, "fixtures used up")
	# Wave 1 has no groups, so it clears when its strip event fires; wave 2 is then
	# generated from the seed-1 stream, which the fixtures never touched.
	assert_eq(int(st.wave), 2, "wave 2 reached")
	var probe := Xorshift32.new(1)
	var expected_budget: int = 6 + 5 * 2 + 2 * 2 * 2 + probe.next() % 4
	for i: int in range(120):
		_tick(st)  # ticks 132..251; wave 2 starts at tick 246
	var gen_groups: Array = []
	for g: EnemyGroup in st.groups:
		if g.wave == 2:
			gen_groups.append(g)
	assert_true(not gen_groups.is_empty(), "wave 2 generated groups exist")
	var total: int = 0
	for g: EnemyGroup in st.groups:
		total += g.soldiers.size()
	for ev: Dictionary in st.pending:
		if String(ev["kind"]) == "group":
			total += int(ev["count"])
	assert_eq(total, expected_budget, "wave 2 budget uses the untouched seed-1 stream")
	for g: EnemyGroup in gen_groups:
		assert_eq(g.wave, 2, "generated group wave")

## Orchestrator regression: the harmful panel's side must vary, or "always go left" beats every strip.
func test_bad_panel_side_varies() -> void:
	var seen: Dictionary = {}
	for seed: int in range(1, 21):
		var st := BattleState.new()
		st.rng = Xorshift32.new(seed)
		for w: int in 4:
			st.wave = w
			for ev: Dictionary in Waves._generate(st):
				if ev["kind"] != "strip":
					continue
				var panels: Array = ev["panels"]
				for i: int in panels.size():
					if panels[i][0] == "sub" or panels[i][0] == "div":
						seen["%d/%d" % [i, panels.size()]] = true
	assert_true(seen.has("0/2") and seen.has("1/2"), "bad panel on both sides of 2-panel strips: %s" % str(seen.keys()))
	assert_true(seen.has("0/3") and seen.has("1/3") and seen.has("2/3"), "bad panel in all 3 slots: %s" % str(seen.keys()))
