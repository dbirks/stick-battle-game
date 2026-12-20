extends SceneTree
## Dev probe: splits Fire's cost in the heavy scenario (pure helpers timed separately).
func _init() -> void:
	var scenarios: Dictionary = (load("res://scenes/battle.gd") as GDScript).get_script_constant_map()["SCENARIOS"]
	var w := BattleWorld.new()
	w.reset(1, BattleWorld.parse_fixture(scenarios["heavy"])["fixture"])
	w.set_target_x(5000)
	for i: int in 600:
		w.step()
	var t_gd: int = 0; var t_hit: int = 0; var t_ord: int = 0; var t_fire: int = 0; var n: int = 0
	for i: int in 300:
		var s: BattleState = w.state
		var zs: PackedInt32Array = s.bullets.z
		var t0: int = Time.get_ticks_usec()
		var bi: Array[Dictionary] = []; var bo: Array[PackedInt32Array] = []; var hl: Array[PackedInt32Array] = []
		for g: EnemyGroup in s.groups:
			var d: Array = Fire._group_data(g.soldiers, zs, zs.size(), g.kind)
			bi.append(d[0]); bo.append(d[1]); hl.append(g.soldiers.hp.duplicate())
		var t1: int = Time.get_ticks_usec()
		for b: int in s.bullets.size():
			Fire._first_hit(s.groups, bi, bo, hl, s.bullets.x[b], s.bullets.z[b], s.bullets.z[b] + BattleRules.BULLET_SPEED)
		var t2: int = Time.get_ticks_usec()
		Fire._ids_ordered(s.allies.id)
		var t3: int = Time.get_ticks_usec()
		Fire.update(s)
		var t4: int = Time.get_ticks_usec()
		t_gd += t1 - t0; t_hit += t2 - t1; t_ord += t3 - t2; t_fire += t4 - t3; n += 1
		Formation.move_squad(s)
		w.state.events = []
		w.step()
	print("PROBE group_data=%.3f first_hit_all=%.3f ids_ordered=%.3f fire_update=%.3f ms groups=%d bullets=%d" % [t_gd / 1000.0 / n, t_hit / 1000.0 / n, t_ord / 1000.0 / n, t_fire / 1000.0 / n, w.state.groups.size(), w.state.bullets.size()])
	quit(0)
