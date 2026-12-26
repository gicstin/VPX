extends SceneTree

const RATE := 48000
const SIZE := Vector2i(320, 180)
const STEP := 4

var failures := 0
var checks := 0
var linear := PackedFloat32Array()
var tmp_dir := ""


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func write_wav(path: String, samples: PackedFloat32Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	var frames := samples.size() / 2
	var data_bytes := frames * 4
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data_bytes)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(2)
	f.store_32(RATE)
	f.store_32(RATE * 4)
	f.store_16(4)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data_bytes)
	var buf := PackedByteArray()
	buf.resize(data_bytes)
	for i in samples.size():
		buf.encode_s16(i * 2, clampi(int(roundf(samples[i] * 32767.0)), -32768, 32767))
	f.store_buffer(buf)
	f.close()


func add_kick(buf: PackedFloat32Array, at_sec: float, amp := 0.85) -> void:
	var start := int(roundf(at_sec * RATE))
	var length := int(0.26 * RATE)
	var phase := 0.0
	for i in length:
		var idx := start + i
		if idx * 2 + 1 >= buf.size():
			break
		var t := float(i) / RATE
		var freq := 48.0 + 115.0 * exp(-t / 0.022)
		phase += TAU * freq / RATE
		var click := sin(TAU * 2200.0 * t) * exp(-t / 0.004) * 0.25
		var s := (sin(phase) * exp(-t / 0.09) + click) * amp
		buf[idx * 2] = clampf(buf[idx * 2] + s, -1.0, 1.0)
		buf[idx * 2 + 1] = clampf(buf[idx * 2 + 1] + s, -1.0, 1.0)


func add_snare(buf: PackedFloat32Array, at_sec: float, amp := 0.55) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at_sec * 1000.0) + 17
	var start := int(roundf(at_sec * RATE))
	var length := int(0.18 * RATE)
	var prev := 0.0
	var lp := 0.0
	for i in length:
		var idx := start + i
		if idx * 2 + 1 >= buf.size():
			break
		var t := float(i) / RATE
		var raw := rng.randf_range(-1.0, 1.0)
		var hp := raw - prev
		prev = raw
		lp = lerpf(lp, hp, 0.35)
		var s := (lp * 0.8 + sin(TAU * 210.0 * t) * exp(-t / 0.04) * 0.45) * exp(-t / 0.065) * amp
		buf[idx * 2] = clampf(buf[idx * 2] + s, -1.0, 1.0)
		buf[idx * 2 + 1] = clampf(buf[idx * 2 + 1] + s, -1.0, 1.0)


func add_hat(buf: PackedFloat32Array, at_sec: float, amp := 0.35) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at_sec * 1000.0) + 91
	var start := int(roundf(at_sec * RATE))
	var length := int(0.06 * RATE)
	var prev := 0.0
	for i in length:
		var idx := start + i
		if idx * 2 + 1 >= buf.size():
			break
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		var hp := n - prev
		prev = n
		var s := hp * 0.5 * exp(-t / 0.018) * amp
		buf[idx * 2] = clampf(buf[idx * 2] + s, -1.0, 1.0)
		buf[idx * 2 + 1] = clampf(buf[idx * 2 + 1] + s, -1.0, 1.0)


func make_kick_fixture(path: String, bpm: float, kick_count: int, with_groove := false) -> Array[float]:
	var period := 60.0 / bpm
	var total_sec := 0.8 + kick_count * period + 0.6
	var buf := PackedFloat32Array()
	buf.resize(int(ceilf(total_sec * RATE)) * 2)
	var kicks: Array[float] = []
	for i in kick_count:
		var t := 0.8 + i * period
		kicks.append(t)
		add_kick(buf, t, 0.85)
		if with_groove:
			if i % 2 == 1:
				add_snare(buf, t + period * 0.5, 0.45)
			add_hat(buf, t + period * 0.5, 0.25)
	write_wav(path, buf)
	return kicks


func make_sustained_bass_fixture(path: String, duration := 3.5) -> void:
	var frames := int(duration * RATE)
	var buf := PackedFloat32Array()
	buf.resize(frames * 2)
	for i in frames:
		var t := float(i) / RATE
		var fade := minf(1.0, minf(t / 0.15, (duration - t) / 0.15))
		var s := (sin(TAU * 55.0 * t) * 0.5 + sin(TAU * 110.0 * t) * 0.3) * fade
		buf[i * 2] = s
		buf[i * 2 + 1] = s
	write_wav(path, buf)


