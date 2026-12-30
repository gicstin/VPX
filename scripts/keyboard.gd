extends Control

signal submitted(text: String)
signal edited(text: String)
signal cancelled

const PANEL_WIDTH := 1180
const MAX_SUGGESTIONS := 5
const SUGGESTION_HEIGHT := 46
const SUGGESTION_MAX_CHARS := 16
const KEY_SIZE := Vector2(88, 72)
const KEY_GAP := 8
const LETTER_ROWS := ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"]
const SYMBOL_ROWS := ["1234567890", "-_/:.@?&=%", "~+#!$()[]'", ",;*|\\\"<>^"]
const LIVE_SCRIM := Color(0.04, 0.04, 0.04, 0.26)
const FADE_RATE := 22.0

var shade: ColorRect
var dock: MarginContainer
var stack: VBoxContainer
var panel: PanelContainer
var layout: VBoxContainer
var title_label: Label
var field: LineEdit
var suggest_row: HBoxContainer
var suggestions := PackedStringArray()
var rows: VBoxContainer
var shift := false
var symbols := false
var live := false
var letter_buttons: Array[Button] = []
var all_keys: Array[Button] = []
var shift_button: Button
var symbol_button: Button
var previous_focus: WeakRef
var _keys_built := false
var _reveal := 1.0
var _last_caret := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	set_process(false)
	visible = false
	shade = ColorRect.new()
	shade.color = VpxTheme.MODAL_SCRIM
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_STOP
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			cancel()
			get_viewport().set_input_as_handled())
	add_child(shade)
	dock = MarginContainer.new()
	dock.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dock.mouse_filter = MOUSE_FILTER_IGNORE
	dock.add_theme_constant_override("margin_left", 16)
	dock.add_theme_constant_override("margin_right", 16)
	dock.add_theme_constant_override("margin_top", 16)
	dock.add_theme_constant_override("margin_bottom", 22)
	stack = VBoxContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	dock.add_child(stack)
	panel = PanelContainer.new()
	panel.size_flags_horizontal = SIZE_SHRINK_CENTER
	panel.size_flags_vertical = SIZE_SHRINK_END
	panel.mouse_filter = MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SURFACE_1, VpxTheme.RIM_BORDER, 1, 26, 24, 20))
	panel.custom_minimum_size.x = PANEL_WIDTH
	stack.add_child(panel)
	layout = VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	panel.add_child(layout)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 26)
	layout.add_child(title_label)
	field = LineEdit.new()
	field.custom_minimum_size.y = 64
	field.add_theme_font_size_override("font_size", 28)
	field.clear_button_enabled = true
	field.text_changed.connect(func(text: String) -> void:
		_refresh_suggestions()
		if live:
			edited.emit(text))
	field.text_submitted.connect(func(_text: String) -> void: _submit())
	field.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventMouseButton:
			_sync_caret.call_deferred())
	layout.add_child(field)
	suggest_row = HBoxContainer.new()
	suggest_row.alignment = BoxContainer.ALIGNMENT_CENTER
	suggest_row.add_theme_constant_override("separation", 8)
	suggest_row.custom_minimum_size.y = SUGGESTION_HEIGHT
	suggest_row.clip_contents = true
	suggest_row.visible = false
	layout.add_child(suggest_row)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", KEY_GAP)
	layout.add_child(rows)
	add_child(dock)
	_keys_built = true
	_build_keys()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _keys_built and visible:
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
	if panel != null:
		panel.modulate.a = _reveal
	if _reveal >= 1.0:
		set_process(false)


func open(title: String, text := "", placeholder := "", p_live := false, p_suggestions := PackedStringArray()) -> void:
	if not _keys_built:
		_keys_built = true
		_build_keys()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and not is_ancestor_of(focus):
		previous_focus = weakref(focus)
	_fit_viewport()
	title_label.text = title
	field.text = text
	field.placeholder_text = placeholder
	field.caret_column = text.length()
	live = p_live
	if shade != null:
		shade.color = LIVE_SCRIM if live else VpxTheme.MODAL_SCRIM
	shift = false
	symbols = false
	suggestions = p_suggestions
	_relabel()
	_refresh_suggestions()
	move_to_front()
	_reveal = 0.0
	if shade != null:
		shade.modulate.a = 0.0
	if panel != null:
		panel.modulate.a = 0.0
	visible = true
	set_process(true)
	field.grab_focus()


