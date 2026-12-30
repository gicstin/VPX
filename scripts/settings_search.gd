extends Control

signal selected(page: Control, target: Control, heading: Control)
signal keyboard_requested

const UILazy := preload("res://scripts/ui_lazy.gd")
const FADE_RATE := 22.0

var shade: ColorRect
var dock: MarginContainer
var stack: VBoxContainer
var frame: PanelContainer
var close_button: Button
var keyboard_button: Button
var field: LineEdit
var results: VBoxContainer
var status: Label
var entries: Array[Dictionary] = []
var pages: Control
var previous_focus: WeakRef
var _built := false
var _reveal := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 102
	set_process(false)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _built and visible:
		_fit_viewport()


func _process(delta: float) -> void:
	if not visible or _reveal >= 1.0:
		set_process(false)
		return
	_reveal = lerpf(_reveal, 1.0, 1.0 - exp(-delta * FADE_RATE))
	if 1.0 - _reveal < 0.01:
		_reveal = 1.0
	if shade != null:
		shade.modulate.a = _reveal
	if frame != null:
		frame.modulate.a = _reveal
	if _reveal >= 1.0:
		set_process(false)


func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	shade = ColorRect.new()
	shade.color = VpxTheme.MODAL_SCRIM
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_STOP
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			close()
			get_viewport().set_input_as_handled())
	add_child(shade)
	dock = MarginContainer.new()
	dock.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dock.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dock)
	stack = VBoxContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	dock.add_child(stack)
	frame = PanelContainer.new()
	frame.size_flags_horizontal = SIZE_SHRINK_CENTER
	frame.size_flags_vertical = SIZE_SHRINK_BEGIN
	frame.mouse_filter = MOUSE_FILTER_STOP
	frame.add_theme_stylebox_override("panel", _palette_style())
	stack.add_child(frame)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", VpxTheme.gap_inner())
	frame.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := Label.new()
	title.text = "Search settings"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	close_button = Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size.y = VpxTheme.min_hit()
	close_button.pressed.connect(func() -> void: close())
	header.add_child(close_button)
	var input := HBoxContainer.new()
	input.add_theme_constant_override("separation", VpxTheme.gap_inner())
	body.add_child(input)
	field = LineEdit.new()
	field.placeholder_text = "Search settings, controls and actions"
	field.clear_button_enabled = true
	field.custom_minimum_size.y = VpxTheme.row_height()
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.text_changed.connect(func(_text: String) -> void: _refresh())
	field.text_submitted.connect(func(_text: String) -> void: _focus_result())
	input.add_child(field)
	keyboard_button = Button.new()
	keyboard_button.text = "Keyboard"
	keyboard_button.custom_minimum_size.y = VpxTheme.row_height()
	Tooltips.set_text(keyboard_button, "Search settings with the on-screen keyboard")
	keyboard_button.pressed.connect(func() -> void: keyboard_requested.emit())
	input.add_child(keyboard_button)
	status = Label.new()
	status.theme_type_variation = &"Hint"
	body.add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, VpxTheme.FOCUS_ROOM)
	scroll.add_child(margin)
	VpxTheme.bleed_scroll(scroll, VpxTheme.FOCUS_ROOM, VpxTheme.FOCUS_ROOM)
	VpxTheme.scroll_fade(scroll, 16.0, VpxTheme.SURFACE_1)
	results = VBoxContainer.new()
	results.size_flags_horizontal = SIZE_EXPAND_FILL
	results.add_theme_constant_override("separation", VpxTheme.gap_inner())
	margin.add_child(results)


