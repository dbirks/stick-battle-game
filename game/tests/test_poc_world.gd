extends GdTest
## Regression tests for the authoritative POC simulation (docs/contracts/poc.md).

const CANONICAL_KEYS := [
	"schema", "tick", "seed", "rng", "player_x", "target_x", "coll_active",
	"coll_x", "coll_y", "score", "misses", "spawned", "resolved",
	"gap_remaining", "over", "fixture_remaining"]

func _world(reset_seed: int, fixture: Dictionary = {}) -> PocWorld:
	var w := PocWorld.new()
	w.reset(reset_seed, fixture)
	return w

func test_reset_initial_state() -> void:
	var w := _world(7)
	assert_eq(w.tick, 0, "tick starts at 0")
	assert_eq(w.player_x, 5000, "player_x is START_X")
	assert_eq(w.score, 0, "score starts at 0")
	assert_eq(w.spawned, 0, "spawned starts at 0")
	assert_eq(w.coll_active, false, "no collectible active")
	assert_eq(w.target_x, -1, "no target")
	assert_eq(w.over, false, "run not over")
	assert_eq(w.misses, 0, "misses 0")
	assert_eq(w.resolved, 0, "resolved 0")
	assert_eq(w.gap_remaining, 0, "gap 0 so first spawn is immediate")
	assert_eq(w.seed, 7, "seed recorded")
	var c: Dictionary = w.canonical()
	assert_eq(c["coll_x"], -1, "inactive coll_x is -1")
	assert_eq(c["coll_y"], -1, "inactive coll_y is -1")

func test_first_step_spawns() -> void:
	var w := _world(7)
	var events: Array[Dictionary] = w.step()
	assert_eq(events.size(), 1, "exactly one event on first step")
	var ev: Dictionary = events[0]
	assert_eq(ev["type"], "spawn", "event is a spawn")
	assert_eq(int(ev["tick"]), 0, "spawn event carries tick 0")
	assert_true(int(ev["x"]) >= PocWorld.SPAWN_MIN_X
		and int(ev["x"]) <= PocWorld.SPAWN_MAX_X, "spawn x within range")
	assert_eq(w.coll_y, 10000, "collectible at HEIGHT")
	assert_eq(w.spawned, 1, "spawned counter is 1")
	assert_eq(w.coll_active, true, "collectible active")
	assert_eq(w.tick, 1, "tick advanced to 1")

func test_movement() -> void:
	var w := _world(7)
	w.set_target_x(10000)
	w.step()
	assert_eq(w.player_x, 5120, "one step moves exactly PLAYER_SPEED")
	w.set_target_x(12000)
	assert_eq(w.target_x, PocWorld.WIDTH, "target past edge clamps to WIDTH")
	w.set_target_x(-5)
	assert_eq(w.target_x, 0, "target below edge clamps to 0")
	var px: int = w.player_x
	w.set_target_x(-1)
	w.step()
	assert_eq(w.player_x, px, "target -1 holds position")
	w.set_target_x(px + 50)
	w.step()
	assert_eq(w.player_x, px + 50, "reaching the target stops exactly on it")
	w.step()
	assert_eq(w.player_x, px + 50, "stays exactly on the target")

func test_catch() -> void:
	var w := _world(7, {"spawn_xs": [5000]})
	var collects := 0
	var misses_events := 0
	for i: int in range(131):
		for ev: Dictionary in w.step():
			if ev["type"] == "collect":
				collects += 1
			elif ev["type"] == "miss":
				misses_events += 1
	assert_eq(w.score, 1, "collectible at 5000 is caught by the player at 5000")
	assert_eq(collects, 1, "exactly one collect event in the sequence")
	assert_eq(misses_events, 0, "no miss events")
	assert_eq(w.misses, 0, "misses counter is 0")
	assert_eq(w.resolved, 1, "resolved 1")

func test_miss() -> void:
	var w := _world(7, {"spawn_xs": [9500]})
	var misses_events := 0
	for i: int in range(101):
		for ev: Dictionary in w.step():
			if ev["type"] == "miss":
				misses_events += 1
	assert_eq(w.misses, 1, "misses is 1")
	assert_eq(w.score, 0, "score stays 0")
	assert_eq(misses_events, 1, "exactly one miss event")

func test_catch_radius_edge() -> void:
	var w := _world(7, {"spawn_xs": [5600]})
	for i: int in range(101):
		w.step()
	assert_eq(w.score, 1, "collectible at 5600 is caught (diff == CATCH_RADIUS)")
	var w2 := _world(7, {"spawn_xs": [5601]})
	for i: int in range(101):
		w2.step()
	assert_eq(w2.score, 0, "collectible at 5601 is not caught")
	assert_eq(w2.misses, 1, "collectible at 5601 counts as a miss")

