extends Control

signal file_selected(file_path: String)
signal canceled

const BackgroundTask := preload("res://scripts/background_task.gd")
const MediaTracks := preload("res://scripts/media_tracks.gd")
const PICKER_SIZE := Vector2(1040, 680)

var current_directory := ""
var filters := PackedStringArray()
var path_field: LineEdit
var filename_field: LineEdit
var filter_field: LineEdit
var file_list: ItemList
var folder_tree: Tree
var status_label: Label
var listed_folders := PackedStringArray()
var listed_files := PackedStringArray()
var pending_directory := ""
var pending_selection := ""
var focused_directory := ""
var scan_generation := 0
var scan_job: Node
var path_job: Node
var path_generation := 0
var checking_directory := false
var queued_accept := false
var folder_parent: TreeItem
var previous_focus: WeakRef
var drives: Array[Dictionary] = []
var folders: Array[Dictionary] = []
var save_mode := false
var overwrite_path := ""
var picker_title := "Add subtitle"
var accept_text := "Add subtitle"


func configure(initial_directory: String, file_filters: PackedStringArray, dialog_title := "Add subtitle", dialog_accept := "Add subtitle", saving := false) -> void:
	current_directory = initial_directory
	filters = file_filters
	picker_title = dialog_title
	accept_text = dialog_accept
	save_mode = saving
	theme = VpxTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	previous_focus = weakref(focus) if focus != null else null
	_register_drives()
	_build_picker()
	path_field.grab_focus.call_deferred()


func _build_picker() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = VpxTheme.MODAL_SCRIM
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			cancel())
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	var target := PICKER_SIZE
	var vp := get_viewport()
	if vp != null:
		var sub := vp as SubViewport
		var vp_size := Vector2(sub.size_2d_override) if sub != null and sub.size_2d_override != Vector2i.ZERO else Vector2(vp.get_visible_rect().size)
		if vp_size.x > 0.0 and vp_size.y > 0.0:
			target = Vector2(minf(target.x, maxf(vp_size.x - 40.0, 480.0)), minf(target.y, maxf(vp_size.y - 40.0, 360.0)))
	frame.custom_minimum_size = target
	frame.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SURFACE_1, VpxTheme.RIM_BORDER, 1, VpxTheme.concentric(VpxTheme.radius_sm(), 16), 0, 0))
	center.add_child(frame)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	frame.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	margin.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title_label := Label.new()
	title_label.text = picker_title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	var close := _button("Close", "close")
	close.pressed.connect(cancel)
	header.add_child(close)

	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	body.add_child(toolbar)
	var up := _button("Up", "up")
	up.custom_minimum_size.x = 110
	Tooltips.set_text(up, "Go to parent folder")
	up.pressed.connect(_go_parent)
	toolbar.add_child(up)
	path_field = LineEdit.new()
	path_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_field.placeholder_text = "Folder path"
	path_field.text_changed.connect(func(_text: String) -> void: _cancel_path())
	path_field.text_submitted.connect(_open_path)
	toolbar.add_child(path_field)
	var go := _button("Go", "chevron_right")
	Tooltips.set_text(go, "Open the folder path to the left")
	go.custom_minimum_size.x = 76
	go.pressed.connect(func() -> void: _open_path(path_field.text))
	toolbar.add_child(go)
	filter_field = LineEdit.new()
	filter_field.placeholder_text = "Search"
	filter_field.custom_minimum_size.y = 54
	filter_field.text_changed.connect(func(text: String) -> void:
		_fill_file_list(text))
	body.add_child(filter_field)

	var content := HSplitContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.split_offset = 260
	body.add_child(content)
	folder_tree = Tree.new()
	folder_tree.custom_minimum_size.x = 240
	folder_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	folder_tree.hide_root = true
	folder_tree.item_selected.connect(_on_folder_selected)
	content.add_child(folder_tree)
	file_list = ItemList.new()
	file_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	file_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	file_list.allow_reselect = true
	file_list.item_selected.connect(_on_file_selected)
	file_list.item_activated.connect(_on_file_activated)
	content.add_child(file_list)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	body.add_child(footer)
	filename_field = LineEdit.new()
	filename_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filename_field.placeholder_text = "Selected file"
	filename_field.text_changed.connect(func(_text: String) -> void:
		overwrite_path = ""
		if not checking_directory:
			_cancel_path())
	filename_field.text_submitted.connect(func(_text: String) -> void: _accept_selection())
	footer.add_child(filename_field)
	status_label = Label.new()
	status_label.theme_type_variation = &"Hint"
	status_label.custom_minimum_size.x = 180
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(status_label)
	var add_button := _button(accept_text, "check")
	add_button.theme_type_variation = &"PrimaryButton"
	add_button.custom_minimum_size.x = 150
	add_button.pressed.connect(_accept_selection)
	footer.add_child(add_button)
	_refresh()


func _button(label: String, icon: String) -> Button:
	var button := Button.new()
	button.text = label
	button.icon = VpxTheme.icon(icon, 26)
	button.theme_type_variation = &"Button"
	button.custom_minimum_size.y = 54
	return button


