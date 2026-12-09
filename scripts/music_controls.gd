extends Control

signal collapsed_changed

const WIDTH := 640.0
const PREVIEW_SIZE := 128.0
const IDLE_OPACITY := 0.3
const OPACITY_RATE := 14.0

var player: VPXPlayer
var ui: Control
var fade_group: CanvasGroup
var panel: PanelContainer
var album_glow: TextureRect
var album_glow_tex: GradientTexture2D
var album_glow_color := Color(0, 0, 0, 0)
var rows: VBoxContainer
var header: HBoxContainer
var metadata: VBoxContainer
var controls: HBoxContainer
var cover_button: Button
var preview_button: Button
var preview_image: TextureRect
var preview_path := ""
var volume_button: Button
var volume_row: HBoxContainer
var volume_slider: HSlider
var volume_label: Label
var mute_button: Button
var collapsed := false
var title_label: Label
var time_label: Label
var details_label: Label
var cover_image: TextureRect
var progress: HSlider
var spectrum_frame: PanelContainer
var spectrum_view: TextureRect
var immersive_button: Button
var close_image_button: Button
var previous_style_button: Button
var next_style_button: Button
var prev_track_button: Button
var next_track_button: Button
var scene_picker: Dropdown
var quick_mix: HBoxContainer
var play_button: Button
var favorite_button: Button
var rate_button: Button
var back_button: Button
var forward_button: Button
var seeking := false
var refreshing := false
var grabbed := false
var adjusting_volume := false
var favorite_state := -1
var rating_state := -1


