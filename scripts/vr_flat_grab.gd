class_name VRFlatGrab
extends RefCounted

const GRAB_DEADZONE_ROT := 0.05
const RELEASE_OFFSET_SNAP := 0.04
const FLAT_MODE_ORBIT := 0
const FLAT_MODE_SLIDE := 1
const FLAT_MODE_PAN := 2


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


static func reset_flat_offset() -> bool:
	var changed := has_flat_offset()
	Settings.flat_offset_x = 0.0
	Settings.flat_offset_y = 0.0
	Settings.flat_offset_z = 0.0
	return changed


static func has_flat_offset() -> bool:
	return not is_zero_approx(Settings.flat_offset_x) or not is_zero_approx(Settings.flat_offset_y) or not is_zero_approx(Settings.flat_offset_z)


static func preserve_flat_pivot(cfg: Node, view_basis: Basis, pivot_pos: Vector3) -> void:
	var rot := view_basis * Basis.from_euler(Vector3(deg_to_rad(float(cfg.get("angle_pitch"))), deg_to_rad(float(cfg.get("angle_yaw"))), deg_to_rad(float(cfg.get("angle_roll")))))
	var orbit_pos := rot * Vector3(0.0, 0.0, -Settings.SCREEN_DISTANCE)
	var limit := Settings.FLAT_OFFSET_LIMIT
	var off := (view_basis.inverse() * (pivot_pos - orbit_pos)).clamp(Vector3(-limit, -limit, -limit), Vector3(limit, limit, limit))
	cfg.set("flat_offset_x", off.x)
	cfg.set("flat_offset_y", off.y)
	cfg.set("flat_offset_z", off.z)


static func angles_hint_text(flat_photo: bool, is_flat: bool, is_vr: bool) -> String:
	if flat_photo:
		return "At 100% zoom, grip slides the photo flat (add Trigger to angle) or orbits depending on 2D screen drag. Above 100% zoom or tiled, grip pans inside the photo." if is_vr else "Drag with the mouse to pan the flat photo."
	if is_flat and is_vr:
		if Settings.flat_move_mode == Settings.FlatMoveMode.SLIDE:
			return "Grip and drag slides the 2D screen flat without angling. Add Trigger to angle in place or twist 2D tilt. Hold stick click to recenter."
		return "Grip and drag orbits the 2D screen around you with the horizon locked. Add Trigger and twist to tilt 2D. Hold stick click to recenter."
	return "Grip and move to drag the picture with the horizon locked. Add the trigger, then twist your wrist to tilt the horizon. Set Roll (tilt) here too. Near-level angles snap flat on release. Grip while pointing at this menu moves the menu. In bed, hold B / Y while looking where you want the picture."


static func flat_drag_mode(main: Node, controller: XRController3D, flat_video: bool) -> int:
	if not flat_video:
		return FLAT_MODE_ORBIT
	if main._flat_pan_active() and can_pan_uv():
		return FLAT_MODE_PAN
	if Settings.flat_move_mode == Settings.FlatMoveMode.SLIDE and not controller.trigger_held:
		return FLAT_MODE_SLIDE
	return FLAT_MODE_ORBIT


static func help_move_label(main: Node, trigger_held: bool) -> String:
	if Settings.projection != Settings.ProjectionMode.FLAT:
		return "Free drag" if trigger_held else "Turn, stays level"
	if main._flat_pan_active() and can_pan_uv():
		return "Pan photo" if main.player.is_image() else "Pan zoomed video"
	if Settings.flat_move_mode == Settings.FlatMoveMode.SLIDE:
		return "Angle / orbit screen" if trigger_held else "Slide screen flat"
	return "Move screen" if trigger_held else "Orbit screen, level"


static func help_chord_label(main: Node = null) -> String:
	if Settings.projection == Settings.ProjectionMode.FLAT:
		if main != null and main._flat_pan_active() and can_pan_uv():
			return "2D tilt, prev / next"
		return "Angle screen, 2D tilt, prev / next" if Settings.flat_move_mode == Settings.FlatMoveMode.SLIDE else "2D tilt, prev / next"
	return "Free rotate, prev / next"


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


static func _surface_plane_origin(main: Node, controller: XRController3D) -> Vector3:
	if main.screen != null and Settings.projection == Settings.ProjectionMode.FLAT:
		var hit: Dictionary = main.screen.hit_from_ray(controller.global_position, controller.aim_direction())
		if bool(hit.get("ok", false)):
			return main.screen_anchor.to_local(hit["point"])
		return main.screen.position
	return main.grab_picture * Vector3(0.0, 0.0, -Settings.SCREEN_DISTANCE)