func close(restore_focus := false) -> void:
	set_process(false)
	visible = false
	field.release_focus()
	if restore_focus and previous_focus != null:
		var prev := previous_focus.get_ref() as Control
		if is_instance_valid(prev) and prev.is_visible_in_tree():
			prev.grab_focus()
	previous_focus = null


func _build_keys() -> void:
	for row_index in LETTER_ROWS.size():
		var row := _row()
		if row_index == 3:
			shift_button = _key("⇧", _toggle_shift, 1.3)
			shift_button.toggle_mode = true
			row.add_child(shift_button)
		for column in maxi(LETTER_ROWS[row_index].length(), SYMBOL_ROWS[row_index].length()):
			var key := _key("", Callable())
			key.set_meta("row", row_index)
			key.set_meta("column", column)
			key.pressed.connect(_type_key.bind(key))
			row.add_child(key)
			letter_buttons.append(key)
		if row_index == 3:
			row.add_child(_key("⌫", _backspace, 1.6))
	var bottom := _row()
	symbol_button = _key("#+=", _toggle_symbols, 1.4)
	bottom.add_child(symbol_button)
	bottom.add_child(_key("Clear", func() -> void: _set_text(""), 1.4))
	bottom.add_child(_key("Paste", paste_clipboard, 1.4))
	bottom.add_child(_key("Space", func() -> void: _insert(" "), 2.6))
	bottom.add_child(_key("Cancel", cancel, 1.6))
	var done := _key("Done", _submit, 1.8)
	done.theme_type_variation = &"PrimaryButton"
	bottom.add_child(done)
	_relabel()


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", KEY_GAP)
	rows.add_child(row)
	return row


func _key(text: String, action: Callable, width := 1.0) -> Button:
	var key := Button.new()
	key.text = text
	var tip: String = {"⇧": "Shift · Uppercase next letter", "⌫": "Delete character before cursor", "Clear": "Clear all text", "Paste": "Paste text from clipboard", "Done": "Accept text", "Cancel": "Close without accepting text"}.get(text, "")
	if not tip.is_empty():
		Tooltips.set_text(key, tip)
	key.focus_mode = FOCUS_NONE
	key.set_meta("width", width)
	key.custom_minimum_size = Vector2(KEY_SIZE.x * width + KEY_GAP * (width - 1.0), KEY_SIZE.y)
	key.add_theme_font_size_override("font_size", 28)
	if action.is_valid():
		key.pressed.connect(action)
	all_keys.append(key)
	return key


func _fit_viewport() -> void:
	var vp := get_viewport()
	if panel == null or vp == null:
		return
	var sub := vp as SubViewport
	var view := Vector2(sub.size_2d_override) if sub != null and sub.size_2d_override != Vector2i.ZERO else Vector2(vp.get_visible_rect().size)
	if view.x <= 0.0:
		return
	var avail_x := maxf(view.x - 32.0, 0.0)
	var fit_x := avail_x / float(PANEL_WIDTH)
	var target_h := clampf(view.y * 0.60, 310.0, 520.0)
	var fit_y := clampf((target_h - 310.0) / 210.0, 0.0, 1.0)
	var fit := clampf(minf(fit_x, lerpf(0.55, 1.0, fit_y)), 0.25, 1.0)
	var pad_h := int(roundf(lerpf(10.0, 24.0, fit)))
	var row_budget := maxf(avail_x - float(pad_h * 2), 0.0)
	fit = minf(fit, clampf(row_budget / float(PANEL_WIDTH - 48), 0.25, 1.0))
	pad_h = int(roundf(lerpf(10.0, 24.0, fit)))
	var gap := roundf(KEY_GAP * fit)
	panel.custom_minimum_size.x = minf(float(PANEL_WIDTH), avail_x)
	var pad_v := int(roundf(lerpf(10.0, 20.0, fit_y)))
	panel.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.SURFACE_1, VpxTheme.RIM_BORDER, 1, 20 if fit_y < 0.5 else 26, pad_h, pad_v))
	if layout != null:
		layout.add_theme_constant_override("separation", int(roundf(lerpf(6.0, 14.0, fit_y))))
	field.custom_minimum_size.y = roundf(lerpf(42.0, 64.0, fit_y))
	var key_font := int(roundf(lerpf(19.0, 28.0, minf(fit_y, fit))))
	title_label.add_theme_font_size_override("font_size", int(roundf(lerpf(19.0, 26.0, fit_y))))
	field.add_theme_font_size_override("font_size", key_font)
	rows.add_theme_constant_override("separation", int(gap))
	for row in rows.get_children():
		row.add_theme_constant_override("separation", int(gap))
	var key_h := roundf(clampf((target_h - 132.0) / 5.3, 38.0, KEY_SIZE.y))
	for key in all_keys:
		var width: float = key.get_meta("width", 1.0)
		key.custom_minimum_size = Vector2(roundf(KEY_SIZE.x * width * fit + gap * (width - 1.0)), key_h)
		key.add_theme_font_size_override("font_size", key_font)
	panel.reset_size()


