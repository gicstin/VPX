extends Control

const CANVAS_SIZE := Vector2(1100.0, 480.0)
const TRACK_HEIGHT_IDLE := 12.0
const TRACK_HEIGHT_ACTIVE := 18.0
const BUTTON_Y := 424.0
const BUTTON_H := 42.0
const BUTTON_GAP := 10.0

var bar_rect := Rect2(48.0, 386.0, 1004.0, 14.0)
var bar_center_y := 393.0
var duration := 1.0
var current_time := 0.0
var hover_time := -1.0
var cursor_x := -1.0
var hover_weight := 0.0
var fine_weight := 0.0
var fine_scale := 1.0
var snapped := false
var snapped_bookmark := false
var caret_visible := false
var caret_x := 550.0
var caret_top_y := 300.0
var pinned := false
var paused := false
var has_marks := false
var is_bookmarked := false
var hovered_button := ""
var pressed_button := ""
var pointer_px := Vector2(-1.0, -1.0)
var loop_range := Vector2(-1.0, -1.0)
var filter_segments: Array = []
var button_rects := {}
var _icons := {}
var _icon_accent := Color(0, 0, 0, 0)
var _caret_pts := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _pill_box := StyleBoxFlat.new()
static var _cursor_styles := {}
static var _cursor_accent := Color(0, 0, 0, 0)


func _init() -> void:
	custom_minimum_size = CANVAS_SIZE
	size = CANVAS_SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_build_button_layout()


func _build_button_layout() -> void:
	button_rects.clear()
	button_rects["prev_mark"] = Rect2(46.0, BUTTON_Y, 84.0, BUTTON_H)
	button_rects["next_mark"] = Rect2(140.0, BUTTON_Y, 84.0, BUTTON_H)
	var center_specs := [
		["back_10", 66.0],
		["play_pause", 96.0],
		["fwd_10", 66.0],
	]
	var center_w := 66.0 + 96.0 + 66.0 + BUTTON_GAP * 2.0
	var cx := (CANVAS_SIZE.x - center_w) * 0.5
	for s in center_specs:
		var w := float(s[1])
		button_rects[str(s[0])] = Rect2(cx, BUTTON_Y, w, BUTTON_H)
		cx += w + BUTTON_GAP
	button_rects["pin"] = Rect2(704.0, BUTTON_Y, 114.0, BUTTON_H)
	button_rects["loop"] = Rect2(828.0, BUTTON_Y, 108.0, BUTTON_H)
	button_rects["menu"] = Rect2(946.0, BUTTON_Y, 50.0, BUTTON_H)
	button_rects["close"] = Rect2(1006.0, BUTTON_Y, 48.0, BUTTON_H)


func button_at(px: Vector2) -> String:
	for id: String in button_rects.keys():
		var rect: Rect2 = button_rects[id]
		if rect.grow(5.0).has_point(px):
			return id
	return ""


static func place_gaze(panel: Node3D, camera: Camera3D, dist: float, tilt_deg: float, drop_deg := 13.0, pitch_limit := 42.0) -> void:
	var saved_scale := panel.scale
	var gaze := (-camera.global_basis.z).normalized()
	var follow_view := Settings.follow_posture and not Settings.lock_horizon
	var forward := gaze
	var up := camera.global_basis.y if follow_view else FloatPanel.frame.y
	if not follow_view:
		var level := FloatPanel.level_forward(camera)
		var gaze_pitch := rad_to_deg(asin(clampf(gaze.y, -1.0, 1.0)))
		var pitch := clampf(gaze_pitch - drop_deg, -pitch_limit, pitch_limit)
		var right := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z)
		if right.length_squared() < 0.001:
			right = Vector3.RIGHT
		forward = level.rotated(right.normalized(), deg_to_rad(pitch))
	else:
		forward = gaze.rotated(camera.global_basis.x.normalized(), deg_to_rad(-drop_deg))
	panel.global_position = camera.global_position + forward * dist
	panel.look_at(panel.global_position + forward, up)
	panel.rotate_object_local(Vector3.RIGHT, deg_to_rad(tilt_deg))
	panel.scale = saved_scale


