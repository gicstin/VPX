extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	create_timer(90.0, true, false, true).timeout.connect(func() -> void: printerr("TIMEOUT"); quit(2))
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)


func _make_fixtures(dir: String) -> Array:
	var specs := [
		{"name": "wav_44k_18k", "ext": "wav", "freq": 18000.0, "src_rate": 44100, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=18000:sample_rate=44100:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_44k_15k", "ext": "wav", "freq": 15000.0, "src_rate": 44100, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=15000:sample_rate=44100:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_48k_18k", "ext": "wav", "freq": 18000.0, "src_rate": 48000, "thdn_db": -70.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=18000:sample_rate=48000:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_96k_18k", "ext": "wav", "freq": 18000.0, "src_rate": 96000, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=18000:sample_rate=96000:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_96k_26k_rej", "ext": "wav", "freq": 0.0, "src_rate": 96000, "max_rms_db": -50.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=26400:sample_rate=96000:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_32k_12k", "ext": "wav", "freq": 12000.0, "src_rate": 32000, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=12000:sample_rate=32000:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_22k_9k", "ext": "wav", "freq": 9000.0, "src_rate": 22050, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=9000:sample_rate=22050:duration=3.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_44k_s32", "ext": "wav", "freq": 1000.0, "src_rate": 44100, "thdn_db": -80.0, "ch": 1, "args": ["-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*1000*t):s=44100:d=3.0", "-c:a", "pcm_s32le"]},
		{"name": "wav_44k_f64", "ext": "wav", "freq": 1000.0, "src_rate": 44100, "thdn_db": -80.0, "ch": 1, "args": ["-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*1000*t):s=44100:d=3.0", "-c:a", "pcm_f64le"]},
		{"name": "stereo_44k_lr", "ext": "wav", "freq": 1000.0, "src_rate": 44100, "hard_left": true, "thdn_db": -75.0, "ch": 2, "args": ["-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*1000*t)|0:s=44100:d=3.0:c=stereo", "-c:a", "pcm_s16le"]},
		{"name": "aac_44k_15k", "ext": "m4a", "freq": 15000.0, "src_rate": 44100, "thdn_db": -45.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=15000:sample_rate=44100:duration=3.0", "-c:a", "aac", "-b:a", "192k"]},
		{"name": "opus_48k_1k", "ext": "opus", "freq": 1000.0, "src_rate": 48000, "thdn_db": -45.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=1000:sample_rate=48000:duration=3.0", "-c:a", "libopus", "-b:a", "128k"]},
		{"name": "ac3_48k_1k", "ext": "ac3", "freq": 1000.0, "src_rate": 48000, "thdn_db": -50.0, "ch": 2, "args": ["-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*1000*t)|0.4*sin(2*PI*1000*t):s=48000:d=3.0:c=stereo", "-c:a", "ac3", "-b:a", "192k"]},
		{"name": "wav_44k_15k_speed", "ext": "wav", "freq": 15000.0, "src_rate": 44100, "speed": 1.25, "tempo_quality": 1, "expect_proc": 1, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=15000:sample_rate=44100:duration=4.0", "-c:a", "pcm_s16le"]},
		{"name": "wav_44k_15k_rubberband", "ext": "wav", "freq": 15000.0, "src_rate": 44100, "speed": 1.25, "expect_proc": 2, "fft_notch": true, "thdn_db": -45.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=15000:sample_rate=44100:duration=4.0", "-c:a", "pcm_s16le"]},
		{"name": "flac_48k_seek", "ext": "flac", "freq": 1000.0, "src_rate": 48000, "thdn_db": -75.0, "ch": 2, "seek_test": true, "args": ["-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*1000*t)|0.4*sin(2*PI*1000*t):s=48000:d=4.0:c=stereo", "-c:a", "flac"]},
		{"name": "flac_96k_18k", "ext": "flac", "freq": 18000.0, "src_rate": 96000, "thdn_db": -65.0, "ch": 1, "args": ["-f", "lavfi", "-i", "sine=frequency=18000:sample_rate=96000:duration=3.0", "-c:a", "flac"]},
		{"name": "flac_51_48k", "ext": "flac", "freq": 1000.0, "src_rate": 48000, "spatial_left": true, "thdn_db": -80.0, "ch": 6, "args": ["-f", "lavfi", "-i", "aevalsrc=0.3*sin(2*PI*1000*t)|0|0|0|0|0:s=48000:d=3.0:c=5.1", "-c:a", "flac"]},
		{"name": "flac_51_48k_downmix", "ext": "flac", "freq": 1000.0, "src_rate": 48000, "hard_left": true, "spatial_off": true, "thdn_db": -80.0, "ch": 6, "args": ["-f", "lavfi", "-i", "aevalsrc=0.3*sin(2*PI*1000*t)|0|0|0|0|0:s=48000:d=3.0:c=5.1", "-c:a", "flac"]},
		{"name": "vid_44k_15k", "ext": "mp4", "freq": 15000.0, "src_rate": 44100, "thdn_db": -55.0, "ch": 1, "seek_test": true, "args": ["-f", "lavfi", "-i", "color=c=black:s=320x240:r=30:d=4.0", "-f", "lavfi", "-i", "sine=frequency=15000:sample_rate=44100:duration=4.0", "-c:v", "libx264", "-g", "30", "-c:a", "aac", "-b:a", "192k", "-shortest"]},
	]
	var enc_out := []
	OS.execute("ffmpeg", ["-hide_banner", "-encoders"], enc_out)
	if enc_out.size() > 0 and str(enc_out[0]).contains("libfdk_aac"):
		specs.append({"name": "heaac_44k_12k", "ext": "m4a", "freq": 12000.0, "src_rate": 44100, "thdn_db": -30.0, "ch": 2, "args": ["-f", "lavfi", "-i", "aevalsrc=0.3*sin(2*PI*12000*t)|0.3*sin(2*PI*12000*t):s=44100:d=3.0:c=stereo", "-c:a", "libfdk_aac", "-profile:a", "aac_he", "-b:a", "64k"]})
	var out := []
	for spec in specs:
		var path := dir.path_join(str(spec["name"]) + "." + str(spec["ext"]))
		var args: Array = ["-v", "error", "-y"]
		args.append_array(spec["args"])
		args.append(path)
		if OS.execute("ffmpeg", args) == 0:
			spec["path"] = path
			out.append(spec)
		else:
			check(false, "generate fixture " + str(spec["name"]))
	return out


func _lsq_thdn(frames: PackedVector2Array, body_start: int, body_len: int, ch: int, freq: float, fs: float) -> float:
	var omega := TAU * freq / fs
	var s0 := 0.0
	var s_cc := 0.0
	var s_ss := 0.0
	var s_cs := 0.0
	var s_c := 0.0
	var s_s := 0.0
	var s_y := 0.0
	var s_yc := 0.0
	var s_ys := 0.0
	for i in body_len:
		var fv := frames[body_start + i]
		var y := float(fv.x if ch == 0 else fv.y)
		var w := 0.5 - 0.5 * cos(TAU * float(i) / float(body_len - 1))
		var a := omega * float(i)
		var c := cos(a)
		var s := sin(a)
		s0 += w
		s_c += w * c
		s_s += w * s
		s_cc += w * c * c
		s_ss += w * s * s
		s_cs += w * c * s
		s_y += w * y
		s_yc += w * y * c
		s_ys += w * y * s
	var m := [[s0, s_c, s_s, s_y], [s_c, s_cc, s_cs, s_yc], [s_s, s_cs, s_ss, s_ys]]
	for col in 3:
		var piv: float = m[col][col]
		if absf(piv) < 1e-12:
			piv = 1e-12
		for row in range(col + 1, 3):
			var f: float = m[row][col] / piv
			for k in range(col, 4):
				m[row][k] -= f * m[col][k]
	var coef := PackedFloat64Array([0.0, 0.0, 0.0])
	for row in [2, 1, 0]:
		var sum: float = m[row][3]
		for k in range(row + 1, 3):
			sum -= m[row][k] * coef[k]
		coef[row] = sum / maxf(absf(m[row][row]), 1e-12) * (1.0 if m[row][row] >= 0.0 else -1.0)
	var sig_pow: float = 0.5 * (coef[1] * coef[1] + coef[2] * coef[2]) * s0
	var res_pow := 0.0
	for i in body_len:
		var fv := frames[body_start + i]
		var w := 0.5 - 0.5 * cos(TAU * float(i) / float(body_len - 1))
		var a := omega * float(i)
		var err: float = float(fv.x if ch == 0 else fv.y) - (coef[0] + coef[1] * cos(a) + coef[2] * sin(a))
		res_pow += w * err * err
	return 10.0 * log(maxf(res_pow, 1e-18) / maxf(sig_pow, 1e-18)) / log(10.0)


func _fft_notch_thdn(frames: PackedVector2Array, body_start: int, ch: int, target_freq: float, fs: float) -> float:
	var n := 4096
	var re := PackedFloat64Array()
	var im := PackedFloat64Array()
	re.resize(n)
	im.resize(n)
	for i in n:
		var fv := frames[body_start + i]
		re[i] = float(fv.x if ch == 0 else fv.y) * (0.5 - 0.5 * cos(TAU * float(i) / float(n - 1)))
		im[i] = 0.0
	var j := 0
	for i in n:
		if i < j:
			var tr := re[i]
			re[i] = re[j]
			re[j] = tr
		var bit := n >> 1
		while bit > 0 and (j & bit) != 0:
			j ^= bit
			bit >>= 1
		j ^= bit
	var size := 2
	while size <= n:
		var half := size >> 1
		var step := -TAU / float(size)
		for start in range(0, n, size):
			for k in half:
				var a := step * float(k)
				var wr := cos(a)
				var wi := sin(a)
				var p := start + k
				var q := p + half
				var tr := wr * re[q] - wi * im[q]
				var ti := wr * im[q] + wi * re[q]
				re[q] = re[p] - tr
				im[q] = im[p] - ti
				re[p] += tr
				im[p] += ti
		size <<= 1
	var sig := 0.0
	var noise := 0.0
	for k in range(1, n >> 1):
		var f := float(k) * fs / float(n)
		var p := re[k] * re[k] + im[k] * im[k]
		if absf(f - target_freq) <= 80.0:
			sig += p
		else:
			noise += p
	return 10.0 * log(maxf(noise, 1e-18) / maxf(sig, 1e-18)) / log(10.0)


func _analyze_capture(frames: PackedVector2Array, freq: float, fs: float, fft_notch := false) -> Dictionary:
	var n := frames.size()
	if n < 8000:
		return {"ok": false}
	var start := -1
	var stop := -1
	for i in n:
		if absf(frames[i].x) > 1e-4 or absf(frames[i].y) > 1e-4:
			if start < 0:
				start = i
			stop = i
	if start < 0 or stop - start < 8000:
		return {"ok": false}
	var body_start := mini(start + 6000, stop - 4096)
	var body_len := mini(16384, stop - body_start - 1024)
	if body_len < 4096:
		return {"ok": false}
	var max_gap := 0
	var run := 0
	var left_sq := 0.0
	var right_sq := 0.0
	var peak := 0.0
	for i in range(start + 2000, stop - 1000):
		var lx := frames[i].x
		var rx := frames[i].y
		peak = maxf(peak, maxf(absf(lx), absf(rx)))
		if absf(lx) < 1e-6 and absf(rx) < 1e-6:
			run += 1
			if run > max_gap:
				max_gap = run
		else:
			run = 0
	for i in body_len:
		var v := frames[body_start + i]
		left_sq += v.x * v.x
		right_sq += v.y * v.y
	var rms_l := sqrt(left_sq / float(body_len))
	var rms_r := sqrt(right_sq / float(body_len))
	var rms_db := 20.0 * log(maxf(rms_l, 1e-9)) / log(10.0)
	var ch_sep_db := 20.0 * log(maxf(rms_l, 1e-9) / maxf(rms_r, 1e-9)) / log(10.0)
	var thdn_db := -200.0
	if freq > 0.0:
		if rms_l > 1e-4:
			thdn_db = maxf(thdn_db, _fft_notch_thdn(frames, body_start, 0, freq, fs) if fft_notch else _lsq_thdn(frames, body_start, body_len, 0, freq, fs))
		if rms_r > 1e-4:
			thdn_db = maxf(thdn_db, _fft_notch_thdn(frames, body_start, 1, freq, fs) if fft_notch else _lsq_thdn(frames, body_start, body_len, 1, freq, fs))
	return {"ok": true, "peak": peak, "max_gap": max_gap, "rms_db": rms_db, "ch_sep_db": ch_sep_db, "thdn_db": thdn_db, "frames": n}


func _run() -> void:
	var dir := ProjectSettings.globalize_path("user://audio_static_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var flt_out := []
	OS.execute("ffmpeg", ["-hide_banner", "-filters"], flt_out)
	var has_rubberband := flt_out.size() > 0 and str(flt_out[0]).contains(" rubberband ")
	var fixtures := _make_fixtures(dir)
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "StaticCheck")
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 4.0
	AudioServer.add_bus_effect(bus, cap)
	var player := VideoStreamPlayer.new()
	player.bus = "StaticCheck"
	root.add_child(player)
	var srv_rate := int(round(AudioServer.get_mix_rate()))
	for spec in fixtures:
		var stream := FFmpegVideoStream.new()
		stream.file = spec["path"]
		player.stream = stream
		cap.clear_buffer()
		player.play()
		var pb = stream.get_playback()
		if pb != null and bool(spec.get("spatial_off", false)):
			pb.set_spatial_audio(false)
		if pb != null and spec.has("tempo_quality"):
			pb.set_tempo_quality(int(spec["tempo_quality"]))
		if pb != null and spec.has("speed"):
			pb.set_speed(float(spec["speed"]))
		await create_timer(1.25).timeout
		var info: Dictionary = pb.get_audio_info() if pb != null else {}
		var frames := cap.get_buffer(cap.get_frames_available())
		var stats := _analyze_capture(frames, float(spec["freq"]), float(srv_rate), bool(spec.get("fft_notch", false)))
		var name := str(spec["name"])
		check(int(info.get("mix_rate", -1)) == srv_rate, "%s mix_rate matches AudioServer (%s vs %d)" % [name, str(info.get("mix_rate", -1)), srv_rate])
		check(int(info.get("source_sample_rate", -1)) == int(spec["src_rate"]), "%s preserves source_sample_rate (%s vs %d)" % [name, str(info.get("source_sample_rate", -1)), int(spec["src_rate"])])
		check(int(info.get("channels", -1)) == int(spec["ch"]), "%s reports input channels (%s vs %d)" % [name, str(info.get("channels", -1)), int(spec["ch"])])
		if spec.has("expect_proc"):
			var want_proc := int(spec["expect_proc"])
			if want_proc == 2 and not has_rubberband:
				want_proc = 1
			check(int(info.get("tempo_processor", -1)) == want_proc, "%s tempo_processor is %d (%s)" % [name, want_proc, str(info.get("tempo_processor", -1))])
		if spec.has("max_rms_db"):
			check(stats["ok"] or frames.size() >= 8000, "%s captured samples" % name)
			var sq := 0.0
			for f in frames:
				sq += f.x * f.x
			var rms_db := 20.0 * log(maxf(sqrt(sq / maxf(float(frames.size()), 1.0)), 1e-9)) / log(10.0)
			check(rms_db <= float(spec["max_rms_db"]), "%s ultrasonic foldback rejected (%.1f dBFS <= %.1f)" % [name, rms_db, float(spec["max_rms_db"])])
		else:
			check(bool(stats.get("ok", false)), "%s produced non-silent body" % name)
			if bool(stats.get("ok", false)):
				check(float(stats["thdn_db"]) <= float(spec["thdn_db"]), "%s clean THD+N (%.1f dBc <= %.1f)" % [name, float(stats["thdn_db"]), float(spec["thdn_db"])])
				check(int(stats["max_gap"]) <= 2, "%s zero dropouts (max_gap=%d)" % [name, int(stats["max_gap"])])
				check(float(stats["peak"]) <= 1.01, "%s peak bounded (%.3f)" % [name, float(stats["peak"])])
				if bool(spec.get("hard_left", false)):
					check(float(stats["ch_sep_db"]) >= 40.0, "%s hard-left alignment preserved (%.1f dB sep)" % [name, float(stats["ch_sep_db"])])
				if bool(spec.get("spatial_left", false)):
					check(float(stats["ch_sep_db"]) >= 2.5, "%s binaural front-left ILD preserved (%.1f dB sep)" % [name, float(stats["ch_sep_db"])])
		if bool(spec.get("seek_test", false)):
			cap.clear_buffer()
			player.stream_position = 1.5
			await create_timer(1.0).timeout
			var sframes := cap.get_buffer(cap.get_frames_available())
			var sstats := _analyze_capture(sframes, float(spec["freq"]), float(srv_rate))
			check(bool(sstats.get("ok", false)) and float(sstats["thdn_db"]) <= float(spec["thdn_db"]) and int(sstats["max_gap"]) <= 2, "%s clean post-seek audio (thdn=%.1f gap=%d)" % [name, float(sstats.get("thdn_db", 0.0)), int(sstats.get("max_gap", 999))])
		player.stop()
		player.stream = null
		await process_frame
		DirAccess.remove_absolute(spec["path"])
	DirAccess.remove_absolute(dir)
	player.free()
	AudioServer.remove_bus(bus)
	print("RESULT: audio_static_and_continuity checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
