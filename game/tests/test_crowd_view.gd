extends GdTest

class ShakeProbe extends Node:
	var amount: float = 0.0

	func _add_shake(value: float) -> void:
		amount = value


## CrowdView consumes BattleWorld snapshots without changing them, and draws
## v3 character meshes, grounded shadows, weapon effects and kinetic deaths.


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
	var first_id: int = group.soldiers.id[0]
	var visual_offset: Vector2 = view._enemy_offset(first_id, BattleRules.GRUNT,
			group.soldiers.foe[0], group.engaged)
	var expected := Vector3(
		float(first_x - BattleRules.START_X) / 1000.0 + visual_offset.x,
		0.0,
		-float(first_z) / 1000.0 + visual_offset.y)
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


## Each enemy kind is drawn at KIND_SIZE[kind] scale; brute and up use the
## darker armoured tint. Health bars appear for exactly the big kinds.
func test_kind_scale_and_tint() -> void:
	var world := BattleWorld.new()
	world.reset(17, {"allies": 5})
	var view := CrowdView.new()
	view.bind(world)
	for kind: int in 4:
		var group := EnemyGroup.new(world.state.new_id(), 2000 + kind * 1000, 8000, 0, 0, kind)
		group.soldiers.add(world.state.new_id(), 2000 + kind * 1000, 8000,
				BattleRules.KIND_HP[kind], kind)
		world.state.groups.append(group)
	var events: Array[Dictionary] = []
	view.refresh(events)
	assert_eq(view.enemy_mm.visible_instance_count, 4, "one instance per kind")
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	for kind: int in 4:
		var offset: int = kind * CrowdView.SOLDIER_FLOATS
		var scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])
		# Rotation preserves column lengths; grunts alone get height variety.
		var x_length: float = Vector3(buffer[offset], buffer[offset + 4], buffer[offset + 8]).length()
		var y_length: float = Vector3(buffer[offset + 1], buffer[offset + 5], buffer[offset + 9]).length()
		var z_length: float = Vector3(buffer[offset + 2], buffer[offset + 6], buffer[offset + 10]).length()
		assert_true(absf(x_length - scale) < 0.0001, "kind %d x scale" % kind)
		assert_true(absf(z_length - scale) < 0.0001, "kind %d z scale" % kind)
		if kind >= BattleRules.BRUTE:
			assert_true(absf(y_length - scale) < 0.0001, "kind %d preserves KIND_SIZE y scale" % kind)
		else:
			assert_true(y_length >= scale * 0.94 - 0.0001 and y_length <= scale * 1.06 + 0.0001,
					"kind %d grunt height variety" % kind)
		var expected: Color = (CrowdView.ENEMY_COLOR if kind < BattleRules.BRUTE
				else CrowdView.ENEMY_ARMOR_COLOR)
		assert_true(absf(buffer[offset + 12] - expected.r) < 0.0001, "kind %d tint r" % kind)
		assert_true(absf(buffer[offset + 14] - expected.b) < 0.0001, "kind %d tint b" % kind)
	assert_true(CrowdView.ENEMY_ARMOR_COLOR.r < CrowdView.ENEMY_COLOR.r, "armoured tint is darker")
	# Only brute and up get a health bar.
	assert_eq(view.health_mm.visible_instance_count, 3, "health bars equal big-enemy count")
	view.free()


## One left-anchored fill quad per big enemy: width scaled by hp / KIND_HP[kind],
## raised above the figure by KIND_SIZE, colored red (low) to green (full).
func test_health_bars_scale_and_count() -> void:
	var world := BattleWorld.new()
	world.reset(19, {"allies": 5})
	var view := CrowdView.new()
	view.bind(world)
	assert_true(absf(CrowdView.HEALTH_BAR_WIDTH - 0.78) < 0.0001, "big-enemy bars are wider")
	assert_true(absf(CrowdView.HEALTH_BAR_HEIGHT - 0.16) < 0.0001, "big-enemy bars are taller")
	assert_true(absf(CrowdView.HEALTH_BAR_GAP - 0.32) < 0.0001, "big-enemy bars clear the crown")
	# One grunt (no bar) plus brute/giant/boss at known hp fractions.
	var specs: Array = [
		[BattleRules.GRUNT, 30, 4000, 9000],
		[BattleRules.BRUTE, 150, 5000, 9500],
		[BattleRules.GIANT, 1000, 6000, 10000],
		[BattleRules.BOSS, 750, 7000, 10500],
	]
	for spec: Array in specs:
		var group := EnemyGroup.new(world.state.new_id(), int(spec[2]), int(spec[3]), 0, 0, int(spec[0]))
		group.soldiers.add(world.state.new_id(), int(spec[2]), int(spec[3]), int(spec[1]), int(spec[0]))
		world.state.groups.append(group)
	var events: Array[Dictionary] = []
	view.refresh(events)
	assert_eq(view.health_mm.visible_instance_count, 3, "health bar count equals big-enemy count")
	var buffer: PackedFloat32Array = view.health_mm.buffer
	# The brute: hp 150/300 = half a bar.
	var bar_width: float = CrowdView.HEALTH_BAR_WIDTH * float(BattleRules.KIND_SIZE[BattleRules.BRUTE])
	var fraction: float = 0.5
	assert_true(absf(buffer[0] - bar_width * fraction) < 0.0001, "brute bar fill width")
	assert_true(absf(buffer[3] - (0.0 - bar_width * (1.0 - fraction) * 0.5)) < 0.0001, "brute bar left-anchored")
	assert_true(absf(buffer[7] - (CrowdView.FIGURE_HEIGHT + CrowdView.HEALTH_BAR_GAP) * 2.0) < 0.0001,
			"brute bar height above figure")
	var half: Color = CrowdView.HEALTH_LOW_COLOR.lerp(CrowdView.HEALTH_FULL_COLOR, fraction)
	assert_true(absf(buffer[12] - half.r) < 0.0001, "brute bar color")
	# The giant: full hp, full green bar.
	var giant_offset: int = CrowdView.QUAD_FLOATS
	assert_true(absf(buffer[giant_offset + 0] - CrowdView.HEALTH_BAR_WIDTH * 3.0) < 0.0001,
			"giant bar full width")
	assert_true(absf(buffer[giant_offset + 12] - CrowdView.HEALTH_FULL_COLOR.r) < 0.0001,
			"giant bar full green")
	# The boss: 750/3000 = a quarter bar.
	var boss_offset: int = 2 * CrowdView.QUAD_FLOATS
	var boss_fraction: float = 0.25
	assert_true(absf(buffer[boss_offset + 0] - CrowdView.HEALTH_BAR_WIDTH * 4.0 * boss_fraction) < 0.0001,
			"boss bar fill width")
	assert_true(buffer[boss_offset + 15] == 1.0, "bar color is opaque")
	view.free()


## `hit` events spawn 2-3 directional streaks at cached target positions; the
## pool never exceeds MAX_SPARKS and drops the oldest when full.
func test_spark_pool_cap_and_position() -> void:
	var world := BattleWorld.new()
	world.reset(23, {"allies": 120})
	var view := CrowdView.new()
	view.bind(world)
	var ids: PackedInt32Array = world.state.allies.id
	var events: Array[Dictionary] = []
	for i: int in 120:
		events.append({"type": "hit", "target": ids[i]})
	view.refresh(events)
	assert_eq(view.spark_effects.size(), CrowdView.MAX_SPARKS, "spark pool capped at 128")
	assert_eq(view.spark_mm.visible_instance_count, CrowdView.MAX_SPARKS, "spark MultiMesh count")
	assert_eq(view.spark_mm.buffer.size(), CrowdView.MAX_SPARKS * CrowdView.QUAD_FLOATS,
			"16 floats per spark streak")
	assert_true(view.spark_effects[0].has("basis"), "each spark is a directional streak")
	assert_true(view.spark_effects[0]["position"] != view.spark_effects[1]["position"],
			"streaks have deterministic directional offsets")
	# Unknown targets do not create a new burst.
	var before: int = view.spark_effects.size()
	view.refresh([{"type": "hit", "target": 999999}])
	assert_eq(view.spark_effects.size(), before, "unknown target spawns no spark")
	view.free()


