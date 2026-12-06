extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func until(predicate: Callable, timeout_sec := 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	var SettingsBackup = load("res://scripts/settings_backup.gd")
	var CinemaRoom = load("res://scripts/cinema_room.gd")
	var PanoramaScene = load("res://scripts/panorama_scene.gd")
	var settings := root.get_node("Settings")
	settings.prefer_desktop = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var room
	var pano
	for child in main.get_children():
		if is_instance_of(child, CinemaRoom):
			room = child
		elif is_instance_of(child, PanoramaScene):
			pano = child
	check(room != null and pano != null, "main instantiates CinemaRoom and PanoramaScene")
	if room == null or pano == null:
		quit(1)
		return
	check(room.mesh is ArrayMesh and room.mesh.get_surface_count() == 1, "CinemaRoom builds single-surface architectural mesh")
	main.screen.flat_desktop = false
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("background", settings.Background.CINEMA)
	settings.apply("screen_curve", 0.0)
	await process_frame
	await process_frame
	check(room.visible, "CinemaRoom visible in Cinema mode")
	check(not pano.visible, "PanoramaScene hidden in Cinema mode")
	check(is_equal_approx(float(room.room_material.get_shader_parameter("screen_curve")), 0.0), "CinemaRoom screen_curve is 0 when flat")
	settings.apply("screen_curve", 0.75)
	await process_frame
	await process_frame
	var expected_curve: float = main.screen.curve_inverse_radius()
	var room_curve := float(room.room_material.get_shader_parameter("screen_curve"))
	check(expected_curve > 0.2 and is_equal_approx(room_curve, expected_curve), "CinemaRoom screen_curve matches curved screen inverse radius (%.4f vs %.4f)" % [room_curve, expected_curve])
	var dir := OS.get_user_data_dir().path_join("scene_check")
	DirAccess.make_dir_recursive_absolute(dir)
	var exr_path := _write_exr(dir.path_join("studio.exr"))
	var hdr_path := _write_hdr(dir.path_join("sky.hdr"))
	var png_path := _write_png(dir.path_join("pano.png"))
	settings.apply("background", settings.Background.PANORAMA)
	settings.apply("scene_panorama_path", exr_path)
	settings.apply("scene_panorama_exposure", 1.5)
	settings.apply("scene_panorama_brightness", 0.7)
	settings.apply("scene_panorama_yaw", 45.0)
	var exr_ready := await until(func() -> bool: return pano.loaded_path == exr_path)
	check(exr_ready, "PanoramaScene loads EXR asynchronously")
	check(pano.visible and not room.visible, "PanoramaScene visible and CinemaRoom hidden in Panorama mode")
	check(int(pano.scene_material.get_shader_parameter("picture_source")) == 1, "EXR binds as tiled panorama")
	check(int(pano.scene_material.get_shader_parameter("transfer_function")) == PanoramaScene.TRANSFER_SCENE_LINEAR and pano.is_hdr, "EXR uses HDR scene-linear transfer")
	check(is_equal_approx(float(pano.scene_material.get_shader_parameter("hdr_exposure")), pow(2.0, 1.5)), "PanoramaScene applies HDR exposure")
	check(is_equal_approx(float(pano.scene_material.get_shader_parameter("scene_brightness")), 0.7), "PanoramaScene applies brightness")
	check(main.ui.sync_panorama_row.visible and main.ui.sync_panorama_exposure.visible and main.ui.sync_panorama_value.text == "studio.exr", "UI shows Panorama controls and EXR exposure")
	settings.apply("scene_panorama_path", hdr_path)
	var hdr_ready := await until(func() -> bool: return pano.loaded_path == hdr_path)
	check(hdr_ready and pano.is_hdr and int(pano.scene_material.get_shader_parameter("transfer_function")) == PanoramaScene.TRANSFER_SCENE_LINEAR, "PanoramaScene loads Radiance HDR as HDR")
	settings.apply("scene_panorama_path", png_path)
	var png_ready := await until(func() -> bool: return pano.loaded_path == png_path)
	check(png_ready and not pano.is_hdr and int(pano.scene_material.get_shader_parameter("transfer_function")) == 0, "PanoramaScene loads PNG as SDR")
	check(not main.ui.sync_panorama_exposure.visible, "UI hides HDR exposure for SDR panorama")
	check(settings.profiles.save_current("HDRI Room"), "ViewProfiles saves Panorama scene profile")
	var backup_path := dir.path_join("backup.cfg")
	var exported: Dictionary = SettingsBackup.export_settings(backup_path)
	check(exported.get("ok", false), "SettingsBackup exports Panorama scene settings")
	settings.apply("background", settings.Background.BLACK)
	settings.apply("scene_panorama_path", "")
	settings.apply("scene_panorama_yaw", 0.0)
	var imported: Dictionary = SettingsBackup.import_settings(backup_path)
	check(imported.get("ok", false) and settings.background == settings.Background.PANORAMA and settings.scene_panorama_path == png_path and is_equal_approx(settings.scene_panorama_yaw, 45.0), "SettingsBackup restores Panorama scene settings")
	settings.apply("background", settings.Background.BLACK)
	check(settings.profiles.select(settings.profiles.entries[0]["id"]) and settings.background == settings.Background.PANORAMA and settings.scene_panorama_path == png_path, "ViewProfiles restores Panorama scene settings")
	main.queue_free()
	await process_frame
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _write_exr(path: String) -> String:
	var img := Image.create_empty(64, 32, false, Image.FORMAT_RGBH)
	img.fill(Color(0.25, 0.35, 0.5))
	check(img.save_exr(path) == OK, "write test EXR")
	return path


func _write_png(path: String) -> String:
	var img := Image.create_empty(64, 32, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2, 0.4, 0.6))
	check(img.save_png(path) == OK, "write test PNG")
	return path


func _write_hdr(path: String) -> String:
	var out := PackedByteArray()
	out.append_array("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 32 +X 64\n".to_ascii_buffer())
	for _i in 64 * 32:
		out.append_array(PackedByteArray([128, 140, 160, 128]))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(out)
	file.close()
	check(FileAccess.file_exists(path), "write test HDR")
	return path