func test_run_over() -> void:
	var xs: Array[int] = []
	for i: int in range(PocWorld.COLLECTIBLES_PER_RUN):
		xs.append(5000)
	var w := _world(7, {"spawn_xs": xs})
	var run_over_events := 0
	for i: int in range(1400):
		for ev: Dictionary in w.step():
			if ev["type"] == "run_over":
				run_over_events += 1
	assert_eq(w.over, true, "run is over after 10 resolutions")
	assert_eq(w.score, 10, "all 10 collectibles collected")
	assert_eq(w.resolved, 10, "resolved counter is 10")
	assert_eq(run_over_events, 1, "exactly one run_over event")
	var t0: int = w.tick
	for i: int in range(10):
		var evs: Array[Dictionary] = w.step()
		assert_eq(evs.size(), 0, "no events after the run is over")
	assert_eq(w.tick, t0 + 10, "further steps only increment tick")

func test_spawn_gap_after_resolution() -> void:
	var w := _world(7, {"spawn_xs": [5000]})
	var first_resolve_tick := -1
	var spawn_ticks: Array[int] = []
	for i: int in range(300):
		for ev: Dictionary in w.step():
			if ev["type"] == "collect" or ev["type"] == "miss":
				if first_resolve_tick < 0:
					first_resolve_tick = int(ev["tick"])
			elif ev["type"] == "spawn":
				spawn_ticks.append(int(ev["tick"]))
	assert_eq(first_resolve_tick, 100, "first collectible resolves on tick 100")
	assert_true(spawn_ticks.size() >= 2, "a second spawn happened within 300 ticks")
	# Literal contract reading: resolution sets gap_remaining = SPAWN_GAP, and
	# step 4 spawns on the tick the gap becomes 0, i.e. exactly SPAWN_GAP ticks
	# after the resolution tick.
	assert_eq(spawn_ticks[1] - first_resolve_tick, PocWorld.SPAWN_GAP,
		"next spawn is exactly SPAWN_GAP ticks after the resolution")

func test_determinism_same_hash() -> void:
	var schedule: Array[int] = [0, 10000, 3000, 7000, 5000, -1, 9999, 123]
	var wa := _world(42)
	var wb := _world(42)
	var checkpoints := {100: "", 500: "", 1500: ""}
	for t: int in range(1, 1501):
		if t % 37 == 0:
			var target: int = schedule[(t / 37) % schedule.size()]
			wa.set_target_x(target)
			wb.set_target_x(target)
		wa.step()
		wb.step()
		if checkpoints.has(t):
			checkpoints[t] = wa.state_hash()
			assert_eq(wb.state_hash(), checkpoints[t],
				"identical state_hash at tick %d" % t)
	assert_eq(wa.tick, 1500, "world a ran 1500 ticks")
	assert_eq(wb.tick, 1500, "world b ran 1500 ticks")
	assert_true(wa.spawned > 1, "the schedule actually produced spawns")

func test_seeds_differ_and_zero_works() -> void:
	var w1 := _world(1)
	var w2 := _world(2)
	w1.step()
	w2.step()
	assert_true(w1.coll_x != w2.coll_x, "seeds 1 and 2 give different first spawn x")
	assert_true(w1.coll_x >= PocWorld.SPAWN_MIN_X
		and w1.coll_x <= PocWorld.SPAWN_MAX_X, "seed 1 spawn x within range")
	assert_true(w2.coll_x >= PocWorld.SPAWN_MIN_X
		and w2.coll_x <= PocWorld.SPAWN_MAX_X, "seed 2 spawn x within range")
	var w0 := _world(0)
	assert_eq(w0.rng.state, 0x9E3779B9, "seed 0 maps to 0x9E3779B9")
	w0.step()
	assert_eq(w0.spawned, 1, "seed 0 spawns on the first tick")
	assert_true(w0.coll_x >= PocWorld.SPAWN_MIN_X
		and w0.coll_x <= PocWorld.SPAWN_MAX_X, "seed 0 spawn x within range")

func test_state_hash_and_canonical_shape() -> void:
	var w := _world(7)
	var h: String = w.state_hash()
	assert_eq(h.length(), 64, "state_hash has 64 chars")
	var re := RegEx.create_from_string("^[0-9a-f]{64}$")
	assert_true(re.search(h) != null, "state_hash is 64 lowercase hex chars")
	var c: Dictionary = w.canonical()
	assert_eq(c.size(), 16, "canonical has exactly 16 keys")
	for key: String in CANONICAL_KEYS:
		assert_true(c.has(key), "canonical has key " + key)
	assert_eq(c["schema"], 2, "schema is 2")
	assert_eq((c["fixture_remaining"] as Array).size(), 0,
		"no fixture gives an empty fixture_remaining")

func test_pinned_rng_values() -> void:
	# First five Xorshift32.new(1).next() values, computed by hand from the
	# contract formula (x ^= x << 13; x ^= x >> 17; x ^= x << 5, mask 0xFFFFFFFF).
	# Pins the PRNG: any change to shifts, mask or zero-seed mapping fails here.
	var rng := Xorshift32.new(1)
	assert_eq(rng.next(), 270369, "xorshift32 seed 1 first next()")
	assert_eq(rng.next(), 67634689, "xorshift32 seed 1 second next()")
	assert_eq(rng.next(), 2647435461, "xorshift32 seed 1 third next()")
	assert_eq(rng.next(), 307599695, "xorshift32 seed 1 fourth next()")
	assert_eq(rng.next(), 2398689233, "xorshift32 seed 1 fifth next()")

