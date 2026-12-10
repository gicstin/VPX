extends FloatPanel

const SeekPreviews := preload("res://scripts/seek_previews.gd")
const SeekMarks := preload("res://scripts/seek_marks.gd")
const RoundedArtworkShader := preload("res://shaders/rounded_artwork.gdshader")
const BAR_RECT := Rect2(48, 332, 1004, 10)
const BAR_CENTER_Y := 337.0
const HIT_RECT := Rect2(36, 293, 1028, 88)
const FINE_SCRUB_MAX_DY := 180.0
const FINE_SCRUB_BAND_DY := 38.0
const FINE_SCRUB_MIN_SCALE := 0.15
const SCRUB_DEADZONE_DEGREES := 0.35
const PREVIEW_WIDTH := 382.0
const SEEK_DWELL_MSEC := 120
const HOVER_EXIT_MSEC := 120
const PREVIEW_MOVE_PIXELS := 3.0
const PREVIEW_REQUEST_MSEC := 120
const CURSOR_DEADZONE_PIXELS := 1.5
const CURSOR_FOLLOW_RATE := 20.0
const PREVIEW_FADE_SECONDS := 0.14
const SURFACE_ALPHA := 0.92

var player: VPXPlayer
var previews: SeekPreviews
var progress: ProgressBar
var marks: SeekMarks
var cursor: Panel
var current_label: Label
var hint_label: Label
var fine_badge: PanelContainer
var fine_label: Label
var fine_meter: ProgressBar
var preview_panel: Panel
var preview_image: TextureRect
var preview_next_image: TextureRect
var preview_label: Label
var tabular_font: FontVariation
var hover_time := -1.0
var hover_started := 0
var last_hover_hit := 0
var cursor_target_x := -1.0
var preview_request_x := -1.0
var preview_request_time := -1.0
var preview_requested_at := 0
var preview_fade := -1.0
var active := false
var progress_tick := 0.0
var scrub_engaged := false
var scrub_moved := false
var scrub_anchor_dir := Vector3.FORWARD
var scrub_fraction := 0.0
var last_raw_fraction := 0.0
var fine_scrub_active := false
var fine_scrub_scale := 1.0


func _init() -> void:
	panel_size = Vector2(1.1, 0.42)
	distance = 1.3
	drop = 0.54
	tilt = -18.0


func _ready() -> void:
	super()
	previews.ready_for.connect(_on_preview_ready)
	previews.state_changed.connect(func() -> void:
		if active and hover_time >= 0.0:
			_show_preview_frame())
	Settings.changed.connect(_on_settings_changed)


func _surface_box(radius: int) -> StyleBoxFlat:
	var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.28), 0.25)
	return VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.88), border, 1, radius, 0, 0)


