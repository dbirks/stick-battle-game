class_name BattleAudio extends Node
## Procedural Web-safe SFX and war-drum music (ADR-0018, ADR-0021): synthesizes
## base SFX clips as 16-bit mono PCM AudioStreamWAV (zero external files, no
## AudioStreamGenerator threads). Clips are cached before play so event frames
## never synthesize PCM on the main thread. All clips play through a bounded
## polyphonic pool with per-clip cooldowns and deterministic pitch jitter.
## The three music layers (drums/drive/brass) are built by an incremental
## job that fills, normalises and encodes them in 4096-sample slices per
## _process frame (identical samples to a one-shot synth, no boot hitch);
## they start together on the first wave_start and mix against the battle
## state. Read-only on BattleState.

const SAMPLE_RATE := 22050
const POOL_SIZE := 10
const CLASH_PULSE_TICKS: int = 30
const BASE_SOUNDS: Array[String] = [
	"rifle", "rapid", "spread", "heavy", "hit", "gate_add", "gate_mul", "gate_bad",
	"pickup", "engage", "boss_horn", "wave_clear", "defeat", "shell_aim", "shell_whistle",
	"shell_boom", "streak_up", "frenzy_horn", "frenzy_down", "sabotage", "golden", "shatter",
]
## ADR-0023 cues are built lazily/on the incremental job: adding them to the
## boot pre-cache pushed scene setup past the mobile frame budget.
const FEEL_SOUNDS: Array[String] = ["laser", "rocket", "clink", "boom", "pop"]
const CROSSROADS_SOUNDS: Array[String] = [
	"clash_start", "clash_pulse", "merge_whoosh", "fork_horn", "route_chime", "bounty_coins",
]

## Per-clip cooldowns in msec, so 72 allies firing or 20 hits on one tick do
## not machine-gun the ear. Clips without an entry may play on every event.
const COOLDOWNS_MS := {
	"rifle": 65, "rapid": 42, "spread": 80, "heavy": 95, "hit": 55,
	"gate_add": 110, "gate_mul": 110, "gate_bad": 110, "engage": 220,
	"shell_aim": 120, "shell_whistle": 150, "shell_boom": 90,
	"laser": 45, "rocket": 100, "clink": 70, "boom": 90, "pop": 70,
}

## Gunfire and hits get pitch jitter so automatic fire sounds organic.
const JITTERED := {"rifle": true, "rapid": true, "spread": true, "heavy": true, "hit": true,
	"laser": true, "rocket": true}

## Gate event priority within one refresh: mul beats add beats bad.
const GATE_RANK := {"gate_mul": 2, "gate_add": 1, "gate_bad": 0}

## Music: 2 bars of 4/4 at 128 BPM = 8 beats = 3.75 s = 82688 samples at
## 22050 Hz; one beat is exactly 10336 samples, so every loop seam lands on
## an integer sample boundary.
const MUSIC_MS := 3750
const MUSIC_BEATS := 8

## Consecutive good gates within this window lift the next reward sound one
## semitone (pow(2, n/12)), capped at +COMBO_MAX_SEMITONES; a bad gate or a
## gap over the window resets the streak.
const COMBO_WINDOW_MS := 2500
const COMBO_MAX_SEMITONES := 7

## Music layer players (player name -> stream name), kept separate from the
## SFX pool. Targets never exceed -6 dB so music always stays under SFX.
const MUSIC_LAYERS := {
	"MusicDrums": "music_drums", "MusicDrive": "music_drive", "MusicBrass": "music_brass",
}
const MUSIC_DRUMS_ON := -6.0
const MUSIC_DRIVE_ON := -8.0
const MUSIC_BRASS_ON := -6.0
const MUSIC_OFF := -60.0
## Exponential glide time constant toward the target layer volume.
const MUSIC_GLIDE_S := 0.4

## Incremental music job: samples synthesised per layer per _process frame.
## Phases (each a full pass over the clip in MUSIC_CHUNK slices): fill the
## buffers by placing hits, peak scan, scale to 0.89, soft-clip, encode.
const MUSIC_CHUNK := 4096
const _MUSIC_FILL := 0
const _MUSIC_PEAK := 1
const _MUSIC_SCALE := 2
const _MUSIC_SOFTCLIP := 3
const _MUSIC_ENCODE := 4
## Layer order of the job (index into the per-layer job arrays); the player
## names map to stream names through MUSIC_LAYERS.
const MUSIC_LAYER_ORDER := ["MusicDrums", "MusicDrive", "MusicBrass"]

const _JITTER_SEED := 0x2F6EED

var _world: BattleWorld
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _music_players: Dictionary = {}
var _built: bool = false
var _last_play_ms: Dictionary = {}
var _next_player: int = 0
var _jitter_state: int = _JITTER_SEED
var _last_good_ms: int = 0
var _clash_was_active: bool = false
var _clash_pulse_next_tick: int = -1
var _base_build_index: int = 0
var _crossroads_build_index: int = 0
var _feel_build_index: int = 0
var _gate_names: Array[String] = []
var _shield_ids: Dictionary = {}
var _music_targets: Dictionary = {}

## Test hooks: how often each clip played and the last one requested.
var play_counts: Dictionary = {}
var last_sound: String = ""
## Consecutive good gates since the last bad gate or 2.5 s gap (1 = first
## good gate of a streak; drives the reward pitch, capped at +7 semitones).
var combo: int = 0
## True while the three music layers are started (first wave_start to defeat).
var music_playing: bool = false

## Incremental music job state. The three loop clips are produced in
## MUSIC_CHUNK-sample slices per frame (all layers advance together) so a
## phone/WebView boot never hitches on music synthesis; samples come out
## identical to the equivalent one-shot synth (every intermediate is stored
## as float32 exactly where _loud() stores it).
var music_ready: bool = false
var _music_job_active: bool = false
var _music_job_phase: int = _MUSIC_FILL
var _music_job_pos: int = 0
var _music_bufs: Array[PackedFloat32Array] = []
var _music_peaks: Array[float] = []
var _music_clip_peaks: Array[float] = []
var _music_ops: Array[Array] = []
var _music_op_idx: Array[int] = []
var _music_src_cache: Array[Dictionary] = []
var _music_pcm: Array[PackedByteArray] = []
## Set by a wave_start that arrives before the music job finished; the music
## starts as soon as the clips are ready (cleared by _stop_music).
var _music_pending_start: bool = false

func bind(world: BattleWorld) -> void:
	_world = world
	_reset_clash_state()
	_ensure_built()
	# SFX are small and deterministic. Build them during scene setup rather than
	# letting the first shot/hit/gate event cause a main-thread synthesis spike.
	_ensure_all_sfx_built()
	_cache_shield_ids()
	_base_build_index = BASE_SOUNDS.size()
	_crossroads_build_index = CROSSROADS_SOUNDS.size()
	_start_music_job()

func on_restart() -> void:
	_last_play_ms.clear()
	play_counts.clear()
	last_sound = ""
	_jitter_state = _JITTER_SEED
	combo = 0
	_last_good_ms = 0
	_shield_ids.clear()
	_stop_music()
	_reset_clash_state()

