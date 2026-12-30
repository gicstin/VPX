extends RefCounted

const Icons := preload("res://scripts/icons.gd")

static var _pending_themes: Dictionary = {}
static var _flush_scheduled := false


static func _sb(theme: Theme, state: StringName, type: StringName, bg: Variant = null, border: Variant = null) -> void:
	if not theme.has_stylebox(state, type):
		return
	var box := theme.get_stylebox(state, type) as StyleBoxFlat
	if box == null:
		return
	var prev := box.is_blocking_signals()
	box.set_block_signals(true)
	if bg != null:
		box.bg_color = bg
	if border != null:
		box.border_color = border
	box.set_block_signals(prev)


static func _btn_pressed_colors(theme: Theme, type: StringName, color: Color) -> void:
	theme.set_color(&"font_pressed_color", type, color)
	theme.set_color(&"font_hover_pressed_color", type, color)
	theme.set_color(&"icon_pressed_color", type, color)
	theme.set_color(&"icon_hover_pressed_color", type, color)


static func _btn_all_colors(theme: Theme, type: StringName, color: Color) -> void:
	for role: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color", &"icon_normal_color", &"icon_hover_color", &"icon_focus_color", &"icon_pressed_color", &"icon_hover_pressed_color"]:
		theme.set_color(role, type, color)


static func _update_circle(theme: Theme, key: StringName, type: StringName, center: Color, rim: Color) -> void:
	if not theme.has_icon(key, type):
		return
	var tex := theme.get_icon(key, type) as GradientTexture2D
	if tex == null or tex.gradient == null:
		return
	var prev_t := tex.is_blocking_signals()
	var prev_g := tex.gradient.is_blocking_signals()
	tex.set_block_signals(true)
	tex.gradient.set_block_signals(true)
	tex.gradient.colors = PackedColorArray([center, center, rim, rim, Color(rim, 0.0)])
	tex.gradient.set_block_signals(prev_g)
	tex.set_block_signals(prev_t)


static func _flush_pending() -> void:
	_flush_scheduled = false
	var list := _pending_themes.values()
	_pending_themes.clear()
	for ref: WeakRef in list:
		var theme := ref.get_ref() as Theme
		if theme != null:
			theme.emit_changed()


