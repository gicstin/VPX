extends Button

signal activated(path: String, is_dir: bool)
signal play_requested(path: String, is_dir: bool)
signal context_requested(position: Vector2)
signal rate_requested(path: String, anchor: Rect2)

enum Layout { CARD, ROW, CHIP }

const CARD_WIDTH := 226.0
const CARD_WIDTH_DESKTOP := 216.0
const CARD_WIDTH_VR := 276.0
const CHIP_HEIGHT := 76
const CHIP_HEIGHT_DESKTOP := 62
const ROW_HEIGHT := 88
const ROW_HEIGHT_DESKTOP := 70
const ROW_THUMB := Vector2(128, 72)
const ROW_THUMB_DESKTOP := Vector2(104, 58)
const ROW_INSET := 8
const ROW_INSET_DESKTOP := 6
const THUMB_ASPECT := 16.0 / 9.0
const INSET := 4
const INFO_HEIGHT := 102
const INFO_HEIGHT_DESKTOP := 80
const THUMB_RADIUS := 10.0
const BADGE_MARGIN := 8.0
const BADGE_BOTTOM := 10.0
const BADGE_GAP := 6.0
const STAR_SIZE := 44
const PLACEHOLDER_SIZE := 30
const HOVER_ZOOM := 1.045
const HOVER_ANIM_RATE := 14.0
const PanoramaFiles := preload("res://scripts/panorama_files.gd")
const RoundedShader := preload("res://shaders/rounded.gdshader")
const RoundedArtworkShader := preload("res://shaders/rounded_artwork.gdshader")


class EqualizerBars extends Control:
	var phase := 0.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(22, 18)
		size_flags_horizontal = SIZE_SHRINK_CENTER
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED:
			set_process(is_visible_in_tree())

	func _ready() -> void:
		set_process(is_visible_in_tree())

	func _process(delta: float) -> void:
		phase += delta * 5.2
		queue_redraw()

	func _draw() -> void:
		var bar_w := 4.0
		var gap := 3.0
		var total_w := bar_w * 3.0 + gap * 2.0
		var start_x := (size.x - total_w) * 0.5
		var max_h := size.y - 2.0
		var color := VpxTheme.ACCENT_HOVER
		for i in 3:
			var wave := 0.30 + 0.70 * absf(sin(phase + float(i) * 1.15))
			var h := maxf(4.0, max_h * wave)
			var rect := Rect2(start_x + float(i) * (bar_w + gap), size.y - h - 1.0, bar_w, h)
			draw_rect(rect, color, true)


var path := ""
var is_dir := false
var layout := Layout.CARD
var title := ""
var context := ""
var icon_name := "folder"
var cover := ""
var cover_count := 0
var single := false
var guard := Callable()
var plain := false
var online_quality := {}
var frame: Control
var thumb_bg: Panel
var thumb: TextureRect
var placeholder: TextureRect
var chip_inset: MarginContainer
var chip_icon: TextureRect
var row_inset: MarginContainer
var row_box: HBoxContainer
var row_text: VBoxContainer
var row_folder_holder: CenterContainer
var row_folder_icon: TextureRect
var format_badge: PanelContainer
var format_label: Label
var res_badge: PanelContainer
var res_label: Label
var duration_badge: PanelContainer
var duration_label: Label
var watched_badge: PanelContainer
var watched_label: Label
var rating_badge: Button
var playing_badge: PanelContainer
var progress: ProgressBar
var title_label: Label
var meta_label: Label
var side_label: Label
var star: Button
var hover_sheen: TextureRect
static var _sheen_tex: GradientTexture2D
static var _thumb_materials := {}
static var _thumb_bg_styles := {}
static var _star_style_key := ""
static var _star_styles := {}
var _hover_thumb_mat: ShaderMaterial
var scrub_bar: Panel
var scrub_fill: Panel
var scrub_badge: PanelContainer
var scrub_label: Label
var previews_source: Node
var base_thumbnail: Texture2D
var hover_amount := 0.0
var is_hovered := false
var scrubbing_preview := false
var scrub_fraction := -1.0


func set_preview_source(source: Node) -> void:
	previews_source = source


func setup(p_path: String, p_is_dir: bool, p_layout: Layout, p_guard: Callable, p_title := "", p_context := "", p_icon := "", p_cover := {}) -> void:
	path = p_path
	is_dir = p_is_dir
	cover = p_cover.get("cover", "")
	cover_count = p_cover.get("count", 0)
	single = p_cover.get("single", false)
	layout = p_layout
	guard = p_guard
	title = p_title if not p_title.is_empty() else (path.get_file() if is_dir else pretty_name(path))
	if title.is_empty():
		title = path
	context = p_context
	if not p_icon.is_empty():
		icon_name = p_icon
	focus_mode = FOCUS_NONE
	toggle_mode = not is_dir or single
	_build()
	pressed.connect(_on_pressed)
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_hover_entered)
	mouse_exited.connect(_on_hover_exited)
	set_process(false)
	refresh()