func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_ensure_built()
	var clash_before: bool = _clash_was_active
	var clashing_now: bool = _world.state.clashing() and _world.state.phase == "running"
	if clashing_now and not clash_before:
		_clash_pulse_next_tick = _world.state.tick + CLASH_PULSE_TICKS
	elif not clashing_now:
		if clash_before:
			_stop_clash_pulse()
		_clash_pulse_next_tick = -1
	_clash_was_active = clashing_now
	if events.is_empty():
		_cache_shield_ids()
		_maybe_pulse_clash()
		return
	var clash_start_played: bool = false
	var shot_played: bool = false
	var hit_played: bool = false
	_gate_names.clear()
	for ev: Dictionary in events:
		var type: String = String(ev.get("type", ""))
		match type:
			"shot":
				if not shot_played:
					shot_played = true
					_play(BattleRules.WEAPON_NAMES[clampi(_world.state.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)])
			"hit":
				if _is_shield_target(int(ev.get("target", -1))):
					_play("clink")
				elif not hit_played:
					hit_played = true
					_play("hit")
			"melee_hit":
				if not hit_played:
					hit_played = true
					_play("hit")
			"gate":
				if int(ev.get("team", BattleRules.ALLY)) != BattleRules.ALLY:
					continue
				var op: String = String(ev.get("op", ""))
				var name: String = "gate_bad"
				if op == "mul":
					name = "gate_mul"
				elif op == "add":
					name = "gate_add"
				if not _gate_names.has(name):
					_gate_names.append(name)
			"pickup":
				if bool(ev.get("taken", false)):
					_play("pickup")
			"engage":
				# Keep the established drum hit for every engagement. The first
				# blitz clash layers the crowd roar over that same drum hit. A
				# rapid new clash bypasses the old cooldown so its drum is audible.
				var first_clash: bool = _world.state.blitz and not clash_before \
						and not clash_start_played
				if first_clash:
					_last_play_ms.erase("engage")
				_play("engage")
				if first_clash:
					clash_start_played = true
					_play("clash_start")
			"merge":
				_play("merge_whoosh")
			"fork_spawn":
				_play("fork_horn")
			"route":
				_play("route_chime")
			"bounty":
				_play("bounty_coins")
			"group_spawn":
				var group: EnemyGroup = _world.state.find_group(int(ev.get("id", -1)))
				if group != null and group.kind == BattleRules.BOSS:
					_play("boss_horn")
			"wave_start":
				if music_ready:
					_start_music()
				else:
					_music_pending_start = true
			"wave_cleared":
				_play("wave_clear")
			"defeat":
				_stop_music()
				_reset_clash_state()
				_play("defeat")
			# ADR-0021 blitz: gunner shells, streak blips, FRENZY, sabotage
			# and golden-gate claims/shatters.
			"shell_aim":
				_play("shell_aim")
			"shell_launch":
				_play("shell_whistle")
			"shell_burst":
				_play("shell_boom")
				if int(ev.get("hits", 0)) > 0:
					_play("hit")
			"bomb":
				_play("boom")
			"bomb_chain", "splash":
				_play("pop")
			"streak":
				var streak_n: int = int(ev.get("streak", 0))
				if streak_n > 0:
					# +2 semitones per streak step, capped at streak 3.
					_play_if_ready("streak_up", pow(2.0, float(clampi(streak_n, 1, 3)) * 2.0 / 12.0))
			"frenzy":
				_play("frenzy_horn")
			"frenzy_end":
				_play("frenzy_down")
			"gate_sabotage":
				_play("sabotage")
			"gate_claim":
				if int(ev.get("team", BattleRules.ALLY)) == BattleRules.ALLY:
					_play("golden")
				else:
					_play("shatter")
	# At most one gate sound per refresh, highest priority whose cooldown
	# allows. A routed good gate builds the combo (the reward sound plays one
	# semitone higher per consecutive gate within the window); a routed bad
	# gate resets it, even while its own cooldown is still running.
	var gate_done: bool = false
	for pass_index: int in 3:
		var wanted_rank: int = 2 - pass_index
		for name: String in _gate_names:
			if int(GATE_RANK.get(name, 0)) != wanted_rank:
				continue
			if name == "gate_bad":
				combo = 0
				_play_if_ready(name)
				gate_done = true
			else:
				var pitch: float = _bump_combo()
				gate_done = _play_if_ready(name, pitch)
			if gate_done:
				break
		if gate_done:
			break
	_cache_shield_ids()
	_maybe_pulse_clash()

func _cache_shield_ids() -> void:
	_shield_ids.clear()
	if _world == null:
		return
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		for i: int in soldiers.size():
			if soldiers.kind[i] == BattleRules.SHIELD:
				_shield_ids[soldiers.id[i]] = true


func _is_shield_target(target_id: int) -> bool:
	if _world == null or target_id < 0:
		return false
	if _shield_ids.has(target_id):
		return true
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var index: int = soldiers.index_of(target_id)
		if index >= 0:
			return soldiers.kind[index] == BattleRules.SHIELD
	return false


func _reset_clash_state() -> void:
	_clash_was_active = false
	_clash_pulse_next_tick = -1
	_stop_clash_pulse()


func _stop_clash_pulse() -> void:
	var pulse: AudioStreamWAV = _streams.get("clash_pulse") as AudioStreamWAV
	if pulse == null:
		return
	for player: AudioStreamPlayer in _players:
		if player.stream == pulse:
			player.stop()


func _maybe_pulse_clash() -> void:
	if _world == null or not _world.state.clashing() or _world.state.phase != "running":
		return
	var now: int = _world.state.tick
	if _clash_pulse_next_tick < 0:
		_clash_pulse_next_tick = now + CLASH_PULSE_TICKS
		return
	if now < _clash_pulse_next_tick:
		return
	_play("clash_pulse")
	_clash_pulse_next_tick = now + CLASH_PULSE_TICKS


func _ensure_crossroads_sound(sound_name: String) -> void:
	if not CROSSROADS_SOUNDS.has(sound_name) or _streams.has(sound_name):
		return
	match sound_name:
		"clash_start":
			_streams[sound_name] = _loud_linear(_synth_clash_start())
		"clash_pulse":
			_streams[sound_name] = _loud_linear(_synth_clash_pulse())
		"merge_whoosh":
			_streams[sound_name] = _loud_linear(_synth_merge_whoosh())
		"fork_horn":
			_streams[sound_name] = _loud_linear(_synth_fork_horn())
		"route_chime":
			_streams[sound_name] = _loud_linear(_synth_route_chime())
		"bounty_coins":
			_streams[sound_name] = _loud_linear(_synth_bounty_coins())


func _ensure_crossroads_built() -> void:
	for sound_name: String in CROSSROADS_SOUNDS:
		_ensure_crossroads_sound(sound_name)


func _ensure_all_sfx_built() -> void:
	for sound_name: String in BASE_SOUNDS:
		_ensure_base_sound(sound_name)
	_ensure_crossroads_built()


func available_sounds() -> Array[String]:
	_ensure_built()
	_ensure_all_sfx_built()
	for sound_name: String in FEEL_SOUNDS:
		_ensure_base_sound(sound_name)
	var out: Array[String] = []
	for key: Variant in _streams.keys():
		out.append(String(key))
	out.sort()
	return out

func stream_for(name: String) -> AudioStreamWAV:
	_ensure_built()
	_ensure_base_sound(name)
	_ensure_crossroads_sound(name)
	return _streams.get(name)

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	# Music is built incrementally. Bind pre-caches SFX; this fallback keeps
	# standalone/test instances incremental as well.
	_streams = {}
	_ensure_players()
	_ensure_master_limiter()


