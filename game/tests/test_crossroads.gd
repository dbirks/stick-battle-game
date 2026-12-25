extends GdTest
## ADR-0022 Crossroads: clash attrition, the road stopping, horde merges, route forks, bounty.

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

## An engaged group of n soldiers of kind at CONTACT_Z, added by hand.
func _engaged_group(w: BattleWorld, n: int, kind: int = BattleRules.GRUNT, hp: int = 30) -> EnemyGroup:
	var g := EnemyGroup.new(w.state.new_id(), 5000, BattleRules.CONTACT_Z, 100, 0, kind)
	for i: int in n:
		g.soldiers.add(w.state.new_id(), 5000, BattleRules.CONTACT_Z, hp, kind)
	g.engaged = true
	w.state.groups.append(g)
	return g

# --- clash ----------------------------------------------------------------------------------

func test_clash_pools_hand_arithmetic() -> void:
	var w: BattleWorld = _world({"allies": 10, "blitz": true, "waves": []})
	var g: EnemyGroup = _engaged_group(w, 4)
	Clash.update(w.state)
	# Ally pool 10 * 30 = 300 centi: 3 hp off the front enemy, nothing carried.
	assert_eq(g.soldiers.hp[0], 27, "front enemy took 3 hp")
	assert_eq(g.soldiers.hp[1], 30, "second enemy untouched")
	assert_eq(w.state.clash_ally_pool, 0, "ally remainder")
	# Enemy pool 4 * 10 = 40 < 100: no damage yet, carried.
	assert_eq(w.state.clash_enemy_pool, 40, "enemy remainder")
	Clash.update(w.state)
	assert_eq(w.state.clash_enemy_pool, 80, "enemy pool grows")
	Clash.update(w.state)
	# 80 + 40 = 120: 1 hp off the front ally, 20 carried.
	assert_eq(w.state.allies.hp[0], 29, "front ally took 1 hp")
	assert_eq(w.state.clash_enemy_pool, 20, "enemy remainder after a hit")

func test_clash_kills_front_first_and_carries_across_soldiers() -> void:
	var w: BattleWorld = _world({"allies": 1000, "blitz": true, "waves": []})
	var g: EnemyGroup = _engaged_group(w, 3, BattleRules.GRUNT, 30)
	g.soldiers.hp[0] = 130  # pool 30000 centi = 300 hp: 130 + 30 + 30 kills three, 60 hp left over
	Clash.update(w.state)
	assert_eq(Array(g.soldiers.hp), [0, 0, 0], "all three dead, front first")
	assert_eq(w.state.clash_ally_pool, 0, "a pool that outlived every target is dropped")

func test_frenzy_clash_bonus_and_kind_weight() -> void:
	var w: BattleWorld = _world({"allies": 10, "blitz": true, "waves": []})
	_engaged_group(w, 1, BattleRules.BRUTE, 300)
	w.state.frenzy_ticks = 10
	Clash.update(w.state)
	assert_eq(w.state.clash_ally_pool, 50, "10 * 45 = 450: 4 hp dealt, 50 left")
	assert_eq(w.state.groups[0].soldiers.hp[0], 296, "the brute took 4 hp")
	assert_eq(w.state.clash_enemy_pool, BattleRules.KIND_CLASH[BattleRules.BRUTE] - 0, "a brute pushes 50")

func test_plain_fixture_has_no_clash_or_merge() -> void:
	var w: BattleWorld = _world({"allies": 10, "waves": []})
	var g: EnemyGroup = _engaged_group(w, 4)
	Clash.update(w.state)
	assert_eq(g.soldiers.hp[0], 30, "no clash outside blitz")
	assert_true(not w.state.clashing(), "plain fixtures never stop the road")

# --- the road stops ---------------------------------------------------------------------------

func test_road_and_wave_clock_stop_while_clashing() -> void:
	var w: BattleWorld = _world({"allies": 30, "blitz": true, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [["add", 5], ["div", 2]]},
		{"t": 0, "kind": "pickup", "x": 5000, "weapon": "rapid"},
		{"t": 500, "kind": "group", "count": 3, "x": 5000, "speed": 100}]}]})
	_run(w, 3)
	var strip_z: int = w.state.strips[0].z
	var pickup_z: int = w.state.pickups[0].z
	var wt: int = w.state.wave_tick
	_engaged_group(w, 50, BattleRules.GRUNT, 1000)
	assert_true(w.state.clashing(), "clashing")
	assert_eq(w.state.road_speed(), 0, "road speed 0")
	_run(w, 5)
	assert_eq(w.state.strips[0].z, strip_z, "strip holds")
	assert_eq(w.state.pickups[0].z, pickup_z, "pickup holds")
	assert_eq(w.state.wave_tick, wt, "wave clock holds")
	w.state.groups.clear()
	_run(w, 1)
	assert_eq(w.state.strips[0].z, strip_z - w.state.march_speed, "road moves again")