func set_cover(p_cover: Dictionary) -> void:
	cover = p_cover.get("cover", "")
	cover_count = p_cover.get("count", 0)
	single = p_cover.get("single", false)
	toggle_mode = not is_dir or single
	for child in get_children():
		remove_child(child)
		child.queue_free()
	frame = null
	thumb_bg = null
	hover_sheen = null
	scrub_bar = null
	scrub_fill = null
	scrub_badge = null
	scrub_label = null
	playing_badge = null
	watched_badge = null
	watched_label = null
	thumb = null
	placeholder = null
	chip_inset = null
	chip_icon = null
	row_inset = null
	row_box = null
	row_text = null
	row_folder_holder = null
	row_folder_icon = null
	progress = null
	meta_label = null
	side_label = null
	_build()
	refresh()
	if layout == Layout.CARD:
		_fit_thumb()


func _build() -> void:
	match layout:
		Layout.CARD:
			_build_card()
		Layout.ROW:
			_build_row()
		Layout.CHIP:
			_build_chip()
	if not is_dir:
		_build_watched_badge()
	_build_rating_badge()


func _build_rating_badge() -> void:
	rating_badge = Button.new()
	rating_badge.focus_mode = FOCUS_NONE
	rating_badge.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	rating_badge.add_theme_font_size_override("font_size", VpxTheme.font_caption())
	rating_badge.add_theme_color_override("font_color", VpxTheme.FAVORITE)
	rating_badge.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
	rating_badge.add_theme_color_override("font_pressed_color", VpxTheme.TEXT)
	rating_badge.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.88), Color(VpxTheme.FAVORITE, 0.55), 1, 999, 9, 3))
	rating_badge.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.28), VpxTheme.FAVORITE, 1, 999, 9, 3))
	rating_badge.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.36), VpxTheme.FAVORITE, 1, 999, 9, 3))
	VpxTheme.apply_tabular_numerals(rating_badge)
	rating_badge.pressed.connect(func() -> void:
		if guard.is_valid() and not guard.call():
			return
		var target := path if is_dir and not single else media_path()
		if target.is_empty():
			target = path
		rate_requested.emit(target, rating_badge.get_global_rect()))
	if layout == Layout.CARD:
		frame.add_child(rating_badge)
		_pin(rating_badge, Vector2(-BADGE_MARGIN, BADGE_MARGIN), true, false)
	else:
		var parent := star.get_parent()
		parent.add_child(rating_badge)
		parent.move_child(rating_badge, star.get_index())
		rating_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	rating_badge.visible = false


func _build_watched_badge() -> void:
	watched_badge = PanelContainer.new()
	watched_badge.theme_type_variation = &"Badge"
	watched_badge.mouse_filter = MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var check_icon := _icon_rect("check", 18, VpxTheme.ACCENT_HOVER)
	check_icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(check_icon)
	watched_label = _label(&"Caption")
	watched_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(watched_label)
	watched_badge.add_child(row)
	if layout == Layout.CARD:
		frame.add_child(watched_badge)
		_pin(watched_badge, Vector2(BADGE_MARGIN, -BADGE_BOTTOM), false, true)
	else:
		var parent := star.get_parent()
		parent.add_child(watched_badge)
		parent.move_child(watched_badge, star.get_index())
		watched_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	watched_badge.visible = false


static func pretty_name(file_path: String) -> String:
	var saved: Variant = Library.get_pref(file_path, "title")
	if saved is String and not saved.is_empty():
		return saved
	var name := file_path.get_slice("?", 0).get_file().get_basename().uri_decode()
	for separator in ["_", "."]:
		name = name.replace(separator, " ")
	while name.contains("  "):
		name = name.replace("  ", " ")
	return name.strip_edges()


func media_path() -> String:
	return cover if is_dir else path


static func card_width() -> float:
	return CARD_WIDTH_VR if VpxTheme.is_vr() else CARD_WIDTH_DESKTOP


static func _info_height() -> float:
	return INFO_HEIGHT if VpxTheme.is_vr() else INFO_HEIGHT_DESKTOP


static func _title_height() -> float:
	return (52.0 if VpxTheme.is_vr() else 40.0) * VpxTheme.text_size


func set_playing(active: bool) -> void:
	if layout != Layout.CARD:
		return
	var hit := VpxTheme.min_hit()
	if playing_badge == null:
		if not active:
			return
		playing_badge = PanelContainer.new()
		playing_badge.theme_type_variation = &"Badge"
		playing_badge.mouse_filter = MOUSE_FILTER_STOP
		Tooltips.set_text(playing_badge, "Play this media now")
		playing_badge.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		playing_badge.gui_input.connect(_on_badge_input)
		playing_badge.custom_minimum_size = Vector2(hit, hit)
		playing_badge.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SCRIM, VpxTheme.ACCENT, 1, VpxTheme.radius_sm(), 0, 0))
		playing_badge.add_child(EqualizerBars.new())
		frame.add_child(playing_badge)
	else:
		playing_badge.custom_minimum_size = Vector2(hit, hit)
		playing_badge.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SCRIM, VpxTheme.ACCENT, 1, VpxTheme.radius_sm(), 0, 0))
	_position_playing_badge()
	playing_badge.visible = active


func _position_playing_badge() -> void:
	if playing_badge == null:
		return
	var offset_y := -BADGE_BOTTOM
	if watched_badge != null and watched_badge.visible:
		var watched_h := maxf(watched_badge.get_combined_minimum_size().y, 26.0 * VpxTheme.text_size)
		offset_y = -(BADGE_BOTTOM + watched_h + BADGE_GAP)
	_pin(playing_badge, Vector2(BADGE_MARGIN, offset_y), false, true)


func _on_gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and layout == Layout.CARD and frame != null:
		_update_hover_scrub(motion.position)
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.double_click and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_request_play()
	elif button != null and button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		context_requested.emit(button.global_position)