## Light tracers use the active weapon's shape/color; dmg >= 40 always selects
## the larger orange heavy round.
func test_bullet_color_and_size_by_damage() -> void:
	var world := BattleWorld.new()
	world.reset(29, {"allies": 10})
	var view := CrowdView.new()
	view.bind(world)
	var owner_id: int = world.state.allies.id[0]
	world.state.bullets.add(world.state.new_id(), 4000, 1000, owner_id, 10)
	world.state.bullets.add(world.state.new_id(), 5000, 2000, owner_id, 40)
	world.state.bullets.add(world.state.new_id(), 6000, 3000, owner_id, 100)
	var events: Array[Dictionary] = []
	view.refresh(events)
	assert_eq(view.bullet_mm.visible_instance_count, 3, "three tracers")
	assert_eq(view.bullet_mm.buffer.size(), 3 * CrowdView.QUAD_FLOATS, "16 floats per tracer")
	var buffer: PackedFloat32Array = view.bullet_mm.buffer
	# Rifle tracer: yellow-white, unit scale.
	var light: Color = CrowdView.BULLET_COLOR
	assert_true(absf(buffer[12] - light.r) < 0.0001, "rifle tracer r")
	assert_true(absf(buffer[14] - light.b) < 0.0001, "rifle tracer b")
	assert_true(absf(buffer[0] - 1.0) < 0.0001, "rifle tracer unit scale")
	# Heavy (dmg >= 40): orange, bigger.
	var heavy: Color = CrowdView.BULLET_HEAVY_COLOR
	var offset: int = CrowdView.QUAD_FLOATS
	assert_true(absf(buffer[offset + 12] - heavy.r) < 0.0001, "heavy tracer r")
	assert_true(absf(buffer[offset + 14] - heavy.b) < 0.0001, "heavy tracer b")
	assert_true(absf(buffer[offset + 0] - CrowdView.BULLET_HEAVY_SCALE) < 0.0001, "heavy tracer scale")
	# 100 dmg is heavy too.
	offset = 2 * CrowdView.QUAD_FLOATS
	assert_true(absf(buffer[offset + 12] - heavy.r) < 0.0001, "100-dmg tracer is orange")
	assert_true(absf(buffer[offset + 0] - CrowdView.BULLET_HEAVY_SCALE) < 0.0001, "100-dmg tracer scale")
	view.free()


## The optimized refresh() must write byte-identical MultiMesh buffers to the
## straightforward method: per-soldier trig basis with per-kind scale/tint,
## packed-array literals, append_array growth and a flash dictionary lookup,
## copied below as reference. Health bars and damage-coloured tracers are
## compared against their own reference builders.
func test_refresh_buffers_match_reference() -> void:
	var world := BattleWorld.new()
	world.reset(13, {"allies": 40})
	var view := CrowdView.new()
	view.bind(world)
	# Two grunt groups; some soldiers engaged (foe set) to exercise custom data.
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
	# A brute group with known hp fractions exercises the health bars.
	# Wave 0, so full hp is the unscaled KIND_HP (ADR-0020 scales later waves).
	var g3 := EnemyGroup.new(world.state.new_id(), 9000, 15000, 110, 0, BattleRules.BRUTE)
	for i: int in 3:
		g3.soldiers.add(world.state.new_id(), 9000 + i * BattleRules.SPACING,
				15000 + i * BattleRules.SPACING, [300, 150, 300][i], BattleRules.BRUTE)
	world.state.groups.append(g3)
	world.state.bullets.add(world.state.new_id(), 5300, 800, world.state.allies.id[0], 10)
	world.state.bullets.add(world.state.new_id(), 6100, 3000, g1.soldiers.id[0], 40)
	world.state.bullets.add(world.state.new_id(), 4800, 200, world.state.allies.id[1], 10)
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
	assert_buffer_close(view.ally_mm.buffer, _reference_soldier_buffer(view, [world.state.allies], BattleRules.ALLY, flashes),
			"ally buffer matches organic reference")
	assert_buffer_close(view.enemy_mm.buffer, _reference_soldier_buffer(view, [g1.soldiers, g2.soldiers, g3.soldiers],
			BattleRules.ENEMY, flashes),
			"enemy buffer matches organic reference")
	assert_eq(view.health_mm.buffer, _reference_health_buffer(world.state.groups),
			"health buffer float-exact")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 0),
			"death buffer float-exact")
	assert_eq(view.death_effects.size(), 3, "unknown-id kill spawns no death")
	# Frame 3: counts shrink (remove_dead-style) and flashes/deaths age once more.
	# The team scratches keep their capacity, so the published slices must cut
	# the stale tail and stay float-exact.
	_remove_troop(world.state.allies, 0)
	_remove_troop(g1.soldiers, 0)
	_remove_troop(g2.soldiers, 3)
	_remove_troop(g3.soldiers, 1)
	_remove_shot(world.state.bullets, 0)
	view.refresh([])
	var flashes3: Dictionary = {
		world.state.allies.id[2]: 4,
		g1.soldiers.id[1]: 4,
	}
	assert_buffer_close(view.ally_mm.buffer, _reference_soldier_buffer(view, [world.state.allies], BattleRules.ALLY, flashes3),
			"ally buffer matches organic reference after shrink")
	assert_buffer_close(view.enemy_mm.buffer, _reference_soldier_buffer(view, [g1.soldiers, g2.soldiers, g3.soldiers],
			BattleRules.ENEMY, flashes3),
			"enemy buffer matches organic reference after shrink")
	assert_eq(view.health_mm.buffer, _reference_health_buffer(world.state.groups),
			"health buffer float-exact after shrink")
	assert_eq(view.bullet_mm.buffer, _reference_bullet_buffer(world.state.bullets),
			"bullet buffer float-exact after shrink")
	assert_eq(view.death_mm.buffer, _reference_death_buffer(kill_events, world, 1),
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


func assert_buffer_close(actual: PackedFloat32Array, expected: PackedFloat32Array, msg: String) -> void:
	assert_eq(actual.size(), expected.size(), msg + " size")
	if actual.size() != expected.size():
		return
	for i: int in actual.size():
		if absf(actual[i] - expected[i]) > 0.0002:
			failures.append("%s: float %d expected %.7f got %.7f" % [msg, i, expected[i], actual[i]])
			return


## Independent Basis-based reference for the organic transform and custom data.
func _reference_soldier_buffer(view: CrowdView, armies: Array, team: int, flashes: Dictionary,
		engaged: bool = false) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for soldiers: Troops in armies:
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var foes: PackedInt32Array = soldiers.foe
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			var id: int = ids[i]
			var kind: int = kinds[i]
			var flash: float = float(int(flashes.get(id, 0))) / float(CrowdView.HIT_FLASH_FRAMES)
			var color: Color
			var visual_offset: Vector2
			var yaw: float
			var x_scale: float
			var y_scale: float
			var z_scale: float
			if team == BattleRules.ALLY:
				visual_offset = view._jostle(id)
				yaw = CrowdView._hashed_yaw(id)
				x_scale = CrowdView.FIGURE_SCALE
				y_scale = CrowdView.FIGURE_SCALE * view._height_scale(id)
				z_scale = CrowdView.FIGURE_SCALE
				color = CrowdView.ALLY_COLOR
			else:
				visual_offset = view._enemy_offset(id, kind, foes[i], engaged)
				yaw = PI + CrowdView._hashed_yaw(id)
				var base_scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])
				x_scale = base_scale
				y_scale = base_scale
				z_scale = base_scale
				if kind >= BattleRules.BRUTE and flash > 0.0:
					x_scale *= 1.0 + flash * 0.10
					z_scale *= 1.0 + flash * 0.10
					y_scale *= 1.0 - flash * 0.06
				elif kind == BattleRules.GRUNT:
					y_scale *= view._height_scale(id)
				if kind == BattleRules.GUNNER:
					y_scale *= CrowdView.GUNNER_CROUCH_SCALE
				color = (CrowdView.GUNNER_COLOR if kind == BattleRules.GUNNER
						else (CrowdView.ENEMY_COLOR if kind < BattleRules.BRUTE
								else CrowdView.ENEMY_ARMOR_COLOR))
			var rotation: Basis = Basis(Vector3.UP, yaw)
			var basis: Basis = rotation * Basis.from_scale(Vector3(x_scale, y_scale, z_scale))
			var origin: Vector3 = Vector3(
				float(xs[i] - BattleRules.START_X) / 1000.0 + visual_offset.x, 0.0,
				-float(zs[i]) / 1000.0 + visual_offset.y)
			buffer.append_array(PackedFloat32Array([
				basis.x.x, basis.y.x, basis.z.x, origin.x,
				basis.x.y, basis.y.y, basis.z.y, origin.y,
				basis.x.z, basis.y.z, basis.z.z, origin.z,
			]))
			buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
			buffer.append_array(PackedFloat32Array([
				CrowdView._pack_soldier_cadence(id),
				1.0 if foes[i] >= 0 else 0.0,
				flash,
				(CrowdView.GUNNER_TIER if kind == BattleRules.GUNNER
						else float(kind) / 3.0) if team == BattleRules.ENEMY else 0.0,
			]))
	return buffer


