extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)


func _tick(main: Node, steps: int, dt := 0.016) -> void:
	for _i in steps:
		main._process(dt)
		main.screen._process(dt)
		if main._panorama_scene != null and main._panorama_scene.is_processing():
			main._panorama_scene._process(dt)


func _basis_angle_deg(a: Basis, b: Basis) -> float:
	if a.is_equal_approx(b):
		return 0.0
	return rad_to_deg(a.orthonormalized().get_rotation_quaternion().angle_to(b.orthonormalized().get_rotation_quaternion()))


func _make_compass_pano(path: String) -> void:
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var v := (float(y) + 0.5) / float(h)
		var lat := (0.5 - v) * PI
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var lon := (u - 0.5) * TAU
			var dir := Vector3(sin(lon) * cos(lat), sin(lat), -cos(lon) * cos(lat))
			img.set_pixel(x, y, Color(dir.x * 0.5 + 0.5, dir.y * 0.5 + 0.5, dir.z * 0.5 + 0.5))
	img.save_png(path)


func _center_dir(vp: Viewport) -> Vector3:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	return Vector3(c.r * 2.0 - 1.0, c.g * 2.0 - 1.0, c.b * 2.0 - 1.0).normalized()


func _check_video_follow(main: Node, settings: Node) -> void:
	settings.video_follow = true
	settings.follow_posture = false
	settings.lock_horizon = false
	var pano_modes := [
		settings.ProjectionMode.EQUIRECT_360,
		settings.ProjectionMode.EQUIRECT_180,
		settings.ProjectionMode.FISHEYE,
		settings.ProjectionMode.EAC,
		settings.ProjectionMode.CUBEMAP,
	]
	for mode in pano_modes:
		settings.apply("projection", mode)
		main.camera.position = Vector3(0.0, 1.6, 0.0)
		main.camera.basis = Basis.IDENTITY
		main.recenter(false)
		var start_basis: Basis = main.screen.global_basis
		main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
		_tick(main, 120)
		var drift_90 := _basis_angle_deg(start_basis, main.screen.global_basis)
		main.camera.basis = Basis(Vector3.UP, PI)
		_tick(main, 120)
		var drift_180 := _basis_angle_deg(start_basis, main.screen.global_basis)
		check(drift_90 < 0.01 and drift_180 < 0.01 and not main.video_gliding, "video_follow never moves panorama projection %d (drift %.3f/%.3f deg)" % [mode, drift_90, drift_180])
	settings.apply("projection", settings.ProjectionMode.FLAT)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	_tick(main, 60)
	check(main.video_gliding, "video_follow still starts gliding on flat screens")
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_360)
	_tick(main, 2)
	check(not main.video_gliding and is_zero_approx(main.video_glide_away_time), "switching to panorama cancels active flat video glide")
	settings.apply("projection", settings.ProjectionMode.FLAT)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	var flat_start: Basis = main.screen.global_basis
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	_tick(main, 200)
	var flat_moved := _basis_angle_deg(flat_start, main.screen.global_basis)
	check(flat_moved > 45.0, "video_follow still recenters flat screen when looking away (moved %.1f deg)" % flat_moved)
	settings.video_follow = false


func _check_follow_posture(main: Node, settings: Node) -> void:
	settings.video_follow = false
	settings.follow_posture = true
	settings.lock_horizon = false
	for mode in [settings.ProjectionMode.EQUIRECT_360, settings.ProjectionMode.EQUIRECT_180, settings.ProjectionMode.FISHEYE, settings.ProjectionMode.EAC, settings.ProjectionMode.CUBEMAP, settings.ProjectionMode.FLAT]:
		settings.apply("projection", mode)
		main.camera.basis = Basis.IDENTITY
		main.recenter(false)
		var start_basis: Basis = main.screen_anchor.global_basis
		var max_drift := 0.0
		for look_basis in [Basis(Vector3.RIGHT, deg_to_rad(45.0)), Basis(Vector3.RIGHT, deg_to_rad(-70.0)), Basis(Vector3.BACK, deg_to_rad(45.0)), Basis(Vector3.UP, deg_to_rad(-60.0)) * Basis(Vector3.RIGHT, deg_to_rad(40.0))]:
			main.camera.basis = look_basis
			_tick(main, 45)
			max_drift = maxf(max_drift, _basis_angle_deg(start_basis, main.screen_anchor.global_basis))
		check(max_drift < 0.01, "follow_posture never head-locks view while looking around (projection=%d drift=%.3f deg)" % [mode, max_drift])
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_360)
	main.camera.basis = Basis(Vector3.RIGHT, deg_to_rad(55.0))
	main.recenter(false)
	var reclined_basis: Basis = main.screen_anchor.global_basis
	check(main.reclined and _basis_angle_deg(reclined_basis, main.camera.global_basis) < 0.1, "explicit recenter while reclined aligns to gaze when follow_posture is on")
	main.camera.basis = Basis(Vector3.UP, deg_to_rad(-35.0)) * Basis(Vector3.RIGHT, deg_to_rad(25.0))
	_tick(main, 60)
	var reclined_drift := _basis_angle_deg(reclined_basis, main.screen_anchor.global_basis)
	check(reclined_drift < 0.01, "reclined view stays world-locked while looking around (drift %.3f deg)" % reclined_drift)
	settings.apply("lock_horizon", true)
	main.camera.basis = Basis(Vector3.RIGHT, deg_to_rad(55.0))
	main.recenter(false)
	check(not main.reclined and absf(main.screen_anchor.global_basis.z.y) < 0.001, "lock_horizon keeps recenter level even with follow_posture enabled")
	settings.apply("lock_horizon", false)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	main.camera.basis = Basis(Vector3.UP, deg_to_rad(-30.0)) * Basis(Vector3.RIGHT, deg_to_rad(40.0))
	main._on_opened(main.player.current_path)
	check(not main.reclined and absf(main.screen_anchor.global_basis.z.y) < 0.001, "auto-recenter on opening 360 panorama while looking up preserves level horizon")
	main.camera.basis = Basis(Vector3.RIGHT, deg_to_rad(55.0))
	main.recenter(false)
	check(main.reclined, "reclined state active before disabling follow_posture")
	settings.apply("follow_posture", false)
	check(not main.reclined, "disabling follow_posture clears reclined state")