func _register_drives() -> void:
	for i in DirAccess.get_drive_count():
		var drive := DirAccess.get_drive_name(i)
		drives.append({"name": drive, "path": drive})


func _refresh() -> void:
	overwrite_path = ""
	_cancel_path()
	var absolute := _absolute_path(current_directory)
	current_directory = absolute.trim_suffix("/") if absolute != "/" and not absolute.ends_with(":/") else absolute
	path_field.text = current_directory
	filter_field.text = ""
	status_label.text = "Loading…"
	listed_folders.clear()
	listed_files.clear()
	file_list.clear()
	folder_tree.clear()
	var root := folder_tree.create_item()
	var place := folder_tree.create_item(root)
	place.set_text(0, "Places")
	place.set_selectable(0, false)
	for drive in drives:
		var item := folder_tree.create_item(place)
		item.set_text(0, str(drive["name"]))
		item.set_metadata(0, drive["path"])
	var home := PlatformPaths.home()
	if not home.is_empty():
		var item := folder_tree.create_item(place)
		item.set_text(0, "Home")
		item.set_metadata(0, home)
	focused_directory = current_directory
	_build_folder_tree(current_directory)
	pending_directory = current_directory
	pending_selection = ""
	_scan_directory(current_directory)


func _build_folder_tree(start_path: String) -> void:
	folders.clear()
	var components := start_path.split("/", false)
	var root_path := "//" if start_path.begins_with("//") else "/" if start_path.begins_with("/") else ""
	folder_parent = folder_tree.get_root().get_child(0)
	for component in components:
		root_path = root_path.path_join(component) if not root_path.is_empty() else component
		if root_path.ends_with(":"):
			root_path += "/"
		var item := folder_tree.create_item(folder_parent)
		item.set_text(0, component)
		item.set_metadata(0, root_path)
		folders.append({"path": root_path, "item": item})
		folder_parent = item
		if root_path == start_path:
			item.select(0)


func _scan_directory(scan_path: String) -> void:
	scan_generation += 1
	if is_instance_valid(scan_job):
		scan_job.cancel()
	var generation := scan_generation
	scan_job = BackgroundTask.start(_scan_worker.bind(scan_path, filters))
	scan_job.completed.connect(func(result: Dictionary) -> void:
		if generation != scan_generation or not is_inside_tree() or not visible:
			return
		scan_job = null
		_apply_scan(result))


static func _scan_worker(token: RefCounted, scan_path: String, file_filters: PackedStringArray) -> Dictionary:
	var folders_found := PackedStringArray()
	var files_found := PackedStringArray()
	if token.is_cancelled():
		return {"ok": false}
	var directory := DirAccess.open(scan_path)
	if directory == null or directory.list_dir_begin() != OK:
		return {"ok": false, "error": "Folder unavailable"}
	var entry := directory.get_next()
	while not entry.is_empty() and not token.is_cancelled():
		if not entry.begins_with("."):
			if directory.current_is_dir():
				folders_found.append(entry)
			elif _matches_filters(entry, file_filters):
				files_found.append(entry)
		entry = directory.get_next()
	directory.list_dir_end()
	folders_found.sort()
	files_found.sort()
	return {"ok": true, "folders": folders_found, "files": files_found}


static func _matches_filters(file_name: String, file_filters: PackedStringArray) -> bool:
	if file_filters.is_empty():
		return true
	var extension := file_name.get_extension().to_lower()
	for filter in file_filters:
		var pattern := filter.get_slice(";", 0).strip_edges()
		for wildcard in pattern.split(","):
			var wanted := wildcard.strip_edges().trim_prefix("*.").to_lower()
			if extension == wanted:
				return true
	return false


func _apply_scan(result: Dictionary) -> void:
	if not result.get("ok", false):
		status_label.text = result.get("error", "Could not read folder")
		return
	listed_folders = result["folders"]
	listed_files = result["files"]
	for child_name in listed_folders:
		var child := folder_tree.create_item(folder_parent)
		child.set_text(0, child_name)
		child.set_metadata(0, current_directory.path_join(child_name))
	_fill_file_list(filter_field.text)
	if not pending_selection.is_empty():
		for i in file_list.item_count:
			if file_list.get_item_text(i) == pending_selection.get_file():
				file_list.select(i)
				filename_field.text = pending_selection.get_file()
				break
	pending_selection = ""


func _fill_file_list(query: String) -> void:
	file_list.clear()
	var needle := query.strip_edges().to_lower()
	var folders_shown := 0
	var files_shown := 0
	for folder in listed_folders:
		if not needle.is_empty() and not needle in folder.to_lower():
			continue
		var index := file_list.add_item(folder, VpxTheme.icon("folder", 30))
		file_list.set_item_metadata(index, "dir")
		folders_shown += 1
	for file_name in listed_files:
		if not needle.is_empty() and not needle in file_name.to_lower():
			continue
		var file_icon := "subtitles" if file_name.get_extension().to_lower() in MediaTracks.SUBTITLE_EXTENSIONS else "folder"
		var index := file_list.add_item(file_name, VpxTheme.icon(file_icon, 30))
		file_list.set_item_metadata(index, "file")
		files_shown += 1
	if status_label != null:
		status_label.text = "%d folders · %d files" % [folders_shown, files_shown]