## One left-anchored quad per big enemy, in group order.
func _reference_health_buffer(groups: Array) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for group: EnemyGroup in groups:
		var soldiers: Troops = group.soldiers
		var kinds: PackedInt32Array = soldiers.kind
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var hps: PackedInt32Array = soldiers.hp
		for i: int in soldiers.size():
			var kind: int = kinds[i]
			if kind < BattleRules.BRUTE:
				continue
			var size: float = float(BattleRules.KIND_SIZE[kind])
			var fraction: float = clampf(float(hps[i]) / float(BattleRules.KIND_HP[kind]), 0.0, 1.0)
			var bar_width: float = CrowdView.HEALTH_BAR_WIDTH * size
			var bar_height: float = CrowdView.HEALTH_BAR_HEIGHT * size
			var origin: Vector3 = Vector3(
				float(xs[i] - BattleRules.START_X) / 1000.0 - bar_width * (1.0 - fraction) * 0.5,
				(CrowdView.FIGURE_HEIGHT + CrowdView.HEALTH_BAR_GAP) * size,
				-float(zs[i]) / 1000.0)
			buffer.append_array(PackedFloat32Array([
				bar_width * fraction, 0.0, 0.0, origin.x,
				0.0, bar_height, 0.0, origin.y,
				0.0, 0.0, 1.0, origin.z,
			]))
			var color: Color = CrowdView.HEALTH_LOW_COLOR.lerp(CrowdView.HEALTH_FULL_COLOR, fraction)
			buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
	return buffer


## Tracers: per-dmg basis (heavy is BULLET_HEAVY_SCALE bigger) and color.
func _reference_bullet_buffer(bullets: Shots) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	var basis: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	var dmgs: PackedInt32Array = bullets.dmg
	for i: int in bullets.size():
		var heavy: bool = dmgs[i] >= CrowdView.BULLET_HEAVY_DAMAGE
		var bullet_basis: Basis = (basis.scaled(Vector3.ONE * CrowdView.BULLET_HEAVY_SCALE)
				if heavy else basis)
		var origin: Vector3 = Vector3(
			float(xs[i] - BattleRules.START_X) / 1000.0, 0.0, -float(zs[i]) / 1000.0)
		origin.y = CrowdView.BULLET_HEIGHT
		buffer.append_array(PackedFloat32Array([
			bullet_basis.x.x, bullet_basis.y.x, bullet_basis.z.x, origin.x,
			bullet_basis.x.y, bullet_basis.y.y, bullet_basis.z.y, origin.y,
			bullet_basis.x.z, bullet_basis.y.z, bullet_basis.z.z, origin.z,
		]))
		var color: Color = (CrowdView.BULLET_HEAVY_COLOR if heavy else CrowdView.BULLET_COLOR)
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
	return buffer


## Independent reference for the ballistic death arc. Views outside the SceneTree
## use the same 1/60 fallback delta as CrowdView; age_frames counts later refreshes.
func _reference_death_buffer(kills: Array[Dictionary], world: BattleWorld, age_frames: int) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for event: Dictionary in kills:
		var id: int = int(event.get("id", -1))
		var position: Dictionary = _reference_find(world, id)
		if position.is_empty():
			continue
		var team: int = int(event.get("team", BattleRules.ALLY))
		var kind: int = int(position["kind"])
		var progress: float = clampf((float(age_frames) / 60.0) / CrowdView.DEATH_LIFETIME, 0.0, 1.0)
		var side: float = -1.0 if id % 2 == 0 else 1.0
		var kick: float = 0.45 + float((id * 13) % 7) * 0.08
		var peak_h: float = 0.85 + float((id * 17) % 11) * 0.05
		var direction: float = 1.0 if team == BattleRules.ALLY else -1.0
		var drift: float = (0.35 + float((id * 7) % 5) * 0.1) * direction
		var pitch_direction: float = 1.0 if id % 2 == 0 else -1.0
		var pitch: float = (1.2 + float((id * 11) % 5) * 0.3) * pitch_direction
		var roll: float = (0.9 + float((id * 19) % 5) * 0.25) * -pitch_direction
		var origin: Vector3 = Vector3(
			float(int(position["x"]) - BattleRules.START_X) / 1000.0, 0.0,
			-float(int(position["z"])) / 1000.0)
		origin.x += side * kick * progress
		origin.z += drift * progress
		origin.y += 4.0 * progress * (1.0 - progress) * peak_h
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var tumble: Basis = Basis.from_euler(Vector3(pitch * progress, yaw, roll * progress))
		var size: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind]) * (1.0 - 0.18 * progress)
		var basis: Basis = tumble.scaled(Vector3.ONE * size)
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, origin.x,
			basis.x.y, basis.y.y, basis.z.y, origin.y,
			basis.x.z, basis.y.z, basis.z.z, origin.z,
		]))
		var color: Color = CrowdView.ALLY_COLOR if team == BattleRules.ALLY else CrowdView.ENEMY_COLOR
		color.a = 1.0 - progress
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		buffer.append_array(PackedFloat32Array([
			float((id * 37) % 100) / 100.0, 0.0, 0.0,
			(CrowdView.GUNNER_TIER if kind == BattleRules.GUNNER
					else float(kind) / 3.0) if team == BattleRules.ENEMY else 0.0,
		]))
	return buffer


func _reference_find(world: BattleWorld, id: int) -> Dictionary:
	var ally_index: int = world.state.allies.index_of(id)
	if ally_index >= 0:
		return {"x": world.state.allies.x[ally_index], "z": world.state.allies.z[ally_index],
				"kind": BattleRules.GRUNT}
	for group: EnemyGroup in world.state.groups:
		var index: int = group.soldiers.index_of(id)
		if index >= 0:
			return {"x": group.soldiers.x[index], "z": group.soldiers.z[index],
					"kind": group.soldiers.kind[index]}
	return {}


func test_shadow_count_tracks_living_soldiers() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(31, {"allies": 6})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	assert_true(absf(CrowdView.SHADOW_COLOR.a - 0.42) < 0.0001, "contact shadows are readable")
	assert_true(absf(CrowdView.SHADOW_WIDTH - 0.56) < 0.0001, "contact shadow width")
	assert_true(absf(CrowdView.SHADOW_DEPTH - 0.40) < 0.0001, "contact shadow depth")
	assert_eq(view.shadow_mm.visible_instance_count, 6, "one shadow per starting ally")
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, BattleRules.BOSS)
	group.soldiers.add(world.state.new_id(), 5000, 8000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(group)
	var before: String = world.state_hash()
	view.refresh([])
	assert_eq(view.shadow_mm.visible_instance_count, 7, "shadow count includes big enemies")
	assert_eq(world.state_hash(), before, "shadow refresh is read-only")
	var buffer: PackedFloat32Array = view.shadow_mm.buffer
	assert_true(absf(buffer[7] - CrowdView.SHADOW_Y) < 0.0001, "shadow sits just above ground")
	var boss_offset: int = 6 * CrowdView.QUAD_FLOATS
	assert_true(absf(buffer[boss_offset] - CrowdView.SHADOW_WIDTH * 4.0) < 0.0001,
			"boss shadow preserves KIND_SIZE")
	assert_true(absf(buffer[boss_offset + 9] + CrowdView.SHADOW_DEPTH * 4.0) < 0.0001,
			"shadow is a flat XZ oval")
	view.free()


func test_muzzle_recoil_and_expiry() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(37, {"allies": 4})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var owner: int = world.state.allies.id[0]
	world.state.weapon = BattleRules.RAPID
	var events: Array[Dictionary] = [{"type": "shot", "id": world.state.new_id(), "owner": owner}]
	view.refresh(events)
	assert_eq(view.muzzle_mm.visible_instance_count, 1, "shot spawns one muzzle flash")
	assert_eq(view.muzzle_effects[0]["weapon"], BattleRules.RAPID, "muzzle uses active weapon")
	var buffer: PackedFloat32Array = view.ally_mm.buffer
	assert_true(absf(buffer[17] + 1.0) < 0.0001, "shot starts full recoil")
	buffer = view.muzzle_mm.buffer
	assert_true(absf(buffer[12] - CrowdView.MUZZLE_RAPID_COLOR.r) < 0.0001, "rapid muzzle color")
	assert_true(absf(buffer[7] - CrowdView.MUZZLE_HEIGHT) < 0.0001, "muzzle barrel height")
	var expected_z: float = -float(world.state.allies.z[0]) / 1000.0 - CrowdView.MUZZLE_FORWARD
	assert_true(absf(buffer[11] - expected_z) < 0.0001, "muzzle barrel forward offset")
	view.refresh([])
	view.refresh([])
	assert_eq(view.muzzle_mm.visible_instance_count, 1, "muzzle lasts three refreshes")
	view.refresh([])
	assert_eq(view.muzzle_mm.visible_instance_count, 0, "muzzle expires")
	for i: int in 3:
		view.refresh([])
	buffer = view.ally_mm.buffer
	assert_true(absf(buffer[17]) < 0.0001, "recoil expires after RECOIL_FRAMES")
	view.free()


func test_gate_loss_spawns_tumble_death() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(41, {"allies": 5})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var id: int = world.state.allies.id[2]
	view.refresh([{"type": "gate_loss", "id": id, "team": BattleRules.ALLY}])
	assert_eq(view.death_effects.size(), 1, "gate loss spawns a death tumble")
	assert_true(bool(view.death_effects[0]["gate_loss"]), "gate loss uses upward-pop variant")
	assert_eq(view.death_mm.visible_instance_count, 1, "gate loss death is rendered")
	view.refresh([])
	var buffer: PackedFloat32Array = view.death_mm.buffer
	assert_true(buffer[7] > 0.0, "gate loss death pops upward")
	assert_true(buffer[15] < 1.0, "death fades while tumbling")
	view.free()


func test_boss_death_preserves_kind_size() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(43, {"allies": 5})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, BattleRules.BOSS)
	var boss_id: int = world.state.new_id()
	group.soldiers.add(boss_id, 5000, 8000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(group)
	view.refresh([])
	view.refresh([{"type": "kill", "id": boss_id, "team": BattleRules.ENEMY}])
	assert_eq(view.death_effects.size(), 1, "boss kill spawns one death")
	assert_eq(view.death_effects[0]["kind"], BattleRules.BOSS, "death retains boss kind")
	var buffer: PackedFloat32Array = view.death_mm.buffer
	var scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[BattleRules.BOSS])
	assert_true(absf(absf(buffer[0]) - scale) < 0.0001, "boss death x scale")
	assert_true(absf(absf(buffer[5]) - scale) < 0.0001, "boss death y scale")
	assert_true(absf(absf(buffer[10]) - scale) < 0.0001, "boss death z scale")
	assert_true(absf(buffer[19] - 1.0) < 0.0001, "boss death armor tier")
	view.free()


