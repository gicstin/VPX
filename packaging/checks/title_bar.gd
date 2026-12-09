extends SceneTree

var failures := 0
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1


func frames(count := 10) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	create_timer(45).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.prefer_desktop = true
	settings.resume_playback = false
	settings.hide_menu_on_play = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(25)

	var desktop = main.desktop_view
	var tb = desktop.title_bar
	var session = main.window_session
	var headless := DisplayServer.get_name() == "headless"

	check(main.desktop_mode and tb != null, "custom title bar attaches in desktop mode")
	check(tb.visible and tb.bar.visible, "custom title bar is visible when menu is open")
	check(tb.title_label.text == main._window_title(), "title bar mirrors window title on startup")
	check(tb.minimize_button.focus_mode == Control.FOCUS_NONE and tb.maximize_button.focus_mode == Control.FOCUS_NONE and tb.close_button.focus_mode == Control.FOCUS_NONE, "window control buttons do not steal keyboard focus")
	check(tb.resize_handles.size() == 8, "all 8 window resize handles are present")

	if not headless:
		check(root.borderless, "desktop window uses borderless chrome instead of native OS title bar")
		check(desktop.menu_rect.position.y >= tb.bar_height - 0.5, "menu sheet sits cleanly below the custom title bar")
		check(tb.frame.visible and tb.resize_handles[DisplayServer.WINDOW_EDGE_BOTTOM_RIGHT].visible, "windowed mode shows perimeter border and resize handles")

	# Dynamic title update
	var previous_path: String = main.player.current_path
	main.player.current_path = "/media/Movies/Blade Runner 2049.mkv"
	main._update_title()
	check(tb.title_label.text.begins_with("Blade Runner 2049 — VPX"), "title bar updates dynamically when media changes")

	# Accent sync
	var prev_accent: Color = settings.accent_color
	settings.apply("accent_color", Color("f09cc6"))
	await frames(2)
	check(tb.logo.modulate.r > 0.8 and tb.logo.modulate.b > 0.6, "title bar logo follows theme accent color")
	settings.apply("accent_color", prev_accent)

	# Playback overlay auto-fade check
	main.panel.close()
	var deadline := Time.get_ticks_msec() + 1500
	while main.panel.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	tb.pointer_inside = false
	desktop.idle = desktop.CURSOR_IDLE_SECONDS + 1.0
	main.player.paused = false
	for i in 60:
		tb._process(0.05)
	check(tb.bar_alpha < 0.05 and not tb.bar.visible, "title bar fades out while playing and idle")
	desktop.idle = 0.0
	for i in 30:
		tb._process(0.05)
	check(tb.bar_alpha > 0.95 and tb.bar.visible, "title bar fades back in on pointer activity")
	main.panel.open()
	await frames(5)
	main.player.current_path = previous_path
	main._update_title()

	# Maximize / restore & fullscreen & mini player round trip (native window)
	if not headless:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1024, 640))
		await frames(15)
		session.capture()
		var normal_size := DisplayServer.window_get_size()

		tb.maximize_button.pressed.emit()
		await frames(15)
		check(session.is_maximized(), "maximize button enters maximized state")
		check(str(tb.maximize_button.get_meta("title_icon")) == "window_restore", "maximize button switches to restore icon when maximized")
		check(not tb.frame.visible and not tb.resize_handles[DisplayServer.WINDOW_EDGE_RIGHT].visible, "maximized mode hides outer border and resize handles")
		check(tb.visible and tb.bar.visible, "custom title bar stays visible when maximized")

		tb.maximize_button.pressed.emit()
		await frames(15)
		check(not session.is_maximized() and DisplayServer.window_get_size() == normal_size, "restore button returns exact normal window size")
		check(str(tb.maximize_button.get_meta("title_icon")) == "window_maximize", "restore button switches back to maximize icon")
		check(tb.frame.visible and tb.resize_handles[DisplayServer.WINDOW_EDGE_RIGHT].visible, "windowed restore re-enables outer border and resize handles")

		session.toggle_fullscreen()
		await frames(15)
		check(session.is_fullscreen() and not tb.visible, "fullscreen mode hides custom title bar")
		session.toggle_fullscreen()
		await frames(15)
		check(not session.is_fullscreen() and tb.visible, "leaving fullscreen restores custom title bar")

		await desktop.mini_player.enter()
		await frames(15)
		check(desktop.mini_player.active and not tb.visible, "mini player hides full custom title bar")
		await desktop.mini_player.leave()
		await frames(15)
		check(not desktop.mini_player.active and root.borderless and tb.visible, "leaving mini player restores custom title bar")
	else:
		tb.maximize_button.pressed.emit()
		await frames(2)
		check(session.is_maximized() and str(tb.maximize_button.get_meta("title_icon")) == "window_restore", "maximize toggle updates state and icon in headless mode")
		tb.maximize_button.pressed.emit()
		await frames(2)
		check(not session.is_maximized() and str(tb.maximize_button.get_meta("title_icon")) == "window_maximize", "restore toggle resets state and icon in headless mode")

	main.queue_free()
	await frames(2)
	print("TITLE_BAR failures=%d" % failures)
	quit(1 if failures else 0)
