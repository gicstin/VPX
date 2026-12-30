extends Control

const REVEAL_DELAY := 0.40
const LONG_WAIT_SECONDS := 10.0
const NOTICE_DURATION := 8.0
const FADE_RATE := 18.0
const SLIDE_OFFSET := 10.0
const TOAST_WIDTH_DESKTOP := 620.0
const TOAST_WIDTH_VR := 760.0
const BOTTOM_GAP := 18.0
const EDGE_MARGIN := 24.0
const Network := preload("res://scripts/network.gd")
const WebVideo := preload("res://scripts/web_video.gd")
const SubtitleFilePickerPath := "res://scripts/quick_panel.gd"
const PanoramaFiles := preload("res://scripts/panorama_files.gd")

var ui: Control
var player: VPXPlayer
var source := ""
var options := {}
var status := ""
var kind := ""
var elapsed := 0.0
var generation := 0
var frame: PanelContainer
var icon_rect: TextureRect
var title: Label
var filename: Label
var message: Label
var progress: ProgressBar
var actions: HFlowContainer
var retry_button: Button
var fix_button: Button
var cancel_button: Button
var details_button: Button
var details: Label
var details_scroll: ScrollContainer
var picker: Control
var request_mode := "media"
var quiet := false
var mount_source := ""
var previous_focus: WeakRef
var _stage_text := ""
var _long_wait_shown := false
var _reveal := 0.0
var _notice_remaining := 0.0
var _hovered := false
var _opened_menu := false
var _last_vp_size := Vector2.ZERO
var _last_bar_h := -1.0
var _last_frame_h := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 100
	hide()
	frame = PanelContainer.new()
	frame.mouse_filter = MOUSE_FILTER_STOP
	frame.mouse_entered.connect(func() -> void: _hovered = true)
	frame.mouse_exited.connect(func() -> void: _hovered = false)
	frame.add_theme_stylebox_override("panel", _panel_style("loading"))
	add_child(frame)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	frame.add_child(rows)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(header)
	icon_rect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(22, 22)
	icon_rect.pivot_offset = Vector2(11, 11)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(icon_rect)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	header.add_child(text_col)
	title = _label(text_col, &"")
	title.max_lines_visible = 1
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	message = _label(text_col, &"Caption")
	filename = _label(text_col, &"Hint")
	filename.max_lines_visible = 1
	filename.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.custom_minimum_size.y = VpxTheme.min_hit()
	cancel_button.size_flags_vertical = SIZE_SHRINK_CENTER
	cancel_button.focus_mode = FOCUS_ALL
	cancel_button.pressed.connect(dismiss_or_cancel)
	header.add_child(cancel_button)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.indeterminate = true
	progress.custom_minimum_size.y = 4
	rows.add_child(progress)
	actions = HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 10)
	actions.add_theme_constant_override("v_separation", 8)
	actions.visible = false
	rows.add_child(actions)
	retry_button = _action_button("Retry", retry)
	retry_button.theme_type_variation = &"PrimaryButton"
	fix_button = _action_button("", _fix)
	details_button = _action_button("Show details", func() -> void:
		details.visible = not details.visible
		details_button.text = "Hide details" if details.visible else "Show details"
		_last_frame_h = -1.0
		_layout_toast.call_deferred())
	details_scroll = ScrollContainer.new()
	details_scroll.custom_minimum_size.y = 96
	details_scroll.size_flags_vertical = SIZE_SHRINK_BEGIN
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.visible = false
	rows.add_child(details_scroll)
	details = _label(details_scroll, &"Hint")
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.visibility_changed.connect(func() -> void: details_scroll.visible = details.visible)
	details.hide()
	set_process(false)
	player.load_changed.connect(_on_load_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		_last_vp_size = Vector2.ZERO
		_layout_toast()


func refresh_profile() -> void:
	if frame == null:
		return
	var hit := VpxTheme.min_hit()
	for btn: Button in [retry_button, fix_button, details_button, cancel_button]:
		if btn != null:
			btn.custom_minimum_size.y = hit
	var style_mode := "failed" if status == "failed" else ("notice" if status == "notice" else "loading")
	frame.add_theme_stylebox_override("panel", _panel_style(style_mode))
	_last_vp_size = Vector2.ZERO
	if visible:
		_layout_toast()


func _panel_style(mode: String) -> StyleBoxFlat:
	var r := VpxTheme.radius_lg()
	var box: StyleBoxFlat
	match mode:
		"failed":
			box = VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.97), Color(VpxTheme.DANGER, 0.58), 1, r, 18, 14)
		"notice":
			box = VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.97), Color(VpxTheme.WARNING, 0.48), 1, r, 18, 14)
		_:
			var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.28), 0.35)
			box = VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.97), border, 1, r, 18, 14)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.46)
	box.shadow_size = 18
	box.shadow_offset = Vector2(0.0, 6.0)
	return box


