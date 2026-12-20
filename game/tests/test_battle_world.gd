extends GdTest
## Orchestrator-owned: BattleWorld shape, fixture parsing and hash stability.

func test_reset_shape() -> void:
	var w := BattleWorld.new()
	w.reset(7, {"allies": 12, "squad_x": 3000})
	var c: Dictionary = w.canonical()
	assert_eq(c["schema"], 3, "schema")
	assert_eq((c["allies"] as Array).size(), 12, "ally rows")
	assert_eq(c["seed"], 7, "seed")
	var keys: Array = c.keys()
	keys.sort()
	assert_eq(keys, ["allies", "ally_losses", "bullets", "fixture_waves", "gap_remaining", "groups", "kills", "next_id", "pending", "phase", "rng", "schema", "seed", "squad_x", "strips", "target_x", "tick", "wave", "wave_group_ids", "wave_tick"], "keys")

func test_same_seed_same_hash() -> void:
	var a := BattleWorld.new()
	var b := BattleWorld.new()
	a.reset(3)
	b.reset(3)
	for i: int in 300:
		a.step()
		b.step()
	assert_eq(a.state_hash(), b.state_hash(), "hash after 300 ticks")
	assert_eq(a.canonical()["tick"], 300, "tick")

func test_parse_fixture() -> void:
	assert_true(BattleWorld.parse_fixture({"allies": 0}).has("error"), "allies 0 rejected")
	assert_true(BattleWorld.parse_fixture({"bogus": 1}).has("error"), "unknown key rejected")
	assert_true(BattleWorld.parse_fixture({"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [["mul", 1], ["add", 3]]}]}]}).has("error"), "mul 1 rejected")
	var ok: Dictionary = BattleWorld.parse_fixture({"allies": 10.0, "waves": [{"events": [{"t": 0, "kind": "group", "count": 20, "x": 5000, "speed": 90}, {"t": 30, "kind": "strip", "panels": [["add", 12], ["mul", 2]]}]}]})
	assert_true(ok.has("fixture"), "valid fixture accepted: %s" % str(ok))
	assert_eq(ok["fixture"]["allies"], 10, "allies normalized to int")


func test_bullets_hit_across_formation_column_parity() -> void:
	# Regression (2026-12-20): with HIT_RADIUS 220 < HALF_SPACING, 5 allies (3 cols) facing
	# an even-column group were offset by exactly 225 in x and every bullet missed.
	for count: int in [17, 18, 30, 31]:
		var w := BattleWorld.new()
		w.reset(1, {"allies": 5, "squad_x": 5000, "waves": [{"events": [
			{"t": 0, "kind": "group", "count": count, "x": 5000, "speed": 100}]}]})
		w.set_target_x(5000)
		var hits: int = 0
		for i: int in 540:
			for e: Dictionary in w.step():
				if e["type"] == "hit":
					hits += 1
		assert_true(hits > 20, "group of %d (%d cols) is hit by centered fire: %d hits" % [count, Formation.cols_for(count), hits])


func test_every_death_emits_exactly_one_kill() -> void:
	# Each soldier who dies emits exactly one kill event, kills counts them once, and a dead soldier never dies again.
	var w := BattleWorld.new()
	w.reset(3, {"allies": 12, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 60, "x": 5000, "speed": 150}]}]})
	w.set_target_x(5000)
	var seen: Dictionary = {}
	var enemy_kill_events: int = 0
	var duplicates: int = 0
	for i: int in 1500:
		for e: Dictionary in w.step():
			if e["type"] == "kill":
				if seen.has(e["id"]):
					duplicates += 1
				seen[e["id"]] = true
				if e["team"] == BattleRules.ENEMY:
					enemy_kill_events += 1
	assert_true(seen.size() > 20, "deaths happened: %d" % seen.size())
	assert_eq(duplicates, 0, "no soldier dies twice")
	assert_eq(enemy_kill_events, w.state.kills, "kills equals enemy kill events")


func test_allies_reach_a_gate_before_the_first_fight() -> void:
	# Regression (2026-12-20): in generated wave 0 the first group overtook the strip, took its
	# panel and engaged before the allies ever reached a gate, so 8 of 20 seeds were lost
	# whatever the player did. The player must always get the first gate choice.
	var first_engage: Array[int] = []
	for seed: int in range(1, 41):
		var w := BattleWorld.new()
		w.reset(seed, {})
		var outcome: String = ""
		for i: int in 3000:
			for e: Dictionary in w.step():
				if outcome.is_empty() and e["type"] == "gate" and e["team"] == BattleRules.ALLY:
					outcome = "gate"
				elif outcome.is_empty() and e["type"] == "engage":
					outcome = "engage"
			if not outcome.is_empty():
				break
		if outcome != "gate":
			first_engage.append(seed)
	assert_eq(first_engage, [] as Array[int], "seeds where a fight came before the first ally gate")


