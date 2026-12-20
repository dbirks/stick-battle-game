class_name BattleAudio extends Node
## Procedural Web-safe SFX (ADR-0018): synthesizes every clip once at boot as
## 16-bit mono PCM AudioStreamWAV (zero external files, no AudioStreamGenerator
## threads), then plays them through a bounded polyphonic pool with per-clip
## cooldowns and deterministic pitch jitter. Read-only on BattleState.

const SAMPLE_RATE := 22050
const POOL_SIZE := 10

## Per-clip cooldowns in msec, so 72 allies firing or 20 hits on one tick do
## not machine-gun the ear. Clips without an entry may play on every event.
const COOLDOWNS_MS := {
	"rifle": 65, "rapid": 42, "spread": 80, "heavy": 95, "hit": 55,
	"gate_add": 110, "gate_mul": 110, "gate_bad": 110, "engage": 220,
}

## Gunfire and hits get pitch jitter so automatic fire sounds organic.
const JITTERED := {"rifle": true, "rapid": true, "spread": true, "heavy": true, "hit": true}

## Gate event priority within one refresh: mul beats add beats bad.
const GATE_RANK := {"gate_mul": 2, "gate_add": 1, "gate_bad": 0}

const _JITTER_SEED := 0x2F6EED

var _world: BattleWorld
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _built: bool = false
var _last_play_ms: Dictionary = {}
var _next_player: int = 0
var _jitter_state: int = _JITTER_SEED

## Test hooks: how often each clip played and the last one requested.
var play_counts: Dictionary = {}
var last_sound: String = ""

func bind(world: BattleWorld) -> void:
	_world = world
	_ensure_built()

func on_restart() -> void:
	_last_play_ms.clear()
	play_counts.clear()
	last_sound = ""
	_jitter_state = _JITTER_SEED

func refresh(events: Array[Dictionary]) -> void:
	if _world == null or events.is_empty():
		return
	_ensure_built()
	var shot_played: bool = false
	var hit_played: bool = false
	var gate_names: Array[String] = []  # ally gate clips seen, deduplicated
	for ev: Dictionary in events:
		var type: String = String(ev.get("type", ""))
		match type:
			"shot":
				if not shot_played:
					shot_played = true
					_play(BattleRules.WEAPON_NAMES[clampi(_world.state.weapon, 0, 3)])
			"hit", "melee_hit":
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
				if not gate_names.has(name):
					gate_names.append(name)
			"pickup":
				if bool(ev.get("taken", false)):
					_play("pickup")
			"engage":
				_play("engage")
			"group_spawn":
				var group: EnemyGroup = _world.state.find_group(int(ev.get("id", -1)))
				if group != null and group.kind == BattleRules.BOSS:
					_play("boss_horn")
			"wave_cleared":
				_play("wave_clear")
			"defeat":
				_play("defeat")
	# At most one gate sound per refresh, highest priority whose cooldown allows.
	gate_names.sort_custom(func(a: String, b: String) -> bool:
		return int(GATE_RANK.get(a, 0)) > int(GATE_RANK.get(b, 0)))
	for name: String in gate_names:
		if _play_if_ready(name):
			break

func available_sounds() -> Array[String]:
	_ensure_built()
	var out: Array[String] = []
	for key: Variant in _streams.keys():
		out.append(String(key))
	out.sort()
	return out

func stream_for(name: String) -> AudioStreamWAV:
	_ensure_built()
	return _streams.get(name)

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_streams = {
		"rifle": _to_stream(_synth_rifle()),
		"rapid": _to_stream(_synth_rapid()),
		"spread": _to_stream(_synth_spread()),
		"heavy": _to_stream(_synth_heavy()),
		"hit": _to_stream(_synth_hit()),
		"gate_add": _to_stream(_synth_gate_add()),
		"gate_mul": _to_stream(_synth_gate_mul()),
		"gate_bad": _to_stream(_synth_gate_bad()),
		"pickup": _to_stream(_synth_pickup()),
		"engage": _to_stream(_synth_engage()),
		"boss_horn": _to_stream(_synth_boss_horn()),
		"wave_clear": _to_stream(_synth_wave_clear()),
		"defeat": _to_stream(_synth_defeat()),
	}
	_ensure_players()

