extends CanvasLayer

const TitleBar := preload("res://scripts/title_bar.gd")
const DesktopGlassShader := preload("res://shaders/desktop_glass.gdshader")
const MENU_FILL := 0.97
const MIN_CANVAS := Vector2(960.0, 560.0)
const MAX_CANVAS := Vector2(2048.0, 1280.0)
const MAX_BACKING := Vector2(4096.0, 2560.0)
const SUPERSAMPLE := 1.0
const MENU_REVEAL_SCALE := 0.97
const BACKDROP_ALPHA := 0.4
const OSD_BOTTOM_MARGIN := 0.04
const OSD_TOP_MARGIN := 0.035
const LOOK_SPEED := 0.003
const CLICK_SLOP := 6.0
const CURSOR_IDLE_SECONDS := 2.0
const OSD_REFRESH_SECONDS := 0.25
const SEEK_INTERVAL_SECONDS := 0.025
const SEEK_BAR_REACH := 28.0
const SPHERE_FOV := 75.0
const FOV_RANGE := Vector2(30.0, 110.0)
const FOV_STEP := 5.0

var main: Node3D
var camera: Camera3D
var screen: MeshInstance3D
var panel: Node3D
var ui_viewport: SubViewport
var osd: FloatPanel
var player: VPXPlayer

var _mini_player: Control
var mini_player: Control:
	get:
		return _get_mini_player()
var mini_button: Button
var title_bar: TitleBar
var backdrop: ColorRect
var opaque_layer: CanvasLayer
var menu_rect: TextureRect
var osd_rect: TextureRect
var radial_rect: TextureRect
var menu_glass: ShaderMaterial
var osd_glass: ShaderMaterial
var radial_glass: ShaderMaterial
var _menu_glass_strength := -1.0
var preview_panel: PanelContainer
var preview_image: TextureRect
var preview_label: Label
var _previews: Node
var previews: Node:
	get: return PerfHelpers.ensure_desktop_previews(self)
	set(v): _previews = v
var preview_time := -1.0
var preview_snapped := -1.0
var preview_generation := -1
var menu_pressed := false
var menu_hovered := false
var press_position := Vector2.ZERO
var video_pressed := false
var menu_click_pressed := false
var dragged := false
var pan_hint_shown := false
var click_toggled := false
var skip_release := false
var seeking := false
var last_seek := -1.0
var last_seek_target := -1.0
var idle := 0.0
var osd_cooldown := 0.0
var sphere_fov := SPHERE_FOV
var resync_frames := 0
var last_canvas := Vector2i.ZERO
var last_backing := Vector2i.ZERO
var glass_copy: BackBufferCopy
var _window: Window