func _on_hover_entered() -> void:
	if layout != Layout.CARD:
		return
	is_hovered = true
	set_process(true)


func _on_hover_exited() -> void:
	is_hovered = false
	_clear_hover_scrub()
	if hover_amount > 0.0:
		set_process(true)


func _process(delta: float) -> void:
	var target := 1.0 if is_hovered else 0.0
	hover_amount = lerpf(hover_amount, target, 1.0 - exp(-delta * HOVER_ANIM_RATE))
	if absf(hover_amount - target) < 0.005:
		hover_amount = target
	if thumb != null and thumb.visible:
		var zoom := lerpf(1.0, HOVER_ZOOM, hover_amount)
		thumb.pivot_offset = thumb.size * 0.5
		thumb.scale = Vector2.ONE * zoom
		_sync_thumb_material(zoom)
	if hover_sheen != null:
		hover_sheen.visible = hover_amount > 0.001
		hover_sheen.modulate.a = hover_amount * 0.22
	if is_equal_approx(hover_amount, target):
		set_process(false)


func _update_hover_scrub(local_pos: Vector2) -> void:
	if is_dir and not single:
		return
	if previews_source == null or not Settings.seek_previews:
		return
	var media := media_path()
	if media.is_empty() or previews_source.path != media:
		if scrubbing_preview:
			_clear_hover_scrub()
		return
	var frame_rect := Rect2(frame.position, frame.size)
	if not frame_rect.has_point(local_pos) or frame_rect.size.x < 10.0:
		if scrubbing_preview:
			_clear_hover_scrub()
		return
	var info: Dictionary = MediaInfo.info(media)
	var duration := float(info.get("duration", 0.0))
	if duration <= 1.0:
		return
	var frac := clampf((local_pos.x - frame_rect.position.x) / frame_rect.size.x, 0.0, 1.0)
	if absf(frac - scrub_fraction) < 0.015 and scrubbing_preview:
		return
	scrub_fraction = frac
	scrubbing_preview = true
	var t := frac * duration
	var preview_tex: Texture2D = previews_source.frame(t, self)
	if preview_tex != null and thumb != null:
		thumb.texture = preview_tex
		thumb.visible = true
	if scrub_bar != null and scrub_fill != null:
		scrub_bar.visible = true
		scrub_fill.anchor_right = frac
	if scrub_badge != null and scrub_label != null:
		scrub_label.text = MediaInfo.duration_text(t)
		scrub_badge.visible = true


func _clear_hover_scrub() -> void:
	if not scrubbing_preview:
		return
	scrubbing_preview = false
	scrub_fraction = -1.0
	if previews_source != null:
		previews_source.stop(self)
	if thumb != null and base_thumbnail != null:
		thumb.texture = base_thumbnail
	if scrub_bar != null:
		scrub_bar.visible = false
	if scrub_badge != null:
		scrub_badge.visible = false


func _on_badge_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		playing_badge.accept_event()
		_request_play()


func _request_play() -> void:
	if guard.is_valid() and not guard.call():
		return
	if single:
		play_requested.emit(cover, false)
	elif not is_dir:
		play_requested.emit(path, false)


func _on_pressed() -> void:
	if guard.is_valid() and not guard.call():
		return
	if single:
		activated.emit(cover, false)
	else:
		activated.emit(path, is_dir)


func _build_card() -> void:
	theme_type_variation = &"Card"
	var cw := card_width()
	custom_minimum_size = Vector2(0, _card_height(cw))
	size_flags_horizontal = SIZE_EXPAND_FILL
	var inset := _margin(INSET, INSET, INSET, INSET)
	add_child(inset)
	var column := _vbox(0)
	inset.add_child(column)
	frame = _thumb_frame(Vector2(cw - INSET * 2, (cw - INSET * 2) / THUMB_ASPECT), 52 if VpxTheme.is_vr() else 40)
	column.add_child(frame)
	format_badge = _badge(&"AccentBadge")
	format_label = format_badge.get_child(0)
	_pin(format_badge, Vector2(BADGE_MARGIN, BADGE_MARGIN), false, false)
	res_badge = _badge(&"Badge")
	res_label = res_badge.get_child(0)
	_pin(res_badge, Vector2(-BADGE_MARGIN, BADGE_MARGIN), true, false)
	duration_badge = _badge(&"Badge")
	duration_label = duration_badge.get_child(0)
	VpxTheme.apply_tabular_numerals(duration_label)
	_pin(duration_badge, Vector2(-BADGE_MARGIN, -BADGE_BOTTOM), true, true)
	var info := _margin(10, 8, 8, 8)
	column.add_child(info)
	var rows := _vbox(4 if VpxTheme.is_vr() else 2)
	info.add_child(rows)
	var top := HBoxContainer.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	rows.add_child(top)
	title_label = _label(&"CardTitle")
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.max_lines_visible = 2
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.size_flags_horizontal = SIZE_EXPAND_FILL
	title_label.custom_minimum_size.y = _title_height()
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	top.add_child(title_label)
	star = _star()
	star.size_flags_vertical = SIZE_SHRINK_BEGIN
	top.add_child(star)
	meta_label = _label(&"CardMeta")
	meta_label.clip_text = true
	meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(meta_label)
	if not resized.is_connected(_fit_thumb):
		resized.connect(_fit_thumb)