func _check_vr_zoom_lock(main: Node, settings: Node) -> void:
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_360)
	settings.apply("picture_zoom", 1.0)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	_tick(main, 4)
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	_tick(main, 2)
	settings.preview_zoom(2.5)
	main.screen._process(0.016)
	var east_local: Vector3 = (main.screen.global_basis.inverse() * Vector3.RIGHT).normalized()
	check(rad_to_deg(main.screen.zoom_forward.angle_to(east_local)) < 0.5, "starting VR 360 zoom snaps zoom_forward to current gaze immediately")
	var anchored: Vector3 = main.screen.zoom_forward
	main.camera.basis = Basis(Vector3.UP, deg_to_rad(-125.0)) * Basis(Vector3.RIGHT, deg_to_rad(20.0))
	_tick(main, 90)
	var zoom_drift := rad_to_deg(anchored.angle_to(main.screen.zoom_forward))
	check(zoom_drift < 0.001, "VR 360 zoom_forward stays rock-solid while looking around (drift %.4f deg)" % zoom_drift)
	var world_zoom_before: Vector3 = (main.screen.global_basis * main.screen.zoom_forward).normalized()
	settings.angle_yaw = 30.0
	main._apply_grab_angles()
	var world_zoom_after: Vector3 = (main.screen.global_basis * main.screen.zoom_forward).normalized()
	check(rad_to_deg(world_zoom_before.angle_to(world_zoom_after)) < 0.1, "grab-dragging zoomed 360 panorama preserves world magnifying direction")
	settings.angle_yaw = 0.0
	main.screen.apply_angles()
	settings.apply("picture_zoom", 1.0)
	_tick(main, 4)
	main.camera.basis = Basis(Vector3.UP, PI * 0.5)
	settings.apply("picture_zoom", 2.0)
	_tick(main, 2)
	var west_local: Vector3 = (main.screen.global_basis.inverse() * Vector3.LEFT).normalized()
	check(rad_to_deg(main.screen.zoom_forward.angle_to(west_local)) < 0.5, "re-zooming from 1x after turning snaps zoom_forward to new gaze")
	main.camera.basis = Basis(Vector3.UP, deg_to_rad(30.0))
	main.screen.update_zoom_direction(main.camera.global_basis, 0.016, false)
	var desktop_expected: Vector3 = (main.screen.global_basis.inverse() * (-main.camera.global_basis.z)).normalized()
	check(rad_to_deg(main.screen.zoom_forward.angle_to(desktop_expected)) < 0.1, "desktop 360 zoom still follows camera direction for mouse panning")
	settings.apply("picture_zoom", 1.0)


func _check_panorama_scene(main: Node, settings: Node, pano_path: String) -> void:
	var pano = main._panorama_scene
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("background", settings.Background.PANORAMA)
	settings.apply("scene_panorama_yaw", 0.0)
	settings.apply("scene_panorama_brightness", 1.0)
	settings.apply("scene_panorama_path", pano_path)
	for _i in 60:
		_tick(main, 1)
		if pano.loaded_path == pano_path:
			break
		await process_frame
	check(pano.loaded_path == pano_path and pano.visible, "PanoramaScene loads test panorama")
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	_tick(main, 4)
	var start_yaw := float(pano.scene_material.get_shader_parameter("scene_yaw"))
	settings.video_follow = true
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	_tick(main, 220)
	var after_glide_yaw := float(pano.scene_material.get_shader_parameter("scene_yaw"))
	check(absf(after_glide_yaw - start_yaw) < 0.001, "PanoramaScene stays world-locked during and after flat screen video_follow glide (delta %.4f)" % absf(after_glide_yaw - start_yaw))
	settings.video_follow = false
	settings.follow_posture = true
	main.camera.basis = Basis(Vector3.RIGHT, deg_to_rad(50.0))
	_tick(main, 60)
	var after_pitch_yaw := float(pano.scene_material.get_shader_parameter("scene_yaw"))
	check(absf(after_pitch_yaw - start_yaw) < 0.001, "PanoramaScene stays world-locked when looking up with follow_posture enabled")
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	main.recenter(false)
	_tick(main, 2)
	var recentered_yaw := float(pano.scene_material.get_shader_parameter("scene_yaw"))
	check(absf(recentered_yaw - PI * 0.5) < 0.02, "explicit recenter syncs PanoramaScene anchor yaw (%.3f)" % recentered_yaw)
	settings.apply("scene_panorama_yaw", 45.0)
	_tick(main, 2)
	var offset_yaw := float(pano.scene_material.get_shader_parameter("scene_yaw"))
	check(absf(offset_yaw - (PI * 0.5 + deg_to_rad(45.0))) < 0.02, "scene_panorama_yaw offsets PanoramaScene cleanly")
	settings.follow_posture = false
	settings.apply("scene_panorama_yaw", 0.0)


