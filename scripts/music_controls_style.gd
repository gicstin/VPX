extends RefCounted

const BORDER_FAINT := Color(1.0, 1.0, 1.0, 0.08)
const TRACK_BG := Color(1.0, 1.0, 1.0, 0.14)
const HOVER_FILL := Color(VpxTheme.SURFACE_3, 0.88)
const TRANSPORT_BG := Color(VpxTheme.SURFACE_2, 0.92)
const STYLE_BTN_BG := Color(VpxTheme.SURFACE_2, 0.55)
const WELL_BG := Color(VpxTheme.SURFACE_0, 0.88)


class InsetRow extends HBoxContainer:
	var fill_color := Color(VpxTheme.SURFACE_0, 0.78)
	var border_color := BORDER_FAINT
	var corner_radius := 8

	func _draw() -> void:
		var box := VpxTheme.outlined(fill_color, border_color, 1, corner_radius, 0, 0)
		draw_style_box(box, Rect2(Vector2.ZERO, size))


static func clean_circle(color: Color, size: int, rim_alpha := 0.28) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.6" fill="#%s" stroke="#000000" stroke-opacity="%.2f" stroke-width="1.6"/></svg>' % [size, size, color.to_html(false), rim_alpha]
	return DPITexture.create_from_string(svg, 1.0)


static func panel_style(is_collapsed: bool, outer_radius: int) -> StyleBoxFlat:
	var vr := VpxTheme.is_vr()
	var mh := 0 if is_collapsed else (16 if vr else 14)
	var mv := 0 if is_collapsed else (14 if vr else 12)
	var bg := Color(VpxTheme.SURFACE_0 if is_collapsed else VpxTheme.SURFACE_1, 0.94)
	var box := VpxTheme.outlined(bg, VpxTheme.RIM_BORDER, 1, outer_radius, mh, mv)
	if not vr:
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.44)
		box.shadow_size = 16
		box.shadow_offset = Vector2(0.0, 6.0)
	return box


static func spectrum_frame_style(inner_radius: int) -> StyleBoxFlat:
	return VpxTheme.outlined(WELL_BG, BORDER_FAINT, 1, inner_radius, 0, 0)


static func style_cover_button(button: Button, size_px: int, icon_sz: int, radius: int) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2.ONE * size_px
	button.add_theme_constant_override("icon_max_width", icon_sz)
	button.add_theme_stylebox_override("normal", VpxTheme.outlined(VpxTheme.SURFACE_2, VpxTheme.RIM_BORDER, 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.outlined(VpxTheme.SURFACE_1, BORDER_FAINT, 1, radius, 0, 0))
	button.add_theme_color_override("icon_normal_color", VpxTheme.MUTED)
	button.add_theme_color_override("icon_hover_color", VpxTheme.TEXT)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.TEXT)


static func style_preview_button(button: Button, size_px: float, icon_sz: int, outer_radius: int) -> void:
	button.custom_minimum_size = Vector2.ONE * size_px
	button.add_theme_constant_override("icon_max_width", icon_sz)
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, outer_radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(1.0, 1.0, 1.0, 0.06), VpxTheme.BORDER_STRONG, 1, outer_radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(1.0, 1.0, 1.0, 0.10), VpxTheme.BORDER_STRONG, 1, outer_radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(1.0, 1.0, 1.0, 0.10), VpxTheme.BORDER_STRONG, 1, outer_radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, outer_radius, 0, 0))
	button.add_theme_color_override("icon_normal_color", VpxTheme.MUTED)
	button.add_theme_color_override("icon_hover_color", VpxTheme.TEXT)


static func style_action_button(button: Button, hit: int, icon_sz: int, radius: int) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(hit, hit)
	button.add_theme_constant_override("icon_max_width", icon_sz)
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(HOVER_FILL, VpxTheme.RIM_BORDER, 1, radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.16), Color(VpxTheme.ACCENT, 0.42), 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.24), Color(VpxTheme.ACCENT_HOVER, 0.62), 1, radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_color_override("icon_normal_color", VpxTheme.MUTED)
	button.add_theme_color_override("icon_hover_color", VpxTheme.TEXT)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.ACCENT_HOVER)
	button.add_theme_color_override("icon_hover_pressed_color", VpxTheme.ACCENT_HOVER)
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)


static func style_favorite_button(button: Button, hit: int, icon_sz: int, radius: int) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(hit, hit)
	button.add_theme_constant_override("icon_max_width", icon_sz)
	button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(HOVER_FILL, VpxTheme.RIM_BORDER, 1, radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.14), Color(VpxTheme.FAVORITE, 0.42), 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.22), Color(VpxTheme.FAVORITE, 0.68), 1, radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, radius, 0, 0))
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)


