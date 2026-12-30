extends FloatPanel

signal haptic_requested(strength: float)
signal transport_action(action: String)
signal live_seek_requested(time: float)

const SeekPreviews := preload("res://scripts/seek_previews.gd")
const SeekMarks := preload("res://scripts/seek_marks.gd")
const VRSeekCanvas := preload("res://scripts/vr_seek_canvas.gd")
const VRSeekPreviewCard := preload("res://scripts/vr_seek_preview_card.gd")
const BAR_RECT := Rect2(48, 386, 1004, 14)
const BAR_CENTER_Y := 393.0
const CARD_RECT := Rect2(0, 312, 1100, 164)
const HIT_RECT := Rect2(20, 312, 1060, 106)
const FINE_SCRUB_MAX_DY := 260.0
const FINE_SCRUB_BAND_DY := 50.0
const FINE_SCRUB_MIN_SCALE := 0.12
const SCRUB_DEADZONE_DEGREES := 0.30
const SEEK_DWELL_MSEC := 55
const HOVER_EXIT_MSEC := 120
const PREVIEW_MOVE_PIXELS := 2.0
const PREVIEW_REQUEST_MSEC := 30
const LIVE_DRAG_SEEK_MSEC := 120
const CURSOR_DEADZONE_PIXELS := 1.4
const CURSOR_FOLLOW_RATE := 26.0
const PINNED_IDLE_SECONDS := 7.0

var player: VPXPlayer
var previews: SeekPreviews
var scenes_source: Node
var canvas: VRSeekCanvas
var marks: SeekMarks
var cursor: Panel
var current_label: Label
var hint_label: Label
var fine_badge: PanelContainer
var fine_label: Label
var fine_meter: ProgressBar
var preview_card := VRSeekPreviewCard.new()
var preview_panel: Panel
var preview_image: TextureRect
var preview_label: Label
var tabular_font: FontVariation
var hover_time := -1.0
var hover_started := 0
var last_hover_hit := 0
var cursor_target_x := -1.0
var preview_request_x := -1.0
var preview_request_time := -1.0
var preview_requested_at := 0
var preview_label_time := -1.0
var last_live_seek_msec := 0
var active := false
var pinned := false
var dragging := false
var progress_tick := 0.0
var idle_timer := 0.0
var feedback_text := ""
var feedback_timer := 0.0
var scrub_engaged := false
var scrub_moved := false
var scrub_anchor_dir := Vector3.FORWARD
var scrub_fraction := 0.0
var last_raw_fraction := 0.0
var fine_scrub_active := false
var fine_scrub_scale := 1.0
var snapped_time := -1.0
var snapped_is_bookmark := false
var hovered_button := ""
var pressed_button := ""
var _progress_sig: Array = []
var _shown_fine_active := false
var _shown_fine_scale := -1.0
var _last_snapped_time := -1.0
var _last_haptic_bucket := -1
var _last_live_seek_time := -1.0
var _in_cancel_zone := false


func _init() -> void:
	panel_size = Vector2(1.1, 0.48)
	distance = 1.18
	drop = 0.24
	tilt = -12.0
	accepts_input = false


func _ready() -> void:
	super()
	material.render_priority = 16
	quad.sorting_offset = 100.0
	previews.ready_for.connect(_on_preview_ready)
	previews.cleared.connect(func() -> void:
		preview_card.clear_images()
		if viewport != null and visible:
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE)
	previews.state_changed.connect(func() -> void:
		if active and hover_time >= 0.0:
			_show_preview_frame())
	Settings.changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)


func _surface_box(radius: int) -> StyleBoxFlat:
	var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.30), 0.28)
	return VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.94), border, 1, radius, 0, 0)


