extends Control

const MusicVisualizer := preload("res://scripts/music_visualizer.gd")
const MediaCard := preload("res://scripts/media_card.gd")
const SubtitleView := preload("res://scripts/subtitle_view.gd")
const FOOTER := 158.0
const UI_SCALE := 1.0
const IDLE_OPACITY := 0.4
const GOLDEN_RATIO := 1.61803398875
const WIDTH := 560.0
const ART_SIZE := 216.0
const COVER_SIZE := 240.0
const TOOLBAR_DELAY := 1.2
const VISUALIZER_NAMES := ["Disabled", "Spectrum", "Oscilloscope"]
const MUSIC_HEIGHT := WIDTH / GOLDEN_RATIO
const VIDEO_HEIGHT := MUSIC_HEIGHT
const CAPTION_OF_WIDTH := 0.034
const WINDOW_RADIUS := 14
const ART_RADIUS := 12
const BUTTON_RADIUS := 8
const PILL_PAD := 4
const MENU_PAD := 6

var desktop: CanvasLayer
var ui_factor := UI_SCALE
var active := false
var busy := false
var picture := false
var seeking := false
var adjusting_volume := false
var path := ""
var gradient: GradientTexture2D
var artwork: TextureRect
var artwork_material: ShaderMaterial
var fallback: TextureRect
var metadata: VBoxContainer
var title_row: HBoxContainer
var favorite_button: Button
var cover_button: Button
var cover_mode := false
var toolbar_idle := 0.0
var toolbar_alpha := 1.0
var content_expansion := 0.0
var hover_alpha := 0.0
var reveal_alpha := 1.0
var visualizer_menu_alpha := 0.0
var window_menu_alpha := 0.0
var subtitle_menu_alpha := 0.0
var title: Label
var title_clip: Control
var quality: Label
var title_scroll_time := 0.0
var title_scroll_distance := 0.0
var title_scroll_horizontal := false
var last_title := ""
var quality_timer := 0.0
var fade_button: Button
var idle_fade := false
var current_opacity := 1.0
var appearance_layer: CanvasLayer
var appearance_rect: ColorRect
var appearance_material: ShaderMaterial
var details: Label
var clock: Label
var duration: Label
var progress: HSlider
var volume: HSlider
var play_button: Button
var mute_button: Button
var pin_button: Button
var restore_button: Button
var minimize_button: Button
var close_button: Button
var previous_button: Button
var next_button: Button
var spectrum: MusicVisualizer.SpectrumCanvas
var transport_overlay: Panel
var transport_overlay_style: StyleBoxFlat
var pointer_inside := false
var pointer_position := Vector2(-1, -1)
var artwork_hovered := false
var visualizer_mode := 1
var spectrum_button: Button
var subtitle_button: Button
var caption_bottom: RichTextLabel
var caption_top: RichTextLabel
var caption_bitmaps: Control
var caption_textures := {}
var caption_key := ""
var more_button: Button
var visualizer_menu: PanelContainer
var window_menu: PanelContainer
var subtitle_menu: PanelContainer
var subtitle_scroll: ScrollContainer
var subtitle_choices: VBoxContainer
var subtitle_options: Array[Button] = []
var subtitle_reveal: Button
var visualizer_options: Array[Button] = []
var keyboard_mode := false
var hint: Label
var hint_remaining := 0.0
var saved_disable_3d := false
var suspended := false
var field_processing := true
var visualizer_processing := true
var menu_was_open := false
var field_was_active := false
var field_transform := Transform3D.IDENTITY
var fitted_size := Vector2.ZERO


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = VpxTheme.build()
	gradient = GradientTexture2D.new()
	gradient.width = 512
	gradient.height = 256
	gradient.fill_from = Vector2(0, 0)
	gradient.fill_to = Vector2(1, 1)
	gradient.gradient = Gradient.new()
	gradient.gradient.colors = PackedColorArray([VpxTheme.SURFACE_2, VpxTheme.SURFACE_1, VpxTheme.SURFACE_0])
	gradient.gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	title = _label(22, VpxTheme.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = -1
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	details = _label(14, VpxTheme.MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.max_lines_visible = 2
	metadata = VBoxContainer.new()
	metadata.mouse_filter = Control.MOUSE_FILTER_IGNORE
	metadata.add_theme_constant_override("separation", 6)
	add_child(metadata)
	title_clip = Control.new()
	title_clip.clip_contents = true
	title_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	title_row = HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 8)
	metadata.add_child(title_row)
	title_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_clip)
	title.reparent(title_clip)
	details.reparent(metadata)
	quality = _label(12, VpxTheme.MUTED)
	quality.reparent(metadata)
	favorite_button = _button("star_outline", "Add to favourites", _toggle_favorite)
	favorite_button.toggle_mode = true
	favorite_button.custom_minimum_size = Vector2(32, 32)
	favorite_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	favorite_button.reparent(title_row)
	favorite_button.add_theme_color_override("icon_hover_color", VpxTheme.FAVORITE)
	favorite_button.add_theme_color_override("icon_pressed_color", VpxTheme.FAVORITE)
	favorite_button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.FAVORITE)
	clock = _label(12, VpxTheme.MUTED)
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	duration = _label(12, VpxTheme.MUTED)
	duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	duration.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_tabular_numerals()
	artwork = TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork_material = ShaderMaterial.new()
	artwork_material.shader = preload("res://shaders/rounded_artwork.gdshader")
	artwork_material.set_shader_parameter("corner_radius", float(ART_RADIUS))
	artwork.material = artwork_material
	artwork.resized.connect(func() -> void: artwork_material.set_shader_parameter("bounds", artwork.size))
	add_child(artwork)
	fallback = TextureRect.new()
	fallback.texture = VpxTheme.icon("audio", 36)
	fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fallback.modulate = VpxTheme.ACCENT
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fallback)
	caption_bitmaps = Control.new()
	caption_bitmaps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption_bitmaps)
	caption_bottom = _caption_label()
	caption_top = _caption_label()
	transport_overlay = Panel.new()
	transport_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transport_overlay_style = VpxTheme.flat(Color(VpxTheme.SCRIM, 0.65), ART_RADIUS, 0, 0)
	transport_overlay.add_theme_stylebox_override("panel", transport_overlay_style)
	transport_overlay.z_index = 1
	transport_overlay.visible = false
	add_child(transport_overlay)
	pin_button = _button("pin", "Keep on top", _pin)
	_style_toggle_button(pin_button)
	restore_button = _button("expand", "Restore VPX · Esc / Ctrl+Shift+M", leave)
	minimize_button = _button("minus", "Minimize", func() -> void: get_window().mode = Window.MODE_MINIMIZED)
	close_button = _button("close", "Quit VPX", func() -> void: get_tree().quit())
	previous_button = _button("prev", "Previous track", _track.bind(-1))
	next_button = _button("next", "Next track", _track.bind(1))
	for button in [previous_button, next_button]:
		button.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.52), VpxTheme.RIM_BORDER, 1, 18, 0, 0))
		button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.88), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
		button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.SURFACE_3, 0.92), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
		button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.SURFACE_3, 0.92), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
		button.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.30), VpxTheme.RIM_BORDER, 1, 18, 0, 0))
		button.add_theme_stylebox_override("focus", VpxTheme.focus_ring(18, 2))
		for state_name in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			button.add_theme_color_override("icon_" + state_name + "_color", VpxTheme.TEXT)
	play_button = _button("play", "Play / pause · Space", func() -> void: desktop.player.toggle_pause())
	play_button.add_theme_constant_override("icon_max_width", 22)
	for button in [previous_button, play_button, next_button]:
		button.z_index = 2
		button.visible = false
	for state_name in ["normal", "hover", "pressed"]:
		play_button.add_theme_stylebox_override(state_name, VpxTheme.accent_flat(26, 0, 0, &"hover" if state_name == "hover" else &"accent"))
	play_button.add_theme_stylebox_override("focus", VpxTheme.focus_ring(26, 3))
	play_button.add_theme_color_override("icon_focus_color", VpxTheme.ON_ACCENT)
	play_button.add_theme_stylebox_override("disabled", VpxTheme.flat(Color(VpxTheme.ACCENT, 0.35), 26, 0, 0))
	play_button.add_theme_color_override("icon_normal_color", VpxTheme.ON_ACCENT)
	play_button.add_theme_color_override("icon_hover_color", VpxTheme.ON_ACCENT)
	play_button.add_theme_color_override("icon_pressed_color", VpxTheme.ON_ACCENT)
	progress = _slider("Seek")
	progress.drag_started.connect(func() -> void: seeking = true)
	progress.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			desktop.player.seek_to(progress.value)
		seeking = false)
	volume = _slider("Volume · mouse wheel adjusts 5%")
	volume.max_value = 100
	volume.step = 1
	volume.drag_started.connect(func() -> void: adjusting_volume = true)
	volume.drag_ended.connect(func(_changed: bool) -> void: adjusting_volume = false)
	volume.value_changed.connect(func(value: float) -> void:
		Settings.apply("volume", int(value))
		if value > 0 and Settings.muted:
			Settings.apply("muted", false))
	mute_button = _button("volume", "Mute / unmute", _mute)
	spectrum = MusicVisualizer.SpectrumCanvas.new()
	spectrum.embedded = true
	spectrum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spectrum)
	spectrum_button = _button("audio", "Choose visualizer", _toggle_visualizer_menu)
	subtitle_button = _button("subtitles", "Subtitles · V", _toggle_subtitle_menu)
	cover_button = _button("cover_mode", "Cover mode · Ctrl+Shift+C", _toggle_cover)
	fade_button = _button("opacity", "Fade float when idle", _toggle_idle_fade)
	_style_toggle_button(fade_button)
	more_button = _button("more", "Window actions", _toggle_window_menu)
	visualizer_menu = _menu_panel()
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 4)
	visualizer_menu.add_child(choices)
	for index in VISUALIZER_NAMES.size():
		var option := _button("check", VISUALIZER_NAMES[index], _select_visualizer.bind(index))
		_style_menu_button(option, VISUALIZER_NAMES[index], 164)
		option.reparent(choices)
		visualizer_options.append(option)
	subtitle_menu = _menu_panel()
	subtitle_scroll = ScrollContainer.new()
	subtitle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	subtitle_scroll.follow_focus = true
	subtitle_menu.add_child(subtitle_scroll)
	subtitle_choices = VBoxContainer.new()
	subtitle_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_choices.add_theme_constant_override("separation", 4)
	subtitle_scroll.add_child(subtitle_choices)
	window_menu = _menu_panel()
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	window_menu.add_child(actions)
	for button in [minimize_button, close_button]:
		_style_menu_button(button, "Minimize" if button == minimize_button else "Quit VPX", 152)
		button.reparent(actions)
		button.pressed.connect(_close_menus)
	hint = _label(10, VpxTheme.TEXT)
	hint.text = "Hover or press Tab\nfor controls"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SCRIM, 0.90), VpxTheme.BORDER_STRONG, 1, BUTTON_RADIUS, 10, 6))
	hint.z_index = 3
	appearance_layer = CanvasLayer.new()
	appearance_layer.layer = 200
	appearance_layer.visible = false
	add_child(appearance_layer)
	appearance_rect = ColorRect.new()
	appearance_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	appearance_material = ShaderMaterial.new()
	appearance_material.shader = preload("res://shaders/mini_window.gdshader")
	appearance_rect.material = appearance_material
	appearance_layer.add_child(appearance_rect)
	get_window().focus_exited.connect(func() -> void:
		keyboard_mode = false
		_release_focus()
		_close_menus()
		_update_transport())
	get_window().mouse_entered.connect(func() -> void:
		pointer_inside = true
		pointer_position = get_local_mouse_position())
	get_window().mouse_exited.connect(func() -> void:
		pointer_inside = false
		_update_transport())
	gui_input.connect(_drag)
	resized.connect(queue_redraw)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _caption_label() -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	add_child(label)
	return label


