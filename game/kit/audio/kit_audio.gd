class_name KitAudio extends Node
## Procedural toy sound for the shell and the new modes (ADR-0024, docs/contracts/modes.md
## "Kit: audio"). Every clip is 16-bit mono PCM in an AudioStreamWAV: no files, no generator
## threads. Clips and the three music layers are built once per process, a few milliseconds per
## frame, and cached in static state so a scene change never rebuilds them. play() only ever
## starts a cached stream: a clip that is not built yet is skipped, never synthesised on the
## frame of the event.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 8
## Per-frame synthesis allowance. One unit of work always runs, so a slow device still finishes.
const BUILD_BUDGET_USEC: int = 2500
const PROFILE_PATH: String = "res://kit/profile.gd"
const SHARED_NAME: String = "KitAudioShared"

## Build order: what a thumb can reach first (menu sounds) is ready first, stingers last.
const CLIPS: Array[String] = [
	"tap", "confirm", "back", "tick", "step", "shot", "hit", "pop", "gate_good", "gate_bad",
	"plant", "whistle", "pickup", "horn", "alarm", "deliver", "medal", "win", "lose",
]
## Longest a clip may be, in msec. A test holds every clip to its cap.
const CAP_MS: Dictionary = {
	"tap": 90, "confirm": 260, "back": 240, "tick": 40, "step": 70, "shot": 110, "hit": 120,
	"pop": 110, "gate_good": 420, "gate_bad": 320, "plant": 200, "whistle": 420, "pickup": 230,
	"horn": 900, "alarm": 340, "deliver": 700, "medal": 600, "win": 1500, "lose": 1400,
}
## Every clip has a cooldown: two copies of one clip on the same instant only add 6 dB of mud,
## and forty sticks shooting on one tick must not machine-gun the ear.
const COOLDOWN_MS: Dictionary = {
	"tap": 40, "confirm": 80, "back": 80, "tick": 30, "step": 90, "shot": 55, "hit": 60,
	"pop": 60, "gate_good": 110, "gate_bad": 110, "plant": 90, "whistle": 200, "pickup": 50,
	"horn": 400, "alarm": 320, "deliver": 150, "medal": 180, "win": 800, "lose": 800,
}
## Peak of the encoded clip, 0..1. Well under full scale on purpose: the Master limiter adds
## 3 dB on native builds and web sample playback has no limiter at all, so headroom is the only
## thing that keeps eight voices from clipping there. Held tones (whistle, alarm, horn, buzz)
## get lower peaks than plucks and thuds because a held tone of the same peak is far louder.
const PEAK: Dictionary = {
	"tap": 0.42, "confirm": 0.46, "back": 0.40, "tick": 0.22, "step": 0.26, "shot": 0.34,
	"hit": 0.48, "pop": 0.46, "gate_good": 0.50, "gate_bad": 0.36, "plant": 0.56,
	"whistle": 0.20, "pickup": 0.30, "horn": 0.36, "alarm": 0.20, "deliver": 0.50,
	"medal": 0.46, "win": 0.56, "lose": 0.36,
}
## Clips that repeat many times a second get a little pitch spread so they sound like a crowd.
const JITTERED: Dictionary = {"step": true, "shot": true, "hit": true, "pop": true}

## Music: 8 bars of 4/4. One 16th is 2756 samples, so a beat is 11024 samples (120.01 BPM) and
## the loop is 352768 samples (15.998 s); every note and the loop seam sit on whole samples.
const MUSIC_STEP: int = 2756
const MUSIC_STEPS: int = 128
const MUSIC_LAYERS: Array[String] = ["music_bed", "music_pluck", "music_drive"]
const MUSIC_LAYER_PEAK: float = 0.5
## Layer volume at full gain. Together they stay about 10 dB under a typical clip.
const MUSIC_LAYER_DB: Array[float] = [-9.0, -8.0, -10.0]
const MUSIC_GLIDE_S: float = 0.6
const _FILL: int = 0
const _SCAN: int = 1
const _ENCODE: int = 2
const _SLICE: int = 4096

## Lead line as [step, midi note] pairs over the 128 steps: C major pentatonic over
## C, Am, F, G (two bars each), so any note agrees with any layer.
const MELODY: PackedInt32Array = [
	0, 76, 3, 79, 6, 81, 8, 79, 12, 76, 14, 74,
	16, 72, 19, 76, 22, 79, 26, 76, 28, 74,
	32, 76, 35, 81, 38, 84, 40, 81, 44, 79, 46, 76,
	48, 69, 51, 72, 54, 76, 58, 74, 60, 72,
	64, 81, 67, 84, 70, 81, 72, 77, 76, 81, 78, 79,
	80, 77, 83, 81, 86, 84, 90, 81, 92, 79,
	96, 74, 99, 79, 102, 83, 104, 86, 108, 83, 110, 79,
	112, 81, 114, 79, 116, 76, 118, 74, 120, 79, 126, 74,
]
## Per two-bar chord (C, Am, F, G), four midi notes: bass root, bass fifth, and the two notes
## of the off-beat dyad. Flat on purpose: a const Array[PackedInt32Array] built from nested
## literals comes out zero-filled in Godot 4.7, which put the bass at 8 Hz.
const CHORDS: PackedInt32Array = [
	48, 55, 64, 67,
	45, 52, 60, 64,
	53, 60, 65, 69,
	55, 62, 62, 67,
]