func _build() -> Control:
	var root := Control.new()
	root.custom_minimum_size = VRSeekCanvas.CANVAS_SIZE
	tabular_font = FontVariation.new()
	tabular_font.base_font = ThemeDB.fallback_font
	tabular_font.opentype_features = {"tnum": 1}

	var card := Panel.new()
	card.position = CARD_RECT.position
	card.size = CARD_RECT.size
	card.add_theme_stylebox_override("panel", _surface_box(22))
	root.add_child(card)

	canvas = VRSeekCanvas.new()
	canvas.bar_rect = BAR_RECT
	canvas.bar_center_y = BAR_CENTER_Y
	root.add_child(canvas)

	current_label = VRSeekCanvas.make_label(Vector2(46, 326), Vector2(410, 32), 23, VpxTheme.TEXT, tabular_font)
	root.add_child(current_label)
	hint_label = VRSeekCanvas.make_label(Vector2(462, 328), Vector2(412, 28), 19, VpxTheme.MUTED)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.text = "Aim timeline to scrub · A/X sets pin"
	root.add_child(hint_label)

	var fb := VRSeekCanvas.build_fine_badge(tabular_font)
	fine_badge = fb["badge"]
	fine_meter = fb["meter"]
	fine_label = fb["label"]
	root.add_child(fine_badge)

	marks = SeekMarks.new()
	marks.interactive = false
	marks.position = Vector2(BAR_RECT.position.x, BAR_RECT.position.y - 12.0)
	marks.size = Vector2(BAR_RECT.size.x, 38.0)
	marks.set_hover(-1.0, false)
	root.add_child(marks)

	cursor = Panel.new()
	cursor.size = Vector2(22.0, 22.0)
	cursor.position = Vector2(BAR_RECT.position.x - 11.0, BAR_CENTER_Y - 11.0)
	cursor.add_theme_stylebox_override("panel", VRSeekCanvas.cursor_style(false))
	cursor.visible = false
	root.add_child(cursor)

	preview_card.build(root, tabular_font, _surface_box(16))
	preview_panel = preview_card.preview_panel
	preview_image = preview_card.preview_image
	preview_label = preview_card.preview_label
	return root


func _reset_scrub_state() -> void:
	scrub_engaged = false
	scrub_moved = false
	fine_scrub_active = false
	fine_scrub_scale = 1.0
	snapped_time = -1.0
	snapped_is_bookmark = false
	_last_live_seek_time = -1.0
	_sync_fine_gauge()


func place(camera: Camera3D) -> void:
	VRSeekCanvas.place_gaze(self, camera, distance, tilt)


func show_bar(camera: Camera3D, start_pinned := false) -> void:
	if active:
		if start_pinned and not pinned:
			set_pinned(true)
		return
	active = true
	pinned = start_pinned
	dragging = false
	idle_timer = 0.0
	feedback_text = ""
	feedback_timer = 0.0
	_in_cancel_zone = false
	_reset_scrub_state()
	_progress_sig.clear()
	canvas.pinned = pinned
	canvas.pointer_px = Vector2(-1.0, -1.0)
	previews.warm(player)
	place(camera)
	present(camera)
	_refresh_progress()
	_update_hint_text()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func show_feedback(text: String) -> void:
	feedback_text = text
	feedback_timer = 1.8
	idle_timer = 0.0
	_update_hint_text()


func set_pinned(value: bool) -> void:
	if pinned == value:
		return
	pinned = value
	dragging = false
	idle_timer = 0.0
	canvas.pinned = pinned
	_update_hint_text()
	canvas.queue_redraw()
	mark_dirty()


func close_bar() -> void:
	if not active:
		return
	active = false
	pinned = false
	dragging = false
	hovered_button = ""
	pressed_button = ""
	feedback_text = ""
	feedback_timer = 0.0
	canvas.hovered_button = ""
	canvas.pressed_button = ""
	canvas.pointer_px = Vector2(-1.0, -1.0)
	_in_cancel_zone = false
	clear_hover()
	_reset_scrub_state()
	previews.stop(self)
	dismiss()


func _process(delta: float) -> void:
	super(delta)
	if not active:
		return
	var dirty := _update_cursor(delta)
	dirty = preview_card.step(delta) or dirty
	dirty = _step_weight(&"hover_weight", 1.0 if hover_time >= 0.0 else 0.0, 18.0, delta) or dirty
	dirty = _step_weight(&"fine_weight", 1.0 if fine_scrub_active else 0.0, 16.0, delta) or dirty
	if feedback_timer > 0.0:
		feedback_timer -= delta
		if feedback_timer <= 0.0:
			feedback_text = ""
			_update_hint_text()
			dirty = true
	if pinned:
		if hover_time >= 0.0 or not hovered_button.is_empty() or dragging or canvas.pointer_px.x >= 0.0:
			idle_timer = 0.0
		else:
			idle_timer += delta
			if idle_timer >= PINNED_IDLE_SECONDS:
				close_bar()
				return
	progress_tick += delta
	if progress_tick >= 0.1:
		progress_tick = 0.0
		_refresh_progress()
	if dirty:
		canvas.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _step_weight(prop: StringName, target: float, rate: float, delta: float) -> bool:
	var cur := float(canvas.get(prop))
	if is_equal_approx(cur, target):
		return false
	var nxt := lerpf(cur, target, 1.0 - exp(-delta * rate))
	if absf(nxt - target) < 0.01:
		nxt = target
	canvas.set(prop, nxt)
	return true


