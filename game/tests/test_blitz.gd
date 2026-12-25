extends GdTest
## ADR-0021 blitz rules: gunners and shells, sliding / flip / golden gates, streak, sabotage,
## FRENZY, pursuit, the march ramp and enemies crossing gates again.

func _world(fixture: Dictionary, seed: int = 1) -> BattleWorld:
	var w := BattleWorld.new()
	var parsed: Dictionary = BattleWorld.parse_fixture(fixture)
	assert_true(not parsed.has("error"), "fixture parses: %s" % str(parsed.get("error", "")))
	w.reset(seed, parsed.get("fixture", {}))
	return w

func _run(w: BattleWorld, ticks: int) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for _i: int in ticks:
		all.append_array(w.step())
	return all

func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if String(e["type"]) == type:
			out.append(e)
	return out

## Four gunners (960 hp in all) outlast a 5-soldier army's rifles long enough to fire.
func _gunner_fixture(x: int, squad_x: int, allies: int = 5) -> Dictionary:
	return {"allies": allies, "squad_x": squad_x, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 4, "x": x, "speed": 300, "enemy": "gunner"}]}]}

# --- gunners and shells -------------------------------------------------------------------

func test_gunner_stops_at_stand_off_and_drifts_toward_squad() -> void:
	var w: BattleWorld = _world(_gunner_fixture(2000, 8000))
	_run(w, 200)
	assert_eq(w.state.groups.size(), 1, "gunner alive (out of the army's lane)")
	var g: EnemyGroup = w.state.groups[0]
	assert_eq(g.z, BattleRules.GUNNER_STAND_Z, "stands at GUNNER_STAND_Z")
	assert_true(not g.engaged, "never engages")
	var x0: int = g.x
	_run(w, 10)
	assert_true(g.x > x0 and g.x - x0 <= 10 * BattleRules.GUNNER_DRIFT, "drifts toward squad_x, at most GUNNER_DRIFT per tick")

func test_shell_aims_launches_flies_and_bursts() -> void:
	# The squad sits in the gunner's lane: the burst hits the front ranks.
	var w: BattleWorld = _world(_gunner_fixture(5000, 5000))
	var events: Array[Dictionary] = _run(w, 600)
	var aims: Array[Dictionary] = _of(events, "shell_aim")
	assert_true(aims.size() >= 1, "a standing gunner aims")
	var aim: Dictionary = aims[0]
	assert_eq((int(aim["tick"]) + int(aim["owner"]) * 7) % BattleRules.GUNNER_INTERVAL, 0, "aims on its interval")
	var launches: Array[Dictionary] = _of(events, "shell_launch")
	assert_eq(int(launches[0]["id"]), int(aim["id"]), "the same shell launches")
	assert_eq(int(launches[0]["tick"]) - int(aim["tick"]), BattleRules.SHELL_FUSE, "after SHELL_FUSE ticks")
	var bursts: Array[Dictionary] = _of(events, "shell_burst")
	assert_eq(int(bursts[0]["id"]), int(aim["id"]), "the same shell bursts")
	var flight: int = int(bursts[0]["tick"]) - int(launches[0]["tick"])
	var expect: int = (int(aim["z"]) - BattleRules.ALLY_FRONT_Z + BattleRules.SHELL_SPEED - 1) / BattleRules.SHELL_SPEED
	assert_eq(flight, expect, "flies at SHELL_SPEED to the front line")
	assert_true(int(bursts[0]["hits"]) > 0, "a burst in the army's lane hits allies")
	assert_true(_of(events, "kill").size() > 0, "shell damage kills through remove_dead")

func test_shell_lane_is_fixed_so_moving_dodges_it() -> void:
	var w: BattleWorld = _world(_gunner_fixture(5000, 5000))
	var aim_tick: int = -1
	for _i: int in 600:
		var ev: Array[Dictionary] = w.step()
		if not _of(ev, "shell_aim").is_empty():
			aim_tick = w.state.tick
			break
	assert_true(aim_tick > 0, "a shell was aimed")
	w.set_target_x(9000)  # step aside while the shell is in the air
	var events: Array[Dictionary] = _run(w, 200)
	var bursts: Array[Dictionary] = _of(events, "shell_burst")
	assert_true(bursts.size() >= 1, "the shell burst")
	assert_eq(int(bursts[0]["hits"]), 0, "the dodged shell hits nobody")