func test_generated_waves_respect_group_cap_and_budget() -> void:
	for wave: int in [0, 1, 5, 12, 20, 30, 40]:
		for seed: int in [1, 2, 3]:
			var world := BattleWorld.new()
			world.reset(seed, {})
			world.state.wave = wave
			var events: Array = Waves._generate(world.state)
			var total: int = 0
			for e: Dictionary in events:
				if e["kind"] == "group":
					assert_true(int(e["count"]) >= 1 and int(e["count"]) <= BattleRules.GROUP_CAP, "wave %d group size %d within 1..GROUP_CAP" % [wave, e["count"]])
					total += int(e["count"])
			var low: int = 6 + 5 * wave + 2 * wave * wave
			assert_true(total >= low and total <= low + 3, "wave %d total %d is the budget" % [wave, total])


func test_alive_enemies_never_exceed_the_cap() -> void:
	# ADR-0013: four 200-groups due together; at most MAX_ALIVE_ENEMIES live at once, held
	# groups spawn once there is room, and the wave clears only after all of them.
	var w := BattleWorld.new()
	w.reset(1, {"allies": 300, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 0, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 0, "kind": "group", "count": 200, "x": 5000, "speed": 150},
		{"t": 0, "kind": "group", "count": 200, "x": 3500, "speed": 150}]}]})
	w.set_target_x(5000)
	var peak: int = 0
	var spawned: int = 0
	var cleared_tick: int = -1
	for i: int in 6000:
		for e: Dictionary in w.step():
			if e["type"] == "group_spawn":
				spawned += 1
			elif e["type"] == "wave_cleared" and cleared_tick < 0:
				cleared_tick = w.state.tick
		peak = maxi(peak, w.state.alive_enemy_count())
		if w.state.phase != "running" or cleared_tick > 0:
			break
	assert_true(peak <= BattleRules.MAX_ALIVE_ENEMIES, "peak alive %d <= cap" % peak)
	assert_eq(spawned, 4, "every held group eventually spawns")
	assert_true(cleared_tick > 0, "the wave clears after the held groups")


func test_enemy_gates_never_push_alive_enemies_past_the_cap() -> void:
	# Independent review 2026-12-20: x2 gates on six 100-groups reached 1200 alive.
	var xs: Array[int] = [1000, 2500, 4000, 5500, 7000, 8500]
	var events: Array = [{"t": 0, "kind": "strip", "panels": [["mul", 2], ["mul", 2]]}]
	for x: int in xs:
		events.append({"t": 0, "kind": "group", "count": 100, "x": x, "speed": 150})
	var w := BattleWorld.new()
	w.reset(1, {"allies": 1, "squad_x": 5000, "waves": [{"events": events}]})
	var peak: int = 0
	var gates: int = 0
	for i: int in 400:
		for e: Dictionary in w.step():
			if e["type"] == "gate" and e["team"] == BattleRules.ENEMY:
				gates += 1
				assert_true(int(e["cap"]) <= BattleRules.GROUP_CAP, "enemy gate cap within GROUP_CAP")
		peak = maxi(peak, w.state.alive_enemy_count())
	assert_true(gates > 0, "enemy groups crossed the strip: %d" % gates)
	assert_true(peak <= BattleRules.MAX_ALIVE_ENEMIES, "peak alive %d <= cap" % peak)


func test_gate_removing_a_paired_ally_frees_its_partner() -> void:
	var w := BattleWorld.new()
	w.reset(1, {"allies": 3, "squad_x": 5000})
	var s: BattleState = w.state
	var g := EnemyGroup.new(s.new_id(), 5000, BattleRules.CONTACT_Z, 100, 0)
	g.engaged = true
	var e := BSoldier.new(s.new_id(), BattleRules.ENEMY, 5000, 600, BattleRules.ENEMY_HP, g.id)
	g.soldiers.append(e)
	s.groups.append(g)
	var last: BSoldier = s.allies[2]
	last.foe_id = e.id
	e.foe_id = last.id
	var strip := GateStrip.make(s.new_id(), BattleRules.ALLY_FRONT_Z, 0, [["sub", 1], ["sub", 1]])
	s.strips.append(strip)
	Gates.update(s)
	assert_eq(s.allies.size(), 2, "sub 1 removed the highest slot")
	assert_eq(e.foe_id, -1, "the removed ally's partner is free")
