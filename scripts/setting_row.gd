class_name SettingRow
extends HBoxContainer

const LABEL_WIDTH := 300
const COMPACT_LABEL_WIDTH := 40
const ROW_HEIGHT := 60
const BUTTON_WIDTH := 80
const COMPACT_BUTTON_WIDTH := 60

@export var title := ""
@export var setting: StringName
@export var compact := false

static var _pad_boxes := {}

var stale := false
var title_label: Label


func _ready() -> void:
	custom_minimum_size.y = _row_height()
	add_theme_constant_override("separation", VpxTheme.gap_inner())
	if compact:
		alignment = ALIGNMENT_CENTER
	if not title.is_empty():
		title_label = Label.new()
		title_label.text = title
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_label.size_flags_vertical = SIZE_FILL
		title_label.custom_minimum_size.x = _label_width()
		_apply_label_padding()
		if not compact:
			title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title_label.tooltip_text = title
		if _label_expands() and not compact:
			title_label.size_flags_horizontal = SIZE_EXPAND_FILL
		add_child(title_label)
	_build()
	if setting != &"":
		Settings.changed.connect(_on_settings_changed)
		visibility_changed.connect(_on_visibility_changed)
		_pull()


func refresh_profile() -> void:
	custom_minimum_size.y = _row_height()
	add_theme_constant_override("separation", VpxTheme.gap_inner())
	if title_label != null:
		title_label.custom_minimum_size.x = _label_width()
		_apply_label_padding()
	_on_profile_changed()


func _apply_label_padding() -> void:
	if title_label == null:
		return
	var pad_v := 6 if VpxTheme.is_vr() else 4
	var box: StyleBoxEmpty = _pad_boxes.get(pad_v)
	if box == null:
		box = StyleBoxEmpty.new()
		box.content_margin_top = pad_v
		box.content_margin_bottom = pad_v
		_pad_boxes[pad_v] = box
	title_label.add_theme_stylebox_override("normal", box)


func _on_profile_changed() -> void:
	pass


func _row_height() -> int:
	return VpxTheme.row_height()


func _hit_size() -> int:
	return VpxTheme.min_hit()


func _label_width() -> int:
	return COMPACT_LABEL_WIDTH if compact else (LABEL_WIDTH if VpxTheme.is_vr() else 250)


func _button_width() -> int:
	var base := COMPACT_BUTTON_WIDTH if compact else (72 if VpxTheme.is_vr() else 48)
	return maxi(_hit_size(), base)


func _build() -> void:
	pass


func _pull() -> void:
	pass


func _on_settings_changed() -> void:
	if _on_shown_page():
		stale = false
		_pull()
	else:
		stale = true


func _on_visibility_changed() -> void:
	if stale and _on_shown_page():
		stale = false
		_pull()


func _on_shown_page() -> bool:
	var parent := get_parent() as CanvasItem
	return parent == null or parent.is_visible_in_tree()


func _label_expands() -> bool:
	return true


func make_button(text: String, width: int) -> Button:
	var button := Button.new()
	button.text = text
	var min_w := maxi(width, _hit_size()) if width > 0 else 0
	button.custom_minimum_size = Vector2(min_w, _hit_size())
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.focus_mode = FOCUS_NONE
	return button


func read() -> Variant:
	return Settings.get(setting)


func write(value: Variant) -> void:
	if setting == &"":
		return
	if typeof(Settings.get(setting)) == TYPE_INT and typeof(value) == TYPE_FLOAT:
		value = int(round(value))
	Settings.apply(setting, value)
