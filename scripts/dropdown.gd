class_name Dropdown
extends SettingRow

const MENU_WIDTH := 420

@export var options: PackedStringArray
@export var values: PackedInt32Array

var button: OptionButton


func _menu_width() -> int:
	return MENU_WIDTH if VpxTheme.is_vr() else 340


func _build() -> void:
	button = OptionButton.new()
	Tooltips.set_text(button, "Choose " + title.to_lower())
	for option in options:
		button.add_item(option)
	button.custom_minimum_size = Vector2(_menu_width(), _hit_size())
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.focus_mode = FOCUS_NONE
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.fit_to_longest_item = false
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.item_selected.connect(func(index: int) -> void:
		if not values.is_empty():
			if index >= 0 and index < values.size():
				write(values[index])
		else:
			write(index))
	add_child(button)


func _on_profile_changed() -> void:
	if button != null:
		button.custom_minimum_size = Vector2(_menu_width(), _hit_size())


func _pull() -> void:
	if button.item_count == 0:
		button.select(-1)
		return
	var index := values.find(int(read())) if not values.is_empty() else int(read())
	button.select(clampi(index, 0, button.item_count - 1))
