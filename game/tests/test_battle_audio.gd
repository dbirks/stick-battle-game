extends GdTest
## BattleAudio: clips synthesize fast as bounded 16-bit mono PCM, refresh()
## routes events to the right clips with cooldowns and rate limits, and it
## never mutates the simulation state.

const CLIPS := ["rifle", "rapid", "spread", "heavy", "hit", "gate_add", "gate_mul",
	"gate_bad", "pickup", "engage", "boss_horn", "wave_clear", "defeat",
	"shell_aim", "shell_whistle", "shell_boom", "streak_up", "frenzy_horn",
	"frenzy_down", "sabotage", "golden", "shatter", "clash_start", "clash_pulse",
	"merge_whoosh", "fork_horn", "route_chime", "bounty_coins", "laser", "rocket", "clink", "boom", "pop"]
## ADR-0021 blitz clips: additionally bounded to <= 0.6 s each.
const NEW_CLIPS := ["shell_aim", "shell_whistle", "shell_boom", "streak_up",
	"frenzy_horn", "frenzy_down", "sabotage", "golden", "shatter", "clash_start",
	"clash_pulse", "merge_whoosh", "fork_horn", "route_chime", "bounty_coins",
	"laser", "rocket", "clink", "boom", "pop"]
const MUSIC_CLIPS := ["music_drums", "music_drive", "music_brass"]

## Decodes the peak absolute amplitude of a 16-bit mono stream, in [0, 1].
static func _peak_of(stream: AudioStreamWAV) -> float:
	var data: PackedByteArray = stream.data
	var peak: float = 0.0
	for i: int in range(0, data.size(), 2):
		var v: int = int(data[i]) | (int(data[i + 1]) << 8)
		if v > 32767:
			v -= 65536
		peak = maxf(peak, absf(float(v)) / 32767.0)
	return peak

func _audio_with_world(world: BattleWorld = null) -> BattleAudio:
	var audio := BattleAudio.new()
	audio.bind(world if world != null else BattleWorld.new())
	return audio

func test_all_clips_exist_and_are_valid_pcm() -> void:
	var start_us: int = Time.get_ticks_usec()
	var audio := _audio_with_world()
	var init_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	assert_true(init_ms < 200.0, "initialization stays fast: %.1f ms" % init_ms)
	# Bind initializes the players. SFX are built on demand or one per frame;
	# the music loops build incrementally until the job finishes.
	assert_eq(audio.available_sounds().size(), CLIPS.size(),
			"all base and on-demand SFX clips are advertised")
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
	audio.finish_music_now()
	assert_eq(audio.available_sounds().size(), CLIPS.size() + MUSIC_CLIPS.size(),
			"%d clips once the music job completes (%d SFX + 3 music loops)" % [CLIPS.size() + MUSIC_CLIPS.size(), CLIPS.size()])
	audio.free()

func test_shot_plays_current_weapon_sound_once_per_refresh() -> void:
	var names: Array[String] = ["rifle", "rapid", "spread", "heavy", "laser", "rocket"]
	for weapon: int in names.size():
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

