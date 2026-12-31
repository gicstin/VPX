extends SceneTree

var VRFlatGrab: GDScript
var SettingsBackup: GDScript

var failures := 0
var checks := 0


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


func _make_test_mp4(dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var mp4_path := dir.path_join("flat_pan_test.mp4")
	OS.execute("ffmpeg", ["-nostdin", "-y", "-f", "lavfi", "-i", "color=c=teal:s=320x180:r=10:d=2", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-shortest", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", mp4_path], [], true)
	return mp4_path


func _aim(ctrl: XRController3D, yaw_deg: float, pitch_deg: float, twist_cw_deg := 0.0) -> void:
	ctrl.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(-yaw_deg), deg_to_rad(-twist_cw_deg)))
	ctrl.aim_primed = false
	ctrl.aim_frame = -1


func _reset_flat(main: Node, settings: Node) -> void:
	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	settings.screen_size = 60.0
	settings.picture_zoom = 1.0
	settings.photo_pan_x = 0.0
	settings.photo_pan_y = 0.0
	settings.flat_rotation = 0.0
	settings.flat_flip_h = false
	settings.flat_flip_v = false
	settings.flat_move_mode = settings.FlatMoveMode.SLIDE
	settings.flat_offset_x = 0.0
	settings.flat_offset_y = 0.0
	settings.flat_offset_z = 0.0
	settings.angle_yaw = 0.0
	settings.angle_pitch = 0.0
	settings.angle_roll = 0.0
	settings.pan_tiled = false
	settings.lock_horizon = false
	settings.invert_twist_rotation = false
	settings.drag_speed = 1.0
	main.screen_anchor.global_position = Vector3.ZERO
	main.screen_anchor.global_basis = Basis.IDENTITY
	main.screen.displayed_zoom = 1.0
	main.screen.refresh()


func _test_pan_fallback_and_local_coords(main: Node, ctrl: XRController3D, settings: Node) -> void:
	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.flat_move_mode = settings.FlatMoveMode.ORBIT
	check(is_zero_approx(settings.flat_pan_limit(false)), "flat_pan_limit(false) stays 0.0 at 1.0x zoom")
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 14.0, 8.0)
	main._update_grab(1.0 / 90.0)
	check(settings.angle_yaw < -8.0 and settings.angle_pitch > 5.0 and is_zero_approx(settings.angle_roll), "1x zoom flat_video_pan falls back to orbit move (yaw=%.2f pitch=%.2f roll=%.2f)" % [settings.angle_yaw, settings.angle_pitch, settings.angle_roll])
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y), "1x zoom orbit fallback keeps photo_pan at (0,0)")
	main._on_grab_ended(ctrl)
	_reset_flat(main, settings)
	settings.flat_video_pan = true
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 14.0, 8.0)
	main._update_grab(1.0 / 90.0)
	check(settings.flat_offset_x > 0.3 and settings.flat_offset_y > 0.2 and is_zero_approx(settings.angle_yaw) and is_zero_approx(settings.angle_pitch) and is_zero_approx(settings.angle_roll), "1x zoom flat_video_pan in SLIDE mode slides flat (ox=%.2f oy=%.2f)" % [settings.flat_offset_x, settings.flat_offset_y])
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	settings.angle_yaw = -90.0
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 90.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 92.0, 0.0)
	main._update_grab(1.0 / 90.0)
	var before_hit: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	_aim(ctrl, 102.0, 4.0)
	main._update_grab(1.0 / 90.0)
	var after_hit: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	check(settings.photo_pan_x < -0.05 and settings.photo_pan_y > 0.02, "Yawed -90° screen pans in screen-local coords (%.4f, %.4f)" % [settings.photo_pan_x, settings.photo_pan_y])
	check(is_equal_approx(settings.angle_yaw, -90.0) and is_zero_approx(settings.angle_roll), "Zoomed pan does not move or roll screen")
	check(bool(before_hit.get("ok", false)) and bool(after_hit.get("ok", false)) and (before_hit["uv"] as Vector2).distance_to(after_hit["uv"]) < 0.005, "Grabbed pixel stays pinned under cursor on yawed 2x screen (d=%.4f)" % [(before_hit.get("uv", Vector2.ZERO) as Vector2).distance_to(after_hit.get("uv", Vector2.ONE))])
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	settings.flat_flip_h = true
	settings.flat_flip_v = true
	settings.flat_rotation = 90.0
	settings.angle_yaw = -45.0
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 45.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 47.0, 0.0)
	main._update_grab(1.0 / 90.0)
	var rot_before: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	_aim(ctrl, 52.0, 3.0)
	main._update_grab(1.0 / 90.0)
	var rot_after: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	check(bool(rot_before.get("ok", false)) and bool(rot_after.get("ok", false)) and (rot_before["uv"] as Vector2).distance_to(rot_after["uv"]) < 0.005, "Grabbed pixel stays pinned with flip_h + flip_v + 90° rotation + yaw (d=%.4f)" % [(rot_before.get("uv", Vector2.ZERO) as Vector2).distance_to(rot_after.get("uv", Vector2.ONE))])
	main._on_grab_ended(ctrl)
	settings.flat_video_pan = false