func _label(parent: Node, variation := &"") -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _action_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = VpxTheme.min_hit()
	button.pressed.connect(callback)
	actions.add_child(button)
	return button


func _set_icon(icon_name: String, tint: Color) -> void:
	if icon_rect == null:
		return
	var tex := VpxTheme.icon(icon_name, 22)
	icon_rect.texture = tex
	icon_rect.modulate = tint
	icon_rect.rotation = 0.0
	icon_rect.visible = tex != null


func begin(path: String, extra := {}, mode := "media") -> void:
	generation += 1
	source = path
	options = extra.duplicate(true)
	if WebVideo.needs_resolve(path):
		for key in ["stream", "audio", "headers"]:
			options.erase(key)
	request_mode = mode
	_end_quiet()
	status = "opening"
	kind = ""
	elapsed = 0.0
	_long_wait_shown = false
	_stage_text = "Opening media…"
	frame.add_theme_stylebox_override("panel", _panel_style("loading"))
	_set_icon("loading", VpxTheme.ACCENT_HOVER)
	title.text = _stage_text
	filename.text = safe_source(path)
	filename.visible = not filename.text.is_empty()
	message.theme_type_variation = &"Caption"
	message.text = _stage_text
	message.visible = false
	progress.show()
	actions.hide()
	retry_button.hide()
	fix_button.hide()
	details_button.hide()
	details_button.text = "Show details"
	details.hide()
	cancel_button.text = "Cancel"
	cancel_button.icon = null
	cancel_button.theme_type_variation = &"Button"
	cancel_button.size_flags_vertical = SIZE_SHRINK_CENTER
	icon_rect.size_flags_vertical = SIZE_SHRINK_CENTER
	Tooltips.set_text(cancel_button, "Cancel opening media")
	_focus_actions()
	if is_instance_valid(picker):
		picker.cancel()
	if visible:
		hide()
	set_process(true)


func stage(text: String) -> void:
	_stage_text = text
	var display := text + (" · taking longer than usual" if _long_wait_shown else "")
	if status in ["opening", "buffering"]:
		title.text = display
	message.text = display
	if quiet:
		ui.loading_changed.emit(true, _hud_text())


func show_notice(heading: String, text: String, duration := NOTICE_DURATION) -> void:
	if status in ["opening", "buffering", "failed"]:
		return
	status = "notice"
	kind = "notice"
	_notice_remaining = duration
	_hovered = false
	frame.add_theme_stylebox_override("panel", _panel_style("notice"))
	_set_icon("info", VpxTheme.WARNING)
	title.text = heading
	message.theme_type_variation = &"Caption"
	message.text = text
	message.visible = true
	filename.text = ""
	filename.visible = false
	progress.hide()
	actions.hide()
	retry_button.hide()
	fix_button.hide()
	details_button.hide()
	details.hide()
	cancel_button.text = ""
	cancel_button.icon = VpxTheme.icon("close", 18)
	cancel_button.theme_type_variation = &"FlatIcon"
	cancel_button.size_flags_vertical = SIZE_SHRINK_CENTER
	icon_rect.size_flags_vertical = SIZE_SHRINK_CENTER
	Tooltips.set_text(cancel_button, "Dismiss")
	_focus_actions()
	_show_toast(false)
	set_process(true)