func _caption_fonts(base: Font) -> void:
	var italic := FontVariation.new()
	italic.base_font = base
	italic.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(SubtitleView.ITALIC_SKEW, 1.0), Vector2.ZERO)
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = SubtitleView.BOLD_EMBOLDEN
	var bold_italic := FontVariation.new()
	bold_italic.base_font = base
	bold_italic.variation_embolden = SubtitleView.BOLD_EMBOLDEN
	bold_italic.variation_transform = italic.variation_transform
	for label in [caption_bottom, caption_top]:
		label.add_theme_font_override("normal_font", base)
		label.add_theme_font_override("italics_font", italic)
		label.add_theme_font_override("bold_font", bold)
		label.add_theme_font_override("bold_italics_font", bold_italic)


func _apply_tabular_numerals() -> void:
	for label in [clock, duration, quality]:
		if label == null:
			continue
		label.remove_theme_font_override("font")
		VpxTheme.apply_tabular_numerals(label)


func _style_toggle_button(button: Button) -> void:
	button.toggle_mode = true
	var active_box := VpxTheme.accent_flat(BUTTON_RADIUS, 0, 0, &"soft")
	active_box.border_color = Color(VpxTheme.ACCENT, 0.35)
	active_box.set_border_width_all(1)
	button.add_theme_stylebox_override("pressed", active_box)
	var active_hover := VpxTheme.accent_flat(BUTTON_RADIUS, 0, 0, &"soft")
	active_hover.border_color = VpxTheme.ACCENT
	active_hover.set_border_width_all(1)
	button.add_theme_stylebox_override("hover_pressed", active_hover)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.ACCENT)
	button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.ACCENT_HOVER)


func _style_menu_button(button: Button, text: String, min_width: float) -> void:
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_constant_override("h_separation", 10)
	button.add_theme_constant_override("icon_max_width", 16)
	button.custom_minimum_size = Vector2(min_width, 36)
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, BUTTON_RADIUS, 10, 6))
	button.add_theme_stylebox_override("hover", VpxTheme.flat(VpxTheme.HOVER, BUTTON_RADIUS, 10, 6))
	button.add_theme_stylebox_override("pressed", VpxTheme.flat(VpxTheme.SURFACE_3, BUTTON_RADIUS, 10, 6))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.flat(VpxTheme.HOVER, BUTTON_RADIUS, 10, 6))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, BUTTON_RADIUS, 10, 6))
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, BUTTON_RADIUS, 10, 6))
	for role in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.TEXT)
	for role in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.TEXT)


func _set_menu_option_selected(button: Button, selected: bool) -> void:
	var color := VpxTheme.ACCENT if selected else VpxTheme.TEXT
	var hover_color := VpxTheme.ACCENT_HOVER if selected else VpxTheme.TEXT
	button.add_theme_stylebox_override("normal", VpxTheme.accent_flat(BUTTON_RADIUS, 10, 6, &"soft") if selected else VpxTheme.flat(VpxTheme.TRANSPARENT, BUTTON_RADIUS, 10, 6))
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_hover_color", hover_color)
	button.add_theme_color_override("font_focus_color", hover_color)
	button.add_theme_color_override("icon_normal_color", color)
	button.add_theme_color_override("icon_hover_color", hover_color)
	button.add_theme_color_override("icon_focus_color", hover_color)


func _set_button_icon_tint(button: Button, active_state: bool, inactive_color: Color = VpxTheme.MUTED) -> void:
	button.add_theme_color_override("icon_normal_color", VpxTheme.ACCENT if active_state else inactive_color)
	button.add_theme_color_override("icon_hover_color", VpxTheme.ACCENT_HOVER if active_state else VpxTheme.TEXT)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.ACCENT if active_state else VpxTheme.TEXT)
	button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.ACCENT_HOVER if active_state else VpxTheme.TEXT)


func _button(icon_name: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.icon = VpxTheme.icon(icon_name, 18)
	button.set_meta("mini_icon", icon_name)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", 18)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, BUTTON_RADIUS, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.flat(Color(VpxTheme.TEXT, 0.10), BUTTON_RADIUS, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.flat(Color(VpxTheme.TEXT, 0.16), BUTTON_RADIUS, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.flat(Color(VpxTheme.TEXT, 0.16), BUTTON_RADIUS, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, BUTTON_RADIUS, 0, 0))
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, BUTTON_RADIUS, 0, 0))
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("icon_" + state_name + "_color", VpxTheme.MUTED if state_name == "normal" else VpxTheme.TEXT)
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)
	Tooltips.set_text(button, hint)
	button.pressed.connect(action)
	add_child(button)
	return button


