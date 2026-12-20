extends GdTest
## CrowdView consumes BattleWorld snapshots without changing them.


func test_crowd_counts_and_mapping() -> void:
	var world := BattleWorld.new()
	world.reset(7, {"allies": 25})
	var view := CrowdView.new()
	view.bind(world)
	var events: Array[Dictionary] = []
	view.refresh(events)
	assert_eq(view.ally_mm.visible_instance_count, 25, "ally visible count")
	assert_eq(view.enemy_mm.visible_instance_count, 0, "enemy visible count")
	assert_eq(view.ally_mm.instance_count, 25, "ally allocated count")
	assert_eq(view.enemy_mm.instance_count, 0, "enemy allocated count")

	var group := EnemyGroup.new(world.state.new_id(), 5200, BattleRules.CONTACT_Z, 90, 0)
	for i: int in 7:
		var soldier := BSoldier.new(
			world.state.new_id(), BattleRules.ENEMY,
			5200 + i * BattleRules.HALF_SPACING,
			BattleRules.CONTACT_Z + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP, group.id)
		soldier.slot = i
		group.soldiers.append(soldier)
	world.state.groups.append(group)
	var before: String = world.state_hash()
	view.refresh(events)
	assert_eq(view.enemy_mm.visible_instance_count, 7, "enemy visible count after fixture")
	assert_eq(view.enemy_mm.buffer.size(), 7 * 20, "20 floats per colored/custom 3D instance")
	assert_eq(world.state_hash(), before, "refresh does not mutate world")

	var first: BSoldier = group.soldiers[0]
	var expected := Vector3(
		float(first.x - BattleRules.START_X) / 1000.0,
		0.0,
		-float(first.z) / 1000.0)
	# The headless RenderingServer has no per-instance getters; inspect the uploaded buffer.
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	var transform_origin := Vector3(buffer[3], buffer[7], buffer[11])
	assert_true(transform_origin.is_equal_approx(expected), "first enemy transform origin")
	assert_true(absf(buffer[3] - expected.x) < 0.0001, "buffer origin x")
	assert_true(absf(buffer[7] - expected.y) < 0.0001, "buffer origin y")
	assert_true(absf(buffer[11] - expected.z) < 0.0001, "buffer origin z")
	view.free()


func test_hit_flash_and_death_cap() -> void:
	var world := BattleWorld.new()
	world.reset(11, {"allies": 70})
	var view := CrowdView.new()
	view.bind(world)
	var events: Array[Dictionary] = []
	var soldier_id: int = world.state.allies[0].id
	events.append({"type": "hit", "target": soldier_id})
	view.refresh(events)
	var buffer: PackedFloat32Array = view.ally_mm.buffer
	assert_true(buffer[18] > 0.99, "hit starts a full flash")
	events.clear()
	for i: int in 6:
		view.refresh(events)
	buffer = view.ally_mm.buffer
	assert_true(buffer[18] < 0.001, "hit flash expires after six frames")

	events.clear()
	for soldier: BSoldier in world.state.allies:
		events.append({"type": "kill", "id": soldier.id, "team": BattleRules.ALLY})
	view.refresh(events)
	assert_eq(view.death_effects.size(), CrowdView.MAX_DEATHS, "death effects capped at 64")
	assert_eq(view.death_mm.visible_instance_count, CrowdView.MAX_DEATHS, "death MultiMesh count")
	view.free()