func _init() -> void:
	theme = VpxTheme.build()
	fade_group = CanvasGroup.new()
	fade_group.self_modulate.a = IDLE_OPACITY
	add_child(fade_group)
	panel = PanelContainer.new()
	panel.theme = theme
	fade_group.add_child(panel)
	theme_changed.connect(func() -> void: panel.theme = theme)
	panel.minimum_size_changed.connect(update_minimum_size)
	resized.connect(func() -> void: panel.size = size)
	var glow_grad := Gradient.new()
	glow_grad.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.24), Color(1.0, 1.0, 1.0, 0.0)])
	album_glow_tex = GradientTexture2D.new()
	album_glow_tex.gradient = glow_grad
	album_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	album_glow_tex.fill_from = Vector2(0.18, 0.12)
	album_glow_tex.fill_to = Vector2(0.95, 0.85)
	album_glow_tex.width = 64
	album_glow_tex.height = 64
	album_glow = TextureRect.new()
	album_glow.texture = album_glow_tex
	album_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	album_glow.stretch_mode = TextureRect.STRETCH_SCALE
	album_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	album_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	album_glow.modulate = Color(VpxTheme.ACCENT, 0.45)
	_apply_rounded_mask(album_glow, VpxTheme.radius_sm())
	panel.add_child(album_glow)
	rows = VBoxContainer.new()
	panel.add_child(rows)
	header = HBoxContainer.new()
	rows.add_child(header)
	cover_button = _icon_button(header, "audio", func() -> void: set_collapsed(true), _cover_icon_size())
	Tooltips.set_text(cover_button, "Collapse music player")
	cover_image = _artwork_image(cover_button, VpxTheme.radius_sm())
	metadata = VBoxContainer.new()
	metadata.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metadata.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(metadata)
	title_label = Label.new()
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	metadata.add_child(title_label)
	time_label = Label.new()
	time_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	metadata.add_child(time_label)
	details_label = Label.new()
	details_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	rows.add_child(details_label)
	immersive_button = _icon_button(header, "format", Callable())
	immersive_button.toggle_mode = true
	close_image_button = _icon_button(header, "close", func() -> void: player.close_image())
	Tooltips.set_text(close_image_button, "Close the photo and keep playing music")
	favorite_button = _favorite_button(header)
	rate_button = _rate_button(header)
	volume_button = _icon_button(header, "volume", func() -> void: volume_row.visible = not volume_row.visible)
	volume_button.toggle_mode = true
	volume_row = HBoxContainer.new()
	volume_row.visible = false
	rows.add_child(volume_row)
	mute_button = _icon_button(volume_row, "volume", _toggle_mute)
	mute_button.toggle_mode = true
	volume_slider = HSlider.new()
	volume_slider.focus_mode = Control.FOCUS_NONE
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_slider.max_value = 100
	volume_slider.step = 1
	volume_slider.scrollable = false
	Tooltips.set_text(volume_slider, "Music volume")
	volume_slider.drag_started.connect(func() -> void: adjusting_volume = true)
	volume_slider.drag_ended.connect(func(_changed: bool) -> void: adjusting_volume = false)
	volume_slider.value_changed.connect(func(value: float) -> void:
		Settings.apply("volume", int(value))
		if value > 0 and Settings.muted:
			Settings.apply("muted", false))
	volume_row.add_child(volume_slider)
	volume_label = Label.new()
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	volume_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	volume_row.add_child(volume_label)
	for control: Control in [volume_button, mute_button, volume_slider, volume_label]:
		control.mouse_filter = Control.MOUSE_FILTER_STOP
		control.gui_input.connect(_on_volume_nudge_input)
	spectrum_frame = PanelContainer.new()
	spectrum_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(spectrum_frame)
	spectrum_view = TextureRect.new()
	spectrum_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spectrum_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spectrum_view.stretch_mode = TextureRect.STRETCH_SCALE
	spectrum_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_rounded_mask(spectrum_view, VpxTheme.radius_sm())
	spectrum_frame.add_child(spectrum_view)
	progress = HSlider.new()
	progress.step = 0.1
	progress.focus_mode = Control.FOCUS_NONE
	Tooltips.set_text(progress, "Seek music")
	progress.drag_started.connect(func() -> void: seeking = true)
	progress.drag_ended.connect(func(_changed: bool) -> void: seeking = false)
	progress.value_changed.connect(func(value: float) -> void:
		if not refreshing and player != null:
			player.seek_to(value))
	rows.add_child(progress)
	controls = HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(controls)
	previous_style_button = _icon_button(controls, "chevron_left", func() -> void: _cycle_style(-1))
	Tooltips.set_text(previous_style_button, "Previous immersive visualizer style")
	previous_style_button.visible = false
	prev_track_button = _icon_button(controls, "prev", func() -> void: track(-1))
	Tooltips.set_text(prev_track_button, "Previous music track")
	back_button = _icon_button(controls, "back", func() -> void: player.seek_relative(-10.0))
	Tooltips.set_text(back_button, "Music back 10 seconds")
	play_button = _icon_button(controls, "play", func() -> void: player.toggle_pause(), _play_icon_size())
	play_button.theme_type_variation = &"PlayButton"
	forward_button = _icon_button(controls, "forward", func() -> void: player.seek_relative(10.0))
	Tooltips.set_text(forward_button, "Music forward 10 seconds")
	next_track_button = _icon_button(controls, "next", func() -> void: track(1))
	Tooltips.set_text(next_track_button, "Next music track")
	next_style_button = _icon_button(controls, "chevron_right", func() -> void: _cycle_style(1))
	Tooltips.set_text(next_style_button, "Next immersive visualizer style")
	next_style_button.visible = false
	quick_mix = preload("res://scripts/visualizer_mix.gd").new()
	quick_mix.activate_overlay = true
	quick_mix.visible = false
	rows.add_child(quick_mix)
	scene_picker = preload("res://scripts/visualizer_picker.gd").new()
	scene_picker.scene_selected.connect(func() -> void: player.enter_immersive_music())
	scene_picker.external_button = immersive_button
	scene_picker.setting = &"visualizer_preset"
	scene_picker.options = PackedStringArray(Settings.VISUALIZER_PRESETS)
	rows.add_child(scene_picker)
	preview_button = _icon_button(panel, "audio", func() -> void: set_collapsed(false), _cover_icon_size())
	preview_button.visible = false
	preview_image = _artwork_image(preview_button, _outer_radius())
	refresh_profile()