static func apply_to_theme(theme: Theme, accent: Color, accent_hover: Color, accent_soft: Color, on_accent: Color, text_col: Color, muted: Color, faint: Color, rim_border: Color) -> void:
	var prev_block := theme.is_blocking_signals()
	theme.set_block_signals(true)

	_sb(theme, &"hover", &"Button", null, accent_hover)
	_sb(theme, &"pressed", &"Button", accent)
	_sb(theme, &"hover_pressed", &"Button", accent_hover, on_accent)
	_btn_pressed_colors(theme, &"Button", on_accent)

	_sb(theme, &"normal", &"PrimaryButton", accent)
	_sb(theme, &"hover", &"PrimaryButton", accent_hover, on_accent)
	_sb(theme, &"pressed", &"PrimaryButton", accent_hover)
	_sb(theme, &"hover_pressed", &"PrimaryButton", accent_hover, on_accent)
	_btn_all_colors(theme, &"PrimaryButton", on_accent)

	for s: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		_sb(theme, s, &"OptionButton", null, accent_hover)
		_sb(theme, s, &"ValueButton", null, accent_hover)

	_sb(theme, &"pressed", &"NavItem", accent_soft, accent)
	_sb(theme, &"hover_pressed", &"NavItem", accent_soft, accent_hover)
	_btn_pressed_colors(theme, &"NavItem", accent_hover)

	_sb(theme, &"hover", &"CollapsibleHeader", null, accent_hover)
	_sb(theme, &"hover_pressed", &"CollapsibleHeader", null, accent_hover)
	_btn_pressed_colors(theme, &"CollapsibleHeader", accent_hover)

	_sb(theme, &"hover", &"Crumb", null, accent_hover)
	_sb(theme, &"hover_pressed", &"Crumb", null, accent_hover)

	_sb(theme, &"hover", &"IconButton", null, accent_hover)
	_sb(theme, &"pressed", &"IconButton", accent)
	_sb(theme, &"hover_pressed", &"IconButton", accent_hover, on_accent)
	_btn_pressed_colors(theme, &"IconButton", on_accent)

	_sb(theme, &"hover", &"FlatIcon", null, accent_hover)
	_sb(theme, &"pressed", &"FlatIcon", accent_soft)
	_sb(theme, &"hover_pressed", &"FlatIcon", accent_soft, accent_hover)
	_btn_pressed_colors(theme, &"FlatIcon", accent_hover)

	_sb(theme, &"normal", &"PlayButton", accent)
	_sb(theme, &"hover", &"PlayButton", accent_hover, on_accent)
	_sb(theme, &"pressed", &"PlayButton", accent_hover)
	_sb(theme, &"hover_pressed", &"PlayButton", accent_hover, on_accent)
	_btn_all_colors(theme, &"PlayButton", on_accent)

	_sb(theme, &"hover", &"Chip", null, accent_hover)
	_sb(theme, &"pressed", &"Chip", accent)
	_sb(theme, &"hover_pressed", &"Chip", accent_hover, on_accent)
	_btn_pressed_colors(theme, &"Chip", on_accent)

	_sb(theme, &"hover", &"PageTab", null, accent_hover)
	_sb(theme, &"pressed", &"PageTab", accent_soft)
	_sb(theme, &"hover_pressed", &"PageTab", accent_soft, accent_hover)
	_btn_pressed_colors(theme, &"PageTab", accent_hover)

	_sb(theme, &"hover", &"Card", null, accent_hover)
	_sb(theme, &"pressed", &"Card", accent_soft, accent)
	_sb(theme, &"hover_pressed", &"Card", accent_soft, accent_hover)
	_sb(theme, &"panel", &"AccentBadge", accent_soft, accent)
	theme.set_color(&"font_color", &"AccentBadgeLabel", accent_hover)

	_sb(theme, &"hover", &"ListItem", null, accent_hover)
	_sb(theme, &"pressed", &"ListItem", accent_soft, accent)
	_sb(theme, &"hover_pressed", &"ListItem", accent_soft, accent_hover)

	theme.set_color(&"caret_color", &"LineEdit", accent_hover)
	theme.set_color(&"selection_color", &"LineEdit", accent)
	theme.set_color(&"font_selected_color", &"LineEdit", on_accent)
	theme.set_color(&"clear_button_color_pressed", &"LineEdit", accent_hover)

	_sb(theme, &"hover", &"PopupMenu", accent_soft, VpxTheme._solid_border(accent_soft, Color(accent, 0.48)))

	for stype: StringName in [&"VScrollBar", &"HScrollBar"]:
		_sb(theme, &"grabber_highlight", stype, accent_hover)
		_sb(theme, &"grabber_pressed", stype, accent)

	for sltype: StringName in [&"HSlider", &"VSlider"]:
		_sb(theme, &"grabber_area", sltype, accent)
		_sb(theme, &"grabber_area_highlight", sltype, accent_hover)
		_update_circle(theme, &"grabber", sltype, text_col, on_accent)
		_update_circle(theme, &"grabber_highlight", sltype, accent_hover, on_accent)
		_update_circle(theme, &"grabber_disabled", sltype, muted, on_accent)

	_sb(theme, &"fill", &"ProgressBar", accent)
	_sb(theme, &"fill", &"ResumeBar", accent)

	_sb(theme, &"hover", &"FileDialog", accent_soft, accent_hover)
	_sb(theme, &"pressed", &"FileDialog", accent)
	_sb(theme, &"selected", &"FileDialog", accent)
	theme.set_color(&"font_pressed_color", &"FileDialog", on_accent)
	theme.set_color(&"font_selected_color", &"FileDialog", on_accent)
	theme.set_color(&"selection_color", &"FileDialog", accent)
	theme.set_color(&"icon_hover_color", &"FileDialog", accent_hover)
	theme.set_color(&"icon_pressed_color", &"FileDialog", on_accent)
	theme.set_color(&"icon_selected_color", &"FileDialog", on_accent)

	theme.set_color(&"font_color", &"SectionTitle", accent_hover)
	var bar_border := rim_border.lerp(Color(accent.r, accent.g, accent.b, 0.24), 0.35)
	_sb(theme, &"panel", &"PlayerBar", null, VpxTheme._solid_border(Color(VpxTheme.SURFACE_1, 0.92), bar_border))
	var bubble_border := rim_border.lerp(Color(accent.r, accent.g, accent.b, 0.45), 0.35)
	_sb(theme, &"panel", &"Bubble", null, VpxTheme._solid_border(Color(VpxTheme.SURFACE_1, 0.96), bubble_border))

	for state: StringName in [&"selected", &"selected_focus"]:
		_sb(theme, state, &"ItemList", accent_soft, accent)
	for state: StringName in [&"hovered_selected", &"hovered_selected_focus"]:
		_sb(theme, state, &"ItemList", accent_soft, accent_hover)

	for state: StringName in [&"selected", &"selected_focus", &"hovered_selected", &"hovered_selected_focus"]:
		_sb(theme, state, &"Tree", accent_soft, accent)
	for role: StringName in [&"drop_on_item_color", &"drop_position_color", &"parent_hl_line_color", &"children_hl_line_color"]:
		theme.set_color(role, &"Tree", accent)

	_sb(theme, &"hover", &"CheckButton", null, accent_hover)
	_sb(theme, &"hover_pressed", &"CheckButton", null, accent_hover)
	var on_colors := {"track": accent.to_html(false), "thumb": on_accent.to_html(false), "border": accent.to_html(false)}
	var on_icon := Icons.texture("switch_on", 48, on_colors)
	var dis_colors := {"track": faint.to_html(false), "thumb": on_accent.to_html(false), "border": faint.to_html(false)}
	var dis_icon := Icons.texture("switch_on", 48, dis_colors)
	theme.set_icon(&"checked", &"CheckButton", on_icon)
	theme.set_icon(&"checked_mirrored", &"CheckButton", on_icon)
	theme.set_icon(&"checked_disabled", &"CheckButton", dis_icon)
	theme.set_icon(&"checked_disabled_mirrored", &"CheckButton", dis_icon)

	theme.set_block_signals(prev_block)
	_pending_themes[theme.get_instance_id()] = weakref(theme)
	if not _flush_scheduled:
		_flush_scheduled = true
		_flush_pending.call_deferred()


