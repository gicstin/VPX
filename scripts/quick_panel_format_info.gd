extends PanelContainer

const FormatInspector := preload("res://scripts/format_inspector.gd")

var player: VPXPlayer
var file_label: Label
var file_icon: TextureRect
var name_badge: Label
var tag_row: HFlowContainer
var detected_badge: Label
var reason_label: Label
var status_badge: Label
var apply_button: Button
var last_info: Dictionary = {}
var _dirty := true


func setup(target_player: VPXPlayer) -> void:
	player = target_player


func _ready() -> void:
	theme_type_variation = &"SectionCard"
	size_flags_horizontal = SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", VpxTheme.gap_tight())
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(body)

	var file_row := HBoxContainer.new()
	file_row.add_theme_constant_override("separation", 8)
	file_row.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(file_row)

	file_icon = TextureRect.new()
	file_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	file_icon.custom_minimum_size = Vector2(20, 20)
	file_icon.modulate = VpxTheme.MUTED
	file_row.add_child(file_icon)

	file_label = Label.new()
	file_label.size_flags_horizontal = SIZE_EXPAND_FILL
	file_label.clip_text = true
	file_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_apply_font_size(file_label, VpxTheme.font_small())
	file_label.mouse_filter = MOUSE_FILTER_PASS
	file_row.add_child(file_label)

	var row_a := HFlowContainer.new()
	row_a.add_theme_constant_override("h_separation", 8)
	row_a.add_theme_constant_override("v_separation", 4)
	row_a.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(row_a)

	var key_a := Label.new()
	key_a.text = "Filename:"
	key_a.theme_type_variation = &"Hint"
	key_a.custom_minimum_size.x = 96
	key_a.size_flags_vertical = SIZE_SHRINK_CENTER
	row_a.add_child(key_a)

	name_badge = _pill(row_a)
	tag_row = HFlowContainer.new()
	tag_row.add_theme_constant_override("h_separation", 4)
	tag_row.add_theme_constant_override("v_separation", 4)
	tag_row.size_flags_horizontal = SIZE_EXPAND_FILL
	tag_row.size_flags_vertical = SIZE_SHRINK_CENTER
	row_a.add_child(tag_row)

	var row_b := HFlowContainer.new()
	row_b.add_theme_constant_override("h_separation", 8)
	row_b.add_theme_constant_override("v_separation", 4)
	row_b.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(row_b)

	var key_b := Label.new()
	key_b.text = "VPX thinks:"
	key_b.theme_type_variation = &"Hint"
	key_b.custom_minimum_size.x = 96
	key_b.size_flags_vertical = SIZE_SHRINK_CENTER
	row_b.add_child(key_b)

	detected_badge = _pill(row_b)

	reason_label = Label.new()
	reason_label.theme_type_variation = &"Hint"
	reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason_label.size_flags_horizontal = SIZE_EXPAND_FILL
	reason_label.size_flags_vertical = SIZE_SHRINK_CENTER
	row_b.add_child(reason_label)

	var footer := HFlowContainer.new()
	footer.add_theme_constant_override("h_separation", 8)
	footer.add_theme_constant_override("v_separation", 6)
	footer.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(footer)

	status_badge = _pill(footer)

	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	footer.add_child(spacer)

	apply_button = Button.new()
	apply_button.text = "Apply detected"
	apply_button.focus_mode = FOCUS_NONE
	apply_button.size_flags_vertical = SIZE_SHRINK_CENTER
	apply_button.custom_minimum_size.y = 40 if VpxTheme.is_vr() else 32
	Tooltips.set_text(apply_button, "Switch to the format VPX detected automatically")
	apply_button.pressed.connect(_apply_detected)
	_style_apply_button()
	footer.add_child(apply_button)

	if player != null:
		player.opened.connect(_on_media_opened)
	Settings.changed.connect(refresh)
	MediaInfo.updated.connect(_on_info_updated)
	refresh()