func test_squad_lean_clamps_and_restarts() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(47, {"allies": 5, "squad_x": 0})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var material: ShaderMaterial = view.ally_instance.material_override as ShaderMaterial
	assert_eq(float(material.get_shader_parameter("squad_lean")), 0.0, "lean starts at zero")
	for i: int in 10:
		world.state.squad_x = mini(10000, world.state.squad_x + 1000)
		view.refresh([])
	var lean: float = float(material.get_shader_parameter("squad_lean"))
	assert_true(lean > 0.3 and lean <= 0.35, "positive lean is smoothed and clamped")
	for i: int in 10:
		world.state.squad_x = maxi(0, world.state.squad_x - 1000)
		view.refresh([])
	lean = float(material.get_shader_parameter("squad_lean"))
	assert_true(lean < -0.3 and lean >= -0.35, "negative lean is smoothed and clamped")
	view.on_restart()
	assert_eq(float(material.get_shader_parameter("squad_lean")), 0.0, "restart clears lean")
	view.free()


func test_spawn_pop_in_and_enemy_armor_custom_data() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(53, {"allies": 2})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var buffer: PackedFloat32Array = view.ally_mm.buffer
	assert_true(absf(buffer[19]) < 0.0001, "starting squad does not pop on bind")
	var new_id: int = world.state.new_id()
	world.state.allies.add(new_id, 5000, 0, BattleRules.ALLY_HP)
	view.refresh([])
	buffer = view.ally_mm.buffer
	assert_true(absf(buffer[2 * CrowdView.SOLDIER_FLOATS + 19] - 1.0) < 0.0001,
			"new ally starts at full pop progress")
	view.refresh([])
	buffer = view.ally_mm.buffer
	assert_true(buffer[2 * CrowdView.SOLDIER_FLOATS + 19] < 1.0, "pop progress decays")
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, BattleRules.GIANT)
	group.soldiers.add(world.state.new_id(), 5000, 8000, BattleRules.KIND_HP[BattleRules.GIANT], BattleRules.GIANT)
	world.state.groups.append(group)
	view.refresh([])
	buffer = view.enemy_mm.buffer
	assert_true(absf(buffer[19] - 2.0 / 3.0) < 0.0001, "enemy custom w is armor tier")
	view.free()


func test_weapon_distinct_tracers() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(59, {"allies": 3})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var owner: int = world.state.allies.id[0]
	world.state.bullets.add(world.state.new_id(), 5000, 1000, owner, 10)
	var weapons: Array[int] = [BattleRules.RIFLE, BattleRules.RAPID, BattleRules.SPREAD]
	var colors: Array[Color] = [CrowdView.BULLET_COLOR, CrowdView.BULLET_RAPID_COLOR, CrowdView.BULLET_SPREAD_COLOR]
	var widths: Array[float] = [1.0, 0.45, 1.25]
	for i: int in 3:
		world.state.weapon = weapons[i]
		view.refresh([])
		var buffer: PackedFloat32Array = view.bullet_mm.buffer
		assert_true(absf(buffer[12] - colors[i].r) < 0.0001, "weapon tracer color %d" % i)
		assert_true(absf(buffer[14] - colors[i].b) < 0.0001, "weapon tracer blue %d" % i)
		assert_true(absf(buffer[0] - widths[i]) < 0.0001, "weapon tracer shape %d" % i)
	world.state.bullets = Shots.new()
	world.state.weapon = BattleRules.HEAVY
	world.state.bullets.add(world.state.new_id(), 5000, 1000, owner, 40)
	view.refresh([])
	var heavy_buffer: PackedFloat32Array = view.bullet_mm.buffer
	assert_true(absf(heavy_buffer[12] - CrowdView.BULLET_HEAVY_COLOR.r) < 0.0001, "heavy tracer color")
	assert_true(absf(heavy_buffer[0] - CrowdView.BULLET_HEAVY_SCALE) < 0.0001, "heavy tracer scale")
	view.free()


func test_big_enemy_hit_squash() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(61, {"allies": 5})
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, BattleRules.BOSS)
	var boss_id: int = world.state.new_id()
	group.soldiers.add(boss_id, 5000, 8000, BattleRules.KIND_HP[BattleRules.BOSS], BattleRules.BOSS)
	world.state.groups.append(group)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([{"type": "hit", "target": boss_id}])
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	var scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[BattleRules.BOSS])
	var x_length: float = Vector3(buffer[0], buffer[4], buffer[8]).length()
	var y_length: float = Vector3(buffer[1], buffer[5], buffer[9]).length()
	var z_length: float = Vector3(buffer[2], buffer[6], buffer[10]).length()
	assert_true(absf(x_length - scale * 1.10) < 0.0001, "hit widens boss X")
	assert_true(absf(y_length - scale * 0.94) < 0.0001, "hit compresses boss Y")
	assert_true(absf(z_length - scale * 1.10) < 0.0001, "hit widens boss Z")
	view.free()


func test_marching_dust_emits_and_is_capped() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(67, {"allies": 5})
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, BattleRules.GIANT)
	group.soldiers.add(world.state.new_id(), 5000, 8000, BattleRules.KIND_HP[BattleRules.GIANT], BattleRules.GIANT)
	world.state.groups.append(group)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	for i: int in 8:
		view.refresh([])
	assert_true(view.dust_mm.visible_instance_count > 0, "marching and giant dust emit")
	assert_true(view.dust_mm.visible_instance_count <= CrowdView.MAX_DUST, "dust pool is capped")
	var buffer: PackedFloat32Array = view.dust_mm.buffer
	assert_true(buffer[15] <= CrowdView.DUST_ALPHA, "dust starts subtle")
	view.free()


func test_jostle_is_deterministic_and_id_varied() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(71, {"allies": 2, "waves": []})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view._time = 1.25
	var first: Vector2 = view._jostle(101)
	var second: Vector2 = view._jostle(102)
	assert_true(first.distance_to(second) > 0.0001, "different ids jostle differently")
	assert_eq(view._jostle(101), first, "same id and time is repeatable")
	view._time = 1.50
	assert_true(view._jostle(101).distance_to(first) > 0.0001, "jostle advances with time")
	view.free()


func test_cadence_bucket_packing_round_trip() -> void:
	for bucket: int in 8:
		var packed: float = CrowdView.pack_cadence(0.37, bucket)
		var phase: float = fposmod(packed, 1.0)
		assert_true(absf(phase - 0.37) < 0.0001, "phase survives cadence packing")
		assert_eq(int(floor(packed)), bucket, "cadence bucket survives packing")
	var world: BattleWorld = BattleWorld.new()
	world.reset(73, {"allies": 1, "waves": []})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var id: int = world.state.allies.id[0]
	var packed_buffer: float = view.ally_mm.buffer[16]
	var expected_phase: float = float((id * 37) % 100) / 100.0
	assert_true(absf(fposmod(packed_buffer, 1.0) - expected_phase) < 0.0001,
			"buffer phase round-trips through float32")
	var buffer_bucket: int = int(floor(packed_buffer))
	assert_true(buffer_bucket >= 0 and buffer_bucket <= 7, "buffer cadence bucket is in range")
	view.free()


