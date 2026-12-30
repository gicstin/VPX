extends HBoxContainer

const VIEW_KEYS := ["library_source", "library_view", "library_sort", "library_filter", "library_query", "library_flat_view", "library_favorites_only", "library_unplayed_only", "library_min_rating"]

var ui
var views: Array[Dictionary] = []
var active := 0
var bar: TabBar
var list_button: Button
var add_button: Button
var tabs_popup: PopupPanel
var tabs_heading: Label
var tabs_filter: LineEdit
var tabs_scroll: ScrollContainer
var tabs_list: VBoxContainer
var tabs_query := ""
var restore_serial := 0
var pending_scroll := -1
var _scroll_save_pending := false
var _scroll_save_timer := 0.0


func setup(owner_ui) -> void:
	ui = owner_ui
	name = "LibraryTabs"
	add_theme_constant_override("separation", VpxTheme.gap_tight())
	bar = TabBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = VpxTheme.min_hit()
	bar.max_tab_width = 300
	bar.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ALWAYS
	bar.tab_changed.connect(select)
	bar.tab_close_pressed.connect(close)
	bar.tab_clicked.connect(func(_index: int) -> void: ui.fling = 0.0)
	bar.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
			var index := bar.get_tab_idx_at_point(event.position)
			if index >= 0:
				close(index)
				bar.accept_event())
	add_child(bar)
	list_button = Button.new()
	list_button.icon = VpxTheme.icon("chevron_down", 20 if VpxTheme.is_vr() else 16)
	list_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list_button.theme_type_variation = &"IconButton"
	list_button.focus_mode = Control.FOCUS_NONE
	list_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list_button.custom_minimum_size = Vector2(VpxTheme.min_hit(), VpxTheme.min_hit())
	Tooltips.set_text(list_button, "List all open tabs (Ctrl+Shift+A)")
	list_button.pressed.connect(toggle_list_popup)
	add_child(list_button)
	add_button = Button.new()
	add_button.icon = VpxTheme.icon("plus", 22)
	add_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_button.theme_type_variation = &"IconButton"
	add_button.focus_mode = Control.FOCUS_NONE
	add_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_button.custom_minimum_size = Vector2(VpxTheme.min_hit(), VpxTheme.min_hit())
	Tooltips.set_text(add_button, "New Library tab (Ctrl+T)")
	add_button.pressed.connect(new_tab)
	add_child(add_button)
	_build_list_popup()
	views.append(_snapshot())
	_rebuild()
	set_process(false)
	ui.file_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void:
		if pending_scroll < 0:
			views[active]["scroll"] = ui.file_scroll.scroll_vertical
			_scroll_save_pending = true
			_scroll_save_timer = 0.25
			set_process(true))


func _process(delta: float) -> void:
	if not _scroll_save_pending:
		set_process(false)
		return
	_scroll_save_timer -= delta
	if _scroll_save_timer <= 0.0:
		_scroll_save_pending = false
		set_process(false)
		_save()


func _exit_tree() -> void:
	if _scroll_save_pending:
		_scroll_save_pending = false
		_save()


func refresh_profile() -> void:
	add_theme_constant_override("separation", VpxTheme.gap_tight())
	var hit := VpxTheme.min_hit()
	if bar != null:
		bar.custom_minimum_size.y = hit
	if list_button != null:
		list_button.icon = VpxTheme.icon("chevron_down", 20 if VpxTheme.is_vr() else 16)
		_sync_list_button()
	if add_button != null:
		add_button.custom_minimum_size = Vector2(hit, hit)
	if tabs_popup != null and tabs_popup.visible:
		_populate_list_popup()


func close_popup() -> void:
	if tabs_popup != null and tabs_popup.visible:
		tabs_popup.hide()