static func populate_extra_variations(theme: Theme) -> void:
	var r := VpxTheme.radius_sm()
	var qm_h := 14 if VpxTheme.is_vr() else 10
	var qm_v := 8 if VpxTheme.is_vr() else 5
	theme.set_type_variation("QuietButton", "Button")
	theme.set_stylebox("normal", "QuietButton", VpxTheme.flat(VpxTheme.TRANSPARENT, r, qm_h, qm_v))
	theme.set_stylebox("hover", "QuietButton", VpxTheme.outlined(VpxTheme.SURFACE_2, VpxTheme.RIM_BORDER, 1, r, qm_h, qm_v))
	theme.set_stylebox("pressed", "QuietButton", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, r, qm_h, qm_v))
	theme.set_stylebox("hover_pressed", "QuietButton", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, r, qm_h, qm_v))
	theme.set_stylebox("disabled", "QuietButton", VpxTheme.flat(VpxTheme.TRANSPARENT, r, qm_h, qm_v))
	VpxTheme._button_colors(theme, "QuietButton", VpxTheme.MUTED, VpxTheme.TEXT, 2, r)
	theme.set_color("font_hover_color", "QuietButton", VpxTheme.TEXT)
	theme.set_color("icon_hover_color", "QuietButton", VpxTheme.TEXT)
	var fm := 10 if VpxTheme.is_vr() else 6
	theme.set_type_variation("FavoriteIcon", "Button")
	theme.set_stylebox("normal", "FavoriteIcon", VpxTheme.flat(VpxTheme.TRANSPARENT, r, fm, fm))
	theme.set_stylebox("hover", "FavoriteIcon", VpxTheme.outlined(Color(VpxTheme.SURFACE_3, 0.88), VpxTheme.RIM_BORDER, 1, r, fm, fm))
	theme.set_stylebox("pressed", "FavoriteIcon", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.14), Color(VpxTheme.FAVORITE, 0.42), 1, r, fm, fm))
	theme.set_stylebox("hover_pressed", "FavoriteIcon", VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.22), Color(VpxTheme.FAVORITE, 0.68), 1, r, fm, fm))
	theme.set_stylebox("disabled", "FavoriteIcon", VpxTheme.flat(VpxTheme.TRANSPARENT, r, fm, fm))
	VpxTheme._button_colors(theme, "FavoriteIcon", VpxTheme.FAINT, VpxTheme.FAVORITE, 4, r)
	theme.set_color("icon_hover_color", "FavoriteIcon", VpxTheme.FAVORITE)
	theme.set_color("font_hover_color", "FavoriteIcon", VpxTheme.FAVORITE)


