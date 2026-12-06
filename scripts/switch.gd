class_name Switch
extends SettingRow

const SWITCH_HEIGHT := 34
const ICON_ROLES := ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]

var button: Button


func _switch_icon_height() -> int:
	return SWITCH_HEIGHT if VpxTheme.is_vr() else 28


func _build() -> void:
	button = make_button("", 110 if VpxTheme.is_vr() else 84)
	button.theme_type_variation = &"FlatIcon"
	button.toggle_mode = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", 64 if VpxTheme.is_vr() else 52)
	for role in ICON_ROLES:
		button.add_theme_color_override(role, Color.WHITE)
	_apply_switch_styles()
	button.toggled.connect(func(on: bool) -> void:
		_show(on)
		write(on))
	add_child(button)
	gui_input.connect(_on_row_input)


func _apply_switch_styles() -> void:
	if button == null:
		return
	var r := VpxTheme.radius_sm()
	for state in ["normal", "pressed", "disabled"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 8
		empty.content_margin_right = 2
		empty.content_margin_top = 4
		empty.content_margin_bottom = 4
		button.add_theme_stylebox_override(state, empty)
	for state in ["hover", "hover_pressed"]:
		var box := VpxTheme.hover(VpxTheme.RAISED if state == "hover" else VpxTheme.ACCENT_SOFT, r, 0, 0)
		box.content_margin_left = 8
		box.content_margin_right = 2
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		button.add_theme_stylebox_override(state, box)


func _on_profile_changed() -> void:
	if button != null:
		button.custom_minimum_size = Vector2(maxi(110 if VpxTheme.is_vr() else 84, _hit_size()), _hit_size())
		button.add_theme_constant_override("icon_max_width", 64 if VpxTheme.is_vr() else 52)
		_apply_switch_styles()
		_show(button.button_pressed)


func _on_row_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
		button.button_pressed = not button.button_pressed
		accept_event()


func _show(on: bool) -> void:
	button.icon = VpxTheme.icon("switch_on" if on else "switch_off", _switch_icon_height())
	Tooltips.set_text(button, ("Disable " if on else "Enable ") + title)


func _pull() -> void:
	var on := bool(read())
	button.set_pressed_no_signal(on)
	_show(on)
