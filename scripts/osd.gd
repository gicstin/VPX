extends FloatPanel

const SHOW_SECONDS := 1.2
const TIMELINE_SHOW_SECONDS := 2.0
const PILL_SURFACE_ALPHA := 0.90
const TIMELINE_WIDTH := 0.84
const TIMELINE_HEIGHT := 0.092
const STATUS_WIDTH := 0.56
const STATUS_MIN_WIDTH := 0.16
const STATUS_MAX_WIDTH := 0.64
const LOADING_MIN_WIDTH := 0.32
const HOLD_MIN_WIDTH := 0.36
const STATUS_HEIGHT := 0.048
const LOADING_HEIGHT := 0.072
const PILL_DISTANCE := 1.65
const PILL_DROP := -0.42
const PILL_TILT := 14.0
const TIMELINE_DISTANCE := 1.55
const TIMELINE_DROP := 0.58
const TIMELINE_TILT := -20.0

@export var player: VPXPlayer

var rows: VBoxContainer
var header: HBoxContainer
var icon_rect: TextureRect
var title_label: Label
var time_label: Label
var progress: ProgressBar
var remaining := 0.0
var sticky := false
var holding := false
var loading_active := false
var root: PanelContainer
var tabular_font: FontVariation
var _last_time_text := ""
var _last_pos_sec := -1
var _last_len_sec := -1
var _last_progress := -1.0
var _pill_accent := Color(0, 0, 0, 0)
var _pill_style_cache: Dictionary = {}
var _icon_name := ""
var _icon_px_loaded := 0
var _last_camera: Camera3D


func _init() -> void:
	panel_size = Vector2(STATUS_WIDTH, STATUS_HEIGHT)
	distance = PILL_DISTANCE
	drop = PILL_DROP
	tilt = PILL_TILT
	fade_in_rate = 25.0
	fade_out_rate = 12.0


func _build() -> Control:
	root = PanelContainer.new()
	root.add_theme_stylebox_override("panel", _cached_pill_style(24, 24, 10))
	rows = VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 8)
	root.add_child(rows)
	header = HBoxContainer.new()
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("separation", 10)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(header)
	icon_rect = TextureRect.new()
	var icon_px := _icon_px()
	icon_rect.custom_minimum_size = Vector2(icon_px, icon_px)
	icon_rect.pivot_offset = Vector2(icon_px, icon_px) * 0.5
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.modulate = VpxTheme.TEXT
	icon_rect.visible = false
	header.add_child(icon_rect)
	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.max_lines_visible = 1
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	header.add_child(title_label)
	tabular_font = FontVariation.new()
	tabular_font.base_font = ThemeDB.fallback_font
	tabular_font.opentype_features = {"tnum": 1}
	time_label = Label.new()
	time_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	time_label.add_theme_font_override("font", tabular_font)
	time_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	time_label.visible = false
	header.add_child(time_label)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.custom_minimum_size.y = 8
	progress.add_theme_stylebox_override("background", VpxTheme.flat(Color(VpxTheme.TRACK, 0.55), 4, 0, 0))
	var fill := VpxTheme.accent_flat(4, 0, 0)
	progress.add_theme_stylebox_override("fill", fill)
	progress.visible = false
	rows.add_child(progress)
	return root


func refresh_profile() -> void:
	if root == null:
		return
	if loading_active:
		_apply_icon("loading", VpxTheme.ACCENT_HOVER)
	elif not _icon_name.is_empty():
		_apply_icon(_icon_name, VpxTheme.TEXT)
	_sync_layout()
	mark_dirty()


func _icon_px() -> int:
	return maxi(16, roundi((24.0 if VpxTheme.is_vr() else 20.0) * Settings.text_size))


func _even_px(value: float) -> float:
	var n := ceili(value)
	return float(n + (n & 1))