static func _row_inset() -> int:
	return ROW_INSET if VpxTheme.is_vr() else ROW_INSET_DESKTOP


static func _row_thumb_size() -> Vector2:
	return ROW_THUMB if VpxTheme.is_vr() else ROW_THUMB_DESKTOP


static func _row_separation() -> int:
	return 16 if VpxTheme.is_vr() else 12


func _build_row() -> void:
	theme_type_variation = &"ListItem"
	custom_minimum_size = Vector2(0, height_for(0, Layout.ROW))
	size_flags_horizontal = SIZE_EXPAND_FILL
	var pad := _row_inset()
	row_inset = _margin(pad, pad, pad, pad)
	add_child(row_inset)
	row_box = HBoxContainer.new()
	row_box.mouse_filter = MOUSE_FILTER_IGNORE
	row_box.size_flags_vertical = SIZE_EXPAND_FILL
	row_box.add_theme_constant_override("separation", _row_separation())
	row_inset.add_child(row_box)
	if is_dir and cover.is_empty():
		row_folder_holder = CenterContainer.new()
		row_folder_holder.mouse_filter = MOUSE_FILTER_IGNORE
		row_folder_holder.custom_minimum_size = _row_thumb_size()
		row_folder_holder.size_flags_vertical = SIZE_SHRINK_CENTER
		var icon_sz := 36 if VpxTheme.is_vr() else 28
		row_folder_icon = _icon_rect(icon_name, icon_sz, VpxTheme.ACCENT_HOVER)
		row_folder_holder.add_child(row_folder_icon)
		row_box.add_child(row_folder_holder)
	else:
		frame = _thumb_frame(_row_thumb_size(), 30 if VpxTheme.is_vr() else 24)
		frame.size_flags_vertical = SIZE_SHRINK_CENTER
		row_box.add_child(frame)
	row_text = _vbox(4 if VpxTheme.is_vr() else 2)
	row_text.alignment = BoxContainer.ALIGNMENT_CENTER
	row_text.size_flags_horizontal = SIZE_EXPAND_FILL
	row_text.size_flags_vertical = SIZE_SHRINK_CENTER
	row_box.add_child(row_text)
	title_label = _label(&"Label")
	title_label.add_theme_font_size_override("font_size", VpxTheme.font_body())
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row_text.add_child(title_label)
	meta_label = _label(&"CardMeta")
	meta_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	meta_label.clip_text = true
	meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row_text.add_child(meta_label)
	res_badge = _badge(&"Badge", row_box)
	res_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	res_label = res_badge.get_child(0)
	side_label = _label(&"Caption")
	side_label.size_flags_vertical = SIZE_SHRINK_CENTER
	side_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	side_label.visible = false
	VpxTheme.apply_tabular_numerals(side_label)
	row_box.add_child(side_label)
	star = _star()
	star.size_flags_vertical = SIZE_SHRINK_CENTER
	row_box.add_child(star)


func _build_chip() -> void:
	theme_type_variation = &"ListItem"
	var cw := card_width()
	custom_minimum_size = Vector2(0, height_for(cw, Layout.CHIP))
	size_flags_horizontal = SIZE_EXPAND_FILL
	var pad_v := 10 if VpxTheme.is_vr() else 8
	var pad_l := 14 if VpxTheme.is_vr() else 12
	var pad_r := 8 if VpxTheme.is_vr() else 6
	chip_inset = _margin(pad_l, pad_v, pad_r, pad_v)
	add_child(chip_inset)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", VpxTheme.gap_inner())
	chip_inset.add_child(row)
	chip_icon = _icon_rect(icon_name, 26 if VpxTheme.is_vr() else 20, VpxTheme.ACCENT_HOVER)
	chip_icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(chip_icon)
	var text := _vbox(2)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_child(text)
	title_label = _label(&"Label")
	title_label.add_theme_font_size_override("font_size", VpxTheme.font_small())
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(title_label)
	if not context.is_empty():
		meta_label = _label(&"CardMeta")
		meta_label.add_theme_font_size_override("font_size", VpxTheme.font_caption())
		meta_label.clip_text = true
		meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		text.add_child(meta_label)
	star = _star()
	star.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(star)


