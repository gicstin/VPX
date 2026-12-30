extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	var settings := root.get_node("Settings")
	settings.prefer_desktop = true
	settings.last_file = ""
	settings.hide_menu_on_play = false
	settings.music_visualizer = false
	settings.immersive_music_visualizer = false
	_check_disc_image()
	_check_settings_format_restore(settings)
	_check_scene_and_static_helpers()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for _i in 20:
		await process_frame
	_check_main_shortcuts_and_args(main, settings)
	_check_vr_grab_helpers(main)
	_check_player_guards(main, settings)
	_check_ui_and_recovery(main, settings)
	_check_mini_player_helpers(main, settings)
	main.queue_free()
	await process_frame
	await process_frame
	print("micro_fixes_w5: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_disc_image() -> void:
	var disc_script: Script = load("res://scripts/disc_image.gd")
	check(disc_script != null, "disc_image compiles without static autoload error")
	if disc_script == null:
		return
	var node: Node = disc_script.new()
	check(node.has_method("inspect") and node.has_method("cancel") and node.has_method("mount"), "disc_image exposes inspect/cancel/mount")
	node.free()


func _check_settings_format_restore(settings: Node) -> void:
	var prev_path: String = settings.format_path
	var prev_fov: float = settings.equirect_fov
	var tmp := "user://w5_fmt_test.mp4"
	settings.format_path = tmp
	settings.equirect_fov = 215.0
	settings.remember_format()
	settings.equirect_fov = 180.0
	var ok: bool = settings.restore_format(tmp)
	check(ok and is_equal_approx(settings.equirect_fov, 215.0), "settings restore_format restores equirect_fov")
	settings.format_path = prev_path
	settings.equirect_fov = prev_fov


func _check_scene_and_static_helpers() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var inst: Node = packed.instantiate()
	var vp: SubViewport = inst.get_node_or_null("UIViewport")
	check(vp != null and vp.size == Vector2i(2330, 1440), "main.tscn UIViewport uses even width 2330x1440")
	var panel: Node = inst.get_node_or_null("Panel")
	check(panel != null and panel.get_node_or_null("Area") == null, "main.tscn removed dead Panel/Area")
	inst.free()
	var mini_ui = load("res://scripts/mini_player_ui.gd")
	check(mini_ui != null and mini_ui.has_method("disconnect_window") and mini_ui.has_method("sync_subtitle_menu"), "mini_player_ui exposes cleanup and subtitle sync helpers")
	var mini_style = load("res://scripts/mini_player_style.gd")
	check(mini_style != null and mini_style.has_method("sync_subtitle_option"), "mini_player_style exposes sync_subtitle_option")
	var cache = load("res://scripts/panorama_cache.gd")
	var cache_inst: RefCounted = cache.new()
	check(cache != null and cache.has_method("stop_stream") and cache.has_method("reset_stream_state") and cache_inst.has_method("abort_all"), "panorama_cache exposes stream reset and abort helpers")
	var grab = load("res://scripts/vr_flat_grab.gd")
	check(grab != null and grab.has_method("clear_panel_grab") and grab.has_method("cancel_picture_motion") and grab.has_method("on_panel_resize_started"), "vr_flat_grab exposes extracted panel grab helpers")


func _check_main_shortcuts_and_args(main: Node, settings: Node) -> void:
	check(typeof(main._parse_arguments()) == TYPE_BOOL, "main._parse_arguments returns bool")
	check(main.get("_music_visualizer") == null, "main skips eager music_visualizer creation when disabled and idle")
	var prev_muted: bool = settings.muted
	var prev_shuffle: bool = settings.shuffle
	var prev_loop_a: float = main.player.loop_a
	main.panel.visible = false
	for key in [KEY_M, KEY_S, KEY_L]:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.ctrl_pressed = true
		ev.keycode = key
		main._handle_key(ev)
	check(settings.muted == prev_muted and settings.shuffle == prev_shuffle and main.player.loop_a == prev_loop_a, "main bare shortcuts ignore Ctrl combos")


func _check_vr_grab_helpers(main: Node) -> void:
	var grab = load("res://scripts/vr_flat_grab.gd")
	var ctrl_a: XRController3D = main.get_node("Origin/Left")
	var ctrl_b: XRController3D = main.get_node("Origin/Right")
	var called := [0]
	var prev_music_panel: Node = main.music_panel
	main.music_panel = null
	main.panel_grabbed = true
	main.grab_controller = ctrl_a
	main.panel_two_hand_controller = ctrl_b
	main.panel_stick_resizing = false
	var on_changed := func() -> void: called[0] += 1
	var settings := root.get_node("Settings")
	settings.changed.connect(on_changed)
	grab.clear_panel_grab(main)
	settings.changed.disconnect(on_changed)
	check(main.panel_two_hand_controller == null and not main.panel_grabbed and called[0] >= 1, "clear_panel_grab commits settings after two-hand resize")
	main.panel.open()
	main.panel_resize_controller = null
	main.panel_grabbed = false
	main.grab_controller = ctrl_a
	main.drag_active = true
	main.grab_rotation.active = true
	main.grab_free = true
	grab.on_panel_resize_started(main, 1, Vector3.ZERO, ctrl_b)
	check(main.grab_controller == null and not main.drag_active and not main.grab_rotation.active and not main.grab_free, "on_panel_resize_started clears picture grab flags")
	grab.cancel_panel_resize(main)
	main.panel.visible = false
	main.music_panel = prev_music_panel


func _check_player_guards(main: Node, settings: Node) -> void:
	var player: Node = main.player
	var prev_path: String = player.current_path
	var prev_music: String = player.music_path
	player.current_path = "https://example.invalid/live.m3u8"
	player.music_path = ""
	player.set_loop_point()
	check(player.loop_a < 0.0, "player rejects set_loop_point on non-seekable stream")
	player.chapters = [{"time": 1.0, "title": "Ch"}]
	player.frame_info = {"codec": "h264"}
	player.stream_metadata = {"title": "meta"}
	player.video_fps = 24.0
	player.hardware_decoding = true
	player.probe_wanted = true
	settings.format_path = player.current_path
	player.image = null
	var prev_status: String = str(player.load_state.get("status", ""))
	player.load_state["status"] = "opening"
	player.load_state["path"] = player.current_path
	player.cancel_open()
	check(player.load_state.get("status") == "cancelled", "player.cancel_open transitions opening state to cancelled")
	player.load_state["status"] = prev_status
	var cache = load("res://scripts/panorama_cache.gd")
	player.chapters = [{"time": 2.0, "title": "Old"}]
	player.frame_info = {"codec": "h264"}
	player.stream_metadata = {"title": "meta"}
	player.video_fps = 24.0
	player.loop_a = 1.0
	player.loop_b = 5.0
	player.hardware_decoding = true
	player.probe_wanted = true
	player.source_title = "KeepTitle"
	cache.stop_stream(player, false)
	check(player.source_title == "KeepTitle", "panorama_cache.stop_stream preserves title when clear_title is false")
	cache.stop_stream(player)
	check(player.source_title == "" and player.chapters.is_empty() and player.frame_info.is_empty() and player.stream_metadata.is_empty() and player.video_fps == 0.0 and player.loop_a < 0.0 and not player.hardware_decoding and not player.probe_wanted, "panorama_cache.stop_stream clears source_title and stream metadata/chapters/loop/hw")
	player.current_path = prev_path
	player.music_path = prev_music
	settings.format_path = ""
	player.clear_marker_filter()


func _check_ui_and_recovery(main: Node, _settings: Node) -> void:
	var ui: Control = main.ui
	var cover_path := "/tmp/w5_cover_test"
	var sample := {"texture": null, "w": 64}
	ui.folder_covers[cover_path] = sample
	ui._on_cover_found(cover_path, {})
	check(ui.folder_covers.get(cover_path, {}) == sample, "ui._on_cover_found keeps non-empty cover on empty result")
	ui.folder_covers.erase(cover_path)
	var dup_count := 0
	for row in ui.CHEAT_SHEET:
		if row[0] == "Ctrl + ◀ ▶":
			dup_count += 1
	check(dup_count == 1, "ui.CHEAT_SHEET has single Ctrl+Left/Right row (got %d)" % dup_count)
	var rec: Node = ui.recovery
	check(rec != null and rec.has_method("cancel_disc"), "PlaybackRecovery exposes non-recursive cancel_disc")
	if rec != null:
		var fake_job: Node = load("res://scripts/disc_image.gd").new()
		ui.disc_job = fake_job
		rec.request_mode = "disc"
		rec.status = "opening"
		rec._opened_menu = true
		ui.cancel_disc_open()
		check(rec.status == "cancelled" and not rec._opened_menu and not rec.visible, "ui.cancel_disc_open routes cleanly through cancel_disc")
		fake_job.free()
	var prev_music: String = main.player.music_path
	var prev_playlist: PackedStringArray = ui.music_playlist.duplicate()
	var prev_music_idx: Dictionary = ui.music_playlist_index.duplicate()
	main.player.music_path = "/tmp/active_song.mp3"
	ui.music_playlist = PackedStringArray(["/tmp/active_song.mp3"])
	ui.music_playlist_index = {"/tmp/active_song.mp3": 0}
	ui._on_scan_finished({"kind": "playlist", "audio_only": true, "path": "/tmp/stale_dir/old.mp3", "files": PackedStringArray(["/tmp/stale_dir/old.mp3"]), "index": {"/tmp/stale_dir/old.mp3": 0}, "shuffle": ui.music_shuffle})
	check(ui.music_playlist.size() == 1 and ui.music_playlist[0] == "/tmp/active_song.mp3", "ui._on_scan_finished ignores stale audio_only scan even when music_playlist_index holds song")
	var prev_curr: String = main.player.current_path
	var prev_vid_pl: PackedStringArray = ui.playlist.duplicate()
	main.player.music_path = ""
	main.player.current_path = "/tmp/active_video.mp4"
	ui.playlist = PackedStringArray(["/tmp/active_video.mp4"])
	ui._on_scan_finished({"kind": "playlist", "audio_only": true, "path": "/tmp/stale_dir/old.mp3", "files": PackedStringArray(["/tmp/stale_dir/old.mp3"]), "index": {"/tmp/stale_dir/old.mp3": 0}, "shuffle": ui.music_shuffle})
	check(ui.playlist.size() == 1 and ui.playlist[0] == "/tmp/active_video.mp4" and ui.music_playlist.size() == 1 and ui.music_playlist[0] == "/tmp/active_song.mp3", "ui._on_scan_finished ignores stale audio_only scan during active video")
	main.player.current_path = prev_curr
	ui.playlist = prev_vid_pl
	main.player.music_path = prev_music
	ui.music_playlist = prev_playlist
	ui.music_playlist_index = prev_music_idx
	ui.playlist_index = {}


func _check_mini_player_helpers(main: Node, _settings: Node) -> void:
	var vis: Node = main.music_visualizer
	check(vis != null and "mini_oscilloscope" in vis, "music_visualizer exposes independent mini_oscilloscope flag")
	var mini_ui = load("res://scripts/mini_player_ui.gd")
	var mp: Control = main.desktop_view.mini_player
	mp.seeking = true
	mp._seek_canceled = false
	mini_ui.cancel_drag(mp)
	check(not mp.seeking and mp._seek_canceled, "mini_player_ui.cancel_drag arms _seek_canceled when seeking")
	mp._seek_canceled = false
	mp.suspended = true
	vis.mini_active = true
	vis.mini_enabled = true
	vis.mini_oscilloscope = true
	mini_ui.suspend_visuals(mp, false)
	check(not vis.mini_active and not vis.mini_enabled and not vis.mini_oscilloscope, "mini_player_ui.suspend_visuals clears mini flags on exit")
	check(mini_ui.has_method("close_menus_releasing_focus"), "mini_player_ui exposes close_menus_releasing_focus")
	var ws: Node = main.window_session
	var prev_state: Dictionary = ws.state.duplicate(true)
	ws.state["mini_bounds"] = Rect2i(10, 10, 0, 0)
	var screens: Array[Rect2i] = [Rect2i(0, 0, 1920, 1080), Rect2i(1920, 0, 1920, 1080)]
	var chosen: int = ws.select_screen(Rect2i(10, 10, 0, 0), Rect2i(10, 10, 0, 0), screens, 1)
	check(chosen == 1, "window_session.select_screen ignores zero-sized saved rect")
	ws.state = prev_state