func _ensure_base_sound(sound_name: String) -> void:
	if (not BASE_SOUNDS.has(sound_name) and not FEEL_SOUNDS.has(sound_name)) or _streams.has(sound_name):
		return
	match sound_name:
		"rifle":
			_streams[sound_name] = _loud(_synth_rifle())
		"rapid":
			_streams[sound_name] = _loud(_synth_rapid())
		"spread":
			_streams[sound_name] = _loud(_synth_spread())
		"heavy":
			_streams[sound_name] = _loud(_synth_heavy())
		"hit":
			_streams[sound_name] = _loud(_synth_hit())
		"gate_add":
			_streams[sound_name] = _loud(_synth_gate_add())
		"gate_mul":
			_streams[sound_name] = _loud(_synth_gate_mul())
		"gate_bad":
			_streams[sound_name] = _loud(_synth_gate_bad())
		"pickup":
			_streams[sound_name] = _loud(_synth_pickup())
		"engage":
			_streams[sound_name] = _loud(_synth_engage())
		"boss_horn":
			_streams[sound_name] = _loud(_synth_boss_horn())
		"wave_clear":
			_streams[sound_name] = _loud(_synth_wave_clear())
		"defeat":
			_streams[sound_name] = _loud(_synth_defeat())
		"shell_aim":
			_streams[sound_name] = _loud(_synth_shell_aim())
		"shell_whistle":
			_streams[sound_name] = _loud(_synth_shell_whistle())
		"shell_boom":
			_streams[sound_name] = _loud(_synth_shell_boom())
		"laser":
			_streams[sound_name] = _loud(_synth_laser())
		"rocket":
			_streams[sound_name] = _loud(_synth_rocket())
		"clink":
			_streams[sound_name] = _loud(_synth_clink())
		"boom":
			_streams[sound_name] = _loud(_synth_boom())
		"pop":
			_streams[sound_name] = _loud(_synth_pop())
		"streak_up":
			_streams[sound_name] = _loud(_synth_streak_up())
		"frenzy_horn":
			_streams[sound_name] = _loud(_synth_frenzy_horn())
		"frenzy_down":
			_streams[sound_name] = _loud(_synth_frenzy_down())
		"sabotage":
			_streams[sound_name] = _loud(_synth_sabotage())
		"golden":
			_streams[sound_name] = _loud(_synth_golden())
		"shatter":
			_streams[sound_name] = _loud(_synth_shatter())