static func _anchor_plane(main: Node, controller: XRController3D) -> void:
	var plane_origin := _surface_plane_origin(main, controller)
	main.set_meta("grab_plane_origin", plane_origin)
	var plane_hit := local_plane_point(main, controller, main.grab_picture, plane_origin)
	main.grab_plane_ok = bool(plane_hit["ok"])
	main.grab_local = plane_hit["local"]
	main.grab_last_delta = Vector2.ZERO


static func local_plane_point(main: Node, controller: XRController3D, grab_picture: Basis, plane_origin: Variant = null) -> Dictionary:
	var anchor: Node3D = main.screen_anchor
	var origin := anchor.to_local(controller.global_position)
	var dir: Vector3 = (anchor.global_basis.inverse() * controller.aim_direction()).normalized()
	var normal: Vector3 = grab_picture.z
	var denom: float = dir.dot(normal)
	if absf(denom) < 0.05:
		return {"ok": false, "local": Vector2.ZERO}
	var center: Vector3 = (plane_origin as Vector3) if plane_origin is Vector3 else (main.screen.position if main.screen != null else grab_picture * Vector3(0.0, 0.0, -Settings.SCREEN_DISTANCE))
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
	var mode := flat_drag_mode(main, controller, is_flat_video(main))
	main.grab_free = controller.trigger_held and not Settings.lock_horizon
	if not main.grab_free:
		main.screen.flat_rotating = false
	main.grab_pan_mode = mode == FLAT_MODE_PAN
	main.set_meta("grab_flat_mode", mode)
	main.set_meta("grab_flat_offset", Vector3(Settings.flat_offset_x, Settings.flat_offset_y, Settings.flat_offset_z))
	main.set_meta("grab_pivot", main.screen.position)
	main.set_meta("grab_pan_zoom", Settings.picture_zoom)
	main.grab_content = main.grab_picture.inverse() * main.grab_point
	_anchor_plane(main, controller)
	main.level_yaw = main.grab_angles.x
	main.level_roll = main.grab_angles.z
	main.level_heading = heading(main.grab_view.inverse() * main.grab_point, 0.0, main.TURN_MIN_HORIZONTAL)
	main.grab_rotation.reset(main._controller_basis(controller))


static func begin_screen_grab(main: Node, controller: XRController3D) -> void:
	main.vr_seek_ctrl.suppress(main)
	main.seek_bar_suppressed = true
	if main.trigger_help_controller == controller:
		main.trigger_help_controller = null
	begin_drag(main, controller)
	main.drag_active = false
	main._refresh_help()


static func recenter_flat(main: Node) -> void:
	var changed := reset_flat_offset()
	if Settings.projection == Settings.ProjectionMode.FLAT and (not is_zero_approx(Settings.angle_yaw) or not is_zero_approx(Settings.angle_pitch)):
		Settings.angle_yaw = 0.0
		Settings.angle_pitch = 0.0
		changed = true
	if changed:
		main.screen.apply_angles()
		Settings.commit()


static func screen_off_axis(main: Node) -> float:
	var gaze: Vector3 = -main.camera.global_basis.z
	var direction: Vector3 = (-main.screen_anchor.global_basis.z if has_flat_offset() else main.screen.global_position - main.camera.global_position) if Settings.projection == Settings.ProjectionMode.FLAT else -main.screen.global_basis.z
	return rad_to_deg(FloatPanel.level(direction).angle_to(FloatPanel.level(gaze)))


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


static func _reanchor_pan_mode(main: Node, controller: XRController3D, mode: int) -> void:
	if mode == FLAT_MODE_SLIDE:
		main.screen.flat_rotating = false
	main.grab_pan_mode = mode == FLAT_MODE_PAN
	main.drag_active = false
	main.grab_point = main._grab_point(controller)
	main.grab_angles = Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)
	main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
	main.grab_flat_rotation = Settings.flat_rotation
	main.grab_free = controller.trigger_held and not Settings.lock_horizon
	if not main.grab_free:
		main.screen.flat_rotating = false
	main.grab_view = Basis(Vector3.UP, main.screen.view_yaw)
	main.grab_picture = main.grab_view * Basis.from_euler(Vector3(deg_to_rad(main.grab_angles.y), deg_to_rad(main.grab_angles.x), deg_to_rad(main.grab_angles.z)))
	main.grab_content = main.grab_picture.inverse() * main.grab_point
	_anchor_plane(main, controller)
	main.set_meta("grab_flat_mode", mode)
	main.set_meta("grab_flat_offset", Vector3(Settings.flat_offset_x, Settings.flat_offset_y, Settings.flat_offset_z))
	main.set_meta("grab_pivot", main.screen.position)
	main.set_meta("grab_pan_zoom", Settings.picture_zoom)
	main.level_yaw = main.grab_angles.x
	main.level_roll = main.grab_angles.z
	main.level_heading = heading(main.grab_view.inverse() * main.grab_point, 0.0, main.TURN_MIN_HORIZONTAL)
	main.grab_rotation.reset(main._controller_basis(controller))


