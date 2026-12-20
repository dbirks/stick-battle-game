extends GdTest
## Per-soldier gate tests (contract "Gates (per soldier, ADR-0014)").
## Every expected number below is derived by hand; the arithmetic is in the comments.
## Key timing facts: strips move GATE_SPEED=90 per tick before resolving; allies cross
## when strip.z <= soldier z (strips descend onto allies at z <= 0); enemies cross when
## soldier z <= strip.z (marching enemies catch a descending strip when their speed > 90).

func _make_state(ally_count: int = 5, x: int = 5000) -> BattleState:
	var state: BattleState = BattleState.new()
	state.rng = Xorshift32.new(7)
	state.squad_x = x
	for i: int in ally_count:
		state.allies.add(state.new_id(), x, BattleRules.ALLY_FRONT_Z, BattleRules.ALLY_HP)
	return state

func _add_ally(state: BattleState, x: int, z: int) -> int:
	state.allies.add(state.new_id(), x, z, BattleRules.ALLY_HP)
	return state.allies.id[state.allies.size() - 1]

func _add_group(state: BattleState, count: int, x: int, z: int, speed: int,
		kind: int = BattleRules.GRUNT) -> EnemyGroup:
	var group: EnemyGroup = EnemyGroup.new(state.new_id(), x, z, speed, 0, kind)
	for i: int in count:
		group.soldiers.add(state.new_id(), x, z, BattleRules.KIND_HP[kind], kind)
	state.groups.append(group)
	return group

func _add_strip(state: BattleState, z: int, specs: Array) -> GateStrip:
	var strip: GateStrip = GateStrip.make(state.new_id(), z, 0, specs)
	state.strips.append(strip)
	return strip

## Marches every group like tick step 4 does (group front and soldiers move -z together).
func _march(state: BattleState) -> void:
	for g: EnemyGroup in state.groups:
		g.z -= g.speed
		var zs: PackedInt32Array = g.soldiers.z
		for i: int in zs.size():
			zs[i] -= g.speed
		g.soldiers.z = zs

