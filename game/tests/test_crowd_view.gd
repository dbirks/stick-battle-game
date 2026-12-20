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
		var soldier_index: int = group.soldiers.add(
			world.state.new_id(),
			5200 + i * BattleRules.HALF_SPACING,
			BattleRules.CONTACT_Z + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP)
		group.soldiers.slot[soldier_index] = i
	world.state.groups.append(group)
	var before: String = world.state_hash()
	view.refresh(events)
	assert_eq(view.enemy_mm.visible_instance_count, 7, "enemy visible count after fixture")
	assert_eq(view.enemy_mm.buffer.size(), 7 * 20, "20 floats per colored/custom 3D instance")
	assert_eq(world.state_hash(), before, "refresh does not mutate world")

	var first_x: int = group.soldiers.x[0]
	var first_z: int = group.soldiers.z[0]
	var expected := Vector3(
		float(first_x - BattleRules.START_X) / 1000.0,
		0.0,
		-float(first_z) / 1000.0)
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
	var soldier_id: int = world.state.allies.id[0]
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
	for ally_id: int in world.state.allies.id:
		events.append({"type": "kill", "id": ally_id, "team": BattleRules.ALLY})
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
	# Two enemy groups; some soldiers engaged (foe set) to exercise custom data.
	var g1 := EnemyGroup.new(world.state.new_id(), 5200, BattleRules.CONTACT_Z, 90, 0)
	for i: int in 6:
		var soldier_index: int = g1.soldiers.add(
			world.state.new_id(),
			5200 + i * BattleRules.HALF_SPACING,
			BattleRules.CONTACT_Z + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP)
		g1.soldiers.slot[soldier_index] = i
		if i % 2 == 0:
			g1.soldiers.foe[soldier_index] = world.state.allies.id[i]
	world.state.groups.append(g1)
	var g2 := EnemyGroup.new(world.state.new_id(), 7000, 12000, 150, 1)
	for i: int in 4:
		var soldier_index: int = g2.soldiers.add(
			world.state.new_id(),
			7000 + i * BattleRules.SPACING, 12000 + i * BattleRules.SPACING,
			BattleRules.ENEMY_HP)
		g2.soldiers.slot[soldier_index] = i
	world.state.groups.append(g2)
	world.state.bullets.add(world.state.new_id(), 5300, 800, world.state.allies.id[0])
	world.state.bullets.add(world.state.new_id(), 6100, 3000, g1.soldiers.id[0])
	world.state.bullets.add(world.state.new_id(), 4800, 200, world.state.allies.id[1])
	# Frame 1: flashes only. This also caches the previous frame's soldiers.
	var events: Array[Dictionary] = []
	events.append({"type": "hit", "target": world.state.allies.id[3]})
	events.append({"type": "melee_hit", "target": g1.soldiers.id[2]})
	view.refresh(events)
	# Frame 2: kills. The world does not move between refreshes, so the old
	# position cache and the view's previous-frame references agree.
	var kill_events: Array[Dictionary] = []
	kill_events.append({"type": "kill", "id": world.state.allies.id[5], "team": BattleRules.ALLY})
	kill_events.append({"type": "kill", "id": g1.soldiers.id[1], "team": BattleRules.ENEMY})
	kill_events.append({"type": "kill", "id": g2.soldiers.id[0], "team": BattleRules.ENEMY})
	kill_events.append({"type": "kill", "id": 999999, "team": BattleRules.ENEMY})
	view.refresh(kill_events)
	# Flash state at frame 2's write: set on frame 1 (6), decayed once (5).
	var flashes: Dictionary = {
		world.state.allies.id[3]: 5,
		g1.soldiers.id[2]: 5,
	}
	assert_eq(view.ally_mm.buffer, _reference_soldier_buffer([world.state.allies], BattleRules.ALLY, flashes),
			"ally buffer float-exact")
	assert_eq(view.enemy_mm.buffer, _reference_soldier_buffer([g1.soldiers, g2.soldiers], BattleRules.ENEMY, flashes),
			"enemy buffer float-exact")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 1),
			"death buffer float-exact")
	assert_eq(view.death_effects.size(), 3, "unknown-id kill spawns no death")
	# Frame 3: counts shrink (remove_dead-style) and flashes/deaths age once more.
	# The team scratches keep their capacity, so the published slices must cut
	# the stale tail and stay float-exact.
	_remove_troop(world.state.allies, 0)
	_remove_troop(g1.soldiers, 0)
	_remove_troop(g2.soldiers, 3)
	_remove_shot(world.state.bullets, 0)
	view.refresh([])
	var flashes3: Dictionary = {
		world.state.allies.id[2]: 4,
		g1.soldiers.id[1]: 4,
	}
	assert_eq(view.ally_mm.buffer, _reference_soldier_buffer([world.state.allies], BattleRules.ALLY, flashes3),
			"ally buffer float-exact after shrink")
	assert_eq(view.enemy_mm.buffer, _reference_soldier_buffer([g1.soldiers, g2.soldiers], BattleRules.ENEMY, flashes3),
			"enemy buffer float-exact after shrink")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact after shrink")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 2),
			"death buffer float-exact after shrink")
	view.free()