static func floating_surface(radius: int, margin_h: int, margin_v: int, border: Color, alpha := 0.96, shadow := 14) -> StyleBoxFlat:
	var box := VpxTheme.outlined(Color(VpxTheme.SURFACE_1, alpha), border, 1, radius, margin_h, margin_v)
	if shadow > 0:
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.46)
		box.shadow_size = shadow
		box.shadow_offset = Vector2(0.0, 5.0)
	return box


static func merge_blocked(theme: Theme, fresh: Theme) -> void:
	var prev_block := theme.is_blocking_signals()
	theme.set_block_signals(true)
	theme.merge_with(fresh)
	theme.set_block_signals(prev_block)
	theme.emit_changed()


static func scale_control_fast(node: Variant, text_size: float, font_keys: Array) -> void:
	if not is_instance_valid(node) or not node is Control or not node.is_inside_tree():
		return
	var default_scale := is_equal_approx(text_size, 1.0)
	if default_scale and not node.has_meta("vpx_font_scaled"):
		return
	if node.get_viewport().has_meta("vpx_text_size_exempt"):
		return
	var scaled_any := false
	for font_key: String in font_keys:
		var metadata := "vpx_font_" + font_key
		if not node.has_meta(metadata) and not node.has_theme_font_size_override(font_key):
			continue
		var last_base_meta := "vpx_font_base_" + font_key
		var last_out_meta := "vpx_font_out_" + font_key
		var current: int = node.get_theme_font_size(font_key)
		if not node.has_meta(metadata):
			node.set_meta(metadata, current)
		elif node.has_meta(last_base_meta) and node.has_meta(last_out_meta) and int(node.get_meta(metadata)) == int(node.get_meta(last_base_meta)) and current != int(node.get_meta(last_out_meta)):
			node.set_meta(metadata, current)
		var base := int(node.get_meta(metadata))
		var target := roundi(float(base) * text_size)
		if current != target:
			node.add_theme_font_size_override(font_key, target)
		if default_scale:
			node.remove_meta(metadata)
			if node.has_meta(last_base_meta):
				node.remove_meta(last_base_meta)
			if node.has_meta(last_out_meta):
				node.remove_meta(last_out_meta)
		else:
			node.set_meta(last_base_meta, base)
			node.set_meta(last_out_meta, target)
		scaled_any = true
	if scaled_any:
		if default_scale:
			node.remove_meta("vpx_font_scaled")
		else:
			node.set_meta("vpx_font_scaled", true)