func _events(state: BattleState, type: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in state.events:
		if String(event.get("type", "")) == type:
			result.append(event)
	return result

func _gate_events(state: BattleState) -> Array[Dictionary]:
	return _events(state, "gate")

func _team_of(event: Dictionary) -> int:
	return int(event["team"])

func test_two_panel_split_mul_and_sub() -> void:
	# Panels of a 2-panel strip: [0,5000) mul 2 and [5000,10000) sub 3.
	# 4 allies at x=1000 (panel 0), 6 at x=8000 (panel 1), all at z=0.
	# Strip at z=50: tick 1 moves it to z=-40, so all 10 cross (S.z <= 0).
	# Panel 0 (index order first): before=10, cap=1000, room=990; mul 2 gives each of
	#   the 4 crossers 1 clone -> added 4, after = 10 + 4 = 14.
	# Panel 1: before=14 (live size after panel 0); sub 3 with seen=0 removes crossers
	#   j=0,1,2 (0<3, 1<3, 2<3) -> removed 3, after = 14 - 3 = 11.
	var state: BattleState = _make_state(0)
	for i: int in 4:
		_add_ally(state, 1000, 0)
	for i: int in 6:
		_add_ally(state, 8000, 0)
	var strip: GateStrip = _add_strip(state, 50, [["mul", 2], ["sub", 3]])
	Gates.update(state)
	assert_eq(state.allies.size(), 11, "10 + 4 clones - 3 removed")
	assert_true(strip.ally_crossed, "ally crossed")
	assert_eq(Array(strip.ally_seen), [4, 6], "per-panel seen counters")
	var gates: Array[Dictionary] = _gate_events(state)
	assert_eq(gates.size(), 2, "one gate event per panel with crossers")
	var e0: Dictionary = gates[0]
	assert_eq(int(e0["panel"]), 0, "panel 0")
	assert_eq(int(e0["seen"]), 0, "seen before")
	assert_eq((e0["crossers"] as Array).size(), 4, "panel 0 crossers")
	assert_eq(int(e0["added"]), 4, "mul 2 added 4 clones")
	assert_eq((e0["removed"] as Array).size(), 0, "panel 0 removed none")
	assert_eq(int(e0["before"]), 10, "panel 0 before")
	assert_eq(int(e0["after"]), 14, "panel 0 after")
	assert_eq(int(e0["cap"]), BattleRules.ARMY_CAP, "ally cap")
	var e1: Dictionary = gates[1]
	assert_eq(int(e1["panel"]), 1, "panel 1")
	assert_eq((e1["crossers"] as Array).size(), 6, "panel 1 crossers")
	assert_eq(int(e1["added"]), 0, "sub adds nothing")
	assert_eq((e1["removed"] as Array).size(), 3, "sub 3 removed 3")
	assert_eq(int(e1["before"]), 14, "panel 1 before includes panel 0 clones")
	assert_eq(int(e1["after"]), 11, "panel 1 after")
	# The 4 clones are appended at their crossers' position with gate = strip id.
	# Index order after the panel-1 compact: 4 panel-0 originals (0..3), 3 panel-1
	# survivors (4..6), 4 clones (7..10).
	var sid: int = strip.id
	for i: int in range(7, 11):
		assert_eq(state.allies.x[i], 1000, "clone at crosser x")
		assert_eq(state.allies.z[i], 0, "clone at crosser z")
		assert_eq(state.allies.hp[i], BattleRules.ALLY_HP, "clone full hp")
		assert_eq(state.allies.gate[i], sid, "clone gate = strip id")
		assert_eq(state.allies.foe[i], -1, "clone has no foe")
	assert_eq(state.allies.foe[0], -1, "survivors keep slot order")

func test_staggered_rows_never_applied_twice() -> void:
	# 10 allies: 5 at z=0, 5 at z=-4500 (a second row), all at x=2500 (panel 0), mul 2.
	# Tick 1: strip z=-40 crosses only the front row (5 crossers) -> +5 clones at z=0.
	# The back row crosses when strip z <= -4500: 50 - 90k <= -4500 -> k >= 50.55 -> tick 51.
	# Each of the 10 original soldiers must cross exactly once; clones (gate = S.id) are
	# never crossers again, even though the strip keeps sweeping past z=0 for 50 more ticks.
	var state: BattleState = _make_state(0)
	for i: int in 5:
		_add_ally(state, 2500, 0)
	for i: int in 5:
		_add_ally(state, 2500, -4500)
	var strip: GateStrip = _add_strip(state, 50, [["mul", 2], ["add", 12]])
	var original_ids: Dictionary = {}
	for i: int in 10:
		original_ids[state.allies.id[i]] = true
	var all_events: Array[Dictionary] = []
	Gates.update(state)
	all_events.append_array(_gate_events(state))
	assert_eq(state.allies.size(), 15, "tick 1: 10 + 5 clones")
	var g0: Dictionary = all_events[0]
	assert_eq(int(g0["before"]), 10, "first event before")
	assert_eq(int(g0["added"]), 5, "first event added")
	assert_eq(int(g0["after"]), 15, "first event after")
	for k: int in range(2, 61):
		state.events = []
		Gates.update(state)
		all_events.append_array(_gate_events(state))
	assert_eq(state.allies.size(), 20, "10 crossers x2 = 20, clones never re-multiplied")
	var seen_ids: Dictionary = {}
	var crosser_total: int = 0
	for event: Dictionary in all_events:
		for cid: Variant in event["crossers"]:
			seen_ids[cid] = true
			crosser_total += 1
	assert_eq(crosser_total, 10, "10 crossers over the whole sweep")
	assert_eq(seen_ids.size(), 10, "each original crossed exactly once")
	for id: Variant in original_ids.keys():
		assert_true(seen_ids.has(id), "original id crossed")
	# Clone ids (added by the strip itself) never appear as crossers.
	for i: int in range(10, 20):
		assert_true(not seen_ids.has(state.allies.id[i]), "clone never a crosser")

func test_clones_cross_a_later_strip_not_the_older_one() -> void:
	# Strip A (id smaller) mul 2 at z=50; strip B (id larger) div 2 at z=2000 (above A,
	# strips never pass each other). 5 allies at (2500, 0).
	# Tick 1: A.z=-40, the 5 cross A -> +5 clones at (2500, 0) with gate = A.id.
	# B reaches z <= 0 at tick k: 2000 - 90k <= 0 -> k >= 22.2 -> tick 23 (B.z=-70).
	# All 10 soldiers at z=0 cross B (gate = A.id < B.id, clones included). A never
	# multiplies the clones again (their gate = A.id fails gate < A.id).
	# B div 2 with seen=0: crossers j=0..9, odd j removed -> 5 removed, 5 stay.
	var state: BattleState = _make_state(0)
	for i: int in 5:
		_add_ally(state, 2500, 0)
	var strip_a: GateStrip = _add_strip(state, 50, [["mul", 2], ["add", 12]])
	var strip_b: GateStrip = _add_strip(state, 2000, [["div", 2], ["add", 12]])
	var clone_ids: Dictionary = {}
	Gates.update(state)  # tick 1
	for i: int in range(5, 10):
		clone_ids[state.allies.id[i]] = true
	assert_eq(state.allies.size(), 10, "5 x2 = 10")
	for k: int in range(2, 24):
		state.events = []
		Gates.update(state)
	assert_eq(state.allies.size(), 5, "B div 2 removed 5 of 10 crossers")
	var last: Array[Dictionary] = _gate_events(state)
	assert_eq(last.size(), 1, "only B fired on tick 23")
	var b0: Dictionary = last[0]
	assert_eq(int(b0["strip"]), strip_b.id, "event for strip B")
	assert_eq(int(b0["seen"]), 0, "B seen starts at 0")
	assert_eq((b0["crossers"] as Array).size(), 10, "B crossers include the 5 clones")
	var b_crossers: Dictionary = {}
	for cid: Variant in b0["crossers"]:
		b_crossers[cid] = true
	for cid: Variant in clone_ids.keys():
		assert_true(b_crossers.has(cid), "clone crossed the later strip")
	assert_eq((b0["removed"] as Array).size(), 5, "div 2 removed 5")
	assert_eq(int(b0["before"]), 10, "B before")
	assert_eq(int(b0["after"]), 5, "B after")
	assert_eq(int(strip_a.ally_seen[0]), 5, "A counted its 5 crossers once")

func test_div2_running_counter_one_crosser_per_tick() -> void:
	# 5 allies one per row: z = 0, -450, -900, -1350, -1800 (SPACING=450), x=2500, div 2.
	# Strip z=50. Crossing tick for z: 50 - 90k <= z -> k = ceil((50 - z)/90):
	#   z=0 -> k=1 (-40), z=-450 -> k=6 (-490), z=-900 -> k=11 (-940),
	#   z=-1350 -> k=16 (-1390), z=-1800 -> k=21 (-1840). One crosser per event.
	# div 2 with the running seen: seen 0 stays (0%2=0), 1 removed, 2 stays, 3 removed,
	# 4 stays -> 2 removed of 5, final 3.
	var state: BattleState = _make_state(0)
	var ids: Array = []
	for z: int in [0, -450, -900, -1350, -1800]:
		ids.append(_add_ally(state, 2500, z))
	var strip: GateStrip = _add_strip(state, 50, [["div", 2], ["add", 12]])
	var all_events: Array[Dictionary] = []
	var removed_ids: Array = []
	var loss_count: int = 0
	for k: int in range(1, 22):
		state.events = []
		Gates.update(state)
		loss_count += _events(state, "gate_loss").size()
		for event: Dictionary in _gate_events(state):
			all_events.append(event)
			removed_ids.append_array(event["removed"])
	assert_eq(all_events.size(), 5, "one event per crosser tick")
	assert_eq(int(all_events[0]["seen"]), 0, "seen 0")
	assert_eq(int(all_events[1]["seen"]), 1, "seen 1")
	assert_eq(int(all_events[2]["seen"]), 2, "seen 2")
	assert_eq(int(all_events[3]["seen"]), 3, "seen 3")
	assert_eq(int(all_events[4]["seen"]), 4, "seen 4")
	assert_eq(state.allies.size(), 3, "5 - 2 = 3 remain")
	# Removed: the 2nd and 4th crossers (z=-450 and z=-1350).
	assert_eq(removed_ids, [ids[1], ids[3]], "running counter keeps every other")
	assert_eq(loss_count, 2, "two gate losses")
	assert_eq(state.ally_losses, 0, "gate losses are not ally_losses")
	assert_eq(int(strip.ally_seen[0]), 5, "counter grew by 5 crossers")

func test_add_n_once_per_strip_and_team() -> void:
	# Same staggered rows, strip [["add", 12]] on panel 0 (x=2500).
	# Tick 1: first crosser, seen==0 -> min(12, room 995) = 12 newcomers at the first
	# crosser's position (2500, 0) -> 17. Later crossers (ticks 6,11,16,21): seen > 0,
	# nothing added. A second strip adds 5 once more (once per strip).
	# The 12 newcomers sit at z=0 with gate = strip1.id, so when strip2 (higher id)
	# reaches z <= 0 they cross it together with the first original: 13 crossers,
	# seen==0 -> +5. Final: 17 + 5 = 22.
	var state: BattleState = _make_state(0)
	for z: int in [0, -450, -900, -1350, -1800]:
		_add_ally(state, 2500, z)
	var strip1: GateStrip = _add_strip(state, 50, [["add", 12], ["mul", 2]])
	var all_events: Array[Dictionary] = []
	for k: int in range(1, 22):
		state.events = []
		Gates.update(state)
		all_events.append_array(_gate_events(state))
	assert_eq(state.allies.size(), 17, "5 + 12")
	assert_eq(all_events.size(), 5, "5 crosser events")
	assert_eq(int(all_events[0]["added"]), 12, "first crosser added 12")
	assert_eq(int(all_events[0]["seen"]), 0, "seen 0 at first")
	for i: int in range(1, 5):
		assert_eq(int(all_events[i]["added"]), 0, "add fired once")
	assert_eq(int(strip1.ally_seen[0]), 5, "counter 5")
	var strip2: GateStrip = _add_strip(state, 50, [["add", 5], ["add", 5]])
	var ev2: Array[Dictionary] = []
	for k: int in range(1, 22):
		state.events = []
		Gates.update(state)
		ev2.append_array(_gate_events(state))
	assert_eq(state.allies.size(), 22, "17 + 5 from strip2")
	assert_eq(ev2.size(), 5, "strip2 fired 5 times")
	assert_eq((ev2[0]["crossers"] as Array).size(), 13, "12 newcomers + first original")
	assert_eq(int(ev2[0]["added"]), 5, "strip2 added 5 once")
	for i: int in range(1, 5):
		assert_eq(int(ev2[i]["added"]), 0, "strip2 add fired once")

func test_sub_n_removes_first_n_crossers() -> void:
	# Staggered rows, strip [["sub", 3]]. Crosser ticks 1,6,11,16,21 with seen 0,1,2,3,4:
	# removed while seen + j < n: 0<3 yes, 1<3 yes, 2<3 yes, 3<3 no, 4<3 no.
	# The first 3 crossers are removed; final 2.
	var state: BattleState = _make_state(0)
	var ids: Array = []
	for z: int in [0, -450, -900, -1350, -1800]:
		ids.append(_add_ally(state, 2500, z))
	_add_strip(state, 50, [["sub", 3], ["mul", 2]])
	var removed_ids: Array = []
	var loss_count: int = 0
	for k: int in range(1, 22):
		state.events = []
		Gates.update(state)
		loss_count += _events(state, "gate_loss").size()
		for event: Dictionary in _gate_events(state):
			removed_ids.append_array(event["removed"])
	assert_eq(removed_ids, [ids[0], ids[1], ids[2]], "first 3 crossers removed")
	assert_eq(state.allies.size(), 2, "5 - 3 = 2 remain")
	assert_eq(loss_count, 3, "3 gate losses")
	assert_eq(state.ally_losses, 0, "gate losses are not ally_losses")
	assert_eq(state.kills, 0, "gate losses are not kills")

func test_ally_cap_1000() -> void:
	# (a) 1000 allies at (2500, 0), panel mul 2: before=1000, cap=ARMY_CAP=1000,
	#     room=0 -> no clones; the event still fires (crossers exist) with added=0.
	# (b) 995 allies: room=5. Crossers in index order gain min(1, room_left) clones:
	#     the first 5 crossers gain 1 each, the rest 0 -> added 5, final 1000.
	var full: BattleState = _make_state(0)
	for i: int in 1000:
		_add_ally(full, 2500, 0)
	_add_strip(full, 50, [["mul", 2], ["add", 12]])
	Gates.update(full)
	assert_eq(full.allies.size(), 1000, "cap holds at 1000")
	var fe: Dictionary = _gate_events(full)[0]
	assert_eq(int(fe["added"]), 0, "no room, no clones")
	assert_eq(int(fe["before"]), 1000, "before")
	assert_eq(int(fe["after"]), 1000, "after")
	assert_eq(int(fe["cap"]), 1000, "cap field")
	var part: BattleState = _make_state(0)
	for i: int in 995:
		_add_ally(part, 2500, 0)
	_add_strip(part, 50, [["mul", 2], ["add", 12]])
	Gates.update(part)
	assert_eq(part.allies.size(), 1000, "995 + 5 clones = 1000")
	var pe: Dictionary = _gate_events(part)[0]
	assert_eq(int(pe["added"]), 5, "room 5 filled by the first 5 crossers")

func test_brute_group_cap_applies_to_each_mul_panel() -> void:
	# 30 brutes, 15 in each panel. Both panels use mul 2. The kind cap is 48:
	# panel 0: before=30, room=48-30=18, so 15 clones -> after=45.
	# panel 1: before=45, room=3, so only the first 3 of 15 crossers clone -> after=48.
	var state: BattleState = _make_state(0)
	var group: EnemyGroup = _add_group(state, 30, 2500, 0, 100, BattleRules.BRUTE)
	var xs: PackedInt32Array = group.soldiers.x
	for i: int in range(15, 30):
		xs[i] = 7500
	group.soldiers.x = xs
	_add_strip(state, 90, [["mul", 2], ["mul", 2]])
	Gates.update(state)
	assert_eq(group.soldiers.size(), 48, "30 + 15 + 3 = 48, never above brute cap")
	var gates: Array[Dictionary] = _gate_events(state)
	assert_eq(gates.size(), 2, "both mul panels fired")
	assert_eq(int(gates[0]["cap"]), 48, "first brute panel uses KIND_GROUP_CAP")
	assert_eq(int(gates[0]["added"]), 15, "30 + 15 = 45")
	assert_eq(int(gates[0]["after"]), 45, "first panel after")
	assert_eq(int(gates[1]["cap"]), 48, "second brute panel uses KIND_GROUP_CAP")
	assert_eq(int(gates[1]["added"]), 3, "45 + 3 = 48")
	assert_eq(int(gates[1]["after"]), 48, "second panel after")

func test_enemy_caps_alive_and_group() -> void:
	# Group A: 100 grunts at (2500, 54000) speed 150; group B: 450 at (7000, 54000)
	# speed 150. Strip at z=53000, panels mul 2 | mul 2 (A in panel 0, B in panel 1).
	# Enemies march down and cross when z <= strip z: 54000 - 150k <= 53000 - 90k
	# -> 1000 <= 60k -> k >= 16.7 -> tick 17 (enemy 51450 <= strip 51470).
	# Group A first (id order): before=100, living=550, cap = min(200, 100 + max(0,
	# 600 - 550)) = 150, room=50 -> mul 2 adds 1 clone to each of the first 50 crossers
	# -> added 50, A = 150. Living is now 600.
	# Group B: before=450, cap = min(200, 450 + max(0, 600 - 600)) = 200, room=0
	# -> added 0 despite 450 crossers.
	var state: BattleState = _make_state(0)
	var ga: EnemyGroup = _add_group(state, 100, 2500, 54000, 150)
	var gb: EnemyGroup = _add_group(state, 450, 7000, 54000, 150)
	_add_strip(state, 53000, [["mul", 2], ["mul", 2]])
	var all_events: Array[Dictionary] = []
	for k: int in range(1, 21):
		state.events = []
		_march(state)
		Gates.update(state)
		all_events.append_array(_gate_events(state))
	assert_eq(ga.soldiers.size(), 150, "A grew by the 50 alive-cap room")
	assert_eq(gb.soldiers.size(), 450, "B had no room")
	assert_eq(Array(ga.soldiers.gate).count(state.strips[0].id), 150,
		"100 originals + 50 clones all carry gate = S.id")
	assert_eq(all_events.size(), 2, "A and B fired on tick 17")
	var ea: Dictionary = all_events[0]
	assert_eq(int(ea["group"]), ga.id, "first event is group A")
	assert_eq((ea["crossers"] as Array).size(), 100, "A crossers")
	assert_eq(int(ea["before"]), 100, "A before")
	assert_eq(int(ea["added"]), 50, "A added the alive-cap room")
	assert_eq(int(ea["after"]), 150, "A after")
	assert_eq(int(ea["cap"]), 150, "A cap = min(200, 100 + (600-550))")
	var eb: Dictionary = all_events[1]
	assert_eq(int(eb["group"]), gb.id, "second event is group B")
	assert_eq((eb["crossers"] as Array).size(), 450, "B crossers")
	assert_eq(int(eb["before"]), 450, "B before")
	assert_eq(int(eb["added"]), 0, "B added nothing")
	assert_eq(int(eb["after"]), 450, "B after")
	assert_eq(int(eb["cap"]), 200, "B cap = min(200, 450 + 0)")

func test_enemy_crossing_and_on_strip_spawned() -> void:
	# Strip at z=54000 with div 2 | add 12. Group P: 7 grunts at (2500, 53000) speed 150
	# (already at/below the strip: on_strip_spawned sets gate = min(NONE, S.id) = S.id,
	# so P never crosses). Group Q: 3 at (2500, 55000) speed 150 (above the strip, not
	# marked). Q crosses when 55000 - 150k <= 54000 - 90k -> 1000 <= 60k -> tick 17
	# (Q 52450 <= strip 52470). div 2, seen=0: j=0 stays, j=1 removed, j=2 stays -> 1 loss.
	var state: BattleState = _make_state(0)
	var p: EnemyGroup = _add_group(state, 7, 2500, 53000, 150)
	var q: EnemyGroup = _add_group(state, 3, 2500, 55000, 150)
	var strip: GateStrip = _add_strip(state, 54000, [["div", 2], ["add", 12]])
	Gates.on_strip_spawned(state, strip)
	for i: int in p.soldiers.size():
		assert_eq(p.soldiers.gate[i], strip.id, "P marked at spawn")
	assert_eq(p.soldiers.gate[0] == BattleRules.ENEMY_GATE_NONE, false, "P no longer NONE")
	var all_events: Array[Dictionary] = []
	for k: int in range(1, 26):
		state.events = []
		_march(state)
		Gates.update(state)
		all_events.append_array(_gate_events(state))
	assert_eq(p.soldiers.size(), 7, "P never crossed")
	assert_eq(q.soldiers.size(), 2, "Q: 3 crossers, div 2 removed 1")
	assert_eq(all_events.size(), 1, "only Q fired")
	if not all_events.is_empty():
		var e: Dictionary = all_events[0]
		assert_eq(int(e["group"]), q.id, "event for group Q")
		assert_eq(int(e["team"]), BattleRules.ENEMY, "enemy team")
		assert_eq((e["crossers"] as Array).size(), 3, "3 crossers")
		assert_eq((e["removed"] as Array).size(), 1, "1 removed")
		assert_eq(int(e["before"]), 3, "before")
		assert_eq(int(e["after"]), 2, "after")
	assert_eq(int(strip.enemy_seen[0]), 3, "Q counted")

func test_removal_frees_paired_partners() -> void:
	# Two allies: a1 at z=0 (foe = e2), a2 at z=-450 (foe = e1). Enemy group: e1, e2 at
	# (2500, 1000) speed 150. Strip sub 1 at z=50 (low, so allies cross immediately).
	# Tick 1: strip z=-40; a1 (z=0) crosses, seen=0: 0 < 1 -> removed, freeing a1's
	#   partner e2 (foe = -1). a2 (z=-450) does not cross yet (-40 > -450).
	# Tick 6: strip z=-490; a2 crosses, seen=1: 1 < 1 false -> stays (foe still e1).
	# Tick 16: after 16 marches and 16 updates the enemies are at 1000 - 150*16 = -1400
	#   and the strip at 50 - 90*16 = -1390, so -1400 <= -1390: e1, e2 cross. Enemy seen=0:
	#   j=0 (e1): 0 < 1 -> removed, freeing e1's partner a2 (foe = -1);
	#   j=1 (e2): 1 < 1 -> stays.
	var state: BattleState = _make_state(0)
	var a1: int = _add_ally(state, 2500, 0)
	var a2: int = _add_ally(state, 2500, -450)
	var g: EnemyGroup = _add_group(state, 2, 2500, 1000, 150)
	var e1: int = g.soldiers.id[0]
	var e2: int = g.soldiers.id[1]
	var foes: PackedInt32Array = state.allies.foe
	foes[0] = e2
	foes[1] = e1
	state.allies.foe = foes
	var gfoes: PackedInt32Array = g.soldiers.foe
	gfoes[0] = a2  # e1 paired with a2
	gfoes[1] = a1  # e2 paired with a1
	g.soldiers.foe = gfoes
	_add_strip(state, 50, [["sub", 1], ["add", 12]])
	for k: int in range(1, 17):
		state.events = []
		_march(state)
		Gates.update(state)
		if k == 1:
			assert_eq(state.allies.size(), 1, "a1 removed")
			assert_eq(g.soldiers.foe[1], -1, "ally removal freed e2 (a1's partner)")
			assert_eq(g.soldiers.foe[0], a2, "e1 still paired with the surviving a2")
	assert_eq(state.allies.size(), 1, "a2 survived sub 1")
	assert_eq(g.soldiers.size(), 1, "e1 removed on the cross")
	assert_eq(g.soldiers.id[0], e2, "e2 remains")
	assert_eq(state.allies.foe[0], -1, "enemy removal freed a2's foe")
	assert_eq(state.phase, "running", "army alive")

func test_defeat_at_zero_allies() -> void:
	# 5 allies at (2500, 0), strip sub 8: tick 1, seen=0, all 5 crossers j=0..4 satisfy
	# seen + j < 8 -> all removed -> 0 allies -> phase defeat.
	var state: BattleState = _make_state(0)
	for i: int in 5:
		_add_ally(state, 2500, 0)
	_add_strip(state, 50, [["sub", 8], ["add", 12]])
	Gates.update(state)
	assert_eq(state.allies.size(), 0, "all removed")
	assert_eq(state.phase, "defeat", "defeat")
	assert_eq(_events(state, "defeat").size(), 1, "one defeat event")
	assert_eq(_events(state, "gate_loss").size(), 5, "5 gate losses")
	assert_eq(state.ally_losses, 0, "not counted as ally_losses")
	assert_eq(state.kills, 0, "not counted as kills")
	var e: Dictionary = _gate_events(state)[0]
	assert_eq(int(e["before"]), 5, "before")
	assert_eq(int(e["after"]), 0, "after")
	assert_eq((e["removed"] as Array).size(), 5, "removed 5")

func test_group_destroyed_at_zero() -> void:
	# 3 grunts at (2500, 55000) speed 150, strip sub 8 at z=54000. Tick 17 they cross
	# (52450 <= 52470); seen=0: 0,1,2 < 8 -> all 3 removed -> group removed, destroyed.
	var state: BattleState = _make_state(0)
	var g: EnemyGroup = _add_group(state, 3, 2500, 55000, 150)
	_add_strip(state, 54000, [["sub", 8], ["add", 12]])
	var all_events: Array[Dictionary] = []
	for k: int in range(1, 18):
		state.events = []
		_march(state)
		Gates.update(state)
		all_events.append_array(_events(state, "group_destroyed"))
		all_events.append_array(_events(state, "gate_loss"))
	assert_eq(state.groups.size(), 0, "group removed")
	assert_eq(all_events.size(), 4, "3 gate losses + 1 group_destroyed")
	assert_eq(state.kills, 0, "gate losses are not kills")

func test_despawn_waits_for_deep_army() -> void:
	# Allies at z=0 and z=-10000; strip starts at z=-5500 (add 1 panels).
	# Tick k: strip z = -5500 - 90k. Front ally crosses at tick 1 (-5590 <= 0).
	# Deep ally crosses when strip z <= -10000: k >= 50 (z=-10000 at k=50).
	# Despawn needs strip z < DESPAWN_Z (-6000) AND strip z < lowest ally z - SPACING
	# = -10000 - 450 = -10450. At k=50: z=-10000 -> kept. At k=55: z=-10450 -> kept
	# (not <). At k=56: z=-10540 -> removed.
	var state: BattleState = _make_state(0)
	_add_ally(state, 2500, 0)
	_add_ally(state, 2500, -10000)
	var strip: GateStrip = _add_strip(state, -5500, [["add", 1], ["add", 1]])
	for k: int in range(1, 51):
		state.events = []
		Gates.update(state)
	assert_eq(state.strips.size(), 1, "kept: deep army not swept yet")
	assert_eq(state.allies.gate[1], strip.id, "deep ally crossed at k=50")
	for k: int in range(51, 56):
		state.events = []
		Gates.update(state)
	assert_eq(state.strips.size(), 1, "kept at z=-10450 (not below)")
	state.events = []
	Gates.update(state)  # k=56: z=-10540
	assert_eq(state.strips.size(), 0, "removed below -10450 and -6000")
	# With no allies left to sweep, a strip despawns as soon as it passes DESPAWN_Z.
	var solo: BattleState = _make_state(0)
	_add_strip(solo, -5950, [["add", 1], ["add", 1]])
	Gates.update(solo)  # z=-6040 < -6000
	assert_eq(solo.strips.size(), 0, "removed with no allies")