func _slider(hint: String) -> HSlider:
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_ALL
	slider.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, 6, 0, 0))
	slider.scrollable = false
	slider.add_theme_stylebox_override("slider", VpxTheme.flat(VpxTheme.TRACK, 2, 0, 2))
	var fill := VpxTheme.accent_flat(2, 0, 2)
	var fill_hover := VpxTheme.accent_flat(2, 0, 2, &"hover")
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hover)
	slider.add_theme_icon_override("grabber", VpxTheme.circle(VpxTheme.TEXT, 8))
	slider.add_theme_icon_override("grabber_highlight", VpxTheme.circle(VpxTheme.ACCENT, 12))
	slider.add_theme_icon_override("grabber_disabled", VpxTheme.circle(VpxTheme.FAINT, 6))
	Tooltips.set_text(slider, hint)
	add_child(slider)
	return slider


static func resolve_display_scale(driver: String, screen_scale: float, screen_dpi: int) -> float:
	if driver == "headless":
		return 1.0
	if driver == "Windows":
		if screen_scale > 1.01:
			return clampf(screen_scale, 1.0, 4.0)
		if screen_dpi > 0:
			return clampf(float(screen_dpi) / 96.0, 1.0, 4.0)
		return 1.0
	if driver in ["macOS", "Wayland"] and screen_scale > 0.0:
		return clampf(screen_scale, 1.0, 4.0)
	if screen_scale > 1.01:
		return clampf(screen_scale, 1.0, 4.0)
	if screen_dpi > 96:
		return clampf(roundf(float(screen_dpi) / 96.0 * 4.0) / 4.0, 1.0, 4.0)
	return 1.0


static func display_scale(screen := -1) -> float:
	var driver := DisplayServer.get_name()
	if driver == "headless":
		return 1.0
	var count := DisplayServer.get_screen_count()
	if count <= 0:
		return 1.0
	var target_screen := DisplayServer.window_get_current_screen() if screen < 0 else screen
	target_screen = clampi(target_screen, 0, count - 1)
	return resolve_display_scale(driver, DisplayServer.screen_get_scale(target_screen), DisplayServer.screen_get_dpi(target_screen))


func _screen_index(screen := -1) -> int:
	var count := DisplayServer.get_screen_count()
	if count <= 0:
		return 0
	return clampi(DisplayServer.window_get_current_screen() if screen < 0 else screen, 0, count - 1)


func _usable_rect(screen := -1) -> Rect2i:
	if DisplayServer.get_screen_count() <= 0:
		return DisplayServer.screen_get_usable_rect()
	return DisplayServer.screen_get_usable_rect(_screen_index(screen))


func _compute_ui_factor(screen := -1) -> float:
	var target_screen := _screen_index(screen)
	var usable := _usable_rect(target_screen)
	var factor := display_scale(target_screen) * UI_SCALE * Settings.ui_size * Settings.text_size
	if usable.size.x > 0 and usable.size.y > 0:
		factor = minf(factor, minf(usable.size.x / WIDTH, usable.size.y / VIDEO_HEIGHT))
	return maxf(factor, 0.25)


func _apply_scale(screen := -1, force := false) -> bool:
	var next_factor := _compute_ui_factor(screen)
	if not force and is_equal_approx(next_factor, ui_factor):
		return false
	ui_factor = next_factor
	scale = Vector2.ONE * ui_factor
	var font := ThemeDB.fallback_font.duplicate() as FontFile
	if font != null:
		font.oversampling = ui_factor
		theme.default_font = font
		_caption_fonts(font)
		_apply_tabular_numerals()
	for child in get_children():
		if child is Button and child.has_meta("mini_icon"):
			child.icon = VpxTheme.icon(str(child.get_meta("mini_icon")), ceili(18 * ui_factor))
	for button in [minimize_button, close_button]:
		button.icon = VpxTheme.icon(str(button.get_meta("mini_icon")), ceili(16 * ui_factor))
	for option in subtitle_options:
		if is_instance_valid(option) and option.has_meta("mini_icon"):
			option.icon = VpxTheme.icon(str(option.get_meta("mini_icon")), ceili(16 * ui_factor))
	fallback.texture = VpxTheme.icon("audio", ceili(36 * ui_factor))
	return true


func enter() -> void:
	if busy or active or not desktop.main.desktop_mode or not desktop.main.window_session.active:
		return
	busy = true
	menu_was_open = desktop.panel.is_open()
	desktop.panel.close()
	desktop.osd.dismiss()
	desktop._hide_seek_preview()
	desktop.menu_pressed = false
	desktop.video_pressed = false
	desktop.seeking = false
	desktop.main.held_step_key = KEY_NONE
	seeking = false
	adjusting_volume = false
	picture = _has_picture()
	cover_mode = bool(desktop.main.window_session.state.get("mini_cover", false))
	toolbar_idle = 0.0
	toolbar_alpha = 1.0
	content_expansion = 0.0
	visualizer_mode = clampi(int(desktop.main.window_session.state.get("mini_visualizer", 2 if Settings.music_visualizer_mode == 2 else 1)), 0, 2)
	if visualizer_mode != 0:
		Settings.apply("music_visualizer_mode", 2 if visualizer_mode == 2 else 0)
	idle_fade = bool(desktop.main.window_session.state.get("mini_idle_fade", false))
	current_opacity = 1.0
	title_scroll_time = 0.0
	quality_timer = 0.0
	pointer_inside = false
	keyboard_mode = false
	_close_menus()
	_begin_hint()
	var target_screen: int = desktop.main.window_session.mini_target_screen()
	_apply_scale(target_screen, true)
	if not await desktop.main.window_session.enter_mini(ui_factor, _desired_size()):
		busy = false
		return
	active = true
	visible = true
	appearance_layer.visible = true
	get_window().transparent = true
	get_window().transparent_bg = true
	saved_disable_3d = get_viewport().disable_3d
	_apply_scale()
	_fit_window()
	size = get_viewport().get_visible_rect().size / ui_factor
	_refresh()
	busy = false


func leave() -> void:
	if busy or not active:
		return
	busy = true
	_close_menus()
	_release_focus()
	keyboard_mode = false
	appearance_layer.visible = false
	seeking = false
	adjusting_volume = false
	_suspend_visuals(false)
	_clear_captions()
	get_viewport().disable_3d = saved_disable_3d
	await desktop.main.window_session.leave_mini()
	active = false
	visible = false
	if menu_was_open:
		desktop.main.toggle_menu()
	desktop.idle = 0.0
	busy = false


func _has_picture() -> bool:
	return desktop.player.has_picture() and not desktop.player.is_music_mode()


func _desired_size() -> Vector2:
	if cover_mode and picture:
		var aspect := clampf(_picture_aspect(), 0.4, 2.5)
		return (Vector2(COVER_SIZE * sqrt(aspect), COVER_SIZE / sqrt(aspect))).round()
	return Vector2.ONE * COVER_SIZE if cover_mode else Vector2(WIDTH, VIDEO_HEIGHT if picture else MUSIC_HEIGHT)


func _picture_aspect() -> float:
	var quad := desktop.screen.mesh as QuadMesh
	if not desktop._is_flat() or quad == null or quad.size.x <= 0.0 or quad.size.y <= 0.0:
		return 16.0 / 9.0
	return quad.size.x / quad.size.y


func _fit_window(centered := false) -> void:
	var usable := _usable_rect()
	var target := Vector2i((_desired_size() * ui_factor).round()).min(usable.size)
	fitted_size = _desired_size()
	var position := get_window().position
	if centered:
		position += (get_window().size - target) / 2
	position = position.clamp(usable.position, usable.end - target)
	get_window().min_size = Vector2i.ZERO
	get_window().max_size = Vector2i.ZERO
	get_window().size = target
	get_window().min_size = target
	get_window().max_size = target
	get_window().position = position


