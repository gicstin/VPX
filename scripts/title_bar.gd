extends CanvasLayer

const BASE_HEIGHT := 32.0
const BUTTON_WIDTH := 44.0
const ICON_SIZE := 13.0
const LOGO_SIZE := 16.0
const FONT_SIZE := 13.0
const RESIZE_EDGE := 6.0
const RESIZE_TOP := 4.0
const RESIZE_CORNER := 12.0
const RESIZE_TOP_RIGHT := 6.0
const DRAG_THRESHOLD := 4.0
const CLOSE_HOVER := Color("c42b1c")
const CLOSE_PRESSED := Color("a62114")

var desktop: CanvasLayer
var main: Node3D
var window_session: Node

var root: Control
var frame: Panel
var bar: PanelContainer
var bar_style: StyleBoxFlat
var frame_style: StyleBoxFlat
var row: HBoxContainer
var drag_area: HBoxContainer
var logo: TextureRect
var title_label: Label
var controls: HBoxContainer
var minimize_button: Button
var maximize_button: Button
var close_button: Button
var resize_handles: Dictionary = {}

var dpi_scale := 0.0
var bar_height := BASE_HEIGHT
var bar_alpha := 1.0
var pointer_inside := false
var pointer_position := Vector2(-1.0, -1.0)
var window_focused := true
var last_maximized := false
var last_docked := true
var drag_pending := false
var drag_origin := Vector2.ZERO
var fallback_dragging := false
var fallback_drag_offset := Vector2i.ZERO
var cached_title := "VPX"
var _control_buttons: Array[Button] = []
var _resize_list: Array[Control] = []
var _last_bar_w := -1.0
var _last_bar_h := -1.0
var _last_bar_filter := -1
var _last_btn_filter := -1
var _last_handles_size := Vector2(-1.0, -1.0)
var _last_handles_scale := -1.0
var _last_handles_active := false
var _handles_initialized := false
var _scale_poll_msec := -1000


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	bar = PanelContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar_style = StyleBoxFlat.new()
	bar_style.bg_color = VpxTheme.SURFACE_0
	bar_style.border_width_bottom = 1
	bar_style.border_color = VpxTheme._solid_border(VpxTheme.SURFACE_0, VpxTheme.RIM_BORDER)
	bar_style.set_content_margin_all(0)
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.gui_input.connect(_on_bar_input)
	root.add_child(bar)

	frame = Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_style = StyleBoxFlat.new()
	frame_style.draw_center = false
	frame_style.set_border_width_all(1)
	frame_style.border_color = VpxTheme.RIM_BORDER
	frame.add_theme_stylebox_override("panel", frame_style)
	root.add_child(frame)

	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(row)

	drag_area = HBoxContainer.new()
	drag_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drag_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drag_area.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(drag_area)

	var left_pad := MarginContainer.new()
	left_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_pad.mouse_filter = Control.MOUSE_FILTER_PASS
	left_pad.name = "BrandMargin"
	drag_area.add_child(left_pad)

	var brand_row := HBoxContainer.new()
	brand_row.name = "BrandRow"
	brand_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	brand_row.mouse_filter = Control.MOUSE_FILTER_PASS
	left_pad.add_child(brand_row)

	logo = TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_row.add_child(logo)

	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.clip_text = true
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.text = cached_title
	brand_row.add_child(title_label)

	controls = HBoxContainer.new()
	controls.add_theme_constant_override("separation", 0)
	controls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(controls)

	minimize_button = _make_window_button("window_minimize", "Minimize", _on_minimize, false)
	maximize_button = _make_window_button("window_maximize", "Maximize", _on_maximize, false)
	close_button = _make_window_button("window_close", "Close", _on_close, true)
	_control_buttons = [minimize_button, maximize_button, close_button]

	_build_resize_handles()
	_resize_list.assign(resize_handles.values())

	var win := get_window()
	window_focused = win.has_focus() if DisplayServer.get_name() != "headless" else true
	win.focus_entered.connect(func() -> void:
		window_focused = true
		_refresh_colors())
	win.focus_exited.connect(func() -> void:
		window_focused = false
		pointer_inside = false
		pointer_position = Vector2(-1.0, -1.0)
		drag_pending = false
		fallback_dragging = false
		_refresh_colors())
	win.mouse_entered.connect(func() -> void:
		pointer_inside = true
		pointer_position = get_viewport().get_mouse_position())
	win.mouse_exited.connect(func() -> void:
		pointer_inside = false
		pointer_position = Vector2(-1.0, -1.0))

	Settings.changed.connect(_on_settings_changed)
	_update_scale(true)
	_refresh_colors()
	_refresh_maximize_button(true)