func _refresh_progress() -> void:
	previews.prepare(player)
	if hover_time >= 0.0:
		_show_preview_frame()
	var length := player.get_stream_length()
	var pos := player.stream_position
	var timed := not player.is_live()
	var bmarks: Array = player.bookmarks()
	var filter_segs: Array = player.marker_segments(player.marker_filter) if timed and not player.marker_filter.is_empty() else []
	var mark_name := player.active_mark_name(pos) if timed else ""
	var scenes_arr: Array = scenes_source.times if scenes_source != null and scenes_source.get("path") == player.current_path else []
	var bm_near := bmarks.any(func(bm: float) -> bool: return absf(bm - pos) < 1.5)
	var sig := [
		int(pos * 10.0), int(length), timed, player.paused, mark_name, player.current_path,
		player.chapters.size(), bmarks.size(), Library.bookmark_rev, player.loop_a, player.loop_b,
		player.session_start if timed else -1.0,
		player.jump_marks.size() if timed else 0,
		player.jump_marks.back() if timed and not player.jump_marks.is_empty() else -1.0,
		player.marker_filter, filter_segs.size(), scenes_arr.size(), bm_near,
	]
	if sig == _progress_sig:
		return
	_progress_sig = sig
	canvas.duration = maxf(length, 1.0)
	canvas.current_time = pos
	canvas.paused = player.paused
	canvas.has_marks = not player.chapters.is_empty() or not bmarks.is_empty()
	canvas.is_bookmarked = bm_near
	canvas.loop_range = Vector2(player.loop_a, player.loop_b)
	canvas.filter_segments = filter_segs
	canvas.queue_redraw()
	marks.show_marks(length, 0.0, player.chapters, bmarks, Vector2(player.loop_a, player.loop_b), player.session_start if timed else -1.0, player.jump_marks if timed else [], scenes_arr, filter_segs)
	var time_text := "%s / %s" % [format_time(pos), format_time(length)]
	current_label.text = "%s  ·  %s" % [time_text, mark_name.left(24)] if not mark_name.is_empty() else time_text
	if hover_time >= 0.0:
		preview_card.sync_delta(preview_label_time, pos)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func hit_from_ray(origin: Vector3, direction: Vector3) -> Dictionary:
	if not active:
		return {"ok": false}
	var raw := VRSeekCanvas.ray_to_pixels(quad, panel_size, origin, direction)
	if not raw.get("ok", false):
		return {"ok": false}
	var pixels: Vector2 = raw["pixels"]
	var point: Vector3 = raw["point"]
	var btn := canvas.button_at(pixels) if (pinned and not dragging) else ""
	if not btn.is_empty():
		return {"ok": true, "point": point, "button": btn, "pixels": pixels, "fraction": -1.0, "dy": 0.0}
	var dy := absf(pixels.y - BAR_CENTER_Y)
	if not HIT_RECT.has_point(pixels):
		var allow_expanded := (scrub_engaged and not pinned) or dragging
		if not allow_expanded or pixels.x < HIT_RECT.position.x - 84.0 or pixels.x > HIT_RECT.end.x + 84.0 or dy > FINE_SCRUB_MAX_DY:
			if pinned and CARD_RECT.has_point(pixels):
				return {"ok": true, "point": point, "panel_only": true, "pixels": pixels, "fraction": -1.0, "dy": dy}
			return {"ok": false}
	return {"ok": true, "point": point, "pixels": pixels, "fraction": clampf((pixels.x - BAR_RECT.position.x) / BAR_RECT.size.x, 0.0, 1.0), "dy": dy}


func _fine_scrub_scale(dy: float) -> float:
	if dy <= FINE_SCRUB_BAND_DY:
		return 1.0
	var t := clampf((dy - FINE_SCRUB_BAND_DY) / maxf(FINE_SCRUB_MAX_DY - FINE_SCRUB_BAND_DY, 1.0), 0.0, 1.0)
	return lerpf(1.0, FINE_SCRUB_MIN_SCALE, t)


