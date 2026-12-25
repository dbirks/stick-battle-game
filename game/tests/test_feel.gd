extends GdTest
## ADR-0023 feel: branch roads, stable spots, flowing columns, new enemies and weapons.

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

func test_branch_road_squeezes_and_clamps_then_rejoins() -> void:
	var w := BattleWorld.new()
	w.reset(7)
	w.state.allies.truncate(5)
	for i: int in 295:
		w.state.allies.add(w.state.new_id(), 5000, -450 * (i / 10), 30)
	var entered: Dictionary = {}
	for _i: int in 3000:
		w.set_target_x(0)
		w.state.groups.clear()
		for e: Dictionary in w.step():
			if String(e["type"]) == "branch":
				entered = e
		if not entered.is_empty():
			break
	assert_eq(int(entered.get("index", -1)), 0, "entered the left branch")
	var k: int = int(entered["k"])
	assert_eq(w.state.ally_cols(), mini(Formation.cols_for(300), BattleState.branch_cols(k)), "formation squeezed to the branch")
	assert_eq(w.state.ally_col_sp(), BattleRules.BRANCH_COL_SPACING, "packed shoulder to shoulder")
	w.set_target_x(10000)
	for _i: int in 30:
		w.state.groups.clear()
		w.step()
	var span: Vector2i = BattleState.branch_span(0, k)
	var half: int = w.state.ally_half_w()
	assert_eq(w.state.squad_x, span.y - half, "steering right stops at the branch's right edge")
	var ended: bool = false
	for _i: int in 2000:
		w.state.groups.clear()
		for e: Dictionary in w.step():
			if String(e["type"]) == "branch_end":
				ended = true
		if ended:
			break
	assert_true(ended, "the branch rejoins the main road")
	assert_eq(w.state.ally_cols(), Formation.cols_for(w.state.allies.size()), "formation widens again")

func _world(fixture: Dictionary, seed: int = 1) -> BattleWorld:
	var w := BattleWorld.new()
	var parsed: Dictionary = BattleWorld.parse_fixture(fixture)
	assert_true(not parsed.has("error"), "fixture parses: %s" % str(parsed.get("error", "")))
	w.reset(seed, parsed.get("fixture", {}))
	return w

func test_a_death_does_not_shuffle_the_army() -> void:
	var w: BattleWorld = _world({"allies": 40, "blitz": true, "waves": []})
	_run(w, 5)
	var before: Dictionary = {}
	for i: int in w.state.allies.size():
		before[w.state.allies.id[i]] = Vector2i(w.state.allies.tx[i], w.state.allies.tz[i])
	var dead_id: int = w.state.allies.id[3]
	w.state.allies.hp[3] = 0
	_run(w, 2)  # removed at the end of the first tick, re-slotted on the next
	var moved: int = 0
	var sideways: int = 0
	for i: int in w.state.allies.size():
		var sid: int = w.state.allies.id[i]
		if Vector2i(w.state.allies.tx[i], w.state.allies.tz[i]) != before[sid]:
			moved += 1
			if w.state.allies.tx[i] != before[sid].x:
				sideways += 1
	assert_true(moved >= 1 and moved <= 6, "only the dead one's column closes up (moved %d)" % moved)
	assert_true(sideways <= 1, "at most the one back soldier that evens the columns moves sideways (%d)" % sideways)
	assert_eq(w.state.allies.index_of(dead_id), -1, "the dead one is gone")

func test_compact_fill_remap() -> void:
	var t := Troops.new()
	for i: int in 6:
		t.add(100 + i, i, 0, 30)
	var keep := PackedByteArray([1, 0, 1, 0, 1, 1])
	# 3 columns: col0 = [100, 103], col1 = [101, 104], col2 = [102, 105]; 101 and 103 die.
	var remap: PackedInt32Array = t.compact_cols(keep, 3)
	# col1 closes up (104 steps forward into 101's spot); col0 is now [100], col2 [102, 105]: 4 soldiers
	# want 2/1/1, so col2 gives its back soldier 105 to col0's tail... col0 [100,105], col1 [104], col2 [102].
	assert_eq(Array(t.id), [100, 104, 102, 105], "column-wise close-up, back soldier to the short column")
	assert_eq(Array(remap), [0, -1, 2, -1, 1, 3], "old -> new")