func _on_folder_selected() -> void:
	var item := folder_tree.get_selected()
	if item == null:
		return
	var selected_path := str(item.get_metadata(0))
	if selected_path.is_empty() or selected_path == focused_directory:
		return
	current_directory = selected_path
	_refresh()


func _on_file_selected(index: int) -> void:
	overwrite_path = ""
	_cancel_path()
	if file_list.get_item_metadata(index) == "dir":
		return
	filename_field.text = file_list.get_item_text(index)


func _on_file_activated(index: int) -> void:
	if index < 0 or index >= file_list.item_count:
		return
	if file_list.get_item_metadata(index) == "dir":
		current_directory = current_directory.path_join(file_list.get_item_text(index))
		_refresh()
	else:
		_accept_selection()


func cancel() -> void:
	_close()
	canceled.emit()


func _go_parent() -> void:
	var parent_path := current_directory.get_base_dir()
	if parent_path.is_empty() or parent_path == current_directory:
		return
	current_directory = parent_path
	_refresh()


func _open_path(value: String) -> void:
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		return
	_resolve_path(_absolute_path(trimmed), false)


func _accept_selection() -> void:
	if checking_directory and is_instance_valid(path_job):
		queued_accept = true
		return
	var name := filename_field.text.strip_edges()
	if name.is_empty():
		status_label.text = "Choose a filename"
		return
	_resolve_path(_absolute_path(name), true)


func _resolve_path(selected_path: String, accepting: bool) -> void:
	_cancel_path()
	var generation := path_generation
	checking_directory = not accepting
	status_label.text = "Checking path…"
	path_job = BackgroundTask.start(_check_path.bind(selected_path, accepting, save_mode, filters))
	path_job.completed.connect(func(result: Dictionary) -> void:
		if generation != path_generation or not is_inside_tree() or not visible:
			return
		path_job = null
		checking_directory = false
		if not result.get("ok", false):
			status_label.text = result.get("error", "Path not found")
			return
		if result["directory"]:
			var accepting_after_navigation := queued_accept
			queued_accept = false
			current_directory = selected_path
			if not accepting_after_navigation and (accepting or not save_mode):
				filename_field.text = ""
			_refresh()
			if accepting_after_navigation:
				_accept_selection()
			return
		if save_mode and result["exists"] and overwrite_path != selected_path:
			overwrite_path = selected_path
			filename_field.text = selected_path
			status_label.text = "Exists · press Save again to replace"
			return
		_emit_selected(selected_path))


static func _check_path(token: RefCounted, selected_path: String, accepting: bool, saving: bool, file_filters: PackedStringArray) -> Dictionary:
	if token.is_cancelled():
		return {"ok": false}
	if DirAccess.dir_exists_absolute(selected_path):
		return {"ok": true, "directory": true}
	if token.is_cancelled():
		return {"ok": false}
	var exists := FileAccess.file_exists(selected_path)
	if token.is_cancelled():
		return {"ok": false}
	if saving and accepting:
		if not DirAccess.dir_exists_absolute(selected_path.get_base_dir()):
			return {"ok": false, "error": "Choose a writable folder"}
	elif not exists:
		return {"ok": false, "error": "Path not found"}
	if not _matches_filters(selected_path, file_filters):
		return {"ok": false, "error": "Select a matching file"}
	return {"ok": true, "directory": false, "exists": exists}


func _emit_selected(selected_path: String) -> void:
	_close()
	file_selected.emit(selected_path)


func _cancel_path() -> void:
	path_generation += 1
	checking_directory = false
	queued_accept = false
	if is_instance_valid(path_job):
		path_job.cancel()
	path_job = null


func _cancel_jobs() -> void:
	scan_generation += 1
	if is_instance_valid(scan_job):
		scan_job.cancel()
	scan_job = null
	_cancel_path()


func _close() -> void:
	_cancel_jobs()
	hide()
	var focus := previous_focus.get_ref() as Control if previous_focus != null else null
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()


func contain_focus() -> void:
	var controls: Array[Control] = []
	_collect_focus(self, controls)
	if controls.is_empty():
		return
	for i in controls.size():
		controls[i].focus_previous = controls[i].get_path_to(controls[wrapi(i - 1, 0, controls.size())])
		controls[i].focus_next = controls[i].get_path_to(controls[(i + 1) % controls.size()])
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus):
		path_field.grab_focus()


func _collect_focus(node: Node, controls: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control and child.is_visible_in_tree():
			if child.focus_mode == Control.FOCUS_ALL and not (child is BaseButton and child.disabled):
				controls.append(child)
			_collect_focus(child, controls)


func _absolute_path(value: String) -> String:
	var absolute := value
	if not absolute.is_absolute_path():
		absolute = current_directory.path_join(value)
	return absolute.simplify_path()


func _exit_tree() -> void:
	_cancel_jobs()