func _cached_pill_style(radius: int, margin_h: int, margin_v: int) -> StyleBoxFlat:
	if not _pill_accent.is_equal_approx(VpxTheme.ACCENT):
		_pill_accent = VpxTheme.ACCENT
		_pill_style_cache.clear()
	var key := Vector3i(radius, margin_h, margin_v)
	var style: StyleBoxFlat = _pill_style_cache.get(key)
	if style == null:
		style = _pill_style(radius, margin_h, margin_v)
		_pill_style_cache[key] = style
	return style


func _pill_style(radius: int, margin_h: int, margin_v: int) -> StyleBoxFlat:
	var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.30), 0.25)
	return VpxTheme.outlined(Color(VpxTheme.SURFACE_1, PILL_SURFACE_ALPHA), border, 1, radius, margin_h, margin_v)


func _status_icon_name(title: String) -> String:
	var lower := title.to_lower()
	if lower.contains("unmuted"):
		return "volume"
	if lower.contains("muted"):
		return "volume_off"
	if lower.contains("volume"):
		return "volume"
	if lower.contains("paused"):
		return "pause"
	if lower.contains("playing"):
		return "play"
	if lower.contains("visual"):
		return "sparkle"
	if lower.contains("speed"):
		return "speed"
	if lower.contains("loop"):
		return "loop"
	if lower.contains("passthrough"):
		return "passthrough"
	if lower.contains("cinema"):
		return "theater"
	if lower.contains("spatial"):
		return "headset"
	if lower.contains("zoom"):
		return "expand"
	if lower.contains("brightness") or lower.contains("picture"):
		return "picture"
	if lower.contains("format"):
		return "projection"
	if lower.contains("favourite") or lower.contains("favorite") or lower.contains("rated") or lower.contains("rating"):
		return "star"
	if lower.contains("recenter") or lower.contains("level"):
		return "recenter"
	if lower.contains("subtitle"):
		return "subtitles"
	if lower.contains("bookmark") or lower.contains("chapter"):
		return "bookmark"
	if lower.contains("shuffle"):
		return "shuffle"
	return ""


func _apply_icon(icon_name: String, tint: Color) -> void:
	if icon_rect == null:
		return
	var px := _icon_px()
	icon_rect.custom_minimum_size = Vector2(px, px)
	icon_rect.pivot_offset = Vector2(px, px) * 0.5
	icon_rect.modulate = tint
	if icon_name.is_empty():
		_icon_name = ""
		_icon_px_loaded = 0
		icon_rect.visible = false
		icon_rect.texture = null
		return
	if _icon_name != icon_name or _icon_px_loaded != px or icon_rect.texture == null:
		_icon_name = icon_name
		_icon_px_loaded = px
		icon_rect.texture = VpxTheme.icon(icon_name, px)
	icon_rect.visible = icon_rect.texture != null


func _update_icon(title: String) -> void:
	_apply_icon(_status_icon_name(title), VpxTheme.TEXT)


func is_timeline_visible() -> bool:
	return progress != null and progress.visible and not loading_active and not holding


func _reset_loading_visuals() -> void:
	loading_active = false
	if progress != null:
		progress.indeterminate = false
		progress.custom_minimum_size.y = 8
	if icon_rect != null:
		icon_rect.rotation = 0.0
		icon_rect.modulate = VpxTheme.TEXT


func show_loading(label: String, camera: Camera3D) -> void:
	_last_camera = camera
	holding = false
	loading_active = true
	sticky = true
	title_label.text = label
	time_label.text = ""
	time_label.visible = false
	_last_time_text = ""
	_apply_icon("loading", VpxTheme.ACCENT_HOVER)
	progress.visible = true
	progress.indeterminate = true
	progress.custom_minimum_size.y = 4
	var prev_drop := drop
	_sync_placement_params(false)
	_sync_layout()
	present(camera, true)
	if not is_equal_approx(prev_drop, drop) and camera != null:
		place(camera)


func update_loading(label: String) -> void:
	if not loading_active or title_label == null:
		return
	if title_label.text != label:
		title_label.text = label
		_sync_layout()
		mark_dirty()


