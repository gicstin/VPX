extends SceneTree

var VRFlatGrab: GDScript
var SettingsBackup: GDScript
var ViewProfiles: GDScript
var QuickPanelCustom: GDScript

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
	var mp4_path := dir.path_join("flat_slide_test.mp4")
	OS.execute("ffmpeg", ["-nostdin", "-y", "-f", "lavfi", "-i", "color=c=navy:s=320x180:r=10:d=2", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-shortest", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", mp4_path], [], true)
	return mp4_path


func _aim(ctrl: XRController3D, yaw_deg: float, pitch_deg: float, twist_cw_deg := 0.0) -> void:
	ctrl.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(-yaw_deg), deg_to_rad(-twist_cw_deg)))
	ctrl.aim_primed = false
	ctrl.aim_frame = -1


func _reset(main: Node, settings: Node) -> void:
	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	settings.screen_size = 60.0
	settings.screen_curve = 0.0
	settings.picture_zoom = 1.0
	settings.photo_pan_x = 0.0
	settings.photo_pan_y = 0.0
	settings.flat_rotation = 0.0
	settings.flat_flip_h = false
	settings.flat_flip_v = false
	settings.flat_video_pan = false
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
	main.screen.flat_desktop = false
	main.screen_anchor.global_position = Vector3.ZERO
	main.screen_anchor.global_basis = Basis.IDENTITY
	main.camera.global_position = Vector3.ZERO
	main.camera.global_basis = Basis.IDENTITY
	main.screen.displayed_zoom = 1.0
	main.screen.set_view_yaw(0.0)
	main.screen.refresh()


func _test_slide_basics_and_pinning(main: Node, ctrl: XRController3D, settings: Node) -> void:
	check(settings.defaults["flat_move_mode"] == settings.FlatMoveMode.SLIDE, "Default flat_move_mode is SLIDE")
	for hand_pos in [Vector3.ZERO, Vector3(0.25, -0.35, -0.15)]:
		_reset(main, settings)
		ctrl.global_position = hand_pos
		ctrl.grip_held = true
		ctrl.trigger_held = false
		_aim(ctrl, 0.0, 0.0)
		main._on_grab_started(ctrl)
		_aim(ctrl, 2.0, 0.0)
		main._update_grab(1.0 / 90.0)
		var start_hit: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
		_aim(ctrl, -18.0, 9.0)
		main._update_grab(1.0 / 90.0)
		var end_hit: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
		check(settings.flat_offset_x < -0.5 and settings.flat_offset_y > 0.25, "Slide LEFT+UP moves flat_offset (%.3f, %.3f) from hand %s" % [settings.flat_offset_x, settings.flat_offset_y, str(hand_pos)])
		check(is_zero_approx(settings.angle_yaw) and is_zero_approx(settings.angle_pitch) and is_zero_approx(settings.angle_roll), "Slide keeps yaw/pitch/roll at zero")
		check(main.screen.global_basis.is_equal_approx(Basis.IDENTITY), "Slide keeps screen.global_basis fronto-parallel")
		check(bool(start_hit.get("ok", false)) and bool(end_hit.get("ok", false)) and (start_hit["uv"] as Vector2).distance_to(end_hit["uv"]) < 0.005, "Slide pins grabbed pixel 1:1 from hand %s" % str(hand_pos))
		main._on_grab_ended(ctrl)
	ctrl.global_position = Vector3.ZERO

	_reset(main, settings)
	settings.angle_yaw = -45.0
	settings.angle_pitch = 15.0
	main.screen.refresh()
	var angled_basis: Basis = main.screen.global_basis
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 45.0, 15.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 47.0, 15.0)
	main._update_grab(1.0 / 90.0)
	var a_start: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	_aim(ctrl, 57.0, 21.0)
	main._update_grab(1.0 / 90.0)
	var a_end: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	check(main.screen.global_basis.is_equal_approx(angled_basis), "Slide on angled screen preserves exact basis")
	check(bool(a_start.get("ok", false)) and bool(a_end.get("ok", false)) and (a_start["uv"] as Vector2).distance_to(a_end["uv"]) < 0.005, "Slide on angled screen pins grabbed pixel 1:1")
	main._on_grab_ended(ctrl)

	_reset(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	settings.flat_offset_x = -1.8
	settings.flat_offset_y = 0.4
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, -25.0, 8.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, -23.0, 8.0)
	main._update_grab(1.0 / 90.0)
	var z_start: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	_aim(ctrl, -18.0, 11.0)
	main._update_grab(1.0 / 90.0)
	var z_end: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	check(is_equal_approx(settings.flat_offset_x, -1.8) and is_equal_approx(settings.flat_offset_y, 0.4), "Zoomed 2x UV pan on slid screen preserves flat_offset")
	check(bool(z_start.get("ok", false)) and bool(z_end.get("ok", false)) and (z_start["uv"] as Vector2).distance_to(z_end["uv"]) < 0.005, "Zoomed 2x UV pan on slid screen pins grabbed UV")
	main._on_grab_ended(ctrl)

	_reset(main, settings)
	settings.screen_curve = 0.5
	main.screen.refresh()
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 20.0, 4.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 22.0, 4.0)
	main._update_grab(1.0 / 90.0)
	var c_start: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	_aim(ctrl, 6.0, 8.0)
	main._update_grab(1.0 / 90.0)
	var c_end: Dictionary = main.screen.hit_from_ray(ctrl.global_position, ctrl.aim_direction())
	check(bool(c_start.get("ok", false)) and bool(c_end.get("ok", false)) and (c_start["uv"] as Vector2).distance_to(c_end["uv"]) < 0.005, "Curved flat off-center slide pins grabbed pixel 1:1 (d=%.4f)" % [(c_start.get("uv", Vector2.ZERO) as Vector2).distance_to(c_end.get("uv", Vector2.ONE))])
	main._on_grab_ended(ctrl)
	settings.screen_curve = 0.0