func fail(text: String, technical := "", failure_kind := "decode") -> void:
	status = "failed"
	kind = failure_kind
	_long_wait_shown = false
	frame.add_theme_stylebox_override("panel", _panel_style("failed"))
	_set_icon("alert", VpxTheme.DANGER)
	title.text = "Could not open media"
	filename.text = safe_source(source)
	filename.visible = not filename.text.is_empty()
	message.theme_type_variation = &""
	message.text = text
	message.visible = true
	details.text = safe_text(technical)
	details.hide()
	details_button.text = "Show details"
	progress.hide()
	actions.show()
	retry_button.show()
	details_button.visible = not details.text.is_empty()
	fix_button.hide()
	cancel_button.text = ""
	cancel_button.icon = VpxTheme.icon("close", 18)
	cancel_button.theme_type_variation = &"FlatIcon"
	cancel_button.size_flags_vertical = SIZE_SHRINK_BEGIN
	icon_rect.size_flags_vertical = SIZE_SHRINK_BEGIN
	Tooltips.set_text(cancel_button, "Dismiss")
	match kind:
		"missing":
			fix_button.text = "Locate file"
			fix_button.show()
		"decode":
			var extension := safe_source(source).get_extension().to_lower()
			if extension in ui.VIDEO_EXTENSIONS and not bool(options.get("software", false)):
				fix_button.text = "Try software decoding"
				fix_button.show()
		"tools":
			fix_button.text = "Open Apps & web"
			fix_button.show()
		"connection":
			fix_button.text = "Edit link" if source.begins_with("http") else "Network sources"
			fix_button.show()
	_focus_actions()
	_end_quiet()
	var menu_closed := _loads_in_place()
	_show_toast(menu_closed)
	if menu_closed:
		retry_button.grab_focus()
	set_process(true)


func complete(playing := true) -> void:
	status = "ready"
	var was_quiet := quiet
	var opened_menu := _opened_menu
	_opened_menu = false
	_end_quiet()
	_restore_focus()
	hide()
	set_process(false)
	if playing and not was_quiet and opened_menu:
		ui.recovery_finished.emit()


func _on_load_changed(state: Dictionary) -> void:
	match state.get("status", ""):
		"opening":
			if source != state["path"] or status != "opening":
				begin(state["path"], state.get("options", {}))
			stage(state.get("stage", "Opening media…"))
		"buffering":
			if source != state["path"] or status not in ["opening", "buffering"]:
				begin(state["path"], state.get("options", {}))
			status = "buffering"
			elapsed = REVEAL_DELAY
			stage("Buffering stream…")
			set_process(true)
		"failed":
			if request_mode == "disc" and is_instance_valid(ui.disc_job):
				return
			if source != state["path"]:
				begin(state["path"], state.get("options", {}))
			fail(state["message"], state.get("details", ""), state.get("kind", "decode"))
		"ready":
			complete()
		"cancelled":
			if request_mode in ["disc", "share"] or str(state.get("path", "")) != source:
				return
			_finish_cancel()