static var _streams: Dictionary = {}
static var _build_index: int = 0
static var _build_usec: Dictionary = {}
static var _max_unit_usec: int = 0
static var _clip_buf: PackedFloat32Array = PackedFloat32Array()
static var _clip_open: bool = false
static var _ring_deferred: bool = false
static var _ring_queue: Array[Array] = []
static var _music_ready: bool = false
static var _job_layer: int = 0
static var _job_phase: int = _FILL
static var _job_pos: int = 0
static var _job_peak: float = 0.0
static var _job_ops: Array[Array] = []
static var _job_sources: Dictionary = {}
static var _job_buf: PackedFloat32Array = PackedFloat32Array()
static var _job_pcm: PackedByteArray = PackedByteArray()
static var _sound_enabled: bool = true
static var _music_enabled: bool = true
static var _shared: KitAudio = null

## Target music intensity, 0..1. Layers glide toward it; set it as often as you like.
var intensity: float = 0.0
## True from start_music() until the fade after stop_music() has finished.
var music_playing: bool = false
## Test and debug hooks: how often each clip was accepted, and the last one.
var play_counts: Dictionary = {}
var last_sound: String = ""

var _players: Array[AudioStreamPlayer] = []
var _music_players: Array[AudioStreamPlayer] = []
var _last_ms: Dictionary = {}
var _next_voice: int = 0
var _jitter_state: int = 0x51C0FFEE
var _music_wanted: bool = false
var _layer_gain: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])


## One instance under the tree root that survives scene changes, so the music does not restart
## between the shell and a mode. A scene may also add its own KitAudio child; the clip cache is
## shared either way.
static func shared() -> KitAudio:
	if _shared != null and is_instance_valid(_shared):
		return _shared
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var audio: KitAudio = KitAudio.new()
	audio.name = SHARED_NAME
	_shared = audio
	if tree != null:
		# Deferred: the first caller is usually inside _ready, when the root is still
		# busy adding children.
		tree.root.add_child.call_deferred(audio)
	return audio


func _init() -> void:
	# Menu taps must sound while the tree is paused (pause sheet, result card).
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_ensure_players()
	_ensure_master_limiter()
	sync_profile()


func _process(delta: float) -> void:
	if not all_ready():
		build_step(BUILD_BUDGET_USEC)
	_update_music(delta)


## Plays a clip. Returns true when it was accepted; false when the name is unknown, the clip is
## not built yet, sound is off, or the clip is inside its cooldown. Never synthesises.
func play(clip: String, pitch: float = 1.0) -> bool:
	return play_at_ms(clip, Time.get_ticks_msec(), pitch)


## play() with an explicit clock, so cooldowns can be tested without waiting.
func play_at_ms(clip: String, now_ms: int, pitch: float = 1.0) -> bool:
	if not _sound_enabled:
		return false
	var stream: AudioStreamWAV = _streams.get(clip) as AudioStreamWAV
	if stream == null or not CAP_MS.has(clip):
		return false
	if _last_ms.has(clip) and now_ms - int(_last_ms[clip]) < int(COOLDOWN_MS[clip]):
		return false
	_last_ms[clip] = now_ms
	play_counts[clip] = int(play_counts.get(clip, 0)) + 1
	last_sound = clip
	_ensure_players()
	var voice: AudioStreamPlayer = _pick_voice()
	voice.stream = stream
	var scale: float = clampf(pitch, 0.25, 4.0)
	if JITTERED.has(clip):
		scale *= 0.94 + _next_jitter() * 0.12
	voice.pitch_scale = scale
	if is_inside_tree():
		voice.play()
	return true


## Pitch factor for n semitones, for combos: play("gate_good", KitAudio.semitones(streak)).
static func semitones(n: float) -> float:
	return pow(2.0, n / 12.0)


## Asks for the music bed. It starts on the first frame the layers are built and music is on.
func start_music() -> void:
	_music_wanted = true


## Fades the bed out and stops it.
func stop_music() -> void:
	_music_wanted = false


## 0 plays the drum and bass bed alone, about 0.45 has the marimba lead fully in, 0.9 and up
## adds the shaker and glockenspiel drive.
func set_intensity(value: float) -> void:
	intensity = clampf(value, 0.0, 1.0)


## Linear gain 0..1 of a layer at an intensity (also used by dev_render for its mixes).
static func layer_gain(layer: int, value: float) -> float:
	match layer:
		0:
			return 1.0
		1:
			return smoothstep(0.10, 0.45, value)
		_:
			return smoothstep(0.55, 0.90, value)


