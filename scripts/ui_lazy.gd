extends RefCounted

const Rows := preload("res://scripts/rows.gd")
const FormatDetector := preload("res://scripts/format_detector.gd")


static func lazy_collapsible(parent: Control, title: String, builder: Callable, anchor: Control = null) -> VBoxContainer:
	var rows := Rows.collapsible_section(parent, title, false)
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


static func flush_tree(root_node: Node) -> void:
	if root_node == null:
		return
	if root_node.has_meta("_lazy_page_builder"):
		flush_page(root_node)
	if root_node.has_meta("_lazy_builder"):
		flush_node(root_node)
	for child in root_node.get_children():
		flush_tree(child)


static func build_calibration(rows: VBoxContainer, ui: Control) -> void:
	var cal: Dictionary = ui.calibration_rows
	cal["equirect_fov"] = Rows.stepper(rows, "180° video field of view", &"equirect_fov", 120.0, 270.0, 5.0, {"suffix": "°", "resettable": true})
	cal["lens_k1"] = Rows.stepper(rows, "Fisheye lens curve", &"lens_k1", -0.5, 0.5, 0.01, {"decimals": 2, "resettable": true})
	cal["lens_k2"] = Rows.stepper(rows, "Fisheye lens edge", &"lens_k2", -0.5, 0.5, 0.01, {"decimals": 2, "resettable": true})
	cal["eye_roll"] = Rows.stepper(rows, "Eye tilt (fix rotated 3D)", &"eye_roll", -3.0, 3.0, 0.05, {"fast_step": 0.25, "decimals": 2, "suffix": "°", "resettable": true})
	cal["crop_top"] = Rows.stepper(rows, "Crop top", &"crop_top", 0.0, 0.45, 0.005, {"fast_step": 0.02, "scale": 100.0, "decimals": 1, "suffix": "%", "resettable": true})
	cal["crop_bottom"] = Rows.stepper(rows, "Crop bottom", &"crop_bottom", 0.0, 0.45, 0.005, {"fast_step": 0.02, "scale": 100.0, "decimals": 1, "suffix": "%", "resettable": true})
	cal["crop_left"] = Rows.stepper(rows, "Crop left", &"crop_left", 0.0, 0.45, 0.005, {"fast_step": 0.02, "scale": 100.0, "decimals": 1, "suffix": "%", "resettable": true})
	cal["crop_right"] = Rows.stepper(rows, "Crop right", &"crop_right", 0.0, 0.45, 0.005, {"fast_step": 0.02, "scale": 100.0, "decimals": 1, "suffix": "%", "resettable": true})
	Rows.toggle(rows, "Crop black bars automatically (flat videos)", &"auto_crop")
	var reset := Button.new()
	reset.text = "Reset lens & crop"
	Tooltips.set_text(reset, "Reset field of view, lens correction, eye tilt and crop for this video")
	reset.icon = VpxTheme.icon("reset", 22)
	reset.custom_minimum_size.y = VpxTheme.min_hit()
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		ui.player.clear_auto_crop()
		Settings.reset(PackedStringArray(Settings.CALIBRATION)))
	rows.add_child(reset)
	Rows.hint(rows, "Saved for this video. Field of view is for 180° videos filmed wider or narrower than 180°. Lens curve / edge straighten fisheye lenses. Eye tilt fixes 3D where one eye is rotated.")
	PerfHelpers.sync_ui_calibration(cal)