func _process(delta: float) -> void:
	var active_load := status in ["opening", "buffering"]
	if active_load:
		elapsed += delta
		if elapsed >= LONG_WAIT_SECONDS and not _long_wait_shown:
			_long_wait_shown = true
			stage(_stage_text)
		if elapsed >= REVEAL_DELAY:
			if _loads_in_place():
				if visible:
					hide()
				if not quiet:
					quiet = true
					ui.loading_changed.emit(true, _hud_text())
			else:
				if quiet:
					_end_quiet()
				if not visible:
					_show_toast(false)
	if visible:
		if _reveal < 1.0:
			_reveal = lerpf(_reveal, 1.0, 1.0 - exp(-delta * FADE_RATE))
			if 1.0 - _reveal < 0.01:
				_reveal = 1.0
			frame.modulate.a = _reveal
			_last_frame_h = -1.0
		_layout_toast()
		if active_load and icon_rect != null and icon_rect.visible:
			icon_rect.rotation = fmod(icon_rect.rotation + delta * TAU * 1.1, TAU)
		if status == "notice" and not _hovered:
			_notice_remaining -= delta
			if _notice_remaining <= 0.0:
				dismiss()
				return
	if not active_load and status != "notice" and (not visible or _reveal >= 1.0):
		set_process(false)


func _loads_in_place() -> bool:
	return ui != null and ui.menu_open_check.is_valid() and not ui.menu_open_check.call()


func _hud_text() -> String:
	if status == "buffering":
		return "Buffering…" + (" (slow connection)" if _long_wait_shown else "")
	if request_mode == "media" and PanoramaFiles.is_image(source):
		return "Loading image…"
	if not _stage_text.is_empty():
		return _stage_text
	return "Opening media…"


func _end_quiet() -> void:
	if quiet:
		quiet = false
		ui.loading_changed.emit(false, "")


func _show_toast(open_menu: bool) -> void:
	if open_menu:
		_opened_menu = true
		var focus := get_viewport().gui_get_focus_owner()
		previous_focus = weakref(focus) if focus != null else null
		ui.close_pickers()
		ui.keyboard.close()
	if not visible:
		_reveal = 0.0
		frame.modulate.a = 0.0
		show()
	_last_vp_size = Vector2.ZERO
	_layout_toast()
	if open_menu:
		ui.recovery_requested.emit()


func _layout_toast() -> void:
	if frame == null or not visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var sub := vp as SubViewport
	var vp_size := Vector2(sub.size_2d_override) if sub != null and sub.size_2d_override != Vector2i.ZERO else Vector2(vp.get_visible_rect().size)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	var bar_h := 0.0
	if ui != null:
		var bar := ui.get_node_or_null("%PlayerBar") as Control
		if bar != null and bar.visible:
			bar_h = bar.size.y
	var target_w := minf(TOAST_WIDTH_VR if VpxTheme.is_vr() else TOAST_WIDTH_DESKTOP, maxf(vp_size.x - EDGE_MARGIN * 2.0, 320.0))
	if not is_equal_approx(frame.custom_minimum_size.x, target_w):
		frame.custom_minimum_size.x = target_w
		frame.reset_size()
	var frame_h := frame.get_combined_minimum_size().y
	if vp_size.is_equal_approx(_last_vp_size) and is_equal_approx(bar_h, _last_bar_h) and is_equal_approx(frame_h, _last_frame_h) and _reveal >= 1.0:
		return
	_last_vp_size = vp_size
	_last_bar_h = bar_h
	_last_frame_h = frame_h
	frame.size = Vector2(target_w, frame_h)
	var bottom_inset := (bar_h + BOTTOM_GAP + 8.0) if bar_h > 0.0 else EDGE_MARGIN
	var slide := SLIDE_OFFSET * (1.0 - _reveal)
	var x := roundf((vp_size.x - target_w) * 0.5)
	var y := roundf(maxf(EDGE_MARGIN, vp_size.y - bottom_inset - frame_h + slide))
	frame.position = Vector2(x, y)


func has_focus_inside() -> bool:
	if not visible:
		return false
	var focus := get_viewport().gui_get_focus_owner()
	return focus != null and is_ancestor_of(focus)


