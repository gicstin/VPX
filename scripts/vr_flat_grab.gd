class_name VRFlatGrab
extends RefCounted

const GRAB_DEADZONE_ROT := 0.05


static func flat_quad_size(base_w: float, source_aspect: float, rotation_deg: float) -> Vector2:
	var src_a := maxf(source_aspect, 0.05)
	var base_h := base_w / src_a
	if absf(rotation_deg) <= 0.001:
		return Vector2(base_w, base_h)
	var theta := deg_to_rad(rotation_deg)
	var c := absf(cos(theta))
	var s := absf(sin(theta))
	return Vector2(base_w * c + base_h * s, base_w * s + base_h * c)


static func flat_angles(target_size: Vector2, base_w: float) -> Vector2:
	var denom := maxf(base_w, 0.001)
	return Vector2(Settings.screen_size * target_size.x / denom, Settings.screen_size * target_size.y / denom)


static func is_flat_video(main: Node) -> bool:
	var rf: Node = main.get("_resonance_field")
	return Settings.projection == Settings.ProjectionMode.FLAT and not (rf != null and bool(rf.get("active")) and not main.player.is_visualizer_overlay_active())


static func can_pan_uv() -> bool:
	return Settings.flat_pan_limit(Settings.pan_tiled) > 0.0001


static func sphere_angles(direction: Vector3) -> Vector2:
	var v := direction.normalized()
	return Vector2(atan2(v.x, -v.z), asin(clampf(v.y, -1.0, 1.0)))


static func flat_move_angles(grab_view: Basis, grab_point: Vector3, point: Vector3, grab_angles: Vector3, speed: float, pitch_limit: float) -> Vector3:
	var inv := grab_view.inverse()
	var a0 := sphere_angles(inv * grab_point)
	var a1 := sphere_angles(inv * point)
	var d_az := wrapf(a1.x - a0.x, -PI, PI)
	var d_el := a1.y - a0.y
	var yaw := grab_angles.x - rad_to_deg(d_az) * speed
	var pitch := clampf(grab_angles.y + rad_to_deg(d_el) * speed, -pitch_limit, pitch_limit)
	return Vector3(yaw, pitch, 0.0)


static func heading(direction: Vector3, fallback: float, min_horizontal: float) -> float:
	if Vector2(direction.x, direction.z).length() < min_horizontal:
		return fallback
	return atan2(-direction.x, -direction.z)


static func local_plane_point(main: Node, controller: XRController3D, grab_picture: Basis) -> Dictionary:
	var anchor: Node3D = main.screen_anchor
	var origin := anchor.to_local(controller.global_position)
	var dir: Vector3 = (anchor.global_basis.inverse() * controller.aim_direction()).normalized()
	var normal: Vector3 = grab_picture.z
	var denom: float = dir.dot(normal)
	if absf(denom) < 0.05:
		return {"ok": false, "local": Vector2.ZERO}
	var center: Vector3 = grab_picture * Vector3(0.0, 0.0, -Settings.SCREEN_DISTANCE)
	var t: float = (center - origin).dot(normal) / denom
	if t <= 0.0:
		return {"ok": false, "local": Vector2.ZERO}
	var local: Vector3 = grab_picture.inverse() * (origin + dir * t - center)
	return {"ok": true, "local": Vector2(local.x, local.y)}


static func begin_drag(main: Node, controller: XRController3D) -> void:
	main.grab_point = main._grab_point(controller)
	main.grab_angles = Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)
	main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
	main.grab_flat_rotation = Settings.flat_rotation
	main.grab_view = Basis(Vector3.UP, main.screen.view_yaw)
	main.grab_picture = main.grab_view * Basis.from_euler(Vector3(deg_to_rad(main.grab_angles.y), deg_to_rad(main.grab_angles.x), deg_to_rad(main.grab_angles.z)))
	main.grab_free = controller.trigger_held and not Settings.lock_horizon
	main.grab_pan_mode = is_flat_video(main) and main._flat_pan_active() and can_pan_uv()
	main.grab_last_delta = Vector2.ZERO
	main.set_meta("grab_pan_zoom", Settings.picture_zoom)
	main.grab_content = main.grab_picture.inverse() * main.grab_point
	var plane_hit := local_plane_point(main, controller, main.grab_picture)
	main.grab_plane_ok = bool(plane_hit["ok"])
	main.grab_local = plane_hit["local"]
	main.level_yaw = main.grab_angles.x
	main.level_roll = main.grab_angles.z
	main.level_heading = heading(main.grab_view.inverse() * main.grab_point, 0.0, main.TURN_MIN_HORIZONTAL)
	main.grab_rotation.reset(main._controller_basis(controller))


