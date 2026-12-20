extends SceneTree
## Dev tool (ADR-0015): bit-identity reference for refactors. Steers like a simple gate chooser,
## hashes every tick's events plus the final state, and prints a checkpoint every 1000 ticks
## so a divergence can be located.
## godot --headless --path game -s res://dev/trace_hash.gd -- --seeds=1,2 --ticks=12000 [--scenario=heavy]

static func _panel_value(op: String, n: int, count: int) -> int:
	match op:
		"add": return count + n
		"sub": return count - n
		"mul": return count * n
		"div": return count / n
	return count

func _init() -> void:
	var ticks: int = 12000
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
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		var n_events: int = 0
		for i: int in ticks:
			var best_x: int = -1
			for st: GateStrip in w.state.strips:
				if st.ally_crossed or st.z < 0:
					continue
				var best_v: int = -1000000000
				for p: GatePanel in st.panels:
					var v: int = _panel_value(p.op, p.n, w.state.allies.size())
					if v > best_v:
						best_v = v
						best_x = (p.x0 + p.x1) / 2
				break
			w.set_target_x(best_x if best_x >= 0 else 5000)
			var events: Array[Dictionary] = w.step()
			n_events += events.size()
			ctx.update(JSON.stringify(events, "", true).to_utf8_buffer())
			if (i + 1) % 1000 == 0:
				print("CHECK seed=%s tick=%d %s" % [sd, i + 1, w.state_hash().substr(0, 16)])
		print("TRACE seed=%s tick=%d phase=%s wave=%d allies=%d kills=%d events=%d events_sha=%s state=%s" % [sd, w.state.tick, w.state.phase, w.state.wave, w.state.allies.size(), w.state.kills, n_events, ctx.finish().hex_encode().substr(0, 16), w.state_hash().substr(0, 16)])
	quit(0)