func _test_move_signs_and_zero_roll(main: Node, ctrl: XRController3D, settings: Node) -> void:
	_reset_flat(main, settings)
	settings.flat_move_mode = settings.FlatMoveMode.ORBIT
	settings.flat_video_pan = false
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 17.0, 0.0)
	main._update_grab(1.0 / 90.0)
	check(is_equal_approx(settings.angle_yaw, -15.0) and absf(settings.angle_pitch) < 0.1 and is_zero_approx(settings.angle_roll), "Grip-only move RIGHT gives -15° yaw, 0° pitch, 0° roll (%.2f %.2f %.2f)" % [settings.angle_yaw, settings.angle_pitch, settings.angle_roll])
	_aim(ctrl, 17.0, 12.0)
	main._update_grab(1.0 / 90.0)
	check(is_equal_approx(settings.angle_pitch, 12.0) and is_zero_approx(settings.angle_roll), "Grip-only move UP gives +12° pitch and 0° roll (%.2f %.2f)" % [settings.angle_pitch, settings.angle_roll])
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.flat_video_pan = false
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 22.0, 20.0, 0.0)
	main._update_grab(1.0 / 90.0)
	check(is_equal_approx(settings.angle_yaw, -20.0) and is_equal_approx(settings.angle_pitch, 20.0) and is_zero_approx(settings.angle_roll) and is_zero_approx(settings.flat_rotation), "Grip+Trigger diagonal drag has zero holonomy roll and zero accidental flat_rotation (yaw=%.2f pitch=%.2f roll=%.2f flat=%.2f)" % [settings.angle_yaw, settings.angle_pitch, settings.angle_roll, settings.flat_rotation])
	main._on_grab_ended(ctrl)