func test_split_army_gets_each_panel_per_soldier() -> void:
	# 20 allies centred on the x2 | /3 border: the left half crosses x2, the right half /3.
	var w: BattleWorld = _world({"allies": 20, "blitz": true, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [["mul", 2], ["div", 3]]}]}]})
	var left: int = 0
	var right: int = 0
	for i: int in w.state.allies.size():
		if w.state.allies.x[i] < 5000:
			left += 1
		else:
			right += 1
	var events: Array[Dictionary] = _run(w, 900)
	var sid: int = int(_of(events, "strip_spawn")[0]["id"])
	var added: int = 0
	var removed: int = 0
	for e: Dictionary in _of(events, "gate"):
		if int(e["team"]) == BattleRules.ALLY and int(e["strip"]) == sid:
			added += int(e["added"])
			removed += (e["removed"] as Array).size()
	assert_eq(added, left, "every soldier through x2 gained one")
	assert_eq(removed, right - (right + 2) / 3, "two of every three through /3 were lost")
	assert_true(added > 0 and removed > 0, "both panels applied")

# --- new enemies and weapons ---------------------------------------------------------------

func test_shield_armor_by_weapon() -> void:
	assert_eq(Fire._hit_damage(10, BattleRules.SHIELD, 0), 5, "rifle: half")
	assert_eq(Fire._hit_damage(3, BattleRules.SHIELD), 1, "at least 1")
	assert_eq(Fire._hit_damage(40, BattleRules.SHIELD, 100), 40, "heavy punches through")
	assert_eq(Fire._hit_damage(12, BattleRules.SHIELD, 100), 12, "laser punches through")
	assert_eq(Fire._hit_damage(10, BattleRules.GRUNT), 10, "others full")

func test_bomber_charges_and_blasts_the_front() -> void:
	var w: BattleWorld = _world({"allies": 60, "blitz": true, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 1, "x": 2000, "speed": 300, "enemy": "bomber"}]}]})
	var events: Array[Dictionary] = []
	for _i: int in 400:
		events.append_array(w.step())
		for g: EnemyGroup in w.state.groups:
			g.soldiers.hp[0] = 10000  # out-live the army's fire for this test
		if not _of(events, "bomb").is_empty():
			break
	var bombs: Array[Dictionary] = _of(events, "bomb")
	assert_eq(bombs.size(), 1, "it blew up")
	assert_true(int(bombs[0]["hits"]) > 0, "it hit allies")
	assert_true(absi(int(bombs[0]["x"]) - w.state.squad_x) < 1000, "it steered at the army")
	assert_eq(_of(events, "engage").size(), 0, "bombers never engage")
	_run(w, 1)
	for g: EnemyGroup in w.state.groups:
		assert_true(g.kind != BattleRules.BOMBER, "the bomber is gone")

func test_rocket_splash_and_laser_pierce() -> void:
	var w: BattleWorld = _world({"allies": 1, "blitz": true, "squad_x": 5000, "waves": []})
	var g := EnemyGroup.new(w.state.new_id(), 5000, 3000, 1, 0)
	for i: int in 3:
		g.soldiers.add(w.state.new_id(), 5000, 3000 + 200 * i, 100)
	g.soldiers.add(w.state.new_id(), 9000, 3000, 100)
	w.state.groups.append(g)
	w.state.allies.foe[0] = 0  # keep the ally from firing
	w.state.bullets.add(w.state.new_id(), 5000, 2500, 1, 30, 0, 20, 100)
	var ev: Array[Dictionary] = []
	for _i: int in 3:
		w.state.events = []
		Fire.update(w.state)
		ev.append_array(w.state.events)
	assert_eq(Array(g.soldiers.hp), [70, 80, 80, 100], "rocket: 30 on the hit, 20 splash within 700, none far away")
	assert_eq(_of(ev, "splash").size(), 1, "one splash")
	var w2: BattleWorld = _world({"allies": 1, "blitz": true, "squad_x": 5000, "waves": []})
	var g2 := EnemyGroup.new(w2.state.new_id(), 5000, 3000, 1, 0)
	for i: int in 4:
		g2.soldiers.add(w2.state.new_id(), 5000, 3000 + 1500 * i, 100)
	w2.state.groups.append(g2)
	w2.state.allies.foe[0] = 0
	w2.state.bullets.add(w2.state.new_id(), 5000, 2500, 1, 15, 3, 0)
	var hits: int = 0
	for _i: int in 12:
		w2.state.events = []
		Fire.update(w2.state)
		hits += _of(w2.state.events, "hit").size()
	assert_eq(hits, 4, "laser: hits four soldiers in a line (1 + 3 pierce)")
	assert_eq(Array(g2.soldiers.hp), [85, 85, 85, 85], "each once")