func _fit_viewport() -> void:
	if frame == null or dock == null:
		return
	var top_margin := 56 if VpxTheme.is_vr() else 42
	dock.add_theme_constant_override("margin_top", top_margin)
	dock.add_theme_constant_override("margin_left", 24)
	dock.add_theme_constant_override("margin_right", 24)
	dock.add_theme_constant_override("margin_bottom", 28)
	var preferred := Vector2(1040.0, 660.0) if VpxTheme.is_vr() else Vector2(820.0, 520.0)
	var vp := get_viewport()
	if vp != null:
		var sub := vp as SubViewport
		var vp_size := Vector2(sub.size_2d_override) if sub != null and sub.size_2d_override != Vector2i.ZERO else Vector2(vp.get_visible_rect().size)
		if vp_size.x > 0.0 and vp_size.y > 0.0:
			preferred.x = minf(preferred.x, maxf(vp_size.x - 48.0, 360.0))
			preferred.y = minf(preferred.y, maxf(vp_size.y - float(top_margin) - 28.0, 280.0))
	frame.custom_minimum_size = preferred


func _palette_style() -> StyleBoxFlat:
	var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.24), 0.35)
	var box := VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.97), border, 1, 22, 24, 20)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	box.shadow_size = 24
	box.shadow_offset = Vector2(0.0, 8.0)
	return box


func refresh_profile() -> void:
	if frame != null:
		frame.add_theme_stylebox_override("panel", _palette_style())
		_fit_viewport()
	if close_button != null:
		close_button.custom_minimum_size.y = VpxTheme.min_hit()
	if field != null:
		field.custom_minimum_size.y = VpxTheme.row_height()
	if keyboard_button != null:
		keyboard_button.custom_minimum_size.y = VpxTheme.row_height()
	if results != null:
		results.add_theme_constant_override("separation", VpxTheme.gap_inner())
		if visible:
			var row_h := 88 if VpxTheme.is_vr() else 68
			for child in results.get_children():
				if child is Button:
					(child as Button).custom_minimum_size.y = row_h


func open(source: Control) -> void:
	_ensure_ui()
	UILazy.flush_tree(source)
	if pages != source or entries.is_empty():
		pages = source
		entries.clear()
		for page: Control in pages.get_children():
			if page.name != "Library":
				_index(page, page)
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not is_ancestor_of(focus):
		previous_focus = weakref(focus)
	_fit_viewport()
	_refresh()
	_reveal = 0.0
	shade.modulate.a = 0.0
	frame.modulate.a = 0.0
	show()
	set_process(true)
	field.grab_focus()


func close(restore_focus := true) -> void:
	set_process(false)
	if not _built:
		hide()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	hide()
	if restore_focus and previous_focus != null:
		var prev := previous_focus.get_ref() as Control
		if is_instance_valid(prev) and prev.is_visible_in_tree():
			prev.grab_focus()
	previous_focus = null


func set_query(text: String) -> void:
	_ensure_ui()
	field.text = text
	field.caret_column = text.length()
	_refresh()


func _index(node: Node, page: Control) -> void:
	var children := node.get_children()
	for i in children.size():
		var child: Node = children[i]
		var is_section: bool = (child is Label and child.theme_type_variation == &"SectionTitle") or (child is Button and child.theme_type_variation == &"CollapsibleHeader")
		if is_section and i + 1 < children.size():
			var target := children[i + 1] as Control
			if target != null:
				var summary_parts: Array[String] = []
				var term_parts: Array[String] = []
				_collect_terms(target, summary_parts, term_parts)
				var title: String = child.text.capitalize()
				entries.append({"page": page, "target": target, "heading": child, "title": title, "summary": " · ".join(PackedStringArray(summary_parts)), "text": _normalize(str(page.get_meta("settings_path", page.name)) + " " + str(page.name) + " " + title + " " + " ".join(PackedStringArray(term_parts)))})
		_index(child, page)


func _collect_terms(node: Node, summary_parts: Array[String], term_parts: Array[String]) -> void:
	if node is SettingRow:
		summary_parts.append(node.title)
		term_parts.append(node.title)
		term_parts.append(String(node.setting).replace("_", " "))
		if node is Choice or node is Dropdown:
			term_parts.append(" ".join(node.options))
		return
	elif node is Label or node is BaseButton:
		if not node.text.is_empty():
			summary_parts.append(node.text)
			term_parts.append(node.text)
	for child in node.get_children():
		_collect_terms(child, summary_parts, term_parts)


