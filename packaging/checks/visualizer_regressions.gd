extends SceneTree

var failures := 0
var checks := 0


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


func run() -> void:
	create_timer(45.0).timeout.connect(func() -> void: quit(2))
	var settings := root.get_node("Settings")
	settings.set_process(false)
	settings.visualizer_auto_change = false
	settings.visualizer_quality = 2
	settings.visualizer_motion = 0.6
	settings.visualizer_intensity = 0.75
	_check_waveform_rate_invariance()
	_check_field_lifecycle_and_routing(settings)
	await _check_audio_pipeline_gating(settings)
	print("VISUALIZER_REGRESSIONS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check_waveform_rate_invariance() -> void:
	var Waveform := preload("res://scripts/music_waveform.gd")
	var base := {"audio_power": Vector3.ZERO}
	var hi := {"audio_power": Vector3.ZERO}
	var n48 := 480
	var n192 := 1920
	var s48 := PackedVector2Array()
	s48.resize(n48)
	var s192 := PackedVector2Array()
	s192.resize(n192)
	for i in n48:
		s48[i] = Vector2(0.5, 0.5)
	for i in n192:
		s192[i] = Vector2(0.5, 0.5)
	Waveform.capture_frames(base, s48, 48000.0, false, false)
	Waveform.capture_frames(hi, s192, 192000.0, false, false)
	check(absf(base.audio_power.x - hi.audio_power.x) < 0.002, "waveform power EMA is sample-rate invariant (%.5f vs %.5f)" % [base.audio_power.x, hi.audio_power.x])


func _check_field_lifecycle_and_routing(settings: Node) -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var field: Node = load("res://scripts/resonance_field.gd").new()
	field.camera = camera
	root.add_child(field)
	field.set_process(false)
	field.set_active(true)
	var bands := PackedFloat32Array()
	bands.resize(2400)
	for i in 48:
		bands[i] = 0.5
		bands[48 + i] = 0.4
	var wave := PackedFloat32Array()
	wave.resize(512)
	for i in 512:
		wave[i] = 0.25
	settings.apply("visualizer_preset", field.LIVE_START)
	for frame in 30:
		field.feed(bands, {"channels": 2, "rms": 0.15})
		field._process(1.0 / 60.0)
	field.feed_waveform(wave)
	check(field.spectral_history_duration > 0.1 and field.wave_active, "live preset populates spectral history and wave")
	settings.apply("visualizer_preset", field.STEREO_START)
	check(field.spectral_history_duration == 0.0 and field.spectral_history_position == 0 and field.history_position == 0 and not field.wave_active, "switching away clears dropped spectral, history, and wave buffers")
	check(field.materials[0].shader == field._shader("resonance_stereo"), "stereo style 0 uses resonance_stereo")
	check(field.layers[0].multimesh.mesh == field.line_mesh, "straight stereo layer uses 2-segment line_mesh")
	for frame in 10:
		field.feed(bands, {"channels": 2, "rms": 0.15})
		field._process(1.0 / 60.0)
	check(field.stereo.band_ring.head >= 0 and field.stereo.field_ring.head >= 0, "stereo preset populates stereo rings")
	settings.apply("visualizer_preset", field.STEREO_START + 20)
	check(field.materials[0].shader == field._shader("resonance_stereo_scope"), "stereo style 20 uses resonance_stereo_scope")
	settings.apply("visualizer_preset", field.STEREO_START + 30)
	check(field.materials[0].shader == field._shader("resonance_studio"), "stereo style 30 uses resonance_studio")
	check(field.layers[0].multimesh.mesh == field.line_mesh, "studio bar layer uses line_mesh")
	var base_shader: Shader = field.materials[0].shader
	var ov1: Shader = field._overlay_shader(base_shader, false)
	var ov2: Shader = field._overlay_shader(ov1, false)
	check(ov1 == ov2 and ov1.code.contains("depth_test_disabled"), "overlay shader wrap is O(1) idempotent on #include stereo shaders")
	var sky_base: Shader = field.sky_material.shader
	var sk1: Shader = field._overlay_shader(sky_base, true)
	var sk2: Shader = field._overlay_shader(sk1, true)
	check(sk1 == sk2 and sk1.code.count("ALPHA = overlay_opacity;") == 1, "sky overlay shader wrap is idempotent")
	settings.apply("visualizer_preset", field.LIVE_START)
	check(field._stereo_mask == 0 and field.stereo.band_ring.head == -1 and field.stereo.field_ring.head == -1 and field.stereo.correlation_ring.head == -1, "non-stereo preset clears stereo mask and rings")
	settings.apply("visualizer_preset", field.PSYCHE_START + 1)
	for tier in 3:
		field.quality = tier
		field._apply_quality()
		check(field.layers[0].multimesh.visible_instance_count == [63, 127, 255][tier], "fractal canopy uses complete symmetric tree count at tier " + str(tier))
	settings.apply("visualizer_preset", field.PSYCHE_START + 6)
	for tier in 3:
		field.quality = tier
		field._apply_quality()
		check(field.layers[1].multimesh.visible_instance_count == field.layers[0].multimesh.visible_instance_count * 24, "groove lattice keeps particles synced to wire layers at tier " + str(tier))
	settings.apply("visualizer_preset", field.IMMERSIVE_START + 6)
	field.quality = 0
	field._apply_quality()
	check(field.layers[0].multimesh.mesh == field.immersive_poly_mesh and field.layers[2].multimesh.visible_instance_count == 128, "sierpinski uses low-poly mesh and keeps all 128 rims at low quality")
	settings.apply("visualizer_preset", field.WORLD_START)
	check(field.layers[2].multimesh.mesh == field.ring_mesh and field.layers[3].multimesh.mesh == field.ring_mesh, "world beacons and structures use 64-segment ring_mesh")
	settings.visualizer_motion = 0.0
	field.clock = 0.0
	field._process(0.0)
	var pal0: float = field.materials[1].get_shader_parameter("palette")
	field.clock = 50.0
	field._process(0.0)
	var pal1: float = field.materials[1].get_shader_parameter("palette")
	check(is_equal_approx(pal0, pal1), "palette freezes at zero motion")
	settings.visualizer_motion = 0.6
	settings.apply("visualizer_preset", field.STEREO_START + 37)
	field.reset()
	var pure := PackedFloat32Array()
	pure.resize(2400)
	pure[10] = 0.8
	pure[48 + 10] = 0.8
	for frame in 10:
		field.feed(pure, {"channels": 2, "rms": 0.03, "correlation": 1.0})
		field._process(1.0 / 60.0)
	var head: int = field.stereo.correlation_ring.head
	check(head >= 0 and field.stereo.correlation_ring.image.get_pixel(0, head).g >= 0.75, "correlation ring records max band level for pure single-band tones")
	field.free()
	camera.free()


func _check_audio_pipeline_gating(settings: Node) -> void:
	settings.last_file = ""
	settings.prefer_desktop = true
	settings.resume_playback = false
	settings.hide_menu_on_play = false
	settings.music_visualizer = true
	settings.immersive_music_visualizer = false
	settings.music_visualizer_mode = 0
	settings.volume = 100
	settings.muted = false
	settings.audio_delay = 0.25
	settings.playback_speed = 1.5
	var dir := ProjectSettings.globalize_path("user://reg_check_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var wav := dir.path_join("tone.wav")
	check(OS.execute("ffmpeg", ["-v", "error", "-y", "-f", "lavfi", "-i", "aevalsrc=0.4*sin(2*PI*220*t)|0.4*sin(2*PI*330*t):s=48000:d=8", "-c:a", "pcm_s16le", wav]) == 0, "regression wav fixture generated")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	check(await main.player.open(wav), "regression wav opens")
	settings.apply("audio_delay", 0.25)
	main.panel.hide()
	main.player.paused = false
	await create_timer(0.6).timeout
	var viz: Node = main.music_visualizer
	var field: Node = main.resonance_field
	check(not viz.map_requested, "offline music analysis skips when immersive visualizer is off")
	check(not viz.capturing, "audio capture disabled for compact spectrum bar")
	check(not viz.analyzer_enabled, "godot spectrum analyzer disabled while native VpxResonance is active")
	settings.apply("immersive_music_visualizer", true)
	settings.apply("visualizer_preset", field.STEREO_START + 30)
	await create_timer(0.25).timeout
	check(viz.map_requested, "offline music analysis starts when immersive visualizer enables")
	check(not viz.capturing, "audio capture stays disabled on non-scope studio preset")
	var expected_time: float = main.player.stream_position - settings.audio_delay - viz._analysis_delay() * settings.playback_speed
	check(absf(field.music_time - expected_time) < 0.08, "music_time accounts for audio_delay and playback_speed (%.3f vs %.3f)" % [field.music_time, expected_time])
	settings.apply("visualizer_preset", field.STEREO_START + 1)
	await create_timer(0.15).timeout
	check(viz.capturing, "audio capture enables on scope preset")
	settings.apply("visualizer_preset", field.LIVE_START)
	await create_timer(0.15).timeout
	check(viz.capturing, "audio capture enables on waveform preset")
	main.player.stop()
	main.free()
	DirAccess.remove_absolute(wav)
	DirAccess.remove_absolute(dir)