func seek_time() -> float:
	return hover_time


func nudge_hover(delta_seconds: float) -> bool:
	if not active or hover_time < 0.0:
		return false
	var length := player.get_stream_length()
	if length <= 0.0:
		return false
	var next_time := clampf(hover_time + delta_seconds * (0.25 if fine_scrub_active else 1.0), 0.0, length)
	scrub_moved = true
	scrub_fraction = next_time / length
	snapped_time = -1.0
	snapped_is_bookmark = false
	marks.set_hover(-1.0, false)
	var raw_x := BAR_RECT.position.x + scrub_fraction * BAR_RECT.size.x - cursor.size.x * 0.5
	cursor_target_x = raw_x
	hover_time = next_time
	preview_label_time = next_time
	preview_request_time = next_time
	preview_request_x = raw_x
	preview_requested_at = Time.get_ticks_msec()
	preview_card.sync_label(player, preview_label_time)
	preview_card.sync_delta(preview_label_time, player.stream_position)
	_show_preview_frame()
	canvas.hover_time = hover_time
	canvas.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func press_pinned(origin: Vector3, direction: Vector3) -> String:
	if not active or not pinned:
		return "none"
	var hit := hit_from_ray(origin, direction)
	if not hit.get("ok", false):
		return "outside"
	var btn := str(hit.get("button", ""))
	if not btn.is_empty():
		pressed_button = btn
		canvas.pressed_button = btn
		canvas.queue_redraw()
		mark_dirty()
		haptic_requested.emit(0.16)
		return "button"
	if bool(hit.get("panel_only", false)):
		return "panel"
	dragging = true
	scrub_engaged = true
	scrub_moved = false
	scrub_anchor_dir = direction.normalized()
	scrub_fraction = float(hit.get("fraction", 0.0))
	last_raw_fraction = scrub_fraction
	fine_scrub_active = false
	fine_scrub_scale = 1.0
	last_live_seek_msec = 0
	_last_live_seek_time = -1.0
	update_hover(origin, direction)
	haptic_requested.emit(0.14)
	return "timeline"


func release_pinned(origin: Vector3, direction: Vector3) -> Dictionary:
	if not active or not pinned:
		return {"action": "none"}
	if not pressed_button.is_empty():
		var btn := pressed_button
		pressed_button = ""
		canvas.pressed_button = ""
		var hit := hit_from_ray(origin, direction)
		canvas.queue_redraw()
		mark_dirty()
		if str(hit.get("button", "")) == btn:
			transport_action.emit(btn)
			return {"action": "button", "id": btn}
		return {"action": "none"}
	if dragging:
		dragging = false
		_reset_scrub_state()
		if hover_time >= 0.0:
			haptic_requested.emit(0.22)
			return {"action": "seek", "time": hover_time}
	return {"action": "none"}