func _build() -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(1100, 420)
	tabular_font = FontVariation.new()
	tabular_font.base_font = ThemeDB.fallback_font
	tabular_font.opentype_features = {"tnum": 1}
	var card := Panel.new()
	card.position = Vector2(0, 266)
	card.size = Vector2(1100, 134)
	card.add_theme_stylebox_override("panel", _surface_box(22))
	root.add_child(card)
	current_label = Label.new()
	current_label.position = Vector2(48, 281)
	current_label.size = Vector2(360, 32)
	current_label.add_theme_font_override("font", tabular_font)
	current_label.add_theme_font_size_override("font_size", 23)
	root.add_child(current_label)
	hint_label = Label.new()
	hint_label.position = Vector2(420, 281)
	hint_label.size = Vector2(452, 32)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.add_theme_font_size_override("font_size", 21)
	hint_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	hint_label.text = "Aim to scrub · move vertically for fine scrub"
	root.add_child(hint_label)
	fine_badge = PanelContainer.new()
	fine_badge.position = Vector2(886, 279)
	fine_badge.size = Vector2(166, 36)
	fine_badge.add_theme_stylebox_override("panel", VpxTheme.pill_badge_style(false))
	var fine_row := HBoxContainer.new()
	fine_row.add_theme_constant_override("separation", 8)
	fine_row.alignment = BoxContainer.ALIGNMENT_CENTER
	fine_badge.add_child(fine_row)
	fine_meter = ProgressBar.new()
	fine_meter.show_percentage = false
	fine_meter.custom_minimum_size = Vector2(46, 8)
	fine_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fine_meter.max_value = 1.0
	fine_meter.value = 1.0
	fine_meter.add_theme_stylebox_override("background", VpxTheme.flat(VpxTheme.TRACK, 4, 0, 0))
	fine_meter.add_theme_stylebox_override("fill", VpxTheme.accent_flat(4, 0, 0))
	fine_row.add_child(fine_meter)
	fine_label = Label.new()
	fine_label.add_theme_font_override("font", tabular_font)
	fine_label.add_theme_font_size_override("font_size", 18)
	fine_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	fine_label.text = "1.00×"
	fine_row.add_child(fine_label)
	root.add_child(fine_badge)
	progress = ProgressBar.new()
	progress.position = BAR_RECT.position
	progress.size = BAR_RECT.size
	progress.show_percentage = false
	progress.add_theme_stylebox_override("background", VpxTheme.flat(VpxTheme.TRACK, 5, 0, 0))
	progress.add_theme_stylebox_override("fill", VpxTheme.accent_flat(5, 0, 0))
	root.add_child(progress)
	marks = SeekMarks.new()
	marks.interactive = false
	marks.position = Vector2(BAR_RECT.position.x, BAR_RECT.position.y - 12)
	marks.size = Vector2(BAR_RECT.size.x, 34)
	root.add_child(marks)
	cursor = Panel.new()
	cursor.position = Vector2(BAR_RECT.position.x, BAR_RECT.position.y - 9)
	cursor.size = Vector2(8, BAR_RECT.size.y + 18)
	cursor.add_theme_stylebox_override("panel", VpxTheme.flat(VpxTheme.ACCENT_HOVER, 4, 0, 0))
	marks.set_hover(-1.0, false)
	cursor.visible = false
	root.add_child(cursor)
	preview_panel = Panel.new()
	preview_panel.size = Vector2(PREVIEW_WIDTH, 252)
	preview_panel.add_theme_stylebox_override("panel", _surface_box(16))
	preview_panel.visible = false
	root.add_child(preview_panel)
	var image_back := Panel.new()
	image_back.position = Vector2(15, 15)
	image_back.size = Vector2(SeekPreviews.FRAME_SIZE)
	image_back.add_theme_stylebox_override("panel", VpxTheme.flat(VpxTheme.RAISED, 10, 0, 0))
	preview_panel.add_child(image_back)
	var preview_mat := ShaderMaterial.new()
	preview_mat.shader = RoundedArtworkShader
	preview_mat.set_shader_parameter("bounds", image_back.size)
	preview_mat.set_shader_parameter("corner_radius", 10.0)
	preview_image = TextureRect.new()
	preview_image.position = image_back.position
	preview_image.size = image_back.size
	preview_image.material = preview_mat
	preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_panel.add_child(preview_image)
	preview_next_image = TextureRect.new()
	preview_next_image.position = image_back.position
	preview_next_image.size = image_back.size
	preview_next_image.material = preview_mat
	preview_next_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_next_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_next_image.visible = false
	preview_panel.add_child(preview_next_image)
	preview_label = Label.new()
	preview_label.position = Vector2(15, 219)
	preview_label.size = Vector2(352, 25)
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_label.add_theme_font_override("font", tabular_font)
	preview_label.add_theme_font_size_override("font_size", 22)
	preview_panel.add_child(preview_label)
	return root


func show_bar(camera: Camera3D) -> void:
	if active:
		return
	active = true
	previews.prepare(player)
	place(camera)
	present(camera)
	_refresh_progress()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func close_bar() -> void:
	if not active:
		return
	active = false
	clear_hover()
	previews.stop(self)
	dismiss()


func _process(delta: float) -> void:
	super(delta)
	if active:
		_update_cursor(delta)
		_update_preview_fade(delta)
		progress_tick += delta
		if progress_tick >= 0.1:
			progress_tick = 0.0
			_refresh_progress()


func _refresh_progress() -> void:
	previews.prepare(player)
	if hover_time >= 0.0:
		_show_preview_frame()
	var length := player.get_stream_length()
	progress.max_value = maxf(length, 1.0)
	progress.value = player.stream_position
	var timed := not player.is_live()
	var filter_segs: Array = player.marker_segments(player.marker_filter) if timed and not player.marker_filter.is_empty() else []
	marks.show_marks(length, 0.0, player.chapters, player.bookmarks(), Vector2(player.loop_a, player.loop_b), player.session_start if timed else -1.0, player.jump_marks if timed else [], [], filter_segs)
	var mark_name := player.active_mark_name(player.stream_position) if timed else ""
	var time_text := "%s / %s" % [format_time(player.stream_position), format_time(length)]
	current_label.text = "%s  ·  %s" % [time_text, mark_name.left(24)] if not mark_name.is_empty() else time_text
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func hit_from_ray(origin: Vector3, direction: Vector3) -> Dictionary:
	if not active or opacity < 0.2:
		return {"ok": false}
	var local_origin := quad.to_local(origin)
	if local_origin.z <= 0.0:
		return {"ok": false}
	var ray_dir := direction.normalized()
	var local_direction := quad.global_basis.inverse() * ray_dir
	if absf(local_direction.z) < 0.0001:
		return {"ok": false}
	var distance_to_plane := -local_origin.z / local_direction.z
	if distance_to_plane <= 0.0 or distance_to_plane > 10.0:
		return {"ok": false}
	var local := local_origin + local_direction * distance_to_plane
	var pixels := Vector2((local.x / panel_size.x + 0.5) * 1100.0, (0.5 - local.y / panel_size.y) * 420.0)
	var dy := absf(pixels.y - BAR_CENTER_Y)
	var in_hit := HIT_RECT.has_point(pixels)
	if not in_hit:
		if not scrub_engaged or pixels.x < HIT_RECT.position.x - 40.0 or pixels.x > HIT_RECT.end.x + 40.0 or dy > FINE_SCRUB_MAX_DY:
			return {"ok": false}
	return {"ok": true, "point": quad.to_global(local), "fraction": clampf((pixels.x - BAR_RECT.position.x) / BAR_RECT.size.x, 0.0, 1.0), "dy": dy}