func test_shadows_follow_soldier_offsets_after_layout_changes() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(83, {"allies": 2, "waves": []})
	for kind: int in [BattleRules.GRUNT, BattleRules.BRUTE]:
		var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, kind)
		group.soldiers.add(world.state.new_id(), 5000, 8000, BattleRules.KIND_HP[kind], kind)
		world.state.groups.append(group)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	for frame: int in 2:
		view.refresh([])
		_assert_shadow_origins(view)
	_remove_troop(world.state.allies, 0)
	view.refresh([])
	_assert_shadow_origins(view)
	view.free()


func _assert_shadow_origins(view: CrowdView) -> void:
	var ally_count: int = view._world.state.allies.size()
	var ally_buffer: PackedFloat32Array = view.ally_mm.buffer
	var shadow_buffer: PackedFloat32Array = view.shadow_mm.buffer
	for i: int in ally_count:
		var soldier_offset: int = i * CrowdView.SOLDIER_FLOATS
		var shadow_offset: int = i * CrowdView.QUAD_FLOATS
		assert_true(absf(ally_buffer[soldier_offset + 3] - shadow_buffer[shadow_offset + 3]) < 0.0001,
				"ally shadow follows x jostle")
		assert_true(absf(ally_buffer[soldier_offset + 11] - shadow_buffer[shadow_offset + 11]) < 0.0001,
				"ally shadow follows z jostle")
	var enemy_buffer: PackedFloat32Array = view.enemy_mm.buffer
	var enemy_count: int = enemy_buffer.size() / CrowdView.SOLDIER_FLOATS
	for i: int in enemy_count:
		var soldier_offset: int = i * CrowdView.SOLDIER_FLOATS
		var shadow_offset: int = (ally_count + i) * CrowdView.QUAD_FLOATS
		assert_true(absf(enemy_buffer[soldier_offset + 3] - shadow_buffer[shadow_offset + 3]) < 0.0001,
				"enemy shadow follows x jostle")
		assert_true(absf(enemy_buffer[soldier_offset + 11] - shadow_buffer[shadow_offset + 11]) < 0.0001,
				"enemy shadow follows z jostle")


func test_big_enemy_basis_preserves_kind_size() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(79, {"allies": 1, "waves": []})
	for kind: int in range(BattleRules.BRUTE, BattleRules.KIND_SIZE.size()):
		var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, 8000, 0, 0, kind)
		group.soldiers.add(world.state.new_id(), 5000, 8000, BattleRules.KIND_HP[kind], kind)
		world.state.groups.append(group)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	for kind: int in range(BattleRules.BRUTE, BattleRules.KIND_SIZE.size()):
		var offset: int = (kind - BattleRules.BRUTE) * CrowdView.SOLDIER_FLOATS
		var scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])
		var expected_y: float = scale
		if kind == BattleRules.GUNNER:
			# ADR-0021: gunners crouch, so their height scale is reduced.
			expected_y *= CrowdView.GUNNER_CROUCH_SCALE
		var x_length: float = Vector3(buffer[offset], buffer[offset + 4], buffer[offset + 8]).length()
		var y_length: float = Vector3(buffer[offset + 1], buffer[offset + 5], buffer[offset + 9]).length()
		var z_length: float = Vector3(buffer[offset + 2], buffer[offset + 6], buffer[offset + 10]).length()
		assert_true(absf(x_length - scale) < 0.0001, "big enemy x scale is KIND_SIZE")
		assert_true(absf(y_length - expected_y) < 0.0001, "big enemy y scale is KIND_SIZE (gunner crouches)")
		assert_true(absf(z_length - scale) < 0.0001, "big enemy z scale is KIND_SIZE")
	view.free()


## ADR-0021 gunner: dark purple-grey tint (never red), crouched height, one
## shoulder tube per soldier aimed at the squad, health bar like other big kinds.
func test_gunner_tint_crouch_and_tube() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(97, {"allies": 5})
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 4600,
			BattleRules.GUNNER_STAND_Z, 0, 0, BattleRules.GUNNER)
	for i: int in 3:
		group.soldiers.add(world.state.new_id(), 4200 + i * BattleRules.SPACING * 2,
				BattleRules.GUNNER_STAND_Z, BattleRules.KIND_HP[BattleRules.GUNNER], BattleRules.GUNNER)
	world.state.groups.append(group)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	assert_eq(view.enemy_mm.visible_instance_count, 3, "one instance per gunner")
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	var scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[BattleRules.GUNNER])
	assert_true(CrowdView.GUNNER_COLOR.r < CrowdView.ENEMY_COLOR.r, "gunner tint is not red")
	for i: int in 3:
		var offset: int = i * CrowdView.SOLDIER_FLOATS
		assert_true(absf(buffer[offset + 12] - CrowdView.GUNNER_COLOR.r) < 0.0001, "gunner tint r")
		assert_true(absf(buffer[offset + 13] - CrowdView.GUNNER_COLOR.g) < 0.0001, "gunner tint g")
		assert_true(absf(buffer[offset + 14] - CrowdView.GUNNER_COLOR.b) < 0.0001, "gunner tint b")
		var x_length: float = Vector3(buffer[offset], buffer[offset + 4], buffer[offset + 8]).length()
		var y_length: float = Vector3(buffer[offset + 1], buffer[offset + 5], buffer[offset + 9]).length()
		assert_true(absf(x_length - scale) < 0.0001, "gunner keeps KIND_SIZE x scale")
		assert_true(absf(y_length - scale * CrowdView.GUNNER_CROUCH_SCALE) < 0.0001, "gunner crouches")
	# Review bug 6: kind/3 gave gunners tier 1.33 and a full Boss crown; their own
	# tier must stay under every decoration threshold (0.3/0.6/0.9).
	assert_true(CrowdView.GUNNER_TIER < 0.3, "gunner tier trips no pauldron/horn/crown")
	assert_eq(CrowdView._enemy_tier(BattleRules.GUNNER), CrowdView.GUNNER_TIER, "tier helper for gunners")
	assert_eq(CrowdView._enemy_tier(BattleRules.BOSS), 1.0, "tier helper unchanged for bosses")
	for i: int in 3:
		assert_true(absf(buffer[i * CrowdView.SOLDIER_FLOATS + 19] - CrowdView.GUNNER_TIER) < 0.0001,
				"gunner instance carries the low tier")
	assert_eq(view.tube_mm.visible_instance_count, 3, "one tube per gunner")
	assert_eq(view.tube_mm.instance_count, 3, "tube pool holds the gunners")
	var tube_buffer: PackedFloat32Array = view.tube_mm.buffer
	assert_true(absf(CrowdView.GUNNER_TUBE_HEIGHT - 0.95) < 0.0001, "tube at shoulder height ~0.95 m")
	assert_true(absf(tube_buffer[7] - CrowdView.GUNNER_TUBE_HEIGHT) < 0.0001, "tube sits at shoulder height")
	# Review bug 7: the mesh size AND a Basis.from_scale double-scaled tubes to
	# sub-pixel; the instance basis must now be a pure rotation (unit columns).
	for axis: int in 3:
		var column: Vector3 = Vector3(tube_buffer[axis], tube_buffer[axis + 4], tube_buffer[axis + 8])
		assert_true(absf(column.length() - 1.0) < 0.0001, "tube basis is unscaled (axis %d)" % axis)
	# The squad (squad_x 5000) is in front: the tube leans toward the player (+z view).
	assert_true(tube_buffer[11] > -float(BattleRules.GUNNER_STAND_Z) / 1000.0 + 0.2,
			"tube points at the player")
	assert_eq(view.health_mm.visible_instance_count, 3, "gunner health bars like other big kinds")
	view.free()