func update_hover(origin: Vector3, direction: Vector3) -> void:
	var hit := hit_from_ray(origin, direction)
	if not hit.get("ok", false):
		_set_pointer_px(Vector2(-1.0, -1.0))
		_set_hovered_button("")
		if not pinned and hover_time >= 0.0:
			_in_cancel_zone = true
			_update_hint_text()
		if hover_time >= 0.0 and Time.get_ticks_msec() - last_hover_hit >= HOVER_EXIT_MSEC:
			clear_hover()
		return
	_set_pointer_px(hit.get("pixels", Vector2(-1.0, -1.0)))
	var btn := str(hit.get("button", ""))
	if not btn.is_empty():
		_set_hovered_button(btn)
		if hover_time >= 0.0 and not dragging:
			clear_hover()
		return
	_set_hovered_button("")
	if bool(hit.get("panel_only", false)):
		if hover_time >= 0.0 and not dragging and Time.get_ticks_msec() - last_hover_hit >= HOVER_EXIT_MSEC:
			clear_hover()
		return
	_in_cancel_zone = false
	var now := Time.get_ticks_msec()
	last_hover_hit = now
	_update_scrub_state(float(hit.fraction), float(hit.get("dy", 0.0)), direction.normalized())
	var length := player.get_stream_length()
	var snap := marks.snap_at(Vector2(scrub_fraction * BAR_RECT.size.x, marks.size.y * 0.5))
	var snapped: float = float(snap.time)
	var is_bm := bool(snap.bookmark)
	snapped_time = snapped
	snapped_is_bookmark = is_bm
	if marks.set_hover(snapped, is_bm):
		if snapped >= 0.0 and not is_equal_approx(snapped, _last_snapped_time):
			haptic_requested.emit(0.14)
		_last_snapped_time = snapped
		cursor.add_theme_stylebox_override("panel", VRSeekCanvas.cursor_style(is_bm))
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bar_x := BAR_RECT.position.x + (clampf(snapped / length, 0.0, 1.0) if snapped >= 0.0 and length > 0.0 else scrub_fraction) * BAR_RECT.size.x
	var raw_x := bar_x - cursor.size.x * 0.5
	if hover_time < 0.0:
		hover_started = now
		cursor.position.x = raw_x
		cursor_target_x = raw_x
		cursor.visible = true
		preview_panel.visible = true
		preview_card.position_group(bar_x)
		canvas.caret_top_y = preview_card.caret_top_y
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_update_hint_text()
	if absf(raw_x - cursor_target_x) >= CURSOR_DEADZONE_PIXELS:
		cursor_target_x = raw_x
	var shown_fraction := clampf((cursor_target_x + cursor.size.x * 0.5 - BAR_RECT.position.x) / BAR_RECT.size.x, 0.0, 1.0)
	preview_label_time = snapped if snapped >= 0.0 else shown_fraction * length
	hover_time = preview_label_time
	if dragging and now - last_live_seek_msec >= LIVE_DRAG_SEEK_MSEC and not is_equal_approx(hover_time, _last_live_seek_time):
		last_live_seek_msec = now
		_last_live_seek_time = hover_time
		live_seek_requested.emit(hover_time)
	var bucket := int(shown_fraction * 40.0)
	if _last_haptic_bucket >= 0 and bucket != _last_haptic_bucket and fine_scrub_active:
		haptic_requested.emit(0.03)
	_last_haptic_bucket = bucket
	if canvas.sync_hover(hover_time, cursor.position.x + cursor.size.x * 0.5, snapped >= 0.0, is_bm, preview_panel.visible, preview_card.caret_top_y):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if preview_card.sync_label(player, preview_label_time):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if preview_card.sync_delta(preview_label_time, player.stream_position):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if preview_request_x < 0.0 or ((absf(raw_x - preview_request_x) >= PREVIEW_MOVE_PIXELS or (snapped >= 0.0 and not is_equal_approx(preview_request_time, snapped))) and now - preview_requested_at >= PREVIEW_REQUEST_MSEC):
		preview_request_x = raw_x
		preview_request_time = hover_time
		preview_requested_at = now
		_show_preview_frame()


func _set_pointer_px(px: Vector2) -> void:
	if canvas.pointer_px.is_equal_approx(px):
		return
	canvas.pointer_px = px
	if pinned and hover_time < 0.0:
		canvas.queue_redraw()
		mark_dirty()


func _update_scrub_state(raw_fraction: float, dy: float, ray_dir: Vector3) -> void:
	var allow_fine := (not pinned) or dragging
	if not scrub_engaged or not allow_fine:
		scrub_engaged = allow_fine
		scrub_moved = false
		scrub_anchor_dir = ray_dir
		scrub_fraction = raw_fraction
		last_raw_fraction = raw_fraction
		fine_scrub_active = false
		fine_scrub_scale = 1.0
	else:
		if not scrub_moved and rad_to_deg(scrub_anchor_dir.angle_to(ray_dir)) > SCRUB_DEADZONE_DEGREES:
			scrub_moved = true
			last_raw_fraction = raw_fraction
		if scrub_moved:
			var scale := _fine_scrub_scale(dy)
			var was_fine := fine_scrub_active
			fine_scrub_scale = scale
			fine_scrub_active = scale < 0.96 if fine_scrub_active else scale < 0.90
			if fine_scrub_active != was_fine:
				haptic_requested.emit(0.08)
			if fine_scrub_active:
				scrub_fraction = clampf(scrub_fraction + (raw_fraction - last_raw_fraction) * scale, 0.0, 1.0)
				last_raw_fraction = raw_fraction
			elif absf(raw_fraction - last_raw_fraction) >= 0.008 or absf(scrub_fraction - raw_fraction) < 0.008:
				scrub_fraction = raw_fraction
				last_raw_fraction = raw_fraction
	_sync_fine_gauge()


