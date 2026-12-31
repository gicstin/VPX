class_name SpiritLevel
extends Control

const LEVEL_TOLERANCE := 0.5
const SNAP_ZERO := 0.35
const HEADING_MIN := 0.2
const LEVEL_COLOR := Color("8fd694")
const BUBBLE_RANGE := 15.0

var screen: Node3D
var camera: Camera3D
var angles := Vector3.ZERO
var roll_available := true
var interactive := true:
	set(value):
		interactive = value
		mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
		if not interactive:
			hovered_axis = -1
			dragging_axis = -1
			_update_cursor()
			queue_redraw()
var hovered_axis := -1
var dragging_axis := -1
var drag_gaze_heading := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(600, 156)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(_on_mouse_exited)


static func applicable(player: Node, _flat: bool) -> bool:
	return player != null and player.has_picture() and (player.is_image() or not player._audio_only_playing())


func _is_flat_projection() -> bool:
	var cfg := _settings()
	return cfg != null and int(cfg.get("projection")) == 0


func _is_desktop_flat() -> bool:
	return _is_flat_projection() and is_instance_valid(screen) and bool(screen.get("flat_desktop"))


func _is_flat_tilt_axis() -> bool:
	return _is_flat_projection() and is_instance_valid(screen)


static func heading(world: Basis) -> Vector3:
	var forward := -world.z
	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length() < HEADING_MIN:
		var up := world.y * -signf(forward.y)
		flat = Vector3(up.x, 0.0, up.z)
	return flat.normalized()


static func measure(world: Basis, gaze: Basis) -> Vector3:
	world = world.orthonormalized()
	var direction := heading(world)
	var looking := heading(gaze.orthonormalized())
	var centre := wrapf(atan2(direction.x, -direction.z) - atan2(looking.x, -looking.z), -PI, PI)
	var roll := atan2(world.x.y, world.y.y) if Vector2(world.x.y, world.y.y).length() > 0.01 else 0.0
	return Vector3(rad_to_deg(roll), rad_to_deg(asin(clampf(-world.z.y, -1.0, 1.0))), rad_to_deg(centre))


var _last_angles := Vector3(INF, INF, INF)
var _last_roll_avail := false
var _bg_box: StyleBoxFlat


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		if dragging_axis != -1:
			dragging_axis = -1
			_commit_settings()
		hovered_axis = -1
		_update_cursor()
		queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or PerfHelpers.viewport_disabled(self) or not is_instance_valid(screen) or not is_instance_valid(camera):
		return
	var cfg := _settings()
	var next_angles := angles
	var next_roll := roll_available
	if _is_desktop_flat() and cfg != null:
		next_angles = Vector3(float(cfg.get("flat_rotation")), 0.0, 0.0)
		next_roll = true
	else:
		next_angles = measure(screen.global_basis, camera.global_basis)
		next_roll = Vector2(screen.global_basis.x.y, screen.global_basis.y.y).length() > 0.01
		if _is_flat_tilt_axis() and cfg != null:
			next_angles.x = float(cfg.get("flat_rotation"))
			next_roll = true
	if not next_angles.is_finite():
		return
	if next_angles.is_equal_approx(_last_angles) and next_roll == _last_roll_avail:
		return
	angles = next_angles
	roll_available = next_roll
	_last_angles = next_angles
	_last_roll_avail = next_roll
	queue_redraw()