static func style_rate_button(button: Button, rating: int, hit: int) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", VpxTheme.font_small() if VpxTheme.is_vr() else VpxTheme.font_caption())
	if rating > 0:
		button.text = "★ %d" % rating
		button.custom_minimum_size = Vector2(hit + 14, hit)
		button.add_theme_color_override("font_color", VpxTheme.FAVORITE)
		button.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
		button.add_theme_color_override("font_pressed_color", VpxTheme.TEXT)
		button.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.14), Color(VpxTheme.FAVORITE, 0.46), 1, 999, 10, 0))
		button.add_theme_stylebox_override("hover", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.24), VpxTheme.FAVORITE, 1, 999, 10, 0))
		button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.30), VpxTheme.FAVORITE, 1, 999, 10, 0))
		button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, 999, 10, 0))
	else:
		button.text = "☆"
		button.custom_minimum_size = Vector2(hit, hit)
		button.add_theme_color_override("font_color", VpxTheme.MUTED)
		button.add_theme_color_override("font_hover_color", VpxTheme.FAVORITE)
		button.add_theme_color_override("font_pressed_color", VpxTheme.FAVORITE)
		button.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, 999, 8, 0))
		button.add_theme_stylebox_override("hover", VpxTheme.outlined(HOVER_FILL, VpxTheme.RIM_BORDER, 1, 999, 8, 0))
		button.add_theme_stylebox_override("pressed", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, 999, 8, 0))
		button.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, 999, 8, 0))


static func style_transport_button(button: Button, hit: int, icon_sz: int, radius: int, secondary := false) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(hit, hit)
	button.add_theme_constant_override("icon_max_width", icon_sz)
	var bg := STYLE_BTN_BG if secondary else TRANSPORT_BG
	var border := BORDER_FAINT if secondary else VpxTheme.RIM_BORDER
	button.add_theme_stylebox_override("normal", VpxTheme.outlined(bg, border, 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("pressed", VpxTheme.outlined(VpxTheme.HOVER, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(VpxTheme.HOVER, VpxTheme.BORDER_STRONG, 1, radius, 0, 0))
	button.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.55), BORDER_FAINT, 1, radius, 0, 0))
	button.add_theme_color_override("icon_normal_color", VpxTheme.MUTED if secondary else VpxTheme.TEXT)
	button.add_theme_color_override("icon_hover_color", VpxTheme.TEXT)
	button.add_theme_color_override("icon_pressed_color", VpxTheme.TEXT)
	button.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)


static func style_play_button(button: Button, size_px: int, icon_sz: int) -> void:
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2.ONE * size_px
	button.add_theme_constant_override("icon_max_width", icon_sz)
	var normal := VpxTheme.flat(VpxTheme.ACCENT, 999, 0, 0)
	var hover := VpxTheme.outlined(VpxTheme.ACCENT_HOVER, Color(1.0, 1.0, 1.0, 0.24), 1, 999, 0, 0)
	var pressed := VpxTheme.flat(VpxTheme.ACCENT.darkened(0.08), 999, 0, 0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("disabled", VpxTheme.flat(Color(VpxTheme.ACCENT, 0.35), 999, 0, 0))
	for role in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(role, VpxTheme.ON_ACCENT)


static func style_slider(slider: HSlider) -> void:
	var vr := VpxTheme.is_vr()
	var margin_v := 3 if vr else 2
	var radius := 3 if vr else 2
	slider.custom_minimum_size.y = 32 if vr else 24
	slider.add_theme_stylebox_override("slider", VpxTheme.flat(TRACK_BG, radius, 0, margin_v))
	slider.add_theme_stylebox_override("grabber_area", VpxTheme.flat(VpxTheme.ACCENT, radius, 0, margin_v))
	slider.add_theme_stylebox_override("grabber_area_highlight", VpxTheme.flat(VpxTheme.ACCENT_HOVER, radius, 0, margin_v))
	slider.add_theme_icon_override("grabber", clean_circle(VpxTheme.TEXT, 22 if vr else 14, 0.32))
	slider.add_theme_icon_override("grabber_highlight", clean_circle(VpxTheme.ACCENT_HOVER, 28 if vr else 18, 0.35))
	slider.add_theme_icon_override("grabber_disabled", clean_circle(VpxTheme.FAINT, 18 if vr else 12, 0.20))


static func make_v_divider() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = BORDER_FAINT
	sep.custom_minimum_size = Vector2(1, 22)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep.visible = false
	return sep


static func make_h_divider() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = BORDER_FAINT
	sep.custom_minimum_size = Vector2(0, 1)
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep.visible = false
	return sep