func _remove_troop(soldiers: Troops, index: int) -> void:
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(soldiers.size())
	for i: int in soldiers.size():
		keep[i] = 1
	keep[index] = 0
	soldiers.compact(keep)


func _remove_shot(bullets: Shots, index: int) -> void:
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(bullets.size())
	for i: int in bullets.size():
		keep[i] = 1
	keep[index] = 0
	bullets.compact(keep)


## The old straightforward method, kept as the reference: per-soldier trig
## basis, PackedFloat32Array literals, append_array growth, flash dict lookup.
func _reference_soldier_buffer(armies: Array, team: int, flashes: Dictionary) -> PackedFloat32Array:
	var color: Color = CrowdView.ALLY_COLOR if team == BattleRules.ALLY else CrowdView.ENEMY_COLOR
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for soldiers: Troops in armies:
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var foes: PackedInt32Array = soldiers.foe
		for i: int in soldiers.size():
			var id: int = ids[i]
			var yaw: float = 0.0 if team == BattleRules.ALLY else PI
			var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * CrowdView.FIGURE_SCALE)
			var origin: Vector3 = Vector3(
				float(xs[i] - BattleRules.START_X) / 1000.0, 0.0, -float(zs[i]) / 1000.0)
			buffer.append_array(PackedFloat32Array([
				basis.x.x, basis.y.x, basis.z.x, origin.x,
				basis.x.y, basis.y.y, basis.z.y, origin.y,
				basis.x.z, basis.y.z, basis.z.z, origin.z,
			]))
			buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
			buffer.append_array(PackedFloat32Array([
				float((id * 37) % 100) / 100.0,
				1.0 if foes[i] >= 0 else 0.0,
				float(int(flashes.get(id, 0))) / float(CrowdView.HIT_FLASH_FRAMES),
				0.0,
			]))
	return buffer


func _reference_bullet_buffer(bullets: Shots) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	var basis: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	for i: int in bullets.size():
		var origin: Vector3 = Vector3(
			float(xs[i] - BattleRules.START_X) / 1000.0, 0.0, -float(zs[i]) / 1000.0)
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
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for event: Dictionary in kills:
		var id: int = int(event.get("id", -1))
		var position: Dictionary = _reference_find(world, id)
		if position.is_empty():
			continue
		var team: int = int(event.get("team", BattleRules.ALLY))
		var progress: float = clampf((float(age_frames) / 60.0) / CrowdView.DEATH_LIFETIME, 0.0, 1.0)
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var fall: Basis = Basis(Vector3.RIGHT, progress * PI * 0.5)
		var basis: Basis = (Basis(Vector3.UP, yaw) * fall).scaled(
			Vector3.ONE * CrowdView.FIGURE_SCALE * (1.0 - 0.15 * progress))
		var origin: Vector3 = Vector3(
			float(int(position["x"]) - BattleRules.START_X) / 1000.0, 0.0,
			-float(int(position["z"])) / 1000.0)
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


func _reference_find(world: BattleWorld, id: int) -> Dictionary:
	var ally_index: int = world.state.allies.index_of(id)
	if ally_index >= 0:
		return {"x": world.state.allies.x[ally_index], "z": world.state.allies.z[ally_index]}
	for group: EnemyGroup in world.state.groups:
		var index: int = group.soldiers.index_of(id)
		if index >= 0:
			return {"x": group.soldiers.x[index], "z": group.soldiers.z[index]}
	return {}