func refresh() -> void:
	title_label.text = title
	star.set_pressed_no_signal(Library.is_favorite(path))
	star.visible = not plain
	_show_star()
	_refresh_rating_badge()
	if is_dir and cover.is_empty():
		if meta_label != null:
			meta_label.text = context
			_sync_meta()
		if side_label != null:
			side_label.text = ""
			side_label.visible = false
		return
	var media := media_path()
	var info: Dictionary = MediaInfo.info(media)
	var texture: Texture2D = MediaInfo.thumbnail(media)
	_apply_thumbnail(texture, media)
	var image := PanoramaFiles.is_image(media)
	var width := int(info.get("width", 0))
	var height := int(info.get("height", 0))
	var duration := float(info.get("duration", 0.0))
	var resume_at := float(Library.get_pref(media, "position", 0.0))
	var format := _format_text(media, info, image)
	var resolution := VPXPlayer.resolution_label(width, height) if width > 0 else ""
	var length := MediaInfo.duration_text(duration) if duration > 0.0 else ""
	if length.is_empty() and image and media.get_extension().to_lower() in PanoramaFiles.HDR_EXTENSIONS:
		length = media.get_extension().to_upper()
	var status := _status_text(media, duration, resume_at)
	if watched_badge != null:
		var listens := int(Library.get_pref(media, "listen_count", 0))
		var audio := listens > 0 or _is_audio(media)
		var count := listens if audio else int(Library.get_pref(media, "view_count", 0))
		watched_badge.visible = count > 0 and not image
		watched_label.text = "%d %s%s" % [count, "listen" if audio else "view", "" if count == 1 else "s"]
		watched_badge.tooltip_text = "%s — playback reached 90%% of the duration" % ("Listened" if audio else "Watched")
		_position_playing_badge()
	var quality := _quality_text(media)
	if is_dir and not single:
		format = "%d items" % cover_count
		resolution = ""
		length = ""
		status = ""
	if layout == Layout.CARD:
		_set_badge(format_badge, format_label, format)
		_set_badge(res_badge, res_label, "")
		_set_badge(duration_badge, duration_label, length)
		var parts := PackedStringArray()
		var detail := quality if not quality.is_empty() else resolution
		if not detail.is_empty():
			parts.append(detail)
		if not status.is_empty():
			parts.append(status)
		elif not context.is_empty():
			parts.append(context)
		else:
			var size_str := "Folder" if is_dir and not single else _size_text(media)
			if not size_str.is_empty():
				parts.append(size_str)
		meta_label.text = " · ".join(parts)
	else:
		if res_badge != null:
			_set_badge(res_badge, res_label, quality)
		var parts := PackedStringArray()
		for part in [context, format, resolution, status if not status.is_empty() else ("" if is_dir and not single else _size_text(media))]:
			if not part.is_empty():
				parts.append(part)
		if meta_label != null:
			meta_label.text = "  ·  ".join(parts)
			_sync_meta()
		if side_label != null:
			side_label.text = length
			side_label.visible = not length.is_empty()
	if progress != null:
		progress.visible = resume_at > 0.0 and duration > 0.0
		progress.value = clampf(resume_at / maxf(duration, 1.0), 0.0, 1.0)
	if info.has("failed") and thumb != null:
		placeholder.modulate = Color(VpxTheme.FAINT, 0.6)


func _sync_meta() -> void:
	if layout == Layout.ROW:
		meta_label.visible = not meta_label.text.is_empty()


func _quality_text(media: String) -> String:
	if not (media.begins_with("https://") or media.begins_with("http://")):
		return ""
	var source: Variant = online_quality if not online_quality.is_empty() else Library.get_pref(media, "radio_station", {})
	if not source is Dictionary:
		return ""
	var parts := PackedStringArray()
	var codec := str(source.get("codec", "")).strip_edges().to_upper()
	if codec not in ["", "UNKNOWN", "NULL", "<NULL>"]:
		parts.append(codec)
	var bitrate := int(source.get("bitrate", 0))
	if bitrate > 0:
		parts.append("%d kbps" % bitrate)
	return " · ".join(parts)


func _format_text(media: String, info: Dictionary, image: bool) -> String:
	if image and info.get("cube", false):
		return "360°"
	var saved: Variant = Library.get_pref(media, "format")
	var label := ""
	if saved is Dictionary:
		label = VPXPlayer.format_label(int(saved.get("projection", 0)), int(saved.get("stereo", 0)))
	else:
		var height := float(info.get("height", 0))
		var aspect := float(info.get("width", 0)) / height if height > 0.0 else 0.0
		var guess := VPXPlayer.guess_format(media, aspect, info.get("meta", {}))
		if guess["tagged"] or (image and guess["projection"] != Settings.ProjectionMode.FLAT):
			label = VPXPlayer.format_label(guess["projection"], guess["stereo"])
	var alpha: bool = VPXPlayer.tags_from_name(media)["alpha"] or int(Library.get_pref(media, VPXPlayer.ALPHA_PROBE_KEY, 0)) != 0
	if saved is Dictionary and int(saved.get("alpha_mask", 0)) != 0:
		alpha = true
	if alpha:
		label = "Passthrough" if label.is_empty() else label + "  α"
	return label


func _status_text(media: String, duration: float, resume_at: float) -> String:
	if resume_at > 0.0 and duration > 0.0:
		return "%s left" % MediaInfo.duration_text(maxf(duration - resume_at, 0.0))
	return ""


func _size_text(media: String) -> String:
	var bytes := MediaInfo.file_size(media)
	if bytes <= 0:
		return ""
	if bytes >= 1 << 30:
		return "%.1f GB" % (bytes / 1073741824.0)
	return "%.0f KB" % maxf(bytes / 1024.0, 1.0) if bytes < 1 << 20 else "%.1f MB" % (bytes / 1048576.0)


static func height_for(width: float, card_layout: Layout) -> float:
	match card_layout:
		Layout.ROW:
			return (ROW_HEIGHT if VpxTheme.is_vr() else ROW_HEIGHT_DESKTOP) * VpxTheme.text_size
		Layout.CHIP:
			return (CHIP_HEIGHT if VpxTheme.is_vr() else CHIP_HEIGHT_DESKTOP) * VpxTheme.text_size
	return _card_height(width)


static func _card_height(width: float) -> float:
	var effective_w := width if width > INSET * 2 else card_width()
	return roundf((effective_w - INSET * 2) / THUMB_ASPECT) + INSET * 2 + _info_height() * VpxTheme.text_size