# --- merges -------------------------------------------------------------------------------------

func test_horde_joining_a_clash_merges() -> void:
	var w: BattleWorld = _world({"allies": 5, "blitz": true, "squad_x": 5000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 6, "x": 5000, "speed": 300},
		{"t": 20, "kind": "group", "count": 4, "x": 5000, "speed": 300}]}]})
	var events: Array[Dictionary] = []
	for _i: int in 400:
		events.append_array(w.step())
		if not _of(events, "merge").is_empty():
			break
	var merges: Array[Dictionary] = _of(events, "merge")
	assert_eq(merges.size(), 1, "one merge")
	assert_eq(_of(events, "engage").size(), 1, "one engage callout")
	var host: EnemyGroup = w.state.find_group(int(merges[0]["into"]))
	assert_true(host != null, "host alive")
	assert_eq(w.state.find_group(int(merges[0]["from"])), null, "joiner gone")
	assert_eq(int(merges[0]["count"]), 4, "count moved")
	var engaged: int = 0
	for g: EnemyGroup in w.state.groups:
		if g.engaged:
			engaged += 1
	assert_eq(engaged, 1, "a single engaged group")
	assert_true(w.state.wave_group_ids.has(host.id), "the wave still tracks the merged group")

func test_merge_keeps_ids_kinds_and_takes_larger_size() -> void:
	var w: BattleWorld = _world({"allies": 5, "blitz": true, "waves": []})
	var host: EnemyGroup = _engaged_group(w, 2)
	var big := EnemyGroup.new(w.state.new_id(), 5000, 900, 100, 0, BattleRules.GIANT)
	big.soldiers.add(w.state.new_id(), 5000, 900, 1000, BattleRules.GIANT)
	w.state.groups.append(big)
	w.state.wave_group_ids = [big.id]
	Clash.merge(w.state, host, big)
	assert_eq(host.soldiers.size(), 3, "3 soldiers")
	assert_eq(host.soldiers.kind[2], BattleRules.GIANT, "giant keeps its kind")
	assert_eq(host.soldiers.hp[2], 1000, "and its hp")
	assert_eq(host.kind, BattleRules.GIANT, "host takes the larger formation size")
	assert_true(w.state.wave_group_ids.has(host.id), "bookkeeping moved to the host")
	assert_true(not w.state.wave_group_ids.has(big.id), "the joiner left the wave list")
	assert_true(host.mixed, "mixed kinds")
	assert_eq(host.hit_kind(), BattleRules.GIANT, "hit boxes widen to the giant")

func test_merge_never_widens_past_the_road() -> void:
	var w: BattleWorld = _world({"allies": 5, "blitz": true, "waves": []})
	var host: EnemyGroup = _engaged_group(w, 100)
	var boss := EnemyGroup.new(w.state.new_id(), 5000, 900, 100, 0, BattleRules.BOSS)
	boss.soldiers.add(w.state.new_id(), 5000, 900, 3000, BattleRules.BOSS)
	w.state.groups.append(boss)
	Clash.merge(w.state, host, boss)
	assert_eq(host.kind, BattleRules.GRUNT, "100 grunts + a boss keep grunt spacing")
	assert_eq(host.hit_kind(), BattleRules.BOSS, "but bullets still find the boss")

# --- forks ----------------------------------------------------------------------------------

func _until(w: BattleWorld, type: String, max_ticks: int) -> Dictionary:
	for _i: int in max_ticks:
		for e: Dictionary in w.step():
			if String(e["type"]) == type:
				return e
	return {}

