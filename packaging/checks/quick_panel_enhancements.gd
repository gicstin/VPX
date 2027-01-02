extends SceneTree

var checks := 0
var failures := 0
var _mem_slots := PackedStringArray()
var FormatInspector: GDScript
var QuickPanelCustom: GDScript
var FormatGuideCard: GDScript


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 3) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	FormatInspector = load("res://scripts/format_inspector.gd")
	QuickPanelCustom = load("res://scripts/quick_panel_custom.gd")
	FormatGuideCard = load("res://scripts/format_guide_card.gd")
	_check_format_inspector()
	await _check_quick_panel_features()
	print("quick_panel_enhancements: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_format_inspector() -> void:
	var s := root.get_node("Settings")
	var p_flat: int = s.ProjectionMode.FLAT
	var p_360: int = s.ProjectionMode.EQUIRECT_360
	var p_180: int = s.ProjectionMode.EQUIRECT_180
	var p_fish: int = s.ProjectionMode.FISHEYE
	var p_cube: int = s.ProjectionMode.CUBEMAP
	var st_mono: int = s.Stereo.MONO
	var st_sbs: int = s.Stereo.SIDE_BY_SIDE
	var st_ou: int = s.Stereo.OVER_UNDER
	var a_none: int = s.AlphaMask.NONE
	var a_pack: int = s.AlphaMask.PACKED_CORNERS
	var a_stack: int = s.AlphaMask.STACKED_BELOW

	var r1: Dictionary = FormatInspector.inspect("/v/movie.mp4", 16.0 / 9.0, {}, "", a_none, null, p_flat, st_mono, a_none, 180.0, false, false, false)
	check(r1["filename_label"] == "No format tags" and r1["detected_label"] == "2D" and r1["detected_reason"] == "Default (2D)" and r1["status_kind"] == "match", "plain 2D untagged")

	var r2: Dictionary = FormatInspector.inspect("/v/clip_180_SBS.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false)
	check(r2["filename_label"] == "180° SBS" and r2["detected_label"] == "180° SBS" and r2["detected_reason"] == "Filename tags" and r2["filename_tags"].has("180") and r2["filename_tags"].has("SBS"), "180_SBS detected from filename")

	var r3: Dictionary = FormatInspector.inspect("/v/clip_360_OU.mp4", 1.0, {}, "", a_none, null, p_360, st_ou, a_none, 180.0, false, false, false)
	check(r3["filename_label"] == "360° OU" and r3["detected_label"] == "360° OU" and r3["detected_reason"] == "Filename tags", "360_OU detected from filename")

	var r4: Dictionary = FormatInspector.inspect("/v/clip_FISHEYE200_SBS.mp4", 2.0, {}, "", a_none, null, p_fish, st_sbs, a_none, 200.0, false, false, false)
	check(r4["filename_label"] == "Fisheye 200° SBS" and r4["detected_label"] == "Fisheye 200° SBS" and is_equal_approx(float(r4["detected_fov"]), 200.0), "FISHEYE200_SBS preserves 200 deg FOV")

	var r5: Dictionary = FormatInspector.inspect("/v/clip_SBS.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false)
	check(r5["filename_label"] == "SBS tag only" and r5["detected_label"] == "180° SBS" and r5["detected_reason"] == "Filename + aspect ratio", "clip_SBS infers 180° from 2:1 aspect")

	var r6: Dictionary = FormatInspector.inspect("/v/clip_180.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false)
	check(r6["filename_label"] == "180° (stereo untagged)" and r6["detected_label"] == "180° SBS" and r6["detected_reason"] == "Filename + aspect ratio", "clip_180 infers SBS from 2:1 aspect")

	var r7: Dictionary = FormatInspector.inspect("/v/clip_180_360_SBS.mp4", 2.0, {}, "", a_none, null, p_flat, st_sbs, a_none, 180.0, false, false, false)
	check(r7["filename_label"] == "Conflicting tags" and bool(r7["filename_conflict"]) and r7["detected_proj"] == p_flat and r7["detected_stereo"] == st_sbs, "conflicting 180_360_SBS falls back to FLAT SBS")

	var meta := {"spherical": {"projection": "equirectangular"}, "stereo3d": {"type": "top and bottom", "inverted": false}}
	var r8: Dictionary = FormatInspector.inspect("/v/clip_180_SBS.mp4", 1.0, meta, "", a_none, null, p_360, st_ou, a_none, 180.0, false, false, false)
	check(r8["filename_label"] == "180° SBS" and r8["detected_label"] == "360° OU" and r8["detected_reason"] == "Embedded metadata", "embedded metadata overrides filename tags")

	var r9: Dictionary = FormatInspector.inspect("/v/photo.jpg", 2.0, meta, "", a_none, null, p_360, st_mono, a_none, 180.0, true, false, false)
	check(r9["detected_label"] == "360°" and r9["detected_reason"] == "2:1 panorama aspect", "image mode ignores stream metadata and detects 2:1 panorama")

	var r10: Dictionary = FormatInspector.inspect("/v/clip_180.mp4", 1.0, {}, "", a_stack, null, p_180, st_sbs, a_stack, 180.0, false, false, false)
	check(r10["detected_proj"] == p_180 and r10["detected_stereo"] == st_sbs and r10["detected_alpha"] == a_stack and r10["detected_reason"] == "Filename + aspect ratio", "STACKED_BELOW re-guesses with aspect * 2")

	var r11: Dictionary = FormatInspector.inspect("/v/untagged.mp4", 2.0, {}, "", a_pack, null, p_fish, st_sbs, a_pack, 180.0, false, false, false)
	check(r11["detected_proj"] == p_fish and r11["detected_stereo"] == st_sbs and r11["detected_alpha"] == a_pack and r11["detected_reason"] == "Alpha mask detected", "PACKED_CORNERS untagged becomes Fisheye SBS")

	var saved := {"projection": p_180, "stereo": st_sbs}
	var r12: Dictionary = FormatInspector.inspect("/v/clip_180_SBS_ALPHA.mp4", 2.0, {}, "", a_none, saved, p_180, st_sbs, a_none, 180.0, false, false, false)
	check(r12["saved_alpha"] == a_none and r12["detected_alpha"] == a_pack and r12["status_kind"] == "saved_override" and bool(r12["differs"]), "saved override missing alpha_mask defaults to NONE")

	var r13: Dictionary = FormatInspector.inspect("/v/track_180_SBS.mp3", 1.0, meta, "", a_pack, null, p_flat, st_mono, a_none, 180.0, false, false, true)
	check(r13["detected_proj"] == p_flat and r13["detected_stereo"] == st_mono and r13["detected_alpha"] == a_none and r13["detected_reason"] == "Audio only", "audio-only forces FLAT MONO NONE")

	var r14: Dictionary = FormatInspector.inspect("/v/skybox_SBS.png", 1.5, {}, "", a_none, null, p_360, st_mono, a_none, 180.0, true, true, false)
	check(r14["detected_proj"] == p_360 and r14["detected_stereo"] == st_mono and r14["detected_reason"] == "Cubemap image", "cubemap image forces 360 MONO")

	var r15: Dictionary = FormatInspector.inspect("/v/plain.mp4", 16.0 / 9.0, {}, "", a_none, null, p_cube, st_mono, a_none, 180.0, false, false, false)
	check(r15["status_kind"] == "manual_override" and bool(r15["differs"]), "manual override flagged when active differs from detected")

	var r16: Dictionary = FormatInspector.inspect("/v/clip_180_RL.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false, 0, 180.0)
	check(bool(r16["detected_swap"]) and not bool(r16["active_swap"]) and bool(r16["differs"]), "swap_eyes mismatch flags differs=true")

	var r17: Dictionary = FormatInspector.inspect("/v/clip_180_SBS.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false, 0, 150.0)
	check(bool(r17["differs"]) and is_equal_approx(float(r17["active_equirect_fov"]), 150.0), "equirect_fov mismatch flags differs=true")

	var r18: Dictionary = FormatInspector.inspect("/v/clip_Side_By_Side.mp4", 2.0, {}, "", a_none, null, p_180, st_sbs, a_none, 180.0, false, false, false)
	check(r18["filename_label"] == "SBS tag only" and r18["filename_tags"].has("SIDEBYSIDE"), "phrase Side_By_Side produces SIDEBYSIDE chip")

	var r19: Dictionary = FormatInspector.inspect("/v/clip_Half_SBS.mp4", 16.0 / 9.0, {}, "", a_none, null, p_flat, st_sbs, a_none, 180.0, false, false, false)
	check(r19["filename_tags"].has("HSBS"), "phrase Half_SBS produces HSBS chip")


func _check_quick_panel_features() -> void:
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.auto_crop = false
	settings.follow_posture = false
	var p_eac: int = settings.ProjectionMode.EAC
	_mem_slots = PackedStringArray(QuickPanelCustom.DEFAULT_SLOTS)
	var has_mem_slots := true
	QuickPanelCustom.slot_getter = func() -> Variant: return _mem_slots.duplicate() if has_mem_slots else null
	QuickPanelCustom.slot_setter = func(next: PackedStringArray) -> void:
		has_mem_slots = true
		_mem_slots = next.duplicate()

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(4)
	var player: Node = main.player
	var ui: Control = main.ui
	ui.open_quick(6)
	await frames(4)
	var qp: Control = ui.quick
	check(qp.TABS.size() == 7 and qp.TABS[6][0] == "Custom" and qp.current_tab == 6, "Custom tab exists at index 6")
	var ct: VBoxContainer = qp.custom_tab
	check(ct != null, "QuickPanelCustom built for tab 6")
	var initial_slots: PackedStringArray = QuickPanelCustom.load_slots()
	check("filename" in initial_slots and "lying_down" in initial_slots, "default custom slots include filename and lying_down")

	player.current_path = ""
	player.opened.emit("")
	await frames(2)
	check(ct._copy_btn != null and ct._copy_btn.disabled and ct._rename_btn != null and ct._rename_btn.disabled, "Copy and Rename disabled when no media open")
	player.current_path = "/tmp/sample_180_SBS.mp4"
	player.opened.emit(player.current_path)
	await frames(2)
	check(ct._filename_label != null and ct._filename_label.text == "sample_180_SBS.mp4", "custom filename slot updates live on player.opened")
	check(not ct._copy_btn.disabled and not ct._rename_btn.disabled, "Copy and Rename enabled when media open")
	check(ct._copy_btn.icon != null and ct._copy_btn.icon != VpxTheme.icon("info", 18), "Copy icon uses dedicated copy glyph not info fallback")
	ct._copy_btn.pressed.emit()
	await frames(2)
	check(ct._copy_btn.text == "Copied", "Copy press shows Copied feedback")
	var emitted_rename := [""]
	var on_ren := func(p: String) -> void: emitted_rename[0] = p
	qp.rename_requested.connect(on_ren)
	ct._rename_btn.pressed.emit()
	await frames(2)
	check(emitted_rename[0] == player.current_path and qp.current_tab == 6, "Rename emits qp.rename_requested without switching to Format tab")
	qp.rename_requested.disconnect(on_ren)
	await _check_rename_and_backup(ui, settings)

	var lying_card: Control = ct._slot_nodes.get("lying_down")
	check(lying_card != null, "lying_down slot card built")
	var sw: Node = null
	if lying_card != null:
		var found := lying_card.find_children("*", "", true, false)
		for node in found:
			if node.get_script() != null and "setting" in node and node.get("setting") == &"follow_posture":
				sw = node
				break
	check(sw != null and sw.get("setting") == &"follow_posture", "lying_down slot controls follow_posture")
	if sw != null:
		settings.apply("follow_posture", true)
		await frames(2)
		check(settings.follow_posture, "follow_posture toggles on")
		settings.apply("follow_posture", false)

	ct.toggle_customize(true)
	await frames(2)
	check(ct.drawer.visible and ct.drawer_list.get_child_count() == QuickPanelCustom.CATALOG.size(), "customize drawer lists full catalog")
	ct.add_slot("brightness")
	await frames(2)
	check("brightness" in QuickPanelCustom.load_slots() and ct._slot_nodes.has("brightness"), "add_slot adds brightness live")
	ct.move_slot("brightness", -1)
	await frames(2)
	var after_move: PackedStringArray = QuickPanelCustom.load_slots()
	check(after_move.find("brightness") == after_move.size() - 2, "move_slot reorders slot upward")
	ct.remove_slot("brightness")
	await frames(2)
	check(not ("brightness" in QuickPanelCustom.load_slots()), "remove_slot removes brightness live")
	QuickPanelCustom.reset_slots()
	ct.rebuild()
	await frames(2)
	check(QuickPanelCustom.load_slots() == PackedStringArray(QuickPanelCustom.DEFAULT_SLOTS), "reset_slots restores defaults")
	for slot_id in QuickPanelCustom.load_slots():
		ct.remove_slot(slot_id)
	await frames(2)
	check(QuickPanelCustom.load_slots().is_empty() and ct._slot_nodes.is_empty() and ct.slots_container.get_child_count() == 1, "removing last slot preserves empty custom list and shows empty card")
	VpxTheme.set_profile(false)
	ct.refresh_profile()
	var desktop_reset_h: float = ct._reset_btn.custom_minimum_size.y
	VpxTheme.set_profile(true)
	ct.refresh_profile()
	check(ct._reset_btn.custom_minimum_size.y > desktop_reset_h, "reset_btn height updates across Desktop/VR profile switch")
	QuickPanelCustom.reset_slots()
	ct.rebuild()
	await frames(2)

	qp.show_tab(2)
	await frames(4)
	check(qp.format_info != null and qp.format_info.name_badge.text == "180° SBS", "format info card shows filename badge")
	check(qp.format_guide != null and qp.format_guide.gallery_cards.size() == 12, "format guide card builds 12-format gallery")
	var guide: PanelContainer = qp.format_guide
	for i in FormatGuideCard.GUIDE_FORMATS.size():
		var spec: Dictionary = FormatGuideCard.GUIDE_FORMATS[i]
		guide.preview_format(int(spec["proj"]), int(spec["stereo"]))
		await frames(2)
		check(guide.title_label.text == str(spec["label"]) and guide.is_previewing(), "guide previews format %s" % spec["label"])
	guide.clear_preview()
	await frames(2)
	check(not guide.is_previewing(), "clear_preview returns guide to active format")
	guide.preview_format(p_eac, settings.Stereo.SIDE_BY_SIDE)
	await frames(2)
	check(guide.is_previewing() and guide.current_proj == p_eac and guide.current_stereo == settings.Stereo.SIDE_BY_SIDE, "guide previews EAC SBS split layout")
	guide.preview_format(settings.ProjectionMode.CUBEMAP, settings.Stereo.OVER_UNDER)
	await frames(2)
	check(guide.is_previewing() and guide.current_proj == settings.ProjectionMode.CUBEMAP and guide.current_stereo == settings.Stereo.OVER_UNDER, "guide previews Cubemap OU split layout")
	guide.clear_preview()
	await frames(2)
	guide.gallery_toggle.button_pressed = true
	await frames(2)
	check(guide.gallery_grid.visible, "All formats toggle reveals gallery")
	guide.gallery_cards[6].pressed.emit()
	await frames(2)
	check(settings.projection == settings.ProjectionMode.EQUIRECT_360 and settings.stereo == settings.Stereo.MONO, "clicking gallery card applies 360° Mono")

	qp.format_info.apply_button.pressed.emit()
	await frames(2)
	check(settings.projection == settings.ProjectionMode.EQUIRECT_180 and settings.stereo == settings.Stereo.SIDE_BY_SIDE, "Apply detected switches to detected 180° SBS")

	await _check_main_format_and_probe(main, ui, player, settings)
	await _check_format_hydration_and_wheel(main, ui, player, settings)

	QuickPanelCustom.slot_getter = Callable()
	QuickPanelCustom.slot_setter = Callable()
	main.queue_free()
	await frames(3)


func _check_rename_and_backup(ui: Control, settings: Node) -> void:
	var backup_script: GDScript = load("res://scripts/settings_backup.gd")
	var orig := PackedStringArray(settings.quick_custom_slots)
	settings.apply("quick_custom_slots", PackedStringArray(["filename", "lying_down", "lying_down"]))
	check(settings.quick_custom_slots == PackedStringArray(["filename", "lying_down"]), "Settings.apply sanitizes duplicate quick_custom_slots")
	check(backup_script._valid_setting("quick_custom_slots", PackedStringArray(["filename", "lying_down"])), "SettingsBackup accepts valid quick_custom_slots")
	check(not backup_script._valid_setting("quick_custom_slots", PackedStringArray(["filename", "filename"])), "SettingsBackup rejects duplicate quick_custom_slots")
	check(not backup_script._valid_setting("quick_custom_slots", PackedStringArray(["bogus_slot"])), "SettingsBackup rejects unknown quick_custom_slots")
	settings.apply("quick_custom_slots", orig)
	var qp: Control = ui._get_quick()
	qp.rename_requested.emit("/tmp/sample_180_SBS.mp4")
	await frames(2)
	var fmt_page: Node = ui.pages.get_node("Format")
	var rename_expanded := false
	for child in fmt_page.find_children("*", "Button", true, false):
		if child is Button and (child as Button).toggle_mode and (child as Button).text.to_upper() == "RENAME FROM CURRENT FORMAT":
			rename_expanded = (child as Button).button_pressed
			break
	check(fmt_page.visible and rename_expanded, "Rename signal opens Settings Format page and expands rename section")
	ui.open_quick(6)
	await frames(2)


func _check_main_format_and_probe(main: Node, ui: Control, player: Node, settings: Node) -> void:
	var fmt_page: Node = ui.pages.get_node("Format")
	var main_info: PanelContainer = ui.get_meta("_main_format_info", null)
	var main_guide: PanelContainer = ui.get_meta("_main_format_guide", null)
	check(main_info != null and fmt_page.get_child(0) == main_info, "Main Format page mounts FormatInfo at index 0")
	check(main_guide != null and main_guide.get_index() == ui.preset_grid.get_index() + 1, "Main Format page mounts FormatGuide right after PresetGrid")

	ui.show_main()
	ui.show_page(fmt_page)
	await frames(3)
	player.current_path = "/tmp/main_360_OU.mp4"
	player.detected_content_format = {}
	player.opened.emit(player.current_path)
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	await frames(3)
	check(main_info.file_label.text == "main_360_OU.mp4" and main_info.detected_badge.text == "360° OU", "Main FormatInfo updates on opened and Settings.changed")
	check(not main_info.apply_button.disabled, "Main FormatInfo enables Apply detected on manual override")
	main_info.apply_button.pressed.emit()
	await frames(2)
	check(settings.projection == settings.ProjectionMode.EQUIRECT_360 and settings.stereo == settings.Stereo.OVER_UNDER, "Main FormatInfo Apply detected restores 360° OU")

	var preview_btn: Button = ui.preset_buttons[3]
	preview_btn.mouse_entered.emit()
	await frames(2)
	check(main_guide.is_previewing(), "Main FormatGuide previews on preset button hover")
	preview_btn.mouse_exited.emit()
	await frames(2)
	check(not main_guide.is_previewing(), "Main FormatGuide clears preview on mouse_exited")
	VpxTheme.set_profile(false)
	ui.refresh_profile()
	var desktop_h: float = main_info.apply_button.custom_minimum_size.y
	VpxTheme.set_profile(true)
	ui.refresh_profile()
	check(main_info.apply_button.custom_minimum_size.y > desktop_h, "Main FormatInfo responds to ui.refresh_profile")

	var marks_menu: Dictionary = main._build_radial_menu("marks")
	var quick_label := ""
	for item in marks_menu.get("items", []):
		if str(item.get("id", "")) == "open_quick":
			quick_label = str(item.get("label", ""))
	check(quick_label == "Quick Panel", "Quick Wheel marks submenu labels open_quick as Quick Panel (got %s)" % quick_label)

	var probe_script: GDScript = load("res://scripts/content_format_probe.gd")
	var library := root.get_node("Library")
	var orig_auto: bool = settings.auto_detect
	var verdict := {
		"projection": settings.ProjectionMode.EQUIRECT_180,
		"stereo": settings.Stereo.SIDE_BY_SIDE,
		"swap_eyes": false,
		"fisheye_fov": 180.0,
		"equirect_fov": 180.0,
		"alpha_mask": settings.AlphaMask.NONE,
		"confidence": 0.95,
		"reason": "Picture geometry",
	}

	settings.auto_detect = false
	player.current_path = "/tmp/manual_override.mp4"
	player.detected_content_format = {"projection": 0, "stereo": 0, "reason": "Analyzing picture…"}
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	await frames(2)
	probe_script.apply_verdict(player, player.open_serial, player.current_path, verdict)
	await frames(2)
	check(player.detected_content_format.get("reason", "") == "Picture geometry" and main_info.detected_badge.text == "180° SBS" and not main_info.apply_button.disabled, "apply_verdict updates detected format when auto_detect is false")

	settings.auto_detect = true
	player.current_path = "/tmp/saved_override.mp4"
	library.set_pref(player.current_path, "format", {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO})
	player.detected_content_format = {"projection": 0, "stereo": 0, "reason": "Analyzing picture…"}
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	await frames(2)
	probe_script.apply_verdict(player, player.open_serial, player.current_path, verdict)
	await frames(2)
	check(player.detected_content_format.get("reason", "") == "Picture geometry" and main_info.detected_badge.text == "180° SBS" and not main_info.apply_button.disabled, "apply_verdict updates detected format when saved override exists")
	library.erase_pref(player.current_path, "format")

	var probe_node: Node = main.screen.probe
	settings.auto_detect = true
	player.current_path = "/tmp/clip_180_SBS.mp4"
	probe_script.apply_initial(player, player.current_path)
	settings.auto_detect = false
	probe_node.tick(0.016, true)
	await frames(2)
	check(player.detected_content_format.is_empty() and main_info.detected_badge.text == "180° SBS" and main_info.reason_label.text != "Analyzing picture…", "probe.tick clears placeholder verdict when auto_detect disabled")

	settings.auto_detect = true
	player.current_path = "/tmp/saved_clip_180_SBS.mp4"
	probe_script.apply_initial(player, player.current_path)
	library.set_pref(player.current_path, "format", {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO})
	probe_node.tick(0.016, true)
	await frames(2)
	check(player.detected_content_format.is_empty() and main_info.detected_badge.text == "180° SBS" and main_info.reason_label.text != "Analyzing picture…", "probe.tick clears placeholder verdict when saved override exists")
	library.erase_pref(player.current_path, "format")
	settings.auto_detect = orig_auto

	var orig_serial: int = probe_node._active_serial
	var orig_path: String = probe_node._active_path
	var orig_task: int = probe_node._worker_task
	var orig_busy: bool = probe_node._live_busy
	probe_node._active_serial = 99
	probe_node._active_path = "/tmp/active_media.mp4"
	probe_node._worker_task = 123456
	probe_node._live_busy = true
	probe_node._finish_local_worker(98, "/tmp/old_media.mp4", "", verdict)
	probe_node._finish_live_analysis(98, "/tmp/old_media.mp4", {}, verdict)
	probe_node._on_live_bytes(PackedByteArray(), false, Vector2i(4, 4), 1.0, 98, "/tmp/old_media.mp4")
	check(probe_node._worker_task == 123456 and probe_node._live_busy, "stale probe callbacks leave active worker_task and live_busy intact")
	probe_node._active_serial = orig_serial
	probe_node._active_path = orig_path
	probe_node._worker_task = orig_task
	probe_node._live_busy = orig_busy


func _check_format_hydration_and_wheel(main: Node, ui: Control, player: Node, settings: Node) -> void:
	var scanner: GDScript = load("res://scripts/file_format_scanner.gd")
	var library := root.get_node("Library")
	var main_info: PanelContainer = ui.get_meta("_main_format_info", null)
	var orig_auto: bool = settings.auto_detect
	var tmp_dir := OS.get_data_dir().path_join("hydration_test")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var cached_path := tmp_dir.path_join("untagged_clip.mp4")
	var fh := FileAccess.open(cached_path, FileAccess.WRITE)
	fh.store_string("format hydration test payload")
	fh.close()
	var fp: String = scanner.fingerprint(cached_path)
	var cached_verdict := {
		"projection": settings.ProjectionMode.EQUIRECT_180,
		"stereo": settings.Stereo.SIDE_BY_SIDE,
		"swap_eyes": false,
		"fisheye_fov": 180.0,
		"equirect_fov": 180.0,
		"alpha_mask": settings.AlphaMask.NONE,
		"confidence": 0.96,
		"reason": "Picture geometry",
		"informative_frames": 2,
	}
	scanner.put_cached(fp, cached_verdict)

	ui.show_main()
	ui.show_page(ui.pages.get_node("Format"))
	await frames(2)
	settings.auto_detect = true
	player.current_path = cached_path
	player.detected_content_format = {}
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	library.set_pref(cached_path, "format", {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO})
	player.detect_format(cached_path, false)
	await frames(2)
	check(settings.projection == settings.ProjectionMode.FLAT and settings.stereo == settings.Stereo.MONO and not player.probe_wanted, "detect_format(false) keeps saved override settings and skips live probe")
	check(int(player.detected_content_format.get("projection", -1)) == settings.ProjectionMode.EQUIRECT_180 and main_info.detected_badge.text == "180° SBS" and not main_info.apply_button.disabled, "saved override hydrates cached content verdict in FormatInfo")
	library.erase_pref(cached_path, "format")

	settings.auto_detect = false
	player.detected_content_format = {}
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	player.detect_format(cached_path, false)
	await frames(2)
	check(settings.projection == settings.ProjectionMode.FLAT and not player.probe_wanted and main_info.detected_badge.text == "180° SBS" and not main_info.apply_button.disabled, "auto_detect=false hydrates cached content verdict without changing Settings")

	var uncached_path := tmp_dir.path_join("uncached_360_OU.mp4")
	player.current_path = uncached_path
	player.detected_content_format = {}
	player.detect_format(uncached_path, false)
	await frames(2)
	check(not player.probe_wanted and player.detected_content_format.is_empty() and main_info.detected_badge.text == "360° OU" and main_info.reason_label.text != "Analyzing picture…", "uncached detect_format(false) falls back cleanly without Analyzing picture")

	var photo_over_music: Dictionary = FormatInspector.inspect(tmp_dir.path_join("music_bg.png"), 2.0, {"audio_only": true}, "", 0, null, 1, 0, 0, 180.0, true, false, true, 0, 180.0, {})
	check(str(photo_over_music["detected_reason"]) != "Audio only" and int(photo_over_music["detected_proj"]) == settings.ProjectionMode.EQUIRECT_360, "photo over music is not treated as audio-only")

	player.detected_content_format = {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO, "reason": "Analyzing picture…"}
	settings.apply("projection", settings.ProjectionMode.EQUIRECT_180)
	main_info.refresh()
	await frames(2)
	check(main_info.apply_button.disabled, "Analyzing picture disables Apply detected button")

	player.detected_content_format = {"projection": settings.ProjectionMode.EQUIRECT_180, "stereo": settings.Stereo.SIDE_BY_SIDE, "reason": "Picture geometry"}
	var img_path := tmp_dir.path_join("music_bg.png")
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLUE)
	img.save_png(img_path)
	player.panorama_cache.open_image(player, img_path, true, {})
	check(player.detected_content_format.is_empty(), "open_image with keep_music clears stale detected_content_format")
	player.panorama_cache.discard_loader(player)
	player.music_path = ""
	player.loading_path = ""
	settings.auto_detect = orig_auto

	var fmt_menu: Dictionary = main._build_radial_menu("format")
	var fmt_items: Array = fmt_menu.get("items", [])
	var details_item := {}
	for item in fmt_items:
		if str(item.get("id", "")) == "open_quick_format":
			details_item = item
	check(fmt_items.size() == settings.FORMAT_PRESETS.size() + 2 and str(details_item.get("label", "")) == "Details" and bool(details_item.get("closes", false)), "Quick Wheel Format submenu includes Details slice closing wheel")
	main._run_radial_action("open_quick_format")
	await frames(2)
	check(ui.quick.visible and ui.quick.current_tab == ui.QUICK_FORMAT_TAB, "Quick Wheel Format Details action opens Quick Panel Format tab (visible=%s tab=%d panel=%s)" % [ui.quick.visible, ui.quick.current_tab, main.panel.visible])