func test_shells_are_capped() -> void:
	var gs: Array = []
	for i: int in 4:
		gs.append({"t": 0, "kind": "group", "count": 4, "x": 1000 + 2500 * i, "speed": 300, "enemy": "gunner"})
	var w: BattleWorld = _world({"allies": 5, "squad_x": 5000, "waves": [{"events": gs}]})
	for _i: int in 600:
		w.step()
		assert_true(w.state.shells.size() <= BattleRules.MAX_SHELLS, "never more than MAX_SHELLS shells")

# --- sliding, flip and golden gates ---------------------------------------------------------

func test_slide_offset_is_a_triangle_wave_and_freezes_on_first_ally_crossing() -> void:
	var st: GateStrip = GateStrip.make(1, 10000, 0, [["add", 5], ["div", 2], ["add", 5]])
	st.spawn_tick = 100
	st.slide_amp = 1000
	st.slide_period = 200
	assert_eq(st.offset_at(100), -1000, "starts at -amp")
	assert_eq(st.offset_at(150), 0, "quarter period: 0")
	assert_eq(st.offset_at(200), 1000, "half period: +amp")
	assert_eq(st.offset_at(300), -1000, "full period: back to -amp")
	# Boundaries at 3333 / 6666 move by the offset: -1000 puts the first at 2333, +1000 at 4333.
	assert_eq(st.panel_index_at(3000, 100), 1, "x=3000 is in the middle panel when the boundaries move left")
	assert_eq(st.panel_index_at(3000, 200), 0, "x=3000 is in the left panel when they move right")
	assert_eq(st.panel_index_at(9500, 100), 2, "the right edge panel still runs to the track edge")
	st.ally_cross_tick = 200
	assert_eq(st.offset_at(260), 1000, "frozen at the first ally crossing")

func test_flip_panel_alternates_and_allies_keep_their_first_phase() -> void:
	var st: GateStrip = GateStrip.make(1, 10000, 0, [
		{"op": "mul", "n": 3, "alt": ["div", 2], "flip": 50, "flip_offset": 0}, ["add", 5]])
	st.spawn_tick = 0
	assert_eq(st.active_op(0, BattleRules.ENEMY, 10), ["mul", 3], "first phase")
	assert_eq(st.active_op(0, BattleRules.ENEMY, 60), ["div", 2], "second phase")
	assert_eq(st.active_op(0, BattleRules.ENEMY, 110), ["mul", 3], "back again")
	st.ally_cross_tick = 20
	assert_eq(st.active_op(0, BattleRules.ALLY, 70), ["mul", 3], "allies use their first crossing tick")
	assert_eq(st.active_op(0, BattleRules.ENEMY, 70), ["div", 2], "enemies use the current tick")

func test_flip_gate_applies_the_op_in_force_at_first_ally_crossing() -> void:
	# march 90: the front row crosses at age 599 (phase 0: mul 3); the second row, 450 behind,
	# crosses at age 604 when the live phase is already div 2. It must still get mul 3.
	var w: BattleWorld = _world({"allies": 5, "squad_x": 1500, "waves": [{"events": [{"t": 0, "kind": "strip", "panels": [
		{"op": "mul", "n": 3, "alt": ["div", 2], "flip": 600}, ["add", 1]]}]}]})
	var events: Array[Dictionary] = _run(w, 700)
	var sid: int = int(_of(events, "strip_spawn")[0]["id"])  # later generated waves add strips of their own
	var added: int = 0
	var rows: int = 0
	for e: Dictionary in _of(events, "gate"):
		if int(e["strip"]) != sid:
			continue
		rows += 1
		assert_eq(String(e["op"]), "mul", "every row gets the op of the first crossing tick")
		added += int(e["added"])
	assert_true(rows >= 2, "front and back rows crossed on different ticks")
	assert_eq(added, 10, "5 x 3")