func _exit_tree() -> void:
	if is_instance_valid(player) and player.opened.is_connected(_on_media_opened):
		player.opened.disconnect(_on_media_opened)
	if Settings.changed.is_connected(refresh):
		Settings.changed.disconnect(refresh)
	if MediaInfo.updated.is_connected(_on_info_updated):
		MediaInfo.updated.disconnect(_on_info_updated)


func _on_media_opened(_path: String) -> void:
	refresh()


func _on_info_updated(path: String) -> void:
	if is_instance_valid(player) and path == player.current_path:
		refresh()


func _apply_font_size(control: Control, font_size: int) -> void:
	control.set_meta("vpx_font_font_size", font_size)
	control.add_theme_font_size_override("font_size", roundi(float(font_size) * VpxTheme.text_size))


func _pill(parent: Control) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color(VpxTheme.SURFACE_2, 0.95)
	box.border_color = VpxTheme.RIM_BORDER
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", box)
	var lbl := Label.new()
	_apply_font_size(lbl, VpxTheme.font_caption())
	lbl.set_meta("_pill_box", box)
	panel.add_child(lbl)
	parent.add_child(panel)
	return lbl


func _style_pill(lbl: Label, fg: Color, bg_tint: Color) -> void:
	lbl.add_theme_color_override("font_color", fg)
	var box := lbl.get_meta("_pill_box") as StyleBoxFlat
	if box != null:
		box.bg_color = Color(bg_tint, 0.2)
		box.border_color = Color(bg_tint, 0.48)


func _rebuild_tag_chips(tags: Array) -> void:
	for child in tag_row.get_children():
		tag_row.remove_child(child)
		child.queue_free()
	for raw_tag in tags:
		var lbl := _pill(tag_row)
		lbl.text = str(raw_tag)
		_style_pill(lbl, VpxTheme.TEXT, VpxTheme.SURFACE_3)
	tag_row.visible = not tags.is_empty()


func _apply_detected() -> void:
	if last_info.is_empty():
		return
	var was_detecting := Settings.detecting
	Settings.detecting = true
	if not Settings.format_path.is_empty():
		Library.erase_pref(Settings.format_path, "format")
	Settings.apply("projection", int(last_info["detected_proj"]))
	Settings.apply("stereo", int(last_info["detected_stereo"]))
	Settings.apply("swap_eyes", bool(last_info["detected_swap"]))
	Settings.apply("fisheye_fov", float(last_info["detected_fov"]))
	Settings.apply("equirect_fov", float(last_info["detected_equirect_fov"]))
	Settings.apply("alpha_mask", int(last_info["detected_alpha"]))
	Settings.detecting = was_detecting
	Settings.changed.emit()


func _style_apply_button() -> void:
	if apply_button == null:
		return
	var r := VpxTheme.radius_sm()
	var mh := 14 if VpxTheme.is_vr() else 12
	var mv := 6 if VpxTheme.is_vr() else 4
	apply_button.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.16), Color(VpxTheme.ACCENT, 0.65), 1, r, mh, mv))
	apply_button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.26), VpxTheme.ACCENT_HOVER, 1, r, mh, mv))
	apply_button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.34), VpxTheme.ACCENT_HOVER, 1, r, mh, mv))
	apply_button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.34), VpxTheme.ACCENT_HOVER, 1, r, mh, mv))
	apply_button.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.6), VpxTheme.RIM_BORDER, 1, r, mh, mv))
	apply_button.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER)
	apply_button.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
	apply_button.add_theme_color_override("font_pressed_color", VpxTheme.TEXT)
	apply_button.add_theme_color_override("font_hover_pressed_color", VpxTheme.TEXT)
	apply_button.add_theme_color_override("font_disabled_color", VpxTheme.FAINT)
	_apply_font_size(apply_button, VpxTheme.font_caption())


