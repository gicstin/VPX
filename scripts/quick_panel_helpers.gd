extends RefCounted

const Rows := preload("res://scripts/rows.gd")
const PanoramaFiles := preload("res://scripts/panorama_files.gd")


static func rebuild_tracks(qp: Control) -> void:
	if qp.audio_list == null and qp.subtitle_list == null:
		return
	var tracks: Node = qp.player.tracks
	if qp.audio_list != null:
		var audio := []
		for track in tracks.audio_tracks:
			audio.append([tracks.audio_label(track["index"]), track["index"]])
		if not audio.is_empty():
			audio.append(["Off", -1])
		fill_list(qp, qp.audio_list, audio, tracks.audio_choice, func(value: int) -> void: tracks.select_audio(value), "No audio in this video")
	preload("res://scripts/speaker_stage_hook.gd").sync_quick_audio(qp)
	if qp.subtitle_list == null:
		return
	var query: String = qp.subtitle_query.strip_edges().to_lower()
	var subtitles := [["Off", -1]]
	for i in tracks.subtitle_tracks.size():
		var label: String = tracks.subtitle_label(i)
		if not query.is_empty() and not query in label.to_lower():
			continue
		subtitles.append([label, i])
	fill_list(qp, qp.subtitle_list, subtitles, tracks.subtitle_choice, func(value: int) -> void: tracks.select_subtitle(value), "")
	if tracks.subtitle_tracks.is_empty():
		Rows.hint(qp.subtitle_list, "No subtitles loaded. Subtitles beside the video are also found automatically.")
	elif subtitles.size() == 1 and not query.is_empty():
		Rows.hint(qp.subtitle_list, "No subtitle matches.")


static func sync_panel(qp: Control) -> void:
	var flat := Settings.projection == Settings.ProjectionMode.FLAT
	if qp.spirit_level != null:
		qp.spirit_level.visible = SpiritLevel.applicable(qp.player, flat)
		if qp.level_button != null:
			qp.level_button.visible = qp.spirit_level.visible
	var vr := VpxTheme.is_vr()
	for row in qp.flat_rows:
		row.visible = flat
	for row in qp.vr_flat_rows:
		row.visible = flat and vr and (not bool(row.get_meta("video_only", false)) or not qp.player.is_image())
	for row in qp.immersive_rows:
		row.visible = not flat
	for row in qp.vr_immersive_rows:
		row.visible = not flat and vr
	for row in qp.vr_only_rows:
		row.visible = vr
	if qp.screen_hint != null:
		qp.screen_hint.visible = not flat
	var hdr: bool = qp.player.is_image() and (bool(qp.player.image_info.get("hdr", false)) or qp.player.current_path.get_extension().to_lower() in PanoramaFiles.HDR_EXTENSIONS)
	for row in qp.hdr_rows:
		row.visible = hdr
	if qp.format_grid != null:
		qp.format_grid.columns = 3 if Settings.text_size > 1.1 else 4
	if not qp._preset_buttons.is_empty():
		var matching := Settings.matching_preset()
		for i in qp._preset_buttons.size():
			qp._preset_buttons[i].set_pressed_no_signal(i == matching)
	if qp.format_info != null:
		qp.format_info.refresh()
	if qp.format_guide != null:
		qp.format_guide.refresh()
	if qp.custom_tab != null:
		qp.custom_tab.refresh_visibility()
	preload("res://scripts/speaker_stage_hook.gd").sync_quick_audio(qp)


static func open_rename_section(ui: Control) -> void:
	ui.show_main()
	var fmt_page: Node = ui.pages.get_node("Format")
	ui.show_page(fmt_page)
	for child in fmt_page.find_children("*", "Button", true, false):
		if child is Button and (child as Button).toggle_mode and (child as Button).text.to_upper() == "RENAME FROM CURRENT FORMAT":
			(child as Button).button_pressed = true
			break


static func ensure_page(qp: Control, index: int) -> void:
	if index < 0 or index >= qp._page_built.size() or qp._page_built[index] != 0:
		return
	qp._page_built[index] = 1
	qp._page_builders[index].call(qp.pages[index])
	if index == 3 or index == 4:
		rebuild_tracks(qp)
	elif index == 5:
		rebuild_marks(qp)
	sync_panel(qp)


