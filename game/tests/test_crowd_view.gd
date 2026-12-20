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


## The optimized refresh() must write byte-identical MultiMesh buffers to the
## old straightforward method: per-soldier trig basis, packed-array literals,
## append_array growth and a flash dictionary lookup, copied below as reference.
func test_refresh_buffers_match_reference() -> void:
	var world := BattleWorld.new()
	world.reset(13, {"allies": 40})
	var view := CrowdView.new()
	view.bind(world)
	# Two enemy groups; some soldiers engaged (foe_id set) to exercise custom data.
	var g1 := EnemyGroup.new(world.state.new_id(), 5200, BattleRules.CONTACT_Z, 90, 0)
	for i: int in 6:
		var s := BSoldier.new(
			world.state.new_id(), BattleRules.ENEMY,
			5200 + i * BattleRules.HALF_SPACING,
			BattleRules.CONTACT_Z + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP, g1.id)
		s.slot = i
		if i % 2 == 0:
			s.foe_id = world.state.allies[i].id
		g1.soldiers.append(s)
	world.state.groups.append(g1)
	var g2 := EnemyGroup.new(world.state.new_id(), 7000, 12000, 150, 1)
	for i: int in 4:
		var s2 := BSoldier.new(
			world.state.new_id(), BattleRules.ENEMY,
			7000 + i * BattleRules.SPACING, 12000 + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP, g2.id)
		s2.slot = i
		g2.soldiers.append(s2)
	world.state.groups.append(g2)
	world.state.bullets.append(Bullet.new(world.state.new_id(), 5300, 800, world.state.allies[0].id))
	world.state.bullets.append(Bullet.new(world.state.new_id(), 6100, 3000, g1.soldiers[0].id))
	world.state.bullets.append(Bullet.new(world.state.new_id(), 4800, 200, world.state.allies[1].id))
	# Frame 1: flashes only. This also caches the previous frame's soldiers.
	var events: Array[Dictionary] = []
	events.append({"type": "hit", "target": world.state.allies[3].id})
	events.append({"type": "melee_hit", "target": g1.soldiers[2].id})
	view.refresh(events)
	# Frame 2: kills. The world does not move between refreshes, so the old
	# position cache and the view's previous-frame references agree.
	var kill_events: Array[Dictionary] = []
	kill_events.append({"type": "kill", "id": world.state.allies[5].id, "team": BattleRules.ALLY})
	kill_events.append({"type": "kill", "id": g1.soldiers[1].id, "team": BattleRules.ENEMY})
	kill_events.append({"type": "kill", "id": g2.soldiers[0].id, "team": BattleRules.ENEMY})
	kill_events.append({"type": "kill", "id": 999999, "team": BattleRules.ENEMY})
	view.refresh(kill_events)
	# Flash state at frame 2's write: set on frame 1 (6), decayed once (5).
	var flashes: Dictionary = {
		world.state.allies[3].id: 5,
		g1.soldiers[2].id: 5,
	}
	assert_eq(view.ally_mm.buffer, _reference_soldier_buffer(world.state.allies, BattleRules.ALLY, flashes),
			"ally buffer float-exact")
	var enemy_soldiers: Array[BSoldier] = []
	enemy_soldiers.append_array(g1.soldiers)
	enemy_soldiers.append_array(g2.soldiers)
	assert_eq(view.enemy_mm.buffer, _reference_soldier_buffer(enemy_soldiers, BattleRules.ENEMY, flashes),
			"enemy buffer float-exact")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 1),
			"death buffer float-exact")
	assert_eq(view.death_effects.size(), 3, "unknown-id kill spawns no death")
	# Frame 3: counts shrink (remove_dead-style) and flashes/deaths age once more.
	# The team scratches keep their capacity, so the published slices must cut
	# the stale tail and stay float-exact.
	world.state.allies.remove_at(0)
	g1.soldiers.remove_at(0)
	g2.soldiers.remove_at(3)
	world.state.bullets.remove_at(0)
	view.refresh([])
	var flashes3: Dictionary = {
		world.state.allies[2].id: 4,
		g1.soldiers[1].id: 4,
	}
	assert_eq(view.ally_mm.buffer, _reference_soldier_buffer(world.state.allies, BattleRules.ALLY, flashes3),
			"ally buffer float-exact after shrink")
	var enemy_soldiers3: Array[BSoldier] = []
	enemy_soldiers3.append_array(g1.soldiers)
	enemy_soldiers3.append_array(g2.soldiers)
	assert_eq(view.enemy_mm.buffer, _reference_soldier_buffer(enemy_soldiers3, BattleRules.ENEMY, flashes3),
			"enemy buffer float-exact after shrink")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact after shrink")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 2),
			"death buffer float-exact after shrink")
	view.free()