func refresh_profile() -> void:
	if apply_button != null:
		apply_button.custom_minimum_size.y = 40 if VpxTheme.is_vr() else 32
		_style_apply_button()
	if file_label != null:
		_apply_font_size(file_label, VpxTheme.font_small())
	var caption_size := VpxTheme.font_caption()
	for badge in [name_badge, detected_badge, status_badge]:
		if badge != null:
			_apply_font_size(badge, caption_size)
	if tag_row != null:
		for panel in tag_row.get_children():
			for child in panel.get_children():
				if child is Label:
					_apply_font_size(child, caption_size)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _dirty and is_visible_in_tree():
		refresh()


func refresh() -> void:
	if file_label == null:
		return
	if not is_visible_in_tree():
		_dirty = true
		return
	_dirty = false
	_style_apply_button()
	var path := player.current_path if player != null else ""
	if path.is_empty():
		file_label.text = "No media open"
		file_label.tooltip_text = ""
		file_icon.texture = VpxTheme.icon("film", 18)
		name_badge.text = "—"
		detected_badge.text = "—"
		reason_label.text = ""
		status_badge.text = "Idle"
		_style_pill(name_badge, VpxTheme.MUTED, VpxTheme.SURFACE_3)
		_style_pill(detected_badge, VpxTheme.MUTED, VpxTheme.SURFACE_3)
		_style_pill(status_badge, VpxTheme.MUTED, VpxTheme.SURFACE_3)
		_rebuild_tag_chips([])
		apply_button.disabled = true
		last_info = {}
		return
	var is_img := player.is_image()
	var is_audio: bool = not is_img and (bool(player.stream_metadata.get("audio_only", false)) or player._audio_only_playing())
	var cube_img: bool = is_img and int(player.image_info.get("layout", -1)) == VPXPanorama.LAYOUT_CUBE
	var probe := int(Library.get_pref(path, VPXPlayer.ALPHA_PROBE_KEY, Settings.AlphaMask.NONE))
	var saved: Variant = Library.get_pref(path, "format")
	var info := FormatInspector.inspect(
		path,
		player.aspect_ratio(),
		player.stream_metadata,
		player.source_title,
		probe,
		saved,
		Settings.projection,
		Settings.stereo,
		Settings.alpha_mask,
		Settings.fisheye_fov,
		is_img,
		cube_img,
		is_audio,
		1 if Settings.swap_eyes else 0,
		Settings.equirect_fov,
		player.detected_content_format
	)
	last_info = info
	file_label.text = path.get_file()
	file_label.tooltip_text = path
	var icon_name := "audio" if is_audio else ("photo" if is_img else "film")
	file_icon.texture = VpxTheme.icon(icon_name, 18)

	name_badge.text = str(info["filename_label"])
	var conflict := bool(info["filename_conflict"])
	var tags: Array = info["filename_tags"]
	if conflict:
		_style_pill(name_badge, VpxTheme.WARNING, VpxTheme.WARNING)
	elif tags.is_empty():
		_style_pill(name_badge, VpxTheme.MUTED, VpxTheme.SURFACE_3)
	else:
		_style_pill(name_badge, VpxTheme.ACCENT, VpxTheme.ACCENT)
	_rebuild_tag_chips(tags)

	detected_badge.text = str(info["detected_label"])
	_style_pill(detected_badge, VpxTheme.SUCCESS if not bool(info["differs"]) else VpxTheme.ACCENT, VpxTheme.SUCCESS if not bool(info["differs"]) else VpxTheme.ACCENT)
	reason_label.text = str(info["detected_reason"])

	status_badge.text = str(info["status_text"])
	var kind := str(info["status_kind"])
	if kind == "match":
		_style_pill(status_badge, VpxTheme.SUCCESS, VpxTheme.SUCCESS)
	elif kind == "saved_override":
		_style_pill(status_badge, VpxTheme.WARNING, VpxTheme.WARNING)
	else:
		_style_pill(status_badge, VpxTheme.ACCENT, VpxTheme.ACCENT)
	var analyzing := str(info.get("detected_reason", "")) == "Analyzing picture…"
	apply_button.disabled = analyzing or not bool(info["differs"])