func _check_look_gain(main: Node, settings: Node) -> void:
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_360)
	settings.apply("look_gain", 1.0)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	main.camera.basis = Basis(Vector3.UP, deg_to_rad(-60.0))
	_tick(main, 5)
	check(is_zero_approx(main.screen.view_yaw), "default look_gain 1.0x produces zero view_yaw rotation")
	settings.apply("look_gain", 2.0)
	main.desktop_mode = true
	_tick(main, 5)
	check(is_zero_approx(main.screen.view_yaw), "desktop mode ignores look_gain boost")
	main.desktop_mode = false
	settings.apply("look_gain", 1.0)


func _check_gpu_pixels(main: Node, settings: Node, pano_path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	settings.brightness = 1.0
	settings.gamma = 1.0
	settings.saturation = 1.0
	settings.sharpness_level = 0
	settings.apply("background", settings.Background.BLACK)
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_360)
	settings.video_follow = true
	settings.follow_posture = true
	main.camera.position = Vector3(0.0, 1.6, 0.0)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	var poses := [
		["front", Vector3(0.0, 1.6, 0.0), Basis.IDENTITY],
		["right_90_6dof", Vector3(0.5, 1.8, -0.4), Basis(Vector3.UP, -PI * 0.5)],
		["back_180_6dof", Vector3(-0.3, 1.5, 0.4), Basis(Vector3.UP, PI)],
		["up_45_right_30", Vector3(0.2, 1.7, 0.2), Basis(Vector3.UP, deg_to_rad(-30.0)) * Basis(Vector3.RIGHT, deg_to_rad(45.0))],
	]
	for p in poses:
		main.camera.position = p[1]
		main.camera.basis = p[2]
		_tick(main, 90)
		await process_frame
		await process_frame
		var expected: Vector3 = (-main.camera.global_basis.z).normalized()
		var got := await _center_dir(root)
		var err := rad_to_deg(expected.angle_to(got))
		check(err < 1.5, "GPU 360 Screen stays world-locked at %s with video_follow+follow_posture (err=%.2f deg)" % [p[0], err])
	main.player._close_image()
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("background", settings.Background.PANORAMA)
	settings.apply("scene_panorama_yaw", 0.0)
	settings.apply("scene_panorama_brightness", 1.0)
	settings.apply("scene_panorama_path", pano_path)
	for _i in 30:
		_tick(main, 1)
		await process_frame
	main.camera.position = Vector3(0.0, 1.6, 0.0)
	main.camera.basis = Basis.IDENTITY
	main.recenter(false)
	for p in poses:
		main.camera.position = p[1]
		main.camera.basis = p[2]
		_tick(main, 90)
		await process_frame
		await process_frame
		var expected: Vector3 = (-main.camera.global_basis.z).normalized()
		var got := await _center_dir(root)
		var err := rad_to_deg(expected.angle_to(got))
		check(err < 1.5, "GPU PanoramaScene stays world-locked at %s with video_follow+follow_posture (err=%.2f deg)" % [p[0], err])
	settings.video_follow = false
	settings.follow_posture = false


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.hide_menu_on_play = true
	settings.resume_playback = false
	settings.auto_crop = false
	settings.music_visualizer = false
	settings.immersive_music_visualizer = false
	var pano_path := OS.get_user_data_dir().path_join("vr_pano_stability.png")
	_make_compass_pano(pano_path)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for _i in 10:
		await process_frame
	check(await main.player.open(pano_path), "360 panorama fixture opens")
	for _i in 8:
		await process_frame
	main.desktop_mode = false
	if main.desktop_view != null:
		main.desktop_view.set_process(false)
		main.desktop_view.visible = false
	main.panel.visible = false
	_check_video_follow(main, settings)
	_check_follow_posture(main, settings)
	_check_vr_zoom_lock(main, settings)
	await _check_panorama_scene(main, settings, pano_path)
	_check_look_gain(main, settings)
	await _check_gpu_pixels(main, settings, pano_path)
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(pano_path)
	print("vr_panorama_stability: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