static func build_media_rename(rows: VBoxContainer, ui: Control) -> void:
	ui._get_media_rename()
	var rename_name := LineEdit.new()
	rename_name.custom_minimum_size.y = VpxTheme.row_height()
	rename_name.placeholder_text = "Proposed filename"
	rows.add_child(rename_name)
	ui.rename_name = rename_name
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", VpxTheme.gap_inner())
	rows.add_child(actions)
	var edit_name: Button = ui._action_button("Edit name", "keyboard")
	edit_name.theme_type_variation = &"Button"
	edit_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_name.pressed.connect(func() -> void:
		ui.keyboard_purpose = "rename_media"
		ui.set_meta("_rename_keyboard_path", ui.player.current_path)
		ui.keyboard.open("Edit proposed filename", ui.rename_name.text, "Keep format tags and extension"))
	actions.add_child(edit_name)
	var rename_button: Button = ui._action_button("Rename file", "format")
	rename_button.theme_type_variation = &"Button"
	rename_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Tooltips.set_text(rename_button, "Rename this local file and matching subtitle sidecars using the proposed filename")
	rename_button.pressed.connect(func() -> void:
		ui.rename_button.disabled = true
		var result: Dictionary = await ui.media_rename.rename_current(ui.rename_name.text)
		ui._refresh_rename()
		ui.rename_status.text = ("Renamed: " + result.get("name", ui.rename_name.text)) if result["ok"] else result["error"])
	actions.add_child(rename_button)
	ui.rename_button = rename_button
	var undo: Button = ui._action_button("Undo rename", "reset")
	undo.theme_type_variation = &"Button"
	undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo.pressed.connect(func() -> void:
		undo.disabled = true
		ui.rename_button.disabled = true
		var result: Dictionary = await ui.media_rename.undo()
		ui._refresh_rename()
		undo.disabled = false
		ui.rename_status.text = "Rename undone" if result["ok"] else result["error"])
	actions.add_child(undo)
	ui.rename_status = Rows.hint(rows, "")
	rename_name.text_changed.connect(ui._validate_rename_name)
	Rows.hint(rows, "Renames one local file and matching subtitle sidecars. Saved picture choices stay with the file; embedded metadata still takes precedence in other players.")
	ui.player.opened.connect(func(_path: String) -> void:
		if ui._keyboard != null and ui._keyboard.visible and ui.keyboard_purpose == "rename_media" and ui.player.current_path != str(ui.get_meta("_rename_keyboard_path", "")):
			ui._keyboard.close(false)
		ui._refresh_rename())
	Settings.changed.connect(ui._refresh_rename)
	ui._refresh_rename()


static func submit_rename_keyboard(ui: Control, text: String) -> void:
	if ui.player.current_path != str(ui.get_meta("_rename_keyboard_path", "")):
		return
	ui.rename_name.text = text
	ui._validate_rename_name(text)


static func build_view_profiles(rows: VBoxContainer, ui: Control) -> void:
	var controls = load("res://scripts/profile_controls.gd").new()
	controls.manager = true
	controls.name_requested.connect(func(renaming: bool) -> void:
		ui.keyboard_purpose = "profile_rename" if renaming else "profile_save"
		var entry: Dictionary = Settings.profiles.find_entry(Settings.profiles.active)
		ui.keyboard.open("Rename viewing profile" if renaming else "Save viewing profile", entry.get("name", "") if renaming else "", "Lying down · 3D viewing · Flat viewing"))
	rows.add_child(controls)


static func build_format_help(rows: VBoxContainer) -> void:
	for example: Array in FormatDetector.FILENAME_EXAMPLES:
		Rows.hint(rows, "%s — %s" % [example[0], example[1]])
	Rows.hint(rows, "Use spaces, underscores, dots or dashes around tags. SBS / LR = side by side; OU / TB = top and bottom. RL / BT reverse the eyes. Saved file choices override detection; explicit media metadata overrides filename tags. Untagged files keep your manual session format. A renamed download cannot restore a projection that was flattened by the source.")


static func build_settings_backup(rows: VBoxContainer, ui: Control) -> void:
	var include := CheckButton.new()
	include.text = "Include library data"
	include.custom_minimum_size.y = VpxTheme.row_height()
	Tooltips.set_text(include, "Also export or import formats, bookmarks, favourites and resume positions")
	rows.add_child(include)
	var status := Rows.hint(rows, "Library data includes formats, bookmarks, favourites and resume positions. Passwords and generated caches are excluded. Import creates a rollback backup first.")
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", VpxTheme.gap_inner())
	rows.add_child(buttons)
	for importing: bool in [false, true]:
		var button: Button = ui._action_button("Import settings" if importing else "Export settings", "folder" if importing else "download")
		button.theme_type_variation = &"Button"
		button.custom_minimum_size.y = VpxTheme.min_hit()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
		button.pressed.connect(func() -> void:
			if is_instance_valid(ui.backup_picker):
				return
			var qp_script = load("res://scripts/quick_panel.gd")
			ui.backup_picker = qp_script.SubtitleFilePicker.new()
			ui.add_child(ui.backup_picker)
			var directory := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
			if directory.is_empty():
				directory = PlatformPaths.home()
			ui.backup_picker.configure(directory, PackedStringArray(["*.cfg; VPX settings"]), "Import settings" if importing else "Export settings", "Import" if importing else "Save", not importing)
			if not importing:
				ui.backup_picker.filename_field.text = "VPX-settings.cfg"
			ui.backup_picker.file_selected.connect(func(path: String) -> void:
				if path.get_extension().to_lower() != "cfg":
					status.text = "Choose a .cfg settings file"
					ui.backup_picker.queue_free()
					return
				var backup = load("res://scripts/settings_backup.gd")
				var result: Dictionary = backup.import_settings(path, include.button_pressed) if importing else backup.export_settings(path, include.button_pressed)
				status.text = ("Settings imported. Previous settings: %s" % result["backup"] if importing else "Settings exported: " + path) if result["ok"] else result["error"]
				if importing and result["ok"]:
					ui.refresh_directory()
				ui.backup_picker.queue_free())
			ui.backup_picker.canceled.connect(ui.backup_picker.queue_free))