func _relabel() -> void:
	var source: Array = SYMBOL_ROWS if symbols else LETTER_ROWS
	for key in letter_buttons:
		var row: String = source[key.get_meta("row")]
		var column: int = key.get_meta("column")
		key.visible = column < row.length()
		if key.visible:
			var character := row[column]
			key.text = character.to_upper() if shift and not symbols else character
	shift_button.visible = not symbols
	shift_button.set_pressed_no_signal(shift)
	symbol_button.text = "abc" if symbols else "#+="
	Tooltips.set_text(symbol_button, "Show letters" if symbols else "Show symbols")


func _type_key(key: Button) -> void:
	_insert(key.text)
	if shift:
		shift = false
		_relabel()


func _insert(text: String) -> void:
	var start := field.get_selection_from_column() if field.has_selection() else field.caret_column
	var end := field.get_selection_to_column() if field.has_selection() else field.caret_column
	_set_text(field.text.substr(0, start) + text + field.text.substr(end), start + text.length())


func _backspace() -> void:
	if field.has_selection():
		var start := field.get_selection_from_column()
		var end := field.get_selection_to_column()
		_set_text(field.text.substr(0, start) + field.text.substr(end), start)
		return
	var column := field.caret_column
	if column <= 0:
		return
	_set_text(field.text.substr(0, column - 1) + field.text.substr(column), column - 1)


func _set_text(text: String, caret := -1) -> void:
	field.text = text
	field.caret_column = text.length() if caret < 0 else caret
	_refresh_suggestions()
	if live:
		edited.emit(text)


func _current_word() -> String:
	var head := field.text.substr(0, field.caret_column)
	var space := head.rfind(" ")
	return head.substr(space + 1)


func _sync_caret() -> void:
	if field != null and field.caret_column != _last_caret:
		_refresh_suggestions()


func _refresh_suggestions() -> void:
	if suggest_row == null:
		return
	_last_caret = field.caret_column if field != null else -1
	for child in suggest_row.get_children():
		suggest_row.remove_child(child)
		child.queue_free()
	var word := _current_word().to_lower()
	var used := {}
	for suggestion in suggestions:
		if suggest_row.get_child_count() >= MAX_SUGGESTIONS:
			break
		if suggestion.is_empty() or used.has(suggestion.to_lower()):
			continue
		if not word.is_empty() and not suggestion.to_lower().begins_with(word):
			continue
		if suggestion.to_lower() == word:
			continue
		used[suggestion.to_lower()] = true
		suggest_row.add_child(_suggestion(suggestion))
	suggest_row.visible = suggest_row.get_child_count() > 0


func _suggestion(text: String) -> Button:
	var chip := Button.new()
	chip.text = text.left(SUGGESTION_MAX_CHARS)
	chip.focus_mode = FOCUS_NONE
	chip.custom_minimum_size = Vector2(0, SUGGESTION_HEIGHT)
	chip.add_theme_font_size_override("font_size", 22)
	Tooltips.set_text(chip, "Use this name: " + text)
	chip.pressed.connect(_complete.bind(text))
	return chip


func _complete(word: String) -> void:
	var caret := field.caret_column
	var head := field.text.substr(0, caret)
	var start := head.rfind(" ") + 1
	var tail := field.text.substr(caret)
	_set_text(head.substr(0, start) + word + tail, start + word.length())
	field.grab_focus()


func _toggle_shift() -> void:
	shift = not shift
	_relabel()


func _toggle_symbols() -> void:
	symbols = not symbols
	shift = false
	_relabel()


func _submit() -> void:
	close()
	submitted.emit(field.text.strip_edges())


func cancel() -> void:
	close(true)
	cancelled.emit()


func paste_clipboard() -> void:
	_insert(DisplayServer.clipboard_get().replace("\r", "").replace("\n", " "))
	field.grab_focus()
