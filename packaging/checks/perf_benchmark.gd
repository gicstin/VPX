extends SceneTree

var results := {}


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func _median(values: Array[float]) -> float:
	values.sort()
	return values[values.size() / 2]


func _bench_us(action: Callable, iters := 200, samples := 7) -> float:
	action.call()
	var runs: Array[float] = []
	for s in samples:
		var t0 := Time.get_ticks_usec()
		for i in iters:
			action.call()
		runs.append(float(Time.get_ticks_usec() - t0) / float(iters))
	return _median(runs)


func _run() -> void:
	create_timer(120).timeout.connect(func() -> void: printerr("FAIL: perf_benchmark timeout"); quit(2))
	var args := OS.get_cmdline_user_args()
	var mode := "cpu"
	var out_path := ""
	for i in args.size():
		if args[i] == "--gpu":
			mode = "gpu"
		elif args[i] == "--out" and i + 1 < args.size():
			out_path = args[i + 1]
	if mode == "gpu":
		await _run_gpu()
	else:
		await _run_cpu()
	if not out_path.is_empty():
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(results, "\t"))
	for k in results:
		print("PERF %s = %s" % [k, str(results[k])])
	quit(0)


func _make_test_video(dir: String) -> String:
	var path := dir.path_join("bench_1080p.mp4")
	var out := []
	OS.execute("ffmpeg", [
		"-hide_banner", "-loglevel", "error", "-y",
		"-f", "lavfi", "-i", "testsrc2=size=3840x2160:rate=30:duration=6",
		"-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-g", "30",
		path
	], out)
	return path


func _make_srt(dir: String, count: int) -> String:
	var path := dir.path_join("bench_3k.srt")
	var lines := PackedStringArray()
	for i in count:
		var t0 := i * 2
		var t1 := t0 + 1
		lines.append("%d\n%02d:%02d:%02d,000 --> %02d:%02d:%02d,800\nSubtitle line %d with sample text\n" % [
			i + 1, t0 / 3600, (t0 / 60) % 60, t0 % 60,
			t1 / 3600, (t1 / 60) % 60, t1 % 60, i
		])
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	return path