func test_shield_clink_and_bomber_blast_audio() -> void:
	var world: BattleWorld = BattleWorld.new()
	var group: EnemyGroup = EnemyGroup.new(71, 5000, 12000, 120, 0, BattleRules.SHIELD)
	var shield_id: int = world.state.new_id()
	group.soldiers.add(shield_id, 5000, 12000, BattleRules.KIND_HP[BattleRules.SHIELD], BattleRules.SHIELD)
	world.state.groups.append(group)
	var audio: BattleAudio = _audio_with_world(world)
	audio.refresh([{"type": "hit", "tick": 1, "bullet": 1, "target": shield_id}])
	assert_eq(int(audio.play_counts.get("clink", 0)), 1, "bullet hits on a shield clang")
	assert_eq(int(audio.play_counts.get("hit", 0)), 0, "shield hit uses the metallic cue")
	audio.refresh([{"type": "bomb", "tick": 2, "group": group.id, "x": 5000, "hits": 3}])
	assert_eq(int(audio.play_counts.get("boom", 0)), 1, "bomber contact plays the big boom")
	audio.refresh([{"type": "bomb_chain", "tick": 3, "x": 5000, "z": 12000, "hits": 2}])
	assert_eq(int(audio.play_counts.get("pop", 0)), 1, "bomber chain plays a smaller pop")
	var splash_audio: BattleAudio = _audio_with_world(world)
	splash_audio.refresh([{"type": "splash", "tick": 4, "x": 5000, "z": 12000, "hits": 2}])
	assert_eq(int(splash_audio.play_counts.get("pop", 0)), 1, "rocket splash uses the small pop")
	var lethal_audio: BattleAudio = _audio_with_world(world)
	world.state.groups.clear()
	lethal_audio.refresh([{"type": "hit", "tick": 5, "bullet": 9, "target": shield_id}])
	assert_eq(int(lethal_audio.play_counts.get("clink", 0)), 1,
			"a lethal shield hit still clinks after the soldier is removed")
	audio.free()
	splash_audio.free()
	lethal_audio.free()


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

func test_sfx_peaks_are_loud() -> void:
	var audio := _audio_with_world()
	for name: String in CLIPS:
		var stream: AudioStreamWAV = audio.stream_for(name)
		assert_true(stream != null, "%s exists" % name)
		if stream == null:
			continue
		var peak: float = _peak_of(stream)
		assert_true(peak >= 0.85 and peak <= 0.95,
				"%s peak in [0.85, 0.95]: %.3f" % [name, peak])
	audio.free()

func test_music_loops_are_two_bars() -> void:
	var audio := _audio_with_world()
	audio.finish_music_now()
	var want_samples: int = roundi(3.75 * float(BattleAudio.SAMPLE_RATE))
	for name: String in MUSIC_CLIPS:
		var stream: AudioStreamWAV = audio.stream_for(name)
		assert_true(stream != null, "%s exists" % name)
		if stream == null:
			continue
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops forward" % name)
		assert_eq(stream.loop_begin, 0, "%s loop starts at 0" % name)
		assert_eq(stream.data.size() / 2, want_samples, "%s is 3.75 s of samples" % name)
		assert_eq(stream.loop_end, stream.data.size() / 2, "%s loop_end is the sample count" % name)
		var peak: float = _peak_of(stream)
		assert_true(peak >= 0.85 and peak <= 0.95,
				"%s peak in [0.85, 0.95]: %.3f" % [name, peak])
	audio.free()

func test_master_limiter_added_once() -> void:
	var audio := BattleAudio.new()
	audio.bind(BattleWorld.new())
	audio.bind(BattleWorld.new())
	audio.on_restart()
	var count: int = 0
	var limiter: AudioEffectHardLimiter
	for i: int in AudioServer.get_bus_effect_count(0):
		var effect: AudioEffect = AudioServer.get_bus_effect(0, i)
		if effect is AudioEffectHardLimiter:
			count += 1
			limiter = effect
	assert_eq(count, 1, "exactly one hard limiter on the master bus after re-bind")
	if limiter != null:
		assert_true(is_equal_approx(limiter.pre_gain_db, 3.0), "limiter pre-gain is +3 dB")
		assert_true(is_equal_approx(limiter.ceiling_db, -0.3), "limiter ceiling is -0.3 dB")
	audio.free()