func _ensure_players() -> void:
	for i: int in range(_players.size(), POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_players.append(player)

func _ensure_music_players() -> void:
	for layer: String in MUSIC_LAYERS:
		if _music_players.has(layer):
			continue
		var player := AudioStreamPlayer.new()
		player.name = layer
		player.stream = _streams[MUSIC_LAYERS[layer]]
		player.volume_db = MUSIC_OFF
		add_child(player)
		_music_players[layer] = player

## Adds a hard limiter to the Master bus once at boot: +3 dB pre-gain into a
## -0.3 dB ceiling glues the louder mix without clipping. Re-bind, restart and
## extra instances never stack a second effect (the class check below).
static func _ensure_master_limiter() -> void:
	var count: int = AudioServer.get_bus_effect_count(0)
	for i: int in count:
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.pre_gain_db = 3.0
	limiter.ceiling_db = -0.3
	AudioServer.add_bus_effect(0, limiter)

## Starts all three music layers together (same frame, so they stay in sync)
## on the first wave_start; later wave_start events while already playing are
## ignored so the loop never restarts mid-bar. Only runs once the incremental
## job has produced the clips (otherwise the caller sets _music_pending_start).
func _start_music() -> void:
	if music_playing or not music_ready:
		return
	var targets: Dictionary = _music_targets
	_fill_music_layer_targets(targets)
	var pitch: float = music_pitch_target()
	for layer: String in MUSIC_LAYERS:
		var player: AudioStreamPlayer = _music_players.get(layer)
		if player == null:
			continue
		player.volume_db = float(targets[layer])
		player.pitch_scale = pitch
		if is_inside_tree():
			player.play()
	music_playing = true

func _stop_music() -> void:
	_music_pending_start = false
	for layer: String in MUSIC_LAYERS:
		var player: AudioStreamPlayer = _music_players.get(layer)
		if player != null:
			player.stop()
	music_playing = false

## Target volume_db per layer from the current battle state: drums always sit
## at -6 dB while the music plays; drive joins once the squad reaches 40
## allies; brass joins while any enemy group is engaged (any soldier with
## foe >= 0) or a boss group is on the field. FRENZY (ADR-0021) overrides
## both: drive and brass are on for the whole window, fights or not.
func music_layer_targets() -> Dictionary:
	var targets: Dictionary = {}
	_fill_music_layer_targets(targets)
	return targets


func _fill_music_layer_targets(targets: Dictionary) -> void:
	targets["MusicDrums"] = MUSIC_DRUMS_ON
	targets["MusicDrive"] = MUSIC_OFF
	targets["MusicBrass"] = MUSIC_OFF
	if _world == null:
		return
	var st: BattleState = _world.state
	if st.frenzy_ticks > 0:
		targets["MusicDrive"] = MUSIC_DRIVE_ON
		targets["MusicBrass"] = MUSIC_BRASS_ON
		return
	if st.allies.size() >= 40:
		targets["MusicDrive"] = MUSIC_DRIVE_ON
	var engaged: bool = false
	for g: EnemyGroup in st.groups:
		if g.kind == BattleRules.BOSS:
			engaged = true
			break
		var foes: PackedInt32Array = g.soldiers.foe
		for i: int in foes.size():
			if foes[i] >= 0:
				engaged = true
				break
		if engaged:
			break
	if engaged:
		targets["MusicBrass"] = MUSIC_BRASS_ON

## Tempo feel (ADR-0021): the music pitch target follows march speed —
## 1.0 at 150, gliding up to 1.12 at 250 — plus 0.04 while FRENZY runs
## (1.16 at full speed). _process glides the players toward it like the
## volume targets, so the loop feels like the tempo rising.
func music_pitch_target() -> float:
	var speed: int = 150
	var frenzy: bool = false
	if _world != null:
		speed = _world.state.march_speed
		frenzy = _world.state.frenzy_ticks > 0
	var base: float = 1.0 + 0.12 * clampf((float(speed) - 150.0) / 100.0, 0.0, 1.0)
	if frenzy:
		base += 0.04
	return base

func _process(delta: float) -> void:
	if _music_job_active:
		_music_step()
	if _base_build_index < BASE_SOUNDS.size():
		_ensure_base_sound(BASE_SOUNDS[_base_build_index])
		_base_build_index += 1
	elif _crossroads_build_index < CROSSROADS_SOUNDS.size():
		_ensure_crossroads_sound(CROSSROADS_SOUNDS[_crossroads_build_index])
		_crossroads_build_index += 1
	elif _feel_build_index < FEEL_SOUNDS.size():
		_ensure_base_sound(FEEL_SOUNDS[_feel_build_index])
		_feel_build_index += 1
	if not music_playing:
		return
	var targets: Dictionary = _music_targets
	_fill_music_layer_targets(targets)
	var pitch: float = music_pitch_target()
	var t: float = clampf(delta / MUSIC_GLIDE_S, 0.0, 1.0)
	for layer: String in MUSIC_LAYERS:
		var player: AudioStreamPlayer = _music_players.get(layer)
		if player == null:
			continue
		player.volume_db = lerpf(player.volume_db, float(targets[layer]), t)
		player.pitch_scale = lerpf(player.pitch_scale, pitch, t)

## Registers a good gate: consecutive gates within COMBO_WINDOW_MS lift the
## reward pitch one semitone each, capped at +COMBO_MAX_SEMITONES.
func _bump_combo() -> float:
	var now_ms: int = Time.get_ticks_msec()
	if combo > 0 and now_ms - _last_good_ms <= COMBO_WINDOW_MS:
		combo = mini(combo + 1, COMBO_MAX_SEMITONES + 1)
	else:
		combo = 1
	_last_good_ms = now_ms
	return pow(2.0, float(combo - 1) / 12.0)

## Returns true when the sound was allowed through (rate limit passed).
## pitch scales non-jittered clips (gate rewards rise with the combo).
func _play_if_ready(sound_name: String, pitch: float = 1.0) -> bool:
	_ensure_built()
	_ensure_base_sound(sound_name)
	_ensure_crossroads_sound(sound_name)
	if not _streams.has(sound_name):
		return false
	var now_ms: int = Time.get_ticks_msec()
	var cooldown_ms: int = int(COOLDOWNS_MS.get(sound_name, 0))
	if cooldown_ms > 0 and _last_play_ms.has(sound_name) \
			and now_ms - int(_last_play_ms[sound_name]) < cooldown_ms:
		return false
	_last_play_ms[sound_name] = now_ms
	play_counts[sound_name] = int(play_counts.get(sound_name, 0)) + 1
	last_sound = sound_name
	if _players.is_empty():
		return true
	var player: AudioStreamPlayer = _players[_next_player % _players.size()]
	_next_player += 1
	player.stream = _streams[sound_name]
	if JITTERED.has(sound_name):
		player.pitch_scale = 0.94 + _next_jitter() * 0.12
	else:
		player.pitch_scale = pitch
	if is_inside_tree():
		player.play()
	return true

func _play(sound_name: String) -> void:
	_play_if_ready(sound_name)

## Deterministic LCG jitter in [0, 1): gunfire and hits vary by 0.94..1.06.
func _next_jitter() -> float:
	_jitter_state = (_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF
	return float((_jitter_state >> 9) & 0xFFFF) / 65535.0

## Clamps to [-1, 1] and packs signed 16-bit little-endian PCM. gain scales
## every sample first (the loudness chain folds its peak cap in here).
## Rounding is trunc(x +- 0.5), identical to roundf() away from zero but
## without the per-sample function call (boot-synth budget).
static func _encode_pcm(samples: PackedFloat32Array, gain: float = 1.0) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(samples.size() * 2)
	for i: int in samples.size():
		var x: float = clampf(samples[i] * gain, -1.0, 1.0) * 32767.0
		var v: int = int(x + (0.5 if x >= 0.0 else -0.5))
		v = clampi(v, -32768, 32767)
		out[i * 2] = v & 0xFF
		out[i * 2 + 1] = (v >> 8) & 0xFF
	return out

static func _to_stream(samples: PackedFloat32Array, gain: float = 1.0) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = _encode_pcm(samples, gain)
	return wav

## Scales buf so its peak is exactly target_peak.
static func _loud(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var peak: float = 0.0
	for i: int in samples.size():
		peak = maxf(peak, absf(samples[i]))
	var scale: float = 0.89 / peak if peak > 0.0 else 0.0
	var k: float = 1.0 / tanh(1.6)
	var cpeak: float = 0.0
	for i: int in samples.size():
		var v: float = tanh(samples[i] * scale * 1.6) * k
		samples[i] = v
		cpeak = maxf(cpeak, absf(v))
	var gain: float = 1.0
	if cpeak > 0.949:
		gain = 0.949 / cpeak
	var wav := _to_stream(samples, gain)
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

## Linear normalization for the short Crossroads cues keeps their boot cost
## low without the per-sample tanh used by the longer musical cues. The master
## limiter still handles the final polyphonic mix.
static func _loud_linear(samples: PackedFloat32Array) -> AudioStreamWAV:
	var peak: float = 0.0
	for i: int in samples.size():
		peak = maxf(peak, absf(samples[i]))
	var gain: float = 0.89 / peak if peak > 0.0 else 0.0
	return _to_stream(samples, gain)


## Short low thump (sine sweep 140 -> 55 Hz, 35 ms) layered under every gun
## so gunfire has body, not just crack.
static func _gun_thump() -> PackedFloat32Array:
	return _sweep(140.0, 55.0, _ms(35), 0.011, 1, 0.55)

static func _ms(duration_ms: int) -> int:
	return maxi(1, int(roundf(float(duration_ms) * float(SAMPLE_RATE) / 1000.0)))

static func _empty(duration_ms: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_ms(duration_ms))
	return out

## Adds src into buf at offset, clipping at the buffer end.
static func _place(buf: PackedFloat32Array, src: PackedFloat32Array, offset: int, gain: float) -> void:
	for i: int in src.size():
		var j: int = offset + i
		if j >= buf.size():
			break
		buf[j] += src[i] * gain

## Deterministic white noise in [-1, 1] from an LCG (no Godot RNG).
static func _noise(n: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var s: int = seed & 0x7FFFFFFF
	for i: int in n:
		s = (s * 1103515245 + 12345) & 0x7FFFFFFF
		out[i] = float((s >> 16) & 0xFFFF) / 32767.5 - 1.0
	return out

static func _decay_noise(n: int, seed: int, decay_s: float, amp: float) -> PackedFloat32Array:
	var src := _noise(n, seed)
	var decay_n: float = float(SAMPLE_RATE) * decay_s
	for i: int in n:
		src[i] = src[i] * exp(-float(i) / decay_n) * amp
	return src


## Recurrence form of _decay_noise for the additional short Crossroads cues.
## It avoids an exp() call per sample while preserving the same envelope shape.
static func _decay_noise_fast(n: int, seed: int, decay_s: float, amp: float) -> PackedFloat32Array:
	var src: PackedFloat32Array = _noise(n, seed)
	var decay_step: float = exp(-1.0 / (float(SAMPLE_RATE) * decay_s))
	var envelope: float = amp
	for i: int in n:
		src[i] *= envelope
		envelope *= decay_step
	return src

## One-pole lowpass, cutoff in Hz. Softens noise and saws.
static func _lowpass(x: PackedFloat32Array, cutoff_hz: float) -> PackedFloat32Array:
	var w: float = TAU * cutoff_hz / float(SAMPLE_RATE)
	var alpha: float = w / (1.0 + w)
	var out := PackedFloat32Array()
	out.resize(x.size())
	var y: float = 0.0
	for i: int in x.size():
		y += alpha * (x[i] - y)
		out[i] = y
	return out

## Same filter in place (boot-synth budget: avoids one buffer per call).
static func _lowpass_inplace(x: PackedFloat32Array, cutoff_hz: float) -> void:
	var w: float = TAU * cutoff_hz / float(SAMPLE_RATE)
	var alpha: float = w / (1.0 + w)
	var y: float = 0.0
	for i: int in x.size():
		y += alpha * (x[i] - y)
		x[i] = y

## Phase-continuous sine sweeping f0 -> f1 over n samples, exponential decay.
static func _sweep(f0: float, f1: float, n: int, decay_s: float, attack_ms: int, amp: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(attack_ms))
	var phase: float = 0.0
	var span: float = float(maxi(n - 1, 1))
	for i: int in n:
		var f: float = f0 + (f1 - f0) * (float(i) / span)
		phase += TAU * f / float(SAMPLE_RATE)
		var env: float = exp(-float(i) / (float(SAMPLE_RATE) * decay_s))
		if i < att:
			env *= float(i) / float(att)
		out[i] = sin(phase) * env * amp
	return out

## Phase-continuous saw sweeping f0 -> f1, exponential decay.
static func _saw_sweep(f0: float, f1: float, n: int, decay_s: float, amp: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	var span: float = float(maxi(n - 1, 1))
	for i: int in n:
		var f: float = f0 + (f1 - f0) * (float(i) / span)
		phase += f / float(SAMPLE_RATE)
		var v: float = 2.0 * (phase - floorf(phase)) - 1.0
		var env: float = exp(-float(i) / (float(SAMPLE_RATE) * decay_s))
		out[i] = v * env * amp
	return out

## Bell-like note: fundamental plus harmonics, short attack, exponential decay.
static func _note(freq: float, duration_ms: int, decay_s: float, amp: float, bright: float) -> PackedFloat32Array:
	var n: int = _ms(duration_ms)
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = mini(48, maxi(1, n / 16))
	var norm: float = 1.0 / (1.0 + bright * 1.5)
	var w1: float = TAU * freq / float(SAMPLE_RATE)
	for i: int in n:
		var t: float = float(i)
		var env: float = exp(-t / (float(SAMPLE_RATE) * decay_s))
		if i < att:
			env *= float(i) / float(att)
		var s: float = sin(w1 * t) + bright * sin(2.0 * w1 * t) + bright * 0.5 * sin(3.0 * w1 * t)
		out[i] = s * env * amp * norm
	return out

## --- Clip synthesizers (peaks are normalised + soft-clipped by _loud) ---

## Crisp snappy filtered pop + 340 -> 130 Hz pitch drop + low thump (~55 ms).
static func _synth_rifle() -> PackedFloat32Array:
	var body: PackedFloat32Array = _sweep(340.0, 130.0, _ms(55), 0.012, 1, 0.42)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(10), 1101, 0.002, 0.5), 2800.0)
	var out: PackedFloat32Array = _empty(55)
	_place(out, body, 0, 1.0)
	_place(out, crack, 0, 0.55)
	_place(out, _gun_thump(), 0, 1.0)
	return out

## Tighter light staccato chirp-pop (~32 ms).
static func _synth_rapid() -> PackedFloat32Array:
	var body: PackedFloat32Array = _sweep(480.0, 240.0, _ms(32), 0.007, 1, 0.36)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(6), 2202, 0.0015, 0.4), 3600.0)
	var out: PackedFloat32Array = _empty(32)
	_place(out, body, 0, 1.0)
	_place(out, crack, 0, 0.5)
	_place(out, _gun_thump(), 0, 1.0)
	return out

## Punchy mid-low scatter thump + bright fizz, with two scatter echoes (~85 ms).
static func _synth_spread() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(85)
	_place(out, _sweep(210.0, 95.0, _ms(85), 0.022, 1, 0.4), 0, 1.0)
	_place(out, _decay_noise(_ms(60), 3303, 0.014, 0.16), 0, 1.0)
	var echo: PackedFloat32Array = _sweep(260.0, 140.0, _ms(20), 0.006, 1, 0.18)
	_place(out, echo, _ms(14), 1.0)
	_place(out, echo, _ms(28), 0.7)
	_place(out, _gun_thump(), 0, 1.0)
	return out

## Deep satisfying cannon boom 150 -> 42 Hz + transient crack (~145 ms).
static func _synth_heavy() -> PackedFloat32Array:
	var boom: PackedFloat32Array = _sweep(150.0, 42.0, _ms(145), 0.05, 1, 0.62)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(14), 4404, 0.003, 0.4), 2400.0)
	var out: PackedFloat32Array = _empty(145)
	_place(out, boom, 0, 1.0)
	_place(out, crack, 0, 0.5)
	_place(out, _gun_thump(), 0, 1.0)
	return out

