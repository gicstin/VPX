class_name Stepper
extends SettingRow

signal value_changed(value: float)

const REPEAT_DELAY := 0.4
const REPEAT_INTERVAL := 0.06
const FAST_AFTER := 1.5
const SYMBOL_FONT_SIZE := 34
const SLIDER_SETTINGS := [&"brightness", &"gamma", &"saturation", &"screen_curve", &"hdr_exposure", &"edge_fade", &"scene_panorama_exposure", &"scene_panorama_brightness", &"scene_panorama_yaw"]

@export var min_value := 0.0
@export var max_value := 1.0
@export var step := 1.0
@export var fast_step := 0.0
@export var display_scale := 1.0
@export var decimals := 0
@export var suffix := ""
@export var resettable := false
@export var show_slider := false

var value := 0.0
var direction := 0
var hold_time := 0.0
var repeat_time := 0.0
var value_label: Label
var slider: HSlider
var minus_button: Button
var plus_button: Button
var reset_button: Button
var field: PanelContainer
var stack: Control
var _dragging_peek := false
var _held_button: Button = null

static var peek_count := 0


static func is_peeking() -> bool:
	return peek_count > 0


func _exit_tree() -> void:
	_release()
	_end_peek()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_release()
		_end_peek()


func _begin_peek() -> void:
	if not _dragging_peek:
		_dragging_peek = true
		peek_count += 1


func _end_peek() -> void:
	if _dragging_peek:
		_dragging_peek = false
		peek_count = maxi(peek_count - 1, 0)


func _has_slider() -> bool:
	return not compact and (show_slider or setting in SLIDER_SETTINGS)


func _label_expands() -> bool:
	return not _has_slider()


func _field_width() -> int:
	if compact:
		return 90
	return 150 if VpxTheme.is_vr() else 120


func _symbol_font_size() -> int:
	return 32 if VpxTheme.is_vr() else 24


func _build_slider() -> HSlider:
	var bar := HSlider.new()
	bar.min_value = min_value
	bar.max_value = max_value
	bar.step = step
	bar.custom_minimum_size = Vector2(140, _hit_size())
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.value_changed.connect(func(next: float) -> void:
		var snapped := clampf(snappedf(next, step), min_value, max_value)
		if is_equal_approx(snapped, value):
			return
		value = snapped
		value_label.text = _format_value()
		value_changed.emit(value)
		write(value))
	if setting in SLIDER_SETTINGS:
		bar.drag_started.connect(_begin_peek)
		bar.drag_ended.connect(func(_changed: bool) -> void: _end_peek())
	return bar


func _build() -> void:
	if _has_slider():
		slider = _build_slider()
		if slider != null:
			add_child(slider)
	var button_width := _button_width()
	minus_button = make_button("−", button_width)
	plus_button = make_button("+", button_width)
	var label := title if not title.is_empty() else String(setting).replace("_", " ")
	Tooltips.set_text(minus_button, "Decrease " + label.to_lower() + " · Hold to repeat")
	Tooltips.set_text(plus_button, "Increase " + label.to_lower() + " · Hold to repeat")
	var sym_size := _symbol_font_size()
	for button in [minus_button, plus_button]:
		button.theme_type_variation = &"IconButton"
		button.add_theme_font_size_override("font_size", sym_size)
	value_label = Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.mouse_filter = MOUSE_FILTER_IGNORE
	value_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	VpxTheme.apply_tabular_numerals(value_label)
	var sp := VpxTheme.segment_padding()
	field = PanelContainer.new()
	field.theme_type_variation = &"Segment"
	field.custom_minimum_size = Vector2(_field_width(), _hit_size())
	field.size_flags_vertical = SIZE_SHRINK_CENTER
	stack = Control.new()
	stack.custom_minimum_size = Vector2(maxi(_field_width() - sp * 2, 1), maxi(_hit_size() - sp * 2, 1))
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	field.add_child(stack)
	stack.add_child(value_label)
	var value_hit := Button.new()
	value_hit.flat = true
	value_hit.theme_type_variation = &"ValueButton"
	value_hit.focus_mode = FOCUS_NONE
	if setting != &"" and Settings.defaults.has(setting):
		Tooltips.set_text(value_hit, "Reset " + label.to_lower() + " to default")
	value_hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	value_hit.pressed.connect(_reset_value)
	stack.add_child(value_hit)
	add_child(minus_button)
	add_child(field)
	add_child(plus_button)
	if resettable:
		reset_button = make_button("", _hit_size())
		reset_button.theme_type_variation = &"FlatIcon"
		reset_button.icon = VpxTheme.icon("reset", 26 if VpxTheme.is_vr() else 20)
		Tooltips.set_text(reset_button, "Reset " + label.to_lower() + " to default")
		reset_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reset_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		reset_button.add_theme_constant_override("h_separation", 0)
		reset_button.pressed.connect(_reset_value)
		add_child(reset_button)
	_bind_hold(minus_button, -1)
	_bind_hold(plus_button, 1)
	show_value(min_value)
	set_process(false)


func _on_profile_changed() -> void:
	var button_width := _button_width()
	var hit := _hit_size()
	var sym_size := _symbol_font_size()
	for button in [minus_button, plus_button]:
		if button != null:
			button.custom_minimum_size = Vector2(button_width, hit)
			button.add_theme_font_size_override("font_size", sym_size)
	if field != null:
		var sp := VpxTheme.segment_padding()
		field.custom_minimum_size = Vector2(_field_width(), hit)
		if stack != null:
			stack.custom_minimum_size = Vector2(maxi(_field_width() - sp * 2, 1), maxi(hit - sp * 2, 1))
	if slider != null:
		slider.custom_minimum_size.y = hit
	if reset_button != null:
		reset_button.custom_minimum_size = Vector2(hit, hit)
		reset_button.icon = VpxTheme.icon("reset", 26 if VpxTheme.is_vr() else 20)


func _bind_hold(button: Button, dir: int) -> void:
	button.button_down.connect(func() -> void:
		direction = dir
		_held_button = button
		hold_time = 0.0
		repeat_time = 0.0
		set_process(true)
		nudge(dir * step))
	button.button_up.connect(_release)
	button.mouse_exited.connect(_release)


func _release() -> void:
	direction = 0
	_held_button = null
	set_process(false)


func _process(delta: float) -> void:
	if direction == 0 or not is_visible_in_tree() or PerfHelpers.viewport_disabled(self) or (_held_button != null and _held_button.disabled):
		_release()
		return
	hold_time += delta
	if hold_time < REPEAT_DELAY:
		return
	repeat_time += delta
	if repeat_time < REPEAT_INTERVAL:
		return
	repeat_time = 0.0
	var amount := fast_step if fast_step > 0.0 and hold_time > FAST_AFTER else step
	nudge(direction * amount)


func nudge(amount: float) -> void:
	var next := clampf(snappedf(value + amount, step), min_value, max_value)
	if is_equal_approx(next, value):
		return
	show_value(next)
	value_changed.emit(value)
	write(value)


func _reset_value() -> void:
	if setting == &"" or not Settings.defaults.has(setting):
		return
	Settings.reset(PackedStringArray([setting]))


func _format_value() -> String:
	var shown := value * display_scale
	if absf(shown) < 0.5 * pow(10.0, -decimals):
		shown = 0.0
	return ("%." + str(decimals) + "f") % shown + suffix


func show_value(new_value: float) -> void:
	value = clampf(new_value, min_value, max_value)
	value_label.text = _format_value()
	_sync_slider()


func _sync_slider() -> void:
	if slider != null:
		slider.set_value_no_signal(value)


func _pull() -> void:
	show_value(float(read()))