func test_gate_combo_builds_and_resets() -> void:
	var audio := _audio_with_world()
	assert_eq(audio.combo, 0, "combo starts at zero")
	audio.refresh([{"type": "gate", "tick": 1, "team": BattleRules.ALLY, "op": "mul",
			"strip": 1, "panel": 0, "n": 2}])
	assert_eq(audio.combo, 1, "first good gate starts the combo")
	audio.refresh([{"type": "gate", "tick": 2, "team": BattleRules.ALLY, "op": "add",
			"strip": 1, "panel": 1, "n": 2}])
	assert_eq(audio.combo, 2, "a quick second good gate lifts the reward a semitone")
	audio.refresh([{"type": "gate", "tick": 3, "team": BattleRules.ALLY, "op": "sub",
			"strip": 1, "panel": 2, "n": 2}])
	assert_eq(audio.combo, 0, "a bad gate resets the combo")
	for i: int in 12:
		audio.refresh([{"type": "gate", "tick": 10 + i, "team": BattleRules.ALLY, "op": "mul",
				"strip": 2, "panel": 0, "n": 2}])
	assert_eq(audio.combo, BattleAudio.COMBO_MAX_SEMITONES + 1,
			"combo caps so the pitch stays at +7 semitones")
	audio.free()

func test_music_starts_on_wave_start_stops_on_defeat() -> void:
	var world := BattleWorld.new()
	world.reset(7, {"allies": 5})
	var audio := _audio_with_world(world)
	audio.finish_music_now()
	assert_eq(audio.music_playing, false, "music idle before the first wave")
	audio.refresh([{"type": "wave_start", "tick": 0, "wave": 0}])
	assert_eq(audio.music_playing, true, "wave_start starts the music")
	assert_true(audio.get_node("MusicDrums") is AudioStreamPlayer, "MusicDrums player exists")
	assert_true(audio.get_node("MusicDrive") is AudioStreamPlayer, "MusicDrive player exists")
	assert_true(audio.get_node("MusicBrass") is AudioStreamPlayer, "MusicBrass player exists")
	audio.refresh([{"type": "defeat", "tick": 1}])
	assert_eq(audio.music_playing, false, "defeat stops the music")
	audio.on_restart()
	audio.refresh([{"type": "wave_start", "tick": 2, "wave": 1}])
	assert_eq(audio.music_playing, true, "restart + next wave_start restarts the music")
	var targets: Dictionary = audio.music_layer_targets()
	assert_eq(float(targets["MusicDrums"]), -6.0, "drums sit at -6 dB while playing")
	assert_eq(float(targets["MusicDrive"]), -60.0, "drive stays out with 5 allies")
	assert_eq(float(targets["MusicBrass"]), -60.0, "brass stays out with no fight")
	var big := BattleWorld.new()
	big.reset(7, {"allies": 40})
	var big_audio := _audio_with_world(big)
	big_audio.finish_music_now()
	targets = big_audio.music_layer_targets()
	assert_eq(float(targets["MusicDrive"]), -8.0, "drive joins with 40 allies")
	var group := EnemyGroup.new(3, 5000, BattleRules.SPAWN_Z, 110, 0, BattleRules.GRUNT)
	group.soldiers.add(100, 5000, BattleRules.SPAWN_Z, BattleRules.ENEMY_HP)
	var foes: PackedInt32Array = group.soldiers.foe
	foes[0] = 1
	group.soldiers.foe = foes
	big.state.groups.append(group)
	targets = big_audio.music_layer_targets()
	assert_eq(float(targets["MusicBrass"]), -6.0, "brass joins an engaged fight")
	big.state.groups.clear()
	var boss := EnemyGroup.new(4, 5000, BattleRules.SPAWN_Z,
			BattleRules.KIND_SPEED[BattleRules.BOSS], 0, BattleRules.BOSS)
	big.state.groups.append(boss)
	targets = big_audio.music_layer_targets()
	assert_eq(float(targets["MusicBrass"]), -6.0, "a boss group brings brass in")
	for key: Variant in targets.keys():
		assert_true(float(targets[key]) <= -6.0, "music never exceeds -6 dB on %s" % String(key))
	audio.free()
	big_audio.free()

