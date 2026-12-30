extends RefCounted

const MusicStyle := preload("res://scripts/music_controls_style.gd")
const SURFACE_TOP := Color("161616")
const SURFACE_BOTTOM := Color("111111")
const BORDER_FAINT := Color(1.0, 1.0, 1.0, 0.08)
const WELL_BG := Color(0.055, 0.055, 0.055, 0.82)
const WELL_BORDER := Color(1.0, 1.0, 1.0, 0.06)
const TRACK_BG := Color(1.0, 1.0, 1.0, 0.14)
const OVERLAY_BG := Color(0.04, 0.04, 0.04, 0.62)


static func make_background_gradient() -> GradientTexture2D:
	var gradient := GradientTexture2D.new()
	gradient.width = 16
	gradient.height = 256
	gradient.fill_from = Vector2(0.0, 0.0)
	gradient.fill_to = Vector2(0.0, 1.0)
	gradient.gradient = Gradient.new()
	gradient.gradient.colors = PackedColorArray([SURFACE_TOP, SURFACE_BOTTOM])
	gradient.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	return gradient


static func draw_surface(mp: Control) -> void:
	if not mp.picture:
		if mp.cover_mode:
			mp.draw_rect(Rect2(Vector2.ZERO, mp.size), VpxTheme.SURFACE_0)
		else:
			mp.draw_texture_rect(mp.gradient, Rect2(Vector2.ZERO, mp.size), false)
			var art_box := VpxTheme.outlined(VpxTheme.SURFACE_1, VpxTheme.RIM_BORDER, 1, VpxTheme.concentric(mp.ART_RADIUS, 1), 0, 0)
			art_box.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
			art_box.shadow_size = 10
			art_box.shadow_offset = Vector2(0.0, 4.0)
			mp.draw_style_box(art_box, mp.artwork.get_rect().grow(1))
			if mp.spectrum.visible and mp.spectrum.size.x > 12.0 and mp.spectrum.size.y > 12.0:
				var well_box := VpxTheme.outlined(WELL_BG, WELL_BORDER, 1, 10, 0, 0)
				mp.draw_style_box(well_box, mp.spectrum.get_rect())
	else:
		var frame: Rect2 = mp._picture_frame()
		for bar in [Rect2(0, 0, mp.size.x, frame.position.y), Rect2(0, frame.end.y, mp.size.x, mp.size.y - frame.end.y), Rect2(0, frame.position.y, frame.position.x, frame.size.y), Rect2(frame.end.x, frame.position.y, mp.size.x - frame.end.x, frame.size.y)]:
			if bar.size.x > 0.0 and bar.size.y > 0.0:
				mp.draw_rect(bar.grow(0.5), Color.BLACK)
	if mp.picture and not mp.cover_mode and mp.toolbar_alpha > 0.01:
		var top: float = mp.size.y - mp.FOOTER - 40.0
		var clear := Color(0.04, 0.04, 0.04, 0.0)
		var shade := Color(0.04, 0.04, 0.04, 0.86 * mp.toolbar_alpha)
		mp.draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(mp.size.x, top), Vector2(mp.size.x, mp.size.y), Vector2(0, mp.size.y)]), PackedColorArray([clear, clear, shade, shade]))
	if not mp.cover_mode and mp.toolbar_alpha > 0.01:
		var pill_radius := VpxTheme.concentric(mp.BUTTON_RADIUS, mp.PILL_PAD)
		var pill_border := Color(1.0, 1.0, 1.0, 0.08 * mp.toolbar_alpha)
		var pill_bg := Color(VpxTheme.SURFACE_1, 0.92 * mp.toolbar_alpha)
		var pill_box := VpxTheme.outlined(pill_bg, pill_border, 1, pill_radius, 0, 0)
		for area in [Rect2(mp.size.x - 284, mp.size.y - 96, 76, 40), Rect2(mp.size.x - 192, mp.size.y - 96, 76, 40)]:
			mp.draw_style_box(pill_box, area)
		mp.draw_line(Vector2(mp.size.x - 102, mp.size.y - 88), Vector2(mp.size.x - 102, mp.size.y - 64), Color(1.0, 1.0, 1.0, 0.09 * mp.toolbar_alpha), 1.0)
	mp.draw_style_box(VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.RIM_BORDER, 1, mp.WINDOW_RADIUS, 0, 0), Rect2(Vector2.ZERO, mp.size))


static func style_favorite_button(button: Button, radius: int) -> void:
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.SURFACE_3, 0.88), VpxTheme.RIM_BORDER, 1, radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.14), Color(VpxTheme.FAVORITE, 0.42), 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.22), Color(VpxTheme.FAVORITE, 0.68), 1, radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, radius, 0, 0))
	button.add_theme_color_override("icon_hover_color", VpxTheme.FAVORITE)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.FAVORITE)
	button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.FAVORITE)
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)


static func style_toggle_button(button: Button, radius: int) -> void:
	button.toggle_mode = true
	button.add_theme_stylebox_override("pressed", VpxTheme.flat(Color(VpxTheme.ACCENT, 0.18), radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.flat(Color(VpxTheme.ACCENT, 0.28), radius, 0, 0))
	button.add_theme_color_override("icon_pressed_color", VpxTheme.ACCENT_HOVER)
	button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.ACCENT_HOVER)