func _process(delta: float) -> void:
	if not active or busy:
		return
	var scale_changed := _apply_scale()
	var wanted := _has_picture()
	if scale_changed or wanted != picture or _desired_size() != fitted_size:
		var centered := scale_changed or wanted == picture
		picture = wanted
		_fit_window(centered)
	size = get_viewport().get_visible_rect().size / ui_factor
	_refresh()
	if hint_remaining > 0:
		hint_remaining = maxf(0, hint_remaining - delta)
		if hint_remaining == 0:
			_dismiss_hint()
	title_scroll_time += delta
	_scroll_title()
	_update_toolbar(delta)
	_animate_controls(delta)
	_update_appearance(delta)
	quality_timer -= delta


func _suspend_visuals(value: bool) -> void:
	if suspended == value:
		return
	suspended = value
	var field: Node = desktop.main.resonance_field
	var visualizer: Node = desktop.main.music_visualizer
	if value:
		field_was_active = field.active
		field_transform = field.transform
		field.set_active(false)
		field_processing = field.is_processing()
		visualizer_processing = visualizer.is_processing()
		field.set_process(false)
		visualizer.mini_active = true
		visualizer.mini_enabled = visualizer_mode != 0 and not cover_mode
		visualizer.set_process(true)
	else:
		field.set_active(desktop.player.is_immersive_visualizer_active())
		if field_was_active and field.active:
			field.transform = field_transform
		field.set_process(field_processing)
		visualizer.set_process(visualizer_processing)
		visualizer.mini_active = false


func _refresh() -> void:
	var player: VPXPlayer = desktop.player
	var next_path := player.music_path if player._audio_only_playing() and not player.music_path.is_empty() else player.current_path
	var radio_active := not path.is_empty() and player.radio.path == path
	if path != next_path:
		path = next_path
		radio_active = not path.is_empty() and player.radio.path == path
		if not path.is_empty() and not radio_active and not player.is_live() and not (VPXPlayer._network_path(path) and player._audio_only_playing()):
			MediaInfo.request(path)
	var metadata := _track_metadata()
	var name := str(metadata.get("title", "")).strip_edges()
	if name.is_empty():
		name = str(metadata.get("station", "")).strip_edges()
	if name.is_empty():
		name = MediaCard.pretty_name(path)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF if picture and not cover_mode else TextServer.AUTOWRAP_WORD_SMART
	var text := name if not path.is_empty() else "Your music. Your space."
	if text != last_title:
		last_title = text
		title.text = text
		title_scroll_time = 0.0
		quality_timer = 0.0
	var parts := PackedStringArray()
	for key in (["artist"] if cover_mode else ["artist", "album", "station"]):
		var value := str(metadata.get(key, ""))
		if not value.is_empty() and value not in parts:
			parts.append(value)
	details.text = "\n".join(parts) if not parts.is_empty() else "Open media in the full player" if path.is_empty() else "Music over photos" if player.is_image() and player._audio_only_playing() else ""
	if quality_timer <= 0:
		quality.text = _quality_text()
		quality_timer = 0.5
	quality.visible = not quality.text.is_empty()
	Tooltips.set_text(quality, quality.text)
	Tooltips.set_text(self, "Drag to move · double-click to restore")
	var full_metadata := title.text + ("\n" + " · ".join(parts) if not parts.is_empty() else "") + ("\n" + quality.text if not quality.text.is_empty() else "")
	Tooltips.set_text(title, full_metadata)
	Tooltips.set_text(title_clip, full_metadata)
	details.visible = (not picture or cover_mode) and not details.text.is_empty()
	Tooltips.set_text(details, details.text)
	artwork.texture = player.radio.artwork if radio_active else MediaInfo.thumbnail(path)
	artwork.visible = not picture and artwork.texture != null
	fallback.visible = not picture and artwork.texture == null
	play_button.icon = VpxTheme.icon("play" if player.paused or not player.is_playing() else "pause", ceili(22 * ui_factor))
	play_button.disabled = player.playback == null
	Tooltips.set_text(play_button, "Play · Space" if player.paused else "Pause · Space")
	mute_button.icon = VpxTheme.icon("volume_off" if Settings.muted or Settings.volume == 0 else "volume", ceili(18 * ui_factor))
	pin_button.set_pressed_no_signal(get_window().always_on_top)
	Tooltips.set_text(pin_button, "Unpin from top" if get_window().always_on_top else "Keep on top")
	if not adjusting_volume:
		volume.set_value_no_signal(Settings.volume)
	volume.modulate.a = 0.45 if Settings.muted else 1.0
	Tooltips.set_text(volume, "Volume %d%% · wheel ±5%% · right-click to mute" % Settings.volume)
	progress.editable = player.can_seek()
	if not seeking:
		progress.max_value = maxf(player.get_stream_length(), 1.0)
		progress.set_value_no_signal(player.stream_position)
	clock.text = _time(progress.value if seeking else player.stream_position)
	duration.text = "LIVE" if player.is_live() else _time(player.get_stream_length())
	previous_button.disabled = path.is_empty()
	next_button.disabled = path.is_empty()
	_refresh_favorite()
	_suspend_visuals(true)
	var visualizer: Node = desktop.main.music_visualizer
	visualizer.mini_enabled = visualizer_mode != 0 and not cover_mode
	spectrum.visible = not picture and not cover_mode and visualizer_mode != 0
	spectrum_button.visible = not picture
	spectrum.oscilloscope = Settings.music_visualizer_mode == 2
	spectrum.levels = visualizer.spectrum.levels
	spectrum.wave = visualizer.spectrum.wave
	spectrum_button.icon = VpxTheme.icon("audio_off" if visualizer_mode == 0 else "audio", ceili(18 * ui_factor))
	_set_button_icon_tint(spectrum_button, visualizer_mode != 0, VpxTheme.MUTED)
	Tooltips.set_text(spectrum_button, "Visualizer: %s · choose mode" % VISUALIZER_NAMES[visualizer_mode])
	for index in visualizer_options.size():
		visualizer_options[index].icon = VpxTheme.icon("check" if index == visualizer_mode else "radio_unchecked", ceili(16 * ui_factor))
		_set_menu_option_selected(visualizer_options[index], index == visualizer_mode)
	if spectrum.visible:
		spectrum.queue_redraw()
	get_viewport().disable_3d = saved_disable_3d or not picture
	var tracks: Node = player.tracks
	subtitle_button.disabled = tracks.subtitle_tracks.is_empty()
	_set_button_icon_tint(subtitle_button, tracks.subtitle_choice >= 0, VpxTheme.MUTED)
	Tooltips.set_text(subtitle_button, "Subtitles: %s · V" % tracks.subtitle_label(tracks.subtitle_choice) if not tracks.subtitle_tracks.is_empty() else "No subtitles")
	get_window().transparent_bg = true
	_layout()
	_update_captions()
	_update_transport()
	queue_redraw()


func _cycle_subtitles(direction := 1) -> void:
	if picture and not cover_mode and not desktop.player.tracks.subtitle_tracks.is_empty():
		desktop.player.tracks.cycle_subtitle(direction)


func _clear_captions() -> void:
	desktop.main.subtitle_view.suppressed = false
	caption_key = ""
	caption_textures.clear()
	for child in caption_bitmaps.get_children():
		child.queue_free()
	caption_bottom.visible = false
	caption_top.visible = false


func _update_captions() -> void:
	desktop.main.subtitle_view.suppressed = true
	var cues: Array = desktop.player.tracks.active_cues() if picture and not cover_mode and desktop.screen.visible else []
	var frame := _picture_frame()
	var font_size := int(round(clampf(frame.size.x * CAPTION_OF_WIDTH, 12.0, 30.0) * Settings.subtitle_size))
	var ids := PackedStringArray()
	for cue in cues:
		ids.append(str(cue["id"]))
	var key := "%s|%d|%d|%s|%.3f|%v" % [",".join(ids), font_size, Settings.subtitle_color, Settings.subtitle_box, Settings.subtitle_offset, frame.size.round()]
	if key != caption_key:
		caption_key = key
		_render_captions(cues, font_size, frame.size)
	var low := frame.end.y - frame.size.y * (SubtitleView.BASE_MARGIN + Settings.subtitle_offset)
	var lift := maxf(0.0, low - metadata.position.y + 6.0) * toolbar_alpha
	var height := caption_bottom.get_content_height()
	_place(caption_bottom, frame.position.x + 12, low - lift - height, frame.size.x - 24, height)
	_place(caption_top, frame.position.x + 12, frame.position.y + frame.size.y * SubtitleView.BASE_MARGIN, frame.size.x - 24, caption_top.get_content_height())
	_place(caption_bitmaps, frame.position.x, frame.position.y - lift, frame.size.x, frame.size.y)