func _fit_thumb() -> void:
	if frame == null:
		return
	var inner_w := maxf(size.x - INSET * 2, 1.0)
	var height := roundf(inner_w / THUMB_ASPECT)
	if not is_equal_approx(frame.custom_minimum_size.y, height):
		frame.custom_minimum_size = Vector2(0, height)
		custom_minimum_size.y = _card_height(size.x)
	_sync_thumb_material()


func _thumb_radius() -> int:
	if layout == Layout.CARD:
		return VpxTheme.radius_sm()
	return maxi(VpxTheme.radius_md() - _row_inset(), 4)


func set_thumbnail(texture: Texture2D) -> void:
	_apply_thumbnail(texture, media_path())


func _apply_thumbnail(texture: Texture2D, media: String) -> void:
	if thumb == null:
		return
	base_thumbnail = texture
	if not scrubbing_preview:
		thumb.texture = texture
	thumb.visible = thumb.texture != null
	if placeholder != null:
		placeholder.visible = thumb.texture == null
	if texture == null:
		return
	var tex_size := texture.get_size()
	var tex_aspect := tex_size.x / tex_size.y if tex_size.y > 0.0 else THUMB_ASPECT
	if _is_audio(media) or tex_aspect <= 1.05 or absf(tex_aspect - THUMB_ASPECT) > 0.35:
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_sync_thumb_material()


static func _media_icon(media: String) -> String:
	if PanoramaFiles.is_image(media):
		return "photo"
	if _is_audio(media):
		return "audio"
	return "film"


static func _is_audio(media: String) -> bool:
	return media.get_slice("?", 0).get_slice("#", 0).get_extension().to_lower() in VPXPlayer.AUDIO_EXTENSIONS


func _thumb_frame(frame_size: Vector2, icon_size: int) -> Control:
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size = frame_size
	thumb_bg = Panel.new()
	thumb_bg.mouse_filter = MOUSE_FILTER_IGNORE
	thumb_bg.clip_contents = true
	thumb_bg.add_theme_stylebox_override("panel", _thumb_bg_style(_thumb_radius()))
	thumb_bg.set_anchors_preset(PRESET_FULL_RECT)
	box.add_child(thumb_bg)
	var placeholder_icon := icon_name if icon_name != "folder" else "folder" if is_dir and not single else _media_icon(media_path())
	placeholder = _icon_rect(placeholder_icon, icon_size, VpxTheme.FAINT)
	placeholder.set_anchors_preset(PRESET_CENTER)
	placeholder.offset_left = -icon_size * 0.5
	placeholder.offset_top = -icon_size * 0.5
	placeholder.offset_right = icon_size * 0.5
	placeholder.offset_bottom = icon_size * 0.5
	thumb_bg.add_child(placeholder)
	thumb = TextureRect.new()
	thumb.mouse_filter = MOUSE_FILTER_IGNORE
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.set_anchors_preset(PRESET_FULL_RECT)
	thumb.resized.connect(_sync_thumb_material)
	thumb_bg.add_child(thumb)
	if layout == Layout.CARD:
		if _sheen_tex == null:
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
			g.colors = PackedColorArray([Color(0.88, 0.95, 1.0, 0.55), Color(0.88, 0.95, 1.0, 0.0), Color(0.88, 0.95, 1.0, 0.0)])
			_sheen_tex = GradientTexture2D.new()
			_sheen_tex.gradient = g
			_sheen_tex.fill_from = Vector2(0.0, 0.0)
			_sheen_tex.fill_to = Vector2(0.0, 1.0)
			_sheen_tex.width = 4
			_sheen_tex.height = 96
		hover_sheen = TextureRect.new()
		hover_sheen.mouse_filter = MOUSE_FILTER_IGNORE
		hover_sheen.texture = _sheen_tex
		hover_sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hover_sheen.stretch_mode = TextureRect.STRETCH_SCALE
		hover_sheen.set_anchors_preset(PRESET_FULL_RECT)
		hover_sheen.modulate.a = 0.0
		hover_sheen.visible = false
		thumb_bg.add_child(hover_sheen)
		scrub_bar = Panel.new()
		scrub_bar.mouse_filter = MOUSE_FILTER_IGNORE
		scrub_bar.set_anchors_preset(PRESET_BOTTOM_WIDE)
		scrub_bar.offset_left = 8
		scrub_bar.offset_right = -8
		scrub_bar.offset_top = -10
		scrub_bar.offset_bottom = -5
		scrub_bar.add_theme_stylebox_override("panel", VpxTheme.flat(Color(0.0, 0.0, 0.0, 0.6), 3, 0, 0))
		scrub_bar.visible = false
		thumb_bg.add_child(scrub_bar)
		scrub_fill = Panel.new()
		scrub_fill.mouse_filter = MOUSE_FILTER_IGNORE
		scrub_fill.anchor_left = 0.0
		scrub_fill.anchor_top = 0.0
		scrub_fill.anchor_bottom = 1.0
		scrub_fill.anchor_right = 0.0
		scrub_fill.add_theme_stylebox_override("panel", VpxTheme.flat(VpxTheme.ACCENT_HOVER, 3, 0, 0))
		scrub_bar.add_child(scrub_fill)
		scrub_badge = PanelContainer.new()
		scrub_badge.theme_type_variation = &"Badge"
		scrub_badge.mouse_filter = MOUSE_FILTER_IGNORE
		scrub_label = _label(&"BadgeLabel")
		VpxTheme.apply_tabular_numerals(scrub_label)
		scrub_badge.add_child(scrub_label)
		scrub_badge.visible = false
		box.add_child(scrub_badge)
		_pin(scrub_badge, Vector2(BADGE_MARGIN, -BADGE_BOTTOM), false, true)
	progress = ProgressBar.new()
	progress.theme_type_variation = &"ResumeBar"
	progress.mouse_filter = MOUSE_FILTER_IGNORE
	progress.show_percentage = false
	progress.max_value = 1.0
	progress.step = 0.0
	progress.set_anchors_preset(PRESET_BOTTOM_WIDE)
	progress.offset_top = -9
	progress.offset_left = 8
	progress.offset_right = -8
	progress.offset_bottom = -5
	progress.visible = false
	thumb_bg.add_child(progress)
	_sync_thumb_material()
	return box


