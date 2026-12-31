extends RefCounted


static func section(parent: Control, title: String) -> VBoxContainer:
	return section_card(parent, title)


static func section_card(parent: Control, title: String, subtitle := "") -> VBoxContainer:
	var label := Label.new()
	label.text = title.to_upper()
	label.theme_type_variation = &"SectionTitle"
	parent.add_child(label)
	var group := PanelContainer.new()
	group.theme_type_variation = &"SectionCard"
	parent.add_child(group)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", VpxTheme.gap_inner())
	group.add_child(rows)
	if not subtitle.is_empty():
		hint(rows, subtitle)
	return rows


static func collapsible_section(parent: Control, title: String, expanded := false) -> VBoxContainer:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", VpxTheme.gap_tight())
	parent.add_child(wrapper)
	var header := Button.new()
	header.theme_type_variation = &"CollapsibleHeader"
	header.toggle_mode = true
	header.button_pressed = expanded
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	header.text = title.to_upper()
	header.icon = VpxTheme.icon("chevron_down" if expanded else "chevron_right", 20 if VpxTheme.is_vr() else 16)
	header.custom_minimum_size.y = VpxTheme.min_hit()
	header.focus_mode = Control.FOCUS_NONE
	wrapper.add_child(header)
	var group := PanelContainer.new()
	group.theme_type_variation = &"SectionCard"
	group.visible = expanded
	wrapper.add_child(group)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", VpxTheme.gap_inner())
	group.add_child(rows)
	rows.set_meta("accordion_header", header)
	rows.set_meta("accordion_group", group)
	header.toggled.connect(func(on: bool) -> void:
		group.visible = on
		header.icon = VpxTheme.icon("chevron_down" if on else "chevron_right", 20 if VpxTheme.is_vr() else 16))
	return rows


static func stepper(parent: Control, title: String, setting: StringName, min_value: float, max_value: float, step: float, options := {}) -> Stepper:
	var row: Stepper = load("res://scripts/zoom_control.gd").new() if setting in [&"picture_zoom", &"screen_size"] else Stepper.new()
	row.title = title
	row.setting = setting
	row.min_value = min_value
	row.max_value = max_value
	row.step = step
	row.fast_step = options.get("fast_step", 0.0)
	row.display_scale = options.get("scale", 1.0)
	row.decimals = options.get("decimals", 0)
	row.suffix = options.get("suffix", "")
	row.resettable = options.get("resettable", false)
	row.show_slider = options.get("slider", false)
	parent.add_child(row)
	return row


static func slider_stepper(parent: Control, title: String, setting: StringName, min_value: float, max_value: float, step: float, options := {}) -> Stepper:
	var opts := options.duplicate()
	opts["slider"] = true
	return stepper(parent, title, setting, min_value, max_value, step, opts)


static func choice(parent: Control, title: String, setting: StringName, options: PackedStringArray) -> Choice:
	var row := Choice.new()
	row.title = title
	row.setting = setting
	row.options = options
	parent.add_child(row)
	return row


static func toggle(parent: Control, title: String, setting: StringName) -> Switch:
	var row := Switch.new()
	row.title = title
	row.setting = setting
	parent.add_child(row)
	return row


static func dropdown(parent: Control, title: String, setting: StringName, options: PackedStringArray, values := PackedInt32Array()) -> Dropdown:
	var row := Dropdown.new()
	row.title = title
	row.setting = setting
	row.options = options
	row.values = values
	parent.add_child(row)
	return row