## One aiming shell draws exactly one hazard lane at its x (plus impact marker,
## warning bar and muzzle charge); after its burst the lane is gone and a ring shows.
func test_shell_lane_aims_and_bursts() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(101, {"allies": 30})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var owner: int = world.state.new_id()
	world.state.shells.add(900, 4000, BattleRules.GUNNER_STAND_Z, BattleRules.SHELL_FUSE, owner)
	view.refresh([])
	assert_eq(view.lane_mm.visible_instance_count, 1, "one lane per aiming shell")
	assert_eq(view.marker_mm.visible_instance_count, 1, "one impact marker")
	assert_eq(view.warn_mm.visible_instance_count, 1, "one warning bar")
	assert_eq(view.charge_mm.visible_instance_count, 1, "aiming shell charges at the muzzle")
	assert_eq(view.orb_mm.visible_instance_count, 0, "aiming shell has no orb")
	var lane: PackedFloat32Array = view.lane_mm.buffer
	assert_true(absf(lane[3] - float(4000 - BattleRules.START_X) / 1000.0) < 0.0001, "lane at shell x")
	assert_true(absf(lane[11] + float(BattleRules.GUNNER_STAND_Z) / 2000.0) < 0.0001,
			"lane spans gunner z to the front line")
	assert_true(absf(lane[0] - CrowdView.LANE_WIDTH) < 0.0001, "lane is BLAST_R*2 wide")
	var warn: PackedFloat32Array = view.warn_mm.buffer
	assert_true(absf(warn[11] - CrowdView.WARN_BAR_Z) < 0.0001, "warning bar sits at z +3000")
	# Burst: the shell leaves the list; its lane disappears and a ring appears.
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(world.state.shells.size())
	world.state.shells.compact(keep)
	view.refresh([{"type": "shell_burst", "id": 900, "x": 4000, "hits": 4}])
	assert_eq(view.lane_mm.visible_instance_count, 0, "lane gone after burst")
	assert_eq(view.marker_mm.visible_instance_count, 0, "marker gone after burst")
	assert_eq(view.warn_mm.visible_instance_count, 0, "warning bar gone after burst")
	assert_eq(view.ring_mm.visible_instance_count, 1, "burst ring appears")
	assert_eq(view.flash_mm.visible_instance_count, 1, "burst flash appears")
	for i: int in 25:
		view.refresh([])
	assert_eq(view.ring_mm.visible_instance_count, 0, "ring fades out")
	# A flying shell (fuse 0) shows an orb and trail instead of a charge.
	world.state.shells.add(901, 5000, 9000, 0, owner)
	view.refresh([])
	assert_eq(view.orb_mm.visible_instance_count, 1, "flying shell orb")
	assert_eq(view.trail_mm.visible_instance_count, 1, "flying shell trail")
	assert_eq(view.charge_mm.visible_instance_count, 0, "flying shell has no charge")
	assert_eq(view.lane_mm.visible_instance_count, 1, "flying shell keeps its lane")
	var orb: PackedFloat32Array = view.orb_mm.buffer
	assert_true(orb[7] > 2.5, "orb rides its height arc")
	assert_true(absf(orb[3] - float(5000 - BattleRules.START_X) / 1000.0) < 0.0001, "orb at shell x")
	view.free()


## Eight shells fill the fixed pools; the pools never grow beyond MAX_SHELLS.
func test_shell_pools_capped_at_max_shells() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(103, {"allies": 10})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	for i: int in BattleRules.MAX_SHELLS:
		world.state.shells.add(1000 + i, 1500 + i * 800, BattleRules.GUNNER_STAND_Z,
				(BattleRules.SHELL_FUSE - i) if i < 5 else 0, 500 + i)
	view.refresh([])
	assert_eq(view.lane_mm.instance_count, BattleRules.MAX_SHELLS, "lane pool is fixed at 8")
	assert_eq(view.lane_mm.visible_instance_count, BattleRules.MAX_SHELLS, "eight lanes")
	assert_eq(view.lane_mm.buffer.size(), BattleRules.MAX_SHELLS * CrowdView.QUAD_FLOATS,
			"16 floats per lane")
	assert_eq(view.orb_mm.visible_instance_count, 3, "three flying orbs")
	assert_eq(view.charge_mm.visible_instance_count, 5, "five charging shells")
	assert_eq(view.marker_mm.instance_count, BattleRules.MAX_SHELLS, "marker pool is fixed at 8")
	assert_eq(view.warn_mm.instance_count, BattleRules.MAX_SHELLS, "warn pool is fixed at 8")
	assert_eq(view.trail_mm.instance_count, BattleRules.MAX_SHELLS, "trail pool is fixed at 8")
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(world.state.shells.size())
	world.state.shells.compact(keep)
	view.refresh([])
	assert_eq(view.lane_mm.instance_count, BattleRules.MAX_SHELLS, "pools never grow or shrink")
	assert_eq(view.lane_mm.visible_instance_count, 0, "lanes clear with the shells")
	view.free()


## FRENZY: frenzy_glow eases in while state.frenzy_ticks > 0 and back to exactly
## 0 afterwards; the ally shader uniform mirrors it.
func test_frenzy_glow_eases_in_and_out() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(107, {"allies": 10})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	assert_eq(view.frenzy_glow, 0.0, "no glow outside FRENZY")
	world.state.frenzy_ticks = BattleRules.FRENZY_TICKS
	view.refresh([])
	assert_true(view.frenzy_glow > 0.0, "glow eases in")
	for i: int in 20:
		view.refresh([])
	assert_true(view.frenzy_glow > 0.99, "glow saturates during FRENZY")
	var material: ShaderMaterial = view.ally_instance.material_override as ShaderMaterial
	assert_true(absf(float(material.get_shader_parameter("frenzy_glow")) - view.frenzy_glow) < 0.0001,
			"shader uniform mirrors frenzy_glow")
	world.state.frenzy_ticks = 0
	for i: int in 20:
		view.refresh([])
	assert_eq(view.frenzy_glow, 0.0, "glow returns to exactly 0 after FRENZY")
	assert_eq(float(material.get_shader_parameter("frenzy_glow")), 0.0, "shader uniform cleared")
	view.free()

## Review bugs 10/11: the lane pulse used the static aim z (proximity stuck at
## 0) and the lane far end seeded from the first rendered z. Proximity must
## track the shell's current z; the far end seeds from shell_aim or
## GUNNER_STAND_Z, never mid-track.
func test_lane_seeding_and_proximity() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(109, {"allies": 10})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	# Frame-skip case: shell first seen mid-flight with no shell_aim event.
	world.state.shells.add(910, 4000, 9000, 0, 700)
	view.refresh([])
	var lane: PackedFloat32Array = view.lane_mm.buffer
	assert_true(absf(lane[11] + float(BattleRules.GUNNER_STAND_Z) / 2000.0) < 0.0001,
			"lane seeds at GUNNER_STAND_Z without a shell_aim event")
	# shell_aim seeds the far end at the event z and the charge glow at from_x.
	world.state.shells.add(911, 5000, 20000, BattleRules.SHELL_FUSE, 701)
	view.refresh([{"type": "shell_aim", "id": 911, "x": 5000, "z": 20000, "owner": 701, "from_x": 3000}])
	lane = view.lane_mm.buffer
	var second: int = CrowdView.QUAD_FLOATS
	assert_true(absf(lane[second + 11] + 10.0) < 0.0001, "lane far end seeded from shell_aim z")
	var charge: PackedFloat32Array = view.charge_mm.buffer
	assert_true(absf(charge[3] - float(3000 - BattleRules.START_X) / 1000.0) < 0.0001,
			"charge glow sits at the gunner's from_x, not the lane x")
	# Proximity rises as the shell's current z closes on the army.
	assert_true(absf(CrowdView.lane_proximity(22000, 22000)) < 0.0001, "no proximity at the gunner line")
	assert_true(absf(CrowdView.lane_proximity(0, 22000) - 1.0) < 0.0001, "full proximity at the army")
	assert_true(CrowdView.lane_proximity(9000, 22000) > CrowdView.lane_proximity(15000, 22000),
			"lane pulses faster as the shell lands")
	view.free()


## shell_cancel: a shell whose gunner died while aiming keeps its lane for a
## short fade-out instead of vanishing on the very next frame.
func test_shell_cancel_fades_lane() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(113, {"allies": 10})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	world.state.shells.add(920, 4000, BattleRules.GUNNER_STAND_Z, BattleRules.SHELL_FUSE, 702)
	view.refresh([])
	assert_eq(view.lane_mm.visible_instance_count, 1, "lane visible while aiming")
	# The gunner dies: the sim removes the shell and emits shell_cancel.
	var keep: PackedByteArray = PackedByteArray()
	keep.resize(world.state.shells.size())
	world.state.shells.compact(keep)
	view.refresh([{"type": "shell_cancel", "id": 920}])
	assert_eq(view.lane_mm.visible_instance_count, 1, "cancelled lane fades instead of vanishing")
	var alpha: float = view.lane_mm.buffer[15]
	assert_true(alpha > 0.75, "fade starts near full")
	for i: int in 6:
		view.refresh([])
	assert_true(view.lane_mm.buffer[15] < alpha, "fade decays while the lane is alive")
	for i: int in int(CrowdView.CANCEL_FADE_TIME * 60.0) + 2:
		view.refresh([])
	assert_eq(view.lane_mm.visible_instance_count, 0, "faded lane leaves the pool")
	assert_true(view._cancelling_lanes.is_empty(), "cancel state is cleaned up")
	view.free()