func _fine_scrub_scale(dy: float) -> float:
	if dy <= FINE_SCRUB_BAND_DY:
		return 1.0
	var t := clampf((dy - FINE_SCRUB_BAND_DY) / maxf(FINE_SCRUB_MAX_DY - FINE_SCRUB_BAND_DY, 1.0), 0.0, 1.0)
	return lerpf(1.0, FINE_SCRUB_MIN_SCALE, t)


func seek_time() -> float:
	return hover_time


func update_hover(origin: Vector3, direction: Vector3) -> void:
	var hit := hit_from_ray(origin, direction)
	if not hit.get("ok", false):
		if hover_time >= 0.0 and Time.get_ticks_msec() - last_hover_hit >= HOVER_EXIT_MSEC:
			clear_hover()
		return
	var now := Time.get_ticks_msec()
	last_hover_hit = now
	var raw_fraction: float = hit.fraction
	var dy: float = float(hit.get("dy", 0.0))
	var ray_dir := direction.normalized()
	if not scrub_engaged:
		scrub_engaged = true
		scrub_moved = false
		scrub_anchor_dir = ray_dir
		scrub_fraction = raw_fraction
		last_raw_fraction = raw_fraction
		fine_scrub_active = false
	else:
		if not scrub_moved:
			var lateral_angle := rad_to_deg(scrub_anchor_dir.angle_to(ray_dir))
			if lateral_angle > SCRUB_DEADZONE_DEGREES:
				scrub_moved = true
				last_raw_fraction = raw_fraction
		if scrub_moved:
			var scale := _fine_scrub_scale(dy)
			fine_scrub_scale = scale
			fine_scrub_active = scale < 0.95
			scrub_fraction = clampf(scrub_fraction + (raw_fraction - last_raw_fraction) * scale, 0.0, 1.0)
			last_raw_fraction = raw_fraction
	_sync_fine_gauge()
	var fraction := scrub_fraction
	var raw_x := BAR_RECT.position.x + fraction * BAR_RECT.size.x - cursor.size.x * 0.5
	if hover_time < 0.0:
		hover_started = now
		cursor.position.x = raw_x
		cursor_target_x = raw_x
		cursor.visible = true
		preview_panel.position = Vector2(clampf(raw_x - PREVIEW_WIDTH * 0.5, 0.0, 1100.0 - PREVIEW_WIDTH), 0.0)
		preview_panel.visible = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var length := player.get_stream_length()
	var raw_time := fraction * length
	var local_bar_x := fraction * BAR_RECT.size.x
	var local_bar_pt := Vector2(local_bar_x, marks.size.y * 0.5)
	var snapped_bm := marks.bookmark_at(local_bar_pt)
	var snapped := snapped_bm if snapped_bm >= 0.0 else marks.mark_at(local_bar_pt)
	if marks.set_hover(snapped, snapped_bm >= 0.0):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	hover_time = snapped if snapped >= 0.0 else raw_time
	if snapped >= 0.0 and length > 0.0:
		raw_x = BAR_RECT.position.x + clampf(snapped / length, 0.0, 1.0) * BAR_RECT.size.x - cursor.size.x * 0.5
	var wanted_hint := "Fine scrub · release trigger to seek" if fine_scrub_active else "Aim to scrub · move vertically for fine scrub"
	if hint_label.text != wanted_hint:
		hint_label.text = wanted_hint
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var moved := absf(raw_x - cursor_target_x) >= CURSOR_DEADZONE_PIXELS
	if moved:
		cursor_target_x = raw_x
	var shown_fraction := clampf((cursor_target_x + cursor.size.x * 0.5 - BAR_RECT.position.x) / BAR_RECT.size.x, 0.0, 1.0)
	var wanted_label := _format_preview_label(snapped if snapped >= 0.0 else shown_fraction * length)
	if moved or preview_label.text != wanted_label:
		preview_label.text = wanted_label
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if preview_request_x < 0.0 or (absf(raw_x - preview_request_x) >= PREVIEW_MOVE_PIXELS and now - preview_requested_at >= PREVIEW_REQUEST_MSEC):
		preview_request_x = raw_x
		preview_request_time = hover_time
		preview_requested_at = now
		_show_preview_frame()