func test_fork_spawns_after_wave_events_and_route_follows_squad_side() -> void:
	var w := BattleWorld.new()
	w.reset(7)
	assert_true(w.state.forks, "generated games have forks")
	var spawn: Dictionary = _until(w, "fork_spawn", 3000)
	assert_true(not spawn.is_empty(), "a fork spawned in wave 0")
	assert_eq(w.state.wave, 0, "during wave 0")
	assert_eq(w.state.pending.size(), 0, "after every wave event")
	var routes: Array = spawn["routes"]
	assert_eq(routes.size(), 2, "two routes early")
	assert_true(routes[0] != routes[1], "distinct routes")
	# Keep the army on the left sign; clear enemies so nothing stalls the road.
	var taken: Dictionary = {}
	var start: Dictionary = {}
	for _i: int in 3000:
		w.set_target_x(1000)
		w.state.groups.clear()
		for e: Dictionary in w.step():
			if String(e["type"]) == "route":
				taken = e
			elif String(e["type"]) == "wave_start":
				start = e
		if not start.is_empty():
			break
	assert_eq(int(taken["index"]), 0, "left sign")
	assert_eq(int(taken["route"]), int(routes[0]), "left route taken")
	assert_eq(w.state.fork, null, "fork gone")
	assert_true(not taken.is_empty(), "route taken")
	assert_eq(int(start["wave"]), 1, "wave 1 starts after the fork")
	assert_eq(w.state.wave_route, int(routes[0]), "wave 1 runs the route")
	assert_eq(w.state.route, -1, "route consumed")

func test_next_wave_waits_for_the_fork() -> void:
	var w := BattleWorld.new()
	w.reset(3)
	_until(w, "fork_spawn", 3000)
	w.state.groups.clear()
	w.state.wave_group_ids.clear()
	w.state.fork.z = 30000
	_run(w, BattleRules.WAVE_GAP + 5)
	assert_eq(w.state.wave_tick, -1, "no wave starts while the fork is on the road")
	assert_eq(w.state.wave, 1, "wave 0 cleared")

func _gen(route: int, wave: int = 3, seed: int = 11) -> Array:
	var w := BattleWorld.new()
	w.reset(seed)
	w.state.wave = wave
	w.state.wave_route = route
	w.state.march_speed = 180
	return Waves._generate(w.state)

func _count(events: Array, kind: String, enemy: String = "") -> int:
	var n: int = 0
	for e: Dictionary in events:
		if String(e["kind"]) == kind and (enemy == "" or String(e.get("enemy", "")) == enemy):
			n += 1
	return n

func _budget(events: Array) -> int:
	var n: int = 0
	for e: Dictionary in events:
		if String(e["kind"]) == "group" and String(e["enemy"]) == "grunt":
			n += int(e["count"])
	return n

func test_route_modifiers() -> void:
	var plain: Array = _gen(-1)
	var safe: Array = _gen(BattleRules.SAFE)
	assert_eq(_count(safe, "group", "gunner"), 0, "SAFE: no gunners")
	assert_eq(_count(safe, "strip"), _count(plain, "strip") - 1, "SAFE: one strip fewer")
	assert_true(_budget(safe) < _budget(plain), "SAFE: smaller hordes")
	var rich: Array = _gen(BattleRules.RICH)
	assert_eq(_count(rich, "strip"), _count(plain, "strip") + 1, "RICH: one more strip")
	var golden: int = 0
	for e: Dictionary in rich:
		if String(e["kind"]) == "strip":
			for p: Variant in e["panels"]:
				if typeof(p) == TYPE_DICTIONARY and bool((p as Dictionary).get("golden", false)):
					golden += 1
	assert_true(golden >= 1, "RICH: a golden panel")
	assert_true(_budget(rich) > _budget(plain), "RICH: bigger hordes")
	var armory: Array = _gen(BattleRules.ARMORY)
	var early_pickup: bool = false
	for e: Dictionary in armory:
		if String(e["kind"]) == "pickup" and int(e["t"]) == 20:
			early_pickup = String(e["weapon"]) in ["heavy", "spread", "laser", "rocket"]
	assert_true(early_pickup, "ARMORY: an early special weapon pickup")
	var ambush: Array = _gen(BattleRules.AMBUSH)
	assert_eq(_count(ambush, "group", "gunner"), _count(plain, "group", "gunner") + 1, "AMBUSH: an extra gunner group")
	var bounty: Array = _gen(BattleRules.BOUNTY)
	var flagged: int = 0
	for e: Dictionary in bounty:
		if bool(e.get("bounty", false)):
			flagged += 1
			assert_eq(String(e["enemy"]), "giant", "wave 3 bounty is a giant")
	assert_eq(flagged, 1, "BOUNTY: one bounty target")

