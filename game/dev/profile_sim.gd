extends SceneTree
## Dev tool: per-subsystem cost of BattleWorld.step in a fixed scenario.
## godot --headless --path game -s res://dev/profile_sim.gd -- [--ticks=600] [--allies=300] [--enemies=200] [--speed=60]

func _init() -> void:
	var ticks: int = 600
	var allies: int = 300
	var enemies: int = 200
	var speed: int = 60
	for a: String in OS.get_cmdline_user_args():
		var v: int = int(a.get_slice("=", 1))
		if a.begins_with("--ticks="): ticks = v
		elif a.begins_with("--allies="): allies = v
		elif a.begins_with("--enemies="): enemies = v
		elif a.begins_with("--speed="): speed = v
	var w := BattleWorld.new()
	var fixture: Dictionary = {"allies": allies, "blitz": OS.get_cmdline_user_args().has("--blitz"), "waves": [{"events": [
		{"t": 0, "kind": "group", "count": enemies, "x": 3000, "speed": speed},
		{"t": 0, "kind": "group", "count": enemies, "x": 7000, "speed": speed}]}]}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scenario="):
			var scenarios: Dictionary = (load("res://scenes/battle.gd") as GDScript).get_script_constant_map()["SCENARIOS"]
			fixture = BattleWorld.parse_fixture(scenarios[a.get_slice("=", 1)])["fixture"]
	w.reset(1, fixture)
	var names: Array[String] = ["move_squad", "waves", "march", "gates", "pickups", "assign_slots", "melee", "clash", "move_soldiers", "fire", "shells", "remove_dead", "check_clear"]
	var usec: Dictionary = {}
	for n: String in names:
		usec[n] = 0
	var s: BattleState = w.state
	var t_all: int = Time.get_ticks_usec()
	for i: int in ticks:
		s.events = []
		if s.phase == "defeat":
			break
		var t: int = Time.get_ticks_usec()
		Formation.move_squad(s); t = _lap(usec, "move_squad", t)
		Waves.update(s); t = _lap(usec, "waves", t)
		Formation.march_groups(s); t = _lap(usec, "march", t)
		Gates.update(s); t = _lap(usec, "gates", t)
		Pickups.update(s); t = _lap(usec, "pickups", t)
		Formation.assign_slots(s); t = _lap(usec, "assign_slots", t)
		Melee.update(s); t = _lap(usec, "melee", t)
		Clash.update(s); t = _lap(usec, "clash", t)
		Formation.move_soldiers(s); t = _lap(usec, "move_soldiers", t)
		Fire.update(s); t = _lap(usec, "fire", t)
		Shells.update(s); t = _lap(usec, "shells", t)
		s.remove_dead(); t = _lap(usec, "remove_dead", t)
		Waves.check_clear(s); t = _lap(usec, "check_clear", t)
		s.tick += 1
	var total: float = (Time.get_ticks_usec() - t_all) / 1000.0 / maxi(s.tick, 1)
	var parts: Array[String] = []
	for n: String in names:
		parts.append("%s=%.3f" % [n, usec[n] / 1000.0 / maxi(s.tick, 1)])
	print("PROFILE ticks=%d total_ms=%.3f %s | allies=%d enemies=%d kills=%d bullets=%d" % [s.tick, total, " ".join(parts), s.allies.size(), s.alive_enemy_count(), s.kills, s.bullets.size()])
	quit(0)

func _lap(usec: Dictionary, name: String, t: int) -> int:
	var now: int = Time.get_ticks_usec()
	usec[name] += now - t
	return now