func test_pinned_spawn_xs_seed_1() -> void:
	# First three spawn xs for seed 1 (no fixture), confirmed independently
	# against a recorded game trace.
	var w := _world(1)
	var spawn_xs: Array[int] = []
	for i: int in range(300):
		for ev: Dictionary in w.step():
			if ev["type"] == "spawn" and spawn_xs.size() < 3:
				spawn_xs.append(int(ev["x"]))
	assert_eq(spawn_xs, [839, 1675, 7835], "seed 1 first three spawn xs")

func test_pinned_state_hash_schema2() -> void:
	# Pins canonical schema 2: the hash below was computed once from the
	# authoritative implementation after reset(42) + the 1500-tick target
	# schedule below, and includes the schema and fixture_remaining keys.
	# Any silent change to the rules, RNG or canonical shape fails here.
	const schedule: Array[int] = [0, 10000, 3000, 7000, 5000, -1, 9999, 123]
	const PINNED_HASH := "428fcc2d7ee127b8c3255b6495e33d10e2693a2b6516c301677c22e792013b80"
	var w := _world(42)
	for t: int in range(1, 1501):
		if t % 37 == 0:
			w.set_target_x(schedule[(t / 37) % schedule.size()])
		w.step()
	assert_eq(w.state_hash(), PINNED_HASH, "pinned state_hash at tick 1500")

func test_parse_fixture_accepts_and_normalizes_old_valid_fixtures() -> void:
	assert_eq(PocWorld.parse_fixture({}), {"fixture": {}}, "empty fixture remains valid")
	var parsed: Dictionary = PocWorld.parse_fixture({
		"player_x": 1000.0,
		"spawn_xs": [0, 10000.0, 2500],
	})
	assert_true(parsed.has("fixture"), "old valid fixture is accepted")
	var fixture: Dictionary = parsed["fixture"]
	assert_eq(fixture["player_x"], 1000, "integral float player_x is normalized to int")
	assert_eq(typeof(fixture["player_x"]), TYPE_INT, "player_x output is an int")
	var spawn_xs: Array[int] = fixture["spawn_xs"]
	assert_eq(spawn_xs, [0, 10000, 2500], "spawn_xs values are normalized to ints")
	for x: int in spawn_xs:
		assert_eq(typeof(x), TYPE_INT, "spawn_xs output contains ints")
	var max_items: Array[int] = []
	for i: int in range(100):
		max_items.append(i)
	assert_true(PocWorld.parse_fixture({"spawn_xs": max_items}).has("fixture"),
		"100 spawn_xs items remain valid")

func test_parse_fixture_rejects_old_invalid_fixtures_with_same_messages() -> void:
	var oversized: Array[int] = []
	for i: int in range(101):
		oversized.append(i)
	var cases: Array = [
		[null, "fixture must be an object"],
		[[], "fixture must be an object"],
		[{"bogus": 1}, "Unknown fixture key"],
		[{"player_x": -1}, "player_x must be an integer from 0 to 10000"],
		[{"player_x": 10001}, "player_x must be an integer from 0 to 10000"],
		[{"player_x": 1.5}, "player_x must be an integer from 0 to 10000"],
		[{"player_x": true}, "player_x must be an integer from 0 to 10000"],
		[{"player_x": NAN}, "player_x must be an integer from 0 to 10000"],
		[{"player_x": INF}, "player_x must be an integer from 0 to 10000"],
		[{"spawn_xs": "x"}, "spawn_xs must be an array"],
		[{"spawn_xs": oversized}, "spawn_xs cannot contain more than 100 items"],
		[{"spawn_xs": [-1]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": [10001]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": [1.5]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": ["1"]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": [true]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": [NAN]}, "spawn_xs items must be integers from 0 to 10000"],
		[{"spawn_xs": [INF]}, "spawn_xs items must be integers from 0 to 10000"],
	]
	for case: Array in cases:
		var result: Dictionary = PocWorld.parse_fixture(case[0])
		assert_eq(result, {"error": case[1]}, "invalid fixture message for %s" % str(case[0]))

func test_fixture_remaining_changes_hash() -> void:
	# Two worlds identical except for unused fixture spawns: before schema 2
	# they had equal canonical state (and hash); now they must hash differently.
	var w1 := _world(1, {"spawn_xs": [5000]})
	var w2 := _world(1, {"spawn_xs": [5000, 7000]})
	w1.step()
	w2.step()
	var c1: Dictionary = w1.canonical()
	var c2: Dictionary = w2.canonical()
	assert_eq(c1["fixture_remaining"], [], "world 1 has no remaining fixtures")
	assert_eq(c2["fixture_remaining"], [7000],
		"world 2 keeps the unused fixture spawn x")
	assert_true(w1.state_hash() != w2.state_hash(),
		"different remaining fixtures give different state_hash")