func _build_list_popup() -> void:
	tabs_popup = PopupPanel.new()
	tabs_popup.name = "TabsListPopup"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	tabs_popup.add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	tabs_heading = Label.new()
	tabs_heading.theme_type_variation = &"Caption"
	tabs_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(tabs_heading)
	var new_btn := Button.new()
	new_btn.text = "New tab"
	new_btn.icon = VpxTheme.icon("plus", 16)
	new_btn.focus_mode = Control.FOCUS_NONE
	new_btn.theme_type_variation = &"QuietButton"
	new_btn.pressed.connect(func() -> void:
		tabs_popup.hide()
		new_tab())
	header.add_child(new_btn)
	tabs_filter = LineEdit.new()
	tabs_filter.placeholder_text = "Filter open tabs…"
	tabs_filter.clear_button_enabled = true
	tabs_filter.visible = false
	tabs_filter.text_changed.connect(func(text: String) -> void:
		tabs_query = text
		_populate_list_popup())
	root.add_child(tabs_filter)
	tabs_scroll = ScrollContainer.new()
	tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(tabs_scroll)
	tabs_list = VBoxContainer.new()
	tabs_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_list.add_theme_constant_override("separation", 4)
	tabs_scroll.add_child(tabs_list)
	add_child(tabs_popup)


func _tab_title(state: Dictionary) -> String:
	var source: int = state["library_source"]
	var path: String = state["directory"]
	var title: String = path.get_file() if source == Settings.LibrarySource.FOLDER else ui.SOURCE_TITLES[source]
	if title.is_empty():
		title = path
	return title


func _tab_subtitle(state: Dictionary) -> String:
	var source: int = state["library_source"]
	var parts := PackedStringArray()
	if source == Settings.LibrarySource.FOLDER:
		var path: String = str(state["directory"])
		var parent_dir := path.get_base_dir()
		if not parent_dir.is_empty():
			parts.append(parent_dir)
	var q: String = str(state.get("library_query", "")).strip_edges()
	if not q.is_empty():
		parts.append('"%s"' % q)
	if bool(state.get("library_favorites_only", false)):
		parts.append("Favourites")
	if bool(state.get("library_unplayed_only", false)):
		parts.append("Unplayed")
	var min_rating := int(state.get("library_min_rating", 0))
	if min_rating > 0:
		parts.append("%d★+" % min_rating)
	return " · ".join(parts)


func _sync_list_button() -> void:
	if list_button == null:
		return
	var hit := VpxTheme.min_hit()
	var show_count := views.size() >= 4
	list_button.text = str(views.size()) if show_count else ""
	list_button.add_theme_constant_override("h_separation", 4 if show_count else 0)
	list_button.custom_minimum_size = Vector2(hit + (22 if show_count else 0), hit)
	Tooltips.set_text(list_button, "All open tabs (%d) · Ctrl+Shift+A" % views.size())


func toggle_list_popup() -> void:
	if tabs_popup == null or views.size() <= 1:
		return
	if tabs_popup.visible:
		tabs_popup.hide()
		return
	capture()
	tabs_query = ""
	if tabs_filter != null:
		tabs_filter.text = ""
	_populate_list_popup()
	var vr := VpxTheme.is_vr()
	var vp: Vector2 = ui.get_viewport_rect().size
	var width := minf(480.0 if vr else 400.0, vp.x - 24.0)
	var row_h := float(VpxTheme.min_hit() + 10)
	var list_h := minf(float(maxi(views.size(), 1)) * row_h + 8.0, 440.0 if vr else 360.0)
	var extra_h := 112.0 if tabs_filter.visible else 64.0
	var height := minf(list_h + extra_h, vp.y - 24.0)
	tabs_scroll.custom_minimum_size = Vector2(width - 28.0, maxf(height - extra_h, row_h))
	var anchor := list_button.get_global_rect()
	var x := clampf(anchor.end.x - width, 12.0, maxf(vp.x - width - 12.0, 12.0))
	var y := anchor.end.y + 6.0
	if y + height > vp.y - 12.0:
		y = maxf(anchor.position.y - height - 6.0, 12.0)
	tabs_popup.popup(Rect2i(Vector2i(roundi(x), roundi(y)), Vector2i(roundi(width), roundi(height))))