static func build_marks(qp: Control, page: VBoxContainer) -> void:
	var marks := Rows.section(page, "Bookmarks & loop")
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	marks.add_child(actions)
	var add: Button = qp._action("Add bookmark", "bookmark")
	add.pressed.connect(func() -> void:
		var time: float = qp.player.add_bookmark()
		if time >= 0.0:
			edit_bookmark(qp, time))
	actions.add_child(add)
	qp.loop_button = qp._action("Loop: set A", "loop")
	qp.loop_button.pressed.connect(qp.player.set_loop_point)
	actions.add_child(qp.loop_button)
	qp.loop_clear = qp._action("Clear loop", "close")
	qp.loop_clear.pressed.connect(qp.player.clear_loop)
	actions.add_child(qp.loop_clear)
	qp.bookmark_editor = VBoxContainer.new()
	qp.bookmark_editor.visible = false
	marks.add_child(qp.bookmark_editor)
	qp.bookmark_name_field = LineEdit.new()
	qp.bookmark_name_field.placeholder_text = "Bookmark name (optional)"
	qp.bookmark_name_field.max_length = VPXPlayer.BOOKMARK_NAME_MAX
	qp.bookmark_name_field.custom_minimum_size.y = qp.TRACK_HEIGHT
	qp.bookmark_name_field.text_changed.connect(func(_text: String) -> void: refresh_bookmark_suggestions(qp))
	qp.bookmark_name_field.text_submitted.connect(func(_text: String) -> void: save_bookmark_name(qp))
	qp.bookmark_editor.add_child(qp.bookmark_name_field)
	qp.bookmark_suggest_row = HFlowContainer.new()
	qp.bookmark_suggest_row.add_theme_constant_override("h_separation", 6)
	qp.bookmark_suggest_row.add_theme_constant_override("v_separation", 6)
	qp.bookmark_suggest_row.visible = false
	qp.bookmark_editor.add_child(qp.bookmark_suggest_row)
	qp.bookmark_presets = OptionButton.new()
	Tooltips.set_text(qp.bookmark_presets, "Choose a preset bookmark name")
	qp.bookmark_presets.fit_to_longest_item = false
	qp.bookmark_presets.clip_text = true
	qp.bookmark_presets.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	qp.bookmark_presets.custom_minimum_size.y = qp.TRACK_HEIGHT
	qp.bookmark_presets.item_selected.connect(func(index: int) -> void:
		if index > 0:
			qp.bookmark_name_field.text = qp.bookmark_presets.get_item_text(index)
			qp.bookmark_name_field.caret_column = qp.bookmark_name_field.text.length()
			refresh_bookmark_suggestions(qp)
			qp.bookmark_presets.select(0))
	qp.bookmark_editor.add_child(qp.bookmark_presets)
	var edit_actions := HBoxContainer.new()
	qp.bookmark_editor.add_child(edit_actions)
	var keyboard: Button = qp._action("Keyboard", "keyboard")
	keyboard.pressed.connect(func() -> void: qp.bookmark_name_requested.emit(qp.bookmark_name_field.text))
	edit_actions.add_child(keyboard)
	var save: Button = qp._action("Save name", "check")
	save.pressed.connect(func() -> void: save_bookmark_name(qp))
	edit_actions.add_child(save)
	var cancel: Button = qp._action("Cancel", "close")
	cancel.pressed.connect(func() -> void: qp.bookmark_editor.hide())
	edit_actions.add_child(cancel)
	qp.watch_marker_box = VBoxContainer.new()
	qp.watch_marker_box.add_theme_constant_override("separation", 6)
	qp.watch_marker_box.visible = false
	marks.add_child(qp.watch_marker_box)
	var watch_label := Label.new()
	watch_label.text = "Watch by marker"
	watch_label.add_theme_color_override("font_color", VpxTheme.MUTED)
	qp.watch_marker_box.add_child(watch_label)
	qp.watch_marker_row = HFlowContainer.new()
	qp.watch_marker_row.add_theme_constant_override("h_separation", 6)
	qp.watch_marker_row.add_theme_constant_override("v_separation", 6)
	qp.watch_marker_box.add_child(qp.watch_marker_row)
	qp.bookmark_list = VBoxContainer.new()
	qp.bookmark_list.add_theme_constant_override("separation", 4)
	marks.add_child(qp.bookmark_list)
	var timeline := Rows.section(page, "Timeline")
	Rows.toggle(timeline, "Scene change markers", &"scene_marks")
	Rows.hint(timeline, "Scans the video in the background once, then marks the biggest cuts under the seek bar.")
	var chapters := Rows.section(page, "Chapters")
	qp.chapter_list = VBoxContainer.new()
	qp.chapter_list.add_theme_constant_override("separation", 4)
	chapters.add_child(qp.chapter_list)


