extends FloatPanel

const SHOW_SECONDS := 1.2
const TIMELINE_SHOW_SECONDS := 2.0
const PILL_SURFACE_ALPHA := 0.86
const TIMELINE_WIDTH := 0.84
const TIMELINE_HEIGHT := 0.104
const STATUS_WIDTH := 0.56
const STATUS_HEIGHT := 0.064
const PILL_DISTANCE := 1.65
const PILL_DROP := -0.42
const PILL_TILT := 14.0
const TIMELINE_DISTANCE := 1.55
const TIMELINE_DROP := 0.58
const TIMELINE_TILT := -20.0

@export var player: VPXPlayer

var icon_rect: TextureRect
var title_label: Label
var time_label: Label
var progress: ProgressBar
var remaining := 0.0
var sticky := false
var holding := false
var root: PanelContainer
var tabular_font: FontVariation


func _init() -> void:
	panel_size = Vector2(STATUS_WIDTH, STATUS_HEIGHT)
	distance = PILL_DISTANCE
	drop = PILL_DROP
	tilt = PILL_TILT
	fade_in_rate = 25.0
	fade_out_rate = 12.0


func _build() -> Control:
	root = PanelContainer.new()
	root.add_theme_stylebox_override("panel", _pill_style(28, 22, 10))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	root.add_child(rows)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(header)
	icon_rect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(22, 22)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.modulate = VpxTheme.TEXT
	icon_rect.visible = false
	header.add_child(icon_rect)
	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	header.add_child(title_label)
	tabular_font = FontVariation.new()
	tabular_font.base_font = ThemeDB.fallback_font
	tabular_font.opentype_features = {"tnum": 1}
	time_label = Label.new()
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label.add_theme_font_override("font", tabular_font)
	time_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	header.add_child(time_label)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size.y = 8
	progress.add_theme_stylebox_override("background", VpxTheme.flat(Color(VpxTheme.TRACK, 0.55), 4, 0, 0))
	var fill := VpxTheme.accent_flat(4, 0, 0)
	progress.add_theme_stylebox_override("fill", fill)
	rows.add_child(progress)
	return root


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


func _update_icon(title: String) -> void:
	if icon_rect == null:
		return
	var icon_name := _status_icon_name(title)
	if icon_name.is_empty():
		icon_rect.visible = false
		icon_rect.texture = null
		return
	var tex := VpxTheme.icon(icon_name, 22)
	icon_rect.texture = tex
	icon_rect.visible = tex != null


func show_status(title: String, camera: Camera3D, hold := false) -> void:
	title_label.text = title
	_update_icon(title)
	var show_timeline := _wants_timeline()
	remaining = TIMELINE_SHOW_SECONDS if show_timeline else SHOW_SECONDS
	sticky = hold
	_sync_placement_params(show_timeline or hold)
	root.add_theme_stylebox_override("panel", _pill_style(22, 26, 14) if (hold or show_timeline) else _pill_style(28, 22, 10))
	present(camera)
	_refresh()


func show_hold(title: String, fraction: float, camera: Camera3D) -> void:
	if not holding:
		holding = true
		show_status(title, camera, true)
		time_label.text = ""
	_set_timeline_visible(true)
	progress.max_value = 1.0
	progress.value = clampf(fraction, 0.0, 1.0)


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
	if not sticky:
		remaining -= delta
	if remaining <= 0.0:
		dismiss()
		return
	_refresh()


func _wants_timeline() -> bool:
	return not player.is_image() and not player.is_music_mode()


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
	_set_timeline_visible(_wants_timeline())
	if not progress.visible:
		time_label.text = ""
		return
	var length := player.get_stream_length() if not player.current_path.is_empty() else 0.0
	progress.max_value = maxf(length, 1.0)
	progress.value = player.stream_position
	time_label.text = "%s / %s" % [format_time(player.stream_position), format_time(length)]


func _set_timeline_visible(shown: bool) -> void:
	progress.visible = shown
	_sync_placement_params(shown)
	var width := TIMELINE_WIDTH if shown else STATUS_WIDTH
	var height := (TIMELINE_HEIGHT if shown else STATUS_HEIGHT) * Settings.text_size
	var wanted := Vector2(width, height)
	if not panel_size.is_equal_approx(wanted):
		resize(wanted)


static func format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
