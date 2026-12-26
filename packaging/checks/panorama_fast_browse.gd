extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func frames(count := 6) -> void:
	for i in count:
		await process_frame


func _make_jpeg(path: String, width: int, height: int, color: Color) -> void:
	var img := Image.create(width, height, false, Image.FORMAT_RGB8)
	img.fill(color)
	img.save_jpg(path, 0.85)


func _send_key(code: Key, pressed: bool, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.resume_playback = false
	settings.auto_crop = false
	settings.shuffle = false

	var dir := ProjectSettings.globalize_path("user://fast_pano_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var files := PackedStringArray()
	var colors := [Color(0.8, 0.2, 0.2), Color(0.2, 0.8, 0.2), Color(0.2, 0.3, 0.9), Color(0.9, 0.8, 0.2), Color(0.8, 0.2, 0.8), Color(0.2, 0.8, 0.8), Color(0.9, 0.5, 0.2), Color(0.5, 0.5, 0.9)]
	for i in colors.size():
		var p := dir.path_join("pano_%02d_360.jpg" % i)
		_make_jpeg(p, 5120 if i == 3 else 2048, 2560 if i == 3 else 1024, colors[i])
		files.append(p)

	var p_full := VPXPanorama.new()
	check(p_full.start(PackedStringArray([files[3]]), VPXPanorama.LAYOUT_TILED, true, 0) == OK, "full panorama start")
	while p_full.poll() == VPXPanorama.STATUS_LOADING:
		await process_frame
	var full_info := p_full.get_info()
	check(not bool(full_info.get("preview", true)) and int(full_info["width"]) == 5120 and int(full_info["scale_denom"]) == 1, "full panorama decodes at native 5120x2560")

	var p_prev := VPXPanorama.new()
	check(p_prev.start(PackedStringArray([files[3]]), VPXPanorama.LAYOUT_TILED, true, 1280) == OK, "preview panorama start")
	while p_prev.poll() == VPXPanorama.STATUS_LOADING:
		await process_frame
	var prev_info := p_prev.get_info()
	check(bool(prev_info.get("preview", false)) and int(prev_info["width"]) <= 1280 and int(prev_info["source_width"]) == 5120 and int(prev_info["scale_denom"]) >= 4, "preview panorama downscales cleanly and keeps source_width")
	check(int(prev_info["vram_bytes"]) < int(full_info["vram_bytes"]) / 4, "preview panorama uses much less VRAM")

	var sh: RefCounted = load("res://scripts/shuffle.gd").new()
	sh.sync(files, files[0])
	var peeked: Array = sh.peek_ahead(4)
	check(peeked.size() == 4, "shuffle peek_ahead returns 4 entries")
	var matched := true
	for item in peeked:
		if sh.next() != item:
			matched = false
	check(matched, "shuffle next() matches peek_ahead() order exactly")

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(10)
	main.ui.playlist = files
	main.ui.playlist_index = load("res://scripts/library_scanner.gd").index_of(files)
	main.panel.close()
	await frames(10)

	check(await main.player.open(files[0]), "first panorama opens")
	await frames(6)
	check(await main.player.open(files[1]), "second panorama opens")
	await frames(4)
	check(main.player.panorama_cache.warm.has(files[0]), "previous panorama stays warm in LRU cache instead of re-decoding")

	var t0 := Time.get_ticks_msec()
	check(await main.player.open(files[0]), "back-step opens from warm cache")
	var back_ms := Time.get_ticks_msec() - t0
	check(back_ms < 50 and int(main.player.image_info.get("total_msec", 999)) <= 10, "back-step from warm cache is instant (%d ms)" % back_ms)

	var stepper_cls: GDScript = load("res://scripts/panorama_stepper.gd")
	var stepper: RefCounted = main.panorama_stepper
	check(is_equal_approx(stepper.step_interval(0.22, false), stepper_cls.IMAGE_START_INTERVAL), "hold starts at start interval")
	check(is_equal_approx(stepper.step_interval(1.0, false), stepper_cls.IMAGE_CRUISE_INTERVAL), "hold ramps to 8/sec cruise interval")
	check(is_equal_approx(stepper.step_interval(0.5, true), stepper_cls.IMAGE_TURBO_INTERVAL), "shift turbo runs at turbo interval")

	main.player.set_rapid_browse(true)
	check(await main.player.open(files[3]), "rapid browse opens 5K image")
	check(bool(main.player.image_info.get("preview", false)) and int(main.player.image_info["width"]) == 2560, "rapid browse opens 5K image in fast preview-LOD")
	await frames(6)
	var cached_pref: Array = main.player.prefetched.keys()
	check(cached_pref.size() >= 2, "rapid browse prefetches multiple panoramas ahead (%d)" % cached_pref.size())
	main.player.set_rapid_browse(false)
	var upgrade_deadline := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < upgrade_deadline and bool(main.player.image_info.get("preview", false)):
		await process_frame
	check(not bool(main.player.image_info.get("preview", false)) and int(main.player.image_info["width"]) == 5120, "landed preview upgrades silently to full resolution on settle")

	_send_key(KEY_END, true)
	await frames(6)
	_send_key(KEY_END, false)
	check(main.player.current_path == files[files.size() - 1], "End jumps to last panorama")

	_send_key(KEY_HOME, true)
	await frames(6)
	_send_key(KEY_HOME, false)
	check(main.player.current_path == files[0], "Home jumps to first panorama")

	_send_key(KEY_5, true)
	await frames(6)
	_send_key(KEY_5, false)
	check(main.player.current_path == files[4], "digit 5 jumps to 50% of panorama set")

	_send_key(KEY_N, true)
	await frames(2)
	check(main.held_step_key == KEY_N, "holding N engages held step on panoramas")
	_send_key(KEY_N, false)
	await frames(2)
	check(main.held_step_key == KEY_NONE, "releasing N clears held step")

	_send_key(KEY_PAGEDOWN, true)
	await frames(2)
	check(main.held_step_key == KEY_PAGEDOWN, "holding PageDown engages held step on panoramas")
	_send_key(KEY_PAGEDOWN, false)
	await frames(2)
	check(not main.panel.is_open() and main.get("panorama_strip") == null, "rapid panorama browsing does not pop up a strip or menu")

	main.queue_free()
	await frames(6)
	for f in files:
		DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(dir)
	print("RESULT: panorama_fast_browse checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