func _ready() -> void:
	layer = 10
	backdrop = ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.0)
	osd_rect = _texture_rect(osd.viewport.get_texture())
	menu_rect = _texture_rect(ui_viewport.get_texture())
	menu_glass = _make_glass_material(10.0, 0.28, 0.14)
	menu_rect.material = menu_glass
	osd_glass = _make_glass_material(8.0, 0.32, 0.10)
	osd_rect.material = osd_glass
	Settings.changed.connect(_sync_glass_accent)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.visible = false
	add_child(backdrop)
	glass_copy = PerfHelpers.add_glass_copy(self)
	for control: Control in [osd_rect, menu_rect]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.visible = false
		add_child(control)
	PerfHelpers.bind_desktop_radial(self, main.get("_radial_menu"))
	_build_seek_preview()
	_window = get_window()
	_window.mouse_exited.connect(_on_window_mouse_exited)
	_window.files_dropped.connect(_on_files_dropped)
	Settings.changed.connect(_on_settings_changed)
	panel.quad.visible = false
	osd.quad.visible = false
	var reticle := ui_viewport.get_node_or_null("UI/Reticle") as Control
	if reticle != null:
		reticle.set_process(false)
		reticle.set_process_input(false)
		reticle.visible = false
	screen.flat_desktop = true
	screen.refresh()
	opaque_layer = CanvasLayer.new()
	opaque_layer.layer = 1000
	var opaque := ColorRect.new()
	opaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opaque.set_anchors_preset(Control.PRESET_FULL_RECT)
	opaque.material = ShaderMaterial.new()
	opaque.material.shader = preload("res://shaders/opaque_window.gdshader")
	opaque_layer.add_child(opaque)
	add_child(opaque_layer)
	title_bar = TitleBar.new()
	title_bar.desktop = self
	title_bar.main = main
	title_bar.window_session = main.window_session
	title_bar.set_title(main._window_title())
	add_child(title_bar)
	mini_button = Button.new()
	mini_button.theme = VpxTheme.build()
	mini_button.icon = VpxTheme.icon("mini_player", VpxTheme.ICON_SIZE)
	mini_button.theme_type_variation = &"FlatIcon"
	var mini_hit := VpxTheme.min_hit()
	mini_button.custom_minimum_size = Vector2(mini_hit, mini_hit)
	mini_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mini_button.focus_mode = Control.FOCUS_NONE
	mini_button.expand_icon = true
	mini_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mini_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	mini_button.add_theme_constant_override("h_separation", 0)
	Tooltips.set_text(mini_button, "Mini player · Ctrl+Shift+M")
	mini_button.pressed.connect(func() -> void: mini_player.enter())
	var controls: Node = main.ui.get_node("%VolumeLabel").get_parent()
	controls.add_child(mini_button)
	controls.move_child(mini_button, main.ui.get_node("%VolumeLabel").get_index() + 1)