func _update_cursor(delta: float) -> void:
	if hover_time < 0.0 or cursor_target_x < 0.0:
		return
	var x := lerpf(cursor.position.x, cursor_target_x, 1.0 - exp(-delta * CURSOR_FOLLOW_RATE))
	if absf(x - cursor_target_x) < 0.2:
		x = cursor_target_x
	if is_equal_approx(x, cursor.position.x):
		return
	cursor.position.x = x
	preview_panel.position.x = clampf(x - PREVIEW_WIDTH * 0.5, 0.0, 1100.0 - PREVIEW_WIDTH)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_preview_fade(delta: float) -> void:
	if preview_fade < 0.0:
		return
	preview_fade = minf(preview_fade + delta / PREVIEW_FADE_SECONDS, 1.0)
	preview_next_image.modulate = Color(1.0, 1.0, 1.0, preview_fade)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if preview_fade >= 1.0:
		preview_image.texture = preview_next_image.texture
		preview_next_image.texture = null
		preview_next_image.visible = false
		preview_fade = -1.0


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
	scrub_engaged = false
	scrub_moved = false
	fine_scrub_active = false
	fine_scrub_scale = 1.0
	_sync_fine_gauge()
	marks.set_hover(-1.0, false)
	cursor.visible = false
	preview_panel.visible = false
	_clear_preview_image()
	preview_label.text = ""
	previews.stop(self)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync_fine_gauge() -> void:
	if fine_badge == null:
		return
	fine_badge.add_theme_stylebox_override("panel", VpxTheme.pill_badge_style(fine_scrub_active))
	fine_label.text = "%.2f×" % fine_scrub_scale
	fine_label.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER if fine_scrub_active else VpxTheme.MUTED)
	fine_meter.value = clampf((fine_scrub_scale - FINE_SCRUB_MIN_SCALE) / maxf(1.0 - FINE_SCRUB_MIN_SCALE, 0.01), 0.05, 1.0)


func ready_to_seek() -> bool:
	return hover_time >= 0.0 and Time.get_ticks_msec() - hover_started >= SEEK_DWELL_MSEC


func _format_preview_label(seconds: float, extra := "") -> String:
	var text := format_time(seconds)
	var mark_name := player.active_mark_name(seconds)
	if not mark_name.is_empty():
		text += " · " + mark_name.left(24)
	if not extra.is_empty():
		text += " · " + extra
	return text


func _show_preview_frame() -> void:
	if preview_request_time < 0.0:
		return
	if not Settings.seek_previews or previews.path != player.current_path:
		preview_label.text = _format_preview_label(preview_request_time, previews.status(preview_request_time))
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	var frame: Texture2D = previews.frame(preview_request_time, self)
	if frame == null:
		preview_label.text = _format_preview_label(preview_request_time, previews.status(preview_request_time))
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	preview_label.text = _format_preview_label(preview_request_time)
	if frame == preview_next_image.texture:
		return
	if frame == preview_image.texture:
		preview_next_image.texture = null
		preview_next_image.visible = false
		preview_fade = -1.0
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if preview_image.texture == null:
		preview_image.texture = frame
	else:
		preview_next_image.texture = frame
		preview_next_image.modulate = Color(1.0, 1.0, 1.0, 0.0)
		preview_next_image.visible = true
		preview_fade = 0.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _clear_preview_image() -> void:
	preview_image.texture = null
	preview_next_image.texture = null
	preview_next_image.visible = false
	preview_fade = -1.0


func _on_preview_ready(path: String) -> void:
	if active and previews.request_owner == self and hover_time >= 0.0 and path == player.current_path:
		_show_preview_frame()


func _on_settings_changed() -> void:
	cursor.add_theme_stylebox_override("panel", VpxTheme.flat(VpxTheme.ACCENT_HOVER, 4, 0, 0))
	if not active:
		return
	var previous_path := previews.path
	var previous_format := previews.format_id
	previews.prepare(player)
	if not Settings.seek_previews or previous_path != previews.path or previous_format != previews.format_id:
		_clear_preview_image()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_show_preview_frame()


static func format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