func _test_transitions_and_safety(main: Node, ctrl: XRController3D, settings: Node) -> void:
	for locked in [false, true]:
		_reset(main, settings)
		settings.lock_horizon = locked
		ctrl.grip_held = true
		ctrl.trigger_held = false
		_aim(ctrl, 0.0, 0.0, 0.0)
		main._on_grab_started(ctrl)
		_aim(ctrl, 2.0, 0.0, 0.0)
		main._update_grab(1.0 / 90.0)
		_aim(ctrl, 12.0, 0.0, 0.0)
		main._update_grab(1.0 / 90.0)
		var slid_x: float = settings.flat_offset_x
		var slid_pos: Vector3 = main.screen.global_position
		check(slid_x > 0.3 and is_zero_approx(settings.angle_yaw), "Pre-chord slide works (lock_horizon=%s)" % str(locked))
		ctrl.trigger_held = true
		main._update_grab(1.0 / 90.0)
		check(is_equal_approx(settings.flat_offset_x, slid_x) and is_zero_approx(settings.angle_yaw), "SLIDE->ORBIT transition has zero jump (lock_horizon=%s)" % str(locked))
		_aim(ctrl, 14.0, 0.0, 0.0)
		main._update_grab(1.0 / 90.0)
		for step in range(1, 13):
			_aim(ctrl, 14.0 + float(step) * 0.8, float(step) * 0.5, float(step) * 1.5)
			main._update_grab(1.0 / 90.0)
		check(settings.angle_yaw < -5.0 and is_zero_approx(settings.angle_roll), "Grip+Trigger orbits flat screen with zero roll (lock_horizon=%s)" % str(locked))
		if locked:
			check(is_zero_approx(settings.flat_rotation), "lock_horizon blocks twist while chord-orbiting")
		else:
			check(absf(settings.flat_rotation) > 2.0, "Unlocked chord-orbit still allows twist")
		var orb_yaw: float = settings.angle_yaw
		var orb_pos: Vector3 = main.screen.global_position
		ctrl.trigger_held = false
		main._update_grab(1.0 / 90.0)
		check(is_equal_approx(settings.angle_yaw, orb_yaw) and main.screen.global_position.distance_to(slid_pos) < 0.005 and main.screen.global_position.distance_to(orb_pos) < 0.005, "ORBIT->SLIDE transition keeps screen pinned with zero jump (lock_horizon=%s)" % str(locked))
		main._on_grab_ended(ctrl)

	_reset(main, settings)
	settings.flat_video_pan = true
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 10.0, 0.0)
	main._update_grab(1.0 / 90.0)
	var pre_zoom_x: float = settings.flat_offset_x
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	main._update_grab(1.0 / 90.0)
	check(is_equal_approx(settings.flat_offset_x, pre_zoom_x) and is_zero_approx(settings.photo_pan_x), "Mid-grab 1x->2x in SLIDE mode re-anchors without jump")
	settings.picture_zoom = 1.0
	main.screen.displayed_zoom = 1.0
	main._update_grab(1.0 / 90.0)
	check(is_equal_approx(settings.flat_offset_x, pre_zoom_x) and is_zero_approx(settings.photo_pan_x), "Mid-grab 2x->1x back to SLIDE re-anchors without jump")
	main._on_grab_ended(ctrl)

	_reset(main, settings)
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	_aim(ctrl, 2.0, 0.0)
	main._update_grab(1.0 / 90.0)
	_aim(ctrl, 86.0, 0.0)
	main._update_grab(1.0 / 90.0)
	check(is_finite(settings.flat_offset_x) and is_equal_approx(settings.flat_offset_x, settings.FLAT_OFFSET_LIMIT), "Extreme 86° ray clamps cleanly to FLAT_OFFSET_LIMIT")
	var clamped_x: float = settings.flat_offset_x
	_aim(ctrl, 90.0, 0.0)
	main._update_grab(1.0 / 90.0)
	check(is_finite(settings.flat_offset_x) and is_equal_approx(settings.flat_offset_x, clamped_x), "Parallel 90° ray holds last valid offset without NaN or flip")
	main._on_grab_ended(ctrl)

	_reset(main, settings)
	settings.flat_offset_x = 0.02
	settings.flat_offset_y = -0.03
	ctrl.grip_held = true
	main._on_grab_started(ctrl)
	main._on_grab_ended(ctrl)
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y), "Release near zero snaps offset to (0, 0)")

	_reset(main, settings)
	settings.flat_offset_x = 0.25
	main.screen.refresh()
	ctrl.grip_held = true
	main._on_grab_started(ctrl)
	main._on_grab_ended(ctrl)
	check(is_equal_approx(settings.flat_offset_x, 0.25), "Deliberate 0.25 m offset does not snap back")

	for ox in [3.0, 5.0]:
		_reset(main, settings)
		settings.flat_offset_x = ox
		main.screen.refresh()
		var before_pivot: Vector3 = main.screen.global_position
		ctrl.grip_held = true
		ctrl.trigger_held = true
		_aim(ctrl, 0.0, 0.0, 0.0)
		main._on_grab_started(ctrl)
		_aim(ctrl, 2.0, 0.0, 0.0)
		main._update_grab(1.0 / 90.0)
		for step in range(1, 16):
			_aim(ctrl, 2.0 + float(step) * 2.8, 0.0, float(step) * 1.0)
			main._update_grab(1.0 / 90.0)
		var after_pivot: Vector3 = main.screen.global_position
		check(after_pivot.distance_to(before_pivot) < 0.005 and after_pivot.z < -2.0, "In-place chord angling at ox=%.1f keeps screen pinned (%s vs %s)" % [ox, str(after_pivot), str(before_pivot)])
		ctrl.trigger_held = false
		main._update_grab(1.0 / 90.0)
		check(not main.screen.flat_rotating, "ORBIT->SLIDE transition clears flat_rotating")
		main._on_grab_ended(ctrl)

	_reset(main, settings)
	settings.flat_offset_x = 3.0
	main.screen.refresh()
	var sl_before: Vector3 = main.screen.global_position
	var sl = load("res://scripts/spirit_level.gd").new()
	root.add_child(sl)
	sl.screen = main.screen
	sl.camera = main.camera
	sl.drag_gaze_heading = 0.0
	sl._apply_axis(1, 12.0)
	check(main.screen.global_position.distance_to(sl_before) < 0.005, "SpiritLevel Pitch preserves slid screen pivot")
	sl._apply_axis(2, -25.0)
	check(main.screen.global_position.distance_to(sl_before) < 0.005, "SpiritLevel Centre preserves slid screen pivot")
	sl.free()

	_reset(main, settings)
	var centered_pos: Vector3 = main.screen.global_position
	settings.angle_pitch = 1.9
	VRFlatGrab.preserve_flat_pivot(settings, Basis.IDENTITY, centered_pos)
	main.screen.refresh()
	main._on_grab_started(ctrl)
	main._on_grab_ended(ctrl)
	check(is_zero_approx(settings.angle_pitch) and is_zero_approx(settings.flat_offset_y) and main.screen.global_position.distance_to(centered_pos) < 0.005, "Release pitch snap preserves centered screen position without 10 cm drop")

	for case_x in [0.0, 0.43]:
		_reset(main, settings)
		var target_pos := Vector3(case_x, 0.0, -settings.SCREEN_DISTANCE)
		settings.angle_yaw = -8.0
		VRFlatGrab.preserve_flat_pivot(settings, Basis.IDENTITY, target_pos)
		main.screen.refresh()
		main._on_grab_started(ctrl)
		main._on_grab_ended(ctrl)
		check(is_equal_approx(settings.angle_yaw, -8.0) and main.screen.global_position.distance_to(target_pos) < 0.005 and not is_zero_approx(settings.flat_offset_z), "Release keeps pivot offset on yaw=-8 screen at x=%.2f" % case_x)

	_reset(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	var pan_pos: Vector3 = main.screen.global_position
	settings.angle_pitch = 1.5
	VRFlatGrab.preserve_flat_pivot(settings, Basis.IDENTITY, pan_pos)
	main.screen.refresh()
	main._on_grab_started(ctrl)
	main._on_grab_ended(ctrl)
	check(is_zero_approx(settings.angle_pitch) and main.screen.global_position.distance_to(pan_pos) < 0.005, "Zoomed pan release pitch snap preserves screen position")

	for lv_x in [0.0, 3.0]:
		_reset(main, settings)
		var lv_pos := Vector3(lv_x, 0.0, -settings.SCREEN_DISTANCE)
		settings.angle_pitch = 25.0
		VRFlatGrab.preserve_flat_pivot(settings, Basis.IDENTITY, lv_pos)
		main.screen.refresh()
		VRFlatGrab.level_picture(main, 0.0)
		check(is_zero_approx(settings.angle_pitch) and main.screen.global_position.distance_to(lv_pos) < 0.005, "level_picture preserves screen position at ox=%.1f" % lv_x)

	var stub_rf_script := GDScript.new()
	stub_rf_script.source_code = "extends Node3D\nvar active := true\nfunc apply_render_quality() -> void:\n\tpass\nfunc rotate_scene(_b: Basis) -> void:\n\tpass\n"
	stub_rf_script.reload()
	var stub_rf := Node3D.new()
	stub_rf.set_script(stub_rf_script)
	_reset(main, settings)
	ctrl.grip_held = true
	ctrl.trigger_held = false
	_aim(ctrl, 0.0, 0.0)
	main._on_grab_started(ctrl)
	check(int(main.get_meta("grab_flat_mode", -1)) == VRFlatGrab.FLAT_MODE_SLIDE, "Grab starts in FLAT_MODE_SLIDE")
	main._resonance_field = stub_rf
	settings.immersive_music_visualizer = true
	settings.visualizer_overlay = false
	main._update_grab(1.0 / 90.0)
	check(int(main.get_meta("grab_flat_mode", -1)) == VRFlatGrab.FLAT_MODE_ORBIT and not main.drag_active, "is_flat_video flip mid-grab re-anchors to ORBIT")
	main._on_grab_ended(ctrl)
	main._resonance_field = null
	stub_rf.free()
	settings.immersive_music_visualizer = false

	_reset(main, settings)
	var created_gauge := main.level_gauge == null
	if created_gauge:
		main.level_gauge = load("res://scripts/level_gauge.gd").new()
		main.add_child(main.level_gauge)
		main.level_gauge.strip.screen = main.screen
		main.level_gauge.strip.camera = main.camera
	settings.flat_video_pan = true
	settings.flat_move_mode = settings.FlatMoveMode.ORBIT
	settings.picture_zoom = 1.0
	main.screen.displayed_zoom = 1.0
	ctrl.grip_held = true
	ctrl.trigger_held = false
	main.grab_controller = ctrl
	main._update_spirit_level()
	check(main.level_gauge.target_opacity > 0.0, "Spirit level stays enabled during 1x ORBIT fallback with flat_video_pan")
	settings.picture_zoom = 2.0
	main.screen.displayed_zoom = 2.0
	main._update_spirit_level()
	check(is_zero_approx(main.level_gauge.target_opacity), "Spirit level dismisses during 2x UV pan without Trigger")
	main.grab_controller = null
	main.level_gauge.dismiss()
	if created_gauge:
		main.level_gauge.free()
		main.level_gauge = null


func _test_desktop_resets_and_layers(main: Node, settings: Node) -> void:
	_reset(main, settings)
	settings.flat_offset_x = 1.5
	settings.flat_offset_y = -0.6
	main.screen.flat_desktop = true
	main.screen.refresh()
	check(is_zero_approx(main.screen.position.x) and is_zero_approx(main.screen.position.y), "Desktop flat view ignores flat_offset")
	main.screen.flat_desktop = false
	main.screen.refresh()
	check(is_equal_approx(main.screen.position.x, 1.5) and is_equal_approx(main.screen.position.y, -0.6), "VR flat view applies flat_offset")

	main.recenter(false)
	check(is_equal_approx(settings.flat_offset_x, 1.5) and is_equal_approx(settings.flat_offset_y, -0.6), "recenter(false) preserves persisted flat_offset")
	settings.angle_yaw = 22.0
	settings.angle_pitch = -14.0
	main.recenter(true)
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y) and is_zero_approx(settings.angle_yaw) and is_zero_approx(settings.angle_pitch), "recenter(true) clears flat_offset and FLAT yaw/pitch")

	_reset(main, settings)
	settings.flat_move_mode = settings.FlatMoveMode.SLIDE
	settings.angle_yaw = 35.0
	settings.angle_pitch = 20.0
	main.screen.apply_angles()
	var right_ctrl: XRController3D = main.get_node("Origin/Right")
	right_ctrl.grip_held = true
	right_ctrl.trigger_held = false
	main.grab_controller = right_ctrl
	main.drag_active = true
	main.grab_view = Basis(Vector3.UP, main.screen.view_yaw)
	main.grab_picture = main.grab_view * Basis.from_euler(Vector3(deg_to_rad(20.0), deg_to_rad(35.0), 0.0))
	main.grab_plane_ok = true
	main.grab_local = Vector2.ZERO
	main.grab_last_delta = Vector2(25.0, 25.0)
	main.set_meta("grab_plane_origin", main.screen.position)
	main.set_meta("grab_flat_offset", Vector3.ZERO)
	VRFlatGrab._update_flat_slide(main, right_ctrl, Vector3.FORWARD, 1.0)
	var clamped_off := Vector3(settings.flat_offset_x, settings.flat_offset_y, settings.flat_offset_z)
	var plane_n: Vector3 = (main.grab_view.inverse() * main.grab_picture.z).normalized()
	check(absf(clamped_off.dot(plane_n)) < 0.001, "on-plane slide clamp keeps angled screen strictly on plane (drift=%.5f)" % clamped_off.dot(plane_n))
	main.vr_seek_ctrl.on_trigger_held(main, true, right_ctrl)
	check(main.seek_bar_suppressed and main.trigger_help_controller == null, "Grip+Trigger suppresses seek bar during screen grab")
	main.grab_controller = null
	right_ctrl.grip_held = false

	settings.flat_offset_x = 1.2
	main.screen.refresh()
	main.center_screen()
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y), "center_screen() clears flat_offset")

	settings.flat_offset_x = -1.1
	settings.flat_offset_y = 0.5
	main.screen.refresh()
	main.reset_picture_position()
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y), "reset_picture_position() clears flat_offset")

	settings.flat_offset_x = 1.3
	settings.flat_offset_y = -0.4
	main.screen.refresh()
	main._bake_screen_pose()
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y), "_bake_screen_pose() clears flat_offset")
	main.screen_anchor.global_transform = Transform3D.IDENTITY

	_reset(main, settings)
	settings.video_follow = true
	settings.flat_offset_x = 2.0
	main.screen.refresh()
	main.camera.basis = Basis(Vector3.UP, -PI * 0.5)
	for i in 120:
		main._update_video_glide(1.0 / 30.0)
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y), "video_follow glide completion clears flat_offset")
	settings.video_follow = false

	_reset(main, settings)
	settings.flat_offset_x = -1.4
	settings.flat_offset_y = 0.5
	main.screen.refresh()
	var prev_origin: XROrigin3D = main.video_layer.origin
	var prev_xr: bool = main.video_layer.xr_active
	main.video_layer.origin = main.get_node("Origin")
	main.video_layer.xr_active = true
	var q_layer := OpenXRCompositionLayerQuad.new()
	main.video_layer.origin.add_child(q_layer)
	main.video_layer.layers.append(q_layer)
	main.video_layer._place()
	check(q_layer.global_position.is_equal_approx(main.screen.global_position) and q_layer.global_basis.orthonormalized().is_equal_approx(main.screen.global_basis.orthonormalized()), "Quad video_layer tracks slid screen pose")
	q_layer.free()
	main.video_layer.layers.clear()

	settings.screen_curve = 0.5
	main.screen.refresh()
	var c_layer := OpenXRCompositionLayerCylinder.new()
	main.video_layer.origin.add_child(c_layer)
	main.video_layer.layers.append(c_layer)
	main.video_layer._place()
	var expected_c_pos: Vector3 = main.screen.global_position + main.screen.global_basis.orthonormalized() * Vector3(0.0, 0.0, 1.0 / main.screen.curve_inverse_radius())
	check(c_layer.global_position.distance_to(expected_c_pos) < 0.005 and c_layer.global_basis.orthonormalized().is_equal_approx(main.screen.global_basis.orthonormalized()), "Cylinder video_layer tracks slid screen pose")
	c_layer.free()
	main.video_layer.layers.clear()
	main.video_layer.origin = prev_origin
	main.video_layer.xr_active = prev_xr
	settings.screen_curve = 0.0

	main.screen.refresh()
	main.subtitle_view._place(1.0 / 60.0)
	var expected_sub: Vector3 = main.screen.global_transform.translated_local(Vector3(0.0, 0.0, main.subtitle_view.SURFACE_LIFT)).origin
	check(main.subtitle_view.global_position.distance_to(expected_sub) < 0.005 and main.subtitle_view.global_basis.orthonormalized().is_equal_approx(main.screen.global_basis.orthonormalized()), "subtitle_view tracks slid screen pose")