func _make_window_button(icon_name: String, hint: String, callback: Callable, destructive: bool) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.expand_icon = false
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_constant_override("h_separation", 0)
	var normal_box := VpxTheme.flat(VpxTheme.TRANSPARENT, 0, 0, 0)
	var hover_box := VpxTheme.flat(CLOSE_HOVER if destructive else Color(VpxTheme.TEXT, 0.09), 0, 0, 0)
	var pressed_box := VpxTheme.flat(CLOSE_PRESSED if destructive else Color(VpxTheme.TEXT, 0.15), 0, 0, 0)
	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box)
	button.add_theme_stylebox_override("disabled", normal_box)
	button.add_theme_stylebox_override("focus", normal_box)
	button.set_meta("title_icon", icon_name)
	button.set_meta("destructive", destructive)
	Tooltips.set_text(button, hint)
	button.pressed.connect(callback)
	controls.add_child(button)
	return button


func _build_resize_handles() -> void:
	var specs := [
		[DisplayServer.WINDOW_EDGE_LEFT, Control.CURSOR_HSIZE],
		[DisplayServer.WINDOW_EDGE_RIGHT, Control.CURSOR_HSIZE],
		[DisplayServer.WINDOW_EDGE_TOP, Control.CURSOR_VSIZE],
		[DisplayServer.WINDOW_EDGE_BOTTOM, Control.CURSOR_VSIZE],
		[DisplayServer.WINDOW_EDGE_TOP_LEFT, Control.CURSOR_FDIAGSIZE],
		[DisplayServer.WINDOW_EDGE_TOP_RIGHT, Control.CURSOR_BDIAGSIZE],
		[DisplayServer.WINDOW_EDGE_BOTTOM_LEFT, Control.CURSOR_BDIAGSIZE],
		[DisplayServer.WINDOW_EDGE_BOTTOM_RIGHT, Control.CURSOR_FDIAGSIZE],
	]
	for spec in specs:
		var edge: int = spec[0]
		var handle := Control.new()
		handle.mouse_filter = Control.MOUSE_FILTER_STOP
		handle.mouse_default_cursor_shape = spec[1]
		handle.gui_input.connect(_on_resize_input.bind(edge))
		root.add_child(handle)
		resize_handles[edge] = handle


func is_enabled() -> bool:
	if Engine.is_embedded_in_editor():
		return false
	if main == null or not main.desktop_mode:
		return false
	if desktop != null and desktop.is_mini_active():
		return false
	if window_session != null and window_session.is_fullscreen():
		return false
	return true


func is_docked() -> bool:
	if not is_enabled():
		return false
	if main.panel != null and main.panel.visible:
		return true
	if main.player != null and main.player.current_path.is_empty():
		return true
	return false


func top_inset() -> float:
	return bar_height if is_docked() else 0.0


func overlay_inset() -> float:
	return bar_height if is_enabled() else 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var mouse := event as InputEventMouse
		var size := get_viewport().get_visible_rect().size
		pointer_position = mouse.position
		pointer_inside = Rect2(Vector2.ZERO, size).has_point(mouse.position)
		if is_enabled():
			_apply_drag_passthrough(_is_content_dragging())


func _is_content_dragging() -> bool:
	return desktop != null and (desktop.menu_pressed or desktop.video_pressed or desktop.seeking)