func _run_cpu() -> void:
	var work := OS.get_user_data_dir().path_join("perf_bench_work")
	DirAccess.make_dir_recursive_absolute(work)

	var video := _make_test_video(work)
	if FileAccess.file_exists(video) and ClassDB.class_exists(&"VPXMediaTools"):
		var tools = ClassDB.instantiate(&"VPXMediaTools")
		var probe_runs: Array[float] = []
		for i in 5:
			var t0 := Time.get_ticks_usec()
			tools.probe(video)
			probe_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		results["media_probe_2d_ms"] = snappedf(_median(probe_runs), 0.01)

		var scrub_runs: Array[float] = []
		for r in 3:
			var t0 := Time.get_ticks_usec()
			for k in 10:
				tools.extract_frame(video, work.path_join("tile_%d.jpg" % k), float(k) * 0.5 + 0.1, Rect2i(), Vector2i(320, 180), true, false, false, false, 80)
			scrub_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		results["media_scrub_10_ms"] = snappedf(_median(scrub_runs), 0.01)

	var lib_dir := work.path_join("lib10k")
	DirAccess.make_dir_recursive_absolute(lib_dir)
	for i in 10000:
		var f := FileAccess.open(lib_dir.path_join("clip_%05d.mp4" % i), FileAccess.WRITE)
		f.close()
	var scanner: Node = load("res://scripts/library_scanner.gd").new()
	scanner.extensions = ["mp4", "mkv", "webm", "mov", "avi", "m4v", "ts", "jpg", "png", "mp3", "flac"]
	root.add_child(scanner)
	var scan_runs: Array[float] = []
	var scan_count := 0
	for r in 5:
		var t0 := Time.get_ticks_usec()
		var serial: int = scanner.folder(lib_dir, 0, PackedStringArray())
		while true:
			var res: Dictionary = await scanner.finished
			if res["serial"] == serial and res["done"]:
				scan_count = res["files"].size()
				break
		scan_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
	results["library_scan_sort_10k_ms"] = snappedf(_median(scan_runs), 0.01)
	results["library_scan_count"] = scan_count
	await process_frame
	root.remove_child(scanner)
	scanner.queue_free()

	if ClassDB.class_exists(&"VPXMusicAnalysis"):
		var synth_script := load("res://packaging/checks/music_synth.gd")
		var synth = synth_script.new(128.0, 160)
		synth.four_on_floor(0, 160)
		synth.offbeat_hats(0, 160)
		synth.backbeat(0, 160)
		synth.normalise()
		var analyzer = ClassDB.instantiate(&"VPXMusicAnalysis")
		var ma_runs: Array[float] = []
		for r in 3:
			var t0 := Time.get_ticks_usec()
			analyzer.analyze_samples(synth.samples, synth_script.RATE)
			ma_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		results["music_analysis_5min_ms"] = snappedf(_median(ma_runs), 0.1)

	if ClassDB.class_exists(&"VPXSubtitles"):
		var srt := _make_srt(work, 3000)
		var sub_load_runs: Array[float] = []
		var sub = ClassDB.instantiate(&"VPXSubtitles")
		for r in 5:
			var t0 := Time.get_ticks_usec()
			sub.load_file(srt)
			sub_load_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		results["subtitles_load_3k_ms"] = snappedf(_median(sub_load_runs), 0.01)
		var t0 := Time.get_ticks_usec()
		for i in 10000:
			sub.get_active(float(i % 6000) * 1000.0)
		results["subtitles_active_10k_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.01)

	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.last_directory = ""
	settings.prefer_desktop = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame

	var mv = main.music_visualizer
	results["visualizer_paused_reset_us"] = snappedf(_bench_us(func() -> void: mv._reset_waveform(), 100, 7), 0.1)

	var rf = main.resonance_field
	rf.set_active(true)
	var data := PackedFloat32Array()
	data.resize(rf.BANDS * rf.ROWS)
	for i in data.size():
		data[i] = float(i % 17) / 17.0
	var wave := PackedFloat32Array()
	wave.resize(512)
	for i in 512:
		wave[i] = sin(float(i) * 0.1) * 0.5
	var features := {"channels": 2, "spatial": false, "rms": 0.4, "correlation": 0.6}
	var world_idx := -1
	for idx in settings.VISUALIZER_PRESETS.size():
		rf.preset_index = idx
		if rf.is_world_scene():
			world_idx = idx
			break
	if world_idx >= 0:
		settings.apply("visualizer_preset", world_idx)
		await process_frame
		results["visualizer_world_frame_us"] = snappedf(_bench_us(func() -> void:
			data[0] = 0.5 if data[0] < 0.25 else 0.1
			rf.feed(data, features)
			rf.feed_waveform(wave)
			rf.feed_scope(wave)
			rf._process(1.0 / 90.0), 40, 7), 0.1)
	rf.set_active(false)

	var tb = main.desktop_view.title_bar
	results["title_bar_frame_us"] = snappedf(_bench_us(func() -> void: tb._process(1.0 / 90.0), 400, 7), 0.1)

	var accent_a := Color("70c9dc")
	var accent_b := Color("f09cc6")
	var accent_runs: Array[float] = []
	for r in 5:
		var t0 := Time.get_ticks_usec()
		VpxTheme.set_accent(accent_b if r % 2 == 0 else accent_a)
		accent_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
	results["theme_accent_rebuild_ms"] = snappedf(_median(accent_runs), 0.01)

	var picker_t0 := Time.get_ticks_usec()
	var picker: Control = load("res://scripts/visualizer_picker.gd").new()
	picker.setting = &"visualizer_preset"
	picker.options = PackedStringArray(settings.VISUALIZER_PRESETS)
	main.ui.add_child(picker)
	picker._toggle_gallery()
	await process_frame
	results["picker_build_gallery_ms"] = snappedf((Time.get_ticks_usec() - picker_t0) / 1000.0, 0.01)
	var mats := {}
	var walk: Array[Node] = [picker]
	while not walk.is_empty():
		var n: Node = walk.pop_back()
		if n is TextureRect and n.material != null:
			mats[n.material.get_instance_id()] = true
		for c in n.get_children():
			walk.append(c)
	results["picker_unique_materials"] = mats.size()
	picker.queue_free()

	var mc = main.photo_bar.root
	results["music_controls_refresh_us"] = snappedf(_bench_us(func() -> void: mc.refresh(), 300, 7), 0.1)

	var scroll := ScrollContainer.new()
	scroll.size = Vector2(1200, 720)
	main.ui.add_child(scroll)
	var grid = load("res://scripts/virtual_grid.gd").new()
	var MediaCardScript = load("res://scripts/media_card.gd")
	scroll.add_child(grid)
	grid.size = Vector2(1200, 720)
	grid.setup(scroll, 4, 12, 12,
		func(w: float) -> float: return MediaCardScript.height_for(w, 0),
		func(key: String, parent: Control) -> Control:
			var recycled: Control = parent.pop_recycled()
			if recycled != null:
				recycled.rebind_card(key)
				return recycled
			var card = MediaCardScript.new()
			parent.add_child(card)
			card.setup(key, false, 0, func() -> bool: return false)
			return card,
		func(_key: String, _ctrl: Control) -> void: pass)
	var gitems := PackedStringArray()
	for i in 2000:
		gitems.append("/tmp/fake_video_%04d_180_SBS.mp4" % i)
	grid.set_items(gitems)
	for s in 50:
		grid.sync()
		if not grid.pending():
			break
	var sg_t0 := Time.get_ticks_usec()
	for step in 40:
		grid.position.y = -float(step * 420)
		for s in 20:
			grid.sync()
			if not grid.pending():
				break
	results["virtual_grid_scroll_40_ms"] = snappedf((Time.get_ticks_usec() - sg_t0) / 1000.0, 0.01)
	scroll.queue_free()

	main.queue_free()
	await process_frame


func _make_yuv_textures() -> Array:
	var iy := Image.create(1920, 1080, false, Image.FORMAT_R8)
	iy.fill(Color(0.55, 0, 0, 1))
	var iu := Image.create(960, 540, false, Image.FORMAT_R8)
	iu.fill(Color(0.45, 0, 0, 1))
	var iv := Image.create(960, 540, false, Image.FORMAT_R8)
	iv.fill(Color(0.6, 0, 0, 1))
	return [ImageTexture.create_from_image(iy), ImageTexture.create_from_image(iu), ImageTexture.create_from_image(iv)]


func _measure_vp_gpu(vp: SubViewport, warmup := 10, frames := 30) -> float:
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for i in warmup:
		await process_frame
	var times: Array[float] = []
	for i in frames:
		await process_frame
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	return snappedf(_median(times), 0.001)


func _run_gpu() -> void:
	var yuv := _make_yuv_textures()

	var vp1 := SubViewport.new()
	vp1.size = Vector2i(3840, 2160)
	vp1.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp1.own_world_3d = true
	var cam1 := Camera3D.new()
	cam1.position = Vector3(0, 0, 1.5)
	vp1.add_child(cam1)
	var mesh1 := MeshInstance3D.new()
	var quad1 := QuadMesh.new()
	quad1.size = Vector2(4.0, 2.25)
	mesh1.mesh = quad1
	var mat1 := ShaderMaterial.new()
	mat1.shader = load("res://shaders/screen.gdshader")
	mat1.set_shader_parameter("plane_y", yuv[0])
	mat1.set_shader_parameter("plane_c", yuv[1])
	mat1.set_shader_parameter("plane_c2", yuv[2])
	mat1.set_shader_parameter("projection", 0)
	mat1.set_shader_parameter("stereo_layout", 0)
	mesh1.material_override = mat1
	vp1.add_child(mesh1)
	root.add_child(vp1)
	results["gpu_screen_4k_ms"] = await _measure_vp_gpu(vp1)
	mat1.set_shader_parameter("transfer_function", 1)
	mat1.set_shader_parameter("wide_gamut", true)
	mat1.set_shader_parameter("sharpness", 1.5)
	results["gpu_screen_hdr_sharp_4k_ms"] = await _measure_vp_gpu(vp1)
	vp1.free()
	await process_frame

	await _bench_gpu_cinema(yuv)
	await _bench_gpu_ui_panel(yuv)
	await _bench_gpu_world()
	await _bench_gpu_desktop_glass()


func _bench_gpu_cinema(yuv: Array) -> void:
	var vp2g := SubViewport.new()
	vp2g.size = Vector2i(3840, 2160)
	vp2g.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp2g.own_world_3d = true
	var cam2g := Camera3D.new()
	cam2g.position = Vector3(0, 1.6, 0)
	vp2g.add_child(cam2g)
	var room_g = load("res://scripts/cinema_room.gd").new()
	vp2g.add_child(room_g)
	root.add_child(vp2g)
	room_g.visible = true
	room_g.set_process(false)
	room_g.glow_material.set_shader_parameter("plane_y", yuv[0])
	room_g.glow_material.set_shader_parameter("plane_c", yuv[1])
	room_g.glow_material.set_shader_parameter("plane_c2", yuv[2])
	room_g.glow_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	room_g._update_glow_cells(Vector3(0, 1.8, -5.0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector2(2.6, 1.45), 0.15)
	room_g.room_material.set_shader_parameter("screen_center", Vector3(0, 1.8, -5.0))
	room_g.room_material.set_shader_parameter("screen_right", Vector3(1, 0, 0))
	room_g.room_material.set_shader_parameter("screen_up", Vector3(0, 1, 0))
	room_g.room_material.set_shader_parameter("screen_half", Vector2(2.6, 1.45))
	room_g.room_material.set_shader_parameter("screen_curve", 0.15)
	room_g.room_material.set_shader_parameter("video_glow", true)
	room_g.room_material.set_shader_parameter("house_lights", 0.22)
	results["gpu_cinema_4k_glowmap_ms"] = await _measure_vp_gpu(vp2g)
	var screen_m := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(5.2, 2.9)
	screen_m.mesh = sq
	screen_m.position = Vector3(0, 1.8, -5.0)
	var smat := ShaderMaterial.new()
	smat.shader = load("res://shaders/screen_opaque.gdshader")
	smat.render_priority = -16
	smat.set_shader_parameter("plane_y", yuv[0])
	smat.set_shader_parameter("plane_c", yuv[1])
	smat.set_shader_parameter("plane_c2", yuv[2])
	screen_m.material_override = smat
	vp2g.add_child(screen_m)
	results["gpu_cinema_plus_screen_4k_ms"] = await _measure_vp_gpu(vp2g)
	vp2g.free()
	await process_frame


func _bench_gpu_ui_panel(yuv: Array) -> void:
	var vp3 := SubViewport.new()
	vp3.size = Vector2i(3840, 2160)
	vp3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp3.own_world_3d = true
	var cam3 := Camera3D.new()
	cam3.position = Vector3(0, 0, 1.5)
	vp3.add_child(cam3)
	var ui_img := Image.create(3108, 1920, false, Image.FORMAT_RGBA8)
	ui_img.fill(Color(0.1, 0.12, 0.15, 0.85))
	var ui_tex := ImageTexture.create_from_image(ui_img)
	var mesh3 := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var u0 := float(i) / 32.0
		var u1 := float(i + 1) / 32.0
		var x0 := (u0 - 0.5) * 3.0
		var x1 := (u1 - 0.5) * 3.0
		st.set_uv(Vector2(u0, 0)); st.add_vertex(Vector3(x0, 0.9, 0))
		st.set_uv(Vector2(u1, 0)); st.add_vertex(Vector3(x1, 0.9, 0))
		st.set_uv(Vector2(u1, 1)); st.add_vertex(Vector3(x1, -0.9, 0))
		st.set_uv(Vector2(u0, 0)); st.add_vertex(Vector3(x0, 0.9, 0))
		st.set_uv(Vector2(u1, 1)); st.add_vertex(Vector3(x1, -0.9, 0))
		st.set_uv(Vector2(u0, 1)); st.add_vertex(Vector3(x0, -0.9, 0))
	mesh3.mesh = st.commit()
	var mat3 := ShaderMaterial.new()
	mat3.shader = load("res://shaders/ui_panel.gdshader")
	mat3.set_shader_parameter("panel_texture", ui_tex)
	mat3.set_shader_parameter("plane_y", yuv[0])
	mat3.set_shader_parameter("plane_c", yuv[1])
	mat3.set_shader_parameter("plane_c2", yuv[2])
	mat3.set_shader_parameter("video_glow", true)
	mat3.set_shader_parameter("glass_strength", 1.0)
	mesh3.material_override = mat3
	vp3.add_child(mesh3)
	root.add_child(vp3)
	results["gpu_ui_panel_4k_ms"] = await _measure_vp_gpu(vp3)
	vp3.free()
	await process_frame


func _bench_gpu_world() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(3840, 2160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	var cam := Camera3D.new()
	cam.fov = 90.0
	vp.add_child(cam)
	var settings := root.get_node("Settings")
	settings.visualizer_quality = 3
	var field = load("res://scripts/resonance_field.gd").new()
	field.camera = cam
	vp.add_child(field)
	root.add_child(vp)
	field.set_process(false)
	field.set_active(true)
	var idx: int = settings.VISUALIZER_PRESETS.find("Valley of Sources")
	if idx >= 0:
		settings.apply("visualizer_preset", idx)
	var data := PackedFloat32Array()
	data.resize(2400)
	for b in 48:
		data[b] = 0.7
		data[48 + b] = 0.5
	for f in 15:
		field.feed(data, {"channels": 2, "rms": 0.35, "width": 0.5, "onset": 0.2 if f == 0 else 0.0})
		field.clock += 1.0 / 60.0
		field._process(1.0 / 60.0)
	results["gpu_world_4k_ms"] = await _measure_vp_gpu(vp)
	field.set_active(false)
	vp.free()
	await process_frame


func _bench_gpu_desktop_glass() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(3840, 2160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.disable_3d = true
	var bg := ColorRect.new()
	bg.size = Vector2(3840, 2160)
	bg.color = Color(0.18, 0.24, 0.32, 1.0)
	vp.add_child(bg)
	var ph := load("res://scripts/perf_helpers.gd")
	var copy: BackBufferCopy = ph.add_glass_copy(vp)
	var osd_img := Image.create(1200, 140, false, Image.FORMAT_RGBA8)
	osd_img.fill(Color(0.08, 0.1, 0.14, 0.85))
	var osd_rect := TextureRect.new()
	osd_rect.texture = ImageTexture.create_from_image(osd_img)
	osd_rect.position = Vector2(1320, 1940)
	osd_rect.size = Vector2(1200, 140)
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/desktop_glass.gdshader")
	gmat.set_shader_parameter("glass_strength", 1.0)
	osd_rect.material = gmat
	vp.add_child(osd_rect)
	var empty := Control.new()
	empty.visible = false
	vp.add_child(empty)
	ph.sync_glass_copy(copy, empty, osd_rect, empty)
	root.add_child(vp)
	results["gpu_desktop_glass_osd_4k_ms"] = await _measure_vp_gpu(vp)
	vp.free()
	await process_frame