func test_golden_panel_works_for_the_first_team_only() -> void:
	# A giant (speed 200, tough enough to survive the rifles) catches the strip (90) at about
	# tick 145; the allies reach it at tick 599.
	var w: BattleWorld = _world({"allies": 40, "squad_x": 1500, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [{"op": "mul", "n": 3, "golden": true}, ["add", 1]]},
		{"t": 0, "kind": "group", "count": 1, "x": 1500, "speed": 200, "enemy": "giant"}]}]})
	var events: Array[Dictionary] = _run(w, 700)
	var sid: int = int(_of(events, "strip_spawn")[0]["id"])
	var claims: Array[Dictionary] = _of(events, "gate_claim")
	assert_eq(claims.size(), 1, "one claim")
	assert_eq(int(claims[0]["strip"]), sid, "on the golden strip")
	assert_eq(int(claims[0]["team"]), BattleRules.ENEMY, "the faster enemies claim it")
	var shattered: bool = false
	for e: Dictionary in _of(events, "gate"):
		if int(e["strip"]) != sid or int(e["panel"]) != 0:
			continue
		if int(e["team"]) == BattleRules.ALLY:
			assert_eq(int(e["added"]), 0, "shattered for allies")
			shattered = shattered or bool(e.get("shattered", false))
		else:
			assert_eq(String(e["op"]), "mul", "enemies get the golden op")
	assert_true(shattered, "ally gate events are marked shattered")

# --- streak, sabotage and FRENZY ------------------------------------------------------------

## A far, slow group (out of rifle range, not yet pursuing) holds the fixture wave open, so no
## generated wave adds strips of its own during the test.
const HOLDER: Dictionary = {"t": 0, "kind": "group", "count": 1, "x": 9000, "speed": 1}

func _good_strips(count: int, gap: int) -> Array:
	var evs: Array = [HOLDER]
	for i: int in count:
		evs.append({"t": i * gap, "kind": "strip", "panels": [["add", 1], ["add", 1]]})
	return evs

func test_four_good_gates_trigger_frenzy_then_it_ends() -> void:
	# The 4th strip reaches the army at about tick 930; FRENZY lasts until about 1170.
	var w: BattleWorld = _world({"blitz": true, "allies": 5, "waves": [{"events": _good_strips(5, 110)}]})
	var events: Array[Dictionary] = _run(w, 1300)
	var streaks: Array[Dictionary] = _of(events, "streak")
	assert_eq(streaks.size(), 4, "a streak event per good gate until FRENZY (the 5th is paused)")
	for i: int in 3:
		assert_eq(int(streaks[i]["streak"]), i + 1, "streak counts up")
	var frenzy: Array[Dictionary] = _of(events, "frenzy")
	assert_eq(frenzy.size(), 1, "FRENZY fires once")
	assert_eq(int(frenzy[0]["tick"]), int(streaks[3]["tick"]), "on the 4th good gate")
	var ends: Array[Dictionary] = _of(events, "frenzy_end")
	assert_eq(ends.size(), 1, "FRENZY ends")
	# The trigger tick is the first FRENZY tick (Fire counts down later in the same tick).
	assert_eq(int(ends[0]["tick"]) - int(frenzy[0]["tick"]), BattleRules.FRENZY_TICKS - 1, "lasts FRENZY_TICKS ticks")
	assert_eq(w.state.streak, 0, "the gate during FRENZY did not count")

func test_bad_gate_resets_the_streak() -> void:
	var evs: Array = _good_strips(2, 110)
	evs.append({"t": 220, "kind": "strip", "panels": [["div", 2], ["div", 2]]})
	var w: BattleWorld = _world({"blitz": true, "allies": 8, "waves": [{"events": evs}]})
	var streaks: Array[Dictionary] = _of(_run(w, 900), "streak")
	assert_eq(streaks.size(), 3, "1, 2, then a reset")
	assert_eq(int(streaks[2]["streak"]), 0, "reset to 0")