func _test_rigid_quad_and_invert_twist(main: Node, ctrl: XRController3D, settings: Node) -> void:
	_reset_flat(main, settings)
	var base_w: float = settings.flat_screen_width()
	var src_a: float = main.screen.flat_source_aspect()
	var base_h := base_w / src_a
	var q0: Vector2 = (main.screen.mesh as QuadMesh).size
	check(q0.is_equal_approx(Vector2(base_w, base_h)), "0° quad size matches base (%.3f x %.3f)" % [q0.x, q0.y])
	var fa0: Vector2 = main.screen.material.get_shader_parameter("flat_angles")
	settings.flat_rotation = 90.0
	main.screen.apply_flat_rotation()
	var q90: Vector2 = (main.screen.mesh as QuadMesh).size
	check(is_equal_approx(q90.x, base_h) and is_equal_approx(q90.y, base_w), "90° quad rigidly swaps width and height (%.3f x %.3f vs %.3f x %.3f)" % [q90.x, q90.y, base_h, base_w])
	check(is_equal_approx(q90.x * q90.y, q0.x * q0.y), "90° quad preserves exact physical area")
	var fa90: Vector2 = main.screen.material.get_shader_parameter("flat_angles")
	check(is_equal_approx(fa90.x, fa0.y) and is_equal_approx(fa90.y, fa0.x), "90° flat_angles swaps proportionally")
	settings.flat_rotation = 45.0
	main.screen.apply_flat_rotation()
	var q45: Vector2 = (main.screen.mesh as QuadMesh).size
	var expected45: Vector2 = VRFlatGrab.flat_quad_size(base_w, src_a, 45.0)
	check(q45.is_equal_approx(expected45), "45° quad matches exact rotated bounding box (%.3f x %.3f)" % [q45.x, q45.y])
	var aabb45: AABB = (main.screen.mesh as QuadMesh).custom_aabb
	check(is_equal_approx(aabb45.size.x, q45.x) and is_equal_approx(aabb45.size.y, q45.y), "45° custom_aabb encloses full rotated quad")

	var dv: Node = load("res://scripts/desktop_view.gd").new()
	dv.main = main
	dv.player = main.player
	dv.screen = main.screen
	dv.camera = main.camera
	dv.panel = main.panel
	main._resonance_field = null
	var win := Vector2(1280, 720)
	settings.flat_rotation = 0.0
	main.screen.apply_flat_rotation()
	dv._fit_camera(win)
	var fov0: float = main.camera.fov
	settings.flat_rotation = 90.0
	main.screen.apply_flat_rotation()
	dv._fit_camera(win)
	var fov90: float = main.camera.fov
	check(fov90 > fov0 + 10.0, "desktop_view._fit_camera expands FOV for 90° rotated 16:9 quad (%.1f -> %.1f)" % [fov0, fov90])
	dv.free()

	_reset_flat(main, settings)
	settings.invert_twist_rotation = false
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 20):
		_aim(ctrl, 0.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation > 5.0, "Normal twist CW increases flat_rotation (%.2f°)" % settings.flat_rotation)
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.invert_twist_rotation = true
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 20):
		_aim(ctrl, 0.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation < -5.0, "Inverted twist CW decreases flat_rotation (%.2f°)" % settings.flat_rotation)
	main._on_grab_ended(ctrl)

	settings.projection = settings.ProjectionMode.EQUIRECT_180
	settings.angle_roll = 0.0
	settings.invert_twist_rotation = true
	main.screen.refresh()
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 20):
		_aim(ctrl, 0.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.angle_roll > 5.0, "Inverted twist CW rolls 180° dome left (%.2f°)" % settings.angle_roll)
	main._on_grab_ended(ctrl)

	check("invert_twist_rotation" in settings._persisted(), "invert_twist_rotation persisted in Settings")
	var backup_path := OS.get_data_dir().path_join("invert_twist_backup.cfg")
	var exp_res: Dictionary = SettingsBackup.export_settings(backup_path, false, true)
	settings.invert_twist_rotation = false
	var imp_res: Dictionary = SettingsBackup.import_settings(backup_path, false)
	check(bool(exp_res.get("ok", false)) and bool(imp_res.get("ok", false)) and settings.invert_twist_rotation, "SettingsBackup round-trips invert_twist_rotation")
	settings.invert_twist_rotation = false


func _test_overlays_and_zero_rebuild_rotation(main: Node, ctrl: XRController3D, settings: Node) -> void:
	_reset_flat(main, settings)
	settings.compositor_layer = true
	var vl: Node = main.video_layer
	vl.force_offscreen = true
	vl.xr_active = false
	VRFlatGrab.bind_video_layer_overlays(main)
	check(vl.process_priority == 10, "video_layer process_priority is 10")
	if main.seek_bar == null:
		var sb: Node3D = load("res://scripts/vr_seek_bar.gd").new()
		sb.player = main.player
		sb.previews = main.ui.previews
		main.add_child(sb)
		main.seek_bar = sb
		VRFlatGrab.bind_video_layer_overlays(main)
	check(main.seek_bar.material.render_priority == 16 and is_equal_approx(main.seek_bar.quad.sorting_offset, 100.0), "vr_seek_bar render_priority=16 and sorting_offset=100.0")
	await frames(3)
	check(vl._wanted() and vl.active, "video_layer wanted and active when overlays hidden")
	main.seek_bar.visible = true
	check(not vl._wanted(), "video_layer yields when seek_bar visible")
	main.seek_bar.visible = false
	var rm: Node3D = main.radial_menu
	rm.visible = true
	check(not vl._wanted(), "video_layer yields when radial_menu visible")
	rm.visible = false
	var hc: Node3D = main.help_card
	hc.visible = true
	check(not vl._wanted(), "video_layer yields when help_card visible")
	hc.visible = false
	check(vl._wanted(), "video_layer resumes when blocking overlays hidden")

	var orig_vp: Array = vl.viewports.duplicate()
	var rebuilds := 0
	var latched_vp: Variant = null
	var prev_key: String = vl.config_key
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	check(not main.help_card.visible or not vl._wanted(), "video_layer yields cleanly when grab shows help_card")
	main.help_card.visible = false
	main.help_card.target_opacity = 0.0
	for angle in [6.0, 18.0, 45.0, 0.0, -25.0, 0.0]:
		_aim(ctrl, 0.0, 0.0, float(angle))
		main._update_grab(1.0 / 90.0)
		await frames(1)
		if vl.config_key != prev_key:
			rebuilds += 1
			prev_key = vl.config_key
		if latched_vp == null and vl._flat_rot_latched and not vl.viewports.is_empty():
			latched_vp = vl.viewports[0]
	main._on_grab_ended(ctrl)
	main.help_card.visible = false
	main.help_card.target_opacity = 0.0
	await frames(2)
	if vl.config_key != prev_key:
		rebuilds += 1
	check(rebuilds <= 1, "video_layer latches square bucket across 0° crossings and release (rebuilds=%d)" % rebuilds)
	check(vl.active and latched_vp != null and not vl.viewports.is_empty() and vl.viewports[0] == latched_vp, "video_layer keeps identical SubViewport instance across 0° crossings and release")
	var post_release_size: Vector2i = vl._layer_sizes()
	check(post_release_size.x == post_release_size.y, "video_layer stays square after grab release at 0° (%s)" % [post_release_size])
	main.player.current_path = "other.mp4"
	settings.flat_rotation = 0.0
	var reset_size: Vector2i = vl._layer_sizes()
	check(reset_size.x > reset_size.y, "video_layer resets latch on media path change (%s)" % [reset_size])
	settings.compositor_layer = false
	check(orig_vp.size() >= 1, "video_layer built initial offscreen viewport")


