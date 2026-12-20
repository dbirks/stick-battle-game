extends GdTest
## BattleAudio: clips synthesize fast as bounded 16-bit mono PCM, refresh()
## routes events to the right clips with cooldowns and rate limits, and it
## never mutates the simulation state.

const CLIPS := ["rifle", "rapid", "spread", "heavy", "hit", "gate_add", "gate_mul",
	"gate_bad", "pickup", "engage", "boss_horn", "wave_clear", "defeat"]

func _audio_with_world(world: BattleWorld = null) -> BattleAudio:
	var audio := BattleAudio.new()
	audio.bind(world if world != null else BattleWorld.new())
	return audio

func test_all_clips_exist_and_are_valid_pcm() -> void:
	var start_us: int = Time.get_ticks_usec()
	var audio := _audio_with_world()
	var synth_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	assert_true(synth_ms < 200.0, "synthesis stays fast: %.1f ms" % synth_ms)
	assert_eq(audio.available_sounds().size(), 13, "13 clips synthesized")
	for name: String in CLIPS:
		var stream: AudioStreamWAV = audio.stream_for(name)
		assert_true(stream != null, "%s exists" % name)
		if stream == null:
			continue
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, "%s is 16-bit" % name)
		assert_eq(stream.mix_rate, 22050, "%s runs at 22050 Hz" % name)
		assert_eq(stream.stereo, false, "%s is mono" % name)
		var data: PackedByteArray = stream.data
		assert_true(data.size() > 0, "%s has PCM data" % name)
		assert_eq(data.size() % 2, 0, "%s data is whole 16-bit samples" % name)
		var peak: float = 0.0
		for i: int in range(0, data.size(), 2):
			var v: int = int(data[i]) | (int(data[i + 1]) << 8)
			if v > 32767:
				v -= 65536
			peak = maxf(peak, absf(float(v)) / 32767.0)
		assert_true(peak > 0.05, "%s is not silent (peak %.3f)" % [name, peak])
		assert_true(peak <= 1.0, "%s does not clip (peak %.3f)" % [name, peak])
	audio.free()

func test_shot_plays_current_weapon_sound_once_per_refresh() -> void:
	var names: Array[String] = ["rifle", "rapid", "spread", "heavy"]
	for weapon: int in 4:
		var world := BattleWorld.new()
		world.state.weapon = weapon
		var audio := _audio_with_world(world)
		var events: Array[Dictionary] = []
		for i: int in 20:
			events.append({"type": "shot", "tick": 1, "id": i, "owner": 0})
		audio.refresh(events)
		assert_eq(int(audio.play_counts.get(names[weapon], 0)), 1,
				"20 shots play one %s" % names[weapon])
		assert_eq(audio.last_sound, names[weapon], "%s is the last sound" % names[weapon])
		var total: int = 0
		for key: Variant in audio.play_counts.keys():
			total += int(audio.play_counts[key])
		assert_eq(total, 1, "no other sound plays for shots")
		audio.free()

func test_shot_cooldown_blocks_a_second_refresh() -> void:
	var world := BattleWorld.new()
	var audio := _audio_with_world(world)
	var events: Array[Dictionary] = [{"type": "shot", "tick": 1, "id": 1, "owner": 0}]
	audio.refresh(events)
	audio.refresh(events)
	assert_eq(int(audio.play_counts.get("rifle", 0)), 1, "cooldown blocks the second shot sound")
	audio.free()

func test_hit_and_melee_hit_play_one_hit_sound() -> void:
	var audio := _audio_with_world()
	audio.refresh([
		{"type": "hit", "tick": 1, "bullet": 1, "target": 2},
		{"type": "melee_hit", "tick": 1, "attacker": 3, "target": 4},
	])
	assert_eq(int(audio.play_counts.get("hit", 0)), 1, "one hit sound per refresh")
	var total: int = 0
	for key: Variant in audio.play_counts.keys():
		total += int(audio.play_counts[key])
	assert_eq(total, 1, "nothing else plays for hits")
	audio.free()

func test_gate_routing_and_priority() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "gate", "tick": 1, "team": BattleRules.ALLY, "op": "mul",
			"strip": 1, "panel": 0, "n": 2}])
	assert_eq(int(audio.play_counts.get("gate_mul", 0)), 1, "ally mul chimes")
	var before: Dictionary = audio.play_counts.duplicate()
	audio.refresh([{"type": "gate", "tick": 2, "team": BattleRules.ENEMY, "op": "mul",
			"strip": 1, "panel": 0, "n": 2}])
	assert_eq(audio.play_counts, before, "enemy gates stay silent")
	audio.refresh([{"type": "gate", "tick": 3, "team": BattleRules.ALLY, "op": "add",
			"strip": 2, "panel": 0, "n": 3}])
	assert_eq(int(audio.play_counts.get("gate_add", 0)), 1, "ally add chimes")
	audio.refresh([{"type": "gate", "tick": 4, "team": BattleRules.ALLY, "op": "sub",
			"strip": 3, "panel": 0, "n": 2}])
	assert_eq(int(audio.play_counts.get("gate_bad", 0)), 1, "ally sub thuds")
	var c := _audio_with_world()
	c.refresh([{"type": "gate", "tick": 5, "team": BattleRules.ALLY, "op": "div",
			"strip": 4, "panel": 0, "n": 2}])
	assert_eq(int(c.play_counts.get("gate_bad", 0)), 1, "div maps to the bad sound")
	assert_eq(int(c.play_counts.get("gate_add", 0)) + int(c.play_counts.get("gate_mul", 0)), 0,
			"div does not map to a good sound")
	# One tick with mul and bad gates: only the mul chime, and the cooldown holds.
	var b := _audio_with_world()
	b.refresh([
		{"type": "gate", "tick": 6, "team": BattleRules.ALLY, "op": "sub", "strip": 5, "panel": 0, "n": 2},
		{"type": "gate", "tick": 6, "team": BattleRules.ALLY, "op": "mul", "strip": 5, "panel": 1, "n": 2},
	])
	assert_eq(int(b.play_counts.get("gate_mul", 0)), 1, "mul wins over bad in one tick")
	assert_eq(int(b.play_counts.get("gate_bad", 0)), 0, "bad is suppressed by priority")
	audio.free()
	b.free()
	c.free()