static func edit_bookmark(qp: Control, time: float) -> void:
	qp.bookmark_edit_time = time
	qp.bookmark_edit_path = qp.player.bookmark_path()
	qp.bookmark_name_field.text = qp.player.bookmark_name(time)
	qp.bookmark_name_field.caret_column = qp.bookmark_name_field.text.length()
	qp.bookmark_suggestions = qp.player.bookmark_name_history()
	qp.bookmark_suggestions.append_array(PackedStringArray(VPXPlayer.BOOKMARK_WORDS))
	qp.bookmark_presets.clear()
	qp.bookmark_presets.add_item("Suggestions & previous names")
	var seen := {}
	for title: String in qp.bookmark_suggestions:
		var key := title.to_lower()
		if title.is_empty() or seen.has(key):
			continue
		seen[key] = true
		qp.bookmark_presets.add_item(title)
	qp.bookmark_presets.disabled = qp.bookmark_presets.item_count == 1
	refresh_bookmark_suggestions(qp)
	qp.bookmark_editor.show()
	qp.bookmark_name_field.grab_focus()


static func refresh_bookmark_suggestions(qp: Control) -> void:
	if qp.bookmark_suggest_row == null:
		return
	for child in qp.bookmark_suggest_row.get_children():
		qp.bookmark_suggest_row.remove_child(child)
		child.queue_free()
	var head: String = qp.bookmark_name_field.text.substr(0, qp.bookmark_name_field.caret_column)
	var space: int = head.rfind(" ")
	var word: String = head.substr(space + 1).to_lower()
	var used := {}
	for suggestion in qp.bookmark_suggestions:
		if qp.bookmark_suggest_row.get_child_count() >= 6:
			break
		var key: String = suggestion.to_lower()
		if suggestion.is_empty() or used.has(key):
			continue
		if not word.is_empty() and not key.begins_with(word):
			continue
		if key == word:
			continue
		used[key] = true
		var chip := Button.new()
		chip.text = suggestion.left(16)
		chip.focus_mode = Control.FOCUS_NONE
		chip.custom_minimum_size.y = 34
		Tooltips.set_text(chip, "Use this name: " + suggestion)
		chip.pressed.connect(func() -> void: complete_bookmark_suggestion(qp, suggestion))
		qp.bookmark_suggest_row.add_child(chip)
	qp.bookmark_suggest_row.visible = qp.bookmark_suggest_row.get_child_count() > 0


static func complete_bookmark_suggestion(qp: Control, word: String) -> void:
	var caret: int = qp.bookmark_name_field.caret_column
	var head: String = qp.bookmark_name_field.text.substr(0, caret)
	var start: int = head.rfind(" ") + 1
	var tail: String = qp.bookmark_name_field.text.substr(caret)
	var next: String = (head.substr(0, start) + word + tail).left(VPXPlayer.BOOKMARK_NAME_MAX)
	qp.bookmark_name_field.text = next
	qp.bookmark_name_field.caret_column = mini(start + word.length(), next.length())
	refresh_bookmark_suggestions(qp)
	qp.bookmark_name_field.grab_focus()


