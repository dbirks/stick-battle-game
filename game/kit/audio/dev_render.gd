extends SceneTree
## Dev tool: writes every KitAudio clip, the three music layers and 16 s of the mixed bed at
## three intensities as WAV files, and prints duration, peak, RMS and a rough pitch per file.
## Nobody can hear a headless run, so the numbers are the check: nothing silent, nothing
## clipped, every clip inside its cap.
##
##   godot --headless --path game -s res://kit/audio/dev_render.gd -- --out=/abs/folder

const MIX_SECONDS: float = 16.0


func _process(_delta: float) -> bool:
	var out_dir: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	if out_dir == "":
		printerr("dev_render: pass -- --out=<absolute folder>")
		quit(2)
		return true
	DirAccess.make_dir_recursive_absolute(out_dir)
	var start: int = Time.get_ticks_msec()
	KitAudio.build_all_now()
	var build_ms: int = Time.get_ticks_msec() - start
	var report: Dictionary = KitAudio.build_report()
	var failed: bool = false
	print("%-12s %7s %7s %6s %6s %7s %8s" % ["clip", "ms", "cap", "peak", "rms", "zc_hz", "build_ms"])
	for clip: String in KitAudio.clip_names():
		var stream: AudioStreamWAV = KitAudio.stream_for(clip)
		var samples: PackedFloat32Array = _decode(stream)
		var ms: float = 1000.0 * float(samples.size()) / float(KitAudio.SAMPLE_RATE)
		var stats: Dictionary = _stats(samples)
		var ok: bool = ms <= float(KitAudio.CAP_MS[clip]) and stats["peak"] > 0.05 and stats["peak"] < 0.98
		failed = failed or not ok
		print("%-12s %7.1f %7d %6.3f %6.3f %7.0f %8.2f%s" % [clip, ms, int(KitAudio.CAP_MS[clip]),
				stats["peak"], stats["rms"], stats["zc_hz"], float(report.get(clip, 0)) / 1000.0,
				"" if ok else "  <-- CHECK"])
		stream.save_to_wav(out_dir.path_join(clip + ".wav"))
	var layers: Array[PackedFloat32Array] = []
	for i: int in KitAudio.MUSIC_LAYERS.size():
		var layer: String = KitAudio.MUSIC_LAYERS[i]
		var stream: AudioStreamWAV = KitAudio.stream_for(layer)
		var samples: PackedFloat32Array = _decode(stream)
		layers.append(samples)
		var stats: Dictionary = _stats(samples)
		print("%-12s %7.1f %7s %6.3f %6.3f %7.0f %8.2f" % [layer,
				1000.0 * float(samples.size()) / float(KitAudio.SAMPLE_RATE), "loop",
				stats["peak"], stats["rms"], stats["zc_hz"], float(report.get(layer, 0)) / 1000.0])
		stream.save_to_wav(out_dir.path_join(layer + ".wav"))
	for intensity: float in [0.0, 0.5, 1.0]:
		var mix: PackedFloat32Array = _mix_bed(layers, intensity)
		var stats: Dictionary = _stats(mix)
		var file: String = "music_mix_%03d.wav" % int(intensity * 100.0)
		failed = failed or stats["peak"] >= 0.98 or stats["peak"] <= 0.01
		print("%-12s %7.1f %7s %6.3f %6.3f %7.0f" % [file.get_basename(),
				1000.0 * float(mix.size()) / float(KitAudio.SAMPLE_RATE), "-",
				stats["peak"], stats["rms"], stats["zc_hz"]])
		KitAudio._to_stream(mix, stats["peak"], false).save_to_wav(out_dir.path_join(file))
	print("build_all_now: %d ms total, longest single unit %.2f ms; wrote %s" % [build_ms,
			float(KitAudio.max_unit_usec()) / 1000.0, out_dir])
	print("DEV_RENDER %s" % ("CHECK" if failed else "OK"))
	quit(1 if failed else 0)
	return true


## The bed as the players would sum it at one intensity: each layer at its volume and gain.
func _mix_bed(layers: Array[PackedFloat32Array], intensity: float) -> PackedFloat32Array:
	var n: int = int(MIX_SECONDS * float(KitAudio.SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(n)
	for l: int in layers.size():
		var gain: float = db_to_linear(KitAudio.MUSIC_LAYER_DB[l]) * KitAudio.layer_gain(l, intensity)
		var src: PackedFloat32Array = layers[l]
		for i: int in n:
			out[i] += src[i % src.size()] * gain
	return out


func _decode(stream: AudioStreamWAV) -> PackedFloat32Array:
	var data: PackedByteArray = stream.data
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(data.size() / 2)
	for i: int in out.size():
		out[i] = float(data.decode_s16(i * 2)) / 32767.0
	return out


## zc_hz is the zero-crossing rate as a frequency: a cheap "how high does it sound" number that
## shows at a glance whether two clips sit in different registers.
func _stats(samples: PackedFloat32Array) -> Dictionary:
	var peak: float = 0.0
	var sum: float = 0.0
	var crossings: int = 0
	for i: int in samples.size():
		var v: float = samples[i]
		peak = maxf(peak, absf(v))
		sum += v * v
		if i > 0 and (v >= 0.0) != (samples[i - 1] >= 0.0):
			crossings += 1
	var seconds: float = float(samples.size()) / float(KitAudio.SAMPLE_RATE)
	return {
		"peak": peak,
		"rms": sqrt(sum / float(maxi(samples.size(), 1))),
		"zc_hz": float(crossings) / (2.0 * maxf(seconds, 0.0001)),
	}