static func _twist_step(main: Node, controller: XRController3D, delta: float) -> float:
	var twist_sign := -1.0 if Settings.invert_twist_rotation else 1.0
	return float(main.grab_rotation.step(main._controller_basis(controller), delta)) * twist_sign


static func _apply_twist_to_flat(main: Node, twist: float, speed: float) -> void:
	main.screen.flat_rotating = true
	var next_rot := wrapf(main.grab_flat_rotation - twist * speed, -180.0, 180.0)
	Settings.flat_rotation = 0.0 if absf(next_rot) < GRAB_DEADZONE_ROT else next_rot
	main.screen.apply_flat_rotation()


static func _snap_flat_rotation(main: Node) -> void:
	if absf(Settings.flat_rotation) < main.RELEASE_ROLL_SNAP and not is_zero_approx(Settings.flat_rotation):
		Settings.flat_rotation = 0.0
		main.screen.apply_flat_rotation()


static func _reanchor_pan_mode(main: Node, controller: XRController3D, want_pan: bool) -> void:
	main.grab_pan_mode = want_pan
	main.drag_active = false
	main.grab_point = main._grab_point(controller)
	main.grab_angles = Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)
	main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
	main.grab_flat_rotation = Settings.flat_rotation
	main.grab_free = controller.trigger_held and not Settings.lock_horizon
	main.grab_view = Basis(Vector3.UP, main.screen.view_yaw)
	main.grab_picture = main.grab_view * Basis.from_euler(Vector3(deg_to_rad(main.grab_angles.y), deg_to_rad(main.grab_angles.x), deg_to_rad(main.grab_angles.z)))
	main.grab_content = main.grab_picture.inverse() * main.grab_point
	var plane_hit := local_plane_point(main, controller, main.grab_picture)
	main.grab_plane_ok = bool(plane_hit["ok"])
	main.grab_local = plane_hit["local"]
	main.grab_last_delta = Vector2.ZERO
	main.set_meta("grab_pan_zoom", Settings.picture_zoom)
	main.level_yaw = main.grab_angles.x
	main.level_roll = main.grab_angles.z
	main.level_heading = heading(main.grab_view.inverse() * main.grab_point, 0.0, main.TURN_MIN_HORIZONTAL)
	main.grab_rotation.reset(main._controller_basis(controller))