func _build_seek_preview() -> void:
	preview_panel = PanelContainer.new()
	preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_panel.add_theme_stylebox_override("panel", preload("res://scripts/theme_accent.gd").floating_surface(14, 10, 10, VpxTheme.RIM_BORDER, 0.96, 16))
	preview_panel.visible = false
	add_child(preview_panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	preview_panel.add_child(column)
	preview_image = TextureRect.new()
	preview_image.custom_minimum_size = Vector2(352, 198)
	preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_mat := ShaderMaterial.new()
	preview_mat.shader = preload("res://shaders/rounded_artwork.gdshader")
	preview_mat.set_shader_parameter("corner_radius", 8.0)
	preview_image.material = preview_mat
	preview_image.resized.connect(func() -> void: preview_mat.set_shader_parameter("bounds", preview_image.size))
	column.add_child(preview_image)
	preview_label = Label.new()
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	preview_label.add_theme_font_size_override("font_size", 18)
	VpxTheme.apply_tabular_numerals(preview_label)
	preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(preview_label)


func _make_glass_material(blur: float, mix_amount: float, sheen: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = DesktopGlassShader
	mat.set_shader_parameter("blur_radius", blur)
	mat.set_shader_parameter("backdrop_mix", mix_amount)
	mat.set_shader_parameter("rim_sheen", sheen)
	mat.set_shader_parameter("accent_color", VpxTheme.ACCENT)
	return mat


func _on_settings_changed() -> void:
	if not Settings.seek_previews:
		_hide_seek_preview()


func _on_window_mouse_exited() -> void:
	_set_menu_hover(false)
	if not seeking:
		_hide_seek_preview()


func _on_files_dropped(files: PackedStringArray) -> void:
	if main.ui.open_dropped(files) == "folder" and not is_mini_active():
		main._open_menu()


func _exit_tree() -> void:
	if Settings.changed.is_connected(_sync_glass_accent):
		Settings.changed.disconnect(_sync_glass_accent)
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)
	if is_instance_valid(_window):
		if _window.mouse_exited.is_connected(_on_window_mouse_exited):
			_window.mouse_exited.disconnect(_on_window_mouse_exited)
		if _window.files_dropped.is_connected(_on_files_dropped):
			_window.files_dropped.disconnect(_on_files_dropped)


func _sync_glass_accent() -> void:
	for mat: ShaderMaterial in [menu_glass, osd_glass, radial_glass]:
		if mat != null:
			mat.set_shader_parameter("accent_color", VpxTheme.ACCENT)


func set_ambient_tint(color: Color) -> void:
	for mat: ShaderMaterial in [menu_glass, osd_glass, radial_glass]:
		if mat != null:
			mat.set_shader_parameter("ambient_tint", color)


func _texture_rect(texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return rect


func _process(delta: float) -> void:
	var window := get_viewport().get_visible_rect().size
	if window.x < 1.0 or window.y < 1.0:
		return
	var actual := DisplayServer.window_get_size()
	if Vector2i(window) != actual and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_MINIMIZED:
		resync_frames += 1
		if resync_frames > 3:
			resync_frames = 0
			get_window().size = actual
	else:
		resync_frames = 0
	var mini_on := is_mini_active()
	mini_button.visible = main.desktop_mode and not mini_on
	opaque_layer.visible = not mini_on
	if mini_on:
		menu_rect.visible = false
		backdrop.visible = false
		osd_rect.visible = false
		if radial_rect != null:
			radial_rect.visible = false
		if preview_panel.visible:
			_hide_seek_preview()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_fit_camera(window)
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		menu_pressed = false
		video_pressed = false
		seeking = false
		skip_release = false
	if menu_click_pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		menu_click_pressed = false
	_layout_menu(window)
	if not panel.visible:
		_set_menu_hover(false)
	_layout_osd(window)
	_layout_radial(window)
	PerfHelpers.sync_glass_copy(glass_copy, menu_rect, osd_rect, radial_rect)
	_fit_camera(window)
	_update_cursor(delta)
	osd_cooldown -= delta
	var rm: Node3D = main.get("_radial_menu")
	var radial_open: bool = rm != null and rm.active
	var show_preview_eligible := osd.visible and not panel.visible and not radial_open
	var has_marks := false
	if show_preview_eligible or preview_panel.visible:
		has_marks = not player.bookmarks().is_empty() or not player.chapters.is_empty()
	if show_preview_eligible and not preview_panel.visible and (Settings.seek_previews or has_marks):
		_update_seek_preview(get_viewport().get_mouse_position())
	if preview_panel.visible:
		if (not Settings.seek_previews and not has_marks) or not show_preview_eligible or (Settings.seek_previews and (_previews == null or _previews.path != player.current_path)):
			_hide_seek_preview()
		else:
			osd.remaining = maxf(osd.remaining, 0.5)
			_position_seek_preview()


func title_bar_inset() -> float:
	return title_bar.top_inset() if title_bar != null else 0.0


func title_bar_overlay_inset() -> float:
	return title_bar.overlay_inset() if title_bar != null else 0.0


func _sync_viewport(window: Vector2) -> void:
	if not main.desktop_mode or main.get_viewport().use_xr:
		return
	var top := title_bar_inset()
	var area := Vector2(window.x, maxf(window.y - top, 1.0))
	var fill := (area * MENU_FILL).floor()
	var ui_scale_pref := clampf(Settings.ui_size, 0.8, 1.25)
	var logical := Vector2(
		clampf(fill.x / ui_scale_pref, MIN_CANVAS.x, MAX_CANVAS.x),
		clampf(fill.y / ui_scale_pref, MIN_CANVAS.y, MAX_CANVAS.y)
	).round()
	var fit := minf(fill.x / logical.x, fill.y / logical.y)
	var display := (logical * fit).round()
	var raw_backing := display * SUPERSAMPLE
	var cap := minf(1.0, minf(MAX_BACKING.x / maxf(raw_backing.x, 1.0), MAX_BACKING.y / maxf(raw_backing.y, 1.0)))
	var backing := (raw_backing * cap).round()
	var logical_i := Vector2i(maxi(int(logical.x), 1), maxi(int(logical.y), 1))
	var backing_i := Vector2i(maxi(int(backing.x), 1), maxi(int(backing.y), 1))
	if ui_viewport.msaa_2d != Viewport.MSAA_DISABLED:
		ui_viewport.msaa_2d = Viewport.MSAA_DISABLED
	var changed := ui_viewport.size_2d_override != logical_i or ui_viewport.size != backing_i
	if not changed:
		return
	last_canvas = logical_i
	last_backing = backing_i
	ui_viewport.size_2d_override = logical_i
	ui_viewport.size = backing_i
	if main.ui != null and main.ui.has_method("refresh_adaptive_layout"):
		main.ui.call("refresh_adaptive_layout")


func ui_scale(window: Vector2) -> float:
	var canvas := Vector2(ui_viewport.size_2d_override if ui_viewport.size_2d_override != Vector2i.ZERO else ui_viewport.size)
	var top := title_bar_inset()
	var area := Vector2(window.x, maxf(window.y - top, 1.0))
	var fill := (area * MENU_FILL).floor()
	return minf(fill.x / canvas.x, fill.y / canvas.y)


func _layout_menu(window: Vector2) -> void:
	_sync_viewport(window)
	var shown: bool = panel.visible
	menu_rect.visible = shown
	backdrop.visible = shown
	if not shown:
		return
	var top := title_bar_inset()
	var area := Vector2(window.x, maxf(window.y - top, 1.0))
	var reveal: float = panel.reveal
	var canvas := Vector2(ui_viewport.size_2d_override if ui_viewport.size_2d_override != Vector2i.ZERO else ui_viewport.size)
	var display := (canvas * ui_scale(window)).round()
	menu_rect.size = display if reveal >= 0.999 else (display * lerpf(MENU_REVEAL_SCALE, 1.0, reveal)).round()
	menu_rect.position = Vector2((area.x - menu_rect.size.x) * 0.5, top + (area.y - menu_rect.size.y) * 0.5).floor()
	menu_rect.modulate.a = panel.effective_opacity()
	backdrop.position = Vector2(0.0, top)
	backdrop.size = area
	backdrop.color.a = BACKDROP_ALPHA * reveal * (0.15 if panel.peeking else 1.0)
	if menu_glass != null:
		var strength := 0.35 if panel.peeking else 1.0
		if not is_equal_approx(strength, _menu_glass_strength):
			_menu_glass_strength = strength
			menu_glass.set_shader_parameter("glass_strength", strength)


func _layout_osd(window: Vector2) -> void:
	osd_rect.visible = osd.visible
	if not osd.visible:
		return
	var osd_scale := clampf(minf(window.x / 1554.0, window.y / 960.0) * Settings.ui_size, 0.55, 1.25)
	osd_rect.size = (Vector2(osd.viewport.size_2d_override) * osd_scale).round()
	var top := title_bar_overlay_inset()
	var y := top + clampf(window.y * OSD_TOP_MARGIN, 12.0, 28.0) if not osd.is_timeline_visible() else window.y * (1.0 - OSD_BOTTOM_MARGIN) - osd_rect.size.y
	osd_rect.position = Vector2((window.x - osd_rect.size.x) * 0.5, y).round()
	osd_rect.modulate.a = osd.opacity


func bind_radial_menu(rm: Node3D) -> void:
	PerfHelpers.bind_desktop_radial(self, rm)


func _on_preview_ready(path: String) -> void:
	if _previews != null and _previews.request_owner == self and preview_panel.visible and path == player.current_path:
		_show_preview_frame(); preview_panel.reset_size(); _position_seek_preview()


func _layout_radial(window: Vector2) -> void:
	var rm: Node3D = main.get("_radial_menu")
	if rm == null:
		return
	if radial_rect == null:
		PerfHelpers.bind_desktop_radial(self, rm)
	var shown: bool = rm.visible
	radial_rect.visible = shown
	if not shown:
		return
	var scale := clampf(minf(window.x / 1400.0, window.y / 860.0) * Settings.ui_size, 0.65, 1.15)
	var px := roundf(rm.CANVAS_SIZE * scale)
	var top := title_bar_inset()
	var area := Vector2(window.x, maxf(window.y - top, 1.0))
	radial_rect.size = Vector2(px, px)
	radial_rect.position = Vector2((area.x - px) * 0.5, top + (area.y - px) * 0.5).round()
	radial_rect.modulate.a = rm.opacity


func _is_flat() -> bool:
	if main._resonance_field != null and main._resonance_field.active and not player.is_visualizer_overlay_active():
		return false
	return Settings.projection == Settings.ProjectionMode.FLAT


func _fit_camera(window: Vector2) -> void:
	if not _is_flat():
		var zoom: float = Settings.visualizer_zoom if main._resonance_field != null and main._resonance_field.active and not player.is_visualizer_overlay_active() else 1.0
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(sphere_fov) * 0.5) / zoom))
		return
	var quad := screen.mesh as QuadMesh
	if quad == null or quad.size.x <= 0.0 or quad.size.y <= 0.0:
		return
	camera.global_transform = Transform3D(screen.global_basis.orthonormalized(), screen.get_parent().global_position)
	var tiles := float(Settings.flat_image_tiles()) if player.is_image() else 1.0
	var height := maxf(quad.size.y, quad.size.x * window.y / window.x) / tiles
	camera.fov = rad_to_deg(2.0 * atan(height * 0.5 / Settings.SCREEN_DISTANCE))