static func _update_flat_pan(main: Node, controller: XRController3D, point: Vector3, free_rotate: bool, speed: float, delta: float) -> void:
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
		_anchor_plane(main, controller)
		main.set_meta("grab_pan_zoom", Settings.picture_zoom)
		return
	var prev_zoom := float(main.get_meta("grab_pan_zoom", Settings.picture_zoom))
	if not is_equal_approx(prev_zoom, Settings.picture_zoom):
		main.set_meta("grab_pan_zoom", Settings.picture_zoom)
		main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
		_anchor_plane(main, controller)
		return
	var hit := local_plane_point(main, controller, main.grab_picture, main.get_meta("grab_plane_origin", main.screen.position))
	if bool(hit["ok"]):
		if main.grab_plane_ok:
			main.grab_last_delta = hit["local"] - main.grab_local
		else:
			main.grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
			_anchor_plane(main, controller)
	var delta_local: Vector2 = main.grab_last_delta
	var quad := main.screen.mesh as QuadMesh
	var quad_size := quad.size if quad != null else flat_quad_size(Settings.flat_screen_width(), main.screen.flat_source_aspect(), Settings.flat_rotation)
	var tiles := float(main.screen._flat_tiles())
	var uv_delta := Vector2(-delta_local.x / maxf(quad_size.x, 0.05), delta_local.y / maxf(quad_size.y, 0.05)) * (tiles * speed / maxf(Settings.picture_zoom, 0.01))
	var target: Vector2 = main.grab_pan + uv_delta
	Settings.pan_photo(target - Vector2(Settings.photo_pan_x, Settings.photo_pan_y))


static func _clamp_ray(p: Vector3, step: Vector3, limit: float) -> Vector3:
	var t := 1.0
	for i in 3:
		if step[i] > 1e-6:
			t = minf(t, (limit - p[i]) / step[i])
		elif step[i] < -1e-6:
			t = minf(t, (-limit - p[i]) / step[i])
	return (p + step * clampf(t, 0.0, 1.0)).clamp(Vector3(-limit, -limit, -limit), Vector3(limit, limit, limit))


static func _update_flat_slide(main: Node, controller: XRController3D, point: Vector3, speed: float) -> void:
	if not main.drag_active:
		if rad_to_deg(main.grab_point.angle_to(point)) <= main.DRAG_DEADZONE:
			return
		main.drag_active = true
		main.grab_point = point
		main.set_meta("grab_flat_offset", Vector3(Settings.flat_offset_x, Settings.flat_offset_y, Settings.flat_offset_z))
		_anchor_plane(main, controller)
		return
	var hit := local_plane_point(main, controller, main.grab_picture, main.get_meta("grab_plane_origin", main.screen.position))
	if bool(hit["ok"]):
		if main.grab_plane_ok:
			main.grab_last_delta = hit["local"] - main.grab_local
		else:
			main.set_meta("grab_flat_offset", Vector3(Settings.flat_offset_x, Settings.flat_offset_y, Settings.flat_offset_z))
			_anchor_plane(main, controller)
	var base_offset: Vector3 = main.get_meta("grab_flat_offset", Vector3.ZERO)
	var limit := Settings.FLAT_OFFSET_LIMIT
	var base := base_offset.clamp(Vector3(-limit, -limit, -limit), Vector3(limit, limit, limit))
	var inv_view: Basis = main.grab_view.inverse()
	var u: Vector3 = inv_view * main.grab_picture.x
	var v: Vector3 = inv_view * main.grab_picture.y
	var p1 := _clamp_ray(base, u * (main.grab_last_delta.x * speed), limit)
	var next := _clamp_ray(p1, v * (main.grab_last_delta.y * speed), limit)
	if not is_equal_approx(next.x, Settings.flat_offset_x) or not is_equal_approx(next.y, Settings.flat_offset_y) or not is_equal_approx(next.z, Settings.flat_offset_z):
		Settings.flat_offset_x = next.x
		Settings.flat_offset_y = next.y
		Settings.flat_offset_z = next.z
		main.screen._place()