func _panel_width() -> float:
	return WIDTH if VpxTheme.is_vr() else 520.0


func _preview_size() -> float:
	return PREVIEW_SIZE if VpxTheme.is_vr() else 96.0


func _cover_size() -> int:
	return 76 if VpxTheme.is_vr() else 58


func _cover_icon_size() -> int:
	return 36 if VpxTheme.is_vr() else 28


func _play_size() -> int:
	return 72 if VpxTheme.is_vr() else 52


func _play_icon_size() -> int:
	return 34 if VpxTheme.is_vr() else 24


func _spectrum_height() -> int:
	return 72 if VpxTheme.is_vr() else 56


func _outer_radius() -> int:
	return VpxTheme.concentric(VpxTheme.radius_sm(), VpxTheme.island_padding())


func _panel_style(is_collapsed: bool) -> StyleBoxFlat:
	var pad := 0 if is_collapsed else VpxTheme.island_padding()
	var glow_accent := album_glow_color if album_glow_color.a > 0.5 else VpxTheme.ACCENT
	var border := VpxTheme.RIM_BORDER.lerp(Color(glow_accent.r, glow_accent.g, glow_accent.b, 0.34), 0.32)
	var box := VpxTheme.outlined(Color(VpxTheme.SURFACE_1, VpxTheme.OVERLAY_ALPHA), border, 1, _outer_radius(), pad, pad)
	box.shadow_color = VpxTheme.SHADOW
	box.shadow_size = 18
	return box


func _apply_label_font(label: Label, font_size: int) -> void:
	label.set_meta("vpx_font_font_size", font_size)
	label.add_theme_font_size_override("font_size", roundi(float(font_size) * VpxTheme.text_size))