static func hint(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Hint"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


static func flat_move_choice(parent: Control) -> Choice:
	var row := choice(parent, "2D screen drag", &"flat_move_mode", PackedStringArray(["Flat slide", "Orbit"]))
	Tooltips.set_text(row, "Flat slide moves a 2D screen parallel to its plane without angling toward you (add Trigger to angle). Orbit curves the screen around you to face you.")
	return row


static func flat_pan_toggle(parent: Control) -> Switch:
	var row := toggle(parent, "Pan zoomed 2D videos with grip", &"flat_video_pan")
	row.set_meta("video_only", true)
	Tooltips.set_text(row, "Only applies above 100% Picture Zoom: grip pans inside the zoomed video instead of moving the screen. At 100% zoom, grip moves the screen.")
	return row


static func flat_offset_steppers(parent: Control) -> Array[Control]:
	var limit := Settings.FLAT_OFFSET_LIMIT
	var opts := {"fast_step": 0.5, "decimals": 2, "suffix": " m", "resettable": true}
	return [
		stepper(parent, "Slide horizontal", &"flat_offset_x", -limit, limit, 0.1, opts),
		stepper(parent, "Slide vertical", &"flat_offset_y", -limit, limit, 0.1, opts),
	]


static func view_adjust(parent: Control) -> VBoxContainer:
	var rows := section(parent, "3D & zoom")
	stepper(rows, "3D depth", &"stereo_depth", -3.0, 3.0, 0.1, {"fast_step": 0.5, "decimals": 1, "suffix": "°", "resettable": true})
	stepper(rows, "Eye height", &"stereo_vertical", -2.0, 2.0, 0.05, {"fast_step": 0.25, "decimals": 2, "suffix": "°", "resettable": true})
	toggle(rows, "Watch 3D in 2D (one eye)", &"single_eye")
	stepper(rows, "Zoom", &"picture_zoom", Settings.ZOOM_MIN, Settings.ZOOM_MAX, 0.05, {"fast_step": 0.25, "scale": 100.0, "suffix": "%", "resettable": true})
	hint(rows, "Saved for this video. Depth + pushes the 3D picture back, − brings it closer. Eye height fixes a picture that looks doubled up and down.")
	return rows


static func playback(parent: Control) -> VBoxContainer:
	var rows := section(parent, "Playback")
	stepper(rows, "Speed", &"playback_speed", 0.5, 2.0, 0.25, {"decimals": 2, "suffix": "×", "resettable": true})
	rows.add_child(load("res://scripts/stretch_warning.gd").new())
	choice(rows, "Sleep timer", &"sleep_timer", PackedStringArray(["Off", "15 m", "30 m", "45 m", "60 m", "90 m", "End"]))
	return rows


static func lazy_ui(method_name: StringName, ui: Node = null) -> Callable:
	return func(node: Node) -> void:
		var script: Variant = load("res://scripts/ui_lazy.gd")
		if ui != null:
			script.call(method_name, node, ui)
		else:
			script.call(method_name, node)


static func lazy_collapsible(parent: Control, title: String, builder: Callable, anchor: Control = null) -> VBoxContainer:
	var rows := collapsible_section(parent, title, false)
	if anchor != null:
		var wrapper := rows.get_meta("accordion_group").get_parent() as Control
		parent.move_child(wrapper, anchor.get_index() + 1)
	rows.set_meta("_lazy_builder", builder)
	var header: Button = rows.get_meta("accordion_header")
	header.toggled.connect(func(on: bool) -> void:
		if on:
			flush_node(rows))
	return rows


static func lazy_page(page: Control, builder: Callable) -> void:
	page.set_meta("_lazy_page_builder", builder)


static func flush_page(page: Node) -> void:
	if page == null or not page.has_meta("_lazy_page_builder"):
		return
	var builder: Variant = page.get_meta("_lazy_page_builder")
	page.remove_meta("_lazy_page_builder")
	if builder is Callable and (builder as Callable).is_valid():
		(builder as Callable).call(page)


static func flush_pages(node: Node) -> void:
	if node == null:
		return
	if node.has_meta("_lazy_page_builder"):
		flush_page(node)
	for child in node.get_children():
		flush_pages(child)


static func flush_node(node: Node) -> void:
	if node == null:
		return
	if node.has_meta("_lazy_page_builder"):
		flush_page(node)
	if not node.has_meta("_lazy_builder"):
		return
	var builder: Variant = node.get_meta("_lazy_builder")
	node.remove_meta("_lazy_builder")
	if builder is Callable and (builder as Callable).is_valid():
		(builder as Callable).call(node)