static func build_media_page(page: VBoxContainer, ui: Control) -> void:
	var languages = load("res://scripts/languages.gd")
	var current := Rows.section(page, "This video")
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", VpxTheme.gap_inner())
	current.add_child(buttons)
	for entry in [["Audio track", "audio", ui.QUICK_AUDIO_TAB], ["Subtitle track", "subtitles", ui.QUICK_SUBTITLE_TAB]]:
		var button := Button.new()
		button.text = entry[0]
		button.icon = VpxTheme.icon(entry[1], VpxTheme.icon_size())
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = VpxTheme.min_hit()
		var tab: int = entry[2]
		button.pressed.connect(func() -> void: ui.open_quick(tab))
		buttons.add_child(button)
	Rows.playback(page)
	Rows.hint(page, "Sleep timer shortest time is 15 minutes, and it pauses the sound too. A black picture while the sound keeps playing is not this timer.")
	var audio := Rows.section(page, "Audio")
	Rows.dropdown(audio, "Preferred audio language", &"audio_language", PackedStringArray(["File default"]) + languages.names())
	Rows.toggle(audio, "Spatial audio (surround and 360 sound follow your head)", &"spatial_audio")
	var sc: VBoxContainer = load("res://scripts/spatial_controls.gd").new()
	sc.stage_player = ui.player
	ui._spatial_controls = sc
	sc.name_requested.connect(func() -> void:
		ui.keyboard_purpose = "spatial_preset"
		ui.keyboard.open("Save spatial sound preset", "", "Name your sound preset"))
	sc.calibrate_center_requested.connect(ui.spatial_calibrate_requested.emit)
	sc.reset_center_requested.connect(ui.spatial_reset_requested.emit)
	audio.add_child(sc)
	audio.add_child(load("res://scripts/stereo_controls.gd").new())
	Rows.choice(audio, "Show speakers in 3D", &"speaker_display", PackedStringArray(["Off", "Stage", "Waves"]))
	Rows.toggle(audio, "Downmix to mono", &"audio_mono")
	Rows.toggle(audio, "Dialogue boost", &"dialogue_boost")
	Rows.choice(audio, "Loudness", &"audio_filter", PackedStringArray(["Off", "Even out", "Night mode"]))
	ui.audio_info_label = Rows.hint(audio, "")
	var visuals := Rows.section(page, "Immersive sound visuals")
	var scene_picker = load("res://scripts/visualizer_picker.gd").new()
	scene_picker.name = "SoundVisualizer"
	scene_picker.setting = &"visualizer_preset"
	scene_picker.options = PackedStringArray(Settings.VISUALIZER_PRESETS)
	scene_picker.scene_selected.connect(func() -> void: ui.player.enter_immersive_music())
	visuals.add_child(scene_picker)
	var subtitles := Rows.section(page, "Subtitles")
	Rows.choice(subtitles, "Show subtitles", &"subtitle_auto", PackedStringArray(["Forced only", "Foreign audio", "Always"]))
	Rows.dropdown(subtitles, "Subtitle language", &"subtitle_language", languages.names())
	Rows.stepper(subtitles, "Size", &"subtitle_size", 0.5, 2.5, 0.1, {"scale": 100.0, "suffix": "%"})
	var save_size_row := HBoxContainer.new()
	save_size_row.custom_minimum_size.y = VpxTheme.row_height()
	save_size_row.add_theme_constant_override("separation", VpxTheme.gap_inner())
	subtitles.add_child(save_size_row)
	var save_size_label := Label.new()
	save_size_label.text = "Save size for this format"
	save_size_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	save_size_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_size_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_size_row.add_child(save_size_label)
	var save_size_button: Button = ui._action_button("Save", "check")
	save_size_button.theme_type_variation = &"Button"
	save_size_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Tooltips.set_text(save_size_button, "Save subtitle size for this projection and 2D / 3D layout")
	save_size_button.pressed.connect(ui._save_subtitle_size_for_format)
	save_size_row.add_child(save_size_button)
	Rows.stepper(subtitles, "Position", &"subtitle_offset", -0.4, 0.5, 0.02, {"scale": 100.0, "suffix": "%"})
	Rows.choice(subtitles, "Colour", &"subtitle_color", PackedStringArray(["White", "Yellow", "Grey"]))
	Rows.toggle(subtitles, "Background box", &"subtitle_box")
	ui._add_vr_only(Rows.stepper(subtitles, "Distance in 180 / 360", &"subtitle_distance", 1.0, 8.0, 0.25, {"decimals": 2, "suffix": " m"}))
	ui._add_vr_only(Rows.stepper(subtitles, "Flat 3D depth in front of video", &"subtitle_depth", 0.0, 0.65, 0.05, {"decimals": 2, "suffix": " m"}))
	Rows.hint(subtitles, "Set Size, then choose Save size for this format. Size restores separately for each projection and 2D / 3D layout.")
	Rows.hint(page, "Subtitle files (.srt .ass .vtt .sup ...) next to the video or in a Subs folder are found automatically. Track choices and delays are remembered per video.")
	ui._refresh_audio_info()
	var vp := ui.get_parent()
	if vp != null and vp.get_parent() != null and vp.get_parent().has_method("_raw_listener_basis"):
		PerfHelpers.update_listener(vp.get_parent())


