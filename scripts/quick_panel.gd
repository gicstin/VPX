extends PanelContainer

signal bookmark_name_requested(text: String)
signal menu_requested
signal settings_requested
signal close_requested
signal recenter_requested
signal reset_position_requested
signal level_requested
signal rename_requested(path: String)

const PANEL_SIZE := Vector2(1120, 640)
const PANEL_SIZE_DESKTOP := Vector2(960, 580)
const BOTTOM_MARGIN := 18.0
const TAB_HEIGHT := 52
const TRACK_HEIGHT := 56
const SCROLL_RESERVE := 32.0
const SCROLL_THIN := 8.0
const SCROLL_WIDE := 26.0
const SCROLL_INSET := 3.0
const SCROLL_NEAR := 160.0
const SCROLL_EASE := 20.0
const SCROLL_STYLES := ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]
const BACKGROUND_ALPHA := VpxTheme.OVERLAY_ALPHA
const TABS := [["Screen", "display"], ["Picture", "color"], ["Format", "projection"], ["Audio", "audio"], ["Subtitles", "subtitles"], ["Marks", "bookmark"], ["Custom", "tune"]]
const PICTURE_SETTINGS := ["brightness", "hdr_exposure", "gamma", "saturation", "sharpness_level"]
const SCREEN_SETTINGS := ["screen_size", "screen_curve", "edge_fade", "flat_rotation", "flat_flip_h", "flat_flip_v"]
const Rows := preload("res://scripts/rows.gd")
const Languages := preload("res://scripts/languages.gd")
const PanoramaFiles := preload("res://scripts/panorama_files.gd")
const MediaTracks := preload("res://scripts/media_tracks.gd")
const SubtitleFilePicker := preload("res://scripts/subtitle_file_picker.gd")
const QuickPanelCustom := preload("res://scripts/quick_panel_custom.gd")
const QuickPanelFormatInfo := preload("res://scripts/quick_panel_format_info.gd")
const FormatGuideCard := preload("res://scripts/format_guide_card.gd")
static var _helpers_script: GDScript

static func _helpers() -> GDScript:
	if _helpers_script == null:
		_helpers_script = load("res://scripts/quick_panel_helpers.gd")
	return _helpers_script

var player: VPXPlayer
var tab_group := ButtonGroup.new()
var tab_buttons: Array[Button] = []
var header_buttons: Array[Button] = []
var action_buttons: Array[Button] = []
var pages: Array[Control] = []
var scroll: ScrollContainer
var scroll_width := -1.0
var pointer_position := Vector2(-1, -1)
var pointer_held := false
var audio_list: VBoxContainer
var subtitle_list: VBoxContainer
var subtitle_import_status: Label
var subtitle_query := ""
var subtitle_settings: Control
var _has_built_page := false
var _preset_buttons: Array[Button] = []
var preset_buttons: Array[Button]:
	get:
		_ensure_page(2)
		return _preset_buttons
var _page_builders: Array[Callable] = []
var _page_built := PackedByteArray()
var flat_rows: Array[Control] = []
var vr_flat_rows: Array[Control] = []
var immersive_rows: Array[Control] = []
var vr_immersive_rows: Array[Control] = []
var vr_only_rows: Array[Control] = []
var hdr_rows: Array[Control] = []
var screen_hint: Label
var current_tab := 0
var sleep_hint: Label
var loop_button: Button
var loop_clear: Button
var bookmark_editor: VBoxContainer
var bookmark_name_field: LineEdit
var bookmark_suggest_row: HFlowContainer
var bookmark_presets: OptionButton
var bookmark_suggestions := PackedStringArray()
var bookmark_edit_time := -1.0
var bookmark_edit_path := ""
var bookmark_list: VBoxContainer
var watch_marker_box: VBoxContainer
var watch_marker_row: HFlowContainer
var chapter_list: VBoxContainer
var shown_chapter := -2
var picker: SubtitleFilePicker
var spirit_level: SpiritLevel
var level_button: Button
var format_grid: GridContainer
var format_info: PanelContainer
var format_guide: PanelContainer
var custom_tab: VBoxContainer


func _panel_style() -> StyleBoxFlat:
	var pad := VpxTheme.island_padding()
	return VpxTheme.outlined(Color(VpxTheme.SURFACE_1, BACKGROUND_ALPHA), VpxTheme.RIM_BORDER, 1, VpxTheme.radius_section(), pad, pad)