## Subtle woody tactile impact tick (~28 ms).
static func _synth_hit() -> PackedFloat32Array:
	var wood: PackedFloat32Array = _lowpass(_decay_noise(_ms(28), 5505, 0.005, 0.42), 1600.0)
	var tick: PackedFloat32Array = _sweep(720.0, 500.0, _ms(28), 0.004, 1, 0.2)
	var out: PackedFloat32Array = _empty(28)
	_place(out, wood, 0, 1.0)
	_place(out, tick, 0, 0.6)
	return out

## Bright rising 3-note arpeggio C5 -> E5 -> G5 (~160 ms); a gate reward.
static func _synth_gate_add() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(160)
	var freqs: Array[float] = [523.25, 659.25, 783.99]
	for k: int in 3:
		_place(out, _note(freqs[k], 90, 0.04, 0.3, 0.7), _ms(50 * k), 1.0)
	return out

## Brightest 3-note arpeggio E5 -> G5 -> C6 (~160 ms); the bigger gate reward.
static func _synth_gate_mul() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(160)
	var freqs: Array[float] = [659.25, 783.99, 1046.5]
	for k: int in 3:
		_place(out, _note(freqs[k], 90, 0.04, 0.3, 0.85), _ms(50 * k), 1.0)
	return out

## Crunchy downward saw + noise thud (~180 ms).
static func _synth_gate_bad() -> PackedFloat32Array:
	var saw: PackedFloat32Array = _lowpass(_saw_sweep(260.0, 70.0, _ms(180), 0.09, 0.34), 1400.0)
	var out: PackedFloat32Array = _empty(180)
	_place(out, saw, 0, 1.0)
	_place(out, _sweep(120.0, 50.0, _ms(60), 0.03, 1, 0.4), _ms(90), 1.0)
	return out

## Shimmering ascending power-up chord G4 -> B4 -> D5 -> G5 (~260 ms).
static func _synth_pickup() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(260)
	var freqs: Array[float] = [392.0, 493.88, 587.33, 783.99]
	for k: int in 4:
		_place(out, _note(freqs[k], 260 - 65 * k, 0.09, 0.22, 0.55), _ms(65 * k), 1.0)
	return out

## Meaty low impact drum thud (~130 ms).
static func _synth_engage() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(130)
	_place(out, _sweep(95.0, 48.0, _ms(130), 0.032, 1, 0.6), 0, 1.0)
	_place(out, _lowpass(_decay_noise(_ms(12), 7707, 0.004, 0.3), 900.0), 0, 1.0)
	return out

## Dramatic low brassy saw swell for a boss group spawn (~420 ms).
static func _synth_boss_horn() -> PackedFloat32Array:
	var n: int = _ms(420)
	var out: PackedFloat32Array = _empty(420)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	for i: int in n:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = maxf(0.0, minf(t / 0.18, 1.0)) * maxf(0.0, minf((0.42 - t) / 0.12, 1.0))
		phase_a += 78.0 / float(SAMPLE_RATE)
		phase_b += 156.7 / float(SAMPLE_RATE)
		var saw_a: float = 2.0 * (phase_a - floorf(phase_a)) - 1.0
		var saw_b: float = 2.0 * (phase_b - floorf(phase_b)) - 1.0
		out[i] = (saw_a * 0.6 + saw_b * 0.3) * env * 0.5
	_lowpass_inplace(out, 700.0)
	return out

## Upbeat 3-note victory triad C5 -> E5 -> G5 (~300 ms).
static func _synth_wave_clear() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(300)
	var freqs: Array[float] = [523.25, 659.25, 783.99]
	for k: int in 3:
		_place(out, _note(freqs[k], 300 - 100 * k, 0.06, 0.28, 0.5), _ms(100 * k), 1.0)
	return out

## Brief somber descending minor arpeggio A4 -> E4 -> C4 (~420 ms).
static func _synth_defeat() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(420)
	var freqs: Array[float] = [440.0, 329.63, 261.63]
	for k: int in 3:
		_place(out, _note(freqs[k], 420 - 140 * k, 0.14, 0.24, 0.15), _ms(140 * k), 1.0)
	return out