func test_pickup_routing() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "pickup", "tick": 1, "id": 3, "weapon": 1, "taken": false}])
	assert_eq(int(audio.play_counts.get("pickup", 0)), 0, "untaken pickups stay silent")
	audio.refresh([{"type": "pickup", "tick": 2, "id": 3, "weapon": 1, "taken": true}])
	assert_eq(int(audio.play_counts.get("pickup", 0)), 1, "taken pickups shimmer")
	audio.free()

func test_boss_spawn_horns_and_other_spawns_stay_quiet() -> void:
	var world := BattleWorld.new()
	var audio := _audio_with_world(world)
	var boss := EnemyGroup.new(7, 5000, BattleRules.SPAWN_Z,
			BattleRules.KIND_SPEED[BattleRules.BOSS], 0, BattleRules.BOSS)
	world.state.groups.append(boss)
	var grunt := EnemyGroup.new(8, 5000, BattleRules.SPAWN_Z, 110, 0, BattleRules.GRUNT)
	world.state.groups.append(grunt)
	audio.refresh([{"type": "group_spawn", "tick": 1, "id": 8, "count": 3, "x": 5000}])
	assert_eq(int(audio.play_counts.get("boss_horn", 0)), 0, "grunts do not horn")
	audio.refresh([{"type": "group_spawn", "tick": 2, "id": 7, "count": 1, "x": 5000}])
	assert_eq(int(audio.play_counts.get("boss_horn", 0)), 1, "bosses horn")
	audio.refresh([{"type": "group_spawn", "tick": 3, "id": 999, "count": 1, "x": 5000}])
	assert_eq(int(audio.play_counts.get("boss_horn", 0)), 1, "missing groups are safe")
	audio.free()

func test_engage_wave_clear_and_defeat_routing() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "engage", "tick": 1, "group": 1}])
	assert_eq(int(audio.play_counts.get("engage", 0)), 1, "engage thuds")
	audio.refresh([{"type": "wave_cleared", "tick": 2, "wave": 0}])
	assert_eq(int(audio.play_counts.get("wave_clear", 0)), 1, "wave clear fanfare")
	audio.refresh([{"type": "defeat", "tick": 3}])
	assert_eq(int(audio.play_counts.get("defeat", 0)), 1, "defeat sting")
	assert_eq(audio.last_sound, "defeat", "last sound is the defeat sting")
	audio.free()

func test_refresh_never_mutates_state() -> void:
	var world := BattleWorld.new()
	world.reset(7)
	for i: int in 30:
		world.step()
	var audio := _audio_with_world(world)
	var hash_before: String = world.state_hash()
	audio.refresh([
		{"type": "shot", "tick": 31, "id": 1, "owner": 0},
		{"type": "hit", "tick": 31, "bullet": 2, "target": 3},
		{"type": "melee_hit", "tick": 31, "attacker": 1, "target": 9},
		{"type": "gate", "tick": 31, "team": BattleRules.ALLY, "op": "mul", "strip": 1, "panel": 0, "n": 2},
		{"type": "gate", "tick": 31, "team": BattleRules.ENEMY, "op": "sub", "strip": 1, "panel": 1, "n": 3},
		{"type": "pickup", "tick": 31, "id": 4, "weapon": 2, "taken": true},
		{"type": "engage", "tick": 31, "group": 2},
		{"type": "group_spawn", "tick": 31, "id": 2, "count": 5, "x": 5000},
		{"type": "wave_cleared", "tick": 31, "wave": 0},
		{"type": "defeat", "tick": 31},
	])
	assert_eq(world.state_hash(), hash_before, "refresh is read-only on the world")
	assert_true(int(audio.play_counts.get("defeat", 0)) >= 1, "events still routed")
	audio.free()

func test_on_restart_resets_stats() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "defeat", "tick": 1}])
	assert_eq(int(audio.play_counts.get("defeat", 0)), 1, "defeat played before restart")
	audio.on_restart()
	assert_true(audio.play_counts.is_empty(), "play counts cleared")
	assert_eq(audio.last_sound, "", "last sound cleared")
	audio.free()