func _apply_drag_passthrough(dragging: bool) -> void:
	var bar_filter := Control.MOUSE_FILTER_IGNORE if (not bar.visible or dragging) else Control.MOUSE_FILTER_STOP
	if bar_filter != _last_bar_filter:
		_last_bar_filter = bar_filter
		bar.mouse_filter = bar_filter
	var btn_filter := Control.MOUSE_FILTER_IGNORE if dragging else Control.MOUSE_FILTER_STOP
	if btn_filter != _last_btn_filter:
		_last_btn_filter = btn_filter
		for button in _control_buttons:
			button.mouse_filter = btn_filter
	if dragging and _last_handles_active:
		_last_handles_active = false
		for handle in _resize_list:
			handle.visible = false


func is_pointer_over_bar() -> bool:
	return is_enabled() and bar.visible and bar_alpha > 0.05 and (drag_pending or _over_bar_zone())


func _over_bar_zone() -> bool:
	if not pointer_inside:
		return false
	var window_size := get_viewport().get_visible_rect().size
	return pointer_position.x >= 0.0 and pointer_position.x <= window_size.x and pointer_position.y >= 0.0 and pointer_position.y <= bar_height


func set_title(text: String) -> void:
	cached_title = text if not text.is_empty() else "VPX"
	if title_label != null:
		title_label.text = cached_title


func _display_scale() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	var screen := DisplayServer.window_get_current_screen()
	var scale := DisplayServer.screen_get_scale(screen)
	if scale > 1.01:
		return clampf(scale, 1.0, 2.5)
	var dpi := DisplayServer.screen_get_dpi(screen)
	if dpi > 96:
		return clampf(roundf(float(dpi) / 96.0 * 4.0) / 4.0, 1.0, 2.5)
	return 1.0


func _update_scale(force := false) -> void:
	if not force:
		var now := Time.get_ticks_msec()
		if now - _scale_poll_msec < 500:
			return
		_scale_poll_msec = now
	var next_scale := _display_scale()
	if not force and is_equal_approx(next_scale, dpi_scale):
		return
	dpi_scale = next_scale
	bar_height = roundf(BASE_HEIGHT * dpi_scale)
	var button_w := roundf(BUTTON_WIDTH * dpi_scale)
	var pad_h := roundi(12.0 * dpi_scale)
	var gap := roundi(10.0 * dpi_scale)
	var logo_px := roundi(LOGO_SIZE * dpi_scale)
	var icon_px := roundi(ICON_SIZE * dpi_scale)
	var font_px := clampi(roundi(FONT_SIZE * dpi_scale), 12, roundi(bar_height * 0.5))

	var brand_margin := drag_area.get_node("BrandMargin") as MarginContainer
	brand_margin.add_theme_constant_override("margin_left", pad_h)
	brand_margin.add_theme_constant_override("margin_right", pad_h)
	var brand_row := brand_margin.get_node("BrandRow") as HBoxContainer
	brand_row.add_theme_constant_override("separation", gap)

	logo.custom_minimum_size = Vector2(logo_px, logo_px)
	logo.texture = VpxTheme.icon("logo", logo_px)

	var font := ThemeDB.fallback_font.duplicate() as FontFile
	if font != null:
		font.oversampling = dpi_scale
		title_label.add_theme_font_override("font", font)
	title_label.set_meta("vpx_font_font_size", font_px)
	title_label.add_theme_font_size_override("font_size", font_px)

	for button in [minimize_button, maximize_button, close_button]:
		button.custom_minimum_size = Vector2(button_w, bar_height)
		button.add_theme_constant_override("icon_max_width", icon_px)
		button.icon = VpxTheme.icon(str(button.get_meta("title_icon")), icon_px)


func _on_settings_changed() -> void:
	_refresh_colors()
	var font_px := clampi(roundi(FONT_SIZE * maxf(dpi_scale, 1.0)), 12, roundi(bar_height * 0.5))
	title_label.set_meta("vpx_font_font_size", font_px)
	title_label.add_theme_font_size_override("font_size", font_px)


