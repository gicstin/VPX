extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 4) -> void:
	for _i in n:
		await process_frame


func _encode_mp4(path: String) -> bool:
	var args := ["-y", "-f", "lavfi", "-i", "color=c=0x224466:s=160x90:r=10:d=1.2", "-c:v", "libx264", "-g", "10", "-pix_fmt", "yuv420p", path]
	return OS.execute("ffmpeg", args, [], true) == 0 and FileAccess.file_exists(path)


func _wait_probe_idle(player: Node) -> void:
	var deadline := Time.get_ticks_msec() + 4000
	while player.probe_wanted and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(3)


func _run() -> void:
	create_timer(90).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	var scanner: GDScript = load("res://scripts/file_format_scanner.gd")
	var tmp_dir := OS.get_data_dir().path_join("rename_e2e_test")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var raw_mp4 := tmp_dir.path_join("raw_clip.mp4")
	check(_encode_mp4(raw_mp4), "encoded raw_clip.mp4 fixture")

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	var player: Node = main.player
	var rename: Node = main.ui.media_rename
	settings.hide_menu_on_play = false
	settings.auto_detect = true

	var fp: String = scanner.fingerprint(raw_mp4)
	scanner.put_cached(fp, {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO, "confidence": 0.99, "reason": "Picture geometry"})
	check(await player.open(raw_mp4), "opened raw_clip.mp4")
	await _wait_probe_idle(player)

	settings.select_format(settings.ProjectionMode.EAC, settings.Stereo.MONO)
	await frames(2)
	var saved_eac: Variant = library.get_pref(raw_mp4, "format")
	check(saved_eac is Dictionary and int(saved_eac.get("projection", -1)) == settings.ProjectionMode.EAC, "manual EAC override saved on raw_clip.mp4")

	var eac_target := tmp_dir.path_join("raw_clip_EAC_MONO.mp4")
	var res_a: Dictionary = await rename.rename_current("raw_clip_EAC_MONO.mp4")
	await _wait_probe_idle(player)
	check(bool(res_a.get("ok", false)) and FileAccess.file_exists(eac_target) and not FileAccess.file_exists(raw_mp4), "Scenario A rename moved raw_clip.mp4 -> raw_clip_EAC_MONO.mp4")
	check(scanner.get_cached(fp).is_empty(), "Scenario A rename erased stale fingerprint cache")
	check(library.get_pref(eac_target, "format") == null, "Scenario A rename dropped redundant format pref")
	settings.format_path = ""
	settings.apply("projection", settings.ProjectionMode.FLAT)
	check(await player.open(eac_target), "Scenario A cold-reopened renamed EAC video")
	await _wait_probe_idle(player)
	check(library.get_pref(eac_target, "format") == null and player.current_path == eac_target and settings.projection == settings.ProjectionMode.EAC, "Scenario A cold reopen detects EAC from filename without format pref")

	var undo_a: Dictionary = await rename.undo()
	await _wait_probe_idle(player)
	var restored_pref: Variant = library.get_pref(raw_mp4, "format")
	check(bool(undo_a.get("ok", false)) and FileAccess.file_exists(raw_mp4) and not FileAccess.file_exists(eac_target), "Scenario A undo restored raw_clip.mp4")
	check(restored_pref is Dictionary and int(restored_pref.get("projection", -1)) == settings.ProjectionMode.EAC, "Scenario A undo restored original EAC format pref")
	check(player.current_path == raw_mp4 and settings.projection == settings.ProjectionMode.EAC, "Scenario A undo reopened raw_clip.mp4 with EAC projection")

	settings.select_format(settings.ProjectionMode.EQUIRECT_180, settings.Stereo.SIDE_BY_SIDE)
	settings.apply("alpha_mask", settings.AlphaMask.STACKED_BELOW)
	await frames(2)
	var sb_target := tmp_dir.path_join("raw_clip_180_SBS.mp4")
	var res_b: Dictionary = await rename.rename_current("raw_clip_180_SBS.mp4")
	await _wait_probe_idle(player)
	var sb_pref: Variant = library.get_pref(sb_target, "format")
	check(bool(res_b.get("ok", false)) and sb_pref is Dictionary and int(sb_pref.get("alpha_mask", -1)) == settings.AlphaMask.STACKED_BELOW and settings.alpha_mask == settings.AlphaMask.STACKED_BELOW, "Scenario B preserves STACKED_BELOW format pref and live alpha on rename")
	var undo_b: Dictionary = await rename.undo()
	await _wait_probe_idle(player)
	check(bool(undo_b.get("ok", false)) and FileAccess.file_exists(raw_mp4), "Scenario B undo succeeded")

	settings.apply("alpha_mask", settings.AlphaMask.NONE)
	settings.select_format(settings.ProjectionMode.FLAT, settings.Stereo.MONO)
	player.detected_content_format = {"projection": settings.ProjectionMode.EQUIRECT_180, "stereo": settings.Stereo.SIDE_BY_SIDE, "confidence": 0.96, "reason": "Picture geometry"}
	await frames(2)
	var flat_target := tmp_dir.path_join("raw_clip_FLAT_MONO.mp4")
	var res_c: Dictionary = await rename.rename_current("raw_clip_FLAT_MONO.mp4")
	await _wait_probe_idle(player)
	var flat_pref: Variant = library.get_pref(flat_target, "format")
	check(bool(res_c.get("ok", false)) and flat_pref is Dictionary and int(flat_pref.get("projection", -1)) == settings.ProjectionMode.FLAT and settings.projection == settings.ProjectionMode.FLAT, "Scenario C preserves FLAT format pref and projection when probe conflicts")
	var undo_c: Dictionary = await rename.undo()
	await _wait_probe_idle(player)
	check(bool(undo_c.get("ok", false)) and FileAccess.file_exists(raw_mp4), "Scenario C undo succeeded")

	var photo := tmp_dir.path_join("photo_raw.png")
	var img := Image.create(128, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 128:
			var hi := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.85, 0.9, 0.95) if hi else Color(0.12, 0.25, 0.45))
	img.save_png(photo)
	check(await player.open(photo), "Scenario D opened photo_raw.png")
	await _wait_probe_idle(player)
	check(not player.probe_wanted, "Scenario D textured PNG finished probing without timeout")
	player.detected_content_format = {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO, "confidence": 0.95, "reason": "Picture geometry"}
	settings.select_format(settings.ProjectionMode.EQUIRECT_360, settings.Stereo.MONO)
	await frames(2)
	var photo_target := tmp_dir.path_join("photo_raw_360_MONO.png")
	var res_d: Dictionary = await rename.rename_current("photo_raw_360_MONO.png")
	await frames(4)
	check(bool(res_d.get("ok", false)) and FileAccess.file_exists(photo_target) and not FileAccess.file_exists(photo), "Scenario D renamed photo_raw.png -> photo_raw_360_MONO.png")
	check(library.get_pref(photo_target, "format") == null, "Scenario D dropped redundant format pref on image rename")
	check(player.detected_content_format.is_empty(), "Scenario D cleared stale detected_content_format on image rename")
	settings.format_path = ""
	settings.apply("projection", settings.ProjectionMode.FLAT)
	check(await player.open(photo_target), "Scenario D cold-reopened renamed 360 PNG")
	await _wait_probe_idle(player)
	check(settings.projection == settings.ProjectionMode.EQUIRECT_360, "Scenario D cold reopen detects EQUIRECT_360 on renamed PNG")

	main.queue_free()
	await frames(3)
	print("media_rename_format_e2e: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