## Pure sine beep, fast attack and short decay (one sin per sample; the decay
## envelope uses a recurrence instead of exp() per sample: boot-synth budget).
static func _beep(freq: float, duration_ms: int, decay_s: float, amp: float) -> PackedFloat32Array:
	var n: int = _ms(duration_ms)
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(2))
	var w: float = TAU * freq / float(SAMPLE_RATE)
	var decay_step: float = exp(-1.0 / (float(SAMPLE_RATE) * decay_s))
	var env: float = 1.0
	for i: int in n:
		var e: float = env
		env *= decay_step
		if i < att:
			e *= float(i) / float(att)
		out[i] = sin(w * float(i)) * e * amp
	return out

## --- ADR-0021 blitz clip synthesizers (all <= 0.6 s, simple loops) ---

## Sharp two-tone lock-on warning beep G6 -> C7 (~100 ms).
static func _synth_shell_aim() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(100)
	_place(out, _beep(1567.98, 45, 0.012, 0.42), 0, 1.0)
	_place(out, _beep(2093.00, 55, 0.02, 0.46), _ms(50), 1.0)
	return out

## Falling whistle (~0.5 s): sine glide 1800 -> 500 Hz with slight vibrato.
static func _synth_shell_whistle() -> PackedFloat32Array:
	var n: int = _ms(500)
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(6))
	var rel: int = maxi(1, _ms(40))
	var span: float = float(maxi(n - 1, 1))
	var vib_w: float = TAU * 7.0 / float(SAMPLE_RATE)
	var phase: float = 0.0
	for i: int in n:
		var f: float = 1800.0 - 1300.0 * (float(i) / span)
		var vib: float = 1.0 + 0.012 * sin(vib_w * float(i))
		phase += TAU * f * vib / float(SAMPLE_RATE)
		var env: float = minf(1.0, float(i) / float(att)) * minf(1.0, float(n - 1 - i) / float(rel))
		out[i] = sin(phase) * env * 0.55
	return out

## Deep boom with a noise crack for a shell burst (~260 ms).
static func _synth_shell_boom() -> PackedFloat32Array:
	var boom: PackedFloat32Array = _sweep(120.0, 32.0, _ms(260), 0.09, 1, 0.62)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(20), 8801, 0.004, 0.5), 2600.0)
	var out: PackedFloat32Array = _empty(260)
	_place(out, boom, 0, 1.0)
	_place(out, crack, 0, 0.55)
	_place(out, _gun_thump(), 0, 1.0)
	return out

## ADR-0023 weapon and bomber cues. These are deliberately short, procedural
## clips so the first new enemy never causes a runtime synthesis hitch.
static func _synth_laser() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(130)
	_place(out, _sweep(1800.0, 420.0, _ms(130), 0.045, 1, 0.48), 0, 1.0)
	_place(out, _beep(2400.0, 45, 0.018, 0.28), 0, 0.8)
	return out


static func _synth_rocket() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(180)
	_place(out, _sweep(180.0, 65.0, _ms(180), 0.065, 2, 0.52), 0, 1.0)
	_place(out, _lowpass(_decay_noise(_ms(35), 9901, 0.018, 0.32), 1800.0), 0, 0.8)
	return out


static func _synth_clink() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(90)
	_place(out, _note(2100.0, 90, 0.025, 0.38, 0.9), 0, 1.0)
	_place(out, _sweep(3200.0, 1700.0, _ms(55), 0.018, 1, 0.22), 0, 0.7)
	return out


static func _synth_boom() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(340)
	_place(out, _sweep(105.0, 28.0, _ms(340), 0.12, 1, 0.68), 0, 1.0)
	_place(out, _lowpass(_decay_noise(_ms(45), 10101, 0.025, 0.58), 1500.0), 0, 0.9)
	_place(out, _gun_thump(), 0, 1.2)
	return out


static func _synth_pop() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(130)
	_place(out, _sweep(520.0, 90.0, _ms(130), 0.035, 1, 0.46), 0, 1.0)
	_place(out, _decay_noise(_ms(22), 11101, 0.009, 0.32), 0, 0.8)
	return out


## Rising blip for a streak reward (~80 ms); the event scales its pitch.
static func _synth_streak_up() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(80)
	_place(out, _sweep(620.0, 1240.0, _ms(80), 0.035, 1, 0.44), 0, 1.0)
	_place(out, _beep(1244.5, 45, 0.018, 0.2), _ms(30), 0.7)
	return out

## Heroic FRENZY horn stab (~560 ms): three stacked saws A3, E4, A4 with a
## fast swell and a linear release, lowpassed for brass body.
static func _synth_frenzy_horn() -> PackedFloat32Array:
	var n: int = _ms(560)
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(70))
	var rel: int = maxi(1, _ms(160))
	var sr: float = float(SAMPLE_RATE)
	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var phase_c: float = 0.0
	for i: int in n:
		phase_a += 220.0 / sr
		phase_b += 329.63 / sr
		phase_c += 440.0 / sr
		var env: float = minf(1.0, float(i) / float(att)) * minf(1.0, float(n - 1 - i) / float(rel))
		out[i] = ((2.0 * (phase_a - floorf(phase_a)) - 1.0) * 0.5
				+ (2.0 * (phase_b - floorf(phase_b)) - 1.0) * 0.35
				+ (2.0 * (phase_c - floorf(phase_c)) - 1.0) * 0.3) * env * 0.5
	_lowpass_inplace(out, 1900.0)
	return out

## Short descending sweep when FRENZY ends (~220 ms).
static func _synth_frenzy_down() -> PackedFloat32Array:
	return _sweep(880.0, 165.0, _ms(220), 0.11, 1, 0.5)

## Crunchy low thud plus crackle for a sabotaged (baited) gate (~260 ms).
static func _synth_sabotage() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(260)
	_place(out, _sweep(95.0, 38.0, _ms(170), 0.055, 1, 0.6), 0, 1.0)
	var crackle: PackedFloat32Array = _decay_noise(_ms(120), 9901, 0.025, 0.35)
	_lowpass_inplace(crackle, 3200.0)
	_place(out, crackle, _ms(20), 1.0)
	_place(out, _sweep(140.0, 60.0, _ms(60), 0.03, 1, 0.35), _ms(140), 1.0)
	return out

## Bright bell chord C6 -> E6 -> G6 for a claimed golden gate (~320 ms).
## One shared envelope and two sines per note (fundamental + octave shimmer)
## instead of three _note() calls: the boot-synth budget thanks us.
static func _synth_golden() -> PackedFloat32Array:
	var n: int = _ms(320)
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(4))
	var decay_step: float = exp(-1.0 / (float(SAMPLE_RATE) * 0.13))
	var env: float = 1.0
	var w1: float = TAU * 1046.5 / float(SAMPLE_RATE)
	var w2: float = TAU * 1318.51 / float(SAMPLE_RATE)
	var w3: float = TAU * 1567.98 / float(SAMPLE_RATE)
	for i: int in n:
		var e: float = env
		env *= decay_step
		if i < att:
			e *= float(i) / float(att)
		var t: float = float(i)
		out[i] = (sin(w1 * t) + 0.5 * sin(2.0 * w1 * t)
				+ sin(w2 * t) + 0.5 * sin(2.0 * w2 * t)
				+ sin(w3 * t) + 0.5 * sin(2.0 * w3 * t)) * e * 0.22
	return out