func refresh_profile() -> void:
	var inner_r := VpxTheme.radius_sm()
	var outer_r := _outer_radius()
	var hit := VpxTheme.min_hit()
	var icon_sz := VpxTheme.icon_size()
	var slider_h := 36 if VpxTheme.is_vr() else 28
	panel.add_theme_stylebox_override("panel", _panel_style(collapsed))
	rows.add_theme_constant_override("separation", VpxTheme.gap_inner())
	header.add_theme_constant_override("separation", VpxTheme.gap_inner())
	metadata.add_theme_constant_override("separation", maxi(2, VpxTheme.gap_tight() / 2))
	volume_row.add_theme_constant_override("separation", VpxTheme.gap_inner())
	controls.add_theme_constant_override("separation", VpxTheme.gap_tight())
	_apply_label_font(title_label, VpxTheme.font_body())
	_apply_label_font(details_label, VpxTheme.font_small())
	_apply_label_font(time_label, VpxTheme.font_small())
	_apply_label_font(volume_label, VpxTheme.font_small())
	VpxTheme.apply_tabular_numerals(time_label)
	VpxTheme.apply_tabular_numerals(volume_label)
	volume_label.custom_minimum_size.x = 64 if VpxTheme.is_vr() else 52
	volume_slider.custom_minimum_size.y = slider_h
	progress.custom_minimum_size.y = slider_h
	spectrum_frame.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SURFACE_0, VpxTheme.RIM_BORDER, 1, inner_r, 0, 0))
	spectrum_view.custom_minimum_size.y = _spectrum_height()
	(spectrum_view.material as ShaderMaterial).set_shader_parameter("corner_radius", float(inner_r))
	(album_glow.material as ShaderMaterial).set_shader_parameter("corner_radius", float(inner_r))
	cover_button.custom_minimum_size = Vector2.ONE * _cover_size()
	cover_button.add_theme_constant_override("icon_max_width", _cover_icon_size())
	cover_button.add_theme_stylebox_override("normal", VpxTheme.outlined(VpxTheme.SURFACE_2, VpxTheme.RIM_BORDER, 1, inner_r, 0, 0))
	cover_button.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.ACCENT_HOVER, 2, inner_r, 0, 0))
	cover_button.add_theme_stylebox_override("pressed", VpxTheme.outlined(VpxTheme.ACCENT_SOFT, VpxTheme.ACCENT, 2, inner_r, 0, 0))
	cover_button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(VpxTheme.ACCENT_SOFT, VpxTheme.ACCENT_HOVER, 2, inner_r, 0, 0))
	cover_button.add_theme_stylebox_override("disabled", VpxTheme.outlined(VpxTheme.SURFACE_1, VpxTheme.RIM_BORDER, 1, inner_r, 0, 0))
	(cover_image.material as ShaderMaterial).set_shader_parameter("corner_radius", float(inner_r))
	preview_button.custom_minimum_size = Vector2.ONE * _preview_size()
	preview_button.add_theme_constant_override("icon_max_width", _cover_icon_size())
	preview_button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, outer_r, 0, 0))
	preview_button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(1.0, 1.0, 1.0, 0.06), VpxTheme.ACCENT_HOVER, 2, outer_r, 0, 0))
	preview_button.add_theme_stylebox_override("pressed", VpxTheme.outlined(VpxTheme.ACCENT_SOFT, VpxTheme.ACCENT, 2, outer_r, 0, 0))
	preview_button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(VpxTheme.ACCENT_SOFT, VpxTheme.ACCENT_HOVER, 2, outer_r, 0, 0))
	preview_button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, outer_r, 0, 0))
	(preview_image.material as ShaderMaterial).set_shader_parameter("corner_radius", float(outer_r))
	var hit_vec := Vector2(hit, hit)
	for button: Button in [immersive_button, close_image_button, favorite_button, volume_button, mute_button, previous_style_button, prev_track_button, back_button, forward_button, next_track_button, next_style_button]:
		button.custom_minimum_size = hit_vec
		button.add_theme_constant_override("icon_max_width", icon_sz)
	immersive_button.icon = VpxTheme.icon("format", icon_sz)
	close_image_button.icon = VpxTheme.icon("close", icon_sz)
	prev_track_button.icon = VpxTheme.icon("prev", icon_sz)
	back_button.icon = VpxTheme.icon("back", icon_sz)
	forward_button.icon = VpxTheme.icon("forward", icon_sz)
	next_track_button.icon = VpxTheme.icon("next", icon_sz)
	play_button.custom_minimum_size = Vector2.ONE * _play_size()
	play_button.add_theme_constant_override("icon_max_width", _play_icon_size())
	favorite_state = -1
	rating_state = -1
	if rate_button != null:
		rate_button.custom_minimum_size = Vector2(hit + 6, hit)
		rate_button.add_theme_font_size_override("font_size", VpxTheme.font_small() if VpxTheme.is_vr() else VpxTheme.font_caption())
	if quick_mix != null and quick_mix.has_method("refresh_profile"):
		quick_mix.call("refresh_profile")
	if scene_picker != null and scene_picker.has_method("refresh_profile"):
		scene_picker.call("refresh_profile")
	custom_minimum_size = Vector2.ONE * _preview_size() if collapsed else Vector2(_panel_width(), 0.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		adjusting_volume = false
		return
	var hovered := get_viewport().gui_get_hovered_control()
	var active: bool = grabbed or seeking or adjusting_volume or scene_picker.menu.visible or (hovered != null and (hovered == self or is_ancestor_of(hovered)))
	var target := 1.0 if active else IDLE_OPACITY
	fade_group.self_modulate.a = lerpf(fade_group.self_modulate.a, target, 1.0 - exp(-delta * OPACITY_RATE))
	if absf(fade_group.self_modulate.a - target) < 0.004:
		fade_group.self_modulate.a = target


func _get_minimum_size() -> Vector2:
	return panel.get_combined_minimum_size() if panel != null else Vector2.ZERO


func wanted_size() -> Vector2:
	if collapsed:
		return Vector2.ONE * _preview_size()
	var width := _panel_width()
	custom_minimum_size = Vector2(width, 0.0)
	return Vector2(width, get_combined_minimum_size().y)


func refresh() -> void:
	title_label.text = ui.music_label() if ui != null and ui.has_method("music_label") else music_path().get_file().get_basename()
	var radio_active := player.radio.path == music_path()
	var details := PackedStringArray()
	if radio_active:
		if not str(player.radio.metadata.get("title", "")).is_empty():
			title_label.text = str(player.radio.metadata["title"])
		for key in ["artist", "album", "station"]:
			var value := str(player.radio.metadata.get(key, ""))
			if not value.is_empty():
				details.append(value)
	Tooltips.set_text(title_label, title_label.text)
	details_label.text = " · ".join(details)
	Tooltips.set_text(details_label, details_label.text)
	details_label.visible = not details.is_empty()
	_refresh_volume()
	_refresh_artwork()
	quick_mix.visible = player.is_image() and player._audio_only_playing()
	spectrum_frame.visible = Settings.music_visualizer
	spectrum_view.visible = Settings.music_visualizer
	if not player._audio_only_playing():
		scene_picker.close()
	immersive_button.visible = player._audio_only_playing()
	close_image_button.visible = player.is_image() and player._audio_only_playing()
	var immersive := player.is_immersive_visualizer_active()
	scene_picker._pull()
	previous_style_button.visible = immersive
	next_style_button.visible = immersive
	var random_mode := Settings.visualizer_shuffle
	var icon_sz := VpxTheme.icon_size()
	previous_style_button.icon = VpxTheme.icon("dice" if random_mode else "chevron_left", icon_sz)
	next_style_button.icon = VpxTheme.icon("dice" if random_mode else "chevron_right", icon_sz)
	var random_tooltip := "Random favourite visualizer" if Settings.visualizer_starred_only else "Random visualizer"
	Tooltips.set_text(previous_style_button, random_tooltip if random_mode else "Previous immersive visualizer style")
	Tooltips.set_text(next_style_button, random_tooltip if random_mode else "Next immersive visualizer style")
	var length := player.get_stream_length()
	refreshing = true
	progress.max_value = maxf(length, 1.0)
	progress.editable = player.can_seek()
	back_button.disabled = not player.can_seek()
	forward_button.disabled = not player.can_seek()
	if not seeking:
		progress.value = player.stream_position
	refreshing = false
	time_label.text = "%s / %s" % [_format_time(progress.value if seeking else player.stream_position), "LIVE" if player.is_live() else _format_time(length)]
	var playing := not player.paused and player.is_playing()
	play_button.icon = VpxTheme.icon("pause" if playing else "play", _play_icon_size())
	Tooltips.set_text(play_button, "Pause music" if playing else "Play music")
	_refresh_favorite()
	_refresh_rating()


func _cycle_style(direction: int) -> void:
	if player.is_immersive_visualizer_active():
		Settings.cycle_visualizer_preset(direction)
		refresh()


func set_collapsed(value: bool) -> void:
	collapsed = value
	seeking = false
	if collapsed:
		scene_picker.close()
	rows.visible = not collapsed
	if album_glow != null:
		album_glow.visible = not collapsed
	preview_button.visible = collapsed
	panel.add_theme_stylebox_override("panel", _panel_style(collapsed))
	custom_minimum_size = Vector2.ONE * _preview_size() if collapsed else Vector2(_panel_width(), 0.0)
	refresh()
	collapsed_changed.emit()


func music_path() -> String:
	return player.music_path if not player.music_path.is_empty() else player.current_path


func track(direction: int) -> void:
	if ui != null and ui.has_method("play_music_neighbor"):
		ui.play_music_neighbor(direction)


func _refresh_artwork() -> void:
	var path := music_path()
	if preview_path != path:
		preview_path = path
		if not path.is_empty() and player.radio.path != path and not player.is_live() and not VPXPlayer._network_path(path):
			MediaInfo.request(path)
	var texture := player.radio.artwork if player.radio.path == path else null
	if texture == null:
		texture = MediaInfo.thumbnail(path)
	var fallback_icon := VpxTheme.icon("audio", _cover_icon_size())
	cover_image.texture = texture
	cover_button.icon = fallback_icon if texture == null else null
	_update_album_glow(texture)
	if not collapsed:
		return
	var using_spectrum := texture == null and Settings.music_visualizer
	if using_spectrum:
		texture = spectrum_view.texture
	preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if using_spectrum else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview_image.texture = texture
	preview_button.icon = fallback_icon if texture == null else null
	Tooltips.set_text(preview_button, "Expand music player · " + Tooltips.get_text(title_label))


var _glow_source_tex: Texture2D


func _update_album_glow(texture: Texture2D) -> void:
	if texture == _glow_source_tex:
		return
	_glow_source_tex = texture
	var extracted := VpxTheme.extract_accent(texture.get_image()) if texture != null else Color(0, 0, 0, 0)
	album_glow_color = extracted
	var tint := extracted if extracted.a > 0.5 else VpxTheme.ACCENT
	if album_glow != null:
		album_glow.modulate = Color(tint.r, tint.g, tint.b, 0.65 if extracted.a > 0.5 else 0.35)
	panel.add_theme_stylebox_override("panel", _panel_style(collapsed))


func _refresh_volume() -> void:
	var muted := Settings.muted or Settings.volume == 0
	var icon := VpxTheme.icon("volume_off" if muted else "volume", VpxTheme.icon_size())
	volume_button.icon = icon
	volume_button.set_pressed_no_signal(volume_row.visible)
	Tooltips.set_text(volume_button, "%s volume · %d%%" % ["Hide" if volume_row.visible else "Adjust", Settings.volume])
	mute_button.icon = icon
	mute_button.set_pressed_no_signal(muted)
	Tooltips.set_text(mute_button, "Unmute music" if muted else "Mute music")
	volume_slider.set_value_no_signal(Settings.volume)
	volume_label.text = "%d%%" % Settings.volume


func volume_hovering(control: Control = null) -> bool:
	var node := control if control != null else get_viewport().gui_get_hovered_control()
	while node != null:
		if node == volume_button or node == mute_button or node == volume_slider or node == volume_label:
			return true
		node = node.get_parent() as Control
	return false


func nudge_volume(direction: int) -> void:
	var next := clampi(Settings.volume + 5 * direction, 0, 100)
	Settings.apply("volume", next)
	if Settings.muted and next > 0:
		Settings.apply("muted", false)


func _on_volume_nudge_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null:
		return
	if button.button_index == MOUSE_BUTTON_RIGHT:
		if button.pressed:
			_toggle_mute()
		accept_event()
	elif button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		nudge_volume(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		accept_event()


func _toggle_mute() -> void:
	var muted := Settings.muted or Settings.volume == 0
	Settings.apply("muted", not muted)
	if muted and Settings.volume == 0:
		Settings.apply("volume", 50)


func _refresh_favorite() -> void:
	if player == null:
		return
	var path := music_path()
	favorite_button.disabled = path.is_empty()
	favorite_button.set_pressed_no_signal(not path.is_empty() and Library.is_favorite(path))
	var on := favorite_button.button_pressed
	if favorite_state == int(on):
		return
	favorite_state = int(on)
	favorite_button.icon = VpxTheme.icon("star" if on else "star_outline", VpxTheme.icon_size())
	var color := VpxTheme.FAVORITE if on else VpxTheme.MUTED
	for role in ["icon_normal_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		favorite_button.add_theme_color_override(role, color)
	favorite_button.add_theme_color_override("icon_hover_color", VpxTheme.FAVORITE)
	Tooltips.set_text(favorite_button, "Remove music from favourites" if on else "Add music to favourites")


func _refresh_rating() -> void:
	if player == null or rate_button == null:
		return
	var path := music_path()
	rate_button.disabled = path.is_empty()
	var r := 0 if path.is_empty() else Library.rating(path)
	if rating_state == r:
		return
	rating_state = r
	if r > 0:
		rate_button.text = "★%d" % r
		rate_button.add_theme_color_override("font_color", VpxTheme.FAVORITE)
		rate_button.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
		Tooltips.set_text(rate_button, "Rated %s (%d / 5) · Click to step, right-click to clear" % [Library.rating_stars(r), r])
	else:
		rate_button.text = "☆"
		rate_button.add_theme_color_override("font_color", VpxTheme.MUTED)
		rate_button.add_theme_color_override("font_hover_color", VpxTheme.FAVORITE)
		Tooltips.set_text(rate_button, "Rate music (click to step 1–5, right-click to clear)")


func _rate_button(parent: Control) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	var hit := VpxTheme.min_hit()
	button.custom_minimum_size = Vector2(hit + 6, hit)
	button.theme_type_variation = &"FlatIcon"
	button.add_theme_font_size_override("font_size", VpxTheme.font_small() if VpxTheme.is_vr() else VpxTheme.font_caption())
	VpxTheme.apply_tabular_numerals(button)
	button.pressed.connect(func() -> void:
		if player == null or music_path().is_empty():
			return
		var path := music_path()
		var next := (Library.rating(path) + 1) % (Library.MAX_RATING + 1)
		if ui != null and ui.has_method("set_rating"):
			ui.set_rating(path, next)
		else:
			Library.set_rating(path, next)
		_refresh_rating())
	button.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and player != null and not music_path().is_empty():
			button.accept_event()
			var path := music_path()
			if ui != null and ui.has_method("set_rating"):
				ui.set_rating(path, 0)
			else:
				Library.set_rating(path, 0)
			_refresh_rating())
	parent.add_child(button)
	return button


func _format_time(seconds: float) -> String:
	var total := int(seconds)
	if total >= 3600:
		return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
	return "%d:%02d" % [total / 60, total % 60]


func _favorite_button(parent: Control) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	var hit := VpxTheme.min_hit()
	button.custom_minimum_size = Vector2(hit, hit)
	button.theme_type_variation = &"FlatIcon"
	button.toggle_mode = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", VpxTheme.icon_size())
	button.toggled.connect(func(on: bool) -> void:
		if player == null or music_path().is_empty():
			button.set_pressed_no_signal(false)
			return
		if ui != null:
			ui.set_favorite(music_path(), on)
		else:
			Library.set_favorite(music_path(), on)
		_refresh_favorite())
	parent.add_child(button)
	return button


func _apply_rounded_mask(control: Control, radius: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/rounded_artwork.gdshader")
	material.set_shader_parameter("corner_radius", float(radius))
	control.material = material
	control.resized.connect(func() -> void: material.set_shader_parameter("bounds", control.size))
	return material


func _artwork_image(button: Button, radius: int) -> TextureRect:
	var image := TextureRect.new()
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.clip_contents = true
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_rounded_mask(image, radius)
	button.add_child(image)
	return image


func _icon_button(parent: Control, icon_name: String, action: Callable, size := -1) -> Button:
	var icon_sz := size if size > 0 else VpxTheme.icon_size()
	var hit := VpxTheme.min_hit()
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(hit, hit)
	button.theme_type_variation = &"FlatIcon"
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", icon_sz)
	button.icon = VpxTheme.icon(icon_name, icon_sz)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button