static func set_bookmark_name_text(qp: Control, text: String) -> void:
	if qp.bookmark_editor.visible and qp.bookmark_edit_path == qp.player.bookmark_path():
		qp.bookmark_name_field.text = text.left(VPXPlayer.BOOKMARK_NAME_MAX)
		qp.bookmark_name_field.caret_column = qp.bookmark_name_field.text.length()
		refresh_bookmark_suggestions(qp)


static func save_bookmark_name(qp: Control) -> void:
	if qp.bookmark_editor.visible and qp.bookmark_edit_path == qp.player.bookmark_path():
		if qp.player.rename_bookmark(qp.bookmark_edit_time, qp.bookmark_name_field.text):
			qp.bookmark_editor.hide()


static func rebuild_marks(qp: Control) -> void:
	if qp.bookmark_list == null:
		return
	qp.bookmark_editor.hide()
	if qp.player.loop_a < 0.0:
		qp.loop_button.text = "Loop: set A"
	elif qp.player.loop_b < 0.0:
		qp.loop_button.text = "Loop: set B (A %s)" % MediaInfo.duration_text(qp.player.loop_a)
	else:
		qp.loop_button.text = "Looping %s – %s" % [MediaInfo.duration_text(qp.player.loop_a), MediaInfo.duration_text(qp.player.loop_b)]
	Tooltips.set_text(qp.loop_button, "Set loop start at current position (L)" if qp.player.loop_a < 0.0 else ("Set loop end at current position (L)" if qp.player.loop_b < 0.0 else "Start a new A–B loop at current position (L)"))
	qp.loop_clear.disabled = qp.player.loop_a < 0.0
	rebuild_watch_markers(qp)
	for child in qp.bookmark_list.get_children():
		qp.bookmark_list.remove_child(child)
		child.queue_free()
	var times: Array = qp.player.bookmarks()
	if times.is_empty():
		Rows.hint(qp.bookmark_list, "No bookmarks in this video yet.")
	for time: float in times:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		qp.bookmark_list.add_child(row)
		var jump := Button.new()
		var title: String = qp.player.bookmark_name(time)
		jump.text = "%s   %s" % [MediaInfo.duration_text(time), title if not title.is_empty() else qp.player.chapter_title(qp.player.chapter_at(time))]
		jump.clip_text = true
		jump.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		jump.tooltip_text = jump.text
		jump.icon = VpxTheme.icon("bookmark", 22)
		jump.theme_type_variation = &"Chip"
		jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
		jump.focus_mode = Control.FOCUS_NONE
		jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jump.custom_minimum_size.y = qp.TRACK_HEIGHT
		jump.pressed.connect(func() -> void: qp.player.seek_to(time))
		row.add_child(jump)
		var rename: Button = qp._header_button("Rename", "keyboard")
		rename.pressed.connect(func() -> void: edit_bookmark(qp, time))
		row.add_child(rename)
		var remove: Button = qp._header_button("", "trash")
		remove.pressed.connect(func() -> void: qp.player.remove_bookmark(time))
		row.add_child(remove)
	qp.shown_chapter = -2
	rebuild_chapters(qp)


static func rebuild_watch_markers(qp: Control) -> void:
	if qp.watch_marker_row == null:
		return
	for child in qp.watch_marker_row.get_children():
		qp.watch_marker_row.remove_child(child)
		child.queue_free()
	var names: Array = qp.player.named_marker_names()
	qp.watch_marker_box.visible = not names.is_empty()
	if names.is_empty():
		return
	var all_chip := Button.new()
	all_chip.text = "All"
	all_chip.toggle_mode = true
	all_chip.button_pressed = qp.player.marker_filter.is_empty()
	all_chip.focus_mode = Control.FOCUS_NONE
	all_chip.theme_type_variation = &"PrimaryButton" if qp.player.marker_filter.is_empty() else &"Chip"
	all_chip.custom_minimum_size.y = 36
	Tooltips.set_text(all_chip, "Play the whole video normally")
	all_chip.pressed.connect(qp.player.clear_marker_filter)
	qp.watch_marker_row.add_child(all_chip)
	for marker_name: String in names:
		var segs: Array = qp.player.marker_segments(marker_name)
		var active: bool = qp.player.marker_filter.to_lower() == marker_name.to_lower()
		var chip := Button.new()
		chip.text = "%s (%d)" % [marker_name.left(20), segs.size()]
		chip.toggle_mode = true
		chip.button_pressed = active
		chip.focus_mode = Control.FOCUS_NONE
		chip.theme_type_variation = &"PrimaryButton" if active else &"Chip"
		chip.custom_minimum_size.y = 36
		Tooltips.set_text(chip, "Play only \"%s\" marker segments" % marker_name)
		chip.pressed.connect(func() -> void:
			if qp.player.marker_filter.to_lower() == marker_name.to_lower():
				qp.player.clear_marker_filter()
			else:
				qp.player.set_marker_filter(marker_name))
		qp.watch_marker_row.add_child(chip)


