extends SceneTree

var failures := 0
var checks := 0
var main: Node


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)


func frames(count := 6) -> void:
	for i in count:
		await process_frame


func _key(code: Key, pressed := true, ctrl := false, shift := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	return event


func _mouse_press(pos: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = pos
	event.global_position = pos
	return event


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.resume_playback = false
	settings.auto_crop = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(15)
	await _test_recovery_non_blocking()
	await _test_handoff_and_buffering()
	await _test_mode_error_non_blocking()
	await _test_settings_search_palette()
	await _test_keyboard_floating_sheet()
	await _test_picker_soft_scrim()
	main.queue_free()
	await frames()
	print("RESULT: non_blocking_ux checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_recovery_non_blocking() -> void:
	var ui: Control = main.ui
	var rec: Control = ui.recovery
	main.panel.open()
	await frames(10)
	check(rec.mouse_filter == Control.MOUSE_FILTER_IGNORE, "PlaybackRecovery root passes clicks through")
	var has_scrim := false
	for child in rec.get_children():
		if child is ColorRect:
			has_scrim = true
	check(not has_scrim, "PlaybackRecovery has no full-screen scrim blocker")

	main.player.load_changed.emit({"path": "/videos/fast.mp4", "status": "opening", "stage": "Opening media file…", "options": {}})
	await create_timer(0.15).timeout
	check(not rec.visible and not main.osd.loading_active, "fast media open under anti-flash threshold shows no spinner")
	main.player.load_changed.emit({"path": "/videos/fast.mp4", "status": "ready", "options": {}})
	await frames()

	main.player.load_changed.emit({"path": "/videos/slow.mp4", "status": "opening", "stage": "Connecting to stream…", "options": {}})
	await create_timer(0.55).timeout
	await frames(12)
	check(rec.visible and rec.frame.size.x < ui.size.x * 0.85 and rec.frame.position.y > ui.size.y * 0.45, "slow open renders compact bottom-center toast")
	check(not ui._rail_blocked(), "loading toast does not block navigation rail")
	check(main._handle_key(_key(KEY_F, true, true, true)) and ui.settings_search.visible, "Ctrl+Shift+F works while loading toast is visible")
	main._handle_key(_key(KEY_ESCAPE))
	await frames()
	check(not ui.settings_search.visible and rec.visible, "Escape closes topmost palette before dismissing underlying loading toast")
	main._handle_key(_key(KEY_ESCAPE))
	await frames()
	check(not rec.visible and rec.status == "cancelled" and main.panel.is_open(), "Escape cancels loading toast without closing menu")

	main.player.load_changed.emit({"path": "/videos/bad.mp4", "status": "failed", "message": "Decode error.", "details": "codec failed", "kind": "decode", "options": {}})
	await frames(10)
	check(rec.visible and rec.status == "failed" and rec.retry_button.visible and rec.fix_button.visible, "failed media shows compact error banner with recovery actions")
	check(not ui._rail_blocked(), "error banner does not lock sidebar rail")
	main._handle_key(_key(KEY_ESCAPE))
	await frames()
	check(not rec.visible and main.panel.is_open(), "Escape dismisses error banner without closing menu")


func _test_handoff_and_buffering() -> void:
	var ui: Control = main.ui
	var rec: Control = ui.recovery
	main.panel.close()
	await frames(20)
	main.player.load_changed.emit({"path": "https://example.invalid/live.m3u8", "status": "buffering", "options": {}})
	await frames(8)
	check(not main.panel.is_open(), "buffering never force-opens the menu")
	check(not rec.visible and main.osd.visible and main.osd.loading_active, "buffering shows non-blocking OSD loading pill immediately")
	check(not main.osd.is_timeline_visible(), "OSD loading pill is not treated as a scrubbable timeline")

	main.panel.open()
	await frames(8)
	check(not main.osd.loading_active and rec.visible, "opening menu mid-buffer hands off from OSD pill to compact toast")
	main.panel.close()
	await frames(8)
	check(not rec.visible and main.osd.loading_active, "closing menu mid-buffer hands back to OSD pill")
	main.player.load_changed.emit({"path": "https://example.invalid/live.m3u8", "status": "ready", "options": {}})
	await frames()
	check(not main.osd.loading_active and not rec.visible, "ready clears both OSD and toast loading states")


func _test_mode_error_non_blocking() -> void:
	var dialogs_before := main.find_children("*", "AcceptDialog", true, false).size()
	main.panel.open()
	await frames(8)
	main._mode_error("VR unavailable.\nConnect headset.")
	await frames(6)
	var dialogs_after := main.find_children("*", "AcceptDialog", true, false).size()
	check(dialogs_after == dialogs_before, "_mode_error spawns no blocking AcceptDialog modal")
	check(main.ui.recovery.visible and main.ui.recovery.status == "notice", "_mode_error shows non-blocking notice banner when menu is open")
	main.ui.recovery.dismiss()
	await frames()


func _test_settings_search_palette() -> void:
	var ui: Control = main.ui
	main.panel.open()
	await frames(6)
	ui.settings_search.open(ui.pages)
	await frames(10)
	check(ui.settings_search.visible, "settings search opens")
	check(ui.settings_search.shade.color.a <= 0.5, "settings search uses soft translucent scrim")
	check(ui.settings_search.frame.position.y <= 90.0, "settings search docks near top like a command palette")
	ui.settings_search.shade.gui_input.emit(_mouse_press(Vector2(8, 8)))
	await frames()
	check(not ui.settings_search.visible, "clicking outside settings search light-dismisses it")


func _test_keyboard_floating_sheet() -> void:
	var ui: Control = main.ui
	main.panel.open()
	await frames(6)
	ui.keyboard.open("Search library", "", "Filter…", true)
	await frames(10)
	check(ui.keyboard.visible, "keyboard opens")
	check(ui.keyboard.shade.color.a <= 0.32, "live search keyboard uses ultra-light scrim so results stay visible")
	check(ui.keyboard.panel.global_position.y > ui.size.y * 0.20, "keyboard docks toward bottom leaving top workspace visible")
	var release := _mouse_press(Vector2(8, 8))
	release.pressed = false
	ui.keyboard.shade.gui_input.emit(release)
	await frames()
	check(ui.keyboard.visible, "mouse release on keyboard scrim does not dismiss keyboard")
	ui.keyboard.shade.gui_input.emit(_mouse_press(Vector2(8, 8)))
	await frames()
	check(not ui.keyboard.visible, "mouse press outside keyboard light-dismisses it")


func _test_picker_soft_scrim() -> void:
	var ui: Control = main.ui
	var picker = load("res://scripts/quick_panel.gd").SubtitleFilePicker.new()
	ui.add_child(picker)
	picker.configure(ProjectSettings.globalize_path("user://"), PackedStringArray(), "Open media", "Open")
	await frames(6)
	var backdrop := picker.get_child(0) as ColorRect
	check(backdrop != null and backdrop.color.a <= 0.5, "file picker uses soft translucent scrim")
	picker.cancel()
	picker.queue_free()
	await frames()