func _apply_panel_bounds() -> void:
	var target := PANEL_SIZE if VpxTheme.is_vr() else PANEL_SIZE_DESKTOP
	var vp := get_viewport()
	if vp != null:
		var sub := vp as SubViewport
		var vp_size := Vector2(sub.size_2d_override) if sub != null and sub.size_2d_override != Vector2i.ZERO else Vector2(vp.get_visible_rect().size)
		if vp_size.x > 0.0 and vp_size.y > 0.0:
			target.x = minf(target.x, maxf(vp_size.x - 40.0, 480.0))
			target.y = minf(target.y, maxf(vp_size.y - 40.0, 360.0))
	custom_minimum_size = target
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -target.x * 0.5
	offset_right = target.x * 0.5
	offset_top = -target.y - BOTTOM_MARGIN
	offset_bottom = -BOTTOM_MARGIN


func _ready() -> void:
	add_theme_stylebox_override("panel", _panel_style())
	_apply_panel_bounds()
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", VpxTheme.gap_inner())
	add_child(layout)
	layout.add_child(_build_header())
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var stack := MarginContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.add_theme_constant_override("margin_right", int(SCROLL_RESERVE) + VpxTheme.FOCUS_ROOM)
	for side in ["left", "top", "bottom"]:
		stack.add_theme_constant_override("margin_" + side, VpxTheme.FOCUS_ROOM)
	scroll.add_child(stack)
	VpxTheme.bleed_scroll(scroll, VpxTheme.FOCUS_ROOM, VpxTheme.FOCUS_ROOM)
	VpxTheme.scroll_fade(scroll, SCROLL_RESERVE, Color(VpxTheme.SURFACE_1, BACKGROUND_ALPHA))
	_setup_scroll_bar()
	spirit_level = SpiritLevel.new()
	_page_builders = [_build_screen, _build_picture, _build_format, _build_audio, _build_subtitles, _build_marks, _build_custom]
	_page_built.resize(_page_builders.size())
	_page_built.fill(0)
	for _i in _page_builders.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", VpxTheme.gap_group())
		page.visible = _i == 0
		stack.add_child(page)
		pages.append(page)
		tab_buttons[_i].set_pressed_no_signal(_i == 0)
	player.tracks.changed.connect(_rebuild_tracks)
	player.marks_changed.connect(_rebuild_marks)
	Settings.changed.connect(_sync)
	player.opened.connect(_on_player_opened)
	player.music_changed.connect(_sync)


func _on_player_opened(_path: String) -> void:
	_sync()


func _exit_tree() -> void:
	if Settings.changed.is_connected(_sync):
		Settings.changed.disconnect(_sync)
	if player != null:
		if player.tracks != null and player.tracks.changed.is_connected(_rebuild_tracks):
			player.tracks.changed.disconnect(_rebuild_tracks)
		if player.marks_changed.is_connected(_rebuild_marks):
			player.marks_changed.disconnect(_rebuild_marks)
		if player.opened.is_connected(_on_player_opened):
			player.opened.disconnect(_on_player_opened)
		if player.music_changed.is_connected(_sync):
			player.music_changed.disconnect(_sync)