## Glass-like high noise burst with fast decay for a shattered golden gate (~180 ms).
static func _synth_shatter() -> PackedFloat32Array:
	var glass: PackedFloat32Array = _decay_noise(_ms(180), 12347, 0.04, 0.55)
	_lowpass_inplace(glass, 9500.0)
	var out: PackedFloat32Array = _empty(180)
	_place(out, glass, 0, 1.0)
	_place(out, _sweep(2600.0, 1900.0, _ms(80), 0.015, 1, 0.25), 0, 1.0)
	return out

## --- ADR-0022 Crossroads clips ---

## Broad crowd roar layered over the established engage drum on first contact.
static func _synth_clash_start() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(320)
	var roar: PackedFloat32Array = _lowpass(
			_decay_noise_fast(_ms(290), 14001, 0.13, 0.62), 1500.0)
	_place(out, roar, _ms(12), 0.9)
	var crowd: PackedFloat32Array = _lowpass(
			_decay_noise_fast(_ms(220), 14002, 0.09, 0.28), 4200.0)
	_place(out, crowd, _ms(25), 0.65)
	return out


## A short low war drum; the event scheduler repeats it every 30 sim ticks.
static func _synth_clash_pulse() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(140)
	_place(out, _sweep(82.0, 36.0, _ms(135), 0.038, 1, 0.82), 0, 1.0)
	_place(out, _lowpass(_decay_noise_fast(_ms(10), 14101, 0.003, 0.32), 900.0), 0, 0.7)
	return out


## A quick noise whoosh with a rising tonal edge for joining soldiers.
static func _synth_merge_whoosh() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(140)
	var air: PackedFloat32Array = _lowpass(
			_decay_noise_fast(_ms(130), 14201, 0.045, 0.48), 2600.0)
	_place(out, air, 0, 0.85)
	_place(out, _sweep(280.0, 920.0, _ms(120), 0.045, 3, 0.24), 0, 1.0)
	return out


## Two low horn notes announce that a road fork is on the road.
static func _synth_fork_horn() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(340)
	_place(out, _note(196.0, 180, 0.075, 0.42, 0.28), 0, 1.0)
	_place(out, _note(293.66, 200, 0.09, 0.46, 0.32), _ms(110), 1.0)
	return out


## Bright three-note chime for the selected route.
static func _synth_route_chime() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(240)
	var freqs: Array[float] = [659.25, 880.0, 1318.51]
	for k: int in 3:
		_place(out, _note(freqs[k], 140 - 20 * k, 0.045, 0.30, 0.72), _ms(50 * k), 1.0)
	return out


## A fast cascade of high coin-like notes for bounty recruits.
static func _synth_bounty_coins() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(320)
	var freqs: Array[float] = [1046.5, 1318.51, 1567.98, 2093.0, 1567.98, 2093.0]
	for k: int in freqs.size():
		_place(out, _beep(freqs[k], 90, 0.022, 0.24), _ms(35 * k), 1.0)
	return out


## --- Incremental music job ---
## The three loop clips are 2 bars of 4/4 at 128 BPM = 8 beats = 82688
## samples; one beat is exactly 10336 samples, so every hit and the loop seam
## lands on an integer sample boundary. Instead of synthesising them in one
## boot-time burst (~130 ms native, a visible hitch on phones), a job fills
## them in MUSIC_CHUNK-sample slices per _process frame, all three layers
## advancing together. Phases per layer: FILL (place hits in the original
## order), PEAK, SCALE to 0.89, SOFTCLIP, ENCODE — each a full pass in
## slices. Every intermediate is stored as float32 exactly where the
## one-shot _loud() path stores it, so the encoded samples are identical.

func _start_music_job() -> void:
	if _music_job_active or music_ready:
		return
	var total: int = _ms(MUSIC_MS)
	_music_bufs.clear()
	_music_peaks.clear()
	_music_clip_peaks.clear()
	_music_ops.clear()
	_music_op_idx.clear()
	_music_src_cache.clear()
	_music_pcm.clear()
	for l: int in MUSIC_LAYER_ORDER.size():
		var buf := PackedFloat32Array()
		buf.resize(total)
		_music_bufs.append(buf)
		_music_peaks.append(0.0)
		_music_clip_peaks.append(0.0)
		var pcm := PackedByteArray()
		pcm.resize(total * 2)
		_music_pcm.append(pcm)
	_music_ops.append(_music_ops_drums())
	_music_ops.append(_music_ops_drive())
	_music_ops.append(_music_ops_brass())
	for l: int in MUSIC_LAYER_ORDER.size():
		_music_op_idx.append(0)
		_music_src_cache.append({})
	_music_job_phase = _MUSIC_FILL
	_music_job_pos = 0
	_music_job_active = true

## Completes the music job synchronously (tests). Deterministic: the samples
## are identical to the incremental path.
func finish_music_now() -> void:
	while _music_job_active:
		_music_step()

## Advances every layer by one MUSIC_CHUNK slice of the current phase.
func _music_step() -> void:
	if not _music_job_active:
		return
	var total: int = _music_bufs[0].size()
	var end: int = _music_job_pos + MUSIC_CHUNK
	match _music_job_phase:
		_MUSIC_FILL:
			for l: int in MUSIC_LAYER_ORDER.size():
				_music_fill_slice(l, end)
		_MUSIC_PEAK:
			for l: int in MUSIC_LAYER_ORDER.size():
				var buf: PackedFloat32Array = _music_bufs[l]
				var peak: float = _music_peaks[l]
				for i: int in range(_music_job_pos, mini(end, total)):
					peak = maxf(peak, absf(buf[i]))
				_music_peaks[l] = peak
		_MUSIC_SCALE:
			for l: int in MUSIC_LAYER_ORDER.size():
				var buf: PackedFloat32Array = _music_bufs[l]
				var peak: float = _music_peaks[l]
				var scale: float = 0.0
				if peak > 0.0:
					scale = 0.89 / peak
				for i: int in range(_music_job_pos, mini(end, total)):
					buf[i] *= scale
		_MUSIC_SOFTCLIP:
			var k: float = 1.0 / tanh(1.6)
			for l: int in MUSIC_LAYER_ORDER.size():
				var buf: PackedFloat32Array = _music_bufs[l]
				var peak: float = _music_clip_peaks[l]
				for i: int in range(_music_job_pos, mini(end, total)):
					var v: float = tanh(buf[i] * 1.6) * k
					buf[i] = v
					peak = maxf(peak, absf(v))
				_music_clip_peaks[l] = peak
		_MUSIC_ENCODE:
			for l: int in MUSIC_LAYER_ORDER.size():
				var peak: float = _music_clip_peaks[l]
				var gain: float = 0.949 / peak if peak > 0.949 else 1.0
				_music_encode_slice(l, _music_job_pos, mini(end, total), gain)
	_music_job_pos += MUSIC_CHUNK
	if _music_job_pos >= total:
		_music_job_pos = 0
		_music_job_phase += 1
		if _music_job_phase > _MUSIC_ENCODE:
			_finalize_music()

## Places every hit whose start falls before `end`, in original placement
## order (stops at the first hit not yet due, so overlaps sum identically).
func _music_fill_slice(l: int, end: int) -> void:
	var ops: Array = _music_ops[l]
	var buf: PackedFloat32Array = _music_bufs[l]
	var cache: Dictionary = _music_src_cache[l]
	var idx: int = _music_op_idx[l]
	while idx < ops.size():
		var op: Dictionary = ops[idx]
		var at: int = int(op["at"])
		if at >= end:
			break
		var key: String = String(op["src"])
		if not cache.has(key):
			cache[key] = _music_source(l, key)
		_place(buf, cache[key], at, 1.0)
		idx += 1
	_music_op_idx[l] = idx