func _badge(variation: StringName, parent: Control = null) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.theme_type_variation = variation
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	var label := _label(&"AccentBadgeLabel" if variation == &"AccentBadge" else &"BadgeLabel")
	badge.add_child(label)
	badge.visible = false
	(parent if parent != null else frame).add_child(badge)
	return badge


func _pin(control: Control, offset: Vector2, right: bool, bottom: bool) -> void:
	control.anchor_left = 1.0 if right else 0.0
	control.anchor_right = control.anchor_left
	control.anchor_top = 1.0 if bottom else 0.0
	control.anchor_bottom = control.anchor_top
	control.grow_horizontal = GROW_DIRECTION_BEGIN if right else GROW_DIRECTION_END
	control.grow_vertical = GROW_DIRECTION_BEGIN if bottom else GROW_DIRECTION_END
	control.offset_left = offset.x
	control.offset_right = offset.x
	control.offset_top = offset.y
	control.offset_bottom = offset.y


func _set_badge(badge: PanelContainer, label: Label, text: String) -> void:
	label.text = text
	badge.visible = not text.is_empty()


func _star() -> Button:
	var button := Button.new()
	button.theme_type_variation = &"FlatIcon"
	button.toggle_mode = true
	button.focus_mode = FOCUS_NONE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 0)
	_style_star(button)
	button.toggled.connect(func(on: bool) -> void:
		if guard.is_valid() and not guard.call():
			button.set_pressed_no_signal(not on)
			return
		Library.set_favorite(path, on)
		_show_star())
	return button


static func _thumb_bg_style(radius: int) -> StyleBoxFlat:
	if not _thumb_bg_styles.has(radius):
		_thumb_bg_styles[radius] = VpxTheme.flat(VpxTheme.SURFACE_0, radius, 0, 0)
	return _thumb_bg_styles[radius]


static func _shared_thumb_material(bounds: Vector2, radius: int, offset := Vector2.ZERO) -> ShaderMaterial:
	var key := "%d:%d:%d:%d:%d" % [maxi(roundi(bounds.x), 1), maxi(roundi(bounds.y), 1), roundi(offset.x), roundi(offset.y), radius]
	var mat: ShaderMaterial = _thumb_materials.get(key)
	if mat == null:
		if _thumb_materials.size() > 64:
			_thumb_materials.clear()
		mat = ShaderMaterial.new()
		mat.shader = RoundedArtworkShader
		mat.set_shader_parameter("bounds", Vector2(maxi(roundi(bounds.x), 1), maxi(roundi(bounds.y), 1)))
		mat.set_shader_parameter("rect_offset", offset)
		mat.set_shader_parameter("corner_radius", float(radius))
		mat.set_shader_parameter("zoom", 1.0)
		_thumb_materials[key] = mat
	return mat


func _sync_thumb_material(zoom := -1.0) -> void:
	if thumb == null:
		return
	var full_bounds := thumb.size
	if full_bounds.x < 1.0 or full_bounds.y < 1.0:
		full_bounds = frame.custom_minimum_size if frame != null and frame.custom_minimum_size.x >= 1.0 else Vector2(card_width() - INSET * 2, (card_width() - INSET * 2) / THUMB_ASPECT)
	var radius := _thumb_radius()
	if hover_sheen != null:
		var sheen_mat := _shared_thumb_material(full_bounds, radius)
		if hover_sheen.material != sheen_mat:
			hover_sheen.material = sheen_mat
	var bounds := full_bounds
	var offset := Vector2.ZERO
	if thumb.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and thumb.texture != null:
		var tex_size := thumb.texture.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var drawn := tex_size * minf(full_bounds.x / tex_size.x, full_bounds.y / tex_size.y)
			offset = (full_bounds - drawn) * 0.5
			bounds = drawn
	var effective_zoom := zoom if zoom > 0.0 else lerpf(1.0, HOVER_ZOOM, hover_amount)
	if is_equal_approx(effective_zoom, 1.0):
		var shared := _shared_thumb_material(bounds, radius, offset)
		if thumb.material != shared:
			thumb.material = shared
		return
	if _hover_thumb_mat == null:
		_hover_thumb_mat = ShaderMaterial.new()
		_hover_thumb_mat.shader = RoundedArtworkShader
	_hover_thumb_mat.set_shader_parameter("bounds", bounds)
	_hover_thumb_mat.set_shader_parameter("rect_offset", offset)
	_hover_thumb_mat.set_shader_parameter("corner_radius", float(radius))
	_hover_thumb_mat.set_shader_parameter("zoom", effective_zoom)
	if thumb.material != _hover_thumb_mat:
		thumb.material = _hover_thumb_mat