func _refresh_colors() -> void:
	var active_logo := VpxTheme.ACCENT if window_focused else Color(VpxTheme.ACCENT, 0.55)
	logo.modulate = active_logo
	title_label.add_theme_color_override("font_color", VpxTheme.TEXT if window_focused else VpxTheme.MUTED)
	frame_style.border_color = VpxTheme.RIM_BORDER if window_focused else Color(1.0, 1.0, 1.0, 0.06)
	var idle_icon := VpxTheme.MUTED if window_focused else VpxTheme.FAINT
	for button in [minimize_button, maximize_button, close_button]:
		var destructive := bool(button.get_meta("destructive"))
		button.add_theme_color_override("icon_normal_color", idle_icon)
		button.add_theme_color_override("icon_hover_color", Color.WHITE if destructive else VpxTheme.TEXT)
		button.add_theme_color_override("icon_pressed_color", Color.WHITE if destructive else VpxTheme.TEXT)
		button.add_theme_color_override("icon_hover_pressed_color", Color.WHITE if destructive else VpxTheme.TEXT)
		button.add_theme_color_override("icon_focus_color", idle_icon)
	_refresh_bar_style(last_docked, true)


func _refresh_maximize_button(force := false) -> void:
	var maximized: bool = window_session != null and window_session.is_maximized()
	if not force and maximized == last_maximized:
		return
	last_maximized = maximized
	var icon_name := "window_restore" if maximized else "window_maximize"
	maximize_button.set_meta("title_icon", icon_name)
	maximize_button.icon = VpxTheme.icon(icon_name, roundi(ICON_SIZE * maxf(dpi_scale, 1.0)))
	Tooltips.set_text(maximize_button, "Restore" if maximized else "Maximize")


func _refresh_bar_style(docked: bool, force := false) -> void:
	if not force and docked == last_docked:
		return
	last_docked = docked
	var bg := VpxTheme.SURFACE_0 if docked else Color(VpxTheme.SURFACE_0, 0.88)
	bar_style.bg_color = bg
	bar_style.border_color = VpxTheme._solid_border(VpxTheme.SURFACE_0, VpxTheme.RIM_BORDER) if docked else Color(1.0, 1.0, 1.0, 0.08)


func _process(delta: float) -> void:
	var enabled := is_enabled()
	visible = enabled
	if not enabled:
		drag_pending = false
		fallback_dragging = false
		return
	_update_scale()
	_refresh_maximize_button()
	var window_size := get_viewport().get_visible_rect().size
	if window_size.x < 1.0 or window_size.y < 1.0:
		return

	var docked := is_docked()
	_refresh_bar_style(docked)
	var content_dragging := _is_content_dragging()
	var over_bar := not content_dragging and _over_bar_zone()
	if (over_bar or drag_pending) and desktop != null:
		desktop.idle = 0.0

	var show_bar: bool = docked or over_bar or drag_pending or (desktop != null and desktop.idle < desktop.CURSOR_IDLE_SECONDS) or (main.player != null and (main.player.paused or main.player.is_image()))
	var target_alpha := 1.0 if show_bar else 0.0
	if docked:
		bar_alpha = 1.0
	else:
		var rate := 14.0 if target_alpha > bar_alpha else 6.0
		bar_alpha = lerpf(bar_alpha, target_alpha, 1.0 - exp(-delta * rate))
		if absf(bar_alpha - target_alpha) < 0.01:
			bar_alpha = target_alpha

	if window_size.x != _last_bar_w or bar_height != _last_bar_h:
		_last_bar_w = window_size.x
		_last_bar_h = bar_height
		bar.position = Vector2.ZERO
		bar.size = Vector2(window_size.x, bar_height)
	if not is_equal_approx(bar.modulate.a, bar_alpha):
		bar.modulate.a = bar_alpha
	var bar_vis := bar_alpha > 0.02
	if bar.visible != bar_vis:
		bar.visible = bar_vis
	_apply_drag_passthrough(content_dragging)

	var maximized: bool = window_session != null and window_session.is_maximized()
	var show_frame := not maximized
	if frame.visible != show_frame:
		frame.visible = show_frame
	var can_resize := DisplayServer.get_name() != "headless" and window_size.x >= 120.0 and window_size.y >= 120.0
	_layout_resize_handles(window_size, show_frame and can_resize and not content_dragging)