static func style_transport_secondary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.84), VpxTheme.RIM_BORDER, 1, 18, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.SURFACE_3, 0.94), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.HOVER, 0.96), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.HOVER, 0.96), VpxTheme.BORDER_STRONG, 1, 18, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.40), BORDER_FAINT, 1, 18, 0, 0))
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, 18, 0, 0))
	for state_name in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("icon_" + state_name + "_color", VpxTheme.TEXT)
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)


static func style_play_button(button: Button) -> void:
	var normal := VpxTheme.flat(VpxTheme.ACCENT, 26, 0, 0)
	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	normal.shadow_size = 10
	normal.shadow_offset = Vector2(0.0, 3.0)
	var hover := VpxTheme.outlined(VpxTheme.ACCENT_HOVER, Color(1.0, 1.0, 1.0, 0.24), 1, 26, 0, 0)
	hover.shadow_color = normal.shadow_color
	hover.shadow_size = 10
	hover.shadow_offset = normal.shadow_offset
	var pressed := VpxTheme.flat(VpxTheme.ACCENT.darkened(0.08), 26, 0, 0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, 26, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(Color(VpxTheme.ACCENT, 0.35), 26, 0, 0))
	for role in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.ON_ACCENT)


static func style_slider(slider: HSlider) -> void:
	slider.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, 6, 0, 0))
	slider.add_theme_stylebox_override("slider", VpxTheme.flat(TRACK_BG, 2, 0, 2))
	slider.add_theme_stylebox_override("grabber_area", VpxTheme.flat(VpxTheme.ACCENT, 2, 0, 2))
	slider.add_theme_stylebox_override("grabber_area_highlight", VpxTheme.flat(VpxTheme.ACCENT_HOVER, 2, 0, 2))
	slider.add_theme_icon_override("grabber", MusicStyle.clean_circle(VpxTheme.TEXT, 12, 0.26))
	slider.add_theme_icon_override("grabber_highlight", MusicStyle.clean_circle(VpxTheme.ACCENT_HOVER, 14, 0.32))
	slider.add_theme_icon_override("grabber_disabled", MusicStyle.clean_circle(VpxTheme.FAINT, 8, 0.16))


static func menu_panel_style(button_radius: int, menu_pad: int) -> StyleBoxFlat:
	var style := VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.97), VpxTheme.RIM_BORDER, 1, VpxTheme.concentric(button_radius, menu_pad), menu_pad, menu_pad)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.54)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0.0, 6.0)
	return style


static func style_menu_button(button: Button, text: String, min_width: float, radius: int) -> void:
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
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 10, 6))
	button.add_theme_stylebox_override("hover", VpxTheme.flat(Color(1.0, 1.0, 1.0, 0.07), radius, 10, 6))
	button.add_theme_stylebox_override("pressed", VpxTheme.flat(Color(1.0, 1.0, 1.0, 0.12), radius, 10, 6))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.flat(Color(1.0, 1.0, 1.0, 0.12), radius, 10, 6))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 10, 6))
	button.add_theme_stylebox_override("focus", VpxTheme.outlined(VpxTheme.TRANSPARENT, VpxTheme.FOCUS, 2, radius, 10, 6))
	for role in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.TEXT)
	button.add_theme_color_override("icon_normal_color", VpxTheme.FAINT)
	for role in ["icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.TEXT)


static func set_menu_option_selected(button: Button, selected: bool, radius: int) -> void:
	var color := VpxTheme.ACCENT_HOVER if selected else VpxTheme.TEXT
	var icon_color := VpxTheme.ACCENT_HOVER if selected else VpxTheme.FAINT
	var hover_color := VpxTheme.ACCENT_HOVER if selected else VpxTheme.TEXT
	var normal_box := VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.15), Color(VpxTheme.ACCENT, 0.38), 1, radius, 10, 6) if selected else VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 10, 6)
	var hover_box := VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.22), Color(VpxTheme.ACCENT_HOVER, 0.55), 1, radius, 10, 6) if selected else VpxTheme.flat(Color(1.0, 1.0, 1.0, 0.07), radius, 10, 6)
	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_hover_color", hover_color)
	button.add_theme_color_override("font_focus_color", hover_color)
	button.add_theme_color_override("icon_normal_color", icon_color)
	button.add_theme_color_override("icon_hover_color", hover_color)
	button.add_theme_color_override("icon_focus_color", hover_color)


static func sync_subtitle_option(option: Button, selected: bool, ui_factor: float, radius: int) -> void:
	var icon_name := "check" if selected else "radio_unchecked"
	option.set_meta("mini_icon", icon_name)
	option.icon = VpxTheme.icon(icon_name, ceili(16 * ui_factor))
	set_menu_option_selected(option, selected, radius)


static func sync_accent_styles(mp: Control) -> void:
	style_toggle_button(mp.pin_button, mp.BUTTON_RADIUS)
	style_toggle_button(mp.fade_button, mp.BUTTON_RADIUS)
	style_play_button(mp.play_button)
	style_slider(mp.progress)
	style_slider(mp.volume)
	if mp.subtitle_menu != null and mp.subtitle_menu.visible:
		var chosen: int = mp.desktop.player.tracks.subtitle_choice
		for i in mp.subtitle_options.size():
			var option: Button = mp.subtitle_options[i]
			if is_instance_valid(option):
				sync_subtitle_option(option, i - 1 == chosen, mp.ui_factor, mp.BUTTON_RADIUS)