func test_music_job_builds_incrementally() -> void:
	var audio := _audio_with_world()
	assert_eq(audio.music_ready, false, "music not ready right after bind")
	assert_true(audio.stream_for("music_drums") == null, "music streams absent before the job finishes")
	for i: int in 10:
		audio._process(1.0 / 60.0)
	assert_eq(audio.music_ready, false, "still synthesising after 10 frames")
	audio.refresh([{"type": "wave_start", "tick": 0, "wave": 0}])
	assert_eq(audio.music_playing, false, "wave_start before ready only sets the pending flag")
	var frames: int = 0
	while not audio.music_ready and frames < 500:
		audio._process(1.0 / 60.0)
		frames += 1
	assert_true(audio.music_ready, "music becomes ready after enough frames (%d)" % frames)
	assert_eq(audio.music_playing, true, "the pending wave_start starts the music once ready")
	assert_eq(audio.available_sounds().size(), CLIPS.size() + MUSIC_CLIPS.size(),
			"%d clips once the job finishes" % (CLIPS.size() + MUSIC_CLIPS.size()))
	var stream: AudioStreamWAV = audio.stream_for("music_drive")
	assert_true(stream != null, "music_drive exists after the job")
	if stream != null:
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "incremental music loops forward")
		assert_eq(stream.data.size() / 2, roundi(3.75 * float(BattleAudio.SAMPLE_RATE)),
				"incremental music keeps the full 3.75 s length")
	audio.free()

func test_new_blitz_clips_are_bounded_and_loud() -> void:
	var audio := _audio_with_world()
	var max_samples: int = int(0.6 * float(BattleAudio.SAMPLE_RATE))
	for name: String in NEW_CLIPS:
		var stream: AudioStreamWAV = audio.stream_for(name)
		assert_true(stream != null, "%s exists" % name)
		if stream == null:
			continue
		var samples: int = stream.data.size() / 2
		assert_true(samples <= max_samples,
				"%s is at most 0.6 s (%d samples)" % [name, samples])
		var peak: float = _peak_of(stream)
		assert_true(peak >= 0.85 and peak <= 0.95,
				"%s peak in [0.85, 0.95]: %.3f" % [name, peak])
		assert_true(audio.available_sounds().has(name), "%s is advertised" % name)
	audio.free()

func test_shell_events_route_to_their_clips() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "shell_aim", "tick": 1, "id": 3, "x": 1200, "z": 22000, "owner": 5}])
	assert_eq(int(audio.play_counts.get("shell_aim", 0)), 1, "aim beeps")
	assert_eq(audio.last_sound, "shell_aim", "last sound is the aim beep")
	# Cooldown: a second aim within 120 ms stays silent.
	audio.refresh([{"type": "shell_aim", "tick": 2, "id": 4, "x": 900, "z": 22000, "owner": 6}])
	assert_eq(int(audio.play_counts.get("shell_aim", 0)), 1, "aim cooldown blocks the second beep")
	audio.refresh([{"type": "shell_launch", "tick": 3, "id": 3}])
	assert_eq(int(audio.play_counts.get("shell_whistle", 0)), 1, "launch whistles")
	assert_eq(audio.last_sound, "shell_whistle", "last sound is the whistle")
	audio.refresh([{"type": "shell_burst", "tick": 4, "id": 3, "x": 1200, "hits": 0}])
	assert_eq(int(audio.play_counts.get("shell_boom", 0)), 1, "burst booms")
	assert_eq(int(audio.play_counts.get("hit", 0)), 0, "an empty burst plays no hit")
	var c := _audio_with_world()
	c.refresh([{"type": "shell_burst", "tick": 4, "id": 3, "x": 1200, "hits": 2}])
	assert_eq(int(c.play_counts.get("shell_boom", 0)), 1, "a hit burst still booms")
	assert_eq(int(c.play_counts.get("hit", 0)), 1, "a hit burst also plays the hit tick")
	audio.free()
	c.free()

