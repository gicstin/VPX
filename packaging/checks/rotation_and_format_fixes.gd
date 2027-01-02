extends SceneTree

const GrabRotation := preload("res://scripts/grab_rotation.gd")

var failures := 0
var checks := 0
var changed_count := 0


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
	for i in n:
		await process_frame


func _on_settings_changed() -> void:
	changed_count += 1


func _make_test_media(dir: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dir)
	var png_path := dir.path_join("flat_test.png")
	var img := Image.create(160, 90, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.8, 1.0))
	img.save_png(png_path)
	var mp4_path := dir.path_join("flat_video_test.mp4")
	OS.execute("ffmpeg", ["-y", "-f", "lavfi", "-i", "color=c=blue:s=160x90:r=10:d=1", "-c:v", "libx264", "-pix_fmt", "yuv420p", mp4_path], [], true)
	return {"png": png_path, "mp4": mp4_path}


func _pose_twist(ctrl: XRController3D, deg_cw: float) -> void:
	ctrl.global_basis = Basis(Vector3.BACK, deg_to_rad(-deg_cw))


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	var tmp_dir := OS.get_data_dir().path_join("rot_fmt_test")
	var media := _make_test_media(tmp_dir)
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	settings.changed.connect(_on_settings_changed)
	settings.hide_menu_on_play = false
	settings.face_on_open = false
	settings.lock_horizon = false
	settings.flat_video_pan = false
	settings.drag_speed = 1.0
	settings.immersive_music_visualizer = false

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	main.desktop_mode = false
	var ctrl: XRController3D = main.get_node("Origin/Right")
	ctrl.tracker = &"none"
	ctrl.global_position = Vector3.ZERO
	main.panel.visible = false
	main.screen_anchor.global_basis = Basis.IDENTITY

	_check_grab_rotation_unit()

	var mp4_path := str(media["mp4"])
	check(FileAccess.file_exists(mp4_path), "Generated test mp4 exists")
	main.player.open(mp4_path)
	var deadline := Time.get_ticks_msec() + 5000
	while main.player.get_video_texture() == null and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(4)
	check(main.player.has_picture() and not main.player.is_image(), "Flat test video opened")

	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	settings.flat_rotation = 0.0
	settings.angle_yaw = 0.0
	settings.angle_pitch = 0.0
	settings.angle_roll = 0.0
	main.screen.refresh()
	await frames(2)

	var mesh_before: Mesh = main.screen.mesh
	var size_zero: Vector2i = main.video_layer._layer_sizes()
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_pose_twist(ctrl, 0.0)
	main._on_grab_started(ctrl)
	changed_count = 0
	for step in range(1, 26):
		_pose_twist(ctrl, float(step) * 1.2)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation > 5.0, "Spinning controller right rotates flat video right (%.2f°)" % settings.flat_rotation)
	check(is_zero_approx(settings.angle_roll), "Flat video twist keeps screen roll at 0")
	check(changed_count == 0, "Flat video twist does not spam Settings.changed (%d)" % changed_count)
	check(main.screen.mesh == mesh_before, "Flat video twist updates QuadMesh in place without reallocation")
	var size_rot: Vector2i = main.video_layer._layer_sizes()
	check(size_rot.x == size_rot.y and size_rot.x >= size_zero.x, "VideoLayer uses square rotating size (%s)" % [size_rot])
	var size_mid: Vector2i = size_rot
	settings.flat_rotation = 45.0
	var size_45: Vector2i = main.video_layer._layer_sizes()
	check(size_45 == size_mid, "VideoLayer size stays constant during flat rotation (%s vs %s)" % [size_mid, size_45])
	settings.flat_rotation = 0.0
	main._on_grab_ended(ctrl)
	check(not main.screen.flat_rotating, "Ending grab clears flat_rotating")

	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_pose_twist(ctrl, 0.0)
	settings.flat_rotation = 0.0
	main._on_grab_started(ctrl)
	for step in range(1, 15):
		_pose_twist(ctrl, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	var rot_before_drift: float = settings.flat_rotation
	ctrl.global_basis = Basis(Vector3.UP, deg_to_rad(3.0)) * ctrl.global_basis
	ctrl.aim_primed = false
	ctrl.aim_frame = -1
	main._update_grab(1.0 / 90.0)
	check(main.drag_active and main.grab_rotation.active and absf(settings.flat_rotation - rot_before_drift) < 5.0, "Crossing DRAG_DEADZONE mid-twist keeps twist active without reset (drag=%s rot=%s d=%.2f)" % [main.drag_active, main.grab_rotation.active, absf(settings.flat_rotation - rot_before_drift)])
	main._on_grab_ended(ctrl)

	settings.flat_video_pan = true
	settings.flat_rotation = 0.0
	settings.lock_horizon = true
	_pose_twist(ctrl, 0.0)
	ctrl.grip_held = true
	ctrl.trigger_held = true
	main._on_grab_started(ctrl)
	for step in range(1, 15):
		_pose_twist(ctrl, float(step) * 2.0)
		main._update_grab(1.0 / 90.0)
	check(is_zero_approx(settings.flat_rotation), "lock_horizon blocks twist in flat_pan_active mode")
	main._on_grab_ended(ctrl)

	settings.lock_horizon = false
	settings.flat_rotation = 0.0
	_pose_twist(ctrl, 0.0)
	ctrl.grip_held = true
	ctrl.trigger_held = true
	main._on_grab_started(ctrl)
	for step in range(1, 20):
		_pose_twist(ctrl, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation > 5.0, "Spinning controller right rotates right in flat_pan_active mode (%.2f°)" % settings.flat_rotation)
	main._on_grab_ended(ctrl)
	settings.flat_video_pan = false

	settings.projection = settings.ProjectionMode.EQUIRECT_180
	settings.stereo = settings.Stereo.SIDE_BY_SIDE
	settings.angle_yaw = 0.0
	settings.angle_pitch = 0.0
	settings.angle_roll = 0.0
	main.screen.refresh()
	_pose_twist(ctrl, 0.0)
	ctrl.grip_held = true
	ctrl.trigger_held = true
	main._on_grab_started(ctrl)
	for step in range(1, 20):
		_pose_twist(ctrl, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.angle_roll < -5.0, "Spinning controller right rolls 180° dome right (angle_roll=%.2f°)" % settings.angle_roll)
	main._on_grab_ended(ctrl)

	var vp = load("res://scripts/player.gd")
	check(vp.format_label(settings.ProjectionMode.FLAT, settings.Stereo.MONO) == "2D", "format_label 2D")
	check(vp.format_label(settings.ProjectionMode.EQUIRECT_180, settings.Stereo.SIDE_BY_SIDE) == "180° SBS", "format_label 180 SBS")
	check(vp.format_label(settings.ProjectionMode.EQUIRECT_180, settings.Stereo.OVER_UNDER) == "180° OU", "format_label 180 OU")
	check(vp.format_label(settings.ProjectionMode.EQUIRECT_360, settings.Stereo.SIDE_BY_SIDE) == "360° SBS", "format_label 360 SBS")
	check(vp.format_label(settings.ProjectionMode.EQUIRECT_360, settings.Stereo.OVER_UNDER) == "360° OU", "format_label 360 OU")
	check(vp.format_label(settings.ProjectionMode.FISHEYE, settings.Stereo.SIDE_BY_SIDE) == "Fisheye SBS", "format_label Fisheye SBS")
	check(vp.format_label(settings.ProjectionMode.FISHEYE, settings.Stereo.OVER_UNDER) == "Fisheye OU", "format_label Fisheye OU")
	check(vp.format_label(settings.ProjectionMode.EAC, settings.Stereo.MONO) == "360° EAC", "format_label EAC mono")
	check(vp.format_label(settings.ProjectionMode.CUBEMAP, settings.Stereo.OVER_UNDER) == "360° cube OU", "format_label Cube OU")

	for pair in [
		[settings.ProjectionMode.EAC, settings.Stereo.MONO, "360° EAC"],
		[settings.ProjectionMode.CUBEMAP, settings.Stereo.SIDE_BY_SIDE, "360° cube SBS"],
		[settings.ProjectionMode.FISHEYE, settings.Stereo.MONO, "Fisheye"],
		[settings.ProjectionMode.FISHEYE, settings.Stereo.OVER_UNDER, "Fisheye OU"],
	]:
		settings.apply("projection", pair[0])
		settings.apply("stereo", pair[1])
		var root_menu: Dictionary = main._build_radial_menu("root")
		var fmt_item: Dictionary = root_menu["items"][2]
		var fmt_menu: Dictionary = main._build_radial_menu("format")
		check(str(fmt_item["badge"]) == pair[2], "Quick Wheel root badge shows %s (got %s)" % [pair[2], fmt_item["badge"]])
		check(str(fmt_menu["subtitle"]).begins_with(pair[2]), "Quick Wheel format subtitle shows %s (got %s)" % [pair[2], fmt_menu["subtitle"]])
		check(main.action_value(settings.StickAction.FORMAT_ALL) == pair[2], "action_value shows %s" % pair[2])
	var fmt_menu_final: Dictionary = main._build_radial_menu("format")
	var has_fisheye_sbs := false
	for item in fmt_menu_final["items"]:
		if str(item["label"]) == "Fisheye SBS":
			has_fisheye_sbs = true
	check(has_fisheye_sbs, "Quick Wheel Format submenu labels Fisheye SBS honestly")

	settings.select_format(settings.ProjectionMode.EQUIRECT_180, settings.Stereo.SIDE_BY_SIDE)
	settings.apply("swap_eyes", true)
	settings.select_format(settings.ProjectionMode.FLAT, settings.Stereo.MONO)
	check(not settings.swap_eyes, "select_format to MONO clears stale swap_eyes")

	settings.apply("swap_eyes", true)
	var mono_menu: Dictionary = main._build_radial_menu("format")
	var swap_active := false
	for item in mono_menu["items"]:
		if str(item["id"]) == "swap_eyes":
			swap_active = bool(item["active"])
	check(not swap_active, "Quick Wheel Swap Eyes inactive in MONO")

	var qp = main.ui.quick
	qp.show_tab(2)
	await frames(2)
	var btn_2d: Button = qp.preset_buttons[0]
	check(btn_2d.button_pressed, "Quick Panel 2D flat preset initially pressed")
	btn_2d.pressed.emit()
	btn_2d.button_pressed = false if btn_2d.button_group == null else btn_2d.button_pressed
	check(btn_2d.button_group != null and btn_2d.button_pressed, "Quick Panel active preset button stays pressed in ButtonGroup")

	var media_card_script: GDScript = load("res://scripts/media_card.gd")
	var media_card_helpers: GDScript = load("res://scripts/media_card_helpers.gd")
	var card: Node = media_card_script.new()
	var alpha_path := tmp_dir.path_join("clip_180_SBS_ALPHA.mp4")
	library.set_pref(alpha_path, "format", {"projection": 2, "stereo": 1, "alpha_mask": 0})
	library.set_pref(alpha_path, vp.ALPHA_PROBE_KEY, 1)
	var alpha_text: String = card._format_text(alpha_path, {"width": 3840, "height": 1920}, false)
	check(alpha_text == "180° SBS", "MediaCard respects saved alpha_mask=0 over filename and probe (got %s)" % alpha_text)
	card.free()

	var pre_card: Button = media_card_script.new()
	pre_card.setup(tmp_dir.path_join("clip_SBS.mp4"), false, media_card_script.Layout.CARD, Callable())
	root.add_child(pre_card)
	await frames(2)
	media_card_helpers.refresh(pre_card)
	var pre_visible: bool = pre_card._format_badge != null and pre_card._format_badge.visible
	check(not pre_visible, "Pre-probe ambiguous clip_SBS.mp4 does not claim 3D SBS")
	pre_card.queue_free()

	print("rotation_and_format_fixes: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)


func _check_grab_rotation_unit() -> void:
	var gr := GrabRotation.new()
	gr.reset(Basis.IDENTITY)
	var first := gr.step(Basis(Vector3.BACK, deg_to_rad(-4.5)), 1.0 / 90.0)
	check(gr.active and is_zero_approx(first), "GrabRotation crosses deadzone at 0 without 4-degree snap jump")
	var prev := 0.0
	for i in range(1, 200):
		var angle := -4.5 - float(i) * 1.5
		var out := gr.step(Basis(Vector3.BACK, deg_to_rad(angle)), 1.0 / 90.0)
		check(out <= prev + 0.01, "GrabRotation stays monotonic across +-180 wrap at step %d (%.2f vs %.2f)" % [i, out, prev])
		if out > prev + 0.01:
			break
		prev = out
	check(prev < -250.0, "GrabRotation accumulates past +-180 cleanly (%.2f°)" % prev)