func test_plain_fixtures_have_no_streak() -> void:
	var w: BattleWorld = _world({"allies": 5, "waves": [{"events": _good_strips(5, 110)}]})
	var events: Array[Dictionary] = _run(w, 1100)
	assert_eq(_of(events, "streak").size(), 0, "no streak outside blitz")
	assert_true(not w.canonical().has("streak"), "no streak key outside blitz")

func test_frenzy_buffs_fire_and_steering() -> void:
	var st: BattleState = BattleState.new()
	st.rng = Xorshift32.new(1)
	st.allies.add(st.new_id(), 5000, 0, BattleRules.ALLY_HP)
	st.squad_x = 5000
	st.target_x = 9000
	st.frenzy_ticks = 10
	Formation.move_squad(st)
	assert_eq(st.squad_x, 5000 + BattleRules.FRENZY_SQUAD_SPEED, "FRENZY steers faster")
	var shots: int = 0
	var dmg: int = 0
	for _i: int in 30:
		st.events = []
		st.frenzy_ticks = 10
		Fire._fire_allies(st)
		st.tick += 1
		for e: Dictionary in st.events:
			if String(e["type"]) == "shot":
				shots += 1
	for i: int in st.bullets.size():
		dmg = st.bullets.dmg[i]
	var interval: int = BattleRules.WEAPON_INTERVAL[BattleRules.RIFLE] * 3 / 4
	assert_eq(shots, 1 if interval > 29 else 30 / interval + (1 if 30 % interval > 0 else 0) - 0, "fires on the shorter interval")
	assert_eq(dmg, BattleRules.WEAPON_DAMAGE[BattleRules.RIFLE] * 3 / 2, "bullets hit 1.5x harder")

func test_sabotage_credits_the_streak() -> void:
	# A grunt group crosses a div 2 panel and loses half of itself.
	# The squad waits behind the div panel, so pursuit keeps the group on it.
	var w: BattleWorld = _world({"blitz": true, "allies": 5, "squad_x": 1500, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [["div", 2], ["add", 1]]},
		{"t": 0, "kind": "group", "count": 8, "x": 1500, "speed": 200}]}]})
	var events: Array[Dictionary] = _run(w, 300)
	var sab: Array[Dictionary] = _of(events, "gate_sabotage")
	assert_eq(sab.size(), 1, "one sabotage for the strip")
	assert_true(int(sab[0]["removed"]) * 4 >= 8, "a quarter or more removed")
	assert_eq(int(_of(events, "streak")[0]["streak"]), 1, "credited to the streak")

# --- pursuit, march ramp, enemies crossing gates ---------------------------------------------

func test_evasion_slides_enemies_out_of_the_fire_lanes_in_blitz_only() -> void:
	# A grunt in the squad's lane (x 5200, squad 5000) and out of the pursuit window at first (z 70000).
	var fx: Dictionary = {"allies": 5, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 1, "x": 5200, "speed": 100}]}]}
	var plain: BattleWorld = _world(fx)
	_run(plain, 200)
	assert_eq(plain.state.groups[0].x, 5200, "no evasion outside blitz")
	fx["blitz"] = true
	var blitz: BattleWorld = _world(fx)
	_run(blitz, 140)  # z 56000 is reached on tick 139
	assert_eq(blitz.state.groups[0].x, 5200, "no evasion before TRACK_START_Z")
	_run(blitz, 60)
	var g: EnemyGroup = blitz.state.groups[0]
	var a_half: int = (Formation.cols_for(5) - 1) * BattleRules.HALF_SPACING
	var clear: int = a_half + BattleRules.EVADE_MARGIN
	assert_eq(g.x, 5000 + clear, "slides right (its side) until clear of the army's lanes, then holds")
	var before: int = g.x
	_run(blitz, 5)
	assert_eq(g.x, before, "holds once clear")