func _layout_resize_handles(window_size: Vector2, active: bool) -> void:
	if _handles_initialized and active == _last_handles_active and (not active or (window_size == _last_handles_size and is_equal_approx(dpi_scale, _last_handles_scale))):
		return
	_handles_initialized = true
	_last_handles_active = active
	for handle in _resize_list:
		if handle.visible != active:
			handle.visible = active
	if not active:
		return
	_last_handles_size = window_size
	_last_handles_scale = dpi_scale
	var w := window_size.x
	var h := window_size.y
	var edge := roundf(RESIZE_EDGE * dpi_scale)
	var top := roundf(RESIZE_TOP * dpi_scale)
	var corner := roundf(RESIZE_CORNER * dpi_scale)
	var tr := roundf(RESIZE_TOP_RIGHT * dpi_scale)
	_place_handle(DisplayServer.WINDOW_EDGE_TOP_LEFT, 0.0, 0.0, corner, corner)
	_place_handle(DisplayServer.WINDOW_EDGE_TOP_RIGHT, w - tr, 0.0, tr, tr)
	_place_handle(DisplayServer.WINDOW_EDGE_BOTTOM_LEFT, 0.0, h - corner, corner, corner)
	_place_handle(DisplayServer.WINDOW_EDGE_BOTTOM_RIGHT, w - corner, h - corner, corner, corner)
	_place_handle(DisplayServer.WINDOW_EDGE_TOP, corner, 0.0, maxf(w - corner - tr, 0.0), top)
	_place_handle(DisplayServer.WINDOW_EDGE_BOTTOM, corner, h - edge, maxf(w - corner * 2.0, 0.0), edge)
	_place_handle(DisplayServer.WINDOW_EDGE_LEFT, 0.0, corner, edge, maxf(h - corner * 2.0, 0.0))
	_place_handle(DisplayServer.WINDOW_EDGE_RIGHT, w - edge, tr, edge, maxf(h - tr - corner, 0.0))


func _place_handle(edge: int, x: float, y: float, w: float, h: float) -> void:
	var handle: Control = resize_handles[edge]
	handle.position = Vector2(x, y)
	handle.size = Vector2(w, h)


func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				if button.double_click:
					drag_pending = false
					fallback_dragging = false
					_on_title_double_click()
				else:
					drag_pending = true
					drag_origin = button.position
			else:
				drag_pending = false
				fallback_dragging = false
			bar.accept_event()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			bar.accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if drag_pending:
			if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
				drag_pending = false
			elif motion.position.distance_to(drag_origin) >= DRAG_THRESHOLD:
				drag_pending = false
				_start_window_drag(drag_origin)
			bar.accept_event()
		elif fallback_dragging:
			if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
				fallback_dragging = false
			elif DisplayServer.get_name() != "headless":
				DisplayServer.window_set_position(DisplayServer.mouse_get_position() - fallback_drag_offset)
			bar.accept_event()


func _on_title_double_click() -> void:
	if window_session == null:
		return
	if DisplayServer.get_name() != "headless" and DisplayServer.window_minimize_on_title_dbl_click():
		window_session.minimize()
	else:
		window_session.toggle_maximize()
	_refresh_maximize_button(true)


func _start_window_drag(local_origin: Vector2) -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	if window_session != null and window_session.is_maximized() and window_session.uses_usable_maximize():
		var ratio := local_origin.x / maxf(bar.size.x, 1.0)
		window_session.restore_for_drag(ratio, local_origin.y)
		_refresh_maximize_button(true)
	if DisplayServer.has_feature(DisplayServer.FEATURE_WINDOW_DRAG):
		DisplayServer.window_start_drag()
	else:
		fallback_dragging = true
		fallback_drag_offset = DisplayServer.mouse_get_position() - DisplayServer.window_get_position()


func _on_resize_input(event: InputEvent, edge: int) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			if DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor() and DisplayServer.has_feature(DisplayServer.FEATURE_WINDOW_DRAG):
				DisplayServer.window_start_resize(edge as DisplayServer.WindowResizeEdge)
			var handle: Control = resize_handles[edge]
			handle.accept_event()


func _on_minimize() -> void:
	if window_session != null:
		window_session.minimize()


func _on_maximize() -> void:
	if window_session != null:
		window_session.toggle_maximize()
		_refresh_maximize_button(true)


func _on_close() -> void:
	get_tree().root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()
