extends SceneTree

var checks := 0
var failures := 0


class StubWeb extends Node:
	var stream_path := ""
	var start_time := 0.0

	func cancel() -> void:
		pass

	func available() -> bool:
		return true

	func probe_stream(_path: String) -> Dictionary:
		return {"direct": false}

	func resolve(_path: String, done: Callable) -> void:
		done.call({
			"ok": true,
			"stream": stream_path,
			"audio": "",
			"headers": "",
			"title": "Web Clip",
			"start_time": start_time,
		})


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func _frames(count := 10) -> void:
	for _i in count:
		await process_frame


func _make_clip(path: String, duration := 60) -> bool:
	var out: Array = []
	return OS.execute("ffmpeg", [
		"-hide_banner", "-loglevel", "error", "-y",
		"-f", "lavfi", "-i", "testsrc2=size=320x180:rate=30:duration=%d" % duration,
		"-f", "lavfi", "-i", "sine=frequency=440:duration=%d" % duration,
		"-c:v", "libx264", "-preset", "ultrafast", "-g", "30", "-pix_fmt", "yuv420p",
		"-c:a", "aac", path
	], out, true) == 0


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	settings.last_file = ""
	settings.prefer_desktop = true
	settings.auto_crop = false
	settings.remote_control = false
	settings.music_visualizer = false
	settings.immersive_music_visualizer = false

	var vid_a := ProjectSettings.globalize_path("user://resume_a.mp4")
	var vid_b := ProjectSettings.globalize_path("user://resume_b.mp4")
	check(_make_clip(vid_a, 60) and _make_clip(vid_b, 60), "video fixtures generated")

	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	var player = main.player
	var ui = main.ui
	var resume_row = ui.pages.get_node_or_null("System/PlaybackGroup/Rows/Resume")

	check(settings.resume_playback and resume_row != null and resume_row.button.button_pressed, "resume_playback defaults on and matches UI switch")

	await ui.open_media(vid_a)
	await _frames(8)
	player.seek_to(25.0)
	await _frames(12)
	player.toggle_pause()
	await _frames(4)
	var paused_saved := float(library.get_pref(vid_a, "position", 0.0))
	check(paused_saved >= 24.0 and paused_saved <= 28.0, "pausing saves position immediately (%.2f s)" % paused_saved)

	player.toggle_pause()
	await ui.open_media(vid_b)
	await _frames(8)
	var switched_saved := float(library.get_pref(vid_a, "position", 0.0))
	check(switched_saved >= 24.0 and switched_saved <= 30.0, "switching files saves position (%.2f s)" % switched_saved)

	await ui.open_media(vid_a)
	await _frames(20)
	var fs_play: Dictionary = player.playback.get_frame_state() if player.playback != null else {}
	check(player.stream_position >= 24.0 and float(fs_play.get("time_msec", 0.0)) >= 23000.0, "reopening unpaused resumes near saved position (pos=%.2f frame=%.0f ms)" % [player.stream_position, float(fs_play.get("time_msec", 0.0))])

	player.seek_to(36.0)
	await _frames(12)
	player.toggle_pause()
	await _frames(4)
	await ui.open_media(vid_b)
	await _frames(8)
	await ui.open_media(vid_a)
	await _frames(20)
	var fs_paused: Dictionary = player.playback.get_frame_state() if player.playback != null else {}
	check(player.paused and player.stream_position >= 35.0 and float(fs_paused.get("time_msec", 0.0)) >= 34000.0, "reopening while paused resumes position and decoded frame (pos=%.2f frame=%.0f ms)" % [player.stream_position, float(fs_paused.get("time_msec", 0.0))])

	player.toggle_pause()
	await _frames(15)
	check(not player.paused and player.stream_position > 36.2, "unpausing after paused resume advances playback (pos=%.2f)" % player.stream_position)

	await ui.open_media(vid_b)
	await _frames(8)
	library.set_pref(vid_a, "position", 42.0)
	await ui.open_media(vid_a, {"paused": true})
	await _frames(20)
	var fs_startup: Dictionary = player.playback.get_frame_state() if player.playback != null else {}
	check(player.paused and player.stream_position >= 41.0 and float(fs_startup.get("time_msec", 0.0)) >= 40000.0, "paused startup open resumes position and decoded frame (pos=%.2f frame=%.0f ms)" % [player.stream_position, float(fs_startup.get("time_msec", 0.0))])

	resume_row.button.button_pressed = false
	await _frames(2)
	check(not settings.resume_playback, "Resume switch disables resume_playback")
	await ui.open_media(vid_b)
	await _frames(8)
	library.set_pref(vid_a, "position", 30.0)
	await ui.open_media(vid_a, {"paused": true})
	await _frames(15)
	check(player.stream_position < 2.0, "disabled resume_playback opens at start (pos=%.2f)" % player.stream_position)

	resume_row.button.button_pressed = true
	await _frames(2)
	check(settings.resume_playback, "Resume switch re-enables resume_playback")

	var web_url := "https://example.com/watch?v=resume_test"
	var stub := StubWeb.new()
	stub.stream_path = vid_a
	stub.start_time = 0.0
	ui._web = stub
	library.set_pref(web_url, "position", 22.0)
	await ui.open_media(web_url, {"paused": true})
	for _i in 60:
		await process_frame
		if player.current_path == web_url and player.load_state.get("status") == "ready":
			break
	await _frames(15)
	check(player.current_path == web_url and player.stream_position >= 21.0, "web resolve with zero start_time preserves saved resume position (pos=%.2f)" % player.stream_position)

	stub.start_time = 12.0
	await ui.open_media(vid_b, {"paused": true})
	await _frames(8)
	library.set_pref(web_url, "position", 30.0)
	await ui.open_media(web_url, {"paused": true})
	for _i in 60:
		await process_frame
		if player.current_path == web_url and player.load_state.get("status") == "ready":
			break
	await _frames(15)
	check(player.current_path == web_url and player.stream_position >= 11.0 and player.stream_position <= 15.0, "web resolve with explicit start_time overrides saved resume position (pos=%.2f)" % player.stream_position)
	ui._web = null
	stub.free()

	settings.remember_position(vid_a, 3.0, 60.0)
	check(is_equal_approx(settings.resume_position(vid_a), 0.0), "position below RESUME_MIN_SECONDS clears resume")
	settings.remember_position(vid_a, 20.0, 60.0)
	check(is_equal_approx(settings.resume_position(vid_a), 20.0), "mid-video position is stored")
	settings.remember_position(vid_a, 55.0, 60.0)
	check(is_equal_approx(settings.resume_position(vid_a), 0.0), "position within RESUME_END_MARGIN clears resume")

	main.queue_free()
	await _frames(3)
	print("resume_playback: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