func _populate_list_popup() -> void:
	if tabs_list == null:
		return
	for child in tabs_list.get_children():
		tabs_list.remove_child(child)
		child.queue_free()
	tabs_heading.text = "OPEN TABS (%d)" % views.size()
	if tabs_filter != null:
		tabs_filter.visible = views.size() >= 6
	var hit := VpxTheme.min_hit()
	var icon_sz := 20 if VpxTheme.is_vr() else 16
	var query := tabs_query.strip_edges().to_lower()
	var shown := 0
	for index in views.size():
		var state := views[index]
		var title := _tab_title(state)
		var subtitle := _tab_subtitle(state)
		if not query.is_empty() and not title.to_lower().contains(query) and not subtitle.to_lower().contains(query) and not str(state.get("directory", "")).to_lower().contains(query):
			continue
		shown += 1
		var is_active := index == active
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		var pick := Button.new()
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y = hit
		pick.focus_mode = Control.FOCUS_NONE
		pick.toggle_mode = true
		pick.set_pressed_no_signal(is_active)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.clip_text = true
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var source_idx := clampi(int(state["library_source"]), 0, ui.SOURCES.size() - 1)
		pick.icon = VpxTheme.icon(str(ui.SOURCES[source_idx][1]), icon_sz)
		pick.add_theme_constant_override("icon_max_width", icon_sz)
		pick.add_theme_constant_override("h_separation", 8)
		pick.text = title if subtitle.is_empty() else "%s   —   %s" % [title, subtitle]
		Tooltips.set_text(pick, str(state["directory"]) if int(state["library_source"]) == Settings.LibrarySource.FOLDER else title)
		if is_active:
			var active_box := VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.16), Color(VpxTheme.ACCENT, 0.42), 1, VpxTheme.radius_sm(), 12, 6)
			pick.add_theme_stylebox_override("normal", active_box)
			pick.add_theme_stylebox_override("pressed", active_box)
			pick.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER)
			pick.add_theme_color_override("font_pressed_color", VpxTheme.ACCENT_HOVER)
			pick.add_theme_color_override("icon_normal_color", VpxTheme.ACCENT_HOVER)
			pick.add_theme_color_override("icon_pressed_color", VpxTheme.ACCENT_HOVER)
		else:
			pick.theme_type_variation = &"QuietButton"
		var target_index := index
		pick.pressed.connect(func() -> void:
			tabs_popup.hide()
			select(target_index))
		row.add_child(pick)
		if views.size() > 1:
			var close_btn := Button.new()
			close_btn.icon = VpxTheme.icon("close", 16 if VpxTheme.is_vr() else 14)
			close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			close_btn.theme_type_variation = &"FlatIcon"
			close_btn.focus_mode = Control.FOCUS_NONE
			close_btn.custom_minimum_size = Vector2(hit, hit)
			Tooltips.set_text(close_btn, "Close tab")
			close_btn.pressed.connect(func() -> void:
				close(target_index)
				if views.size() <= 1:
					tabs_popup.hide()
				elif tabs_popup.visible:
					_populate_list_popup())
			row.add_child(close_btn)
		tabs_list.add_child(row)
	if shown == 0:
		var empty := Label.new()
		empty.text = "No matching tabs"
		empty.theme_type_variation = &"Caption"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = hit
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tabs_list.add_child(empty)


func restore() -> void:
	var session: Dictionary = Settings.library_tab_session
	var saved: Variant = session.get("views", [])
	var restored: Array[Dictionary] = []
	if saved is Array:
		for entry in saved:
			if not entry is Dictionary:
				continue
			var state := _snapshot()
			var valid := true
			for key in state:
				if key == "library_unplayed_only" and not entry.has(key):
					state[key] = false
					continue
				if key == "library_min_rating" and not entry.has(key):
					state[key] = 0
					continue
				if not entry.has(key) or typeof(entry[key]) != typeof(state[key]):
					valid = false
					break
				state[key] = entry[key]
			for key in ["library_source", "library_view", "library_sort", "library_filter", "library_min_rating"]:
				var limits := {"library_source": ui.SOURCES.size(), "library_view": Settings.LibraryView.size(), "library_sort": ui.SORTS.size(), "library_filter": ui.FILTERS.size(), "library_min_rating": Library.MAX_RATING + 1}
				valid = valid and int(state[key]) >= 0 and int(state[key]) < int(limits[key])
			if valid and state["dlna"] is Array:
				for item in state["dlna"]:
					if not item is Dictionary:
						valid = false
						break
			if valid:
				state["scroll"] = maxi(state["scroll"], 0)
				restored.append(state)
	if restored.is_empty():
		ui.refresh_directory()
		return
	views = restored
	var selected: Variant = session.get("active", 0)
	active = clampi(selected if selected is int else 0, 0, views.size() - 1)
	_activate(false)