func test_streak_events_pitch_and_silence() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "streak", "tick": 1, "streak": 0}])
	assert_eq(int(audio.play_counts.get("streak_up", 0)), 0, "streak 0 is silent")
	var total: int = 0
	for key: Variant in audio.play_counts.keys():
		total += int(audio.play_counts[key])
	assert_eq(total, 0, "nothing at all plays for streak 0")
	audio.refresh([{"type": "streak", "tick": 2, "streak": 2}])
	assert_eq(int(audio.play_counts.get("streak_up", 0)), 1, "streak blips")
	assert_eq(audio.last_sound, "streak_up", "last sound is the streak blip")
	# The player that just took the blip carries the +2-semitones-per-step pitch.
	var player: AudioStreamPlayer = audio._players[(audio._next_player - 1) % audio._players.size()]
	assert_true(is_equal_approx(player.pitch_scale, pow(2.0, 4.0 / 12.0)),
			"streak 2 pitches +4 semitones: %.3f" % player.pitch_scale)
	audio.free()

func test_frenzy_sabotage_and_claim_routing() -> void:
	var audio := _audio_with_world()
	audio.refresh([{"type": "frenzy", "tick": 1, "ticks": 240}])
	assert_eq(int(audio.play_counts.get("frenzy_horn", 0)), 1, "frenzy horns")
	assert_eq(audio.last_sound, "frenzy_horn", "last sound is the horn")
	audio.refresh([{"type": "frenzy_end", "tick": 2}])
	assert_eq(int(audio.play_counts.get("frenzy_down", 0)), 1, "frenzy end sweeps down")
	assert_eq(audio.last_sound, "frenzy_down", "last sound is the down sweep")
	audio.refresh([{"type": "gate_sabotage", "tick": 3, "strip": 1, "group": 4, "removed": 3}])
	assert_eq(int(audio.play_counts.get("sabotage", 0)), 1, "sabotage thuds")
	assert_eq(audio.last_sound, "sabotage", "last sound is the sabotage thud")
	audio.refresh([{"type": "gate_claim", "tick": 4, "strip": 2, "panel": 1, "team": BattleRules.ALLY}])
	assert_eq(int(audio.play_counts.get("golden", 0)), 1, "an ally claim rings the golden bell")
	assert_eq(int(audio.play_counts.get("shatter", 0)), 0, "an ally claim does not shatter")
	audio.refresh([{"type": "gate_claim", "tick": 5, "strip": 2, "panel": 1, "team": BattleRules.ENEMY}])
	assert_eq(int(audio.play_counts.get("shatter", 0)), 1, "an enemy claim shatters the golden")
	assert_eq(int(audio.play_counts.get("golden", 0)), 1, "the shatter does not bell")
	audio.free()

func test_music_pitch_follows_speed_and_frenzy() -> void:
	var world := BattleWorld.new()
	world.reset(7, {"allies": 5})
	var audio := _audio_with_world(world)
	world.state.march_speed = 150
	assert_true(is_equal_approx(audio.music_pitch_target(), 1.0), "pitch 1.0 at march 150")
	world.state.march_speed = 250
	assert_true(is_equal_approx(audio.music_pitch_target(), 1.12), "pitch 1.12 at march 250")
	world.state.march_speed = 120
	assert_true(is_equal_approx(audio.music_pitch_target(), 1.0), "pitch floors at 1.0 below 150")
	world.state.march_speed = 250
	world.state.frenzy_ticks = 240
	assert_true(is_equal_approx(audio.music_pitch_target(), 1.16), "frenzy adds +0.04")
	var targets: Dictionary = audio.music_layer_targets()
	assert_eq(float(targets["MusicBrass"]), BattleAudio.MUSIC_BRASS_ON,
			"brass is on during frenzy even with no fight")
	assert_eq(float(targets["MusicDrive"]), BattleAudio.MUSIC_DRIVE_ON,
			"drive is on during frenzy")
	world.state.frenzy_ticks = 0
	targets = audio.music_layer_targets()
	assert_eq(float(targets["MusicBrass"]), BattleAudio.MUSIC_OFF,
			"brass is out again without frenzy or fight")
	assert_eq(float(targets["MusicDrive"]), BattleAudio.MUSIC_OFF,
			"drive is out again with 5 allies")
	# The players glide toward the pitch target like the volume targets.
	audio.finish_music_now()
	world.state.march_speed = 150
	audio.refresh([{"type": "wave_start", "tick": 6, "wave": 0}])
	assert_eq(audio.music_playing, true, "music playing for the glide check")
	world.state.march_speed = 250
	for i: int in 120:
		audio._process(1.0 / 60.0)
	var drums: AudioStreamPlayer = audio.get_node("MusicDrums")
	assert_true(absf(drums.pitch_scale - 1.12) < 0.01,
			"player pitch glides toward the target: %.3f" % drums.pitch_scale)
	audio.free()


