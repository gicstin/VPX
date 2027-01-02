extends RefCounted

const Rows := preload("res://scripts/rows.gd")
const QuickPanelFormatInfo := preload("res://scripts/quick_panel_format_info.gd")
const FormatGuideCard := preload("res://scripts/format_guide_card.gd")

const FORMAT_PRESET_ICONS := [
	"fmt_2d_flat", "fmt_3d_sbs", "fmt_3d_ou",
	"fmt_180_sbs", "fmt_180_ou", "fmt_180_mono",
	"fmt_360_mono", "fmt_360_sbs", "fmt_360_ou",
	"fmt_fisheye_sbs", "fmt_360_eac", "fmt_360_cube",
]


static func build_format(qp: Control, page: VBoxContainer) -> void:
	qp.format_info = QuickPanelFormatInfo.new()
	qp.format_info.setup(qp.player)
	page.add_child(qp.format_info)
	var rows := Rows.section(page, "Format")
	qp.format_grid = GridContainer.new()
	qp.format_grid.columns = 3 if Settings.text_size > 1.1 else 4
	qp.format_grid.add_theme_constant_override("h_separation", 8)
	qp.format_grid.add_theme_constant_override("v_separation", 8)
	rows.add_child(qp.format_grid)
	var icon_sz := 22 if VpxTheme.is_vr() else 18
	var preset_group := ButtonGroup.new()
	qp.format_guide = FormatGuideCard.new()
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
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = VpxTheme.min_hit()
		var proj := int(Settings.FORMAT_PRESETS[i][1])
		var stereo := int(Settings.FORMAT_PRESETS[i][2])
		button.pressed.connect(func() -> void:
			Settings.select_format(proj, stereo))
		button.mouse_entered.connect(func() -> void:
			if qp.format_guide != null:
				qp.format_guide.preview_format(proj, stereo))
		button.mouse_exited.connect(func() -> void:
			if qp.format_guide != null:
				qp.format_guide.clear_preview())
		qp.format_grid.add_child(button)
		qp._preset_buttons.append(button)
	page.add_child(qp.format_guide)
	Rows.toggle(rows, "Swap eyes", &"swap_eyes")
	Rows.toggle(rows, "Auto-detect format", &"auto_detect")
	Rows.view_adjust(page)


static func build_subtitles(qp: Control, page: VBoxContainer) -> void:
	var tracks := Rows.section(page, "Subtitle track")
	var import_buttons := HFlowContainer.new()
	import_buttons.add_theme_constant_override("h_separation", 8)
	import_buttons.add_theme_constant_override("v_separation", 8)
	tracks.add_child(import_buttons)
	var add_file: Button = qp._action("Choose subtitle file", "subtitles")
	add_file.pressed.connect(qp._choose_subtitle_file)
	import_buttons.add_child(add_file)
	var add_archive: Button = qp._action("Choose ZIP / RAR / 7z archive", "folder")
	add_archive.pressed.connect(qp._choose_subtitle_archive)
	import_buttons.add_child(add_archive)
	qp.subtitle_import_status = Rows.hint(tracks, "Choose a file or archive from any location. Imported subtitles and your selection are remembered for this video.")
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	tracks.add_child(filter_row)
	var filter := LineEdit.new()
	filter.placeholder_text = "Search languages"
	filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filter.custom_minimum_size.y = qp.TAB_HEIGHT
	filter.text_changed.connect(func(text: String) -> void:
		qp.subtitle_query = text
		qp._rebuild_tracks())
	filter_row.add_child(filter)
	var jump_top: Button = qp._action("Top", "up")
	jump_top.size_flags_horizontal = Control.SIZE_SHRINK_END
	jump_top.pressed.connect(func() -> void: qp.scroll.scroll_vertical = 0)
	filter_row.add_child(jump_top)
	var jump_style: Button = qp._action("Style", "subtitles")
	jump_style.size_flags_horizontal = Control.SIZE_SHRINK_END
	jump_style.pressed.connect(func() -> void: qp._scroll_to(qp.subtitle_settings))
	filter_row.add_child(jump_style)
	qp.subtitle_list = VBoxContainer.new()
	qp.subtitle_list.add_theme_constant_override("separation", 4)
	tracks.add_child(qp.subtitle_list)
	var timing := Rows.section(page, "Timing")
	qp.subtitle_settings = timing.get_parent()
	Rows.stepper(timing, "Subtitle delay", &"subtitle_delay", -30.0, 30.0, 0.1, {"fast_step": 1.0, "decimals": 1, "suffix": " s", "resettable": true})
	var style := Rows.section(page, "Style")
	Rows.stepper(style, "Size", &"subtitle_size", 0.5, 2.5, 0.1, {"scale": 100.0, "suffix": "%"})
	var save_size: Button = qp._action("Save size for this format", "check")
	save_size.pressed.connect(func() -> void:
		var sizes: Dictionary = Settings.subtitle_size_by_format.duplicate()
		sizes["%d:%d" % [Settings.projection, Settings.stereo]] = Settings.subtitle_size
		Settings.apply("subtitle_size_by_format", sizes))
	style.add_child(save_size)
	Rows.stepper(style, "Position", &"subtitle_offset", -0.4, 0.5, 0.02, {"scale": 100.0, "suffix": "%"})
	Rows.choice(style, "Colour", &"subtitle_color", PackedStringArray(["White", "Yellow", "Grey"]))
	Rows.toggle(style, "Background box", &"subtitle_box")
	qp.vr_immersive_rows.append(Rows.stepper(style, "Distance (180 / 360)", &"subtitle_distance", 1.0, 8.0, 0.25, {"decimals": 2, "suffix": " m"}))