func _save() -> void:
	Settings.library_tab_session = {"views": views.duplicate(true), "active": active}
	Settings.save_config()


func _snapshot() -> Dictionary:
	var state := {"directory": ui.directory, "fallbacks": ui.directory_fallbacks, "scroll": pending_scroll if pending_scroll >= 0 else ui.file_scroll.scroll_vertical, "dlna": ui.dlna_stack.duplicate(true)}
	for key in VIEW_KEYS:
		state[key] = Settings.get(key)
	return state


func capture() -> void:
	_scroll_save_pending = false
	set_process(false)
	views[active] = _snapshot()
	_rebuild()
	_save()


func _rebuild() -> void:
	bar.set_block_signals(true)
	while bar.tab_count > views.size():
		bar.remove_tab(bar.tab_count - 1)
	while bar.tab_count < views.size():
		bar.add_tab("")
	for index in views.size():
		var state := views[index]
		var source: int = state["library_source"]
		var path: String = state["directory"]
		var title := _tab_title(state)
		bar.set_tab_title(index, title)
		bar.set_tab_tooltip(index, (path if source == Settings.LibrarySource.FOLDER else title) + "\nClose tab: Ctrl+W or middle click")
	if views.size() <= 1:
		bar.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_NEVER
	elif views.size() >= 7:
		bar.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY
	else:
		bar.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ALWAYS
	visible = views.size() > 1
	_sync_list_button()
	bar.current_tab = active
	bar.set_block_signals(false)
	if tabs_popup != null and tabs_popup.visible:
		if views.size() <= 1:
			tabs_popup.hide()
		else:
			_populate_list_popup()


func new_tab() -> void:
	capture()
	views.append(views[active].duplicate(true))
	select(views.size() - 1)


func select(index: int) -> void:
	if index < 0 or index >= views.size() or index == active:
		return
	capture()
	active = index
	_activate()


func close(index: int) -> void:
	if views.size() <= 1 or index < 0 or index >= views.size():
		return
	capture()
	var was_active := index == active
	views.remove_at(index)
	if index < active:
		active -= 1
	elif active >= views.size():
		active = views.size() - 1
	if was_active:
		_activate()
	else:
		_rebuild()
		_save()


func _activate(persist := true) -> void:
	var state := views[active].duplicate(true)
	pending_scroll = int(state["scroll"])
	ui.search_timer = -1.0
	ui.drag_armed = false
	ui.drag_active = false
	ui.directory = state["directory"]
	ui.directory_fallbacks = state["fallbacks"]
	ui.pending_folder_scroll = -1
	ui.dlna_stack.assign(state["dlna"])
	for key in VIEW_KEYS:
		Settings.set(key, state[key])
	Settings.last_directory = ui.directory
	if persist:
		Settings.save_config()
	Settings.changed.emit()
	if Settings.library_source != Settings.LibrarySource.DISCOVER and ui._discovery != null and ui._discovery.directory.busy:
		ui._discovery.directory.cancel()
		ui._discovery.directory.started = false
	ui.refresh_directory()
	_restore_scroll(int(state["scroll"]), ui.paths_serial, persist)


func _restore_scroll(value: int, paths_serial: int, persist := true) -> void:
	restore_serial += 1
	var serial := restore_serial
	while ui.scan_started_msec >= 0 or is_instance_valid(ui.paths_job):
		await get_tree().process_frame
		if serial != restore_serial:
			return
		if paths_serial != ui.paths_serial:
			pending_scroll = -1
			capture()
			return
	for frame in 2:
		await get_tree().process_frame
		if serial != restore_serial:
			return
		if paths_serial != ui.paths_serial:
			pending_scroll = -1
			capture()
			return
	ui.file_scroll.scroll_vertical = value
	pending_scroll = -1
	if persist:
		capture()
	else:
		_scroll_save_pending = false
		set_process(false)
		views[active] = _snapshot()
		_rebuild()


func handle_key(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	match event.keycode:
		KEY_T:
			new_tab()
		KEY_W:
			close(active)
		KEY_TAB:
			if views.size() > 1:
				select(posmod(active + (-1 if event.shift_pressed else 1), views.size()))
			else:
				return false
		KEY_A:
			if event.shift_pressed and views.size() > 1:
				toggle_list_popup()
			else:
				return false
		_:
			return false
	return true
