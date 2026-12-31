extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 3) -> void:
	for _i in n:
		await process_frame


func _make_test_media(dir: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dir)
	var mp4_path := dir.path_join("wide_sub_test.mp4")
	var srt_path := dir.path_join("wide_sub_test.srt")
	OS.execute("ffmpeg", ["-y", "-f", "lavfi", "-i", "color=c=navy:s=478x200:r=10:d=5", "-c:v", "libx264", "-pix_fmt", "yuv420p", mp4_path], [], true)
	var file := FileAccess.open(srt_path, FileAccess.WRITE)
	file.store_string("1\n00:00:00,000 --> 00:00:05,000\nThere was a package left at his desk.\n")
	file.close()
	return {"mp4": mp4_path, "srt": srt_path}


func _basis_close(a: Basis, b: Basis, eps := 0.002) -> bool:
	return a.x.distance_to(b.x) < eps and a.y.distance_to(b.y) < eps and a.z.distance_to(b.z) < eps


func _shader_float(mat: ShaderMaterial, param: StringName) -> float:
	var val: Variant = mat.get_shader_parameter(param)
	return 0.0 if val == null else float(val)


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	var tmp_dir := OS.get_data_dir().path_join("sub_flat_rot_test")
	var media := _make_test_media(tmp_dir)
	var mp4_path := str(media["mp4"])
	check(FileAccess.file_exists(mp4_path), "generated wide test mp4 exists")

	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.hide_menu_on_play = false
	settings.face_on_open = false
	settings.lock_horizon = false
	settings.immersive_music_visualizer = false
	settings.subtitle_auto = 2

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	main.panel.visible = false
	main.player.open(mp4_path)
	var deadline := Time.get_ticks_msec() + 5000
	while main.player.get_video_texture() == null and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(4)
	if main.player.tracks.subtitle_tracks.size() > 0:
		main.player.tracks.select_subtitle(0)
	await frames(4)

	var sv: Node3D = main.subtitle_view
	var screen: MeshInstance3D = main.screen
	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	settings.screen_curve = 0.0
	settings.flat_rotation = 0.0
	settings.angle_yaw = 0.0
	settings.angle_pitch = 0.0
	settings.angle_roll = 0.0
	screen.flat_desktop = false
	screen.refresh()
	await frames(4)

	check(sv.visible, "subtitle view visible with active SRT cue")
	var base_picture: Vector2 = sv.picture
	var base_canvas: Vector2i = sv.canvas_size
	var expected_h: float = settings.flat_screen_width() / screen.flat_source_aspect()
	check(absf(base_picture.x - settings.flat_screen_width()) < 0.01 and absf(base_picture.y - expected_h) < 0.01, "0 deg subtitle picture matches unrotated video size (%s)" % [base_picture])

	for rot in [0.0, 30.0, -45.0, 90.0, 180.0]:
		settings.flat_rotation = rot
		screen.apply_flat_rotation()
		await frames(3)
		var exp_basis := screen.global_basis * Basis(Vector3.BACK, -deg_to_rad(rot))
		var rot_uniform := _shader_float(sv.material, &"flat_rotation")
		var off_uniform := _shader_float(sv.material, &"quad_y_offset")
		check(sv.picture.is_equal_approx(base_picture), "flat %+.0f deg keeps picture size invariant (%s)" % [rot, sv.picture])
		check(sv.canvas_size == base_canvas, "flat %+.0f deg keeps canvas size constant (%s)" % [rot, sv.canvas_size])
		check(_basis_close(sv.global_basis.orthonormalized(), exp_basis.orthonormalized()), "flat %+.0f deg rotates subtitle basis with video" % rot)
		check(absf(sv.quad.position.y - (-base_picture.y * sv.EXTRA_BELOW * 0.5)) < 0.001, "flat %+.0f deg keeps quad vertical offset" % rot)
		check(is_zero_approx(rot_uniform) and is_zero_approx(off_uniform) and sv.mesh.subdivide_depth == 0, "flat %+.0f deg leaves shader rotation off" % rot)
		check(not sv.needs_3d_overlay(), "flat %+.0f deg uncurved allows native XR quad layer" % rot)

	settings.screen_curve = 0.5
	for rot in [30.0, 90.0]:
		settings.flat_rotation = rot
		screen.refresh()
		await frames(3)
		var rot_uniform := _shader_float(sv.material, &"flat_rotation")
		var curve_uniform := _shader_float(sv.material, &"flat_curve")
		var off_uniform := _shader_float(sv.material, &"quad_y_offset")
		var exp_off: float = -base_picture.y * float(sv.EXTRA_BELOW) * 0.5
		check(sv.picture.is_equal_approx(base_picture) and sv.canvas_size == base_canvas, "curved %+.0f deg keeps picture and canvas size invariant" % rot)
		check(_basis_close(sv.global_basis.orthonormalized(), screen.global_basis.orthonormalized()), "curved %+.0f deg keeps cylinder basis aligned with screen" % rot)
		check(curve_uniform > 0.01 and is_equal_approx(rot_uniform, rot) and absf(off_uniform - exp_off) < 0.001, "curved %+.0f deg drives shader curve/rotation/offset uniforms" % rot)
		check(is_zero_approx(sv.quad.position.y) and sv.mesh.subdivide_depth == sv.CURVE_SEGMENTS, "curved %+.0f deg centers and subdivides quad mesh" % rot)
		check(sv.needs_3d_overlay(), "curved %+.0f deg requires 3D overlay" % rot)

	settings.screen_curve = 0.0
	settings.flat_flip_h = true
	settings.flat_flip_v = false
	settings.flat_rotation = 30.0
	screen.refresh()
	await frames(3)
	var flip_exp_basis := screen.global_basis * Basis(Vector3.BACK, -deg_to_rad(-30.0))
	check(_basis_close(sv.global_basis.orthonormalized(), flip_exp_basis.orthonormalized()), "single-axis flip negates subtitle rotation angle")
	settings.flat_rotation = 60.0
	sv._shown_clearance = 0.20
	sv._applied_clearance = -1.0
	sv._update_osd_clearance(0.0)
	check(absf(sv._applied_clearance - 0.10) < 0.005, "OSD clearance scales by cos(flat_rotation) (got %.4f)" % sv._applied_clearance)
	settings.flat_rotation = 90.0
	sv._applied_clearance = -1.0
	sv._update_osd_clearance(0.0)
	check(absf(sv._applied_clearance) < 0.005, "OSD clearance clamps to 0 at 90 deg rotation (got %.4f)" % sv._applied_clearance)
	sv._shown_clearance = 0.0
	settings.flat_flip_h = false

	settings.screen_curve = 0.0
	settings.flat_rotation = 0.0
	screen.refresh()
	await frames(3)
	check(is_zero_approx(_shader_float(sv.material, &"flat_rotation")) and sv.mesh.subdivide_depth == 0 and absf(sv.quad.position.y - (-base_picture.y * sv.EXTRA_BELOW * 0.5)) < 0.001, "reset to 0 deg flat clears shader rotation and restores quad")

	settings.projection = settings.ProjectionMode.EQUIRECT_180
	screen.refresh()
	await frames(3)
	check(is_zero_approx(_shader_float(sv.material, &"flat_curve")) and is_zero_approx(_shader_float(sv.material, &"flat_rotation")) and is_zero_approx(_shader_float(sv.material, &"quad_y_offset")) and sv.mesh.subdivide_depth == 0, "switching to EQUIRECT_180 resets subtitle shader uniforms and subdivision")

	print("subtitle_flat_rotation: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)