## Encodes samples [from, to) of a layer buffer into its PCM accumulator
## (same rounding as _encode_pcm, so the bytes are identical).
func _music_encode_slice(l: int, from: int, to: int, gain: float) -> void:
	var buf: PackedFloat32Array = _music_bufs[l]
	var pcm: PackedByteArray = _music_pcm[l]
	for i: int in range(from, to):
		var x: float = clampf(buf[i] * gain, -1.0, 1.0) * 32767.0
		var v: int = int(x + (0.5 if x >= 0.0 else -0.5))
		v = clampi(v, -32768, 32767)
		pcm[i * 2] = v & 0xFF
		pcm[i * 2 + 1] = (v >> 8) & 0xFF

## Builds the three loop streams, creates the music players and fires a
## pending wave_start as soon as the clips exist.
func _finalize_music() -> void:
	for l: int in MUSIC_LAYER_ORDER.size():
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = SAMPLE_RATE
		wav.stereo = false
		wav.data = _music_pcm[l]
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = _music_pcm[l].size() / 2
		var player_name: String = MUSIC_LAYER_ORDER[l]
		_streams[MUSIC_LAYERS[player_name]] = wav
	_music_job_active = false
	music_ready = true
	_ensure_music_players()
	if _music_pending_start:
		_music_pending_start = false
		_start_music()

## Hit schedules (placement order == the one-shot synths' _place order).
## War-drum march: kick on 1 and 3, snare on 2 and 4 of both bars, and a
## descending tom fill over the last beat of bar 2.
static func _music_ops_drums() -> Array:
	var beat: int = _ms(MUSIC_MS) / MUSIC_BEATS
	var ops: Array = []
	for b: int in [0, 2, 4, 6]:
		ops.append({"at": b * beat, "src": "kick"})
	for b: int in [1, 3, 5]:
		ops.append({"at": b * beat, "src": "snare_noise"})
		ops.append({"at": b * beat, "src": "snare_body"})
	# Last beat of bar 2: snare on the beat, then three descending toms.
	ops.append({"at": 7 * beat, "src": "snare_noise"})
	ops.append({"at": 7 * beat, "src": "snare_body"})
	ops.append({"at": 7 * beat + beat / 4, "src": "tom0"})
	ops.append({"at": 7 * beat + beat / 2, "src": "tom1"})
	ops.append({"at": 7 * beat + 3 * beat / 4, "src": "tom2"})
	return ops

## Driving layer: 8th-note hi-hat ticks (accented on the beat) then the low
## pulsing bass on the root A1 = 55 Hz. Hats are placed before pulses exactly
## like the one-shot synth, so overlapping samples sum identically.
static func _music_ops_drive() -> Array:
	var eighth: int = _ms(MUSIC_MS) / (MUSIC_BEATS * 2)
	var ops: Array = []
	for i: int in 16:
		ops.append({"at": i * eighth, "src": "hat%d" % i})
	for i: int in 16:
		ops.append({"at": i * eighth, "src": "pulse"})
	return ops

static func _music_ops_brass() -> Array:
	var beat: int = _ms(MUSIC_MS) / MUSIC_BEATS
	var ops: Array = []
	for row: Array in _BRASS_RIFF:
		var dur: int = int(float(row[2]) * beat)
		ops.append({"at": int(float(row[0]) * beat),
				"src": "stab_%d_%d" % [int(float(row[1]) * 100.0), dur]})
	return ops

## Lazy source synthesis, cached per layer on first use (boot-synth budget:
## each frame only generates the sources its slice needs).
static func _music_source(l: int, key: String) -> PackedFloat32Array:
	match l:
		0:
			return _music_source_drums(key)
		1:
			return _music_source_drive(key)
	return _music_source_brass(key)

static func _music_source_drums(key: String) -> PackedFloat32Array:
	match key:
		"kick":
			return _sweep(150.0, 48.0, _ms(130), 0.032, 1, 0.95)
		"snare_noise":
			return _decay_noise(_ms(120), 31337, 0.03, 0.55)
		"snare_body":
			return _sweep(210.0, 170.0, _ms(70), 0.012, 1, 0.3)
	var tom_f0: Array[float] = [233.0, 196.0, 164.0]
	var k: int = clampi(key.substr(3).to_int(), 0, 2)
	return _sweep(tom_f0[k], tom_f0[k] * 0.6, _ms(100), 0.028, 1, 0.75)

static func _music_source_drive(key: String) -> PackedFloat32Array:
	if key == "pulse":
		var eighth: int = _ms(MUSIC_MS) / (MUSIC_BEATS * 2)
		var pulse: PackedFloat32Array = _saw_sweep(55.0, 55.0, eighth + 400, 0.07, 0.6)
		# The 240 Hz one-pole LPF settles in ~0.7 ms, far below the 234 ms pulse
		# spacing, so filtering the pulse once equals filtering the summed track.
		_lowpass_inplace(pulse, 240.0)
		return pulse
	var i: int = key.substr(3).to_int()
	var amp: float = 0.32 if i % 2 == 0 else 0.18
	var hat: PackedFloat32Array = _decay_noise(_ms(12), 4242 + i, 0.0025, amp)
	_lowpass_inplace(hat, 9500.0)
	return hat

## One brassy stab: square/saw blend, fast attack, decaying envelope with a
## linear release that reaches zero (no click at note end or the loop seam).
## The decay envelope uses a recurrence (env *= decay_step) instead of
## exp() per sample: decay_step^i == exp(-i / (SAMPLE_RATE * 0.11)) within
## float precision, and the boot-synth budget thanks us.
static func _brass_stab(freq: float, n: int, amp: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var att: int = maxi(1, _ms(7))
	var rel: int = maxi(2, _ms(18))
	var rel_last: int = rel - 1
	var phase: float = 0.0
	var decay_step: float = exp(-1.0 / (float(SAMPLE_RATE) * 0.11))
	var env: float = 1.0
	for i: int in n:
		phase += freq / float(SAMPLE_RATE)
		var frac: float = phase - floorf(phase)
		var saw: float = 2.0 * frac - 1.0
		var square: float = 1.0 if frac < 0.5 else -1.0
		var e: float = env
		env *= decay_step
		if i < att:
			e *= float(i) / float(att)
		var j: int = i - (n - rel)
		if j >= 0:
			e *= float(rel_last - j) / float(rel_last)
		out[i] = (saw * 0.6 + square * 0.4) * e * amp
	_lowpass_inplace(out, 1700.0)
	return out

## Heroic stab riff in A minor pentatonic (A C D E G), short notes; the last
## beat is a rest so the loop seam stays clean. [start beat, freq, len beats]
const _BRASS_RIFF: Array = [
	[0.0, 440.00, 0.75], [1.0, 329.63, 0.25], [1.25, 392.00, 0.25],
	[1.5, 440.00, 0.5], [2.5, 523.25, 0.5], [3.0, 440.00, 0.25],
	[3.25, 392.00, 0.25], [3.5, 329.63, 0.5], [4.5, 440.00, 0.5],
	[5.0, 587.33, 0.5], [5.5, 523.25, 0.25], [5.75, 440.00, 0.25],
	[6.0, 392.00, 0.75],
]

static func _music_source_brass(key: String) -> PackedFloat32Array:
	# key format: "stab_<freq*100>_<dur samples>"; repeated (freq, dur) stabs
	# are synthesised once per layer by the job's source cache.
	var parts: PackedStringArray = key.split("_")
	var freq: float = float(parts[1].to_int()) / 100.0
	var dur: int = parts[2].to_int()
	return _brass_stab(freq, dur, 0.55)