static func update_picture_grab(main: Node, controller: XRController3D, delta: float) -> void:
	var speed: float = Settings.drag_speed
	var free_rotate: bool = controller.trigger_held and not Settings.lock_horizon
	var point: Vector3 = main._grab_point(controller)
	var flat_video := is_flat_video(main)
	var want_pan: bool = flat_video and main._flat_pan_active() and can_pan_uv()
	if want_pan != main.grab_pan_mode:
		_reanchor_pan_mode(main, controller, want_pan)
		point = main.grab_point
	if want_pan:
		if free_rotate != main.grab_free:
			begin_drag(main, controller)
			main.drag_active = false
			point = main.grab_point
		if free_rotate:
			var twist := _twist_step(main, controller, delta)
			if main.grab_rotation.active:
				_apply_twist_to_flat(main, twist, speed)
				return
		if not main.drag_active:
			if rad_to_deg(main.grab_point.angle_to(point)) <= main.DRAG_DEADZONE:
				return
			main.drag_active = true
			main.grab_point = point
			main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
			var start_hit := local_plane_point(main, controller, main.grab_picture)
			main.grab_plane_ok = bool(start_hit["ok"])
			main.grab_local = start_hit["local"]
			main.grab_last_delta = Vector2.ZERO
			main.set_meta("grab_pan_zoom", Settings.picture_zoom)
			return
		var prev_zoom := float(main.get_meta("grab_pan_zoom", Settings.picture_zoom))
		if not is_equal_approx(prev_zoom, Settings.picture_zoom):
			main.set_meta("grab_pan_zoom", Settings.picture_zoom)
			main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
			var zoom_hit := local_plane_point(main, controller, main.grab_picture)
			main.grab_plane_ok = bool(zoom_hit["ok"])
			main.grab_local = zoom_hit["local"]
			main.grab_last_delta = Vector2.ZERO
			return
		var hit := local_plane_point(main, controller, main.grab_picture)
		if bool(hit["ok"]):
			if main.grab_plane_ok:
				main.grab_last_delta = hit["local"] - main.grab_local
			else:
				main.grab_plane_ok = true
				main.grab_local = hit["local"]
				main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
				main.grab_last_delta = Vector2.ZERO
		var delta_local: Vector2 = main.grab_last_delta
		var quad := main.screen.mesh as QuadMesh
		var quad_size := quad.size if quad != null else flat_quad_size(Settings.flat_screen_width(), main.screen.flat_source_aspect(), Settings.flat_rotation)
		var tiles := float(main.screen._flat_tiles())
		var uv_delta := Vector2(-delta_local.x / maxf(quad_size.x, 0.05), delta_local.y / maxf(quad_size.y, 0.05)) * (tiles * speed / maxf(Settings.picture_zoom, 0.01))
		var target: Vector2 = main.grab_pan + uv_delta
		Settings.pan_photo(target - Vector2(Settings.photo_pan_x, Settings.photo_pan_y))
		return
	if not main.drag_active and rad_to_deg(main.grab_point.angle_to(point)) > main.DRAG_DEADZONE:
		main.drag_active = true
		if main.grab_rotation.active:
			main.grab_point = point
			main.grab_content = main.grab_picture.inverse() * point
			var plane_hit := local_plane_point(main, controller, main.grab_picture)
			main.grab_plane_ok = bool(plane_hit["ok"])
			main.grab_local = plane_hit["local"]
			main.level_heading = heading(main.grab_view.inverse() * point, 0.0, main.TURN_MIN_HORIZONTAL)
		else:
			begin_drag(main, controller)
			point = main.grab_point
	if free_rotate != main.grab_free:
		begin_drag(main, controller)
		point = main.grab_point
	var filtered: Vector3 = point if main.drag_active else main.grab_point
	var angles: Vector3 = main.grab_angles
	var rotated_flat := false
	if free_rotate:
		var twist := _twist_step(main, controller, delta)
		if flat_video:
			if main.grab_rotation.active:
				_apply_twist_to_flat(main, twist, speed)
				rotated_flat = true
			angles = flat_move_angles(main.grab_view, main.grab_point, filtered, main.grab_angles, speed, main.LEVEL_PAN_PITCH_LIMIT) if main.drag_active else Vector3(main.grab_angles.x, main.grab_angles.y, 0.0)
		else:
			var picture: Basis = _dragged_picture(main, filtered, speed) if main.drag_active else main.grab_picture
			if main.grab_rotation.active:
				picture = Basis(-filtered, deg_to_rad(twist * speed)) * picture
			angles = _picture_angles(main.grab_view, picture)
	else:
		if Settings.lock_horizon or (absf(main.level_roll) < main.LEVEL_SNAP and absf(Settings.angle_pitch) < main.LEVEL_PITCH_MAX):
			main.level_roll *= exp(-delta * main.LEVEL_RATE)
		if flat_video:
			angles = flat_move_angles(main.grab_view, main.grab_point, filtered, main.grab_angles, speed, main.LEVEL_PAN_PITCH_LIMIT) if main.drag_active else Vector3(main.grab_angles.x, main.grab_angles.y, 0.0)
		elif not main.drag_active:
			angles = Vector3(main.grab_angles.x, main.grab_angles.y, main.level_roll)
		else:
			angles = _turn_angles(main, filtered, speed)
	var next_yaw := wrapf(angles.x, -180.0, 180.0)
	var next_roll := wrapf(angles.z, -180.0, 180.0)
	var angles_changed := not is_equal_approx(next_yaw, Settings.angle_yaw) or not is_equal_approx(angles.y, Settings.angle_pitch) or not is_equal_approx(next_roll, Settings.angle_roll)
	Settings.angle_yaw = next_yaw
	Settings.angle_pitch = angles.y
	Settings.angle_roll = next_roll
	if rotated_flat:
		if angles_changed:
			main.screen._place()
	elif angles_changed:
		main._apply_grab_angles()