func _picture_frame() -> Rect2:
	var aspect := _picture_aspect()
	var frame_width := minf(size.x, size.y * aspect)
	return Rect2((size - Vector2(frame_width, frame_width / aspect)) * 0.5, Vector2(frame_width, frame_width / aspect))


func _render_captions(cues: Array, font_size: int, frame: Vector2) -> void:
	for child in caption_bitmaps.get_children():
		child.queue_free()
	var bottom := PackedStringArray()
	var top := PackedStringArray()
	var live := {}
	for cue in cues:
		if cue.has("image"):
			var id: int = cue["id"]
			live[id] = true
			if not caption_textures.has(id):
				caption_textures[id] = ImageTexture.create_from_image(cue["image"])
			var rect: Rect2 = cue["rect"]
			var bitmap_size := rect.size * frame * Settings.subtitle_size
			var view := TextureRect.new()
			view.texture = caption_textures[id]
			view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			view.stretch_mode = TextureRect.STRETCH_SCALE
			view.mouse_filter = Control.MOUSE_FILTER_IGNORE
			view.position = Vector2((rect.position.x + rect.size.x * 0.5) * frame.x - bitmap_size.x * 0.5, (rect.end.y - Settings.subtitle_offset) * frame.y - bitmap_size.y)
			view.size = bitmap_size
			caption_bitmaps.add_child(view)
			continue
		var converted := SubtitleView.ass_to_bbcode(cue["text"], cue["ass"])
		if not converted["text"].strip_edges().is_empty():
			(top if converted["top"] else bottom).append(converted["text"])
	for id in caption_textures.keys():
		if not live.has(id):
			caption_textures.erase(id)
	var color: Color = Settings.SUBTITLE_COLORS[clampi(Settings.subtitle_color, 0, Settings.SUBTITLE_COLORS.size() - 1)]
	for label in [caption_bottom, caption_top]:
		for font_name in ["normal_font_size", "italics_font_size", "bold_font_size", "bold_italics_font_size"]:
			label.add_theme_font_size_override(font_name, font_size)
		label.add_theme_color_override("default_color", color)
		label.add_theme_constant_override("outline_size", 0 if Settings.subtitle_box else maxi(2, int(font_size * SubtitleView.OUTLINE_RATIO)))
		label.add_theme_constant_override("shadow_offset_x", 0 if Settings.subtitle_box else maxi(1, font_size / 20))
		label.add_theme_constant_override("shadow_offset_y", 0 if Settings.subtitle_box else maxi(1, font_size / 16))
		label.add_theme_constant_override("text_highlight_h_padding", font_size / 3)
		label.add_theme_constant_override("text_highlight_v_padding", font_size / 10)
		label.add_theme_constant_override("line_separation", font_size / 5 if Settings.subtitle_box else 0)
	for pair in [[caption_bottom, bottom], [caption_top, top]]:
		var text := "\n".join(pair[1])
		pair[0].text = "[bgcolor=#%s]%s[/bgcolor]" % [SubtitleView.BOX_COLOR.to_html(true), text] if Settings.subtitle_box and not text.is_empty() else text
		pair[0].visible = not text.is_empty()