## Review items 5/7: the burst flash is a torso-height billboard (not a flat
## ground quad buried under the crowd) and the warning bar vertex colour is
## white -- its red-orange chevrons come from the texture.
func test_burst_flash_billboard_and_white_warn_bar() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(127, {"allies": 30})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	world.state.shells.add(930, 4000, BattleRules.GUNNER_STAND_Z, BattleRules.SHELL_FUSE, 703)
	view.refresh([{"type": "shell_burst", "id": 930, "x": 4000, "hits": 3}])
	var flash: PackedFloat32Array = view.flash_mm.buffer
	assert_true(flash[7] >= 0.7 and flash[7] <= 1.2, "flash rises to torso height")
	# Vertical billboard facing the camera: the X axis stays horizontal and the
	# normal has no tilt.
	assert_true(absf(flash[4]) < 0.0001 and absf(flash[8]) < 0.0001, "flash x axis is horizontal")
	assert_true(absf(flash[2]) < 0.0001 and absf(flash[6]) < 0.0001, "flash normal faces the camera")
	var warn: PackedFloat32Array = view.warn_mm.buffer
	assert_true(absf(warn[12] - 1.0) < 0.0001 and absf(warn[13] - 1.0) < 0.0001
			and absf(warn[14] - 1.0) < 0.0001, "warning bar vertex colour is white")
	view.free()


## Review section 2.2: a flying shell carries a ground reticle that shrinks and
## darkens as it lands, so impact timing reads without a shadow-less orb.
func test_flying_shell_reticle_shrinks_and_darkens() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(131, {"allies": 10})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	world.state.shells.add(940, 4000, 15000, 0, 704)
	view.refresh([])
	assert_eq(view.reticle_mm.visible_instance_count, 1, "one reticle per flying shell")
	var far: PackedFloat32Array = view.reticle_mm.buffer
	world.state.shells.z[0] = 4000
	view.refresh([])
	var near: PackedFloat32Array = view.reticle_mm.buffer
	assert_true(near[0] < far[0], "reticle shrinks as the shell lands")
	assert_true(near[15] > far[15], "reticle darkens as the shell lands")
	view.free()


## Review item 8: the FRENZY ally tint is bright gold-yellow (#ffbe0b-ish), not
## the orange-red that blended with the red enemies in melee.
func test_frenzy_tint_is_gold_not_orange_red() -> void:
	var shader: Shader = load("res://view3d/stick.gdshader") as Shader
	var text: String = FileAccess.get_file_as_string(shader.resource_path)
	assert_true(text.contains("vec3(1.0, 0.745, 0.043)"), "FRENZY tint is #ffbe0b gold-yellow")
	assert_true(not text.contains("vec3(1.0, 0.42, 0.02)"), "old orange-red FRENZY tint is gone")


func test_shield_bomber_equipment_and_shield_spark() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(181, {"allies": 5})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	var shield_group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 4000, 10000, 120, 0, BattleRules.SHIELD)
	var shield_id: int = world.state.new_id()
	shield_group.soldiers.add(shield_id, 4000, 10000, BattleRules.KIND_HP[BattleRules.SHIELD], BattleRules.SHIELD)
	world.state.groups.append(shield_group)
	var bomber_group: EnemyGroup = EnemyGroup.new(world.state.new_id(), 6000, 12000, 160, 0, BattleRules.BOMBER)
	var bomber_id: int = world.state.new_id()
	bomber_group.soldiers.add(bomber_id, 6000, 12000, BattleRules.KIND_HP[BattleRules.BOMBER], BattleRules.BOMBER)
	world.state.groups.append(bomber_group)
	view.refresh([])
	assert_eq(view.shield_mm.visible_instance_count, 1, "one tower shield per shield soldier")
	assert_eq(view.bomb_mm.visible_instance_count, 1, "one round backpack bomb per bomber")
	assert_eq(view.fuse_mm.visible_instance_count, 1, "one blinking fuse per bomber")
	var shield_buffer: PackedFloat32Array = view.shield_mm.buffer
	assert_true(shield_buffer[7] > 0.5, "tower shield is held at torso height")
	assert_true(shield_buffer[11] < -9.0, "tower shield is in front of the enemy")
	var enemy_buffer: PackedFloat32Array = view.enemy_mm.buffer
	var bomber_offset: int = CrowdView.SOLDIER_FLOATS
	assert_true(absf(enemy_buffer[bomber_offset + 12] - CrowdView.BOMBER_COLOR.r) < 0.0001,
			"bomber body is orange")
	assert_true(absf(enemy_buffer[bomber_offset + 6]) + absf(enemy_buffer[bomber_offset + 9]) > 0.05,
			"bomber has a running lean")
	var bomb_buffer: PackedFloat32Array = view.bomb_mm.buffer
	assert_true(absf(bomb_buffer[12] - CrowdView.BOMBER_DARK_COLOR.r) < 0.0001,
			"round bomb is dark against the orange uniform")
	var far_delta: float = absf(CrowdView.bomber_fuse_phase(bomber_id, 60000, 1)
			- CrowdView.bomber_fuse_phase(bomber_id, 60000, 0))
	var near_delta: float = absf(CrowdView.bomber_fuse_phase(bomber_id, 1000, 1)
			- CrowdView.bomber_fuse_phase(bomber_id, 1000, 0))
	assert_true(near_delta > far_delta, "fuse blinks faster as the bomber gets closer")
	view.refresh([{"type": "hit", "target": shield_id}])
	assert_true(view.spark_effects.size() > 0 and bool(view.spark_effects[0]["shield"]),
			"bullet hit on a shield makes a cyan metallic spark")
	view.free()


func test_laser_rocket_bullets_and_smoke_trail() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(182, {"allies": 5})
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	world.state.weapon = BattleRules.RIFLE
	var owner: int = world.state.allies.id[0]
	var laser_a: int = world.state.new_id()
	var laser_b: int = world.state.new_id()
	var rocket: int = world.state.new_id()
	world.state.bullets.add(laser_a, 4000, 1000, owner, 12, 3, 0, 100)
	world.state.bullets.add(laser_b, 4500, 1500, owner, 12, 2, 0, 100)
	world.state.bullets.add(rocket, 5000, 2000, owner, 35, 0, 20, 100)
	view.refresh([])
	assert_eq(view.bullet_mm.visible_instance_count, 3, "all three projectiles render")
	assert_eq(view.rocket_trail_mm.visible_instance_count, 1, "only the rocket emits a smoke trail")
	var buffer: PackedFloat32Array = view.bullet_mm.buffer
	for i: int in 2:
		var offset: int = i * CrowdView.QUAD_FLOATS
		var expected: Color = CrowdView.BULLET_LASER_COLOR if (i == 0 and laser_a % 2 == 0) \
				or (i == 1 and laser_b % 2 == 0) else CrowdView.BULLET_LASER_MAGENTA_COLOR
		assert_true(absf(buffer[offset + 12] - expected.r) < 0.0001,
				"laser uses cyan/magenta glow")
		var z_length: float = Vector3(buffer[offset + 1], buffer[offset + 5], buffer[offset + 9]).length()
		assert_true(z_length > 2.0, "laser is a thin beam stretched along z")
	var rocket_offset: int = 2 * CrowdView.QUAD_FLOATS
	assert_true(absf(buffer[rocket_offset + 12] - CrowdView.BULLET_ROCKET_COLOR.r) < 0.0001,
			"rocket is a chunky red-orange projectile")
	var trail: PackedFloat32Array = view.rocket_trail_mm.buffer
	assert_true(absf(trail[11] - (-2.0 + 0.38)) < 0.0001, "smoke follows behind the rocket")
	view.free()