func test_crossroads_events_route_to_their_clips() -> void:
	var world: BattleWorld = BattleWorld.new()
	var audio: BattleAudio = _audio_with_world(world)
	var group: EnemyGroup = EnemyGroup.new(91, 5000, BattleRules.CONTACT_Z, 150, 0)
	group.engaged = true
	group.soldiers.add(900, 5000, BattleRules.CONTACT_Z, BattleRules.ENEMY_HP)
	world.state.groups.append(group)
	audio.refresh([{"type": "engage", "tick": 1, "group": group.id}])
	assert_eq(int(audio.play_counts.get("engage", 0)), 1, "the established drum still plays")
	assert_eq(int(audio.play_counts.get("clash_start", 0)), 1, "first clash adds the crowd roar")
	audio.refresh([
		{"type": "merge", "tick": 2, "into": 91, "from": 92, "count": 8},
		{"type": "fork_spawn", "tick": 2, "id": 93, "routes": [0, 1]},
		{"type": "route", "tick": 2, "id": 93, "route": BattleRules.RICH, "index": 1},
		{"type": "bounty", "tick": 2, "allies": 44},
	])
	assert_eq(int(audio.play_counts.get("merge_whoosh", 0)), 1, "merge whoosh")
	assert_eq(int(audio.play_counts.get("fork_horn", 0)), 1, "fork horn")
	assert_eq(int(audio.play_counts.get("route_chime", 0)), 1, "route chime")
	assert_eq(int(audio.play_counts.get("bounty_coins", 0)), 1, "bounty coin cascade")
	audio.free()


func test_clash_pulse_uses_ticks_and_stops_with_the_clash() -> void:
	var world: BattleWorld = BattleWorld.new()
	var audio: BattleAudio = _audio_with_world(world)
	var group: EnemyGroup = EnemyGroup.new(92, 5000, BattleRules.CONTACT_Z, 150, 0)
	group.engaged = true
	group.soldiers.add(901, 5000, BattleRules.CONTACT_Z, BattleRules.ENEMY_HP)
	world.state.groups.append(group)
	world.state.tick = 0
	audio.refresh([])
	assert_eq(int(audio.play_counts.get("clash_pulse", 0)), 0, "no pulse on the contact tick")
	world.state.tick = BattleAudio.CLASH_PULSE_TICKS
	audio.refresh([])
	assert_eq(int(audio.play_counts.get("clash_pulse", 0)), 1, "first pulse after half a second")
	world.state.tick = BattleAudio.CLASH_PULSE_TICKS * 2
	audio.refresh([])
	assert_eq(int(audio.play_counts.get("clash_pulse", 0)), 2, "pulse repeats every 30 ticks")
	world.state.groups.clear()
	world.state.tick = BattleAudio.CLASH_PULSE_TICKS * 3
	audio.refresh([])
	assert_eq(int(audio.play_counts.get("clash_pulse", 0)), 2, "clash end stops the pulse")
	assert_eq(audio._clash_pulse_next_tick, -1, "clash end clears the pulse schedule")
	audio.free()