func _place(control: Control, x: float, y: float, width: float, height: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(width, height)


func _layout() -> void:
	var width := size.x
	var height := size.y
	var center := height - 76.0
	var expanded_art := maxf(ART_SIZE, height - 76)
	var art_size := lerpf(ART_SIZE, expanded_art, content_expansion)
	var metadata_left := 260.0 + art_size - ART_SIZE
	_place(artwork, 20, 20, art_size, art_size)
	_place(fallback, 20 + (art_size - 72) * 0.5, 20 + (art_size - 72) * 0.5, 72, 72)
	var title_size := 14 if cover_mode else 22
	if title.get_theme_font_size("font_size") != title_size:
		title.add_theme_font_size_override("font_size", title_size)
	var metadata_width := width - 24 if cover_mode else width - 40 if picture else width - metadata_left - 20
	var text_width := metadata_width - 40
	title_clip.custom_minimum_size.x = 0
	title.size = Vector2(text_width, 0)
	var line_height := title.get_line_height()
	var available_lines := 2 if cover_mode else 1 if picture else 3 if visualizer_mode == 0 else 2
	var line_count := maxi(1, title.get_line_count())
	var visible_lines := mini(available_lines, line_count)
	var title_lines := lerpf(float(visible_lines), float(mini(available_lines + 1, line_count)), content_expansion)
	title_clip.custom_minimum_size.y = minf(title.size.y, line_height * title_lines + title.get_theme_constant("line_spacing") * maxf(0, title_lines - 1))
	title_scroll_horizontal = picture and not cover_mode
	title_scroll_distance = maxf(0, title.size.x - text_width) if title_scroll_horizontal else maxf(0, title.size.y - title_clip.custom_minimum_size.y)
	_place(metadata, 12 if cover_mode else 20 if picture else metadata_left, 12 if cover_mode else height - 128 if picture else 20, metadata_width, 0)
	if picture and not cover_mode:
		metadata.position.y = height - 108 - metadata.size.y
	elif visualizer_mode == 0 and not cover_mode:
		metadata.position.y = 20 + maxf(0, (art_size - metadata.size.y) * 0.5)
	var visualizer_top := metadata.position.y + metadata.size.y + 12.0
	_place(spectrum, metadata_left, visualizer_top, width - metadata_left - 20, maxf(20, lerpf(236.0, height - 56, content_expansion) - visualizer_top))
	_place(progress, 86, height - 38, width - 172, 18)
	_place(clock, 20, height - 38, 58, 18)
	_place(duration, width - 78, height - 38, 58, 18)
	var area := Rect2(Vector2.ZERO, size) if cover_mode else artwork.get_rect() if not picture else Rect2(0, 0, width, height - FOOTER)
	transport_overlay.position = area.position
	transport_overlay.size = area.size
	artwork_material.set_shader_parameter("corner_radius", 0.0 if cover_mode else float(ART_RADIUS))
	if cover_mode:
		transport_overlay_style.set_corner_radius_all(0)
	elif picture:
		transport_overlay_style.corner_radius_top_left = WINDOW_RADIUS
		transport_overlay_style.corner_radius_top_right = WINDOW_RADIUS
		transport_overlay_style.corner_radius_bottom_left = 0
		transport_overlay_style.corner_radius_bottom_right = 0
	else:
		transport_overlay_style.set_corner_radius_all(ART_RADIUS)
	var transport_center := area.get_center()
	_place(previous_button, transport_center.x - 76, transport_center.y - 18, 36, 36)
	_place(play_button, transport_center.x - 26, transport_center.y - 26, 52, 52)
	_place(next_button, transport_center.x + 40, transport_center.y - 18, 36, 36)
	var mode_pill_x := width - 284.0
	var behavior_pill_x := width - 192.0
	_place(mute_button, 20, center - 16, 32, 32)
	_place(volume, 58, center - 9, clampf(mode_pill_x - 86.0, 96.0, 176.0), 18)
	_place(spectrum_button, mode_pill_x + PILL_PAD, center - 16, 32, 32)
	_place(subtitle_button, mode_pill_x + PILL_PAD, center - 16, 32, 32)
	_place(cover_button, mode_pill_x + PILL_PAD + 36.0, center - 16, 32, 32)
	_place(fade_button, behavior_pill_x + PILL_PAD, center - 16, 32, 32)
	_place(pin_button, behavior_pill_x + PILL_PAD + 36.0, center - 16, 32, 32)
	_place(restore_button, width - 88, center - 16, 32, 32)
	_place(more_button, width - 52, center - 16, 32, 32)
	visualizer_menu.size = visualizer_menu.get_combined_minimum_size()
	visualizer_menu.position = Vector2(clampf(mode_pill_x, 12, width - 12 - visualizer_menu.size.x), center - 26 - visualizer_menu.size.y)
	subtitle_scroll.custom_minimum_size.y = minf(subtitle_choices.get_combined_minimum_size().y, maxf(36, center - 52))
	subtitle_menu.size = subtitle_menu.get_combined_minimum_size()
	if subtitle_reveal != null and subtitle_menu.visible and subtitle_scroll.get_v_scroll_bar().max_value >= subtitle_reveal.get_rect().end.y:
		subtitle_scroll.ensure_control_visible(subtitle_reveal)
		subtitle_reveal = null
	subtitle_menu.position = Vector2(clampf(mode_pill_x, 12, width - 12 - subtitle_menu.size.x), center - 26 - subtitle_menu.size.y)
	window_menu.size = window_menu.get_combined_minimum_size()
	window_menu.position = Vector2(more_button.position.x + more_button.size.x - window_menu.size.x, center - 26 - window_menu.size.y)
	_place(hint, 30, art_size - 30, art_size - 20, 40)
	if cover_mode:
		_place(artwork, 0, 0, width, height)
		_place(fallback, (width - 80) * 0.5, (height - 80) * 0.5, 80, 80)
		_place(mute_button, 12, height - 44, 32, 32)
		_place(volume, 52, height - 37, width - 104, 18)
		_place(cover_button, width - 44, height - 44, 32, 32)
		_place(hint, 16, height - 56, width - 32, 40)
	details.max_lines_visible = 1 if cover_mode else 2
	if details.get_theme_font_size("font_size") != (11 if cover_mode else 14):
		details.add_theme_font_size_override("font_size", 11 if cover_mode else 14)
	metadata.z_index = 2 if cover_mode else 0
	cover_button.z_index = 2 if cover_mode else 0
	mute_button.z_index = 2 if cover_mode else 0
	volume.z_index = 2 if cover_mode else 0
	cover_button.icon = VpxTheme.icon("expand" if cover_mode else "cover_mode", ceili(18 * ui_factor))
	Tooltips.set_text(cover_button, "Expand to float · Esc / Ctrl+Shift+C" if cover_mode else "Cover mode · Ctrl+Shift+C")


func _update_transport() -> void:
	var area := transport_overlay.get_rect()
	artwork_hovered = active and not busy and ((pointer_inside and area.has_point(pointer_position)) or keyboard_mode)
	if artwork_hovered and hint_remaining > 0:
		_dismiss_hint()
	hint.visible = active and hint_remaining > 0 and not artwork_hovered
	transport_overlay.visible = artwork_hovered
	for button in [previous_button, play_button, next_button]:
		button.visible = artwork_hovered
	if cover_mode:
		metadata.visible = artwork_hovered
		mute_button.visible = artwork_hovered
		volume.visible = artwork_hovered
		cover_button.visible = artwork_hovered


func _select_visualizer(mode: int) -> void:
	visualizer_mode = mode
	_close_menus(spectrum_button)
	if visualizer_mode != 0:
		Settings.apply("music_visualizer_mode", 2 if visualizer_mode == 2 else 0)
	desktop.main.music_visualizer.mini_enabled = visualizer_mode != 0 and not cover_mode
	desktop.main.window_session.state["mini_visualizer"] = visualizer_mode
	desktop.main.window_session._save_state()


func _toggle_cover() -> void:
	if busy or not active:
		return
	var pointer_screen := Vector2(get_window().position) + pointer_position * ui_factor
	_close_menus()
	_release_focus()
	cover_mode = not cover_mode
	desktop.main.window_session.state["mini_cover"] = cover_mode
	desktop.main.window_session._save_state()
	seeking = false
	adjusting_volume = false
	title_scroll_time = 0.0
	toolbar_idle = 0.0
	content_expansion = 0.0
	_fit_window(true)
	size = get_viewport().get_visible_rect().size / ui_factor
	pointer_position = (pointer_screen - Vector2(get_window().position)) / ui_factor
	pointer_inside = Rect2(Vector2.ZERO, size).has_point(pointer_position)
	_begin_hint()
	desktop.main.window_session.capture()
	_refresh()
	_update_toolbar(0.0)
	if keyboard_mode:
		(mute_button if play_button.disabled else play_button).grab_focus()


func _animate_controls(delta: float) -> void:
	hover_alpha = move_toward(hover_alpha, 1.0 if artwork_hovered else 0.0, delta / 0.12)
	reveal_alpha = move_toward(reveal_alpha, 1.0 if toolbar_alpha > 0.01 else 0.0, delta / 0.1)
	var show_transport := artwork_hovered or hover_alpha > 0.01
	transport_overlay.visible = show_transport
	transport_overlay.modulate.a = hover_alpha
	for button in [previous_button, play_button, next_button]:
		button.visible = show_transport
		button.modulate.a = hover_alpha
		button.mouse_filter = Control.MOUSE_FILTER_STOP if artwork_hovered else Control.MOUSE_FILTER_IGNORE
	var footer_alpha := toolbar_alpha if picture and not cover_mode else 1.0
	metadata.modulate.a = hover_alpha if cover_mode else footer_alpha
	if cover_mode:
		metadata.visible = show_transport
		for control in [mute_button, volume, cover_button]:
			control.visible = show_transport
			control.modulate.a *= hover_alpha
	for control in [progress, clock, duration]:
		control.modulate.a = footer_alpha
	for control in [spectrum, hint]:
		control.modulate.a = 1.0
	for control in [mute_button, volume, spectrum_button, subtitle_button, cover_button, fade_button, pin_button, restore_button, more_button]:
		control.modulate.a *= 1.0 if cover_mode else reveal_alpha
	visualizer_menu_alpha = move_toward(visualizer_menu_alpha, 1.0 if visualizer_menu.visible else 0.0, delta / 0.1)
	window_menu_alpha = move_toward(window_menu_alpha, 1.0 if window_menu.visible else 0.0, delta / 0.1)
	subtitle_menu_alpha = move_toward(subtitle_menu_alpha, 1.0 if subtitle_menu.visible else 0.0, delta / 0.1)
	subtitle_menu.modulate.a = subtitle_menu_alpha
	visualizer_menu.modulate.a = visualizer_menu_alpha
	window_menu.modulate.a = window_menu_alpha


func _favorite_path() -> String:
	var player: VPXPlayer = desktop.player
	return player.music_path if player._audio_only_playing() and not player.music_path.is_empty() else player.current_path


func _toggle_favorite() -> void:
	var source := _favorite_path()
	if source.is_empty():
		favorite_button.set_pressed_no_signal(false)
		return
	desktop.main.ui.set_favorite(source, favorite_button.button_pressed)
	_refresh_favorite()


func _refresh_favorite() -> void:
	var source := _favorite_path()
	var on := not source.is_empty() and Library.is_favorite(source)
	favorite_button.disabled = source.is_empty()
	favorite_button.set_pressed_no_signal(on)
	favorite_button.icon = VpxTheme.icon("star" if on else "star_outline", ceili(18 * ui_factor))
	favorite_button.add_theme_color_override("icon_normal_color", VpxTheme.FAVORITE if on else VpxTheme.MUTED)
	Tooltips.set_text(favorite_button, "Remove from favourites" if on else "Add to favourites")


func _update_toolbar(delta: float) -> void:
	var hovered := pointer_inside and Rect2(Vector2.ZERO, size).has_point(pointer_position)
	if hovered or seeking or adjusting_volume or keyboard_mode or _menu_open():
		toolbar_idle = 0.0
		toolbar_alpha = 1.0
	else:
		toolbar_idle += delta
		if toolbar_idle >= TOOLBAR_DELAY:
			toolbar_alpha = lerpf(toolbar_alpha, 0.0, 1.0 - exp(-delta * 14.0))
	var show := toolbar_alpha > 0.01
	var target_expansion := 0.0 if show or cover_mode or picture else 1.0
	var expansion_before := content_expansion
	content_expansion = target_expansion if delta == 0.0 else lerpf(content_expansion, target_expansion, 1.0 - exp(-delta * 12.0))
	if absf(content_expansion - target_expansion) < 0.001:
		content_expansion = target_expansion
	if not is_equal_approx(expansion_before, content_expansion):
		title_scroll_time = 0.0
		_layout()
		_update_transport()
		queue_redraw()
	var footer := not cover_mode and (show or not picture)
	metadata.visible = footer or (cover_mode and artwork_hovered)
	quality.visible = not cover_mode and not quality.text.is_empty()
	progress.visible = footer
	clock.visible = footer
	duration.visible = footer
	for control in [mute_button, volume, spectrum_button, subtitle_button, cover_button, fade_button, pin_button, restore_button, more_button]:
		if cover_mode:
			control.visible = artwork_hovered and control in [mute_button, volume, cover_button]
			control.modulate.a = (0.45 if control == volume and Settings.muted else 1.0)
		else:
			control.visible = show and (control != spectrum_button or not picture) and (control != subtitle_button or picture)
			control.modulate.a = toolbar_alpha * (0.45 if control == volume and Settings.muted else 1.0)


func _toggle_idle_fade() -> void:
	idle_fade = fade_button.button_pressed
	desktop.main.window_session.state["mini_idle_fade"] = idle_fade
	desktop.main.window_session._save_state()


func _update_appearance(delta: float) -> void:
	var hovered := pointer_inside and Rect2(Vector2.ZERO, size).has_point(pointer_position)
	var target := IDLE_OPACITY if idle_fade and not hovered and not seeking and not adjusting_volume and not keyboard_mode and not _menu_open() else 1.0
	current_opacity = lerpf(current_opacity, target, 1.0 - exp(-delta * (16.0 if target == 1.0 else 8.0)))
	if absf(current_opacity - target) < 0.001:
		current_opacity = target
	appearance_rect.size = get_viewport().get_visible_rect().size
	appearance_material.set_shader_parameter("bounds", appearance_rect.size)
	appearance_material.set_shader_parameter("corner_radius", WINDOW_RADIUS * ui_factor)
	appearance_material.set_shader_parameter("opacity", current_opacity)
	fade_button.set_pressed_no_signal(idle_fade)
	Tooltips.set_text(fade_button, "Idle fade on · 40% opacity away, full opacity on hover" if idle_fade else "Enable 40% idle opacity")


func _scroll_title() -> void:
	if title_scroll_distance < 1:
		title.position = Vector2.ZERO
		return
	var travel := title_scroll_distance / 18.0
	var time := fmod(title_scroll_time, travel * 2 + 4.0)
	var offset := 0.0
	if time > 2.0 and time < 2.0 + travel:
		offset = (time - 2.0) * 18.0
	elif time >= 2.0 + travel and time <= 4.0 + travel:
		offset = title_scroll_distance
	elif time > 4.0 + travel:
		offset = title_scroll_distance - (time - 4.0 - travel) * 18.0
	title.position = Vector2(-offset, 0) if title_scroll_horizontal else Vector2(0, -offset)


func _quality_text() -> String:
	if path.is_empty():
		return ""
	var player: VPXPlayer = desktop.player
	var tracks: Array = player.tracks.audio_tracks
	var choice: int = player.tracks.audio_choice
	var track: Dictionary = tracks[choice] if choice >= 0 and choice < tracks.size() else {}
	var codec := str(track.get("codec", "")).to_upper()
	var format := path.get_extension().to_upper() if not path.contains("://") else codec
	if format.is_empty():
		format = codec
	var parts := PackedStringArray()
	if not format.is_empty():
		parts.append(format)
	var bytes := player.file_bytes if path == player.current_path else MediaInfo.file_size(path)
	var length := player.get_stream_length()
	if bytes > 0 and length > 0.1 and not player.is_live():
		var kbps := bytes * 8.0 / length / 1000.0
		parts.append("%.2f Mbps" % (kbps / 1000.0) if kbps >= 1000 else "%d kbps" % roundi(kbps))
	var rate := int(track.get("sample_rate", 0))
	if rate > 0:
		parts.append("%s kHz" % String.num(rate / 1000.0, 1).trim_suffix(".0"))
	return " · ".join(parts)


func _draw() -> void:
	if not active:
		return
	if not picture:
		if cover_mode:
			draw_rect(Rect2(Vector2.ZERO, size), VpxTheme.SURFACE_1)
		else:
			draw_texture_rect(gradient, Rect2(Vector2.ZERO, size), false)
			draw_style_box(VpxTheme.outlined(VpxTheme.SURFACE_2, VpxTheme.RIM_BORDER, 1, VpxTheme.concentric(ART_RADIUS, 1), 0, 0), artwork.get_rect().grow(1))
	else:
		var frame := _picture_frame()
		for bar in [Rect2(0, 0, size.x, frame.position.y), Rect2(0, frame.end.y, size.x, size.y - frame.end.y), Rect2(0, frame.position.y, frame.position.x, frame.size.y), Rect2(frame.end.x, frame.position.y, size.x - frame.end.x, frame.size.y)]:
			if bar.size.x > 0.0 and bar.size.y > 0.0:
				draw_rect(bar.grow(0.5), Color.BLACK)
	if picture and not cover_mode and toolbar_alpha > 0.01:
		var top := size.y - FOOTER - 40.0
		var clear := Color(VpxTheme.SCRIM, 0.0)
		var shade := Color(VpxTheme.SCRIM, 0.82 * toolbar_alpha)
		draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, size.y), Vector2(0, size.y)]), PackedColorArray([clear, clear, shade, shade]))
	if not cover_mode and toolbar_alpha > 0.01:
		var pill_radius := VpxTheme.concentric(BUTTON_RADIUS, PILL_PAD)
		var pill_border := Color(VpxTheme.RIM_BORDER.r, VpxTheme.RIM_BORDER.g, VpxTheme.RIM_BORDER.b, VpxTheme.RIM_BORDER.a * toolbar_alpha)
		var pill_box := VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.72 * toolbar_alpha), pill_border, 1, pill_radius, 0, 0)
		for area in [Rect2(size.x - 284, size.y - 96, 76, 40), Rect2(size.x - 192, size.y - 96, 76, 40)]:
			draw_style_box(pill_box, area)
		draw_line(Vector2(size.x - 102, size.y - 90), Vector2(size.x - 102, size.y - 62), Color(VpxTheme.TEXT, 0.14 * toolbar_alpha), 1)
	draw_style_box(VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.RIM_BORDER, 1, WINDOW_RADIUS, 0, 0), Rect2(Vector2.ZERO, size))