func _ensure_page(index: int) -> void:
	if index < 0 or index >= _page_built.size() or _page_built[index] != 0:
		return
	_has_built_page = true
	_helpers().ensure_page(self, index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if visible and not _page_builders.is_empty():
			_ensure_page(current_tab)
		elif not visible:
			pointer_held = false
			pointer_position = Vector2(-1, -1)
	elif what == NOTIFICATION_PREDELETE and is_instance_valid(spirit_level) and spirit_level.get_parent() == null:
		spirit_level.free()


func _setup_scroll_bar() -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = SCROLL_RESERVE
	for style in SCROLL_STYLES:
		var box: StyleBoxFlat = bar.get_theme_stylebox(style).duplicate()
		box.content_margin_left = 0
		box.content_margin_right = 0
		bar.add_theme_stylebox_override(style, box)
	scroll_width = -1.0
	_style_scroll_bar(SCROLL_THIN)


func _style_scroll_bar(width: float) -> void:
	if is_equal_approx(scroll_width, width):
		return
	scroll_width = width
	var bar := scroll.get_v_scroll_bar()
	for style in SCROLL_STYLES:
		var box := bar.get_theme_stylebox(style) as StyleBoxFlat
		if box == null:
			continue
		box.expand_margin_left = -(SCROLL_RESERVE - SCROLL_INSET - width)
		box.expand_margin_right = -SCROLL_INSET
		box.set_corner_radius_all(int(width * 0.5))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouse:
		pointer_position = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer_held = event.pressed


func refresh_profile() -> void:
	add_theme_stylebox_override("panel", _panel_style())
	_apply_panel_bounds()
	var hit := VpxTheme.min_hit()
	var row_h := VpxTheme.row_height()
	for button in tab_buttons:
		button.custom_minimum_size.y = hit
	for button in header_buttons:
		button.custom_minimum_size = Vector2(hit, hit)
	var preset_icon_sz := 22 if VpxTheme.is_vr() else 18
	for i in _preset_buttons.size():
		_preset_buttons[i].custom_minimum_size.y = hit
		if i < FORMAT_PRESET_ICONS.size():
			_preset_buttons[i].icon = VpxTheme.icon(FORMAT_PRESET_ICONS[i], preset_icon_sz)
			_preset_buttons[i].add_theme_constant_override("icon_max_width", preset_icon_sz)
	for button in action_buttons:
		if is_instance_valid(button):
			button.custom_minimum_size.y = hit
	for page in pages:
		page.add_theme_constant_override("separation", VpxTheme.gap_group())
	if bookmark_name_field != null:
		bookmark_name_field.custom_minimum_size.y = row_h
	if bookmark_presets != null:
		bookmark_presets.custom_minimum_size.y = row_h
	if format_info != null:
		format_info.refresh_profile()
	if format_guide != null:
		format_guide.refresh_profile()
	if custom_tab != null:
		custom_tab.refresh_profile()
	_helpers().style_header(self)
	_sync()


func _build_header() -> Control:
	var header := HFlowContainer.new()
	header.add_theme_constant_override("h_separation", 8)
	header.add_theme_constant_override("v_separation", 8)
	var tabs := PanelContainer.new()
	tabs.theme_type_variation = &"Segment"
	header.add_child(tabs)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	tabs.add_child(row)
	for i in TABS.size():
		var button := Button.new()
		button.text = TABS[i][0]
		button.icon = VpxTheme.icon(TABS[i][1], 24)
		button.theme_type_variation = &"Chip"
		button.toggle_mode = true
		button.button_group = tab_group
		button.focus_mode = FOCUS_NONE
		button.custom_minimum_size.y = VpxTheme.min_hit()
		button.toggled.connect(func(on: bool) -> void:
			if on:
				show_tab(i))
		row.add_child(button)
		tab_buttons.append(button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(spacer)
	var menu := _header_button("Menu", "library")
	menu.pressed.connect(menu_requested.emit)
	header.add_child(menu)
	header_buttons.append(menu)
	var settings_button := _header_button("Settings", "system")
	settings_button.name = "SettingsButton"
	settings_button.pressed.connect(settings_requested.emit)
	header.add_child(settings_button)
	header_buttons.append(settings_button)
	var close := _header_button("", "close")
	close.pressed.connect(close_requested.emit)
	header.add_child(close)
	header_buttons.append(close)
	_helpers().style_header(self)
	return header


func _header_button(text: String, icon_name: String) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = VpxTheme.icon(icon_name, 26)
	var tip: String = {"close": "Close quick controls", "trash": "Delete this bookmark", "keyboard": "Rename this bookmark"}.get(icon_name, "")
	if not tip.is_empty():
		Tooltips.set_text(button, tip)
	button.theme_type_variation = &"Chip"
	button.focus_mode = FOCUS_NONE
	var hit := VpxTheme.min_hit()
	button.custom_minimum_size = Vector2(hit, hit)
	return button


func show_tab(index: int) -> void:
	current_tab = index
	_ensure_page(index)
	scroll.scroll_vertical = 0
	for i in pages.size():
		pages[i].visible = i == index
		tab_buttons[i].set_pressed_no_signal(i == index)


func _build_screen(page: VBoxContainer) -> void:
	page.add_child(load("res://scripts/profile_controls.gd").new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	page.add_child(actions)
	var center := _action("Center screen here", "recenter")
	center.pressed.connect(recenter_requested.emit)
	actions.add_child(center)
	var reset := _action("Reset picture position", "reset")
	reset.pressed.connect(reset_position_requested.emit)
	actions.add_child(reset)
	page.add_child(spirit_level)
	var level := _action("Reset to Level", "angles")
	level_button = level
	level.pressed.connect(level_requested.emit)
	page.add_child(level)
	page.add_child(_reset_button("Reset screen settings", SCREEN_SETTINGS))
	var rows := Rows.section(page, "Flat screen")
	flat_rows.append(Rows.stepper(rows, "Size", &"screen_size", 20.0, 140.0, 5.0, {"suffix": "°"}))
	flat_rows.append(Rows.stepper(rows, "Curve", &"screen_curve", 0.0, 1.0, 0.05, {"fast_step": 0.25, "scale": 100.0, "suffix": "%"}))
	flat_rows.append(Rows.stepper(rows, "Rotate / spin", &"flat_rotation", -180.0, 180.0, 1.0, {"fast_step": 15.0, "suffix": "°", "resettable": true}))
	var rot_row := HBoxContainer.new()
	rot_row.add_theme_constant_override("separation", 8)
	for spec in [["-90°", -90.0], ["+90°", 90.0], ["180°", 180.0], ["0°", 0.0]]:
		var btn := Button.new()
		btn.text = str(spec[0])
		btn.focus_mode = FOCUS_NONE
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = VpxTheme.min_hit()
		var delta_deg: float = float(spec[1])
		btn.pressed.connect(func() -> void:
			if delta_deg == 0.0:
				Settings.apply("flat_rotation", 0.0)
			else:
				Settings.rotate_flat(delta_deg))
		action_buttons.append(btn)
		rot_row.add_child(btn)
	rows.add_child(rot_row)
	flat_rows.append(rot_row)
	flat_rows.append(Rows.toggle(rows, "Mirror horizontally", &"flat_flip_h"))
	flat_rows.append(Rows.toggle(rows, "Mirror vertically", &"flat_flip_v"))
	screen_hint = Rows.hint(rows, "Size, curve, rotation and mirror apply to flat videos. Saved per video.")
	var view := Rows.section(page, "View")
	Rows.stepper(view, "Edge fade", &"edge_fade", 0.0, 0.4, 0.01, {"fast_step": 0.05, "scale": 100.0, "suffix": "%"})
	var pan_row := Rows.toggle(view, "Pan zoomed 2D videos with grip", &"flat_video_pan")
	Tooltips.set_text(pan_row, "Above 1× zoom, grip pans inside the 2D video. At 1× zoom, grip moves the screen.")
	vr_flat_rows.append(pan_row)
	vr_only_rows.append(Rows.toggle(view, "Lock horizon", &"lock_horizon"))
	vr_immersive_rows.append(Rows.stepper(view, "Look-around boost", &"look_gain", 1.0, 2.5, 0.25, {"decimals": 2, "suffix": "×", "resettable": true}))
	vr_only_rows.append(Rows.toggle(view, "Recenter when opening media", &"face_on_open"))


func _build_picture(page: VBoxContainer) -> void:
	var rows := Rows.section(page, "Colour")
	Rows.stepper(rows, "Brightness", &"brightness", 0.2, 2.0, 0.05, {"scale": 100.0, "suffix": "%"})
	hdr_rows.append(Rows.stepper(rows, "HDR exposure", &"hdr_exposure", -8.0, 8.0, 0.5, {"decimals": 1, "suffix": " EV"}))
	Rows.stepper(rows, "Gamma", &"gamma", 0.4, 2.2, 0.1, {"decimals": 1})
	Rows.stepper(rows, "Saturation", &"saturation", 0.0, 2.0, 0.05, {"scale": 100.0, "suffix": "%"})
	Rows.choice(rows, "Sharpness", &"sharpness_level", PackedStringArray(["Off", "Low", "Med", "High", "Extra", "Max"]))
	page.add_child(_reset_button("Reset picture", PICTURE_SETTINGS))


const FORMAT_PRESET_ICONS := [
	"fmt_2d_flat", "fmt_3d_sbs", "fmt_3d_ou",
	"fmt_180_sbs", "fmt_180_ou", "fmt_180_mono",
	"fmt_360_mono", "fmt_360_sbs", "fmt_360_ou",
	"fmt_fisheye_sbs",
]


func _build_format(page: VBoxContainer) -> void:
	format_info = QuickPanelFormatInfo.new()
	format_info.setup(player)
	page.add_child(format_info)
	var rows := Rows.section(page, "Format")
	format_grid = GridContainer.new()
	format_grid.columns = 3 if Settings.text_size > 1.1 else 5
	format_grid.add_theme_constant_override("h_separation", 8)
	format_grid.add_theme_constant_override("v_separation", 8)
	rows.add_child(format_grid)
	var icon_sz := 22 if VpxTheme.is_vr() else 18
	var preset_group := ButtonGroup.new()
	format_guide = FormatGuideCard.new()
	for i in Settings.FORMAT_PRESETS.size():
		var button := Button.new()
		button.text = Settings.FORMAT_PRESETS[i][0]
		if i < FORMAT_PRESET_ICONS.size():
			button.icon = VpxTheme.icon(FORMAT_PRESET_ICONS[i], icon_sz)
			button.add_theme_constant_override("icon_max_width", icon_sz)
			button.add_theme_constant_override("h_separation", 6)
		Tooltips.set_text(button, "Use " + str(Settings.FORMAT_PRESETS[i][0]).replace("SBS", "side-by-side").replace("OU", "top-and-bottom").replace("mono", "2D") + " format")
		button.toggle_mode = true
		button.button_group = preset_group
		button.focus_mode = FOCUS_NONE
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = VpxTheme.min_hit()
		var proj := int(Settings.FORMAT_PRESETS[i][1])
		var stereo := int(Settings.FORMAT_PRESETS[i][2])
		button.pressed.connect(func() -> void:
			Settings.select_format(proj, stereo))
		button.mouse_entered.connect(func() -> void:
			if format_guide != null:
				format_guide.preview_format(proj, stereo))
		button.mouse_exited.connect(func() -> void:
			if format_guide != null:
				format_guide.clear_preview())
		format_grid.add_child(button)
		_preset_buttons.append(button)
	page.add_child(format_guide)
	Rows.toggle(rows, "Swap eyes", &"swap_eyes")
	Rows.toggle(rows, "Detect format from file name", &"auto_detect")
	Rows.view_adjust(page)


func _build_custom(page: VBoxContainer) -> void:
	custom_tab = QuickPanelCustom.new()
	custom_tab.setup(self)
	custom_tab.rename_requested.connect(rename_requested.emit)
	page.add_child(custom_tab)


func _build_audio(page: VBoxContainer) -> void:
	sleep_hint = Rows.hint(Rows.playback(page), "")
	var tracks := Rows.section(page, "Audio track")
	audio_list = VBoxContainer.new()
	audio_list.add_theme_constant_override("separation", 4)
	tracks.add_child(audio_list)
	var sync := Rows.section(page, "Sync")
	Rows.stepper(sync, "Audio delay", &"audio_delay", -2.0, 2.0, 0.05, {"fast_step": 0.25, "scale": 1000.0, "suffix": " ms", "resettable": true})
	Rows.hint(sync, "Positive delays the sound, negative plays it earlier. Saved for this video.")


func _build_subtitles(page: VBoxContainer) -> void:
	var tracks := Rows.section(page, "Subtitle track")
	var import_buttons := HFlowContainer.new()
	import_buttons.add_theme_constant_override("h_separation", 8)
	import_buttons.add_theme_constant_override("v_separation", 8)
	tracks.add_child(import_buttons)
	var add_file := _action("Choose subtitle file", "subtitles")
	add_file.pressed.connect(_choose_subtitle_file)
	import_buttons.add_child(add_file)
	var add_archive := _action("Choose ZIP / RAR / 7z archive", "folder")
	add_archive.pressed.connect(_choose_subtitle_archive)
	import_buttons.add_child(add_archive)
	subtitle_import_status = Rows.hint(tracks, "Choose a file or archive from any location. Imported subtitles and your selection are remembered for this video.")
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	tracks.add_child(filter_row)
	var filter := LineEdit.new()
	filter.placeholder_text = "Search languages"
	filter.size_flags_horizontal = SIZE_EXPAND_FILL
	filter.custom_minimum_size.y = TAB_HEIGHT
	filter.text_changed.connect(func(text: String) -> void:
		subtitle_query = text
		_rebuild_tracks())
	filter_row.add_child(filter)
	var jump_top := _action("Top", "up")
	jump_top.size_flags_horizontal = SIZE_SHRINK_END
	jump_top.pressed.connect(func() -> void: scroll.scroll_vertical = 0)
	filter_row.add_child(jump_top)
	var jump_style := _action("Style", "subtitles")
	jump_style.size_flags_horizontal = SIZE_SHRINK_END
	jump_style.pressed.connect(func() -> void: _scroll_to(subtitle_settings))
	filter_row.add_child(jump_style)
	subtitle_list = VBoxContainer.new()
	subtitle_list.add_theme_constant_override("separation", 4)
	tracks.add_child(subtitle_list)
	var timing := Rows.section(page, "Timing")
	subtitle_settings = timing.get_parent()
	Rows.stepper(timing, "Subtitle delay", &"subtitle_delay", -30.0, 30.0, 0.1, {"fast_step": 1.0, "decimals": 1, "suffix": " s", "resettable": true})
	var style := Rows.section(page, "Style")
	Rows.stepper(style, "Size", &"subtitle_size", 0.5, 2.5, 0.1, {"scale": 100.0, "suffix": "%"})
	var save_size := _action("Save size for this format", "check")
	save_size.pressed.connect(func() -> void:
		var sizes: Dictionary = Settings.subtitle_size_by_format.duplicate()
		sizes["%d:%d" % [Settings.projection, Settings.stereo]] = Settings.subtitle_size
		Settings.apply("subtitle_size_by_format", sizes))
	style.add_child(save_size)
	Rows.stepper(style, "Position", &"subtitle_offset", -0.4, 0.5, 0.02, {"scale": 100.0, "suffix": "%"})
	Rows.choice(style, "Colour", &"subtitle_color", PackedStringArray(["White", "Yellow", "Grey"]))
	Rows.toggle(style, "Background box", &"subtitle_box")
	vr_immersive_rows.append(Rows.stepper(style, "Distance (180 / 360)", &"subtitle_distance", 1.0, 8.0, 0.25, {"decimals": 2, "suffix": " m"}))


func _build_marks(page: VBoxContainer) -> void:
	_helpers().build_marks(self, page)


func _edit_bookmark(time: float) -> void:
	_helpers().edit_bookmark(self, time)


func _refresh_bookmark_suggestions() -> void:
	_helpers().refresh_bookmark_suggestions(self)


func _complete_bookmark_suggestion(word: String) -> void:
	_helpers().complete_bookmark_suggestion(self, word)


func set_bookmark_name_text(text: String) -> void:
	_helpers().set_bookmark_name_text(self, text)


func _save_bookmark_name() -> void:
	_helpers().save_bookmark_name(self)


func _action(text: String, icon_name: String) -> Button:
	var button := Button.new()
	button.text = text
	var tip: String = {
		"Center screen here": "Center the screen where you are looking (R)",
		"Reset picture position": "Reset picture orientation and photo pan",
		"Reset to Level": "Straighten the picture horizon",
		"Top": "Scroll to subtitle tracks",
		"Style": "Scroll to subtitle appearance settings",
		"Save size for this format": "Save subtitle size for this projection and 2D / 3D layout",
		"Add bookmark": "Bookmark current playback position (B)",
		"Clear loop": "Remove A–B loop points (Shift+L)",
		"Keyboard": "Edit bookmark name with the on-screen keyboard",
	}.get(text, "")
	if not tip.is_empty():
		Tooltips.set_text(button, tip)
	button.icon = VpxTheme.icon(icon_name, 24)
	button.focus_mode = FOCUS_NONE
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = VpxTheme.min_hit()
	action_buttons.append(button)
	return button


func _rebuild_marks() -> void:
	_helpers().rebuild_marks(self)


func _rebuild_watch_markers() -> void:
	_helpers().rebuild_watch_markers(self)


func _rebuild_chapters() -> void:
	_helpers().rebuild_chapters(self)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or PerfHelpers.viewport_disabled(self):
		return
	var bar := scroll.get_v_scroll_bar()
	if bar != null and bar.is_visible_in_tree():
		var rect := bar.get_global_rect()
		var closeness := 0.0
		if pointer_position.y >= rect.position.y and pointer_position.y <= rect.end.y:
			closeness = 1.0 - clampf((rect.position.x - pointer_position.x) / SCROLL_NEAR, 0.0, 1.0)
		if pointer_held and scroll_width > (SCROLL_THIN + SCROLL_WIDE) * 0.5:
			closeness = 1.0
		var target := lerpf(SCROLL_THIN, SCROLL_WIDE, closeness)
		var next_width := lerpf(scroll_width, target, 1.0 - exp(-SCROLL_EASE * delta))
		if absf(next_width - target) < 0.1:
			next_width = target
		_style_scroll_bar(next_width)
	spirit_level.visible = SpiritLevel.applicable(player, Settings.projection == Settings.ProjectionMode.FLAT)
	if level_button != null: level_button.visible = spirit_level.visible
	if current_tab == 5:
		_rebuild_chapters()
	if current_tab == 3 and sleep_hint != null:
		var left := player.sleep_remaining()
		sleep_hint.visible = true
		var hint_text: String
		if Settings.sleep_timer == Settings.SleepTimer.END_OF_VIDEO:
			hint_text = "Pauses at the end of this video"
		elif left > 0.0:
			hint_text = "Pauses in %s" % MediaInfo.duration_text(left)
		else:
			hint_text = "Off. Shortest time is 15 minutes, and it pauses the sound too. A black picture while the sound keeps playing is not this timer."
		if sleep_hint.text != hint_text:
			sleep_hint.text = hint_text


func _reset_button(text: String, properties: Array) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = VpxTheme.icon("reset", 24)
	button.theme_type_variation = &"Chip"
	button.focus_mode = FOCUS_NONE
	button.size_flags_horizontal = SIZE_SHRINK_END
	button.custom_minimum_size.y = VpxTheme.min_hit()
	action_buttons.append(button)
	button.pressed.connect(func() -> void: Settings.reset(PackedStringArray(properties)))
	return button


func _rebuild_tracks() -> void:
	if audio_list == null and subtitle_list == null:
		return
	_helpers().rebuild_tracks(self)


func _choose_subtitle_file() -> void:
	_open_subtitle_picker(["*.srt,*.ass,*.ssa,*.vtt,*.sub,*.smi,*.sami,*.sup; Subtitle files"])


func _choose_subtitle_archive() -> void:
	_open_subtitle_picker(["*.zip,*.rar,*.7z,*.tar,*.gz,*.bz2,*.xz; Archives"])


func _open_subtitle_picker(filters: PackedStringArray) -> void:
	if is_instance_valid(picker) and not picker.is_queued_for_deletion():
		return
	var video_path := player.current_path
	var initial_directory := video_path.get_base_dir() if not video_path.is_empty() and not video_path.contains("://") else OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if initial_directory.is_empty():
		initial_directory = PlatformPaths.home()
	picker = SubtitleFilePicker.new()
	get_parent().add_child(picker)
	picker.configure(initial_directory, filters)
	Log.info("subtitle picker opened %s" % initial_directory)
	picker.file_selected.connect(func(file_path: String) -> void:
		Log.info("subtitle picker selected %s" % file_path)
		var extension := file_path.get_extension().to_lower()
		if extension in MediaTracks.SUBTITLE_EXTENSIONS:
			subtitle_import_status.text = "Subtitle selected and remembered for this video." if player.tracks.add_external_file(file_path) else "Could not load that subtitle file"
		else:
			var result: Dictionary = player.tracks.add_archive(file_path)
			subtitle_import_status.text = result["message"] + ". First subtitle selected and remembered for this video." if result["ok"] else result["message"]
		picker.queue_free())
	picker.canceled.connect(func() -> void:
		Log.info("subtitle picker canceled")
		picker.queue_free())


func has_picker() -> bool:
	return is_instance_valid(picker) and not picker.is_queued_for_deletion()


func close_picker() -> void:
	if has_picker():
		picker.cancel()


func _scroll_to(target: Control) -> void:
	_helpers().scroll_to(self, target)


func _fill_list(list: VBoxContainer, entries: Array, selected: int, pick: Callable, empty_text: String) -> void:
	_helpers().fill_list(self, list, entries, selected, pick, empty_text)


func _sync() -> void:
	if not _has_built_page:
		if spirit_level != null:
			spirit_level.visible = SpiritLevel.applicable(player, Settings.projection == Settings.ProjectionMode.FLAT)
		return
	_helpers().sync_panel(self)