func test_bomb_blasts_dust_knockback_and_screen_shake() -> void:
	var world: BattleWorld = BattleWorld.new()
	world.reset(183, {"allies": 5})
	var root: Node3D = Node3D.new()
	var probe: ShakeProbe = ShakeProbe.new()
	root.add_child(probe)
	var view: CrowdView = CrowdView.new()
	root.add_child(view)
	view.bind(world)
	view.refresh([])
	var ally_id: int = world.state.allies.id[0]
	var bomber: EnemyGroup = EnemyGroup.new(world.state.new_id(), 5000, BattleRules.CONTACT_Z, 160, 0, BattleRules.BOMBER)
	bomber.soldiers.add(world.state.new_id(), 5000, BattleRules.CONTACT_Z,
			BattleRules.KIND_HP[BattleRules.BOMBER], BattleRules.BOMBER)
	world.state.groups.append(bomber)
	view.refresh([])
	view.dust_effects.clear()
	var events: Array[Dictionary] = [
		{"type": "bomb", "group": bomber.id, "x": 5000, "hits": 2},
		{"type": "bomb_chain", "x": 4500, "z": 12000, "hits": 1},
		{"type": "splash", "x": 5500, "z": 13000, "hits": 1},
		{"type": "kill", "id": ally_id, "team": BattleRules.ALLY},
	]
	view.refresh(events)
	assert_true(probe.amount > 0.0, "bomb requests the existing camera shake")
	assert_eq(view.burst_effects.size(), 3, "bomb, chain and splash each make a blast ring")
	assert_eq(String(view.burst_effects[0]["kind"]), "bomb", "contact blast is the big orange ring")
	assert_eq(float(view.burst_effects[0]["size"]), 1.8, "contact blast is large")
	assert_eq(float(view.burst_effects[1]["size"]), 0.85, "chain blast is smaller")
	assert_eq(float(view.burst_effects[2]["size"]), 0.65, "rocket splash is a small ring")
	assert_true(view.dust_effects.size() >= 17, "blasts emit pooled dust")
	assert_eq(view.death_effects.size(), 1, "the hit ally has a death effect")
	assert_true(bool(view.death_effects[0]["clash"]) and float(view.death_effects[0]["vz"]) > 0.0,
			"bomb knockback throws the ally away from the blast")
	var rings: PackedFloat32Array = view.ring_mm.buffer
	assert_true(absf(rings[11] + 0.6) < 0.0001, "contact ring is at the bomber's contact z")
	assert_true(rings[13] > rings[14] * 2.0, "contact ring is orange")
	assert_true(absf(rings[CrowdView.QUAD_FLOATS + 11] + 12.0) < 0.0001,
			"chain ring uses the event x/z position")
	root.free()


func _clash_fixture(seed: int, engaged: bool = true) -> BattleWorld:
	var world: BattleWorld = BattleWorld.new()
	world.reset(seed, {"allies": 24, "blitz": true, "waves": []})
	var group: EnemyGroup = EnemyGroup.new(world.state.new_id(), world.state.squad_x,
			BattleRules.CONTACT_Z, 0, 0, BattleRules.GRUNT)
	group.engaged = engaged
	group.mixed = true
	for i: int in 24:
		var kind: int = BattleRules.GRUNT
		if i == 7:
			kind = BattleRules.BRUTE
		elif i == 11:
			kind = BattleRules.GUNNER
		var offset: Vector2i = Formation.slot_offset(i, 24)
		group.soldiers.add(world.state.new_id(), group.x + offset.x,
				group.z + offset.y, BattleRules.KIND_HP[kind], kind)
	world.state.groups.append(group)
	return world


func test_clash_front_press_and_back_jostle() -> void:
	var world: BattleWorld = _clash_fixture(151, false)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	var ally_base: float = view.ally_mm.buffer[11]
	var enemy_base: float = view.enemy_mm.buffer[11]
	world.state.groups[0].engaged = true
	world.state.tick += 1
	view.refresh([])
	assert_true(view._clash_active, "engaged blitz group activates clash view")
	assert_true(view.ally_mm.buffer[11] < ally_base - 0.01, "ally front presses toward contact")
	assert_true(view.enemy_mm.buffer[11] > enemy_base + 0.01, "enemy front presses toward allies")
	var first: Vector2 = view._clash_offset(world.state.allies.id[20], 2, false, 0)
	world.state.tick += 1
	var second: Vector2 = view._clash_offset(world.state.allies.id[20], 2, false, 0)
	assert_true(first.distance_to(second) > 0.0001, "back rows shuffle with simulation tick")
	assert_eq(view._clash_offset(world.state.allies.id[20], 2, false, 0), second,
			"clash shuffle is deterministic for id and tick")
	view.refresh([])
	var repeat_buffer: PackedFloat32Array = view.ally_mm.buffer.duplicate()
	view._time += 5.0
	view.refresh([])
	assert_eq(view.ally_mm.buffer, repeat_buffer,
			"clash soldier motion does not depend on render delta")
	view.free()


func test_clash_contact_fx_follow_recent_kill_rate() -> void:
	var quiet_world: BattleWorld = _clash_fixture(153)
	var loud_world: BattleWorld = _clash_fixture(153)
	var quiet: CrowdView = CrowdView.new()
	var loud: CrowdView = CrowdView.new()
	quiet.bind(quiet_world)
	loud.bind(loud_world)
	quiet.refresh([])
	loud.refresh([])
	quiet_world.state.tick = 2
	loud_world.state.tick = 2
	quiet.refresh([])
	var events: Array[Dictionary] = []
	for id: int in loud_world.state.allies.id:
		events.append({"type": "kill", "id": id, "team": BattleRules.ALLY, "tick": 2})
	loud.refresh(events)
	assert_eq(loud._recent_clash_kills(), 24, "kill history covers the half-second window")
	assert_true(loud.spark_effects.size() > quiet.spark_effects.size(),
			"higher recent kill rate produces more contact sparks")
	assert_true(loud.dust_effects.size() > quiet.dust_effects.size(),
			"higher recent kill rate produces more contact dust")
	quiet.free()
	loud.free()


func test_clash_death_knockback_and_big_kind_ring() -> void:
	var world: BattleWorld = _clash_fixture(155)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	var group: EnemyGroup = world.state.groups[0]
	var ally_id: int = world.state.allies.id[0]
	var enemy_id: int = group.soldiers.id[0]
	var brute_id: int = group.soldiers.id[7]
	var gunner_id: int = group.soldiers.id[11]
	view.refresh([
		{"type": "kill", "id": ally_id, "team": BattleRules.ALLY},
		{"type": "kill", "id": enemy_id, "team": BattleRules.ENEMY},
		{"type": "kill", "id": brute_id, "team": BattleRules.ENEMY},
		{"type": "kill", "id": gunner_id, "team": BattleRules.ENEMY},
	])
	assert_eq(view.death_effects.size(), 4, "clash kills still spawn deaths without hit events")
	var ally_death: Dictionary = view.death_effects[0]
	var enemy_death: Dictionary = view.death_effects[1]
	var brute_death: Dictionary = view.death_effects[2]
	assert_true(bool(ally_death["clash"]) and float(ally_death["vz"]) > 0.0,
			"ally sim -Z knock-back maps to view +Z")
	assert_true(bool(enemy_death["clash"]) and float(enemy_death["vz"]) < 0.0,
			"enemy sim +Z knock-back maps to view -Z")
	assert_true(bool(brute_death["clash"]) and float(brute_death["peak_h"]) < 0.5,
			"brute clash death uses a low slam arc")
	assert_true(float(view.death_effects[3]["peak_h"]) > 0.5,
			"gunner keeps a normal knockback arc rather than a big-kind slam")
	assert_eq(view.clash_ring_effects.size(), 1, "only the big clash death emits a dust ring")
	assert_eq(view.death_mm.buffer[17], 1.0, "death shader receives clash pose flag")
	view.free()


func test_breakthrough_surge_and_old_contact_ring() -> void:
	var world: BattleWorld = _clash_fixture(157)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	var old_contact: int = view._clash_contact_z
	world.state.groups[0].engaged = false
	world.state.tick += 1
	view.refresh([])
	assert_true(not view._clash_active, "clash ended")
	assert_true(view._surge_amount > 0.0, "winning breakthrough starts a forward surge")
	assert_eq(view.clash_ring_effects.size(), 1, "breakthrough leaves a ring at old contact")
	assert_true(absf(float(view.clash_ring_effects[0]["position"].z) + float(old_contact) / 1000.0) < 0.0001,
			"breakthrough ring uses the old contact line")
	var material: ShaderMaterial = view.ally_instance.material_override as ShaderMaterial
	assert_true(absf(float(material.get_shader_parameter("surge")) - view._surge_amount) < 0.0001,
			"surge shader uniform follows view envelope")
	world.state.tick += CrowdView.CLASH_SURGE_TICKS
	view.refresh([])
	assert_eq(view._surge_amount, 0.0, "surge ends after 0.4 seconds of sim ticks")
	view.free()


func test_mixed_group_uses_soldier_kind_for_gunner_tube() -> void:
	var world: BattleWorld = _clash_fixture(159, false)
	var view: CrowdView = CrowdView.new()
	view.bind(world)
	view.refresh([])
	assert_eq(view.tube_mm.visible_instance_count, 1,
			"mixed group draws a tube only for its gunner soldier")
	assert_eq(view.health_mm.visible_instance_count, 2,
			"mixed group health bars use brute and gunner soldier kinds")
	var buffer: PackedFloat32Array = view.enemy_mm.buffer
	var gunner_offset: int = 11 * CrowdView.SOLDIER_FLOATS
	var gunner_scale: float = CrowdView.FIGURE_SCALE * float(BattleRules.KIND_SIZE[BattleRules.GUNNER])
	var gunner_x: Vector3 = Vector3(buffer[gunner_offset], buffer[gunner_offset + 4], buffer[gunner_offset + 8])
	assert_true(absf(gunner_x.length() - gunner_scale) < 0.0001,
			"mixed group gunner keeps its own KIND_SIZE")
	view.free()