static func rebuild_chapters(qp: Control) -> void:
	var current: int = qp.player.chapter_at(qp.player.stream_position)
	if current == qp.shown_chapter and qp.chapter_list.get_child_count() > 0:
		return
	qp.shown_chapter = current
	var entries := []
	for i in qp.player.chapters.size():
		entries.append(["%s   %s" % [MediaInfo.duration_text(float(qp.player.chapters[i]["start"])), qp.player.chapter_title(i)], i])
	fill_list(qp, qp.chapter_list, entries, current, func(index: int) -> void: qp.player.seek_to(float(qp.player.chapters[index]["start"])), "This video has no chapters.")


static func scroll_to(qp: Control, target: Control) -> void:
	if target == null or qp.scroll.get_child_count() == 0:
		return
	var content := qp.scroll.get_child(0) as Control
	qp.scroll.scroll_vertical = int(maxf(target.global_position.y - content.global_position.y, 0.0))


static func fill_list(_qp: Control, list: VBoxContainer, entries: Array, selected: int, pick: Callable, empty_text: String) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if entries.is_empty():
		Rows.hint(list, empty_text)
		return
	var group := ButtonGroup.new()
	for entry in entries:
		var button := Button.new()
		button.text = entry[0]
		Tooltips.set_text(button, "Select " + str(entry[0]))
		button.theme_type_variation = &"Chip"
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.custom_minimum_size.y = VpxTheme.min_hit()
		button.icon = VpxTheme.icon("check", 24) if entry[1] == selected else null
		button.set_pressed_no_signal(entry[1] == selected)
		var value: int = entry[1]
		button.pressed.connect(func() -> void: pick.call(value))
		list.add_child(button)


static func style_header(qp: Control) -> void:
	var vr := VpxTheme.is_vr()
	var r := VpxTheme.radius_sm()
	var th := 14 if vr else 7
	var tv := 6 if vr else 4
	var icon_sz := 24 if vr else 16
	if qp.tab_buttons.size() > 0:
		var row := qp.tab_buttons[0].get_parent() as HBoxContainer
		if row != null:
			row.add_theme_constant_override("separation", 4 if vr else 2)
			var header := row.get_parent().get_parent() as HFlowContainer
			if header != null:
				header.add_theme_constant_override("h_separation", 8 if vr else 4)
	for i in qp.tab_buttons.size():
		var btn: Button = qp.tab_buttons[i]
		btn.icon = VpxTheme.icon(qp.TABS[i][1], icon_sz)
		btn.add_theme_constant_override("icon_max_width", icon_sz)
		btn.add_theme_constant_override("h_separation", 8 if vr else 4)
		btn.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, r, th, tv))
		btn.add_theme_stylebox_override("hover", VpxTheme.hover(VpxTheme.HOVER if vr else VpxTheme.RAISED, r, th, tv))
		btn.add_theme_stylebox_override("pressed", VpxTheme.accent_flat(r, th, tv, &"accent"))
		btn.add_theme_stylebox_override("hover_pressed", VpxTheme.accent_flat(r, th, tv, &"hover"))
		btn.add_theme_stylebox_override("disabled", VpxTheme.flat(VpxTheme.TRANSPARENT, r, th, tv))
	for btn: Button in qp.header_buttons:
		var hit := VpxTheme.min_hit()
		if btn.name == "SettingsButton":
			btn.text = "Settings" if vr else ""
			Tooltips.set_text(btn, "" if vr else "Settings")
			btn.icon = VpxTheme.icon("system", 26 if vr else 20)
			btn.custom_minimum_size = Vector2(hit, hit)
			btn.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, r, th, tv))
			btn.add_theme_stylebox_override("hover", VpxTheme.hover(VpxTheme.RAISED, r, th, tv))
		elif btn.text == "Menu":
			btn.icon = VpxTheme.icon("library", 26 if vr else 18)
			btn.add_theme_constant_override("icon_max_width", 26 if vr else 18)
			btn.add_theme_constant_override("h_separation", 8 if vr else 4)
			btn.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, r, th, tv))
			btn.add_theme_stylebox_override("hover", VpxTheme.hover(VpxTheme.RAISED, r, th, tv))
		else:
			btn.icon = VpxTheme.icon("close", 26 if vr else 20)
			btn.custom_minimum_size = Vector2(hit, hit)
			btn.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, r, 6, tv))
			btn.add_theme_stylebox_override("hover", VpxTheme.hover(VpxTheme.RAISED, r, 6, tv))