func _update_cursor(delta: float) -> void:
	idle += delta
	var over_title: bool = title_bar != null and title_bar.is_pointer_over_bar()
	var rm: Node3D = main.get("_radial_menu")
	var radial_open: bool = rm != null and rm.active
	var hide: bool = not over_title and not panel.visible and not radial_open and not player.is_image() and not player.is_music_mode() and not player.paused and player.is_playing() and idle > CURSOR_IDLE_SECONDS
	var mode := Input.MOUSE_MODE_HIDDEN if hide else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func toggle_fullscreen() -> void:
	main.window_session.toggle_fullscreen()


func handle_key(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false
	if event.keycode == KEY_M and event.ctrl_pressed and event.shift_pressed:
		mini_player.enter()
		return true
	if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
		toggle_fullscreen()
		return true
	return false


func is_mini_active() -> bool:
	return _mini_player != null and (_mini_player.active or _mini_player.busy)


func _get_mini_player() -> Control:
	if _mini_player == null:
		_mini_player = load("res://scripts/mini_player.gd").new()
		_mini_player.desktop = self
		add_child(_mini_player)
	return _mini_player


func handle_input(event: InputEvent) -> bool:
	if is_mini_active():
		return event is InputEventMouse
	var mouse := event as InputEventMouse
	if mouse == null:
		return false
	if mouse is InputEventMouseMotion:
		idle = 0.0
	var side := mouse as InputEventMouseButton
	if side != null and side.button_index in [MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		if side.pressed:
			_side_button(side.button_index == MOUSE_BUTTON_XBUTTON1)
		return true
	var rm: Node3D = main.get("_radial_menu")
	if rm != null and rm.active and radial_rect != null:
		var center := radial_rect.position + radial_rect.size * 0.5
		var radius := maxf(radial_rect.size.x * 0.405, 1.0)
		var delta_v := (mouse.position - center) / radius
		rm.aim_from_2d(Vector2(delta_v.x, -delta_v.y))
		var mb := mouse as InputEventMouseButton
		if mb != null and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT: rm.trigger_selected()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				if rm.can_go_back(): rm.go_back()
				else: rm.cancel_wheel()
			elif mb.button_index == MOUSE_BUTTON_MIDDLE: rm.grip_selected()
		return true
	if panel.is_open() or menu_pressed:
		return _menu_input(mouse)
	return _video_input(mouse)


func _side_button(back: bool) -> void:
	if panel.is_open():
		if back:
			main.ui.navigate_library_up()
	elif not player.current_path.is_empty():
		main.step_file(-1 if back else 1)


func _menu_input(mouse: InputEventMouse) -> bool:
	var button := mouse as InputEventMouseButton
	var inside := menu_rect.get_rect().has_point(mouse.position)
	_set_menu_hover(inside)
	if button != null and button.pressed and not inside and not menu_pressed:
		if button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			panel.close()
		return true
	var left_button := button != null and button.button_index == MOUSE_BUTTON_LEFT
	if left_button and not button.pressed:
		menu_pressed = false
	var rect := menu_rect.get_rect()
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return true
	var canvas := Vector2(ui_viewport.size_2d_override if ui_viewport.size_2d_override != Vector2i.ZERO else ui_viewport.size)
	var forwarded := mouse.duplicate() as InputEventMouse
	forwarded.position = (mouse.position - rect.position) / rect.size * canvas
	forwarded.global_position = forwarded.position
	var motion := forwarded as InputEventMouseMotion
	if motion != null:
		motion.relative *= canvas / rect.size
	if PopupDismiss.outside_press(ui_viewport, forwarded):
		return true
	if left_button and button.pressed:
		menu_pressed = true
	var opens_popup := button != null and button.pressed and button.button_index == MOUSE_BUTTON_RIGHT and ui_viewport.get_embedded_subwindows().is_empty()
	ui_viewport.push_input(forwarded, true)
	if opens_popup:
		for window in ui_viewport.get_embedded_subwindows():
			var popup := window as Popup
			if popup != null and popup.visible:
				var release := forwarded.duplicate() as InputEventMouseButton
				release.pressed = false
				release.button_mask &= ~MOUSE_BUTTON_MASK_RIGHT
				popup.popup_hide.connect(ui_viewport.push_input.bind(release, true), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	return true


func _set_menu_hover(inside: bool) -> void:
	if menu_hovered == inside:
		return
	menu_hovered = inside
	if inside:
		ui_viewport.notify_mouse_entered()
	else:
		ui_viewport.notify_mouse_exited()


func _flat_video_rect(window: Vector2) -> Rect2:
	var quad := screen.mesh as QuadMesh
	if quad == null or quad.size.x <= 0.0 or quad.size.y <= 0.0 or window.x <= 0.0 or window.y <= 0.0:
		return Rect2(Vector2.ZERO, window)
	var tiles := float(Settings.flat_image_tiles()) if player.is_image() else 1.0
	var height := maxf(quad.size.y, quad.size.x * window.y / window.x) / tiles
	var px_size := Vector2(window.y * (quad.size.x / tiles) / height, window.y * (quad.size.y / tiles) / height)
	return Rect2((window - px_size) * 0.5, px_size)


func _video_input(mouse: InputEventMouse) -> bool:
	var button := mouse as InputEventMouseButton
	if button != null:
		_video_button(button)
		return true
	if seeking:
		_seek_at(mouse.position)
		return true
	var motion := mouse as InputEventMouseMotion
	var drag_left := video_pressed and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	var drag_right := menu_click_pressed and (motion.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0
	if drag_left or drag_right:
		if motion.position.distance_to(press_position) > CLICK_SLOP:
			dragged = true
		if dragged and _is_flat() and drag_left:
			if Settings.flat_pan_limit(Settings.pan_tiled) <= 0.0001:
				if not pan_hint_shown:
					pan_hint_shown = true
					main._show_status("Zoom in (Ctrl+Scroll or =) to pan")
			else:
				var rect := _flat_video_rect(get_viewport().get_visible_rect().size)
				var zoom := maxf(Settings.picture_zoom, 0.01)
				Settings.pan_photo(Vector2(-motion.relative.x / maxf(rect.size.x, 1.0), -motion.relative.y / maxf(rect.size.y, 1.0)) / zoom)
		elif dragged and not _is_flat():
			var speed := LOOK_SPEED / maxf(screen.displayed_zoom, 1.0)
			var previous := camera.global_basis.orthonormalized()
			camera.rotate_y(-motion.relative.x * speed)
			camera.rotate_object_local(Vector3.RIGHT, -motion.relative.y * speed)
			if main._resonance_field != null and main._resonance_field.active and not main.music_grab_moves_scene():
				main._resonance_field.rotate_scene(camera.global_basis.orthonormalized() * previous.inverse())
		return true
	_reveal_osd()
	_update_seek_preview(mouse.position)
	return true


func _video_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			if button.pressed:
				skip_release = false
				if _over_osd(button.position):
					seeking = _near_seek_bar(button.position)
					if seeking:
						last_seek_target = -1.0
						_seek_at(button.position)
					return
				if button.double_click:
					toggle_fullscreen()
					if click_toggled:
						main.toggle_pause()
					click_toggled = false
					skip_release = true
					return
				press_position = button.position
				dragged = false
				pan_hint_shown = false
				video_pressed = true
				click_toggled = false
				return
			if seeking:
				_seek_at(button.position, true)
				seeking = false
				_update_seek_preview(button.position)
				return
			if video_pressed and not dragged and not skip_release:
				main.toggle_pause()
				click_toggled = true
			elif video_pressed and dragged and _is_flat():
				Settings.commit_photo_pan()
			video_pressed = false
			skip_release = false
		MOUSE_BUTTON_RIGHT:
			if button.pressed:
				press_position = button.position
				dragged = false
				menu_click_pressed = true
				return
			if menu_click_pressed and not dragged:
				main.toggle_menu()
			menu_click_pressed = false
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not button.pressed:
				return
			var direction := 1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			if button.ctrl_pressed:
				if main._resonance_field != null and main._resonance_field.active and not player.is_visualizer_overlay_active():
					main.adjust_visualizer_zoom(direction * 0.08)
				elif _is_flat():
					var old_zoom := Settings.picture_zoom
					var next_zoom := clampf(old_zoom * exp(direction * 0.08), Settings.ZOOM_MIN, Settings.ZOOM_MAX)
					if absf(next_zoom - 1.0) < 0.03 and ((direction < 0 and old_zoom > 1.0) or (direction > 0 and old_zoom < 1.0)):
						next_zoom = 1.0
					var delta_pan := Vector2.ZERO
					if next_zoom > 1.0:
						var rect := _flat_video_rect(get_viewport().get_visible_rect().size)
						var cursor_uv := ((button.position - rect.position) / Vector2(maxf(rect.size.x, 1.0), maxf(rect.size.y, 1.0))) - Vector2(0.5, 0.5)
						cursor_uv = cursor_uv.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
						delta_pan = cursor_uv * (1.0 / maxf(old_zoom, 0.01) - 1.0 / next_zoom)
					Settings.apply("picture_zoom", next_zoom)
					if delta_pan != Vector2.ZERO:
						Settings.pan_photo(delta_pan)
						Settings.commit_photo_pan()
					main._show_status("Zoom %d%%" % roundi(Settings.picture_zoom * 100.0))
				else:
					Settings.apply("picture_zoom", Settings.picture_zoom * exp(direction * 0.08))
			else:
				main.step_volume(direction)


func _reveal_osd() -> void:
	if osd_cooldown > 0.0 or player.current_path.is_empty() or panel.visible or player.is_music_mode() or osd.loading_active:
		return
	osd_cooldown = OSD_REFRESH_SECONDS
	if osd.visible and osd.target_opacity > 0.0:
		osd.show_status(osd.title_label.text, camera)
	else:
		main._show_status(player.current_path.get_file())


func _over_osd(position: Vector2) -> bool:
	return osd_rect.visible and osd.opacity >= 0.5 and osd_rect.get_rect().has_point(position)


func _osd_local(position: Vector2) -> Vector2:
	var rect := osd_rect.get_rect()
	return (position - rect.position) / Vector2(maxf(rect.size.x, 1.0), maxf(rect.size.y, 1.0)) * Vector2(osd.viewport.size_2d_override)


func _near_seek_bar(position: Vector2) -> bool:
	return player.playback != null and osd.is_timeline_visible() and _osd_local(position).y >= osd.progress.get_global_rect().position.y - SEEK_BAR_REACH


func _seek_at(position: Vector2, force := false) -> void:
	var bar: Rect2 = osd.progress.get_global_rect()
	if bar.size.x <= 0.0:
		return
	var length := player.get_stream_length()
	var local_x := _osd_local(position).x - bar.position.x
	var target := clampf(local_x / bar.size.x, 0.0, 1.0) * length
	if length > 0.0:
		preview_snapped = PerfHelpers.snap_seek_mark(player.bookmarks(), player.chapters, local_x, bar.size.x, length, preview_snapped)
		if preview_snapped >= 0.0:
			target = preview_snapped
	var now := Time.get_ticks_msec() / 1000.0
	if (force or now - last_seek >= SEEK_INTERVAL_SECONDS) and not is_equal_approx(target, last_seek_target):
		last_seek = now
		last_seek_target = target
		player.seek_to(target)
	osd.show_status(osd.title_label.text, camera)
	_update_seek_preview(position)


func _update_seek_preview(position: Vector2) -> void:
	var has_marks := not player.bookmarks().is_empty() or not player.chapters.is_empty()
	if (not Settings.seek_previews and not has_marks) or panel.visible or not _over_osd(position) or not _near_seek_bar(position):
		_hide_seek_preview()
		return
	var length := player.get_stream_length()
	if length <= 0.0:
		_hide_seek_preview()
		return
	if Settings.seek_previews:
		previews.prepare(player)
	var bar: Rect2 = osd.progress.get_global_rect()
	var local_x := _osd_local(position).x - bar.position.x
	var fraction := clampf(local_x / maxf(bar.size.x, 1.0), 0.0, 1.0)
	preview_time = fraction * length
	preview_snapped = PerfHelpers.snap_seek_mark(player.bookmarks(), player.chapters, local_x, bar.size.x, length, preview_snapped)
	if preview_snapped >= 0.0:
		preview_time = preview_snapped
	var total := int(preview_time)
	var time_text := "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
	var mark_name := player.active_mark_name(preview_time)
	preview_label.text = "%s  ·  %s" % [time_text, mark_name.left(28)] if not mark_name.is_empty() else time_text
	if Settings.seek_previews and previews.path == player.current_path and not previews.path.is_empty():
		_show_preview_frame()
	else:
		preview_image.visible = false
	preview_panel.visible = true
	preview_panel.reset_size()
	_position_seek_preview()


func _show_preview_frame() -> void:
	if preview_generation != previews.generation:
		preview_generation = previews.generation
		preview_image.texture = null
	var frame: Texture2D = previews.frame(preview_time, self) if previews.path == player.current_path and not previews.path.is_empty() else null
	if frame != null:
		preview_image.texture = frame
	preview_image.visible = Settings.seek_previews and preview_image.texture != null and previews.path == player.current_path


func _position_seek_preview() -> void:
	var bar: Rect2 = osd.progress.get_global_rect()
	var canvas := Vector2(osd.viewport.size_2d_override)
	var x := osd_rect.position.x + (bar.position.x + bar.size.x * preview_time / maxf(player.get_stream_length(), 0.001)) / canvas.x * osd_rect.size.x
	var window_size := get_viewport().get_visible_rect().size
	preview_panel.position = Vector2(clampf(x - preview_panel.size.x * 0.5, 0.0, maxf(window_size.x - preview_panel.size.x, 0.0)), maxf(osd_rect.position.y - preview_panel.size.y - 8.0, 0.0))


func _hide_seek_preview() -> void:
	if preview_panel.visible:
		preview_panel.visible = false
		preview_image.texture = null
		if _previews != null:
			_previews.stop(self)
	preview_time = -1.0
	preview_snapped = -1.0