func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.double_click:
			if cover_mode:
				_toggle_cover()
			else:
				await leave()
		elif DisplayServer.get_name() != "headless":
			DisplayServer.window_start_drag()
		accept_event()


func _pin() -> void:
	desktop.main.window_session.pin_mini(pin_button.button_pressed)


func _mute() -> void:
	var muted := Settings.muted or Settings.volume == 0
	Settings.apply("muted", not muted)
	if muted and Settings.volume == 0:
		Settings.apply("volume", 50)


func _track(direction: int) -> void:
	if desktop.player._audio_only_playing():
		desktop.main.ui.play_music_neighbor(direction)
	else:
		desktop.main.step_file(direction)


func _time(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	if total >= 3600:
		return "%d:%02d:%02d" % [total / 3600, total / 60 % 60, total % 60]
	return "%d:%02d" % [total / 60, total % 60]


func _input(event: InputEvent) -> void:
	if not active and not busy:
		return
	if (event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed)) and keyboard_mode:
		keyboard_mode = false
		_release_focus()
	if event is InputEventMouse:
		pointer_inside = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(event.position)
		pointer_position = get_global_transform_with_canvas().affine_inverse() * event.position
		_update_transport()
		_update_toolbar(0.0)
	if busy:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		var point: Vector2 = event.position
		if visualizer_menu.visible and not visualizer_menu.get_global_rect().has_point(point) and not spectrum_button.get_global_rect().has_point(point):
			_close_menus()
		if window_menu.visible and not window_menu.get_global_rect().has_point(point) and not more_button.get_global_rect().has_point(point):
			_close_menus()
		if subtitle_menu.visible and not subtitle_menu.get_global_rect().has_point(point) and not subtitle_button.get_global_rect().has_point(point):
			_close_menus()
		if volume.get_global_rect().grow(12).has_point(point) or mute_button.get_global_rect().has_point(point):
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				Settings.apply("volume", clampi(Settings.volume + (5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -5), 0, 100))
				if Settings.volume > 0 and Settings.muted:
					Settings.apply("muted", false)
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_mute()
				get_viewport().set_input_as_handled()
	if event is not InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	if _keyboard_input(event):
		return
	match event.keycode:
		KEY_ESCAPE:
			if cover_mode:
				_toggle_cover()
			else:
				await leave()
		KEY_C:
			if event.ctrl_pressed and event.shift_pressed:
				_toggle_cover()
		KEY_M:
			if event.ctrl_pressed and event.shift_pressed:
				leave()
			else:
				_mute()
		KEY_V:
			_cycle_subtitles(-1 if event.shift_pressed else 1)
		KEY_SPACE, KEY_K:
			desktop.player.toggle_pause()
		KEY_LEFT, KEY_RIGHT:
			desktop.player.seek_relative((-1 if event.keycode == KEY_LEFT else 1) * (60.0 if event.shift_pressed else 10.0))
		KEY_UP, KEY_DOWN:
			Settings.apply("volume", clampi(Settings.volume + (5 if event.keycode == KEY_UP else -5), 0, 100))
			if Settings.volume > 0 and event.keycode == KEY_UP:
				Settings.apply("muted", false)
		KEY_N, KEY_PAGEDOWN:
			_track(1)
		KEY_P, KEY_PAGEUP:
			_track(-1)
		KEY_F11:
			await leave()
			desktop.toggle_fullscreen()
		KEY_ENTER:
			if event.alt_pressed:
				await leave()
				desktop.toggle_fullscreen()


