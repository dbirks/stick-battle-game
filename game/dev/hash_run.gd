extends SceneTree
## Dev tool: state hash after N ticks for seeds, with a deterministic target schedule.
## godot --headless --path game -s res://dev/hash_run.gd -- --ticks=4000 --seeds=1,2,3 [--scenario=heavy]
## --scenario uses battle.gd's SCENARIOS fixture (e.g. heavy: sustained 300 vs ~800).
func _init() -> void:
	var ticks: int = 4000
	var seeds: PackedStringArray = ["1", "2", "3"]
	var fixture: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ticks="): ticks = int(a.get_slice("=", 1))
		elif a.begins_with("--seeds="): seeds = a.get_slice("=", 1).split(",")
		elif a.begins_with("--scenario="):
			var scenarios: Dictionary = (load("res://scenes/battle.gd") as GDScript).get_script_constant_map()["SCENARIOS"]
			fixture = BattleWorld.parse_fixture(scenarios[a.get_slice("=", 1)])["fixture"]
	for sd: String in seeds:
		var w := BattleWorld.new()
		w.reset(int(sd), fixture)
		for i: int in ticks:
			if i % 300 == 0:
				w.set_target_x((i * 37 + int(sd) * 1000) % 10001)
			w.step()
		print("HASH seed=%s tick=%d phase=%s wave=%d allies=%d kills=%d %s" % [sd, w.state.tick, w.state.phase, w.state.wave, w.state.allies.size(), w.state.kills, w.state_hash()])
	quit(0)