func test_generated_march_ramps_with_the_wave() -> void:
	var w := BattleWorld.new()
	w.reset(3)
	assert_true(w.state.blitz, "generated games are blitz")
	w.state.forks = false  # this test is about the march; forks hold wave starts (test_crossroads)
	for wave: int in [0, 3, 10, 20]:
		w.state.wave = wave
		w.state.wave_tick = -1
		w.state.gap_remaining = 1
		w.state.pending = []
		Waves.update(w.state)
		assert_eq(w.state.march_speed, mini(BattleRules.MARCH_START + BattleRules.MARCH_RAMP * wave, BattleRules.MARCH_MAX), "march at wave %d" % wave)
		for ev: Dictionary in w.state.pending:
			if String(ev["kind"]) == "group":
				assert_true(int(ev["speed"]) > w.state.march_speed, "enemies outpace the road at wave %d" % wave)

func test_enemies_cross_gates_again_in_generated_games() -> void:
	var enemy_gates: int = 0
	for seed: int in [1, 2, 3]:
		var w := BattleWorld.new()
		w.reset(seed)
		for t: int in 3000:
			w.set_target_x(5000 + 2500 * ((t / 120) % 3 - 1))
			for e: Dictionary in w.step():
				if String(e["type"]) == "gate" and int(e["team"]) == BattleRules.ENEMY:
					enemy_gates += 1
			if w.state.phase == "defeat":
				break
	assert_true(enemy_gates > 0, "enemies cross gates (ADR-0021 regression guard; v4 had 0)")