func _style_star(button: Button) -> void:
	var hit := VpxTheme.min_hit()
	var radius := VpxTheme.radius_sm()
	var key := "%d:%d:%s" % [int(VpxTheme.profile), radius, VpxTheme.ACCENT.to_html(false)]
	if _star_style_key != key:
		_star_style_key = key
		var hover_pressed := VpxTheme.accent_flat(radius, 0, 0, &"soft")
		hover_pressed.border_color = VpxTheme.ACCENT_HOVER
		hover_pressed.set_border_width_all(3)
		_star_styles = {
			"normal": VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0),
			"hover": VpxTheme.hover(VpxTheme.RAISED, radius, 0, 0),
			"pressed": VpxTheme.accent_flat(radius, 0, 0, &"soft"),
			"hover_pressed": hover_pressed,
		}
	button.custom_minimum_size = Vector2(hit, hit)
	button.add_theme_constant_override("icon_max_width", 24 if VpxTheme.is_vr() else 20)
	button.add_theme_stylebox_override("normal", _star_styles["normal"])
	button.add_theme_stylebox_override("hover", _star_styles["hover"])
	button.add_theme_stylebox_override("pressed", _star_styles["pressed"])
	button.add_theme_stylebox_override("hover_pressed", _star_styles["hover_pressed"])


func _refresh_rating_badge() -> void:
	if rating_badge == null:
		return
	var target := path if is_dir and not single else media_path()
	if target.is_empty():
		target = path
	var r := 0 if plain or target.is_empty() else Library.rating(target)
	rating_badge.visible = r > 0
	if r > 0:
		rating_badge.text = "★ %d" % r
		Tooltips.set_text(rating_badge, "Rated %s (%d / 5) · Click to change rating" % [Library.rating_stars(r), r])


func _show_star() -> void:
	var icon_sz := 24 if VpxTheme.is_vr() else 20
	star.icon = VpxTheme.icon("star" if star.button_pressed else "star_outline", icon_sz)
	Tooltips.set_text(star, "Remove from favourites" if star.button_pressed else "Add to favourites")
	var color := VpxTheme.FAVORITE if star.button_pressed else VpxTheme.FAINT
	for role in ["icon_normal_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		star.add_theme_color_override(role, color)
	star.add_theme_color_override("icon_hover_color", VpxTheme.FAVORITE)


func _icon_rect(name: String, icon_size: int, color: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	rect.texture = VpxTheme.icon(name, icon_size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(icon_size, icon_size)
	rect.modulate = color
	return rect


func _label(variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label


func _vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


func _margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	return margin


func apply_text_size() -> void:
	var cw := card_width()
	if layout == Layout.CARD:
		custom_minimum_size = Vector2(0, height_for(size.x if size.x > 0.0 else cw, layout))
		if title_label != null:
			title_label.custom_minimum_size.y = _title_height()
		_position_playing_badge()
	else:
		custom_minimum_size.y = height_for(size.x, layout)


func refresh_profile() -> void:
	var hit := VpxTheme.min_hit()
	if star != null:
		_style_star(star)
		_show_star()
	if thumb_bg != null:
		thumb_bg.add_theme_stylebox_override("panel", _thumb_bg_style(_thumb_radius()))
	_sync_thumb_material()
	if playing_badge != null:
		playing_badge.custom_minimum_size = Vector2(hit, hit)
		playing_badge.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SCRIM, VpxTheme.ACCENT, 1, VpxTheme.radius_sm(), 0, 0))
		_position_playing_badge()
	if layout == Layout.ROW and title_label != null:
		if row_inset != null:
			var pad := _row_inset()
			for side in ["left", "top", "right", "bottom"]:
				row_inset.add_theme_constant_override("margin_" + side, pad)
		if row_box != null:
			row_box.add_theme_constant_override("separation", _row_separation())
		if row_text != null:
			row_text.add_theme_constant_override("separation", 4 if VpxTheme.is_vr() else 2)
		if frame != null:
			frame.custom_minimum_size = _row_thumb_size()
		if row_folder_holder != null:
			row_folder_holder.custom_minimum_size = _row_thumb_size()
		if row_folder_icon != null:
			var icon_sz := 36 if VpxTheme.is_vr() else 28
			row_folder_icon.texture = VpxTheme.icon(icon_name, icon_sz)
			row_folder_icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
		title_label.add_theme_font_size_override("font_size", VpxTheme.font_body())
	elif layout == Layout.CHIP and title_label != null:
		if chip_inset != null:
			var pad_v := 10 if VpxTheme.is_vr() else 8
			var pad_l := 14 if VpxTheme.is_vr() else 12
			var pad_r := 8 if VpxTheme.is_vr() else 6
			chip_inset.add_theme_constant_override("margin_left", pad_l)
			chip_inset.add_theme_constant_override("margin_top", pad_v)
			chip_inset.add_theme_constant_override("margin_right", pad_r)
			chip_inset.add_theme_constant_override("margin_bottom", pad_v)
		if chip_icon != null:
			var icon_sz := 26 if VpxTheme.is_vr() else 20
			chip_icon.texture = VpxTheme.icon(icon_name, icon_sz)
			chip_icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
		title_label.add_theme_font_size_override("font_size", VpxTheme.font_small())
		if meta_label != null:
			meta_label.add_theme_font_size_override("font_size", VpxTheme.font_caption())
	apply_text_size()
	if layout == Layout.CARD:
		_fit_thumb()