static func build_appearance(rows: VBoxContainer) -> void:
	var row: SettingRow = load("res://scripts/accent_choice.gd").new()
	row.title = "Highlight colour"
	row.setting = &"accent_color"
	rows.add_child(row)
	var custom: SettingRow = load("res://scripts/accent_custom.gd").new()
	custom.title = "Custom colour"
	custom.setting = &"accent_color"
	rows.add_child(custom)
	row.custom_row = custom
	custom.visible = row.custom_button.button_pressed
	Rows.toggle(rows, "Match accent to playing media", &"dynamic_accent")
	Rows.hint(rows, "Colour of buttons, sliders, progress bars and the controller laser. Match accent adapts the highlight colour from the playing album art or video thumbnail.")
	Rows.stepper(rows, "UI size", &"ui_size", 0.8, 1.25, 0.05, {"scale": 100.0, "suffix": "%", "resettable": true})
	Rows.stepper(rows, "Text size", &"text_size", 1.0, 1.5, 0.1, {"scale": 100.0, "suffix": "%", "resettable": true})
	Rows.hint(rows, "UI size enlarges controls on desktop and the menu in VR. Text size adjusts interface labels independently. Both are saved globally; subtitles keep their own size.")


static func refresh_source_labels(ui: Control) -> void:
	var hit := VpxTheme.min_hit()
	for i in ui.source_buttons.size():
		var named: bool = not ui.source_compact or i == Settings.library_source
		ui.source_buttons[i].text = ui.SOURCES[i][0] if named else ""
		ui.source_buttons[i].custom_minimum_size = Vector2(0.0 if named else float(hit), hit)
	var narrow: bool = ui.accessibility_size.x > 0.0 and ui.accessibility_size.x < 1100.0
	var vr := VpxTheme.is_vr()
	ui.sort_button.text = "" if ui.source_compact and narrow else ui.SORTS[clampi(Settings.library_sort, 0, ui.SORTS.size() - 1)]
	var sort_compact := hit + (28 if narrow else (126 if vr else (144 if Settings.text_size > 1.2 else 118)))
	var items := [
		[ui.sort_button, sort_compact, 180 if vr else 156, "Sort: ", ui.SORTS, Settings.library_sort],
		[ui.filter_option, hit + (54 if vr else 50), 124 if vr else 108, "Filter: ", ui.FILTERS, Settings.library_filter],
		[ui.rating_filter_option, hit + (78 if vr else 96), 128 if vr else 120, "Rating: ", ui.RATING_FILTERS, Settings.library_min_rating],
	]
	for item in items:
		if item[0] != null:
			item[0].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			item[0].custom_minimum_size = Vector2(item[1] if ui.source_compact else item[2], hit)
			Tooltips.set_text(item[0], item[3] + item[4][clampi(item[5], 0, item[4].size() - 1)])
	ui.clock_label.visible = not ui.source_compact