static func end_picture_grab(main: Node, controller: XRController3D) -> void:
	main.screen.flat_rotating = false
	var flat_video := is_flat_video(main)
	if flat_video and main._flat_pan_active() and can_pan_uv():
		_snap_flat_rotation(main)
		var snapped_angles := false
		if absf(Settings.angle_roll) < main.RELEASE_ROLL_SNAP and not is_zero_approx(Settings.angle_roll):
			Settings.angle_roll = 0.0
			snapped_angles = true
		if absf(Settings.angle_pitch) < main.RELEASE_PITCH_SNAP and not is_zero_approx(Settings.angle_pitch):
			Settings.angle_pitch = 0.0
			snapped_angles = true
		if snapped_angles or not main.grab_angles.is_equal_approx(Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)):
			main._apply_grab_angles()
		controller.pulse(0.15)
		Settings.commit_photo_pan()
		return
	if flat_video:
		_snap_flat_rotation(main)
	if absf(Settings.angle_roll) < main.RELEASE_ROLL_SNAP:
		Settings.angle_roll = 0.0
	if absf(Settings.angle_pitch) < main.RELEASE_PITCH_SNAP:
		Settings.angle_pitch = 0.0
	main._apply_grab_angles()
	if flat_video and not Settings.format_path.is_empty():
		Settings.remember_format()
	controller.pulse(0.15)
	Settings.commit()


static func level_picture(main: Node, turn_degrees: float) -> void:
	var anchor: Basis = main.screen_anchor.global_basis.orthonormalized()
	var view := Basis(Vector3.UP, main.screen.view_yaw)
	var world := anchor * view * Basis.from_euler(Vector3(deg_to_rad(Settings.angle_pitch), deg_to_rad(Settings.angle_yaw), deg_to_rad(Settings.angle_roll)))
	var level := Basis(Vector3.UP, deg_to_rad(turn_degrees)) * Basis.looking_at(SpiritLevel.heading(world), Vector3.UP)
	var euler := (view.inverse() * anchor.inverse() * level).orthonormalized().get_euler()
	Settings.angle_yaw = wrapf(rad_to_deg(euler.y), -180.0, 180.0)
	Settings.angle_pitch = rad_to_deg(euler.x)
	Settings.angle_roll = rad_to_deg(euler.z)
	if is_zero_approx(turn_degrees) and Settings.projection == Settings.ProjectionMode.FLAT and not is_zero_approx(Settings.flat_rotation):
		Settings.flat_rotation = 0.0
		if not Settings.format_path.is_empty():
			Settings.remember_format()
	main.screen.apply_angles()
	if Settings.lock_horizon and not is_zero_approx(Settings.angle_roll):
		main._bake_screen_pose()
	if main.grab_controller != null and not main.panel_grabbed:
		begin_drag(main, main.grab_controller)
	Settings.commit()


static func _dragged_picture(main: Node, point: Vector3, speed: float) -> Basis:
	var axis: Vector3 = main.grab_point.cross(point)
	if axis.length_squared() < 1e-10:
		return main.grab_picture
	return Basis(axis.normalized(), main.grab_point.angle_to(point) * speed) * main.grab_picture


static func _turn_angles(main: Node, point: Vector3, speed: float) -> Vector3:
	var h := heading(main.grab_view.inverse() * point, main.level_heading, main.TURN_MIN_HORIZONTAL)
	main.level_yaw += rad_to_deg(wrapf(h - main.level_heading, -PI, PI)) * speed
	main.level_heading = h
	return Vector3(main.level_yaw, main.grab_angles.y, main.level_roll)


static func _picture_angles(grab_view: Basis, picture: Basis) -> Vector3:
	var euler := (grab_view.inverse() * picture).orthonormalized().get_euler()
	return Vector3(rad_to_deg(euler.y), rad_to_deg(euler.x), rad_to_deg(euler.z))