func _terms(node: Node, include_keys := false) -> String:
	var summary_parts: Array[String] = []
	var term_parts: Array[String] = []
	_collect_terms(node, summary_parts, term_parts)
	return " ".join(PackedStringArray(term_parts)) if include_keys else " · ".join(PackedStringArray(summary_parts))


func _normalize(text: String) -> String:
	return text.to_lower().replace("colour", "color").replace("favourite", "favorite").replace("visualiser", "visualizer").replace("\n", " ")


func _is_accordion_group(node: Control) -> bool:
	return node.has_meta("accordion_header") or (node is PanelContainer and node.get_child_count() > 0 and node.get_child(0).has_meta("accordion_header"))


func _available(target: Control, page: Control) -> bool:
	var node := target
	while node != null and node != page:
		if not node.visible and not _is_accordion_group(node) and not (VpxTheme.is_vr() and bool(node.get_meta("vr_only", false))):
			return false
		node = node.get_parent() as Control
	return true


static func expand_ancestors(target: Control, page: Control) -> void:
	var node := target
	while node != null and node != page:
		if VpxTheme.is_vr() and bool(node.get_meta("vr_only", false)):
			node.visible = true
		if node.has_meta("accordion_header"):
			var header := node.get_meta("accordion_header") as Button
			if header != null and not header.button_pressed:
				header.button_pressed = true
		elif node is PanelContainer and node.get_child_count() > 0 and node.get_child(0).has_meta("accordion_header"):
			var header := node.get_child(0).get_meta("accordion_header") as Button
			if header != null and not header.button_pressed:
				header.button_pressed = true
		node = node.get_parent() as Control


func _matching_target(node: Control, words: PackedStringArray, page: Control = null) -> Control:
	var fallback: Control = null
	if node is SettingRow or node is BaseButton:
		var text := _normalize(_terms(node, true))
		var matches := true
		for word in words:
			if not word in text:
				matches = false
				break
		if matches:
			if page == null or _available(node, page):
				return node
			fallback = node
	for child in node.get_children():
		if child is Control:
			var target := _matching_target(child, words, page)
			if target != null:
				if page == null or _available(target, page):
					return target
				if fallback == null:
					fallback = target
	return fallback


func _refresh() -> void:
	for child in results.get_children():
		results.remove_child(child)
		child.queue_free()
	var words := _normalize(field.text).split(" ", false)
	var count := 0
	for entry in entries:
		var matches := true
		for word in words:
			if not word in entry["text"]:
				matches = false
				break
		if not matches:
			continue
		var page: Control = entry["page"]
		var target: Control = entry["target"]
		var heading: Control = entry["heading"]
		var context := _normalize(str(page.get_meta("settings_path", page.name)) + " " + str(page.name) + " " + entry["title"])
		var target_words := PackedStringArray()
		for word in words:
			if not word in context:
				target_words.append(word)
		if not target_words.is_empty():
			var match_target := _matching_target(target, target_words, page)
			if match_target != null:
				target = match_target
				heading = match_target
		var available := _available(target, page)
		var button := Button.new()
		button.text = "%s › %s\n%s" % [page.get_meta("settings_path", page.name), entry["title"], entry["summary"] if available else "Available with matching media or settings"]
		Tooltips.set_text(button, button.text)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.custom_minimum_size.y = 88 if VpxTheme.is_vr() else 68
		button.disabled = not available
		button.pressed.connect(func() -> void:
			expand_ancestors(target, page)
			close(false)
			selected.emit(page, target, heading))
		results.add_child(button)
		count += 1
	status.text = "%d %s · select a result to open its settings" % [count, "section" if count == 1 else "sections"] if count else "No matching settings. Try another word."


func _focus_result() -> void:
	for button: Button in results.get_children():
		if not button.disabled:
			button.grab_focus()
			return