func test_fixture_validation_of_blitz_options() -> void:
	var bad: Array = [
		{"blitz": 1},
		{"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [["add", 1], ["add", 1]], "slide": [5000, 100]}]}]},
		{"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [{"op": "mul", "n": 3, "flip": 50}, ["add", 1]]}]}]},
		{"waves": [{"events": [{"t": 0, "kind": "strip", "panels": [{"op": "mul", "n": 3, "wobble": 1}, ["add", 1]]}]}]},
		{"waves": [{"events": [{"t": 0, "kind": "group", "count": 5, "x": 5000, "speed": 100, "enemy": "gunner"}]}]},
	]
	for fx: Dictionary in bad:
		assert_true(BattleWorld.parse_fixture(fx).has("error"), "rejects %s" % JSON.stringify(fx))
	var ok: Dictionary = BattleWorld.parse_fixture({"blitz": true, "waves": [{"events": [
		{"t": 0, "kind": "strip", "slide": [600, 200], "panels": [
			{"op": "mul", "n": 3, "alt": ["div", 2], "flip": 80, "flip_offset": 80}, {"op": "add", "n": 9, "golden": true}]},
		{"t": 0, "kind": "group", "count": 4, "x": 5000, "speed": 320, "enemy": "gunner"}]}]})
	assert_true(not ok.has("error"), "accepts every blitz option: %s" % str(ok.get("error", "")))

func test_blitz_recipe_shape() -> void:
	for seed: int in [5, 6, 7]:
		var st := BattleState.new()
		st.rng = Xorshift32.new(seed)
		st.blitz = true
		for _i: int in 5:
			st.allies.add(st.new_id(), 5000, 0, BattleRules.ALLY_HP)
		for w: int in range(12):
			st.wave = w
			st.march_speed = mini(BattleRules.MARCH_START + BattleRules.MARCH_RAMP * w, BattleRules.MARCH_MAX)
			var strips: Array = []
			var gunners: int = 0
			var flips: int = 0
			for ev: Dictionary in Waves._generate(st):
				if String(ev["kind"]) == "strip":
					strips.append(ev)
				elif String(ev["kind"]) == "group" and String(ev["enemy"]) == "gunner":
					gunners += int(ev["count"])
				if String(ev["kind"]) == "group":
					assert_true(int(ev["speed"]) <= BattleRules.ENEMY_MAX_SPEED, "speed capped")
			assert_eq(strips.size(), 3 + mini(3, w / 2), "strip count wave %d" % w)
			var gap: int = maxi(52, 84 - 3 * w)
			for si: int in strips.size():
				assert_eq(int(strips[si]["t"]), 20 + si * gap, "strip cadence wave %d" % w)
				var divs: int = 0
				var goods: int = 0
				for p: Variant in strips[si]["panels"]:
					var op: String = String(p["op"]) if typeof(p) == TYPE_DICTIONARY else String(p[0])
					if typeof(p) == TYPE_DICTIONARY and p.has("flip"):
						flips += 1
						continue
					divs += 1 if op == "div" else 0
					goods += 1 if GatePanel.is_good(op) else 0
				assert_true(divs <= 1, "never two division panels (wave %d)" % w)
				if strips[si].has("slide"):
					assert_true(w >= 3, "slide only from wave 3")
					assert_true(int(strips[si]["slide"][0]) <= 1300, "slide amp capped")
				var parsed: Dictionary = BattleWorld.parse_fixture({"waves": [{"events": [strips[si]]}]})
				assert_true(not parsed.has("error"), "generated strip is a valid fixture strip (wave %d): %s" % [w, str(parsed.get("error", ""))])
			assert_eq(gunners, mini(4, 1 + w / 3) if w >= 2 else 0, "gunners wave %d" % w)
			assert_eq(flips, 1 if w >= 2 else 0, "one flip panel per wave from wave 2 (wave %d)" % w)

# --- implementation review fixes (docs/evidence/plan-v5-impl-review-neon.md) -------------------

func test_gunners_hold_a_post_to_the_side_and_lob_at_the_army() -> void:
	var w: BattleWorld = _world(_gunner_fixture(7000, 5000))
	var events: Array[Dictionary] = _run(w, 600)
	var g: EnemyGroup = w.state.groups[0] if not w.state.groups.is_empty() else null
	assert_true(g != null and g.kind == BattleRules.GUNNER, "gunners alive at their post")
	assert_eq(g.x, 5000 + BattleRules.GUNNER_OFFSET, "post is GUNNER_OFFSET to their own side")
	var aims: Array[Dictionary] = _of(events, "shell_aim")
	assert_true(aims.size() > 0, "they fire")
	for a: Dictionary in aims:
		assert_eq(int(a["x"]), 5000, "the lane is where the army was at aim time")

func test_killing_an_aiming_gunner_cancels_its_shell() -> void:
	var st: BattleState = BattleState.new()
	st.rng = Xorshift32.new(1)
	var g := EnemyGroup.new(st.new_id(), 5000, BattleRules.GUNNER_STAND_Z, 100, 0, BattleRules.GUNNER)
	var gid: int = st.new_id()
	g.soldiers.add(gid, 5000, BattleRules.GUNNER_STAND_Z, 240, BattleRules.GUNNER)
	st.groups.append(g)
	st.shells.add(st.new_id(), 5000, BattleRules.GUNNER_STAND_Z, 10, gid)
	g.soldiers.hp[0] = 0  # killed by a bullet this tick, before Shells.update
	st.tick = 1
	Shells.update(st)
	assert_eq(st.shells.size(), 0, "the aiming shell is cancelled")
	assert_eq(String(st.events[0]["type"]), "shell_cancel", "shell_cancel emitted")
	st.tick = (BattleRules.GUNNER_INTERVAL - (gid * 7) % BattleRules.GUNNER_INTERVAL) % BattleRules.GUNNER_INTERVAL
	st.events = []
	Shells.update(st)
	assert_eq(st.shells.size(), 0, "a dead gunner never aims, even on its interval")

func test_a_stolen_golden_gate_gives_no_streak() -> void:
	var w: BattleWorld = _world({"blitz": true, "allies": 40, "squad_x": 1500, "waves": [{"events": [HOLDER,
		{"t": 0, "kind": "strip", "panels": [{"op": "mul", "n": 3, "golden": true}, ["add", 1]]},
		{"t": 0, "kind": "group", "count": 1, "x": 1500, "speed": 200, "enemy": "giant"}]}]})
	var events: Array[Dictionary] = _run(w, 700)
	assert_eq(int(_of(events, "gate_claim")[0]["team"]), BattleRules.ENEMY, "stolen")
	assert_eq(_of(events, "streak").size(), 0, "walking through a shattered panel earns nothing")

func test_sabotage_counts_every_row_of_a_big_group() -> void:
	# 40 grunts, 5 rows: each row loses half on div 2, never 25 % of the group in one tick.
	var w: BattleWorld = _world({"blitz": true, "allies": 5, "squad_x": 8500, "waves": [{"events": [HOLDER,
		{"t": 0, "kind": "strip", "panels": [["div", 2], ["add", 1]]},
		{"t": 0, "kind": "group", "count": 40, "x": 2500, "speed": 130}]}]})
	var events: Array[Dictionary] = _run(w, 500)
	var sab: Array[Dictionary] = _of(events, "gate_sabotage")
	assert_eq(sab.size(), 1, "sabotage credited once")
	assert_true(int(sab[0]["removed"]) >= 10, "after a quarter of the 40 were lost")

func test_frenzy_buffs_exactly_frenzy_ticks_of_fire() -> void:
	var st: BattleState = BattleState.new()
	st.rng = Xorshift32.new(1)
	st.allies.add(st.new_id(), 5000, 0, BattleRules.ALLY_HP)
	st.frenzy_ticks = BattleRules.FRENZY_TICKS
	var buffed: int = 0
	for _i: int in BattleRules.FRENZY_TICKS + 10:
		if st.frenzy_ticks > 0:
			buffed += 1
		st.events = []
		Fire.update(st)
		st.tick += 1
	assert_eq(buffed, BattleRules.FRENZY_TICKS, "FRENZY_TICKS ticks of buffed fire")

func test_cornered_evaders_hug_their_wall() -> void:
	# Squad at 7000 with 200 allies (half 2925): the right side has no room for a grunt group at 7400.
	var w: BattleWorld = _world({"blitz": true, "allies": 200, "squad_x": 7000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 4, "x": 7400, "speed": 150}]}]})
	for _i: int in 200:
		w.step()
		if not w.state.groups.is_empty():
			assert_true(w.state.groups[0].x >= 7000, "never crosses the army to the far side")