static func bind_video_layer_overlays(main: Node) -> void:
	var vl: Node = main.get("_video_layer")
	if vl == null:
		return
	var all_nodes: Array = [main.seek_bar, main.osd, main.music_panel, main.level_gauge, main.zoom_indicator]
	var blockers: Array = [main.seek_bar, main.music_panel, main.level_gauge]
	vl.call("set_overlays", all_nodes)
	if vl.has_method("set_blocking_overlays"):
		vl.call("set_blocking_overlays", blockers)
	for lazy_name in ["_help_card", "_radial_menu"]:
		var lazy_node: Node = main.get(lazy_name)
		if lazy_node != null:
			register_overlay(main, lazy_node, true)


static func register_overlay(main: Node, node: Node, blocks_layer := true) -> void:
	var vl: Node = main.get("_video_layer")
	if vl != null and node != null and vl.has_method("register_overlay"):
		vl.call("register_overlay", node, blocks_layer)


static func cancel_picture_motion(main: Node) -> void:
	cancel_panel_resize(main)
	clear_panel_grab(main)
	if main.music_panel != null and main.music_panel.grab_controller != null:
		main.music_panel.end_grab()
	main.grab_controller = null
	main.drag_active = false
	main.grab_rotation.active = false
	if main.screen != null:
		main.screen.flat_rotating = false
	main.grab_free = false
	main.video_gliding = false
	main.video_glide_initializing = false
	main.video_glide_away_time = 0.0


static func on_panel_resize_started(main: Node, corner: int, point: Vector3, controller: XRController3D) -> void:
	var rm: Node = main.get("_radial_menu")
	if not main.panel.is_open() or (rm != null and rm.active):
		return
	if main.panel_resize_controller != null and main.panel_resize_controller != controller:
		return
	var ended_picture: bool = main.grab_controller != null and not main.panel_grabbed
	if main.panel_grabbed:
		clear_panel_grab(main)
		main.grab_controller = null
	elif ended_picture:
		end_picture_grab(main, main.grab_controller)
		main.grab_controller = null
		main.drag_active = false
		main.grab_rotation.active = false
		main.grab_free = false
		main._refresh_help()
	main.panel_resize_controller = controller
	main.panel_resize_corner = corner
	var hit: Dictionary = main.panel.ray_surface_coords(controller.global_position, controller.aim_direction(), true)
	var start_arc_x: float
	var start_y: float
	if hit.get("ok", false):
		start_arc_x = float(hit.arc_x)
		start_y = float(hit.y)
	else:
		var local_pt: Vector3 = main.panel.to_local(point)
		start_arc_x = atan2(local_pt.x, main.panel.curve_radius - local_pt.z) * main.panel.curve_radius if main.panel.curve_radius > 0.0 else local_pt.x
		start_y = local_pt.y
	main.panel_resize_grab_offset = Vector2(start_arc_x - float(corner) * main.panel.panel_size.x * 0.5, start_y + main.panel.panel_size.y * 0.5)
	main.panel_resize_snapped_x = is_equal_approx(Settings.vr_panel_width, 1.0)
	main.panel_resize_snapped_y = is_equal_approx(Settings.vr_panel_height, 1.0)
	main.panel.set_handle_active(corner)


static func cancel_panel_resize(main: Node) -> void:
	if main.panel_resize_controller == null:
		return
	main.panel_resize_controller.cancel_resize()
	main.panel_resize_controller = null
	main.panel_resize_corner = 0
	main.panel.set_handle_active(0)
	main._apply_vr_panel_scale(true)
	Settings.commit()


static func clear_panel_grab(main: Node) -> void:
	if main.grab_controller != null:
		main.grab_controller.panel_grabbing = false
	var was_two_hand: bool = main.panel_two_hand_controller != null
	if was_two_hand:
		main.panel_two_hand_controller.panel_grabbing = false
		main.panel_two_hand_controller = null
	main.panel_grabbed = false
	if main.panel_stick_resizing or was_two_hand:
		main.panel_stick_resizing = false
		main._apply_vr_panel_scale(true)
		Settings.commit()
