extends SceneTree

var failures := 0
var checks := 0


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
	for i in n:
		await process_frame


func settled(ui: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while (ui.scan_started_msec >= 0 or is_instance_valid(ui.paths_job)) and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(4)


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	create_timer(45).timeout.connect(func() -> void: quit(2))
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	var base := ProjectSettings.globalize_path("user://user-requests-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var files: Array[String] = []
	for name in ["alpha.mp4", "beta.mp4", "gamma.mp4"]:
		var p := base.path_join(name)
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string("x")
		f.close()
		files.append(p)
	settings.last_directory = base
	settings.last_file = ""

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	var ui = main.ui
	var player = main.player
	await settled(ui)

	# --- 1. Item Ratings ---
	library.set_rating(files[0], 2)
	library.set_rating(files[1], 5)
	library.set_rating(files[2], 9) # clamps to 5
	check(library.rating(files[0]) == 2 and library.rating(files[1]) == 5 and library.rating(files[2]) == 5, "Library.set_rating stores and clamps ratings 1-5")
	library.set_rating(files[2], 0)
	check(library.rating(files[2]) == 0 and not library.ratings.has(files[2]), "Library.set_rating(0) clears rating")
	check(library.save() == OK, "Library saves ratings to disk")
	library.entries.clear()
	library.ratings.clear()
	library._load()
	library._index_ratings()
	check(library.rating(files[0]) == 2 and library.rating(files[1]) == 5, "Ratings persist and reload cleanly")

	# Sort by Highest rated
	settings.apply("library_sort", settings.LibrarySort.RATING)
	ui.refresh_directory()
	await settled(ui)
	check(ui.listing.size() == 3 and ui.listing[0] == files[1] and ui.listing[1] == files[0] and ui.listing[2] == files[2], "Highest rated sort orders 5★ before 2★ before unrated")

	# Filter by minimum rating 4★+
	settings.apply("library_min_rating", 4)
	ui.refresh_directory()
	await settled(ui)
	check(ui.listing.size() == 1 and ui.listing[0] == files[1], "Minimum rating filter 4★+ hides lower-rated and unrated items")
	var card = ui._card_for(files[1])
	check(card != null and card.rating_badge != null and card.rating_badge.visible and card.rating_badge.text == "★ 5", "MediaCard shows clickable gold rating badge")

	# Reset rating filter and test PlayerBar rating button + picker + Ctrl+1..5 shortcut
	settings.apply("library_min_rating", 0)
	settings.apply("library_sort", settings.LibrarySort.NAME)
	player.current_path = files[0]
	ui._refresh_now_playing()
	await frames()
	check(ui.rate_button != null and ui.rate_button.text == "★ 2", "PlayerBar rate button displays current media rating")
	ui.open_rating_picker(files[0], ui.rate_button.get_global_rect())
	await frames()
	check(ui.rating_popup.visible and ui.rating_popup_stars.size() == 5, "5-star rating picker popover opens")
	ui.rating_popup_stars[3].pressed.emit() # rate 4
	await frames()
	check(library.rating(files[0]) == 4 and not ui.rating_popup.visible and ui.rate_button.text == "★ 4", "Clicking star in picker updates rating and closes popup")
	var key_r3 := InputEventKey.new()
	key_r3.pressed = true
	key_r3.ctrl_pressed = true
	key_r3.keycode = KEY_3
	main.panel.visible = false
	main._unhandled_input(key_r3)
	check(library.rating(files[0]) == 3, "Ctrl+3 shortcut rates currently playing item 3 stars")
	var key_r0 := InputEventKey.new()
	key_r0.pressed = true
	key_r0.ctrl_pressed = true
	key_r0.keycode = KEY_0
	main._unhandled_input(key_r0)
	check(library.rating(files[0]) == 0 and ui.rate_button.text == "☆", "Ctrl+0 shortcut clears rating")
	main.panel.visible = true

	# --- 2. Tabs Dropdown List ---
	var tabs = ui.library_tabs
	for i in 6:
		tabs.new_tab()
	await settled(ui)
	check(tabs.views.size() == 7 and tabs.list_button.visible and tabs.list_button.text == "7", "Tabs dropdown button displays count when many tabs are open")
	check(tabs.bar.tab_close_display_policy == TabBar.CLOSE_BUTTON_SHOW_ACTIVE_ONLY, "Crowded tab bar hides inactive close buttons to save title space")
	tabs.toggle_list_popup()
	await frames()
	check(tabs.tabs_popup.visible and tabs.tabs_filter.visible and tabs.tabs_list.get_child_count() == 7, "Tabs dropdown lists all open tabs and enables quick filter")
	tabs.select(0)
	await settled(ui)
	check(tabs.active == 0, "Selecting a tab from dropdown switches active tab")
	tabs.close_popup()
	while tabs.views.size() > 1:
		tabs.close(tabs.views.size() - 1)

	# --- 3. 2D/3D Format Badge Quick Presets Picker ---
	settings.select_format(settings.ProjectionMode.FLAT, settings.Stereo.MONO)
	ui._refresh_format_badge()
	await frames()
	check(ui.format_badge.visible and ui.format_label.text == "2D", "Format badge shows current 2D mode")
	ui._toggle_format_presets_popup()
	await frames()
	check(ui.format_presets_popup.visible and ui.format_popup_buttons.size() == settings.FORMAT_PRESETS.size(), "Clicking 2D/3D badge opens video quick presets picker")
	ui.format_popup_buttons[1].pressed.emit() # 3D SBS
	await frames()
	check(settings.stereo == settings.Stereo.SIDE_BY_SIDE and ui.format_label.text == "3D SBS" and not ui.format_presets_popup.visible, "Picking a preset updates format immediately and closes popup")
	settings.select_format(settings.ProjectionMode.FLAT, settings.Stereo.MONO)

	# --- 4. VR Bottom Bar Title Width ---
	player.current_path = base.path_join("A_Very_Long_Cinematic_VR_Video_Title_That_Should_Not_Be_Truncated_To_20_Chars.mp4")
	ui._refresh_now_playing()
	if main.desktop_view != null:
		main.desktop_view.set_process(false)
	main.ui_viewport.size_2d_override = Vector2i(1554, 960)
	ui.apply_profile(true)
	await frames(4)
	check(ui.player_bar_split and ui.now_row_margin.visible, "VR mode promotes now-playing row to dedicated full-width header")
	check(ui.now_title.size.x >= 1100.0, "VR now-playing title gets full horizontal width (%.0f px)" % ui.now_title.size.x)
	main.ui_viewport.size_2d_override = Vector2i(1862, 1040)
	ui.apply_profile(false)
	await frames(4)
	check(not ui.player_bar_split and not ui.now_row_margin.visible, "Wide Desktop keeps compact two-row player bar")
	if main.desktop_view != null:
		main.desktop_view.set_process(true)

	# --- 6. Subtitle Visibility (Menu Closed & Compositor Layer Fallback) ---
	var sv = main.subtitle_view
	sv.set_process(false)
	sv.picture = Vector2(3.2, 1.8)
	sv._update_geometry()
	sv._render([{"id": 1, "text": "Menu closed test", "ass": false}])
	await frames()
	sv.osd_clearance = 0.13
	sv._update_osd_clearance(0.05)
	var h_after: float = sv.bottom_label.offset_bottom - sv.bottom_label.offset_top
	check(h_after > 10.0 and is_equal_approx(h_after, sv.bottom_label.get_combined_minimum_size().y) and sv.render_passes >= sv.RENDER_PASSES, "Subtitle OSD clearance preserves label height and schedules full render passes")
	check(sv.quad.extra_cull_margin >= 2.0, "Subtitle quad has cull margin for curved/lifted screens")
	sv.visible = true
	sv.xr_layer_unsupported = true
	check(sv.needs_3d_overlay() and not main.video_layer._wanted(), "VideoLayer yields to 3D screen if runtime lacks native subtitle overlay layer")
	sv.xr_layer_unsupported = false
	sv.visible = false
	sv.set_process(true)

	# --- 7. 2D Video Panning & Zoom Clamping ---
	settings.pan_tiled = false
	settings.apply("picture_zoom", 1.0)
	settings.pan_photo(Vector2(0.35, 0.35))
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y), "2D pan at 1.0x zoom stays clamped at (0, 0) with no black voids")
	settings.apply("picture_zoom", 2.0)
	check(is_equal_approx(settings.flat_pan_limit(false), 0.25), "Pan limit at 2.0x zoom is exact edge 0.25")
	settings.pan_photo(Vector2(0.5, -0.5))
	check(is_equal_approx(settings.photo_pan_x, 0.25) and is_equal_approx(settings.photo_pan_y, -0.25), "2D pan at 2.0x zoom clamps cleanly to video edge")
	settings.apply("picture_zoom", 1.0)
	check(is_zero_approx(settings.photo_pan_x) and is_zero_approx(settings.photo_pan_y), "Zooming back out to 1.0x smoothly re-clamps pan to exact fit")
	check(is_equal_approx(settings.flat_pan_limit(true), 0.5), "Repeating tiled photos retain full 0.5 wrap pan range")
	settings.clamp_photo_pan(false)

	# --- 8. Unified 2D Tilt & Spirit Level Shortcuts ---
	var spirit: SpiritLevel = ui.spirit_level
	check(spirit._is_desktop_flat() and spirit._axis_count() == 1, "SpiritLevel enters unified 2D Tilt mode on Desktop flat video")
	spirit._apply_axis(0, 7.5)
	check(is_equal_approx(settings.flat_rotation, 7.5), "SpiritLevel Tilt axis drives flat_rotation in flat mode")
	var key_tilt := InputEventKey.new()
	key_tilt.pressed = true
	key_tilt.ctrl_pressed = true
	key_tilt.keycode = KEY_RIGHT
	main.panel.visible = false
	main._unhandled_input(key_tilt)
	check(is_equal_approx(settings.flat_rotation, 8.5), "Ctrl+Right fine-tilts 2D video by +1° on Desktop flat")
	var key_level := InputEventKey.new()
	key_level.pressed = true
	key_level.ctrl_pressed = true
	key_level.keycode = KEY_DOWN
	main._unhandled_input(key_level)
	check(is_zero_approx(settings.flat_rotation), "Ctrl+Down levels 2D tilt back to 0°")
	settings.apply("flat_rotation", 12.0)
	main.reset_to_level()
	check(is_zero_approx(settings.flat_rotation), "Reset to Level also zeros 2D tilt")
	settings.apply("flat_rotation", 15.0)
	main.reset_picture_position()
	check(is_zero_approx(settings.flat_rotation), "Reset picture position also zeros 2D tilt")
	check("flat_rotation" in ui.PICTURE_SETTINGS and "flat_flip_h" in ui.PICTURE_SETTINGS, "Picture reset includes flat rotation and mirror settings")

	main.queue_free()
	await frames()
	print("user_requests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