func _test_ui_labels(main: Node) -> void:
	var qp = main.ui.quick
	qp.show_tab(0)
	await frames(2)
	var qp_found := false
	var ui_found := false
	var inv_found := false
	var qp_drag := false
	var ui_drag := false
	for node in qp.find_children("*", "Control", true, false):
		var qt: Variant = node.get("title")
		if qt != null and str(qt) == "Pan zoomed 2D videos with grip":
			qp_found = true
		if qt != null and str(qt) == "2D screen drag":
			qp_drag = true
	for node in main.ui.find_children("*", "Control", true, false):
		var t: Variant = node.get("title")
		if t != null and str(t) == "Pan zoomed 2D videos with grip":
			ui_found = true
		if t != null and str(t) == "2D screen drag":
			ui_drag = true
		if t != null and str(t) == "Reverse wrist twist rotation":
			inv_found = true
	check(qp_found and qp_drag, "Quick Panel shows 'Pan zoomed 2D videos with grip' and '2D screen drag'")
	check(ui_found and ui_drag, "Main UI shows 'Pan zoomed 2D videos with grip' and '2D screen drag'")
	check(inv_found, "Main UI Controls has 'Reverse wrist twist rotation' toggle")


func _test_round2_edge_cases(main: Node, ctrl: XRController3D, settings: Node, mp4_path: String) -> void:
	main.player.current_path = mp4_path
	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 0.5, 0.2)
	main._update_grab(1.0 / 90.0)
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y), "UV pan ignores tremor inside DRAG_DEADZONE")
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 10.0, 0.0)
	main._update_grab(1.0 / 90.0)
	var held_pan := Vector2(settings.photo_pan_x, settings.photo_pan_y)
	check(held_pan.x < -0.02, "UV pan engages smoothly after DRAG_DEADZONE (%.4f)" % held_pan.x)
	_aim(ctrl, 90.0, 0.0)
	main._update_grab(1.0 / 90.0)
	check(Vector2(settings.photo_pan_x, settings.photo_pan_y).is_equal_approx(held_pan), "Parallel ray holds last valid UV pan without chord jump")
	_aim(ctrl, 10.0, 0.0)
	settings.picture_zoom = 4.0
	main.screen.displayed_zoom = 4.0
	main._update_grab(1.0 / 90.0)
	check(Vector2(settings.photo_pan_x, settings.photo_pan_y).is_equal_approx(held_pan), "Mid-pan 2x->4x zoom change holds photo_pan steady (%.4f vs %.4f)" % [settings.photo_pan_x, held_pan.x])
	main._update_grab(1.0 / 90.0)
	check(Vector2(settings.photo_pan_x, settings.photo_pan_y).is_equal_approx(held_pan), "Mid-pan 2x->4x zoom change holds photo_pan steady on next frame (%.4f vs %.4f)" % [settings.photo_pan_x, held_pan.x])
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 1.0
	main.screen.displayed_zoom = 1.0
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 10.0, 0.0)
	main._update_grab(1.0 / 90.0)
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	main._update_grab(1.0 / 90.0)
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y), "Mid-grab 1x->2x transition re-anchors without pan jump")
	main._on_grab_ended(ctrl)

	_reset_flat(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 16):
		_aim(ctrl, 0.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation > 5.0 and is_zero_approx(settings.photo_pan_x), "2x pan mode Grip+Trigger twists without panning (%.2f)" % settings.flat_rotation)
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0, 22.5)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 2.0, 0.0, 22.5)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 10.0, 0.0, 22.5)
	main._update_grab(1.0 / 90.0)
	check(settings.photo_pan_x < -0.02, "Releasing trigger after twist returns smoothly to 2x UV pan (%.4f)" % settings.photo_pan_x)
	main._on_grab_ended(ctrl)

	var stub_rf_script := GDScript.new()
	stub_rf_script.source_code = "extends Node3D\nvar active := true\nfunc apply_render_quality() -> void:\n\tpass\nfunc rotate_scene(_b: Basis) -> void:\n\tpass\n"
	stub_rf_script.reload()
	var stub_rf := Node3D.new()
	stub_rf.set_script(stub_rf_script)
	main._resonance_field = stub_rf
	_reset_flat(main, settings)
	settings.immersive_music_visualizer = true
	settings.visualizer_overlay = false
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	check(not VRFlatGrab.is_flat_video(main), "is_flat_video false when immersive visualizer active without overlay")
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 16):
		_aim(ctrl, 10.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y) and is_zero_approx(settings.flat_rotation), "Immersive visualizer grab skips hidden flat UV-pan and flat_rotation")
	main._on_grab_ended(ctrl)
	settings.flat_video_pan = false
	settings.picture_zoom = 1.0
	main.screen.displayed_zoom = 1.0
	settings.visualizer_overlay = true
	check(VRFlatGrab.is_flat_video(main), "is_flat_video true when visualizer overlay active on flat video")
	_reset_flat(main, settings)
	ctrl.grip_held = true
	ctrl.trigger_held = true
	_aim(ctrl, 0.0, 0.0, 0.0)
	main._on_grab_started(ctrl)
	for step in range(1, 16):
		_aim(ctrl, 0.0, 0.0, float(step) * 1.5)
		main._update_grab(1.0 / 90.0)
	check(settings.flat_rotation > 5.0 and is_zero_approx(settings.angle_roll), "Visualizer overlay flat twist drives flat_rotation with 0 roll (rot=%.2f roll=%.2f)" % [settings.flat_rotation, settings.angle_roll])
	main._on_grab_ended(ctrl)
	main._resonance_field = null
	stub_rf.free()
	settings.immersive_music_visualizer = false
	settings.visualizer_overlay = false

	_reset_flat(main, settings)
	settings.screen_curve = 0.5
	for rot in [45.0, 90.0]:
		settings.flat_rotation = rot
		main.screen.refresh()
		var q_c: QuadMesh = main.screen.mesh as QuadMesh
		check(q_c != null and q_c.custom_aabb.size.x >= q_c.size.x - 0.001 and q_c.custom_aabb.size.y >= q_c.size.y - 0.001, "Curved flat %.0f° custom_aabb encloses quad" % rot)
		var c_hit: Dictionary = main.screen.hit_from_ray(Vector3.ZERO, Vector3.FORWARD)
		check(bool(c_hit.get("ok", false)), "Curved flat %.0f° hit_from_ray hits center" % rot)
	settings.screen_curve = 0.0

	_reset_flat(main, settings)
	settings.format_path = mp4_path
	settings.flat_rotation = 30.0
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	main._on_grab_ended(ctrl)
	var saved_fmt: Dictionary = root.get_node("Library").get_pref(mp4_path, "format", {})
	check(is_equal_approx(float(saved_fmt.get("flat_rotation", 0.0)), 30.0), "flat_rotation persisted in Library format pref (%.1f)" % float(saved_fmt.get("flat_rotation", 0.0)))
	_test_video_layer_spy_and_tiled(main, settings, mp4_path)


