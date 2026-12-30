class_name VpxTheme

enum Profile { DESKTOP, VR }

const Icons := preload("res://scripts/icons.gd")

const SURFACE_0 := Color("111111")
const SURFACE_1 := Color("181818")
const SURFACE_2 := Color("212121")
const SURFACE_3 := Color("2c2c2c")
const RIM_BORDER := Color(1.0, 1.0, 1.0, 0.11)
const BORDER_SUBTLE := RIM_BORDER
const BORDER_STRONG := Color(1.0, 1.0, 1.0, 0.22)
const SUCCESS := Color("34d399")
const DANGER := Color("f87171")

const BACKGROUND := SURFACE_0
const SURFACE := SURFACE_1
const FIELD := Color("0d0d0d")
const RAISED := SURFACE_3
const HOVER := Color("383838")
const LIST := SURFACE_2
const BORDER := Color("6e6e6e")
const TRACK := Color("474747")
const DEFAULT_ACCENT := Color("70c9dc")
const DEFAULT_TONES := [Color("a0deeb"), Color("24363a"), Color("0f0f0f"), Color("8ed1be")]
const ACCENT_PRESETS := [
	["Cyan", Color("70c9dc")],
	["Blue", Color("82a8ff")],
	["Violet", Color("b59cf2")],
	["Pink", Color("f09cc6")],
	["Red", Color("f08b80")],
	["Orange", Color("f5a66e")],
	["Green", Color("8fd694")],
	["Silver", Color("cfd6dd")],
]
const TEXT := Color("ededed")
const MUTED := Color("a8a8a8")
const WARNING := Color("fbbf24")
const FAINT := Color("737373")
const FOCUS := Color("f3ce85")
const FAVORITE := Color("e8bd72")
const SCRIM := Color("0a0a0ae8")
const MODAL_SCRIM := Color(0.04, 0.04, 0.04, 0.42)
const SHADOW := Color("0000008c")
const OVERLAY_ALPHA := 0.92
const SHEET_ALPHA := 0.88
const OVERLAY := Color(BACKGROUND, OVERLAY_ALPHA)
const TRANSPARENT := Color(0, 0, 0, 0)
const FONT_SIZE := 26
const SMALL_FONT_SIZE := 21
const TITLE_FONT_SIZE := 34
const RADIUS := 14
const FOCUS_ROOM := 6
const FADE_HEIGHT := 36.0
const ICON_SIZE := 30
const ICON_SUPERSAMPLE := 2
const SYMBOL_FONTS := ["DejaVu Sans", "Noto Sans Symbols 2", "Noto Sans Symbols", "Noto Sans Math", "Segoe UI Symbol", "Arial Unicode MS", "Apple Symbols"]
const UI_FONT_KEYS := ["font_size", "normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]

static var profile: Profile = Profile.VR
static var text_size := 1.0
static var ACCENT := DEFAULT_ACCENT
static var ACCENT_HOVER: Color = DEFAULT_TONES[0]
static var ACCENT_SOFT: Color = DEFAULT_TONES[1]
static var ON_ACCENT: Color = DEFAULT_TONES[2]
static var SPECTRUM_END: Color = DEFAULT_TONES[3]
static var themes: Array[WeakRef] = []
static var symbol_fallback_ready := false
static var accent_boxes: Array[Array] = []
static var _tnum_fonts: Dictionary = {}


static func is_vr() -> bool:
	return profile == Profile.VR


static func set_profile(vr: bool, root: Node = null) -> void:
	var next := Profile.VR if vr else Profile.DESKTOP
	if profile == next:
		return
	profile = next
	_refresh_themes()
	if root != null:
		_refresh_profile_tree(root)


static func gap_tight() -> int:
	return 8 if is_vr() else 4


static func gap_inner() -> int:
	return 12 if is_vr() else 8


static func gap_group() -> int:
	return 16 if is_vr() else 12


static func gap_section() -> int:
	return 28 if is_vr() else 20


static func min_hit() -> int:
	return 54 if is_vr() else 38


static func row_height() -> int:
	return 64 if is_vr() else 50


static func concentric(inner_radius: int, padding: int) -> int:
	return maxi(inner_radius + padding, 0)


static func segment_padding() -> int:
	return 4


static func island_padding() -> int:
	return 14 if is_vr() else 10


static func sheet_padding() -> int:
	return 16 if is_vr() else 12


static func radius_sm() -> int:
	return 10 if is_vr() else 8


static func radius_md() -> int:
	return concentric(radius_sm(), segment_padding())


static func radius_lg() -> int:
	return concentric(radius_sm(), island_padding())


static func radius_section() -> int:
	return concentric(radius_md(), island_padding())


static func radius_sheet() -> int:
	return concentric(radius_lg(), sheet_padding())


static func font_body() -> int:
	return 26 if is_vr() else 20


static func font_small() -> int:
	return 21 if is_vr() else 17


static func font_section() -> int:
	return 19 if is_vr() else 15


static func font_title() -> int:
	return 34 if is_vr() else 26


static func font_caption() -> int:
	return 18 if is_vr() else 15


static func icon_size() -> int:
	return 30 if is_vr() else 22


static func apply_tabular_numerals(control: Control) -> void:
	if control == null:
		return
	var base := control.get_theme_font("font")
	if base == null:
		base = ThemeDB.fallback_font
	if base == null:
		return
	var key := base.get_instance_id()
	if not _tnum_fonts.has(key):
		var variation := FontVariation.new()
		variation.base_font = base
		variation.opentype_features = {"tnum": 1}
		_tnum_fonts[key] = variation
	control.add_theme_font_override("font", _tnum_fonts[key])


static func _refresh_themes() -> void:
	var live: Array[WeakRef] = []
	var accent_helper := preload("res://scripts/theme_accent.gd")
	for reference in themes:
		var theme := reference.get_ref() as Theme
		if theme == null:
			continue
		var fresh := Theme.new()
		_populate(fresh)
		_scale_theme(fresh)
		accent_helper.merge_blocked(theme, fresh)
		live.append(reference)
	themes = live
	accent_boxes.assign(accent_boxes.filter(func(entry: Array) -> bool: return (entry[0] as WeakRef).get_ref() != null))


static func _refresh_profile_tree(node: Node) -> void:
	if is_instance_valid(node) and node.has_method("refresh_profile"):
		node.call("refresh_profile")
	if not is_equal_approx(text_size, 1.0) or (is_instance_valid(node) and node.has_meta("vpx_font_scaled")):
		scale_control(node)
	for child in node.get_children():
		_refresh_profile_tree(child)


static func _refresh_accent_themes() -> void:
	var live: Array[WeakRef] = []
	var accent_helper := preload("res://scripts/theme_accent.gd")
	for reference in themes:
		var theme := reference.get_ref() as Theme
		if theme == null:
			continue
		accent_helper.apply_to_theme(theme, ACCENT, ACCENT_HOVER, ACCENT_SOFT, ON_ACCENT, TEXT, MUTED, FAINT, RIM_BORDER)
		live.append(reference)
	themes = live


static func set_accent(color: Color) -> void:
	color.a = 1.0
	if color.is_equal_approx(ACCENT):
		return
	ACCENT = color
	if color.is_equal_approx(DEFAULT_ACCENT):
		ACCENT_HOVER = DEFAULT_TONES[0]
		ACCENT_SOFT = DEFAULT_TONES[1]
		ON_ACCENT = DEFAULT_TONES[2]
		SPECTRUM_END = DEFAULT_TONES[3]
	else:
		ACCENT_HOVER = color.lerp(Color.WHITE, 0.35)
		ACCENT_SOFT = BACKGROUND.lerp(color, 0.2)
		ON_ACCENT = color.darkened(0.84)
		SPECTRUM_END = Color.from_hsv(wrapf(color.h - 0.083, 0.0, 1.0), color.s * 0.8, minf(color.v * 0.98, 1.0))
	_refresh_accent_themes()
	var boxes: Array[Array] = []
	for entry in accent_boxes:
		var box := (entry[0] as WeakRef).get_ref() as StyleBoxFlat
		if box == null:
			continue
		var prev := box.is_blocking_signals()
		box.set_block_signals(true)
		box.bg_color = accent_tone(entry[1])
		box.set_block_signals(prev)
		boxes.append(entry)
	accent_boxes = boxes


static func extract_accent(image: Image) -> Color:
	if image == null or image.is_empty():
		return Color(0, 0, 0, 0)
	var width := image.get_width()
	var height := image.get_height()
	if width <= 0 or height <= 0:
		return Color(0, 0, 0, 0)
	var step_x := maxi(width / 16, 1)
	var step_y := maxi(height / 16, 1)
	var bins := PackedFloat32Array()
	bins.resize(24)
	var sum_r := PackedFloat32Array()
	sum_r.resize(24)
	var sum_g := PackedFloat32Array()
	sum_g.resize(24)
	var sum_b := PackedFloat32Array()
	sum_b.resize(24)
	var total_weight := 0.0
	for y in range(0, height, step_y):
		for x in range(0, width, step_x):
			var c := image.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var s := c.s
			var v := c.v
			if s < 0.16 or v < 0.14 or v > 0.97:
				continue
			var weight := pow(s, 1.5) * sin(clampf(v, 0.1, 0.95) * PI)
			if weight <= 0.001:
				continue
			var idx := clampi(int(floor(c.h * 24.0)) % 24, 0, 23)
			bins[idx] += weight
			sum_r[idx] += c.r * weight
			sum_g[idx] += c.g * weight
			sum_b[idx] += c.b * weight
			total_weight += weight
	if total_weight < 0.05:
		return Color(0, 0, 0, 0)
	var best_idx := 0
	var best_w := -1.0
	for i in 24:
		var neighborhood := bins[i] + 0.35 * (bins[(i + 23) % 24] + bins[(i + 1) % 24])
		if neighborhood > best_w:
			best_w = neighborhood
			best_idx = i
	var w := maxf(bins[best_idx], 0.0001)
	var avg := Color(sum_r[best_idx] / w, sum_g[best_idx] / w, sum_b[best_idx] / w, 1.0)
	var sat := clampf(avg.s, 0.42, 0.66)
	var val := clampf(avg.v, 0.80, 0.92)
	return Color.from_hsv(avg.h, sat, val, 1.0)


static func accent_tone(tone: StringName) -> Color:
	match tone:
		&"hover":
			return ACCENT_HOVER
		&"soft":
			return ACCENT_SOFT
	return ACCENT


static func accent_flat(radius := -1, margin_h := 20, margin_v := 10, tone := &"accent") -> StyleBoxFlat:
	var box := flat(accent_tone(tone), radius, margin_h, margin_v)
	accent_boxes.append([weakref(box), tone])
	return box


static var _shared_theme: Theme


static func build() -> Theme:
	if _shared_theme == null:
		_shared_theme = Theme.new()
		_configure_fonts(_shared_theme)
		_populate(_shared_theme)
		_scale_theme(_shared_theme)
		themes.append(weakref(_shared_theme))
	return _shared_theme


static func _configure_fonts(theme: Theme) -> void:
	if symbol_fallback_ready:
		return
	symbol_fallback_ready = true
	var font: Font = theme.default_font if theme.default_font != null else ThemeDB.fallback_font
	if font == null:
		return
	if font is FontFile:
		var file := font as FontFile
		file.hinting = TextServer.HINTING_NORMAL
		file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		file.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		file.generate_mipmaps = false
		file.oversampling = 0.0
	if font.fallbacks.is_empty():
		var symbols := SystemFont.new()
		symbols.font_names = SYMBOL_FONTS
		symbols.hinting = TextServer.HINTING_NORMAL
		symbols.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		symbols.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		symbols.generate_mipmaps = false
		font.fallbacks = [symbols]


static func _populate(theme: Theme) -> void:
	theme.default_font_size = font_body()
	_buttons(theme)
	_nav(theme)
	_icon_buttons(theme)
	_chips(theme)
	_toggles(theme)
	_cards(theme)
	_list_items(theme)
	_line_edit(theme)
	_scroll_bar(theme)
	_slider(theme)
	_progress(theme)
	_file_dialog(theme)
	_popup_menu(theme)
	_labels(theme)
	_panels(theme)
	_dialogs(theme)
	preload("res://scripts/theme_accent.gd").populate_extra_variations(theme)


static func icon(name: String, size := ICON_SIZE) -> Texture2D:
	var colors := {}
	if name == "switch_on":
		colors = {"track": ACCENT.to_html(false), "thumb": ON_ACCENT.to_html(false), "border": ACCENT.to_html(false)}
	elif name == "switch_off":
		colors = {"track": FIELD.to_html(false), "thumb": MUTED.to_html(false), "border": BORDER.to_html(false)}
	return Icons.texture(name, size * ICON_SUPERSAMPLE, colors)


static func flat(color: Color, radius := -1, margin_h := 20, margin_v := 10) -> StyleBoxFlat:
	var r := radius if radius >= 0 else radius_sm()
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(r)
	box.corner_detail = 16
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


static func hover(color: Color, radius := -1, margin_h := 20, margin_v := 10) -> StyleBoxFlat:
	var box := flat(color, radius, margin_h, margin_v)
	box.border_color = ON_ACCENT if color.is_equal_approx(ACCENT_HOVER) else ACCENT_HOVER
	box.set_border_width_all(3)
	return box


static func _solid_border(color: Color, border: Color) -> Color:
	if border.a >= 1.0 or color.a <= 0.0:
		return border
	var base := Color(color.r, color.g, color.b, 1.0)
	var blended := base.lerp(Color(border.r, border.g, border.b, 1.0), border.a)
	blended.a = color.a
	return blended


static func outlined(color: Color, border: Color, width := 2, radius := -1, margin_h := 20, margin_v := 10) -> StyleBoxFlat:
	var box := flat(color, radius, margin_h, margin_v)
	box.border_color = _solid_border(color, border)
	box.set_border_width_all(width)
	return box


static func section_card_style(radius := -1, margin_h := -1, margin_v := -1) -> StyleBoxFlat:
	var r := radius if radius >= 0 else radius_section()
	var pad := island_padding()
	var mh := margin_h if margin_h >= 0 else pad
	var mv := margin_v if margin_v >= 0 else pad
	var box := outlined(Color(SURFACE_1, 0.88), RIM_BORDER, 1, r, mh, mv)
	box.border_width_top = 1
	return box


static func nav_active_style(hovered := false) -> StyleBoxFlat:
	var box := _nav_style(ACCENT_SOFT)
	box.border_color = ACCENT_HOVER if hovered else ACCENT
	box.set_border_width_all(1)
	return box


static func pill_badge_style(accent := false) -> StyleBoxFlat:
	if accent:
		return outlined(ACCENT_SOFT, ACCENT, 1, 999, 10, 2)
	return outlined(Color(SURFACE_2, 0.92), RIM_BORDER, 1, 999, 10, 2)


static func elevated_bar_style(radius := -1, margin_h := -1, margin_v := -1) -> StyleBoxFlat:
	var r := radius if radius >= 0 else radius_lg()
	var pad := island_padding()
	var mh := margin_h if margin_h >= 0 else pad
	var mv := margin_v if margin_v >= 0 else pad
	var border := RIM_BORDER.lerp(Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.24), 0.35)
	return outlined(Color(SURFACE_1, 0.92), border, 1, r, mh, mv)