func _draw() -> void:
	if _bg_box == null:
		_bg_box = VpxTheme.outlined(Color(VpxTheme.SURFACE_1, VpxTheme.OVERLAY_ALPHA), VpxTheme.RIM_BORDER, 1, 18, 0, 0)
	draw_style_box(_bg_box, Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	var desktop_flat := _is_desktop_flat()
	var level := roll_available and absf(angles.x) <= LEVEL_TOLERANCE and (desktop_flat or absf(angles.y) <= LEVEL_TOLERANCE)
	draw_string(font, Vector2(22, 30), "SPIRIT LEVEL · 2D TILT" if desktop_flat else "SPIRIT LEVEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, VpxTheme.MUTED)
	var status := "Level" if level else ("Adjust 2D tilt" if desktop_flat else "Adjust tilt / pitch")
	var status_width := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2(size.x - status_width - 22, 30), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, LEVEL_COLOR if level else VpxTheme.TEXT)
	if desktop_flat:
		_draw_axis(0, "2D Tilt", angles.x, true)
	else:
		_draw_axis(0, "2D Tilt" if _is_flat_tilt_axis() else "Tilt", angles.x, roll_available)
		_draw_axis(1, "Pitch", angles.y)
		_draw_axis(2, "Centre", angles.z)


func _axis_count() -> int:
	return 1 if _is_desktop_flat() else 3


func _axis_rect(axis: int) -> Rect2:
	var count := _axis_count()
	var width := (size.x - 44.0) / float(count)
	return Rect2(22.0 + width * axis, 48.0, width, size.y - 58.0)


func _track_bounds(axis: int) -> PackedVector2Array:
	var area := _axis_rect(axis)
	var start := area.position + Vector2(10.0, 76.0)
	var end := start + Vector2(area.size.x - 40.0, 0.0)
	return PackedVector2Array([start, end])


func _axis_at(point: Vector2) -> int:
	for axis in _axis_count():
		var track := _track_bounds(axis)
		var hit := Rect2(track[0].x - 16.0, track[0].y - 24.0, (track[1].x - track[0].x) + 32.0, 48.0)
		if hit.has_point(point):
			return axis
	return -1


func _settings() -> Node:
	return get_node_or_null("/root/Settings")


func _axis_editable(axis: int) -> bool:
	if axis == 0:
		if _is_flat_tilt_axis():
			return true
		var cfg := _settings()
		return roll_available and (cfg == null or not bool(cfg.get("lock_horizon")))
	return not _is_desktop_flat() and (axis == 1 or axis == 2)


func _value_for_x(axis: int, x: float) -> float:
	var track := _track_bounds(axis)
	var half := maxf((track[1].x - track[0].x) * 0.5, 1.0)
	var middle := (track[0].x + track[1].x) * 0.5
	var value := clampf((x - middle) / half, -1.0, 1.0) * BUBBLE_RANGE
	return 0.0 if absf(value) < SNAP_ZERO else value


func _update_cursor() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if interactive and (dragging_axis != -1 or hovered_axis != -1) else CURSOR_ARROW


func _on_mouse_exited() -> void:
	if dragging_axis == -1 and hovered_axis != -1:
		hovered_axis = -1
		_update_cursor()
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not interactive or not is_instance_valid(screen) or not is_instance_valid(camera):
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			var axis := _axis_at(button.position)
			if axis == -1 or not _axis_editable(axis):
				return
			accept_event()
			var looking := heading(camera.global_basis.orthonormalized())
			drag_gaze_heading = atan2(looking.x, -looking.z)
			if button.double_click:
				_apply_axis(axis, 0.0)
				_commit_settings()
				dragging_axis = -1
				_update_cursor()
				return
			dragging_axis = axis
			hovered_axis = axis
			_update_cursor()
			_apply_axis(axis, _value_for_x(axis, button.position.x))
		elif dragging_axis != -1:
			accept_event()
			dragging_axis = -1
			var next_hover := _axis_at(button.position)
			hovered_axis = next_hover if next_hover != -1 and _axis_editable(next_hover) else -1
			_update_cursor()
			_commit_settings()
			queue_redraw()
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	if dragging_axis != -1:
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			dragging_axis = -1
			var next_hover := _axis_at(motion.position)
			hovered_axis = next_hover if next_hover != -1 and _axis_editable(next_hover) else -1
			_update_cursor()
			_commit_settings()
			queue_redraw()
			return
		accept_event()
		_apply_axis(dragging_axis, _value_for_x(dragging_axis, motion.position.x))
		return
	var over := _axis_at(motion.position)
	if over != -1 and not _axis_editable(over):
		over = -1
	if over != hovered_axis:
		hovered_axis = over
		_update_cursor()
		queue_redraw()


func _commit_settings() -> void:
	var cfg := _settings()
	if cfg == null:
		return
	if _is_flat_tilt_axis() and not str(cfg.get("format_path")).is_empty() and cfg.has_method("remember_format"):
		cfg.call("remember_format")
	if cfg.has_method("commit"):
		cfg.call("commit")


func _apply_axis(axis: int, target: float) -> void:
	var cfg := _settings()
	if cfg == null or not is_instance_valid(screen) or not is_instance_valid(camera):
		return
	if axis == 0 and _is_flat_tilt_axis():
		var next_rot := 0.0 if absf(target) < 0.05 else snappedf(target, 0.5)
		cfg.set("flat_rotation", next_rot)
		if not _is_desktop_flat() and not is_zero_approx(float(cfg.get("angle_roll"))):
			cfg.set("angle_roll", 0.0)
			if screen.has_method("apply_angles"):
				screen.call("apply_angles")
		cfg.emit_signal("changed")
		angles.x = next_rot
		roll_available = true
		queue_redraw()
		return
	var current := measure(screen.global_basis, camera.global_basis)
	var next_roll := target if axis == 0 else current.x
	var next_pitch := target if axis == 1 else current.y
	var world_yaw: float
	if axis == 2:
		world_yaw = -(drag_gaze_heading + deg_to_rad(target))
	else:
		var dir := heading(screen.global_basis.orthonormalized())
		world_yaw = -atan2(dir.x, -dir.z)
	var anchor_node := screen.get_parent() as Node3D
	var anchor := anchor_node.global_basis.orthonormalized() if anchor_node != null else Basis.IDENTITY
	var view_yaw_raw: Variant = screen.get("view_yaw")
	var view := Basis(Vector3.UP, float(view_yaw_raw) if view_yaw_raw != null else 0.0)
	var world := Basis.from_euler(Vector3(deg_to_rad(next_pitch), world_yaw, deg_to_rad(next_roll)))
	var euler := (view.inverse() * anchor.inverse() * world).orthonormalized().get_euler()
	var keep_pivot := _is_flat_tilt_axis() and not _is_desktop_flat() and (not is_zero_approx(float(cfg.get("flat_offset_x"))) or not is_zero_approx(float(cfg.get("flat_offset_y"))) or not is_zero_approx(float(cfg.get("flat_offset_z"))))
	var prev_pos: Vector3 = screen.position
	cfg.set("angle_yaw", wrapf(rad_to_deg(euler.y), -180.0, 180.0))
	cfg.set("angle_pitch", clampf(rad_to_deg(euler.x), -90.0, 90.0))
	cfg.set("angle_roll", wrapf(rad_to_deg(euler.z), -180.0, 180.0))
	if keep_pivot:
		load("res://scripts/vr_flat_grab.gd").preserve_flat_pivot(cfg, view, prev_pos)
	if screen.has_method("apply_angles"):
		screen.call("apply_angles")
	cfg.emit_signal("changed")
	angles = measure(screen.global_basis, camera.global_basis)
	roll_available = Vector2(screen.global_basis.x.y, screen.global_basis.y.y).length() > 0.01
	queue_redraw()


func _draw_axis(axis: int, title: String, value: float, available := true) -> void:
	var area := _axis_rect(axis)
	var font := get_theme_default_font()
	var centred := available and absf(value) <= LEVEL_TOLERANCE
	var color := LEVEL_COLOR if centred else VpxTheme.ACCENT
	var text := "—" if not available else ("0.0°" if absf(value) < 0.05 else "%+.1f°" % value)
	if title == "Centre":
		text = "Ahead" if centred else "%.1f° %s" % [absf(value), "→" if value > 0.0 else "←"]
	draw_string(font, area.position + Vector2(0, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, VpxTheme.MUTED)
	draw_string(font, area.position + Vector2(0, 50), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, color if centred else VpxTheme.TEXT)
	var track := _track_bounds(axis)
	var start := track[0]
	var end := track[1]
	var middle := (start + end) * 0.5
	draw_line(start, end, Color(1.0, 1.0, 1.0, 0.14), 4.0, true)
	var zone := (end.x - start.x) * LEVEL_TOLERANCE / BUBBLE_RANGE * 0.5
	draw_style_box(VpxTheme.flat(Color(LEVEL_COLOR, 0.22), 4, 0, 0), Rect2(middle - Vector2(maxf(zone, 5), 10), Vector2(maxf(zone, 5) * 2, 20)))
	draw_line(middle - Vector2(0, 12), middle + Vector2(0, 12), Color(VpxTheme.TEXT, 0.72), 2.0, true)
	if available:
		var bubble := middle + Vector2(clampf(value / BUBBLE_RANGE, -1.0, 1.0) * (end.x - start.x) * 0.5, 0)
		var active := dragging_axis == axis
		var hovered := hovered_axis == axis
		if active or hovered:
			draw_circle(bubble, 13.0 if active else 12.0, Color(color, 0.25), true, -1, true)
		draw_circle(bubble, 10.5 if active else (10.0 if hovered else 9.0), color, true, -1, true)