static func ray_to_pixels(quad: MeshInstance3D, panel_size: Vector2, origin: Vector3, direction: Vector3) -> Dictionary:
	if quad == null:
		return {"ok": false}
	var local_origin := quad.to_local(origin)
	if local_origin.z <= 0.0:
		return {"ok": false}
	var ray_dir := direction.normalized()
	var local_direction := quad.to_local(origin + ray_dir) - local_origin
	if absf(local_direction.z) < 0.0001:
		return {"ok": false}
	var dist := -local_origin.z / local_direction.z
	if dist <= 0.0 or dist > 10.0:
		return {"ok": false}
	var local := local_origin + local_direction * dist
	var pixels := Vector2((local.x / panel_size.x + 0.5) * CANVAS_SIZE.x, (0.5 - local.y / panel_size.y) * CANVAS_SIZE.y)
	return {"ok": true, "point": quad.to_global(local), "pixels": pixels, "distance": dist}


static func build_fine_badge(tabular_font: FontVariation) -> Dictionary:
	var badge := PanelContainer.new()
	badge.position = Vector2(886, 325)
	badge.size = Vector2(166, 34)
	badge.add_theme_stylebox_override("panel", VpxTheme.pill_badge_style(false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge.add_child(row)
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size = Vector2(46, 8)
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter.max_value = 1.0
	meter.value = 1.0
	meter.add_theme_stylebox_override("background", VpxTheme.flat(VpxTheme.TRACK, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", VpxTheme.accent_flat(4, 0, 0))
	row.add_child(meter)
	var lbl := Label.new()
	lbl.add_theme_font_override("font", tabular_font)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", VpxTheme.MUTED)
	lbl.text = "1.00×"
	row.add_child(lbl)
	return {"badge": badge, "meter": meter, "label": lbl}


static func hint_state(feedback: String, fine: bool, cancel_zone: bool, is_pinned: bool, is_dragging: bool, hover_t: float, on_bm: bool) -> Dictionary:
	if not feedback.is_empty():
		return {"text": feedback, "color": VpxTheme.FAVORITE}
	if fine:
		return {"text": "Fine scrub · A/X pin · Release seek", "color": VpxTheme.ACCENT_HOVER}
	if cancel_zone and not is_pinned:
		return {"text": "Release to cancel", "color": VpxTheme.MUTED}
	if is_pinned:
		if is_dragging:
			return {"text": "Scrubbing · Vertical = fine · Release set", "color": VpxTheme.ACCENT_HOVER}
		if hover_t >= 0.0:
			return {"text": "Click jump · A/X unpin" if on_bm else "Click/drag seek · A/X set pin", "color": VpxTheme.MUTED}
		return {"text": "Seek, pin, or click outside to close", "color": VpxTheme.MUTED}
	if hover_t >= 0.0:
		return {"text": "Release jump · A/X unpin" if on_bm else "Release jump · A/X set pin", "color": VpxTheme.MUTED}
	return {"text": "Aim timeline to scrub · A/X sets pin", "color": VpxTheme.MUTED}


static func cursor_style(bookmark := false) -> StyleBoxFlat:
	var key := 1 if bookmark else 0
	if not _cursor_accent.is_equal_approx(VpxTheme.ACCENT):
		_cursor_styles.clear()
		_cursor_accent = VpxTheme.ACCENT
	var cached: StyleBoxFlat = _cursor_styles.get(key)
	var border_col := VpxTheme.FAVORITE if bookmark else VpxTheme.ACCENT_HOVER
	if cached != null and cached.bg_color == VpxTheme.TEXT and cached.border_color == border_col:
		return cached
	var style := StyleBoxFlat.new()
	style.bg_color = VpxTheme.TEXT
	style.border_color = border_col
	style.set_border_width_all(3)
	style.set_corner_radius_all(11)
	_cursor_styles[key] = style
	return style


func sync_hover(p_hover_time: float, p_cursor_x: float, p_snapped: bool, p_snapped_bm: bool, p_caret_vis: bool, p_caret_top_y: float) -> bool:
	var changed := (
		not is_equal_approx(hover_time, p_hover_time)
		or not is_equal_approx(cursor_x, p_cursor_x)
		or snapped != p_snapped
		or snapped_bookmark != p_snapped_bm
		or caret_visible != p_caret_vis
		or not is_equal_approx(caret_x, p_cursor_x)
		or not is_equal_approx(caret_top_y, p_caret_top_y)
	)
	if not changed:
		return false
	hover_time = p_hover_time
	cursor_x = p_cursor_x
	snapped = p_snapped
	snapped_bookmark = p_snapped_bm
	caret_visible = p_caret_vis
	caret_x = p_cursor_x
	caret_top_y = p_caret_top_y
	queue_redraw()
	return true


static func make_label(pos: Vector2, sz: Vector2, font_size: int, col: Color, font: FontVariation = null) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.size = sz
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _ensure_icons() -> void:
	if _icons.is_empty() or not _icon_accent.is_equal_approx(VpxTheme.ACCENT):
		_icon_accent = VpxTheme.ACCENT
		_icons = {
			"play": VpxTheme.icon("play", 22),
			"pause": VpxTheme.icon("pause", 22),
			"back": VpxTheme.icon("seek_back_10", 22),
			"forward": VpxTheme.icon("seek_forward_10", 22),
			"prev": VpxTheme.icon("prev", 18),
			"next": VpxTheme.icon("next", 18),
			"pin": VpxTheme.icon("pin", 18),
			"loop": VpxTheme.icon("loop", 18),
			"menu": VpxTheme.icon("library", 18),
			"close": VpxTheme.icon("close", 18),
		}


func _time_x(t: float) -> float:
	return bar_rect.position.x + clampf(t / maxf(duration, 0.001), 0.0, 1.0) * bar_rect.size.x


func _draw_pill(rect: Rect2, color: Color, radius: float, border_color := Color(0, 0, 0, 0), border_w := 0.0) -> void:
	_pill_box.bg_color = color
	var r := int(roundf(minf(radius, minf(rect.size.x, rect.size.y) * 0.5)))
	_pill_box.set_corner_radius_all(r)
	if border_w > 0.0 and border_color.a > 0.001:
		_pill_box.border_color = border_color
		_pill_box.set_border_width_all(int(roundf(border_w)))
	else:
		_pill_box.border_color = Color(0, 0, 0, 0)
		_pill_box.set_border_width_all(0)
	draw_style_box(_pill_box, rect)


func _draw() -> void:
	_ensure_icons()
	if caret_visible:
		var cx := clampf(caret_x, 28.0, CANVAS_SIZE.x - 28.0)
		_caret_pts[0] = Vector2(cx - 11.0, caret_top_y - 2.0)
		_caret_pts[1] = Vector2(cx + 11.0, caret_top_y - 2.0)
		_caret_pts[2] = Vector2(cx, caret_top_y + 10.0)
		var border_col := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.40), 0.35)
		draw_colored_polygon(_caret_pts, Color(VpxTheme.SURFACE_1, 0.94))
		draw_line(_caret_pts[0], _caret_pts[2], border_col, 1.2, true)
		draw_line(_caret_pts[1], _caret_pts[2], border_col, 1.2, true)

	var track_h := lerpf(TRACK_HEIGHT_IDLE, TRACK_HEIGHT_ACTIVE, hover_weight)
	var track_rect := Rect2(bar_rect.position.x, bar_center_y - track_h * 0.5, bar_rect.size.x, track_h)
	var radius := track_h * 0.5
	_draw_pill(track_rect, Color(VpxTheme.TRACK, 0.95), radius, Color(1.0, 1.0, 1.0, 0.06), 1.0)

	if duration > 0.0:
		if not filter_segments.is_empty():
			for seg: Dictionary in filter_segments:
				var sx0 := _time_x(float(seg["start"]))
				var sx1 := _time_x(float(seg["end"]))
				var sw := maxf(sx1 - sx0, 4.0)
				_draw_pill(Rect2(minf(sx0, track_rect.end.x - sw), track_rect.position.y, sw, track_h), Color(VpxTheme.FAVORITE, 0.28), radius)
		if loop_range.x >= 0.0:
			var le := loop_range.y if loop_range.y >= 0.0 else loop_range.x
			var lx0 := _time_x(loop_range.x)
			var lx1 := _time_x(le)
			var lw := maxf(lx1 - lx0, 4.0)
			_draw_pill(Rect2(minf(lx0, track_rect.end.x - lw), track_rect.position.y, lw, track_h), Color(VpxTheme.ACCENT, 0.32), radius)

		var play_x := _time_x(current_time)
		var played_w := play_x - track_rect.position.x
		if played_w > 1.0:
			var base_col := Color(VpxTheme.ACCENT, 0.52 if hover_time >= 0.0 else 0.92)
			_draw_pill(Rect2(track_rect.position.x, track_rect.position.y, maxf(played_w, track_h), track_h), base_col, radius)

		if hover_time >= 0.0 and cursor_x >= 0.0:
			var target_x := clampf(cursor_x, track_rect.position.x, track_rect.end.x)
			var x0 := minf(play_x, target_x)
			var x1 := maxf(play_x, target_x)
			if x1 - x0 > 1.5:
				var forward := target_x >= play_x
				var delta_col := VpxTheme.ACCENT_HOVER if forward else VpxTheme.ACCENT.lerp(VpxTheme.TEXT, 0.25)
				var dw := maxf(x1 - x0, 4.0)
				_draw_pill(Rect2(minf(x0, track_rect.end.x - dw), track_rect.position.y, dw, track_h), Color(delta_col, 0.92), radius)
			draw_circle(Vector2(play_x, bar_center_y), 4.5, Color(VpxTheme.TEXT, 0.85))
			if fine_weight > 0.02:
				_draw_fine_ruler(target_x)
			var halo_r := lerpf(15.0, 21.0, maxf(fine_weight, 1.0 if snapped else 0.0))
			var halo_col := VpxTheme.FAVORITE if snapped_bookmark else VpxTheme.ACCENT_HOVER
			draw_circle(Vector2(target_x, bar_center_y), halo_r, Color(halo_col, 0.22 * hover_weight))
		else:
			draw_circle(Vector2(play_x, bar_center_y), 7.5, VpxTheme.TEXT)
			draw_circle(Vector2(play_x, bar_center_y), 4.0, VpxTheme.ACCENT)

	_draw_transport_buttons()
	if pinned and hover_time < 0.0 and pointer_px.x >= 0.0 and pointer_px.y >= 312.0 and pointer_px.y <= 476.0:
		draw_circle(pointer_px, 6.0, Color(VpxTheme.ACCENT_HOVER, 0.30))
		draw_circle(pointer_px, 3.0, Color(VpxTheme.TEXT, 0.92))


func _draw_fine_ruler(center_x: float) -> void:
	var half_span := 116.0
	var base_y := bar_center_y + 13.0
	var tick_step := 10.0
	var x := center_x - half_span
	var idx := 0
	while x <= center_x + half_span + 0.5:
		if x >= bar_rect.position.x and x <= bar_rect.end.x:
			var edge_fade := 1.0 - clampf(absf(x - center_x) / half_span, 0.0, 1.0)
			var major := idx % 5 == 0
			var h := 8.0 if major else 4.5
			var col := Color(VpxTheme.ACCENT_HOVER if major else VpxTheme.MUTED, edge_fade * fine_weight * 0.88)
			draw_line(Vector2(x, base_y), Vector2(x, base_y + h), col, 1.6 if major else 1.1, true)
		x += tick_step
		idx += 1


func _draw_transport_buttons() -> void:
	var font := get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var loop_active := loop_range.x >= 0.0
	var loop_complete := loop_range.x >= 0.0 and loop_range.y >= 0.0
	for id: String in button_rects.keys():
		var rect: Rect2 = button_rects[id]
		var disabled := (id == "prev_mark" or id == "next_mark") and not has_marks
		var is_hovered := pinned and hovered_button == id and not disabled
		var is_pressed := pinned and pressed_button == id and not disabled
		var is_primary := id == "play_pause"
		var bg := Color(VpxTheme.SURFACE_2, 0.90 if pinned else 0.72)
		var border := VpxTheme.RIM_BORDER
		var fg := VpxTheme.MUTED if disabled else VpxTheme.TEXT
		if is_primary:
			bg = VpxTheme.ACCENT_HOVER if is_hovered else VpxTheme.ACCENT
			if is_pressed:
				bg = VpxTheme.ACCENT.darkened(0.15)
			border = Color(1.0, 1.0, 1.0, 0.16)
			fg = VpxTheme.ON_ACCENT
		elif id == "pin":
			bg = Color(VpxTheme.FAVORITE, 0.28 if is_bookmarked else (0.18 if is_hovered else 0.12))
			border = Color(VpxTheme.FAVORITE, 0.72 if (is_bookmarked or is_hovered) else 0.40)
			fg = VpxTheme.FAVORITE
		elif id == "loop" and loop_active:
			bg = Color(VpxTheme.ACCENT, 0.24 if is_hovered else 0.16)
			border = Color(VpxTheme.ACCENT_HOVER, 0.65)
			fg = VpxTheme.ACCENT_HOVER
		elif is_pressed:
			bg = Color(VpxTheme.ACCENT_SOFT, 0.95)
			border = Color(VpxTheme.ACCENT, 0.65)
		elif is_hovered:
			bg = Color(VpxTheme.HOVER, 0.96)
			border = Color(VpxTheme.ACCENT_HOVER, 0.55)
		_draw_pill(rect, bg, rect.size.y * 0.5, border, 1.0)
		var tex: Texture2D = null
		var label := ""
		match id:
			"play_pause":
				tex = _icons.get("play" if paused else "pause")
			"back_10":
				tex = _icons.get("back")
			"fwd_10":
				tex = _icons.get("forward")
			"prev_mark":
				tex = _icons.get("prev")
				label = "Pin"
			"next_mark":
				tex = _icons.get("next")
				label = "Pin"
			"pin":
				tex = _icons.get("pin")
				label = "Unpin" if is_bookmarked else "Set Pin"
			"loop":
				tex = _icons.get("loop")
				label = "Clear" if loop_complete else ("Set B" if loop_active else "A–B")
			"menu":
				tex = _icons.get("menu")
			"close":
				tex = _icons.get("close")
		var alpha := 0.35 if disabled else (1.0 if pinned else 0.78)
		var tint := Color(fg.r, fg.g, fg.b, alpha)
		var dim := 22.0 if is_primary else 18.0
		var sz := Vector2(dim, dim)
		if label.is_empty():
			if tex != null:
				draw_texture_rect(tex, Rect2(rect.get_center() - sz * 0.5, sz), false, tint)
		else:
			var fsz := 16
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			var gap := 6.0
			var total := sz.x + gap + tw
			var lx := rect.get_center().x - total * 0.5
			var cy := rect.get_center().y
			if id == "next_mark":
				draw_string(font, Vector2(lx, cy + 5.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tint)
				if tex != null:
					draw_texture_rect(tex, Rect2(Vector2(lx + tw + gap, cy - sz.y * 0.5), sz), false, tint)
			else:
				if tex != null:
					draw_texture_rect(tex, Rect2(Vector2(lx, cy - sz.y * 0.5), sz), false, tint)
				draw_string(font, Vector2(lx + sz.x + gap, cy + 5.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tint)