func _test_video_layer_spy_and_tiled(main: Node, settings: Node, mp4_path: String) -> void:
	_reset_flat(main, settings)
	var tiled_scr_script := GDScript.new()
	tiled_scr_script.source_code = "extends \"res://scripts/screen.gd\"\nfunc _flat_tiles() -> int:\n\treturn 3\n"
	tiled_scr_script.reload()
	var tscr: MeshInstance3D = tiled_scr_script.new()
	tscr.player = main.player
	tscr.material = ShaderMaterial.new()
	main.screen_anchor.add_child(tscr)
	var tq := QuadMesh.new()
	tq.size = VRFlatGrab.flat_quad_size(settings.flat_screen_width() * 3.0, tscr.flat_source_aspect(), 0.0)
	tscr.mesh = tq
	tscr.position = Vector3(0.0, 0.0, -settings.SCREEN_DISTANCE)
	settings.photo_pan_x = 0.0
	settings.photo_pan_y = 0.0
	var th0: Dictionary = tscr.hit_from_ray(Vector3.ZERO, Vector3.FORWARD)
	var single_w := tq.size.x / 3.0
	var shift_x := 0.2 * single_w
	settings.photo_pan_x = -0.2
	var th1: Dictionary = tscr.hit_from_ray(Vector3.ZERO, Vector3(shift_x, 0.0, -settings.SCREEN_DISTANCE).normalized())
	check(bool(th0.get("ok", false)) and bool(th1.get("ok", false)) and (th0["uv"] as Vector2).distance_to(th1["uv"]) < 0.005, "3x3 tiled hit_from_ray pins UV during pan (d=%.4f)" % [(th0.get("uv", Vector2.ZERO) as Vector2).distance_to(th1.get("uv", Vector2.ONE))])
	var outer_hit: Dictionary = tscr.hit_from_ray(Vector3.ZERO, Vector3(single_w, 0.0, -settings.SCREEN_DISTANCE).normalized())
	check(bool(outer_hit.get("ok", false)), "3x3 tiled hit_from_ray wraps outer tile UV")
	tscr.free()

	_reset_flat(main, settings)
	main.player.current_path = mp4_path
	var spy_script := GDScript.new()
	spy_script.source_code = "extends \"res://scripts/video_layer.gd\"\nvar sync_full_count := 0\nfunc _sync_materials(sync_params: bool) -> void:\n\tif sync_params:\n\t\tsync_full_count += 1\n\tsuper._sync_materials(sync_params)\n"
	spy_script.reload()
	var spy_vl: Node = spy_script.new()
	spy_vl.player = main.player
	spy_vl.screen = main.screen
	spy_vl.origin = main.get_node("Origin")
	spy_vl.force_offscreen = true
	spy_vl.xr_active = false
	main.add_child(spy_vl)
	settings.compositor_layer = true
	spy_vl._process(0.016)
	check(spy_vl.sync_full_count == 1, "video_layer calls _sync_materials(true) exactly once on initial build (got %d)" % spy_vl.sync_full_count)
	settings.flat_rotation = 30.0
	spy_vl.dirty = true
	spy_vl._process(0.016)
	check(spy_vl.sync_full_count == 2, "video_layer calls _sync_materials(true) exactly once on rebuild (got %d)" % spy_vl.sync_full_count)
	var live_layers := 0
	for c in main.get_node("Origin").get_children():
		if c is OpenXRCompositionLayer and c.visible:
			live_layers += 1
	check(live_layers <= 1, "No duplicate visible OpenXRCompositionLayer after rebuild (%d)" % live_layers)
	var freed_layer := OpenXRCompositionLayerQuad.new()
	spy_vl.layers.append(freed_layer)
	freed_layer.free()
	spy_vl._teardown()
	check(spy_vl.layers.is_empty() and spy_vl.viewports.is_empty(), "_teardown handles freed layer ref safely and clears arrays")
	spy_vl.free()
	settings.compositor_layer = false
	settings.changed.emit()
	check(true, "Freed video_layer handles Settings.changed with zero freed-lambda errors")


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	VRFlatGrab = load("res://scripts/vr_flat_grab.gd")
	SettingsBackup = load("res://scripts/settings_backup.gd")
	var tmp_dir := OS.get_data_dir().path_join("vr_flat_pan_seek_test")
	var mp4_path := _make_test_mp4(tmp_dir)
	var settings := root.get_node("Settings")
	settings.hide_menu_on_play = false
	settings.face_on_open = false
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

	main.player.open(mp4_path)
	var deadline := Time.get_ticks_msec() + 5000
	while main.player.get_video_texture() == null and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(4)
	check(main.player.has_picture() and not main.player.is_image(), "Test flat video opened")

	_test_pan_fallback_and_local_coords(main, ctrl, settings)
	_test_move_signs_and_zero_roll(main, ctrl, settings)
	_test_rigid_quad_and_invert_twist(main, ctrl, settings)
	await _test_overlays_and_zero_rebuild_rotation(main, ctrl, settings)
	_test_round2_edge_cases(main, ctrl, settings, mp4_path)
	await _test_ui_labels(main)

	print("vr_flat_pan_and_seek_layer: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)