static func update_picture_grab(main: Node, controller: XRController3D, delta: float) -> void:
	var speed: float = Settings.drag_speed
	var free_rotate: bool = controller.trigger_held and not Settings.lock_horizon
	var point: Vector3 = main._grab_point(controller)
	var flat_video := is_flat_video(main)
	var mode := flat_drag_mode(main, controller, flat_video)
	var prev_mode := int(main.get_meta("grab_flat_mode", FLAT_MODE_ORBIT))
	if mode != prev_mode:
		_reanchor_pan_mode(main, controller, mode)
		point = main.grab_point
	if mode == FLAT_MODE_PAN:
		_update_flat_pan(main, controller, point, free_rotate, speed, delta)
		return
	if mode == FLAT_MODE_SLIDE:
		_update_flat_slide(main, controller, point, speed)
		return
	if not main.drag_active and rad_to_deg(main.grab_point.angle_to(point)) > main.DRAG_DEADZONE:
		main.drag_active = true
		if main.grab_rotation.active:
			main.grab_point = point
			main.grab_content = main.grab_picture.inverse() * point
			_anchor_plane(main, controller)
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
	if flat_video and Settings.flat_move_mode == Settings.FlatMoveMode.SLIDE and controller.trigger_held and angles_changed:
		preserve_flat_pivot(Settings, main.grab_view, main.get_meta("grab_pivot", main.screen.position))
	if rotated_flat:
		if angles_changed:
			main.screen._place()
	elif angles_changed:
		main._apply_grab_angles()


static func end_picture_grab(main: Node, controller: XRController3D) -> void:
	main.screen.flat_rotating = false
	var flat_video := is_flat_video(main)
	var prev_pos: Vector3 = main.screen.position
	var view_basis := Basis(Vector3.UP, main.screen.view_yaw)
	var had_offset := has_flat_offset()
	if flat_video and main._flat_pan_active() and can_pan_uv():
		_snap_flat_rotation(main)
		var snapped_angles := false
		if absf(Settings.angle_roll) < main.RELEASE_ROLL_SNAP and not is_zero_approx(Settings.angle_roll):
			Settings.angle_roll = 0.0
			snapped_angles = true
		if absf(Settings.angle_pitch) < main.RELEASE_PITCH_SNAP and not is_zero_approx(Settings.angle_pitch):
			Settings.angle_pitch = 0.0
			snapped_angles = true
		if snapped_angles and had_offset:
			preserve_flat_pivot(Settings, view_basis, prev_pos)
		if snapped_angles or not main.grab_angles.is_equal_approx(Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)):
			main._apply_grab_angles()
		controller.pulse(0.15)
		Settings.commit_photo_pan()
		return
	if flat_video:
		_snap_flat_rotation(main)
	var snapped_default := false
	if absf(Settings.angle_roll) < main.RELEASE_ROLL_SNAP:
		if not is_zero_approx(Settings.angle_roll): snapped_default = true
		Settings.angle_roll = 0.0
	if absf(Settings.angle_pitch) < main.RELEASE_PITCH_SNAP:
		if not is_zero_approx(Settings.angle_pitch): snapped_default = true
		Settings.angle_pitch = 0.0
	if flat_video and had_offset and snapped_default:
		preserve_flat_pivot(Settings, view_basis, prev_pos)
	if flat_video and is_zero_approx(Settings.angle_yaw) and is_zero_approx(Settings.angle_pitch):
		if absf(Settings.flat_offset_x) < RELEASE_OFFSET_SNAP:
			Settings.flat_offset_x = 0.0
		if absf(Settings.flat_offset_y) < RELEASE_OFFSET_SNAP:
			Settings.flat_offset_y = 0.0
		if absf(Settings.flat_offset_z) < RELEASE_OFFSET_SNAP:
			Settings.flat_offset_z = 0.0
	main._apply_grab_angles()
	if flat_video and not Settings.format_path.is_empty():
		Settings.remember_format()
	controller.pulse(0.15)
	Settings.commit()


static func level_picture(main: Node, turn_degrees: float) -> void:
	var anchor: Basis = main.screen_anchor.global_basis.orthonormalized()
	var view := Basis(Vector3.UP, main.screen.view_yaw)
	var prev_pos: Vector3 = main.screen.position
	var keep_pivot := Settings.projection == Settings.ProjectionMode.FLAT and has_flat_offset()
	var world := anchor * view * Basis.from_euler(Vector3(deg_to_rad(Settings.angle_pitch), deg_to_rad(Settings.angle_yaw), deg_to_rad(Settings.angle_roll)))
	var level := Basis(Vector3.UP, deg_to_rad(turn_degrees)) * Basis.looking_at(SpiritLevel.heading(world), Vector3.UP)
	var euler := (view.inverse() * anchor.inverse() * level).orthonormalized().get_euler()
	Settings.angle_yaw = wrapf(rad_to_deg(euler.y), -180.0, 180.0)
	Settings.angle_pitch = rad_to_deg(euler.x)
	Settings.angle_roll = rad_to_deg(euler.z)
	if keep_pivot:
		preserve_flat_pivot(Settings, view, prev_pos)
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
	if main.has_meta("_speaker_stage_3d"):
		blockers.append(main.get_meta("_speaker_stage_3d"))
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