func _ensure_players() -> void:
	for i: int in range(_players.size(), POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_players.append(player)

## Returns true when the sound was allowed through (rate limit passed).
func _play_if_ready(sound_name: String) -> bool:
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
		player.pitch_scale = 1.0
	if is_inside_tree():
		player.play()
	return true

func _play(sound_name: String) -> void:
	_play_if_ready(sound_name)

## Deterministic LCG jitter in [0, 1): gunfire and hits vary by 0.94..1.06.
func _next_jitter() -> float:
	_jitter_state = (_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF
	return float((_jitter_state >> 9) & 0xFFFF) / 65535.0

## Clamps to [-1, 1] and packs signed 16-bit little-endian PCM.
static func _encode_pcm(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(samples.size() * 2)
	for i: int in samples.size():
		var v: int = int(roundf(clampf(samples[i], -1.0, 1.0) * 32767.0))
		v = clampi(v, -32768, 32767)
		out[i * 2] = v & 0xFF
		out[i * 2 + 1] = (v >> 8) & 0xFF
	return out

static func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = _encode_pcm(samples)
	return wav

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
## --- Clip synthesizers (all peaks stay <= ~0.7 so simultaneous clips never clip) ---

## Crisp snappy filtered pop + 340 -> 130 Hz pitch drop (~55 ms).
static func _synth_rifle() -> PackedFloat32Array:
	var body: PackedFloat32Array = _sweep(340.0, 130.0, _ms(55), 0.012, 1, 0.42)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(10), 1101, 0.002, 0.5), 2800.0)
	var out: PackedFloat32Array = _empty(55)
	_place(out, body, 0, 1.0)
	_place(out, crack, 0, 0.55)
	return out

## Tighter light staccato chirp-pop (~32 ms).
static func _synth_rapid() -> PackedFloat32Array:
	var body: PackedFloat32Array = _sweep(480.0, 240.0, _ms(32), 0.007, 1, 0.36)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(6), 2202, 0.0015, 0.4), 3600.0)
	var out: PackedFloat32Array = _empty(32)
	_place(out, body, 0, 1.0)
	_place(out, crack, 0, 0.5)
	return out

## Punchy mid-low scatter thump + bright fizz, with two scatter echoes (~85 ms).
static func _synth_spread() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(85)
	_place(out, _sweep(210.0, 95.0, _ms(85), 0.022, 1, 0.4), 0, 1.0)
	_place(out, _decay_noise(_ms(60), 3303, 0.014, 0.16), 0, 1.0)
	var echo: PackedFloat32Array = _sweep(260.0, 140.0, _ms(20), 0.006, 1, 0.18)
	_place(out, echo, _ms(14), 1.0)
	_place(out, echo, _ms(28), 0.7)
	return out

## Deep satisfying cannon boom 150 -> 42 Hz + transient crack (~145 ms).
static func _synth_heavy() -> PackedFloat32Array:
	var boom: PackedFloat32Array = _sweep(150.0, 42.0, _ms(145), 0.05, 1, 0.62)
	var crack: PackedFloat32Array = _lowpass(_decay_noise(_ms(14), 4404, 0.003, 0.4), 2400.0)
	var out: PackedFloat32Array = _empty(145)
	_place(out, boom, 0, 1.0)
	_place(out, crack, 0, 0.5)
	return out

## Subtle woody tactile impact tick (~28 ms).
static func _synth_hit() -> PackedFloat32Array:
	var wood: PackedFloat32Array = _lowpass(_decay_noise(_ms(28), 5505, 0.005, 0.42), 1600.0)
	var tick: PackedFloat32Array = _sweep(720.0, 500.0, _ms(28), 0.004, 1, 0.2)
	var out: PackedFloat32Array = _empty(28)
	_place(out, wood, 0, 1.0)
	_place(out, tick, 0, 0.6)
	return out

## Bright rising 2-note chime, C5 -> E5 (~140 ms).
static func _synth_gate_add() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(140)
	_place(out, _note(523.25, 140, 0.05, 0.3, 0.5), 0, 1.0)
	_place(out, _note(659.25, 70, 0.045, 0.3, 0.5), _ms(70), 1.0)
	return out

## Sparkling joyful 3-note (4-step) arpeggio C5 -> E5 -> G5 -> C6 (~240 ms).
static func _synth_gate_mul() -> PackedFloat32Array:
	var out: PackedFloat32Array = _empty(240)
	var freqs: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for k: int in 4:
		_place(out, _note(freqs[k], 100, 0.04, 0.26, 0.6), _ms(60 * k), 1.0)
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
	return _lowpass(out, 700.0)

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