func _test_persistence_profiles_and_ui(main: Node, settings: Node) -> void:
	var persisted: PackedStringArray = settings._persisted()
	for key in ["flat_move_mode", "flat_offset_x", "flat_offset_y", "flat_offset_z"]:
		check(key in persisted, "Settings._persisted() includes %s" % key)
	check(SettingsBackup._valid_setting("flat_move_mode", 0) and SettingsBackup._valid_setting("flat_move_mode", 1) and not SettingsBackup._valid_setting("flat_move_mode", 2), "SettingsBackup validates flat_move_mode bounds")
	check(SettingsBackup._valid_setting("flat_offset_x", 8.0) and not SettingsBackup._valid_setting("flat_offset_x", 8.5), "SettingsBackup validates flat_offset_x bounds")
	check(SettingsBackup._valid_setting("flat_offset_y", -8.0) and not SettingsBackup._valid_setting("flat_offset_y", -9.0), "SettingsBackup validates flat_offset_y bounds")
	check(SettingsBackup._valid_setting("flat_offset_z", -8.0) and not SettingsBackup._valid_setting("flat_offset_z", 8.5), "SettingsBackup validates flat_offset_z bounds")

	var vp = ViewProfiles.new()
	var cap: Dictionary = vp.capture()
	check(cap.has("flat_move_mode"), "ViewProfiles capture includes flat_move_mode")
	var legacy_vals: Dictionary = cap.duplicate(true)
	legacy_vals.erase("flat_move_mode")
	var legacy_data := {"version": ViewProfiles.VERSION, "active": "", "entries": [{"id": "leg-1", "name": "Legacy", "values": legacy_vals}]}
	check(ViewProfiles.valid(legacy_data), "ViewProfiles accepts legacy profile missing flat_move_mode")
	check(vp.restore(legacy_data) and vp.entries[0]["values"].has("flat_move_mode"), "ViewProfiles backfills flat_move_mode on restore")

	var custom_ids: Dictionary = QuickPanelCustom.valid_ids()
	check(custom_ids.has("flat_move_mode") and custom_ids.has("flat_video_pan"), "QuickPanelCustom catalog includes flat_move_mode and flat_video_pan")

	_reset(main, settings)
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	settings.photo_pan_x = 0.2
	settings.flat_offset_x = 1.5
	settings.flat_offset_y = -0.5
	settings.flat_offset_z = 0.75
	settings.angle_yaw = -20.0
	settings.angle_pitch = 10.0
	var reset_btn: Button = main.ui.get_node("%ResetAngles")
	reset_btn.pressed.emit()
	check(is_zero_approx(settings.flat_offset_x) and is_zero_approx(settings.flat_offset_y) and is_zero_approx(settings.flat_offset_z) and is_zero_approx(settings.angle_yaw) and is_zero_approx(settings.angle_pitch) and is_zero_approx(settings.photo_pan_x), "Main UI ResetAngles clears angles, offsets (xyz) and pan even with flat_video_pan enabled")

	_reset(main, settings)
	check(VRFlatGrab.help_move_label(main, false) == "Slide screen flat", "Help label in SLIDE mode")
	check(VRFlatGrab.help_move_label(main, true) == "Angle / orbit screen", "Help chord label in SLIDE mode")
	settings.flat_move_mode = settings.FlatMoveMode.ORBIT
	check(VRFlatGrab.help_move_label(main, false) == "Orbit screen, level", "Help label in ORBIT mode")
	settings.flat_video_pan = true
	settings.picture_zoom = 2.0
	check(VRFlatGrab.help_move_label(main, false) == "Pan zoomed video", "Help label in zoomed pan mode")
	check(VRFlatGrab.help_chord_label() == "2D tilt, prev / next", "Help chord summary in ORBIT mode")
	settings.flat_move_mode = settings.FlatMoveMode.SLIDE
	check(VRFlatGrab.help_chord_label() == "Angle screen, 2D tilt, prev / next", "Help chord summary in SLIDE mode")
	var saved_profile: int = VpxTheme.profile
	var prev_was_active: bool = main.ui.was_active
	main.ui.was_active = true
	VpxTheme.profile = VpxTheme.Profile.VR
	var qp = main.ui.quick
	qp.show_tab(0)
	var qp_pan_row: Control = null
	var ui_pan_row: Control = null
	for node in qp.find_children("*", "Control", true, false):
		if str(node.get("title")) == "Pan zoomed 2D videos with grip": qp_pan_row = node
	for node in main.ui.find_children("*", "Control", true, false):
		if str(node.get("title")) == "Pan zoomed 2D videos with grip": ui_pan_row = node
	var prev_vpx_img = main.player.image
	var qp_helpers = load("res://scripts/quick_panel_helpers.gd")
	settings.flat_move_mode = settings.FlatMoveMode.SLIDE
	main.ui._sync()
	qp_helpers.sync_panel(qp)
	check(qp_pan_row != null and qp_pan_row.visible and ui_pan_row != null and ui_pan_row.visible, "flat_video_pan row visible on VR flat video")
	check("slides the 2D screen flat" in main.ui.sync_angles_hint.text, "VR flat video hint matches SLIDE mode")
	settings.flat_move_mode = settings.FlatMoveMode.ORBIT
	main.ui._sync()
	check("orbits the 2D screen" in main.ui.sync_angles_hint.text, "VR flat video hint matches ORBIT mode")
	var fake_img := VPXPanorama.new()
	main.player.image = fake_img
	main.ui._sync()
	qp_helpers.sync_panel(qp)
	check(qp_pan_row != null and not qp_pan_row.visible and ui_pan_row != null and not ui_pan_row.visible, "flat_video_pan row hidden on VR flat photo in Quick Panel and Main UI")
	var saved_slots: PackedStringArray = PackedStringArray(settings.quick_custom_slots)
	settings.quick_custom_slots = PackedStringArray(["flat_video_pan"])
	qp.show_tab(6)
	qp.custom_tab.rebuild()
	main.player.image = null
	qp_helpers.sync_panel(qp)
	var custom_pan_card: Control = qp.custom_tab._slot_nodes.get("flat_video_pan") as Control
	check(custom_pan_card != null and custom_pan_card.visible, "Custom tab flat_video_pan card visible on VR flat video")
	main.player.image = fake_img
	qp_helpers.sync_panel(qp)
	check(custom_pan_card != null and not custom_pan_card.visible, "Custom tab flat_video_pan card hidden on VR flat photo")
	settings.quick_custom_slots = saved_slots
	qp.custom_tab.rebuild()
	qp.show_tab(0)
	check(main.ui.sync_angles_hint.text.begins_with("At 100% zoom"), "VR flat photo hint matches dual-mode behavior")
	check(main.ui.sync_reset_angles.text == "Reset", "VR flat photo Reset button says 'Reset'")
	VpxTheme.profile = VpxTheme.Profile.DESKTOP
	main.ui._sync()
	qp_helpers.sync_panel(qp)
	check(main.ui.sync_reset_angles.text == "Reset pan", "Desktop flat photo Reset button says 'Reset pan'")
	check(main.ui.sync_angles_hint.text == "Drag with the mouse to pan the flat photo.", "Desktop flat photo hint matches mouse pan")
	main.player.image = prev_vpx_img
	VpxTheme.profile = saved_profile
	main.ui._sync()
	qp_helpers.sync_panel(qp)
	main.ui.was_active = prev_was_active


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	VRFlatGrab = load("res://scripts/vr_flat_grab.gd")
	SettingsBackup = load("res://scripts/settings_backup.gd")
	ViewProfiles = load("res://scripts/view_profiles.gd")
	QuickPanelCustom = load("res://scripts/quick_panel_custom.gd")
	var mp4_path := _make_test_mp4(OS.get_data_dir().path_join("vr_flat_slide_test"))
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
	main.player.open(mp4_path)
	var deadline := Time.get_ticks_msec() + 5000
	while main.player.get_video_texture() == null and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(4)
	check(main.player.has_picture() and not main.player.is_image(), "Test flat video opened")

	_test_slide_basics_and_pinning(main, ctrl, settings)
	_test_transitions_and_safety(main, ctrl, settings)
	_test_desktop_resets_and_layers(main, settings)
	_test_persistence_profiles_and_ui(main, settings)

	print("vr_flat_slide_move: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)