func clear_loading() -> void:
	if not loading_active:
		return
	_reset_loading_visuals()
	release()
	dismiss()


func show_status(title: String, camera: Camera3D, hold := false) -> void:
	_last_camera = camera
	_reset_loading_visuals()
	if not hold:
		holding = false
	title_label.text = title
	_update_icon(title)
	var show_timeline := _wants_timeline()
	var show_bar := show_timeline or holding
	remaining = TIMELINE_SHOW_SECONDS if show_timeline else SHOW_SECONDS
	sticky = hold
	var prev_drop := drop
	progress.visible = show_bar
	if not show_timeline:
		time_label.text = ""
		time_label.visible = false
	_sync_placement_params(show_bar)
	_sync_layout()
	present(camera)
	if not is_equal_approx(prev_drop, drop) and camera != null:
		place(camera)
	_last_time_text = ""
	_last_pos_sec = -1
	_last_len_sec = -1
	_last_progress = -1.0
	_refresh()
	mark_dirty()


func show_hold(title: String, fraction: float, camera: Camera3D) -> void:
	_last_camera = camera
	if not holding:
		holding = true
		show_status(title, camera, true)
	elif title_label != null and title_label.text != title:
		title_label.text = title
		_sync_layout()
		mark_dirty()
	_set_timeline_visible(true)
	progress.max_value = 1.0
	var clamped := clampf(fraction, 0.0, 1.0)
	if not is_equal_approx(clamped, _last_progress):
		_last_progress = clamped
		progress.value = clamped
		mark_dirty()


func end_hold() -> void:
	if not holding:
		return
	holding = false
	release()
	dismiss()


func release() -> void:
	sticky = false
	remaining = 0.0


func _process(delta: float) -> void:
	super(delta)
	if not visible:
		return
	if loading_active:
		if icon_rect != null and icon_rect.visible:
			icon_rect.rotation = fmod(icon_rect.rotation + delta * TAU * 1.1, TAU)
		return
	if not sticky:
		remaining -= delta
	if remaining <= 0.0:
		dismiss()
		return
	_refresh()


func _wants_timeline() -> bool:
	return player != null and not player.is_image() and not player.is_music_mode()


func _sync_placement_params(timeline: bool) -> void:
	if timeline:
		distance = TIMELINE_DISTANCE
		drop = TIMELINE_DROP
		tilt = TIMELINE_TILT
	else:
		distance = PILL_DISTANCE
		drop = PILL_DROP
		tilt = PILL_TILT


func _refresh() -> void:
	if holding:
		return
	var want_tl := _wants_timeline()
	var vis_changed := want_tl != progress.visible
	_set_timeline_visible(want_tl)
	if not progress.visible:
		if not time_label.text.is_empty() or time_label.visible:
			time_label.text = ""
			time_label.visible = false
			_last_time_text = ""
			mark_dirty()
		elif vis_changed:
			mark_dirty()
		return
	var length := player.get_stream_length() if not player.current_path.is_empty() else 0.0
	var max_val := maxf(length, 1.0)
	var pos := player.stream_position
	var pos_sec := int(pos)
	var len_sec := int(length)
	var changed := vis_changed
	if not is_equal_approx(progress.max_value, max_val):
		progress.max_value = max_val
		changed = true
	if absf(pos - _last_progress) >= 0.05 or _last_progress < 0.0:
		_last_progress = pos
		progress.value = pos
		changed = true
	if pos_sec != _last_pos_sec or len_sec != _last_len_sec or _last_time_text.is_empty():
		_last_pos_sec = pos_sec
		_last_len_sec = len_sec
		var text := "%s / %s" % [format_time(pos), format_time(length)]
		if text != _last_time_text or not time_label.visible:
			_last_time_text = text
			time_label.text = text
			time_label.visible = true
			changed = true
	if changed:
		mark_dirty()