static func focus_ring(radius := -1, reach := 4) -> StyleBoxFlat:
	var r := radius if radius >= 0 else radius_sm()
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = FOCUS
	box.set_border_width_all(4 if reach > 0 else 3)
	box.set_corner_radius_all(concentric(r, maxi(reach, 0)))
	box.corner_detail = 16
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.set_expand_margin_all(reach)
	return box


static func bleed_scroll(scroll: ScrollContainer, room: int, right: int) -> void:
	var holder := scroll.get_parent()
	var slot := scroll.get_index()
	var wrap := MarginContainer.new()
	for side in ["left", "top", "bottom"]:
		wrap.add_theme_constant_override("margin_" + side, -room)
	wrap.add_theme_constant_override("margin_right", -right)
	wrap.size_flags_horizontal = scroll.size_flags_horizontal
	wrap.size_flags_vertical = scroll.size_flags_vertical
	scroll.size_flags_horizontal = Control.SIZE_FILL
	scroll.size_flags_vertical = Control.SIZE_FILL
	holder.add_child(wrap)
	holder.move_child(wrap, slot)
	scroll.reparent(wrap, false)


static func scroll_fade(scroll: ScrollContainer, reserve := 0.0, color := BACKGROUND) -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(color, 0.0), color])
	var fades: Array[TextureRect] = []
	for top in [false, true]:
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill_from = Vector2(0.0, 1.0 if top else 0.0)
		texture.fill_to = Vector2(0.0, 0.0 if top else 1.0)
		texture.width = 4
		texture.height = int(FADE_HEIGHT)
		var fade := TextureRect.new()
		fade.texture = texture
		fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fade.stretch_mode = TextureRect.STRETCH_SCALE
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.top_level = true
		fade.visible = false
		scroll.get_parent().add_child(fade)
		fades.append(fade)
	var refresh := func() -> void:
		var bar := scroll.get_v_scroll_bar()
		var shown := scroll.is_visible_in_tree()
		var size := Vector2(scroll.size.x - reserve, FADE_HEIGHT)
		fades[0].visible = shown and bar.value + bar.page < bar.max_value - 1.0
		fades[0].size = size
		fades[0].global_position = scroll.global_position + Vector2(0.0, scroll.size.y - FADE_HEIGHT)
		fades[1].visible = shown and bar.value > 1.0
		fades[1].size = size
		fades[1].global_position = scroll.global_position
	scroll.get_v_scroll_bar().changed.connect(refresh)
	scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: refresh.call())
	scroll.resized.connect(refresh)
	scroll.visibility_changed.connect(refresh)
	scroll.item_rect_changed.connect(refresh)
	scroll.tree_exiting.connect(func() -> void:
		for fade in fades:
			if is_instance_valid(fade):
				fade.visible = false
				if scroll.is_queued_for_deletion():
					fade.queue_free())
	var scroll_ref: WeakRef = weakref(scroll)
	var fade_refs: Array[WeakRef] = [weakref(fades[0]), weakref(fades[1])]
	var clear_fades := func(control_ref: WeakRef) -> void:
		var s: ScrollContainer = scroll_ref.get_ref() as ScrollContainer
		var control: Control = control_ref.get_ref() as Control
		var f0: TextureRect = fade_refs[0].get_ref() as TextureRect
		var f1: TextureRect = fade_refs[1].get_ref() as TextureRect
		if s == null or control == null or f0 == null or f1 == null or not s.is_ancestor_of(control):
			return
		var view := s.get_global_rect()
		var rect := control.get_global_rect()
		if f0.visible and rect.end.y > view.end.y - FADE_HEIGHT:
			s.scroll_vertical += ceili(rect.end.y - (view.end.y - FADE_HEIGHT))
		elif f1.visible and rect.position.y < view.position.y + FADE_HEIGHT:
			s.scroll_vertical -= ceili(view.position.y + FADE_HEIGHT - rect.position.y)
	var on_focus := func(control: Control) -> void:
		clear_fades.call_deferred(weakref(control))
	var watch_focus := func() -> void:
		var vp := scroll.get_viewport()
		if vp == null or vp.gui_focus_changed.is_connected(on_focus):
			return
		vp.gui_focus_changed.connect(on_focus)
		scroll.tree_exiting.connect(func() -> void:
			if is_instance_valid(vp) and vp.gui_focus_changed.is_connected(on_focus):
				vp.gui_focus_changed.disconnect(on_focus), CONNECT_ONE_SHOT)
	scroll.tree_entered.connect(watch_focus)
	if scroll.is_inside_tree():
		watch_focus.call()