static func mount_main_format_cards(ui: Control) -> void:
	var fmt_page := ui.pages.get_node_or_null("Format") as VBoxContainer
	if fmt_page == null:
		return
	var info: PanelContainer = preload("res://scripts/quick_panel_format_info.gd").new()
	info.setup(ui.player)
	fmt_page.add_child(info)
	fmt_page.move_child(info, 0)
	ui.set_meta("_main_format_info", info)
	var guide: PanelContainer = preload("res://scripts/format_guide_card.gd").new()
	fmt_page.add_child(guide)
	fmt_page.move_child(guide, ui.preset_grid.get_index() + 1)
	ui.set_meta("_main_format_guide", guide)
	for i in mini(ui.preset_buttons.size(), Settings.FORMAT_PRESETS.size()):
		var proj := int(Settings.FORMAT_PRESETS[i][1])
		var stereo := int(Settings.FORMAT_PRESETS[i][2])
		ui.preset_buttons[i].mouse_entered.connect(func() -> void: guide.preview_format(proj, stereo))
		ui.preset_buttons[i].mouse_exited.connect(guide.clear_preview)


static func sync_main_format_cards(ui: Control, profile_changed := false) -> void:
	var info: Variant = ui.get_meta("_main_format_info", null)
	if is_instance_valid(info):
		if profile_changed:
			info.refresh_profile()
		else:
			info.refresh()
	var guide: Variant = ui.get_meta("_main_format_guide", null)
	if is_instance_valid(guide):
		if profile_changed:
			guide.refresh_profile()
		else:
			guide.refresh()


static func build_radial_format_menu(format_icons: Array, player: VPXPlayer = null) -> Dictionary:
	var current := Settings.matching_preset()
	var items: Array = []
	for i in Settings.FORMAT_PRESETS.size():
		items.append({
			"id": "fmt:%d" % i,
			"label": str(Settings.FORMAT_PRESETS[i][0]),
			"icon": format_icons[i] if i < format_icons.size() else "projection",
			"active": current == i,
		})
	items.append({
		"id": "swap_eyes",
		"label": "Swap Eyes",
		"icon": "repeat",
		"active": Settings.swap_eyes and Settings.stereo != Settings.Stereo.MONO,
	})
	var info := preload("res://scripts/speaker_stage_hook.gd").radial_format_hint(player)
	var details := {
		"id": "open_quick_format",
		"label": "Details",
		"icon": "tune",
		"closes": true,
	}
	if bool(info.get("differs", false)):
		details["badge"] = "Guess"
	items.append(details)
	var subtitle := VPXPlayer.format_label(Settings.projection, Settings.stereo)
	if not str(info.get("suffix", "")).is_empty():
		subtitle += str(info["suffix"])
	return {"id": "format", "title": "Format", "subtitle": subtitle, "items": items}