## The shell's sound toggle calls this (and saves the choice through KitProfile itself).
## Static on purpose: one switch for every KitAudio in the process.
static func set_sound_enabled(on: bool) -> void:
	_sound_enabled = on


static func set_music_enabled(on: bool) -> void:
	_music_enabled = on


static func sound_enabled() -> bool:
	return _sound_enabled


static func music_enabled() -> bool:
	return _music_enabled


## Re-reads sound_on / music_on from KitProfile. Runs on _ready; call it again after anything
## other than the two setters above changed the profile.
static func sync_profile() -> void:
	var script: Script = null
	if ResourceLoader.exists(PROFILE_PATH):
		script = load(PROFILE_PATH) as Script
	_sound_enabled = profile_flag(script, "sound_on", _sound_enabled)
	_music_enabled = profile_flag(script, "music_on", _music_enabled)


## Reads a boolean from the profile script without naming KitProfile, so this file parses and
## works before profile.gd exists. Handles a static method and a RefCounted instance method;
## anything else keeps the fallback.
static func profile_flag(script: Script, method: String, fallback: bool) -> bool:
	if script == null:
		return fallback
	for info: Dictionary in script.get_script_method_list():
		if String(info.get("name", "")) != method:
			continue
		var value: Variant = null
		if (int(info.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			value = script.call(method)
		elif script.can_instantiate() and ClassDB.is_parent_class(script.get_instance_base_type(), "RefCounted"):
			var holder: Object = script.call("new")
			value = holder.call(method)
		return bool(value) if value is bool else fallback
	return fallback


static func clip_names() -> Array[String]:
	return CLIPS.duplicate()


## The cached stream, or null while it is not built (or the name is unknown).
static func stream_for(clip: String) -> AudioStreamWAV:
	return _streams.get(clip) as AudioStreamWAV


static func sfx_ready() -> bool:
	return _build_index >= CLIPS.size()


static func music_ready() -> bool:
	return _music_ready


static func all_ready() -> bool:
	return sfx_ready() and _music_ready


## Native usec spent synthesising each clip and layer (dev_render prints it).
static func build_report() -> Dictionary:
	return _build_usec.duplicate()


## The longest single unit of build work so far, in usec: the worst a frame was held up.
static func max_unit_usec() -> int:
	return _max_unit_usec


## Does build work for about budget_usec (always at least one unit). Returns true once every
## clip and music layer exists. _process calls it; a loading screen may call it harder.
static func build_step(budget_usec: int) -> bool:
	var start: int = Time.get_ticks_usec()
	while not all_ready():
		var unit_start: int = Time.get_ticks_usec()
		if not sfx_ready():
			var clip: String = CLIPS[_build_index]
			_clip_unit(clip)
			_build_usec[clip] = int(_build_usec.get(clip, 0)) + Time.get_ticks_usec() - unit_start
		else:
			var layer: String = MUSIC_LAYERS[_job_layer]
			_music_unit()
			_build_usec[layer] = int(_build_usec.get(layer, 0)) + Time.get_ticks_usec() - unit_start
		var now: int = Time.get_ticks_usec()
		_max_unit_usec = maxi(_max_unit_usec, now - unit_start)
		if now - start >= budget_usec:
			break
	return all_ready()


## One piece of a clip: lay it out (tones and noise are made here, bell and mallet partials are
## queued), then one queued partial per unit, then fade the last 3 ms and encode.
static func _clip_unit(clip: String) -> void:
	if not _clip_open:
		_ring_queue.clear()
		_ring_deferred = true
		_clip_buf = _synth(clip)
		_ring_deferred = false
		_clip_open = true
	elif not _ring_queue.is_empty():
		var op: Array = _ring_queue.pop_back()
		var dst: PackedFloat32Array = op[0]
		_ring(dst, int(op[1]), float(op[2]), float(op[3]), float(op[4]), float(op[5]), float(op[6]))
	else:
		_streams[clip] = _to_stream(_release(_clip_buf, 3.0), float(PEAK[clip]), false)
		_clip_buf = PackedFloat32Array()
		_clip_open = false
		_build_index += 1


## Finishes the whole build on the spot (tests, dev tools, a loading screen).
static func build_all_now() -> void:
	while not build_step(1000000):
		pass


## Drops every cached stream so the next build starts from nothing (tests only).
static func reset_build() -> void:
	_streams.clear()
	_build_usec.clear()
	_max_unit_usec = 0
	_build_index = 0
	_clip_open = false
	_ring_deferred = false
	_ring_queue.clear()
	_clip_buf = PackedFloat32Array()
	_music_ready = false
	_job_layer = 0
	_job_phase = _FILL
	_job_pos = 0
	_job_ops.clear()
	_job_sources.clear()
	_job_buf = PackedFloat32Array()
	_job_pcm = PackedByteArray()


func _ensure_players() -> void:
	for i: int in range(_players.size(), POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_players.append(player)
	for i: int in range(_music_players.size(), MUSIC_LAYERS.size()):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "Music%d" % i
		player.volume_db = -60.0
		add_child(player)
		_music_players.append(player)


## A free voice if there is one, else the next in rotation (the oldest sound is cut short).
func _pick_voice() -> AudioStreamPlayer:
	for i: int in POOL_SIZE:
		var candidate: AudioStreamPlayer = _players[(_next_voice + i) % POOL_SIZE]
		if not candidate.playing:
			_next_voice = (_next_voice + i + 1) % POOL_SIZE
			return candidate
	var voice: AudioStreamPlayer = _players[_next_voice]
	_next_voice = (_next_voice + 1) % POOL_SIZE
	return voice


## Deterministic jitter in [0, 1): engine RNG would make two runs of one replay sound different.
func _next_jitter() -> float:
	_jitter_state = (_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF
	return float((_jitter_state >> 9) & 0xFFFF) / 65536.0


## The same limiter BattleAudio installs (ADR-0018), added only if no limiter is there yet, so the
## Master bus ends up identical whichever of the two runs first.
static func _ensure_master_limiter() -> void:
	for i: int in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.pre_gain_db = 3.0
	limiter.ceiling_db = -0.3
	AudioServer.add_bus_effect(0, limiter)


func _update_music(delta: float) -> void:
	var want: bool = _music_wanted and _music_enabled
	if want and not music_playing and _music_ready:
		_ensure_players()
		for i: int in MUSIC_LAYERS.size():
			_layer_gain[i] = 0.0
			_music_players[i].stream = _streams[MUSIC_LAYERS[i]]
			_music_players[i].volume_db = -60.0
			# All three start on one frame so the layers stay sample-aligned.
			if is_inside_tree():
				_music_players[i].play()
		music_playing = true
	if not music_playing:
		return
	var t: float = clampf(delta / MUSIC_GLIDE_S, 0.0, 1.0)
	var loudest: float = 0.0
	for i: int in MUSIC_LAYERS.size():
		var target: float = layer_gain(i, intensity) if want else 0.0
		_layer_gain[i] = move_toward(lerpf(_layer_gain[i], target, t), target, 0.002)
		loudest = maxf(loudest, _layer_gain[i])
		_music_players[i].volume_db = MUSIC_LAYER_DB[i] + linear_to_db(maxf(_layer_gain[i], 0.001))
	if not want and loudest <= 0.001:
		for player: AudioStreamPlayer in _music_players:
			player.stop()
		music_playing = false


# --- Encoding -------------------------------------------------------------------------------

## Scales to the wanted peak and packs signed 16-bit little-endian PCM.
static func _to_stream(samples: PackedFloat32Array, peak: float, loop: bool) -> AudioStreamWAV:
	var found: float = 0.0
	for i: int in samples.size():
		found = maxf(found, absf(samples[i]))
	var gain: float = peak / found if found > 0.0 else 0.0
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(samples.size() * 2)
	_encode(samples, pcm, 0, samples.size(), gain)
	return _wrap(pcm, loop)


static func _encode(samples: PackedFloat32Array, pcm: PackedByteArray, from: int, to: int, gain: float) -> void:
	for i: int in range(from, to):
		var x: float = clampf(samples[i] * gain, -1.0, 1.0) * 32767.0
		var v: int = int(x + (0.5 if x >= 0.0 else -0.5))
		pcm[i * 2] = v & 0xFF
		pcm[i * 2 + 1] = (v >> 8) & 0xFF


static func _wrap(pcm: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = pcm.size() / 2
	return wav


# --- Building blocks ------------------------------------------------------------------------

static func _n(ms: float) -> int:
	return maxi(1, int(roundf(ms * float(SAMPLE_RATE) / 1000.0)))


static func _buf(ms: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(_n(ms))
	return out


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## Adds src into dst at a sample offset. wrap folds the tail back to the start (loop seams).
static func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, gain: float, wrap: bool = false) -> void:
	var size: int = dst.size()
	for i: int in src.size():
		var j: int = at + i
		if j >= size:
			if not wrap:
				break
			j -= size
		dst[j] += src[i] * gain


## A sine gliding f0 to f1 (exponentially, the way pitch is heard) with a linear attack and an
## exponential decay; decay_s <= 0 holds the level. h2 and h3 add the 2nd and 3rd harmonics:
## enough to turn a sine hollow or brassy without aliasing at this sample rate.
static func _tone(f0: float, f1: float, ms: float, decay_s: float, attack_ms: float,
		h2: float = 0.0, h3: float = 0.0) -> PackedFloat32Array:
	var n: int = _n(ms)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var attack: int = _n(attack_ms)
	var w: float = TAU * f0 / float(SAMPLE_RATE)
	var ratio: float = pow(f1 / f0, 1.0 / float(maxi(n - 1, 1)))
	var env_step: float = exp(-1.0 / (float(SAMPLE_RATE) * decay_s)) if decay_s > 0.0 else 1.0
	var env: float = 1.0
	var phase: float = 0.0
	for i: int in n:
		var s: float = sin(phase)
		if h2 != 0.0:
			s += h2 * sin(2.0 * phase)
		if h3 != 0.0:
			s += h3 * sin(3.0 * phase)
		out[i] = s * env * (float(i) / float(attack) if i < attack else 1.0)
		phase += w
		w *= ratio
		env *= env_step
	return out


## Linear fade over the last ms, so a clip or a held note never ends on a click.
static func _release(x: PackedFloat32Array, ms: float) -> PackedFloat32Array:
	var n: int = mini(_n(ms), x.size())
	var first: int = x.size() - n
	for i: int in n:
		x[first + i] *= 1.0 - float(i + 1) / float(n)
	return x


## Adds one decaying sine partial straight into dst, as a two-term recurrence (no sin() per
## sample, no temporary buffer). While a clip is being built the call is only queued, and
## build_step runs one queued partial per unit: the win stinger is twenty of these, and done in
## one go it would hold a frame for 15 ms on a desktop and several frames on a phone.
static func _ring(dst: PackedFloat32Array, at: int, freq: float, ms: float, decay_s: float,
		attack_ms: float, gain: float) -> void:
	if _ring_deferred:
		_ring_queue.append([dst, at, freq, ms, decay_s, attack_ms, gain])
		return
	var n: int = mini(_n(ms), dst.size() - at)
	var attack: int = mini(_n(attack_ms), n)
	var w: float = TAU * freq / float(SAMPLE_RATE)
	var r: float = exp(-1.0 / (float(SAMPLE_RATE) * decay_s))
	var k: float = 2.0 * r * cos(w)
	var r2: float = r * r
	var y1: float = 0.0
	var y2: float = -sin(w) / r
	var ramp: float = gain / float(attack)
	for i: int in attack:
		dst[at + i] += y1 * ramp * float(i)
		var y: float = k * y1 - r2 * y2
		y2 = y1
		y1 = y
	for i: int in range(at + attack, at + n):
		dst[i] += y1 * gain
		var y: float = k * y1 - r2 * y2
		y2 = y1
		y1 = y


## Marimba bar: the fundamental, plus the bar's own overtone two octaves up that dies fast
## (that overtone is what makes it read as a mallet on wood rather than a beep).
static func _add_mallet(dst: PackedFloat32Array, at_ms: float, freq: float, ms: float,
		decay_s: float, bright: float, gain: float) -> void:
	var at: int = _n(at_ms) if at_ms > 0.0 else 0
	_ring(dst, at, freq, ms, decay_s, 1.5, gain)
	if freq * 4.0 < 9000.0:
		_ring(dst, at, freq * 4.0, minf(ms, 90.0), decay_s * 0.22, 1.0, gain * 0.38 * bright)
	if freq * 9.2 < 9000.0:
		_ring(dst, at, freq * 9.2, minf(ms, 30.0), 0.004, 0.5, gain * 0.12 * bright)


## Glockenspiel bar: inharmonic overtones (2.76 and 5.4 times the pitch) give the bright ring.
static func _add_bell(dst: PackedFloat32Array, at_ms: float, freq: float, ms: float,
		decay_s: float, gain: float) -> void:
	var at: int = _n(at_ms) if at_ms > 0.0 else 0
	_ring(dst, at, freq, ms, decay_s, 1.0, gain)
	if freq * 2.76 < 10000.0:
		# Past six time constants the overtone is 50 dB down: not worth synthesising.
		_ring(dst, at, freq * 2.76, minf(ms, decay_s * 2700.0), decay_s * 0.45, 1.0, gain * 0.28)
	if freq * 5.4 < 10000.0:
		_ring(dst, at, freq * 5.4, minf(ms, 120.0), decay_s * 0.2, 0.5, gain * 0.12)


## Decaying noise from an LCG (engine RNG would differ between runs), low-passed at lp_hz.
## high keeps what the low-pass removed instead: the hiss of a shaker rather than a thump.
static func _burst(ms: float, noise_seed: int, decay_s: float, lp_hz: float, high: bool = false) -> PackedFloat32Array:
	var n: int = _n(ms)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var s: int = noise_seed & 0x7FFFFFFF
	var w: float = TAU * lp_hz / float(SAMPLE_RATE)
	var alpha: float = w / (1.0 + w)
	var env_step: float = exp(-1.0 / (float(SAMPLE_RATE) * decay_s))
	var env: float = 1.0
	var y: float = 0.0
	for i: int in n:
		s = (s * 1103515245 + 12345) & 0x7FFFFFFF
		var x: float = float((s >> 16) & 0x7FFF) / 16383.5 - 1.0
		y += alpha * (x - y)
		out[i] = (x - y if high else y) * env
		env *= env_step
	# Four samples of ramp: the burst still reads as an instant knock but starts from zero.
	for i: int in mini(4, n):
		out[i] *= float(i) / 4.0
	return out


## A blown note: a saw (every harmonic, like a reed or lips) rounded off by a two-pole low-pass
## in the same pass, with a slow attack so it sounds blown rather than switched on. f0 to f1
## bends the pitch; cutoff_hz sets how mellow it is.
static func _reed(f0: float, f1: float, ms: float, attack_ms: float, release_ms: float,
		cutoff_hz: float) -> PackedFloat32Array:
	var n: int = _n(ms)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	var step: float = f0 / float(SAMPLE_RATE)
	var ratio: float = pow(f1 / f0, 1.0 / float(maxi(n - 1, 1)))
	var w: float = TAU * cutoff_hz / float(SAMPLE_RATE)
	var alpha: float = w / (1.0 + w)
	var phase: float = 0.5
	var y1: float = 0.0
	var y2: float = 0.0
	for i: int in n:
		phase += step
		if phase >= 1.0:
			phase -= 1.0
		step *= ratio
		y1 += alpha * (2.0 * phase - 1.0 - y1)
		y2 += alpha * (y1 - y2)
		out[i] = y2
	var attack: int = mini(_n(attack_ms), n)
	for i: int in attack:
		out[i] *= float(i) / float(attack)
	return _release(out, release_ms)


# --- Clips ----------------------------------------------------------------------------------

static func _synth(clip: String) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	match clip:
		"tap":
			# One short marimba pluck.
			out = _buf(75.0)
			_add_mallet(out, 0.0, 880.0, 75.0, 0.016, 0.7, 1.0)
		"confirm":
			# Two plucks rising a fourth: "yes".
			out = _buf(245.0)
			_add_mallet(out, 0.0, 784.0, 120.0, 0.032, 0.7, 0.85)
			_add_mallet(out, 72.0, 1046.5, 170.0, 0.045, 0.8, 1.0)
		"back":
			# The same gesture falling a fifth and duller: "never mind".
			out = _buf(225.0)
			_add_mallet(out, 0.0, 784.0, 100.0, 0.028, 0.25, 0.9)
			_add_mallet(out, 68.0, 523.3, 155.0, 0.042, 0.25, 1.0)
		"tick":
			out = _tone(2100.0, 1700.0, 28.0, 0.004, 0.3)
		"step":
			# Woodblock: two short resonances and a knock of noise.
			out = _tone(640.0, 580.0, 58.0, 0.007, 0.5)
			_mix(out, _tone(1650.0, 1650.0, 30.0, 0.004, 0.3), 0, 0.35)
			_mix(out, _burst(10.0, 4101, 0.002, 2500.0), 0, 0.5)
		"shot":
			# Pew: a quick fall of nearly two octaves.
			out = _tone(1750.0, 520.0, 92.0, 0.026, 1.0, 0.15)
			_mix(out, _burst(6.0, 4202, 0.0015, 5000.0), 0, 0.3)
		"hit":
			# Thud: a low body and a muffled slap, no ring.
			out = _tone(310.0, 120.0, 105.0, 0.022, 1.0)
			_mix(out, _burst(45.0, 4303, 0.009, 900.0), 0, 1.4)
		"pop":
			# Cartoon pop: the pitch jumps up two octaves in a blink.
			out = _tone(380.0, 1500.0, 85.0, 0.015, 1.5, 0.1)
			_mix(out, _burst(6.0, 4404, 0.0012, 4000.0), 0, 0.4)
		"gate_good":
			# Bright chime: a third, then the fifth and octave above it.
			out = _buf(400.0)
			_add_bell(out, 0.0, 1046.5, 300.0, 0.09, 1.0)
			_add_bell(out, 0.0, 1318.5, 300.0, 0.09, 0.6)
			_add_bell(out, 95.0, 1568.0, 300.0, 0.11, 1.0)
			_add_bell(out, 95.0, 2093.0, 300.0, 0.09, 0.45)
		"gate_bad":
			# Sour buzz: two reedy tones a semitone apart beat against each other and sag.
			out = _reed(261.6, 233.1, 285.0, 6.0, 90.0, 2400.0)
			_mix(out, _reed(277.2, 247.0, 285.0, 6.0, 90.0, 2400.0), 0, 1.0)
		"plant":
			# Stake into soil: a deep thump, a wooden knock on top, a puff of dirt.
			out = _tone(240.0, 95.0, 175.0, 0.032, 1.0)
			_mix(out, _tone(470.0, 400.0, 60.0, 0.010, 0.5), 0, 0.9)
			_mix(out, _burst(80.0, 4505, 0.018, 1600.0), 0, 1.6)
		"whistle":
			# Two-tone whistle, low then high, each note scooping up with a breath of air.
			out = _buf(385.0)
			_mix(out, _release(_tone(1820.0, 2000.0, 135.0, 0.0, 12.0), 30.0), 0, 1.0)
			_mix(out, _release(_tone(2420.0, 2640.0, 215.0, 0.0, 12.0), 80.0), _n(160.0), 1.0)
			_mix(out, _burst(120.0, 4606, 0.05, 2500.0, true), 0, 0.10)
			_mix(out, _burst(200.0, 4707, 0.07, 2500.0, true), _n(160.0), 0.10)
		"pickup":
			# Coin: two very high hollow blips, a fourth apart.
			out = _buf(215.0)
			_mix(out, _tone(1975.5, 1975.5, 55.0, 0.030, 1.0, 0.0, 0.22), 0, 0.9)
			_mix(out, _tone(2637.0, 2637.0, 160.0, 0.045, 1.0, 0.0, 0.22), _n(52.0), 1.0)
		"horn":
			# Wave horn: a short pickup note, then a long one a fourth higher.
			out = _buf(820.0)
			_mix(out, _reed(293.7, 293.7, 170.0, 30.0, 40.0, 1500.0), 0, 0.8)
			_mix(out, _reed(392.0, 392.0, 640.0, 45.0, 180.0, 1500.0), _n(175.0), 1.0)
			# The octave below is a hair sharp: the slow beat against the top note is the
			# only movement a held synthetic note has.
			_mix(out, _reed(196.7, 196.7, 640.0, 45.0, 180.0, 1500.0), _n(175.0), 0.35)
		"alarm":
			# High-low pulse; the mode repeats it while the danger lasts.
			out = _buf(310.0)
			_mix(out, _release(_tone(987.8, 987.8, 140.0, 0.0, 5.0, 0.0, 0.3), 25.0), 0, 1.0)
			_mix(out, _release(_tone(740.0, 740.0, 150.0, 0.0, 5.0, 0.0, 0.3), 35.0), _n(155.0), 1.0)
		"deliver":
			# Four plucks up the major chord with a sparkle on the last.
			out = _buf(670.0)
			var steps: Array[float] = [523.3, 659.3, 784.0, 1046.5]
			for i: int in steps.size():
				_add_mallet(out, 85.0 * float(i), steps[i], 280.0, 0.06, 0.8, 0.8 + 0.07 * float(i))
			_add_bell(out, 255.0, 2093.0, 400.0, 0.11, 0.4)
		"medal":
			# One clean ding with its octave.
			out = _buf(550.0)
			_add_bell(out, 0.0, 1318.5, 550.0, 0.16, 1.0)
			_add_bell(out, 0.0, 2637.0, 300.0, 0.08, 0.3)
		"win":
			# Arpeggio up, then the whole chord rings with a late sparkle.
			out = _buf(1350.0)
			var rise: Array[float] = [523.3, 659.3, 784.0]
			for i: int in rise.size():
				_add_mallet(out, 90.0 * float(i), rise[i], 240.0, 0.055, 0.8, 0.8)
			for chord: float in [1046.5, 1318.5, 1568.0]:
				_add_bell(out, 270.0, chord, 1050.0, 0.28, 0.6)
			_add_mallet(out, 270.0, 523.3, 600.0, 0.14, 0.6, 0.7)
			_add_bell(out, 450.0, 2093.0, 600.0, 0.16, 0.3)
			_add_bell(out, 540.0, 3136.0, 500.0, 0.14, 0.2)
		"lose":
			# Three mellow notes stepping down a minor chord, the last one sagging.
			out = _buf(1250.0)
			_mix(out, _reed(392.0, 385.0, 270.0, 15.0, 80.0, 900.0), 0, 0.9)
			_mix(out, _reed(311.1, 305.0, 270.0, 15.0, 80.0, 900.0), _n(285.0), 0.9)
			_mix(out, _reed(261.6, 233.1, 660.0, 15.0, 380.0, 900.0), _n(570.0), 1.0)
	return out


# --- Music ----------------------------------------------------------------------------------

## Every note of a layer as [step, source key, gain], in placement order.
static func _music_ops(layer: int) -> Array[Array]:
	var ops: Array[Array] = []
	match layer:
		0:
			# Bed: soft kick on 1 and 3, brush on 2 and 4, a marimba bass and an off-beat dyad.
			for bar: int in 8:
				var base: int = bar * 16
				var chord: int = (bar / 2) * 4
				ops.append([base, "k", 1.0])
				ops.append([base + 8, "k", 0.9])
				if bar % 2 == 1:
					ops.append([base + 11, "k", 0.55])
				ops.append([base + 4, "r", 0.5])
				ops.append([base + 12, "r", 0.6])
				ops.append([base, "b%d" % CHORDS[chord], 0.9])
				ops.append([base + 6, "b%d" % CHORDS[chord + 1], 0.55])
				ops.append([base + 10, "b%d" % CHORDS[chord], 0.65])
				for dyad: int in [CHORDS[chord + 2], CHORDS[chord + 3]]:
					ops.append([base + 6, "m%d" % dyad, 0.28])
					ops.append([base + 12, "m%d" % dyad, 0.42])
		1:
			for i: int in range(0, MELODY.size(), 2):
				var accent: float = 1.0 if MELODY[i] % 8 == 0 else 0.75
				ops.append([MELODY[i], "m%d" % MELODY[i + 1], accent])
		_:
			# Drive: shaker in 8ths with a ghost 16th, a woodblock clave, glockenspiel answers
			# high above the lead, and two toms that turn the loop around.
			for bar: int in 8:
				var base: int = bar * 16
				var chord: int = (bar / 2) * 4
				for eighth: int in 8:
					ops.append([base + eighth * 2, "s", 0.9 if eighth % 2 == 1 else 0.5])
				ops.append([base + 7, "s", 0.3])
				ops.append([base + 15, "s", 0.3])
				if bar % 2 == 0:
					for hit: int in [3, 6, 12]:
						ops.append([base + hit, "w", 0.6])
					ops.append([base, "g%d" % (CHORDS[chord + 3] + 24), 0.5])
				else:
					for hit: int in [4, 10]:
						ops.append([base + hit, "w", 0.6])
					ops.append([base + 8, "g%d" % (CHORDS[chord + 2] + 24), 0.4])
					ops.append([base + 10, "g%d" % (CHORDS[chord + 3] + 24), 0.4])
			ops.append([124, "t250", 0.5])
			ops.append([126, "t190", 0.55])
	return ops


## One instrument hit for the music, by key: a letter and, for pitched ones, a midi note or Hz.
static func _music_source(key: String) -> PackedFloat32Array:
	var value: int = int(key.substr(1))
	match key.substr(0, 1):
		"k":
			# Phone speakers lose the low body, so a short knock an octave up marks the beat.
			var kick: PackedFloat32Array = _tone(170.0, 62.0, 130.0, 0.035, 1.5)
			_mix(kick, _tone(360.0, 230.0, 40.0, 0.010, 0.5), 0, 0.7)
			return _release(kick, 5.0)
		"r":
			return _release(_burst(110.0, 5101, 0.024, 3500.0, true), 5.0)
		"s":
			return _release(_burst(45.0, 5202, 0.009, 5000.0, true), 3.0)
		"w":
			return _release(_synth("step"), 3.0)
		"b":
			# Strong 2nd and 3rd harmonics: a phone cannot move air at 130 Hz, but it plays
			# the harmonics and the ear fills in the note under them.
			var bass: PackedFloat32Array = _tone(_hz(value), _hz(value), 430.0, 0.15, 2.0, 0.8, 0.45)
			_mix(bass, _tone(_hz(value) * 4.0, _hz(value) * 4.0, 60.0, 0.02, 1.0), 0, 0.3)
			return _release(bass, 20.0)
		"m":
			var bar: PackedFloat32Array = _buf(400.0)
			_add_mallet(bar, 0.0, _hz(value), 400.0, 0.085, 0.65, 1.0)
			return _release(bar, 20.0)
		"g":
			var glock: PackedFloat32Array = _buf(520.0)
			_add_bell(glock, 0.0, _hz(value), 520.0, 0.14, 1.0)
			return _release(glock, 20.0)
		"t":
			return _release(_tone(float(value), float(value) * 0.7, 170.0, 0.05, 1.5, 0.3), 5.0)
	return PackedFloat32Array()


## One small piece of the music build: synthesise one instrument, place one note, or scan or
## encode one slice. Layers are built one after another to keep a single float buffer alive.
static func _music_unit() -> void:
	var total: int = MUSIC_STEP * MUSIC_STEPS
	if _job_buf.size() != total:
		_job_buf = PackedFloat32Array()
		_job_buf.resize(total)
		_job_pcm = PackedByteArray()
		_job_pcm.resize(total * 2)
		_job_ops = _music_ops(_job_layer)
		_job_phase = _FILL
		_job_pos = 0
		_job_peak = 0.0
		return
	match _job_phase:
		_FILL:
			if _job_pos >= _job_ops.size():
				_job_phase = _SCAN
				_job_pos = 0
				return
			var op: Array = _job_ops[_job_pos]
			var key: String = String(op[1])
			if not _job_sources.has(key):
				_job_sources[key] = _music_source(key)
				return
			var source: PackedFloat32Array = _job_sources[key]
			_mix(_job_buf, source, int(op[0]) * MUSIC_STEP, float(op[2]), true)
			_job_pos += 1
		_SCAN:
			var buf: PackedFloat32Array = _job_buf
			var peak: float = _job_peak
			var end: int = mini(_job_pos + _SLICE * 2, total)
			for i: int in range(_job_pos, end):
				peak = maxf(peak, absf(buf[i]))
			_job_peak = peak
			_job_pos = end
			if end >= total:
				_job_phase = _ENCODE
				_job_pos = 0
		_ENCODE:
			var end: int = mini(_job_pos + _SLICE, total)
			var gain: float = MUSIC_LAYER_PEAK / _job_peak if _job_peak > 0.0 else 0.0
			_encode(_job_buf, _job_pcm, _job_pos, end, gain)
			_job_pos = end
			if end >= total:
				_streams[MUSIC_LAYERS[_job_layer]] = _wrap(_job_pcm, true)
				_job_layer += 1
				# Size 0 makes the next unit set up the next layer.
				_job_buf = PackedFloat32Array()
				if _job_layer >= MUSIC_LAYERS.size():
					_music_ready = true
					_job_sources.clear()
					_job_pcm = PackedByteArray()