func _set_timeline_visible(shown: bool) -> void:
	var changed := progress.visible != shown
	var prev_drop := drop
	progress.visible = shown
	_sync_placement_params(shown)
	if changed or panel_size == Vector2.ZERO:
		_sync_layout()
	if not is_equal_approx(prev_drop, drop) and visible and is_instance_valid(_last_camera):
		place(_last_camera)


func _sync_layout() -> void:
	if root == null or title_label == null or rows == null or header == null:
		return
	var vr := VpxTheme.is_vr()
	var font := title_label.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var font_size := title_label.get_theme_font_size("font_size")
	if font_size <= 0:
		font_size = roundi(VpxTheme.font_body() * Settings.text_size)
	var line_h := ceilf(font.get_height(font_size)) if font != null else float(font_size) * 1.35
	var text_w := ceilf(font.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) if font != null and not title_label.text.is_empty() else 0.0
	var icon_px := _icon_px()
	var header_sep := 12 if vr else 10
	var row_sep := 10 if vr else 8
	header.add_theme_constant_override("separation", header_sep)
	rows.add_theme_constant_override("separation", row_sep)
	var icon_w := float(icon_px + header_sep) if icon_rect != null and icon_rect.visible else 0.0
	var content_w := icon_w + text_w
	var header_h := maxf(line_h, float(icon_px))
	var bar_mode := progress != null and progress.visible
	var timeline_mode := bar_mode and not loading_active and not holding
	var margin_h: int
	var margin_v: int
	var pill_w: float
	var pill_h: float
	var radius: int
	if not bar_mode:
		margin_h = 28 if vr else 24
		margin_v = 12 if vr else 10
		var min_h := (56.0 if vr else 46.0) * clampf(Settings.text_size, 0.85, 1.35)
		pill_h = _even_px(maxf(min_h, header_h + margin_v * 2.0))
		radius = int(pill_h) / 2
		var min_w := STATUS_MIN_WIDTH * texture_density * clampf(Settings.text_size, 0.85, 1.35)
		var max_w := STATUS_MAX_WIDTH * texture_density
		pill_w = _even_px(clampf(content_w + margin_h * 2.0 + 4.0, min_w, max_w))
		var avail_text_w := pill_w - margin_h * 2.0 - icon_w
		if text_w + 4.0 <= avail_text_w:
			header.alignment = BoxContainer.ALIGNMENT_CENTER
			title_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			title_label.custom_minimum_size.x = text_w + 4.0 if text_w > 0.0 else 0.0
			title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			header.alignment = BoxContainer.ALIGNMENT_BEGIN
			title_label.custom_minimum_size.x = 0.0
			title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		var bar_h := 4.0 if loading_active else 8.0
		margin_h = (28 if vr else 24) if timeline_mode else (26 if vr else 22)
		margin_v = (16 if vr else 14) if timeline_mode else (14 if vr else 12)
		pill_h = _even_px(header_h + row_sep + bar_h + margin_v * 2.0)
		radius = (22 if vr else 20) if timeline_mode else (22 if vr else 18)
		if timeline_mode:
			pill_w = _even_px(TIMELINE_WIDTH * texture_density)
		else:
			var min_bar_w := (LOADING_MIN_WIDTH if loading_active else HOLD_MIN_WIDTH) * texture_density
			var max_bar_w := STATUS_MAX_WIDTH * texture_density
			pill_w = _even_px(clampf(content_w + margin_h * 2.0 + 8.0, min_bar_w, max_bar_w))
		header.alignment = BoxContainer.ALIGNMENT_BEGIN
		title_label.custom_minimum_size.x = 0.0
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_theme_stylebox_override("panel", _cached_pill_style(radius, margin_h, margin_v))
	var wanted := Vector2(pill_w, pill_h) / texture_density
	if not panel_size.is_equal_approx(wanted):
		resize(wanted)
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func format_time(seconds: float) -> String:
	var total := maxi(int(seconds), 0) if is_finite(seconds) else 0
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
