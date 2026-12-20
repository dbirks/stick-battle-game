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