func test_flip_and_golden_strips_are_never_two_bad() -> void:
	for seed: int in range(20, 40):
		var st := BattleState.new()
		st.rng = Xorshift32.new(seed)
		st.blitz = true
		for _i: int in 5:
			st.allies.add(st.new_id(), 5000, 0, BattleRules.ALLY_HP)
		for w: int in range(4, 12):
			st.wave = w
			for ev: Dictionary in Waves._generate(st):
				if String(ev["kind"]) != "strip":
					continue
				var special: bool = false
				var bad: int = 0
				for p: Variant in ev["panels"]:
					if typeof(p) == TYPE_DICTIONARY:
						special = true
					elif not GatePanel.is_good(String(p[0])):
						bad += 1
				if special:
					assert_eq(bad, 1, "a flip or golden strip keeps exactly one bad panel (seed %d wave %d)" % [seed, w])

func test_engaged_groups_close_on_the_army_in_blitz() -> void:
	var st: BattleState = BattleState.new()
	st.rng = Xorshift32.new(1)
	st.blitz = true
	st.squad_x = 3000
	var g := EnemyGroup.new(st.new_id(), 8000, BattleRules.CONTACT_Z, 200, 0)
	g.engaged = true
	g.soldiers.add(st.new_id(), 8000, BattleRules.CONTACT_Z, 30)
	st.groups.append(g)
	Formation.march_groups(st)
	assert_eq(g.x, 8000 - BattleRules.CLOSE_SPEED, "closes toward squad_x by CLOSE_SPEED")
	st.blitz = false
	Formation.march_groups(st)
	assert_eq(g.x, 8000 - BattleRules.CLOSE_SPEED, "not outside blitz")