func _focus_actions() -> void:
	var buttons: Array[Control] = []
	for button: Control in [retry_button, fix_button, details_button, cancel_button]:
		if button != null and button.visible:
			buttons.append(button)
	for i in buttons.size():
		var button := buttons[i]
		var previous := button.get_path_to(buttons[wrapi(i - 1, 0, buttons.size())])
		var next := button.get_path_to(buttons[(i + 1) % buttons.size()])
		button.focus_previous = previous
		button.focus_next = next
		button.focus_neighbor_left = previous
		button.focus_neighbor_right = next
		button.focus_neighbor_top = previous
		button.focus_neighbor_bottom = next


func _restore_focus() -> void:
	if previous_focus == null:
		return
	var focus := previous_focus.get_ref() as Control
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()
	previous_focus = null


func dismiss_or_cancel() -> void:
	if status in ["opening", "buffering"]:
		cancel()
	else:
		dismiss()


func dismiss() -> void:
	var had_focus := has_focus_inside()
	status = ""
	_opened_menu = false
	_end_quiet()
	hide()
	set_process(false)
	if had_focus:
		_restore_focus()
	else:
		previous_focus = null


func cancel_disc() -> void:
	if request_mode == "disc" and status == "opening":
		_finish_cancel()


func _finish_cancel() -> void:
	status = "cancelled"
	_opened_menu = false
	_end_quiet()
	if is_instance_valid(picker):
		picker.cancel()
	var had_focus := has_focus_inside()
	hide()
	set_process(false)
	if had_focus:
		_restore_focus()
	else:
		previous_focus = null


func cancel() -> void:
	generation += 1
	ui.cancel_disc_open()
	mount_source = ""
	ui.resolving_path = ""
	if ui.get("_web") != null:
		ui._web.cancel()
	ui.network.cancel_mount()
	player.cancel_open()
	_finish_cancel()


func retry() -> void:
	if request_mode == "share":
		ui._connect_share(source)
	else:
		ui.open_media(source, options)


func _fix() -> void:
	match kind:
		"missing":
			_locate()
		"decode":
			options["software"] = true
			retry()
		"tools":
			dismiss()
			ui.show_page(ui.pages.get_node("System"))
			ui.settings_search.open(ui.pages)
			ui.settings_search.set_query("Apps & web")
		"connection":
			dismiss()
			if source.begins_with("http"):
				ui.keyboard_purpose = "link"
				ui.keyboard.open("Edit media link", source, "https://…")
			else:
				ui.show_library()
				ui._select_source(Settings.LibrarySource.NETWORK)


func _locate() -> void:
	if is_instance_valid(picker):
		return
	picker = load(SubtitleFilePickerPath).SubtitleFilePicker.new()
	var directory := source.get_base_dir()
	if directory.is_empty() or directory.contains("://"):
		directory = ui.directory
	picker.configure(directory, PackedStringArray(), "Locate media file", "Open file")
	picker.z_index = 105
	ui.add_child(picker)
	picker.file_selected.connect(func(path: String) -> void:
		var selected_picker := picker
		picker = null
		selected_picker.queue_free()
		var old_source := source
		if Library.entries.has(old_source) and not Library.entries.has(path):
			Library.rekey_paths({old_source: path})
		ui.open_directory(path.get_base_dir())
		ui.open_media(path, options))
	picker.canceled.connect(func() -> void:
		var old_picker := picker
		picker = null
		old_picker.queue_free()
		if visible and status == "failed":
			fix_button.grab_focus())


static func safe_source(path: String) -> String:
	if not path.contains("://"):
		return path
	return Network.strip_password(path).get_slice("?", 0).get_slice("#", 0)


static func safe_text(text: String) -> String:
	var pattern := RegEx.create_from_string("[A-Za-z][A-Za-z0-9+.-]*://[^\\s]+")
	var matches := pattern.search_all(text)
	for i in range(matches.size() - 1, -1, -1):
		var found := matches[i]
		text = text.substr(0, found.get_start()) + safe_source(found.get_string()) + text.substr(found.get_end())
	return text