func test_ambush_opens_in_frenzy() -> void:
	var w := BattleWorld.new()
	w.reset(5)
	w.state.wave = 2
	w.state.route = BattleRules.AMBUSH
	w.state.wave_tick = -1
	w.state.gap_remaining = 1
	w.step()
	assert_eq(w.state.wave_route, BattleRules.AMBUSH, "ambush wave")
	assert_eq(w.state.frenzy_ticks, BattleRules.FRENZY_TICKS * 3 / 2 - 1, "opens in a long FRENZY (one tick of fire already counted)")

func test_bounty_pays_allies_when_target_dies() -> void:
	var w: BattleWorld = _world({"allies": 20, "blitz": true, "waves": []})
	w.state.wave = 2
	var g: EnemyGroup = _engaged_group(w, 1, BattleRules.BRUTE, 300)
	w.state.bounty_id = g.soldiers.id[0]
	g.soldiers.hp[0] = 0
	w.state.events = []
	w.state.remove_dead()
	assert_eq(w.state.allies.size(), 20 + BattleRules.BOUNTY_ALLIES, "20 + max(25, 20 / 3)")
	assert_eq(w.state.frenzy_ticks, BattleRules.FRENZY_TICKS, "and FRENZY")
	assert_eq(w.state.bounty_id, -1, "paid once")
	var paid: Array[Dictionary] = _of(w.state.events, "bounty")
	assert_eq(paid.size(), 1, "bounty event")

func test_generated_crossroads_game_is_deterministic() -> void:
	var a := BattleWorld.new()
	var b := BattleWorld.new()
	a.reset(9)
	b.reset(9)
	for i: int in 4000:
		a.set_target_x(2000 + (i / 300) % 2 * 6000)
		b.set_target_x(2000 + (i / 300) % 2 * 6000)
		a.step()
		b.step()
	assert_eq(a.state_hash(), b.state_hash(), "same hash")

# --- implementation review fixes (2026-12-24) -------------------------------------------------

func test_fast_clear_still_gets_a_fork() -> void:
	var w := BattleWorld.new()
	w.reset(4)
	# Wave 0 cleared before any fork spawned: the gap must spawn one and wait for it.
	w.state.pending.clear()
	w.state.groups.clear()
	w.state.wave_group_ids.clear()
	w.state.strips.clear()
	w.state.fork = null
	w.state.wave_tick = 5
	var events: Array[Dictionary] = _run(w, BattleRules.WAVE_GAP + 3)
	assert_eq(_of(events, "fork_spawn").size(), 1, "fork spawned in the gap")
	assert_eq(w.state.wave_tick, -1, "next wave waits")

func test_parked_strips_do_nothing_while_clashing() -> void:
	var w: BattleWorld = _world({"allies": 20, "blitz": true, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [["add", 5], ["add", 5]]}]}]})
	_run(w, 2)
	w.state.strips[0].z = -100  # mid-army
	_engaged_group(w, 30, BattleRules.GRUNT, 10000)
	var events: Array[Dictionary] = _run(w, 3)
	assert_eq(_of(events, "gate").size(), 0, "no crossings while the road is stopped")

func test_bounty_killed_by_a_gate_pays() -> void:
	var w: BattleWorld = _world({"allies": 30, "blitz": true, "waves": [{"events": [
		{"t": 0, "kind": "strip", "panels": [["div", 2], ["div", 2]]},
		{"t": 0, "kind": "group", "count": 2, "x": 5000, "speed": 300, "enemy": "brute"}]}]})
	_run(w, 1)
	var g: EnemyGroup = w.state.groups[0]
	w.state.bounty_id = g.soldiers.id[1]  # div 2 removes the second crosser
	var events: Array[Dictionary] = []
	for _i: int in 300:
		events.append_array(w.step())
		if not _of(events, "bounty").is_empty():
			break
	assert_eq(_of(events, "bounty").size(), 1, "paid on gate_loss")
	assert_eq(w.state.bounty_id, -1, "cleared")

func test_fork_index_uses_the_army_playable_range() -> void:
	var f := RouteFork.new(1, 1000, [0, 1, 2] as Array[int])
	var half: int = 2925
	assert_eq(f.route_index_at(half, half), 0, "leftmost reachable x picks the left sign")
	assert_eq(f.route_index_at(5000, half), 1, "middle")
	assert_eq(f.route_index_at(10000 - half, half), 2, "rightmost reachable x picks the right sign")
	assert_eq(f.route_index_at(3700, half), 0, "a third of the travel is the left sign")
	assert_eq(f.route_index_at(5000), 1, "no half width: plain thirds")