func _menu_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.z_index = 5
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := VpxTheme.outlined(VpxTheme.SURFACE_2, VpxTheme.BORDER_STRONG, 1, VpxTheme.concentric(BUTTON_RADIUS, MENU_PAD), MENU_PAD, MENU_PAD)
	style.shadow_color = VpxTheme.SHADOW
	style.shadow_size = 12
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	return panel


func _toggle_visualizer_menu() -> void:
	var opening := not visualizer_menu.visible
	_close_menus()
	visualizer_menu.visible = opening
	if opening and keyboard_mode:
		visualizer_options[visualizer_mode].grab_focus()


func _menu_open() -> bool:
	return visualizer_menu.visible or window_menu.visible or subtitle_menu.visible


func _toggle_subtitle_menu() -> void:
	var opening := not subtitle_menu.visible
	_close_menus()
	if not opening:
		return
	for option in subtitle_options:
		option.queue_free()
	subtitle_options.clear()
	var tracks: Node = desktop.player.tracks
	var labels := PackedStringArray()
	for choice in range(-1, tracks.subtitle_tracks.size()):
		labels.append(tracks.subtitle_label(choice))
	for choice in range(-1, tracks.subtitle_tracks.size()):
		var label := labels[choice + 1]
		if labels.count(label) > 1:
			var track: Dictionary = tracks.subtitle_tracks[choice]
			label += " · " + (str(track["path"]).get_file() if track["kind"] == "external" else "Stream %d" % track["index"])
		var option := _button("check" if choice == tracks.subtitle_choice else "radio_unchecked", label, _select_subtitle.bind(choice))
		option.icon = VpxTheme.icon(str(option.get_meta("mini_icon")), ceili(16 * ui_factor))
		_style_menu_button(option, label, minf(size.x - 72, 280))
		_set_menu_option_selected(option, choice == tracks.subtitle_choice)
		option.reparent(subtitle_choices)
		subtitle_options.append(option)
	subtitle_menu.visible = true
	_layout()
	subtitle_reveal = subtitle_options[tracks.subtitle_choice + 1]
	if keyboard_mode:
		subtitle_reveal.grab_focus()


func _select_subtitle(choice: int) -> void:
	_close_menus(subtitle_button)
	desktop.player.tracks.select_subtitle(choice)


func _toggle_window_menu() -> void:
	var opening := not window_menu.visible
	_close_menus()
	window_menu.visible = opening
	if opening and keyboard_mode:
		minimize_button.grab_focus()


func _close_menus(return_focus: Control = null) -> void:
	if visualizer_menu != null:
		visualizer_menu.hide()
	if window_menu != null:
		window_menu.hide()
	if subtitle_menu != null:
		subtitle_menu.hide()
		subtitle_reveal = null
	if keyboard_mode and return_focus != null:
		return_focus.grab_focus()


func _release_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()


func _keyboard_controls() -> Array[Control]:
	var controls: Array[Control] = []
	if visualizer_menu.visible:
		for option in visualizer_options:
			controls.append(option)
	elif subtitle_menu.visible:
		controls.assign(subtitle_options)
	elif window_menu.visible:
		controls.assign([minimize_button, close_button])
	else:
		controls.assign([play_button, previous_button, next_button, favorite_button])
		if not cover_mode:
			controls.append(progress)
		controls.append(mute_button)
		controls.append(volume)
		if not cover_mode and not picture:
			controls.append(spectrum_button)
		if not cover_mode and picture:
			controls.append(subtitle_button)
		controls.append(cover_button)
		if not cover_mode:
			controls.append_array([fade_button, pin_button, restore_button, more_button])
	return controls.filter(func(control: Control) -> bool: return control.is_visible_in_tree() and (control is not BaseButton or not control.disabled) and (control != progress or progress.editable))


func _keyboard_input(event: InputEventKey) -> bool:
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return false
	if event.keycode == KEY_TAB:
		var was_keyboard := keyboard_mode
		keyboard_mode = true
		_dismiss_hint()
		_update_transport()
		_update_toolbar(0.0)
		var controls := _keyboard_controls()
		if not controls.is_empty():
			var current := controls.find(get_viewport().gui_get_focus_owner()) if was_keyboard else -1
			var next := posmod(current + (-1 if event.shift_pressed else 1), controls.size()) if current >= 0 else controls.size() - 1 if event.shift_pressed else 0
			controls[next].grab_focus()
		return true
	if event.keycode == KEY_ESCAPE and _menu_open():
		_close_menus(spectrum_button if visualizer_menu.visible else subtitle_button if subtitle_menu.visible else more_button)
		return true
	if not keyboard_mode:
		return false
	var focused := get_viewport().gui_get_focus_owner()
	if event.keycode in [KEY_UP, KEY_DOWN] and _menu_open():
		var choices := _keyboard_controls()
		if not choices.is_empty():
			choices[posmod(choices.find(focused) + (-1 if event.keycode == KEY_UP else 1), choices.size())].grab_focus()
		return true
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and focused is Button:
		if focused.toggle_mode:
			focused.button_pressed = not focused.button_pressed
		focused.pressed.emit()
		return true
	if focused == progress and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END]:
		var target: float = 0.0 if event.keycode == KEY_HOME else progress.max_value if event.keycode == KEY_END else desktop.player.stream_position + (-5 if event.keycode == KEY_LEFT else 5)
		desktop.player.seek_to(clampf(target, 0, progress.max_value))
		return true
	if focused == volume and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_HOME, KEY_END]:
		volume.value = 0 if event.keycode == KEY_HOME else 100 if event.keycode == KEY_END else volume.value + (-5 if event.keycode in [KEY_LEFT, KEY_DOWN] else 5)
		return true
	return false


func _begin_hint() -> void:
	var key := "nano_controls_hint_seen" if cover_mode else "mini_controls_hint_seen"
	hint_remaining = 0.0 if bool(desktop.main.window_session.state.get(key, false)) else 5.0


func _dismiss_hint() -> void:
	hint_remaining = 0.0
	hint.hide()
	var key := "nano_controls_hint_seen" if cover_mode else "mini_controls_hint_seen"
	if not bool(desktop.main.window_session.state.get(key, false)):
		desktop.main.window_session.state[key] = true
		desktop.main.window_session._save_state()


func _track_metadata() -> Dictionary:
	var player: VPXPlayer = desktop.player
	if not path.is_empty() and player.radio.path == path:
		return player.radio.metadata
	var raw: Variant = player.stream_metadata.get("radio_tags", player.stream_metadata.get("tags", {}))
	var tags := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if raw[key] is String:
				tags[str(key).to_lower()] = str(raw[key]).strip_edges().left(4096)
	var result := {}
	for key: String in ["title", "artist", "album"]:
		var value := str(tags.get(key, ""))
		if value.is_empty() and key == "artist":
			value = str(tags.get("album_artist", tags.get("albumartist", "")))
		if not value.is_empty():
			result[key] = value
	return result