## The old straightforward method, kept as the reference: per-soldier trig
## basis, PackedFloat32Array literals, append_array growth, flash dict lookup.
func _reference_soldier_buffer(soldiers: Array[BSoldier], team: int, flashes: Dictionary) -> PackedFloat32Array:
	var color: Color = CrowdView.ALLY_COLOR if team == BattleRules.ALLY else CrowdView.ENEMY_COLOR
	var buffer := PackedFloat32Array()
	for soldier: BSoldier in soldiers:
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * CrowdView.FIGURE_SCALE)
		var origin: Vector3 = Vector3(
			float(soldier.x - BattleRules.START_X) / 1000.0, 0.0, -float(soldier.z) / 1000.0)
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, origin.x,
			basis.x.y, basis.y.y, basis.z.y, origin.y,
			basis.x.z, basis.y.z, basis.z.z, origin.z,
		]))
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		buffer.append_array(PackedFloat32Array([
			float((soldier.id * 37) % 100) / 100.0,
			1.0 if soldier.foe_id >= 0 else 0.0,
			float(int(flashes.get(soldier.id, 0))) / float(CrowdView.HIT_FLASH_FRAMES),
			0.0,
		]))
	return buffer


func _reference_bullet_buffer(bullets: Array[Bullet]) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	var basis := Basis(Vector3.RIGHT, PI * 0.5)
	for bullet: Bullet in bullets:
		var origin: Vector3 = Vector3(
			float(bullet.x - BattleRules.START_X) / 1000.0, 0.0, -float(bullet.z) / 1000.0)
		origin.y = 0.55
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, origin.x,
			basis.x.y, basis.y.y, basis.z.y, origin.y,
			basis.x.z, basis.y.z, basis.z.z, origin.z,
		]))
	return buffer


## Old _write_deaths over the old _positions cache. The world does not move
## between refreshes, so the cache holds each killed soldier's current x/z.
## Deaths spawned on an earlier frame age once per later refresh; views built
## outside the SceneTree get delta 0.0, so CrowdView falls back to exactly
## 1/60 per frame. `age_frames` is how many refreshes the deaths have lived.
func _reference_death_buffer(kills: Array[Dictionary], world: BattleWorld, age_frames: int) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	for event: Dictionary in kills:
		var id: int = int(event.get("id", -1))
		var soldier: BSoldier = _reference_find(world, id)
		if soldier == null:
			continue
		var team: int = int(event.get("team", BattleRules.ALLY))
		var progress: float = clampf((float(age_frames) / 60.0) / CrowdView.DEATH_LIFETIME, 0.0, 1.0)
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var fall := Basis(Vector3.RIGHT, progress * PI * 0.5)
		var basis: Basis = (Basis(Vector3.UP, yaw) * fall).scaled(
			Vector3.ONE * CrowdView.FIGURE_SCALE * (1.0 - 0.15 * progress))
		var origin: Vector3 = Vector3(
			float(soldier.x - BattleRules.START_X) / 1000.0, 0.0, -float(soldier.z) / 1000.0)
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, origin.x,
			basis.x.y, basis.y.y, basis.z.y, origin.y,
			basis.x.z, basis.y.z, basis.z.z, origin.z,
		]))
		var color: Color = CrowdView.ALLY_COLOR if team == BattleRules.ALLY else CrowdView.ENEMY_COLOR
		color.a = 1.0 - progress
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		buffer.append_array(PackedFloat32Array([
			float((id * 37) % 100) / 100.0, 0.0, 0.0, 0.0,
		]))
	return buffer


func _reference_find(world: BattleWorld, id: int) -> BSoldier:
	for soldier: BSoldier in world.state.allies:
		if soldier.id == id:
			return soldier
	for group: EnemyGroup in world.state.groups:
		for soldier: BSoldier in group.soldiers:
			if soldier.id == id:
				return soldier
	return null