static func circle(color: Color, size: int) -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.67, 0.72, 0.9, 1.0])
	gradient.colors = PackedColorArray([color, color, ON_ACCENT, ON_ACCENT, Color(ON_ACCENT, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = size
	texture.height = size
	return texture


static func _button_colors(theme: Theme, type: String, normal: Color, pressed: Color, ring_reach := 4, ring_radius := -1) -> void:
	for role in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(role, type, normal)
	for role in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(role, type, pressed)
	theme.set_color("font_disabled_color", type, FAINT)
	for role in ["icon_normal_color", "icon_hover_color", "icon_focus_color"]:
		theme.set_color(role, type, normal)
	for role in ["icon_pressed_color", "icon_hover_pressed_color"]:
		theme.set_color(role, type, pressed)
	theme.set_color("icon_disabled_color", type, FAINT)
	theme.set_stylebox("focus", type, focus_ring(ring_radius, ring_reach))


static func _buttons(theme: Theme) -> void:
	var r := radius_sm()
	var tab_h := 16 if is_vr() else 12
	var tab_v := 8 if is_vr() else 5
	theme.set_stylebox("tab_selected", "TabBar", accent_flat(r, tab_h, tab_v, &"soft"))
	theme.set_stylebox("tab_unselected", "TabBar", flat(SURFACE, r, tab_h, tab_v))
	theme.set_stylebox("tab_hovered", "TabBar", flat(RAISED, r, tab_h, tab_v))
	theme.set_stylebox("tab_focus", "TabBar", focus_ring(r))
	theme.set_color("font_selected_color", "TabBar", TEXT)
	theme.set_color("font_unselected_color", "TabBar", MUTED)
	theme.set_color("font_hovered_color", "TabBar", TEXT)
	var tab_arrow := 22 if is_vr() else 16
	for direction in ["decrement", "increment"]:
		var arrow := Icons.texture("chevron_left" if direction == "decrement" else "chevron_right", tab_arrow)
		theme.set_icon(direction, "TabBar", arrow)
		theme.set_icon(direction + "_highlight", "TabBar", arrow)
	theme.set_stylebox("normal", "Button", flat(RAISED))
	theme.set_stylebox("hover", "Button", hover(HOVER))
	theme.set_stylebox("pressed", "Button", flat(ACCENT))
	theme.set_stylebox("hover_pressed", "Button", hover(ACCENT_HOVER))
	theme.set_stylebox("disabled", "Button", flat(SURFACE))
	_button_colors(theme, "Button", TEXT, ON_ACCENT)
	theme.set_constant("icon_max_width", "Button", icon_size())
	theme.set_constant("h_separation", "Button", gap_inner())
	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_stylebox("normal", "PrimaryButton", flat(ACCENT))
	theme.set_stylebox("hover", "PrimaryButton", hover(ACCENT_HOVER))
	theme.set_stylebox("pressed", "PrimaryButton", flat(ACCENT_HOVER))
	theme.set_stylebox("hover_pressed", "PrimaryButton", hover(ACCENT_HOVER))
	_button_colors(theme, "PrimaryButton", ON_ACCENT, ON_ACCENT)
	var opt_h := 16 if is_vr() else 12
	var opt_v := 8 if is_vr() else 6
	theme.set_stylebox("normal", "OptionButton", flat(RAISED, r, opt_h, opt_v))
	theme.set_stylebox("hover", "OptionButton", hover(HOVER, r, opt_h, opt_v))
	theme.set_stylebox("pressed", "OptionButton", hover(HOVER, r, opt_h, opt_v))
	theme.set_stylebox("hover_pressed", "OptionButton", hover(HOVER, r, opt_h, opt_v))
	theme.set_icon("arrow", "OptionButton", Icons.texture("chevron_down", 22 if is_vr() else 16))
	theme.set_constant("arrow_margin", "OptionButton", 14 if is_vr() else 10)
	_button_colors(theme, "OptionButton", TEXT, TEXT)
	theme.set_type_variation("CompactOption", "OptionButton")
	theme.set_font_size("font_size", "CompactOption", font_body() - 3)


static func _nav_style(color: Color) -> StyleBoxFlat:
	return flat(color, radius_sm(), 12, 8 if is_vr() else 5)


static func _nav(theme: Theme) -> void:
	var r := radius_sm()
	theme.set_type_variation("NavItem", "Button")
	theme.set_stylebox("normal", "NavItem", _nav_style(TRANSPARENT))
	theme.set_stylebox("hover", "NavItem", _nav_style(SURFACE_2))
	theme.set_stylebox("pressed", "NavItem", nav_active_style(false))
	theme.set_stylebox("hover_pressed", "NavItem", nav_active_style(true))
	theme.set_stylebox("disabled", "NavItem", _nav_style(TRANSPARENT))
	_button_colors(theme, "NavItem", MUTED, ACCENT_HOVER, -3, r)
	theme.set_color("font_hover_color", "NavItem", TEXT)
	theme.set_color("icon_hover_color", "NavItem", TEXT)
	theme.set_constant("h_separation", "NavItem", 10)
	theme.set_type_variation("CollapsibleHeader", "Button")
	theme.set_stylebox("normal", "CollapsibleHeader", outlined(SURFACE_1, RIM_BORDER, 1, radius_md(), 16, 10))
	theme.set_stylebox("hover", "CollapsibleHeader", outlined(SURFACE_2, ACCENT_HOVER, 2, radius_md(), 16, 10))
	theme.set_stylebox("pressed", "CollapsibleHeader", outlined(SURFACE_2, BORDER_STRONG, 1, radius_md(), 16, 10))
	theme.set_stylebox("hover_pressed", "CollapsibleHeader", outlined(SURFACE_3, ACCENT_HOVER, 2, radius_md(), 16, 10))
	_button_colors(theme, "CollapsibleHeader", TEXT, ACCENT_HOVER, 2, radius_md())
	theme.set_font_size("font_size", "CollapsibleHeader", font_section())
	theme.set_constant("h_separation", "CollapsibleHeader", 10)
	theme.set_type_variation("Crumb", "Button")
	theme.set_stylebox("normal", "Crumb", flat(TRANSPARENT, r, 10, 6))
	theme.set_stylebox("hover", "Crumb", hover(RAISED, r, 10, 6))
	theme.set_stylebox("pressed", "Crumb", flat(RAISED, r, 10, 6))
	theme.set_stylebox("hover_pressed", "Crumb", hover(HOVER, r, 10, 6))
	_button_colors(theme, "Crumb", MUTED, TEXT, 0, r)
	theme.set_color("font_hover_color", "Crumb", TEXT)
	theme.set_font_size("font_size", "Crumb", font_body() - 3)
	theme.set_type_variation("TileStar", "Button")
	for state in ["normal", "pressed"]:
		theme.set_stylebox(state, "TileStar", flat(BACKGROUND, r, 4, 4))
	for state in ["hover", "hover_pressed"]:
		theme.set_stylebox(state, "TileStar", flat(HOVER, r, 4, 4))
	theme.set_color("icon_normal_color", "TileStar", TEXT)
	theme.set_color("icon_focus_color", "TileStar", TEXT)
	for role in ["icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		theme.set_color(role, "TileStar", FAVORITE)


static func _icon_buttons(theme: Theme) -> void:
	var r := radius_sm()
	var im := 10 if is_vr() else 6
	theme.set_type_variation("IconButton", "Button")
	theme.set_stylebox("normal", "IconButton", flat(RAISED, r, im, im))
	theme.set_stylebox("hover", "IconButton", hover(HOVER, r, im, im))
	theme.set_stylebox("pressed", "IconButton", flat(ACCENT, r, im, im))
	theme.set_stylebox("hover_pressed", "IconButton", hover(ACCENT_HOVER, r, im, im))
	theme.set_stylebox("disabled", "IconButton", flat(SURFACE, r, im, im))
	_button_colors(theme, "IconButton", TEXT, ON_ACCENT)
	var fm := 10 if is_vr() else 6
	theme.set_type_variation("FlatIcon", "Button")
	theme.set_stylebox("normal", "FlatIcon", flat(TRANSPARENT, r, fm, fm))
	theme.set_stylebox("hover", "FlatIcon", hover(RAISED, r, fm, fm))
	theme.set_stylebox("pressed", "FlatIcon", flat(ACCENT_SOFT, r, fm, fm))
	theme.set_stylebox("hover_pressed", "FlatIcon", hover(ACCENT_SOFT, r, fm, fm))
	theme.set_stylebox("disabled", "FlatIcon", flat(TRANSPARENT, r, fm, fm))
	_button_colors(theme, "FlatIcon", MUTED, ACCENT_HOVER, 0, r)
	theme.set_color("font_hover_color", "FlatIcon", TEXT)
	theme.set_color("icon_hover_color", "FlatIcon", TEXT)
	theme.set_type_variation("ValueButton", "Button")
	for state in ["hover", "hover_pressed", "pressed"]:
		theme.set_stylebox(state, "ValueButton", hover(TRANSPARENT, r, 0, 0))
	theme.set_type_variation("PlayButton", "Button")
	var play_normal := flat(ACCENT, 40, 0, 0)
	var play_hover := outlined(ACCENT_HOVER, ON_ACCENT, 3, 40, 0, 0)
	theme.set_stylebox("normal", "PlayButton", play_normal)
	theme.set_stylebox("hover", "PlayButton", play_hover)
	theme.set_stylebox("pressed", "PlayButton", flat(ACCENT_HOVER, 40, 0, 0))
	theme.set_stylebox("hover_pressed", "PlayButton", play_hover)
	_button_colors(theme, "PlayButton", ON_ACCENT, ON_ACCENT, 4, 40)
	theme.set_constant("icon_max_width", "PlayButton", 36 if is_vr() else 26)


static func _chips(theme: Theme) -> void:
	var r := radius_sm()
	var cm_h := 14 if is_vr() else 10
	var cm_v := 6 if is_vr() else 4
	theme.set_type_variation("Chip", "Button")
	theme.set_stylebox("normal", "Chip", flat(TRANSPARENT, r, cm_h, cm_v))
	theme.set_stylebox("hover", "Chip", hover(RAISED, r, cm_h, cm_v))
	theme.set_stylebox("pressed", "Chip", flat(ACCENT, r, cm_h, cm_v))
	theme.set_stylebox("hover_pressed", "Chip", hover(ACCENT_HOVER, r, cm_h, cm_v))
	theme.set_stylebox("disabled", "Chip", flat(TRANSPARENT, r, cm_h, cm_v))
	_button_colors(theme, "Chip", MUTED, ON_ACCENT, 0, r)
	theme.set_color("font_hover_color", "Chip", TEXT)
	theme.set_color("icon_hover_color", "Chip", TEXT)
	theme.set_font_size("font_size", "Chip", font_body() - 3)
	theme.set_constant("icon_max_width", "Chip", 24 if is_vr() else 18)
	theme.set_constant("h_separation", "Chip", 8)
	var pt_h := 18 if is_vr() else 12
	var pt_v := 8 if is_vr() else 6
	theme.set_type_variation("PageTab", "Chip")
	theme.set_stylebox("normal", "PageTab", flat(TRANSPARENT, r, pt_h, pt_v))
	theme.set_stylebox("hover", "PageTab", hover(RAISED, r, pt_h, pt_v))
	theme.set_stylebox("pressed", "PageTab", flat(ACCENT_SOFT, r, pt_h, pt_v))
	theme.set_stylebox("hover_pressed", "PageTab", hover(ACCENT_SOFT, r, pt_h, pt_v))
	theme.set_stylebox("disabled", "PageTab", flat(TRANSPARENT, r, pt_h, pt_v))
	_button_colors(theme, "PageTab", MUTED, ACCENT_HOVER, 4, r)
	theme.set_color("font_hover_color", "PageTab", TEXT)
	theme.set_color("icon_hover_color", "PageTab", TEXT)
	var sp := segment_padding()
	theme.set_type_variation("Segment", "PanelContainer")
	theme.set_stylebox("panel", "Segment", outlined(SURFACE_2, RIM_BORDER, 1, radius_md(), sp, sp))


static func _cards(theme: Theme) -> void:
	var r_card := radius_md()
	theme.set_type_variation("Card", "Button")
	var card_normal := outlined(Color(SURFACE_2, 0.88), RIM_BORDER, 1, r_card, 0, 0)
	var card_hover := outlined(Color(SURFACE_3, 0.96), ACCENT_HOVER, 2, r_card, 0, 0)
	var card_pressed := outlined(ACCENT_SOFT, ACCENT, 2, r_card, 0, 0)
	var card_hover_pressed := outlined(ACCENT_SOFT, ACCENT_HOVER, 2, r_card, 0, 0)
	theme.set_stylebox("normal", "Card", card_normal)
	theme.set_stylebox("hover", "Card", card_hover)
	theme.set_stylebox("pressed", "Card", card_pressed)
	theme.set_stylebox("hover_pressed", "Card", card_hover_pressed)
	_button_colors(theme, "Card", TEXT, TEXT, 4, r_card)
	theme.set_type_variation("Badge", "PanelContainer")
	theme.set_stylebox("panel", "Badge", flat(SCRIM, 8 if is_vr() else 6, 8, 1))
	theme.set_type_variation("PillBadge", "PanelContainer")
	theme.set_stylebox("panel", "PillBadge", pill_badge_style(false))
	theme.set_type_variation("AccentBadge", "PanelContainer")
	theme.set_stylebox("panel", "AccentBadge", pill_badge_style(true))
	theme.set_type_variation("BadgeLabel", "Label")
	theme.set_font_size("font_size", "BadgeLabel", font_caption() - 1)
	theme.set_color("font_color", "BadgeLabel", TEXT)
	theme.set_type_variation("AccentBadgeLabel", "BadgeLabel")
	theme.set_color("font_color", "AccentBadgeLabel", ACCENT_HOVER)
	theme.set_type_variation("CardTitle", "Label")
	theme.set_font_size("font_size", "CardTitle", font_small())
	theme.set_color("font_color", "CardTitle", TEXT)
	theme.set_type_variation("CardMeta", "Label")
	theme.set_font_size("font_size", "CardMeta", font_caption())
	theme.set_color("font_color", "CardMeta", MUTED)


static func _list_items(theme: Theme) -> void:
	var r := radius_md()
	theme.set_type_variation("ListItem", "Button")
	theme.set_stylebox("normal", "ListItem", outlined(SURFACE_2, RIM_BORDER, 1, r, 16, 6))
	theme.set_stylebox("hover", "ListItem", outlined(SURFACE_3, ACCENT_HOVER, 3, r, 16, 6))
	theme.set_stylebox("pressed", "ListItem", outlined(ACCENT_SOFT, ACCENT, 3, r, 16, 6))
	theme.set_stylebox("hover_pressed", "ListItem", outlined(ACCENT_SOFT, ACCENT_HOVER, 3, r, 16, 6))
	_button_colors(theme, "ListItem", TEXT, TEXT, 4, r)
	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())


static func _line_edit(theme: Theme) -> void:
	var r := radius_sm()
	theme.set_stylebox("normal", "LineEdit", outlined(FIELD, RIM_BORDER, 1, r, 16, 10))
	theme.set_stylebox("read_only", "LineEdit", outlined(FIELD, RIM_BORDER, 1, r, 16, 10))
	theme.set_stylebox("focus", "LineEdit", outlined(FIELD, FOCUS, 2, r, 16, 10))
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_color("caret_color", "LineEdit", ACCENT_HOVER)
	theme.set_color("font_uneditable_color", "LineEdit", MUTED)
	theme.set_color("selection_color", "LineEdit", ACCENT)
	theme.set_color("font_selected_color", "LineEdit", ON_ACCENT)
	theme.set_color("clear_button_color", "LineEdit", MUTED)
	theme.set_color("clear_button_color_pressed", "LineEdit", ACCENT_HOVER)


static func _popup_menu(theme: Theme) -> void:
	var r_item := radius_sm()
	var pad := 8
	theme.set_stylebox("panel", "PopupMenu", outlined(SURFACE_1, BORDER_STRONG, 1, concentric(r_item, pad), pad, pad))
	theme.set_stylebox("hover", "PopupMenu", outlined(ACCENT_SOFT, Color(ACCENT, 0.48), 1, r_item, 16, 8))
	theme.set_stylebox("separator", "PopupMenu", flat(Color(1.0, 1.0, 1.0, 0.08), 0, 0, 1))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_disabled_color", "PopupMenu", FAINT)
	theme.set_color("font_accelerator_color", "PopupMenu", MUTED)
	theme.set_color("font_separator_color", "PopupMenu", MUTED)
	theme.set_color("font_hover_color", "PopupMenu", TEXT)
	theme.set_constant("v_separation", "PopupMenu", 16)
	theme.set_constant("item_start_padding", "PopupMenu", 16)
	theme.set_constant("item_end_padding", "PopupMenu", 16)
	theme.set_font_size("font_size", "PopupMenu", font_body())
	var check := icon("check", 22)
	theme.set_icon("radio_checked", "PopupMenu", check)
	theme.set_icon("checked", "PopupMenu", check)
	theme.set_icon("radio_unchecked", "PopupMenu", icon("radio_unchecked", 22))
	theme.set_icon("unchecked", "PopupMenu", icon("unchecked", 22))


static func _scroll_bar(theme: Theme) -> void:
	for type in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type, flat(FIELD, 8, 7 if type == "VScrollBar" else 0, 7 if type == "HScrollBar" else 0))
		theme.set_stylebox("grabber", type, flat(BORDER, 8, 0, 0))
		theme.set_stylebox("grabber_highlight", type, flat(ACCENT_HOVER, 8, 0, 0))
		theme.set_stylebox("grabber_pressed", type, flat(ACCENT, 8, 0, 0))


static func _slider(theme: Theme) -> void:
	for type in ["HSlider", "VSlider"]:
		var horizontal: bool = type == "HSlider"
		theme.set_stylebox("slider", type, flat(TRACK, 6, 0 if horizontal else 5, 5 if horizontal else 0))
		theme.set_stylebox("grabber_area", type, flat(ACCENT, 6, 0 if horizontal else 5, 5 if horizontal else 0))
		theme.set_stylebox("grabber_area_highlight", type, flat(ACCENT_HOVER, 6, 0 if horizontal else 5, 5 if horizontal else 0))
		theme.set_icon("grabber", type, circle(TEXT, 30 if is_vr() else 22))
		theme.set_icon("grabber_highlight", type, circle(ACCENT_HOVER, 38 if is_vr() else 28))
		theme.set_icon("grabber_disabled", type, circle(MUTED, 30 if is_vr() else 22))
		theme.set_stylebox("focus", type, focus_ring(8))


static func _progress(theme: Theme) -> void:
	theme.set_stylebox("background", "ProgressBar", flat(TRACK, 3, 0, 0))
	theme.set_stylebox("fill", "ProgressBar", flat(ACCENT, 3, 0, 0))
	theme.set_type_variation("ResumeBar", "ProgressBar")
	theme.set_stylebox("background", "ResumeBar", flat(SCRIM, 3, 0, 0))
	theme.set_stylebox("fill", "ResumeBar", flat(ACCENT, 3, 0, 0))


static func _file_dialog(theme: Theme) -> void:
	var r := radius_sm()
	var pad := 14
	theme.set_stylebox("panel", "FileDialog", outlined(SURFACE_1, BORDER_STRONG, 1, concentric(r, pad), pad, pad))
	theme.set_stylebox("normal", "FileDialog", flat(SURFACE, r, 8, 4))
	theme.set_stylebox("hover", "FileDialog", hover(ACCENT_SOFT, r, 8, 4))
	theme.set_stylebox("pressed", "FileDialog", flat(ACCENT, r, 8, 4))
	theme.set_stylebox("selected", "FileDialog", flat(ACCENT, r, 8, 4))
	theme.set_color("font_color", "FileDialog", TEXT)
	theme.set_color("font_hover_color", "FileDialog", TEXT)
	theme.set_color("font_pressed_color", "FileDialog", ON_ACCENT)
	theme.set_color("font_selected_color", "FileDialog", ON_ACCENT)
	theme.set_color("selection_color", "FileDialog", ACCENT)
	theme.set_color("icon_normal_color", "FileDialog", MUTED)
	theme.set_color("icon_hover_color", "FileDialog", ACCENT_HOVER)
	theme.set_color("icon_pressed_color", "FileDialog", ON_ACCENT)
	theme.set_color("icon_selected_color", "FileDialog", ON_ACCENT)


static func _labels(theme: Theme) -> void:
	theme.set_color("font_color", "Label", TEXT)
	theme.set_type_variation("Title", "Label")
	theme.set_font_size("font_size", "Title", font_title())
	theme.set_type_variation("SectionTitle", "Label")
	theme.set_font_size("font_size", "SectionTitle", font_section())
	theme.set_color("font_color", "SectionTitle", ACCENT_HOVER)
	var heading := flat(TRANSPARENT, 0, 4, 2)
	heading.content_margin_top = 12 if is_vr() else 8
	theme.set_stylebox("normal", "SectionTitle", heading)
	theme.set_type_variation("NavSection", "SectionTitle")
	var nav_heading := flat(TRANSPARENT, 0, 12, 4)
	nav_heading.content_margin_left = 12
	nav_heading.content_margin_right = 0
	nav_heading.content_margin_top = 24 if is_vr() else 16
	theme.set_stylebox("normal", "NavSection", nav_heading)
	theme.set_color("font_color", "NavSection", MUTED)
	theme.set_font_size("font_size", "NavSection", font_caption())
	theme.set_type_variation("Caption", "Label")
	theme.set_font_size("font_size", "Caption", font_small())
	theme.set_color("font_color", "Caption", MUTED)
	theme.set_type_variation("Hint", "Label")
	theme.set_font_size("font_size", "Hint", font_small())
	theme.set_color("font_color", "Hint", MUTED)
	theme.set_type_variation("Warning", "Label")
	theme.set_font_size("font_size", "Warning", font_small())
	theme.set_color("font_color", "Warning", WARNING)


static func _panels(theme: Theme) -> void:
	var pad := island_padding()
	theme.set_stylebox("panel", "PanelContainer", outlined(Color(SURFACE_1, 0.90), RIM_BORDER, 1, radius_lg(), pad, pad))
	theme.set_type_variation("Sheet", "PanelContainer")
	var sheet := outlined(Color(SURFACE_0, SHEET_ALPHA), BORDER_STRONG, 1, radius_sheet(), 0, 0)
	theme.set_stylebox("panel", "Sheet", sheet)
	theme.set_type_variation("Rail", "PanelContainer")
	theme.set_stylebox("panel", "Rail", flat(TRANSPARENT, 0, 0, 0))
	theme.set_type_variation("RailOverlay", "Panel")
	var rail_overlay := outlined(Color(SURFACE_0, 0.94), RIM_BORDER, 1, radius_lg(), 0, 0)
	theme.set_stylebox("panel", "RailOverlay", rail_overlay)
	theme.set_type_variation("Group", "PanelContainer")
	theme.set_stylebox("panel", "Group", section_card_style())
	theme.set_type_variation("SectionCard", "PanelContainer")
	theme.set_stylebox("panel", "SectionCard", section_card_style())
	theme.set_type_variation("PlayerBar", "PanelContainer")
	theme.set_stylebox("panel", "PlayerBar", elevated_bar_style(-1, -1, 14 if is_vr() else 6))
	theme.set_type_variation("Bubble", "PanelContainer")
	var bubble_border := RIM_BORDER.lerp(Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.45), 0.35)
	theme.set_stylebox("panel", "Bubble", preload("res://scripts/theme_accent.gd").floating_surface(radius_md(), 12, 6, bubble_border, 0.96, 14))


static func _dialogs(theme: Theme) -> void:
	var r := radius_sm()
	var dlg_pad := 14
	for type in ["AcceptDialog", "ConfirmationDialog", "PopupPanel"]:
		theme.set_stylebox("panel", type, outlined(SURFACE_1, BORDER_STRONG, 1, concentric(r, dlg_pad), dlg_pad, dlg_pad))
	for type in ["Window", "AcceptDialog", "ConfirmationDialog", "FileDialog"]:
		theme.set_color("title_color", type, TEXT)
		theme.set_color("title_outline_modulate", type, TRANSPARENT)
	theme.set_type_variation("TooltipSurface", "PanelContainer")
	theme.set_stylebox("panel", "TooltipSurface", preload("res://scripts/theme_accent.gd").floating_surface(radius_md(), 14, 10, RIM_BORDER, 0.96, 12))
	theme.set_type_variation("TooltipLabel", "Label")
	theme.set_font_size("font_size", "TooltipLabel", font_small())
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_color("font_shadow_color", "TooltipLabel", TRANSPARENT)
	var list_pad := 8
	var r_list := concentric(r, list_pad)
	theme.set_stylebox("panel", "ItemList", outlined(FIELD, RIM_BORDER, 1, r_list, list_pad, list_pad))
	for state in ["selected", "selected_focus"]:
		theme.set_stylebox(state, "ItemList", outlined(ACCENT_SOFT, ACCENT, 1, r, 8, 4))
	theme.set_stylebox("cursor", "ItemList", focus_ring(r))
	theme.set_stylebox("cursor_unfocused", "ItemList", outlined(TRANSPARENT, RIM_BORDER, 1, r, 0, 0))
	theme.set_stylebox("focus", "ItemList", focus_ring(r_list))
	theme.set_stylebox("hovered", "ItemList", flat(SURFACE_2, r, 8, 4))
	for state in ["hovered_selected", "hovered_selected_focus"]:
		theme.set_stylebox(state, "ItemList", outlined(ACCENT_SOFT, ACCENT_HOVER, 1, r, 8, 4))
	theme.set_color("font_hovered_selected_color", "ItemList", TEXT)
	theme.set_color("font_color", "ItemList", TEXT)
	theme.set_color("font_selected_color", "ItemList", TEXT)
	theme.set_color("font_hovered_color", "ItemList", TEXT)

	for state in ["embedded_border", "embedded_unfocused_border"]:
		var border := ThemeDB.get_default_theme().get_stylebox(state, "Window").duplicate() as StyleBoxFlat
		border.bg_color = SURFACE_1
		border.border_color = RIM_BORDER
		border.corner_detail = 16
		border.anti_aliasing = true
		border.anti_aliasing_size = 1.0
		theme.set_stylebox(state, "Window", border)
	theme.set_stylebox("panel", "Tree", outlined(FIELD, RIM_BORDER, 1, r_list, list_pad, list_pad))
	theme.set_stylebox("focus", "Tree", focus_ring(r_list))
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		theme.set_stylebox(state, "Tree", outlined(ACCENT_SOFT, ACCENT, 1, r, 8, 4))
	for state in ["hovered", "hovered_dimmed", "button_hover", "custom_button_hover", "title_button_hover"]:
		theme.set_stylebox(state, "Tree", flat(SURFACE_2, r, 8, 4))
	for role in ["font_color", "font_hovered_color", "font_hovered_selected_color", "font_selected_color", "title_button_color"]:
		theme.set_color(role, "Tree", TEXT)
	for role in ["font_hovered_dimmed_color", "font_disabled_color"]:
		theme.set_color(role, "Tree", MUTED)
	for role in ["guide_color", "relationship_line_color"]:
		theme.set_color(role, "Tree", RAISED)
	theme.set_color("guide_color", "ItemList", RAISED)
	for role in ["drop_on_item_color", "drop_position_color", "parent_hl_line_color", "children_hl_line_color"]:
		theme.set_color(role, "Tree", ACCENT)


static func _toggles(theme: Theme) -> void:
	_button_colors(theme, "CheckButton", TEXT, TEXT)
	theme.set_constant("icon_max_width", "CheckButton", 64)
	for state in ["normal", "pressed", "disabled"]:
		theme.set_stylebox(state, "CheckButton", flat(TRANSPARENT))
	for state in ["hover", "hover_pressed"]:
		theme.set_stylebox(state, "CheckButton", hover(RAISED))
	for role in ["button_checked_color", "button_unchecked_color"]:
		theme.set_color(role, "CheckButton", Color.WHITE)
	var disabled_colors := {"track": FAINT.to_html(false), "thumb": ON_ACCENT.to_html(false), "border": FAINT.to_html(false)}
	var disabled_on := Icons.texture("switch_on", 48, disabled_colors)
	disabled_colors = {"track": FIELD.to_html(false), "thumb": FAINT.to_html(false), "border": FAINT.to_html(false)}
	var disabled_off := Icons.texture("switch_off", 48, disabled_colors)
	for suffix in ["", "_mirrored"]:
		theme.set_icon("checked" + suffix, "CheckButton", icon("switch_on", 24))
		theme.set_icon("unchecked" + suffix, "CheckButton", icon("switch_off", 24))
		theme.set_icon("checked_disabled" + suffix, "CheckButton", disabled_on)
		theme.set_icon("unchecked_disabled" + suffix, "CheckButton", disabled_off)


static func set_text_size(value: float, root: Node) -> void:
	if is_equal_approx(text_size, value):
		return
	text_size = value
	_refresh_themes()
	_scale_tree(root)


static func _scale_theme(theme: Theme) -> void:
	theme.default_font_size = roundi(font_body() * text_size)
	for type: StringName in theme.get_type_list():
		for key: StringName in theme.get_font_size_list(type):
			theme.set_font_size(key, type, roundi(theme.get_font_size(key, type) * text_size))


static func _scale_tree(node: Node) -> void:
	scale_control(node)
	for child in node.get_children():
		_scale_tree(child)


static func scale_control(node: Variant) -> void:
	preload("res://scripts/theme_accent.gd").scale_control_fast(node, text_size, UI_FONT_KEYS)