func make_separation_fixture(path: String) -> void:
	var frames := int(6.5 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(frames * 2)
	for i in frames:
		var t := float(i) / RATE
		var s := 0.0
		if t >= 0.3 and t < 1.3:
			var f := minf(1.0, minf((t - 0.3) / 0.08, (1.3 - t) / 0.08))
			s = sin(TAU * 40.0 * t) * 0.7 * f
		elif t >= 1.5 and t < 2.5:
			var f := minf(1.0, minf((t - 1.5) / 0.08, (2.5 - t) / 0.08))
			s = sin(TAU * 110.0 * t) * 0.7 * f
		buf[i * 2] = s
		buf[i * 2 + 1] = s
	add_kick(buf, 3.0, 0.9)
	add_snare(buf, 4.2, 0.8)
	add_hat(buf, 5.2, 0.7)
	write_wav(path, buf)


func mean_luma(image: Image) -> float:
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	var w := image.get_width()
	var h := image.get_height()
	var total := 0.0
	var count := 0
	for y in range(0, h, STEP):
		for x in range(0, w, STEP):
			var off := (y * w + x) * 4
			total += 0.2126 * linear[data[off]] + 0.7152 * linear[data[off + 1]] + 0.0722 * linear[data[off + 2]]
			count += 1
	return total / maxi(1, count)


func analyze_errors(truth: Array[float], detected: Array[float], tol := 0.06) -> Dictionary:
	var used := {}
	var abs_err := PackedFloat32Array()
	var signed_err := PackedFloat32Array()
	var hit_times := PackedFloat32Array()
	for t in truth:
		var best := -1
		for i in detected.size():
			if used.has(i):
				continue
			if absf(detected[i] - t) <= tol and (best < 0 or absf(detected[i] - t) < absf(detected[best] - t)):
				best = i
		if best >= 0:
			used[best] = true
			var e := (detected[best] - t) * 1000.0
			abs_err.append(absf(e))
			signed_err.append(e)
			hit_times.append(t)
	var sorted := abs_err.duplicate()
	sorted.sort()
	var med := sorted[sorted.size() / 2] if not sorted.is_empty() else 999.0
	var p95 := sorted[mini(sorted.size() - 1, int(ceilf(sorted.size() * 0.95)) - 1)] if not sorted.is_empty() else 999.0
	var precision := float(abs_err.size()) / maxi(1, detected.size())
	var recall := float(abs_err.size()) / maxi(1, truth.size())
	var accuracy := 2.0 * precision * recall / maxf(0.0001, precision + recall)
	var drift_ms_s := 0.0
	if signed_err.size() >= 4:
		var mt := 0.0
		var me := 0.0
		for i in signed_err.size():
			mt += hit_times[i]
			me += signed_err[i]
		mt /= signed_err.size()
		me /= signed_err.size()
		var num := 0.0
		var den := 0.0
		for i in signed_err.size():
			num += (hit_times[i] - mt) * (signed_err[i] - me)
			den += (hit_times[i] - mt) * (hit_times[i] - mt)
		drift_ms_s = num / den if den > 0.0001 else 0.0
	return {"median_ms": med, "p95_ms": p95, "accuracy": accuracy, "precision": precision, "recall": recall, "drift_ms_s": drift_ms_s, "hits": abs_err.size(), "detected": detected.size()}


func run_playback_capture(wav_path: String, truth: Array[float], hz: float, preset_idx: int, speed := 1.0, sync_offset := 0.0, bad_map: MusicMap = null) -> Dictionary:
	var settings := root.get_node("Settings")
	settings.visualizer_sync = sync_offset
	settings.playback_speed = speed
	settings.apply("visualizer_preset", preset_idx)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(hz)
	var camera := Camera3D.new()
	camera.fov = 85
	root.add_child(camera)
	camera.current = true
	var field: Node = load("res://scripts/resonance_field.gd").new()
	field.camera = camera
	root.add_child(field)
	field.set_process(false)
	field.set_active(true)
	if bad_map != null:
		field.set_music_map(bad_map)
	var output := VideoStreamPlayer.new()
	output.volume_db = -80.0
	root.add_child(output)
	var stream := FFmpegVideoStream.new()
	stream.set_file(wav_path)
	output.stream = stream
	var pb = stream.get_playback()
	pb.set_display_rate(hz)
	pb.set_speed(speed)
	pb.set_visualizer_enabled(true)
	output.play()
	var length: float = output.get_stream_length()
	var last_win := -1.0
	var kick_events: Array[float] = []
	var native_events: Array[float] = []
	var pulse_series: Array[Vector2] = []
	var last_beat_count := 0
	var render_times: Array[float] = []
	var render_lumas: Array[float] = []
	var prev_us := Time.get_ticks_usec()
	var deadline := Time.get_ticks_msec() + int(((length / speed) + 6.0) * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now_us := Time.get_ticks_usec()
		var dt := clampf((now_us - prev_us) * 0.000001, 0.001, 0.1)
		prev_us = now_us
		var pos_now: float = output.stream_position
		if pos_now >= length - 0.08 or (not output.is_playing() and pos_now > 0.5):
			break
		var delay_msec := sync_offset * 1000.0
		var st: Dictionary = pb.get_visualizer_state_window(delay_msec, last_win)
		if not st.is_empty():
			var win := float(st.get("window_time_msec", last_win))
			if win != last_win:
				last_win = win
				field.music_time = pos_now + sync_offset * speed
				field.feed(st["spectrum"], st)
		field.clock += dt
		field.beat_age = minf(4.0, field.beat_age + dt)
		field._process(dt)
		if field.beat_count > last_beat_count:
			kick_events.append(pos_now)
			native_events.append(last_win / 1000.0 if last_win >= 0.0 else pos_now)
			last_beat_count = field.beat_count
		pulse_series.append(Vector2(pos_now, field.timeline.beat_pulse))
		RenderingServer.force_draw()
		render_times.append(pos_now)
		render_lumas.append(mean_luma(root.get_texture().get_image()))
	var render_rises: Array[float] = []
	for kt in truth:
		var best_t := -1.0
		var base := 999.0
		var peak := -1.0
		for i in render_times.size():
			var d := render_times[i] - kt
			if d >= -0.06 and d < -0.005:
				base = minf(base, render_lumas[i])
			elif d >= -0.015 and d <= 0.14:
				peak = maxf(peak, render_lumas[i])
		if peak > base + 0.002:
			var half := base + (peak - base) * 0.35
			for i in render_times.size():
				var d := render_times[i] - kt
				if d >= -0.015 and d <= 0.14 and render_lumas[i] >= half:
					best_t = render_times[i]
					break
		if best_t >= 0.0:
			render_rises.append(best_t)
	var beat_stats := analyze_errors(truth, kick_events)
	var native_stats := analyze_errors(truth, native_events)
	var render_stats := analyze_errors(truth, render_rises)
	var pulse_hits := 0
	for kt in truth:
		var best := 0.0
		for pv in pulse_series:
			if pv.x >= kt - 0.02 and pv.x <= kt + 0.06:
				best = maxf(best, pv.y)
		if best >= 0.55:
			pulse_hits += 1
	pb.set_visualizer_enabled(false)
	output.stop()
	output.free()
	field.free()
	camera.free()
	Engine.max_fps = 0
	return {"beat": beat_stats, "native": native_stats, "render": render_stats, "kick_events": kick_events, "pulse_hit_rate": float(pulse_hits) / maxi(1, truth.size())}


func test_sustained_bass(wav_path: String) -> void:
	var output := VideoStreamPlayer.new()
	output.volume_db = -80.0
	root.add_child(output)
	var stream := FFmpegVideoStream.new()
	stream.set_file(wav_path)
	output.stream = stream
	var pb = stream.get_playback()
	pb.set_visualizer_enabled(true)
	output.play()
	var length: float = output.get_stream_length()
	var last_win := -1.0
	var false_hits := 0
	var bass_peak := 0.0
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var pos: float = output.stream_position
		if pos >= length - 0.1 or (not output.is_playing() and pos > 0.5):
			break
		var st: Dictionary = pb.get_visualizer_state_window(0.0, last_win)
		if not st.is_empty():
			var win := float(st.get("window_time_msec", last_win))
			if win != last_win:
				last_win = win
				bass_peak = maxf(bass_peak, float(st.get("bass_sustained", 0.0)))
				if pos >= 0.35 and pos <= 3.1 and bool(st.get("kick_hit", false)):
					false_hits += 1
	pb.set_visualizer_enabled(false)
	output.stop()
	output.free()
	check(bass_peak > 0.35, "sustained bass tracks 60-180Hz level (%.3f)" % bass_peak)
	check(false_hits == 0, "sustained bass triggers 0 false kick hits (%d)" % false_hits)


func test_signal_separation(wav_path: String) -> void:
	var output := VideoStreamPlayer.new()
	output.volume_db = -80.0
	root.add_child(output)
	var stream := FFmpegVideoStream.new()
	stream.set_file(wav_path)
	output.stream = stream
	var pb = stream.get_playback()
	pb.set_visualizer_enabled(true)
	output.play()
	var length: float = output.get_stream_length()
	var last_win := -1.0
	var sub_in_40 := 0.0
	var sub_in_110 := 0.0
	var bass_in_110 := 0.0
	var kick_in_kick := 0.0
	var snare_in_snare := 0.0
	var hat_in_hat := 0.0
	var kick_in_snare := 0.0
	var snare_in_kick := 0.0
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var pos: float = output.stream_position
		if pos >= length - 0.1 or (not output.is_playing() and pos > 0.5):
			break
		var st: Dictionary = pb.get_visualizer_state_window(0.0, last_win)
		if not st.is_empty():
			var win := float(st.get("window_time_msec", last_win))
			if win != last_win:
				last_win = win
				if pos >= 0.5 and pos <= 1.2:
					sub_in_40 = maxf(sub_in_40, float(st.get("sub", 0.0)))
				elif pos >= 1.7 and pos <= 2.4:
					sub_in_110 = maxf(sub_in_110, float(st.get("sub", 0.0)))
					bass_in_110 = maxf(bass_in_110, float(st.get("bass_sustained", 0.0)))
				elif pos >= 2.95 and pos <= 3.25:
					kick_in_kick = maxf(kick_in_kick, float(st.get("kick", 0.0)))
					snare_in_kick = maxf(snare_in_kick, float(st.get("snare", 0.0)))
				elif pos >= 4.15 and pos <= 4.45:
					snare_in_snare = maxf(snare_in_snare, float(st.get("snare", 0.0)))
					kick_in_snare = maxf(kick_in_snare, float(st.get("kick", 0.0)))
				elif pos >= 5.15 and pos <= 5.45:
					hat_in_hat = maxf(hat_in_hat, float(st.get("hat", 0.0)))
	pb.set_visualizer_enabled(false)
	output.stop()
	output.free()
	print("SEP sub40=%.3f sub110=%.3f bass110=%.3f kick=%.3f(sn=%.3f) snare=%.3f(kk=%.3f) hat=%.3f" % [sub_in_40, sub_in_110, bass_in_110, kick_in_kick, snare_in_kick, snare_in_snare, kick_in_snare, hat_in_hat])
	check(sub_in_40 > 0.35 and sub_in_40 > sub_in_110 * 2.5, "sub 20-60Hz separates from 110Hz bass")
	check(bass_in_110 > 0.45, "sustained bass 60-180Hz detects 110Hz tone")
	check(kick_in_kick > 0.4 and kick_in_kick > snare_in_kick * 1.5, "kick transient separates from snare")
	check(snare_in_snare > 0.35 and snare_in_snare > kick_in_snare * 1.5, "snare transient separates from kick")
	check(hat_in_hat > 0.3, "hat transient detects high-frequency hit")


func make_bad_map(duration := 15.0) -> MusicMap:
	var beats := PackedFloat32Array()
	var downbeats := PackedFloat32Array()
	var t := 0.10
	var i := 0
	while t < duration:
		beats.append(t)
		if i % 4 == 0:
			downbeats.append(t)
		t += 0.5
		i += 1
	return MusicMap.from_dictionary({"version": 3, "rate": 43.0, "duration": duration, "analysed": duration, "tempo": 120.0, "beats": beats, "downbeats": downbeats, "sections": PackedFloat32Array([0.0]), "section_energy": PackedFloat32Array([0.5]), "section_group": PackedFloat32Array([0])})


func test_spatial_fallback_reachable() -> void:
	var viz: Node = load("res://scripts/music_visualizer.gd").new()
	check(viz.SPATIAL_STALE_TIMEOUT > viz.NATIVE_GAP_TIMEOUT, "spatial fallback timeout exceeds native gap timeout")
	viz.free()


func test_timing_and_bad_map_unit() -> void:
	var timeline := MusicTimeline.new()
	timeline.set_map(make_bad_map())
	var live_hit := {"kick_confidence": 0.9, "beat_count": 1}
	timeline.update(0.0, 1.0 / 60.0, true, {})
	timeline.update(0.016, 1.0 / 60.0, true, {})
	timeline.update(0.50, 1.0 / 60.0, true, live_hit)
	check(timeline.beat_pulse >= 0.85, "incorrect shifted music map does not suppress live kick beat_pulse (%.2f)" % timeline.beat_pulse)


func test_pause_and_seek(wav_path: String) -> void:
	var output := VideoStreamPlayer.new()
	output.volume_db = -80.0
	root.add_child(output)
	var stream := FFmpegVideoStream.new()
	stream.set_file(wav_path)
	output.stream = stream
	var pb = stream.get_playback()
	pb.set_visualizer_enabled(true)
	output.play()
	await create_timer(0.9).timeout
	var pos_before: float = output.stream_position
	output.paused = true
	await create_timer(0.3).timeout
	check(absf(output.stream_position - pos_before) < 0.05, "pause holds playback position")
	output.paused = false
	output.stream_position = 2.0
	await create_timer(0.25).timeout
	var st: Dictionary = pb.get_visualizer_state_window(0.0, -1.0)
	var t_st := float(st.get("time", -1.0))
	print("SEEK_DIAG pos=%.3f st_time=%.3f keys=%s prog=%s" % [output.stream_position, t_st, str(st.keys()), str(pb.get_progress_state())])
	check(absf(t_st - output.stream_position) < 0.08, "seek resyncs native analysis time (%.3f vs %.3f)" % [t_st, output.stream_position])
	pb.set_visualizer_enabled(false)
	output.stop()
	output.free()


func run() -> void:
	create_timer(150.0).timeout.connect(func() -> void: printerr("FAIL timeout"); quit(2))
	for bus in AudioServer.bus_count:
		AudioServer.set_bus_mute(bus, true)
		AudioServer.set_bus_volume_db(bus, -80.0)
	check(AudioServer.get_driver_name() == "Dummy", "audio driver is Dummy")
	for i in 256:
		var c := i / 255.0
		linear.append(c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4))
	root.size = SIZE
	tmp_dir = ProjectSettings.globalize_path("user://sync_e2e_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var settings := root.get_node("Settings")
	settings.set_process(false)
	settings.visualizer_auto_change = false
	settings.visualizer_quality = 2
	settings.visualizer_motion = 0.6
	settings.visualizer_intensity = 0.85
	settings.visualizer_sensitivity = 1.75
	var wav120 := tmp_dir.path_join("kicks_120.wav")
	var truth120 := make_kick_fixture(wav120, 120.0, 20, false)
	var wav150 := tmp_dir.path_join("kicks_150.wav")
	var truth150 := make_kick_fixture(wav150, 150.0, 20, true)
	var wav_bass := tmp_dir.path_join("sustained_bass.wav")
	make_sustained_bass_fixture(wav_bass, 3.5)
	var wav_sep := tmp_dir.path_join("separation.wav")
	make_separation_fixture(wav_sep)
	test_spatial_fallback_reachable()
	test_timing_and_bad_map_unit()
	await test_sustained_bass(wav_bass)
	await test_signal_separation(wav_sep)
	await test_pause_and_seek(wav120)
	var preset_idx := 17
	for hz in [30.0, 60.0, 120.0]:
		var res := await run_playback_capture(wav120, truth120, hz, preset_idx)
		var b: Dictionary = res["beat"]
		var r: Dictionary = res["render"]
		print("SYNC_120 %.0fHz beat=%s native=%s render=%s" % [hz, JSON.stringify(b), JSON.stringify(res["native"]), JSON.stringify(r)])
		check(float(b["accuracy"]) >= 0.95, "120BPM %.0fHz beat accuracy >= 95%% (%.1f%%)" % [hz, float(b["accuracy"]) * 100.0])
		check(float(b["median_ms"]) <= 16.0, "120BPM %.0fHz beat median |err| <= 16ms (%.1fms)" % [hz, float(b["median_ms"])])
		check(float(b["p95_ms"]) <= 33.0, "120BPM %.0fHz beat p95 |err| <= 33ms (%.1fms)" % [hz, float(b["p95_ms"])])
		check(absf(float(b["drift_ms_s"])) <= 1.0, "120BPM %.0fHz no accumulating drift (%.2f ms/s)" % [hz, float(b["drift_ms_s"])])
		check(float(r["median_ms"]) <= 16.0 or (hz <= 30.0 and float(r["median_ms"]) <= 33.0), "120BPM %.0fHz render median |err| <= target (%.1fms)" % [hz, float(r["median_ms"])])
		check(float(r["p95_ms"]) <= 33.0 or (hz <= 30.0 and float(r["p95_ms"]) <= 50.0), "120BPM %.0fHz render p95 |err| <= target (%.1fms)" % [hz, float(r["p95_ms"])])
	var res150 := await run_playback_capture(wav150, truth150, 60.0, preset_idx)
	print("SYNC_150 60Hz beat=%s native=%s render=%s" % [JSON.stringify(res150["beat"]), JSON.stringify(res150["native"]), JSON.stringify(res150["render"])])
	check(float(res150["beat"]["accuracy"]) >= 0.95, "150BPM 60Hz groove beat accuracy >= 95%% (%.1f%%)" % (float(res150["beat"]["accuracy"]) * 100.0))
	check(float(res150["beat"]["median_ms"]) <= 16.0, "150BPM 60Hz beat median |err| <= 16ms (%.1fms)" % float(res150["beat"]["median_ms"]))
	check(float(res150["beat"]["p95_ms"]) <= 33.0, "150BPM 60Hz beat p95 |err| <= 33ms (%.1fms)" % float(res150["beat"]["p95_ms"]))
	var res_bad := await run_playback_capture(wav120, truth120, 60.0, settings.VISUALIZER_PRESETS.find("Valley of Sources"), 1.0, 0.0, make_bad_map())
	print("SYNC_BADMAP 60Hz pulse_hit_rate=%.3f beat=%s render=%s" % [float(res_bad["pulse_hit_rate"]), JSON.stringify(res_bad["beat"]), JSON.stringify(res_bad["render"])])
	check(float(res_bad["pulse_hit_rate"]) >= 0.95, "shifted bad map preserves >= 95%% live kick beat_pulse hits (%.1f%%)" % (float(res_bad["pulse_hit_rate"]) * 100.0))
	var res_fast := await run_playback_capture(wav120, truth120, 60.0, preset_idx, 1.5)
	print("SYNC_1.5X 60Hz beat=%s render=%s" % [JSON.stringify(res_fast["beat"]), JSON.stringify(res_fast["render"])])
	check(float(res_fast["beat"]["accuracy"]) >= 0.95, "1.5x speed preserves >= 95%% beat accuracy (%.1f%%)" % (float(res_fast["beat"]["accuracy"]) * 100.0))
	var res_delay := await run_playback_capture(wav120, truth120, 60.0, preset_idx, 1.0, -0.1)
	print("SYNC_DELAY-100ms 60Hz beat=%s render=%s" % [JSON.stringify(res_delay["beat"]), JSON.stringify(res_delay["render"])])
	var shifted_truth: Array[float] = []
	for kt in truth120:
		shifted_truth.append(kt + 0.1)
	var delay_stats := analyze_errors(shifted_truth, res_delay["kick_events"])
	print("SYNC_DELAY-100ms vs +100ms truth: %s" % JSON.stringify(delay_stats))
	check(float(delay_stats["median_ms"]) <= 20.0, "timing slider -100ms shifts beats by +100ms (med err %.1fms)" % float(delay_stats["median_ms"]))
	var res_adv := await run_playback_capture(wav120, truth120, 60.0, preset_idx, 1.0, 0.1)
	var adv_truth: Array[float] = []
	for kt in truth120:
		adv_truth.append(kt - 0.1)
	var adv_stats := analyze_errors(adv_truth, res_adv["kick_events"])
	print("SYNC_ADV+100ms vs -100ms truth: %s" % JSON.stringify(adv_stats))
	check(float(adv_stats["median_ms"]) <= 20.0, "lookahead +100ms shifts beats by -100ms (med err %.1fms)" % float(adv_stats["median_ms"]))
	for p in [wav120, wav150, wav_bass, wav_sep]:
		DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(tmp_dir)
	print("SYNC_E2E checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