func test_bomber_shot_down_chains_onto_its_neighbours() -> void:
	var w: BattleWorld = _world({"allies": 5, "blitz": true, "waves": []})
	var g := EnemyGroup.new(w.state.new_id(), 5000, 20000, 100, 0, BattleRules.BOMBER)
	g.soldiers.add(w.state.new_id(), 5000, 20000, 0, BattleRules.BOMBER)
	w.state.groups.append(g)
	var h := EnemyGroup.new(w.state.new_id(), 5000, 20400, 100, 0)
	h.soldiers.add(w.state.new_id(), 5300, 20400, 100)
	h.soldiers.add(w.state.new_id(), 7000, 20400, 100)
	w.state.groups.append(h)
	w.state.events = []
	w.state.remove_dead()
	assert_eq(_of(w.state.events, "bomb_chain").size(), 1, "it chained")
	assert_eq(Array(h.soldiers.hp), [100 - BattleRules.BOMB_CHAIN_DMG, 100], "near one hit, far one not")

func test_big_army_rows_compress() -> void:
	var w: BattleWorld = _world({"allies": 900, "blitz": true, "waves": []})
	_run(w, 2)
	var min_z: int = 0
	for v: int in w.state.allies.tz:
		min_z = mini(min_z, v)
	assert_true(-min_z <= BattleRules.MAX_ARMY_DEPTH + BattleRules.SPACING, "900 allies stay about MAX_ARMY_DEPTH deep (%d)" % -min_z)

func test_compact_cols_keeps_every_soldier_once() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for trial: int in 30:
		var n: int = 1 + rng.randi() % 120
		var cols: int = 1 + rng.randi() % 12
		var t := Troops.new()
		for i: int in n:
			t.add(1000 + i, i, 0, 30)
		var keep := PackedByteArray()
		keep.resize(n)
		var kept: Array = []
		for i: int in n:
			keep[i] = 1 if rng.randi() % 3 != 0 else 0
			if keep[i] == 1:
				kept.append(1000 + i)
		var remap: PackedInt32Array = t.compact_cols(keep, cols)
		var got: Array = Array(t.id)
		got.sort()
		assert_eq(got, kept, "trial %d: survivors kept exactly once" % trial)
		for i: int in n:
			if keep[i] == 1:
				assert_eq(t.id[remap[i]], 1000 + i, "trial %d: remap points at the soldier" % trial)

func test_strip_on_a_branch_road_spans_only_that_road() -> void:
	var w: BattleWorld = _world({"allies": 20, "blitz": true, "waves": []})
	var s: BattleState = w.state
	s.branch = 1
	s.branch_k = 2
	s.branch_z = BattleRules.STRIP_SPAWN_Z + BattleRules.BRANCH_STRIP_SLACK + 100
	Waves._spawn_strip(s, [["mul", 2], ["div", 3]])
	var strip: GateStrip = s.strips[s.strips.size() - 1]
	var span: Vector2i = BattleState.branch_span(1, 2)
	assert_eq(strip.panels[0].x0, span.x, "panels start at the branch road")
	assert_eq(strip.panels[1].x1, span.y, "and end at its edge")
	assert_true(strip.is_narrow(), "narrow strip")
	assert_eq(strip.panel_index(1000), -1, "a soldier on the other road passes it")
	assert_eq(strip.panel_index(span.x + 10), 0, "on the road: first panel")
	s.branch_z = 1000
	Waves._spawn_strip(s, [["add", 5], ["sub", 3]])
	assert_true(not s.strips[s.strips.size() - 1].is_narrow(), "a strip arriving after the rejoin spans the track")

func test_enemies_beside_a_branch_strip_pass_untouched() -> void:
	var w: BattleWorld = _world({"allies": 5, "blitz": true, "squad_x": 8000, "waves": []})
	var s: BattleState = w.state
	var strip: GateStrip = GateStrip.make(s.new_id(), 20000, 0, [["mul", 3]], 6000, 10000)
	s.strips.append(strip)
	var g := EnemyGroup.new(s.new_id(), 2000, 20500, 200, 0)
	for i: int in 4:
		g.soldiers.add(s.new_id(), 2000, 20500, 30)
	s.groups.append(g)
	for _i: int in 4:
		s.events = []
		Formation.march_groups(s)
		Gates.update(s)
	assert_eq(g.soldiers.size(), 4, "a x3 on the other road does not multiply them")