func _set_hovered_button(btn: String) -> void:
	if hovered_button == btn:
		return
	hovered_button = btn
	canvas.hovered_button = btn
	if not btn.is_empty():
		haptic_requested.emit(0.07)
	canvas.queue_redraw()
	mark_dirty()


func _update_hint_text() -> void:
	var state := VRSeekCanvas.hint_state(feedback_text, fine_scrub_active, _in_cancel_zone, pinned, dragging, hover_time, snapped_is_bookmark)
	var wanted := str(state["text"])
	if hint_label.text != wanted:
		hint_label.text = wanted
		hint_label.add_theme_color_override("font_color", state["color"])
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_cursor(delta: float) -> bool:
	if hover_time < 0.0 or cursor_target_x < 0.0:
		return false
	var x := lerpf(cursor.position.x, cursor_target_x, 1.0 - exp(-delta * CURSOR_FOLLOW_RATE))
	if absf(x - cursor_target_x) < 0.2:
		x = cursor_target_x
	if is_equal_approx(x, cursor.position.x):
		return false
	cursor.position.x = x
	var center_x := x + cursor.size.x * 0.5
	canvas.cursor_x = center_x
	canvas.caret_x = center_x
	preview_card.position_group(center_x)
	canvas.caret_top_y = preview_card.caret_top_y
	return true


func clear_hover() -> void:
	if hover_time < 0.0:
		return
	hover_time = -1.0
	hover_started = 0
	last_hover_hit = 0
	cursor_target_x = -1.0
	preview_request_x = -1.0
	preview_request_time = -1.0
	preview_requested_at = 0
	preview_label_time = -1.0
	_last_snapped_time = -1.0
	_last_haptic_bucket = -1
	_in_cancel_zone = false
	_reset_scrub_state()
	_update_hint_text()
	marks.set_hover(-1.0, false)
	cursor.visible = false
	cursor.add_theme_stylebox_override("panel", VRSeekCanvas.cursor_style(false))
	preview_card.hide_all()
	canvas.hover_time = -1.0
	canvas.cursor_x = -1.0
	canvas.caret_visible = false
	canvas.snapped = false
	canvas.snapped_bookmark = false
	canvas.queue_redraw()
	previews.stop(self)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync_fine_gauge() -> void:
	if fine_badge == null:
		return
	if fine_scrub_active == _shown_fine_active and is_equal_approx(fine_scrub_scale, _shown_fine_scale):
		return
	_shown_fine_active = fine_scrub_active
	_shown_fine_scale = fine_scrub_scale
	canvas.fine_scale = fine_scrub_scale
	fine_badge.add_theme_stylebox_override("panel", VpxTheme.pill_badge_style(fine_scrub_active))
	fine_label.text = "%.2f×" % fine_scrub_scale
	fine_label.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER if fine_scrub_active else VpxTheme.MUTED)
	fine_meter.value = clampf((fine_scrub_scale - FINE_SCRUB_MIN_SCALE) / maxf(1.0 - FINE_SCRUB_MIN_SCALE, 0.01), 0.05, 1.0)
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func ready_to_seek() -> bool:
	return hover_time >= 0.0 and (scrub_moved or Time.get_ticks_msec() - hover_started >= SEEK_DWELL_MSEC)


func _show_preview_frame() -> void:
	if preview_request_time < 0.0:
		return
	var query_time := hover_time if hover_time >= 0.0 else preview_request_time
	var center_x := cursor.position.x + cursor.size.x * 0.5
	var changed := preview_card.refresh(previews, player, query_time, preview_label_time, center_x, self)
	canvas.caret_top_y = preview_card.caret_top_y
	if changed:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_preview_ready(path: String) -> void:
	if active and hover_time >= 0.0 and path == player.current_path:
		if previews.request_owner == self or previews.request_owner == null:
			_show_preview_frame()


func _on_settings_changed() -> void:
	_progress_sig.clear()
	cursor.add_theme_stylebox_override("panel", VRSeekCanvas.cursor_style(canvas.snapped_bookmark if canvas != null else false))
	if not active:
		return
	var previous_path := previews.path
	var previous_format := previews.format_id
	previews.prepare(player)
	if previous_path != previews.path or previous_format != previews.format_id:
		preview_card.clear_images()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_show_preview_frame()


static func format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
