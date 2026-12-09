extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
	else:
		print("PASS: " + message)


func _run() -> void:
	var media_info := root.get_node("MediaInfo")
	var library := root.get_node("Library")
	var log_node := root.get_node("Log")
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.prefer_desktop = true
	settings.music_visualizer = false
	settings.immersive_music_visualizer = false

	# 1. MediaInfo skips live/HLS/playlist/radio URLs while keeping local and finite HTTP media probeable.
	for skipped in [
		"",
		"https://hls.somafm.com/hls/groovesalad/320k/program.m3u8",
		"https://example.org/live.m3u8?token=abc",
		"https://example.org/station.pls",
		"https://example.org/stream.mpd",
		"sacd://album.iso/0",
		"vpxzip://archive.zip#0",
	]:
		check(not media_info.is_probeable(skipped), "MediaInfo skips non-probeable source: %s" % skipped)
		media_info.request(skipped)
		check(not media_info.requested.has(skipped) and not media_info.queued.has(skipped), "MediaInfo.request ignores %s" % skipped)

	var station_url := "https://stream.radioparadise.com/flacm"
	library.set_pref(station_url, "station", {"name": "Radio Paradise", "url": station_url})
	check(not media_info.is_probeable(station_url), "MediaInfo skips saved extensionless radio stations")
	media_info.request(station_url)
	check(not media_info.requested.has(station_url), "MediaInfo.request ignores saved radio station")

	for allowed in [
		"C:/media/clip.mp4",
		"C:/media/track.flac",
		"http://192.168.1.5:8200/movie.mp4",
	]:
		check(media_info.is_probeable(allowed), "MediaInfo still probes valid media: %s" % allowed)

	# 2. Setting float formatting removes IEEE-754 noise.
	check(log_node.format_setting_value(0.00499999988824) == "0.005", "float formatting rounds 0.00499999988824 to 0.005")
	check(log_node.format_setting_value(-0.01) == "-0.01", "float formatting preserves -0.01")
	check(log_node.format_setting_value(1.0) == "1", "float formatting trims trailing .0")
	check(log_node.format_setting_value(-0.000001) == "0", "float formatting normalizes near-zero to 0")
	check(log_node.format_setting_value(true) == "true", "non-float values stringify unchanged")

	# 3. Log installs the process-start probe for true per-frame process timing.
	check(log_node.process_priority == 1000000, "Log runs at end of process pass")
	var has_probe := false
	for child in log_node.get_children():
		if child.process_priority == -1000000:
			has_probe = true
	check(has_probe, "Log has start-of-process timing probe")
	for i in 5:
		await process_frame
	check(log_node.process_samples > 0, "Log records per-frame process samples")
	var avg_ms: float = log_node.process_ms_total / maxi(log_node.process_samples, 1)
	check(avg_ms < 25.0, "per-frame process average stays sane (%.2f ms)" % avg_ms)

	# 4. Audio-only player open, stats, playback_fps, and help_card behavior using a real local WAV.
	var wav_path := ProjectSettings.globalize_path("user://hygiene_tone.wav")
	_write_wav(wav_path, 0.5)
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var opened: bool = await main.player.open(wav_path)
	check(opened, "audio-only WAV fixture opens cleanly")
	check(main.player.is_music_mode(), "audio-only stream reports music mode")
	check(is_zero_approx(main.player.playback_fps()), "audio-only music mode reports 0.0 playback_fps")
	var stats: String = main.ui.stats_text()
	check(stats.contains("PCM") and not stats.contains("fps video") and not stats.contains("1280x720"), "UI stats show audio info instead of fake video stats (%s)" % stats)
	main.help_card._refresh_fps()
	check(not main.help_card.fps_label.visible, "help card hides video fps in music mode")
	main.free()
	DirAccess.remove_absolute(wav_path)

	# 5. Native FFmpeg hygiene patch is present and wired into both build scripts.
	check(FileAccess.file_exists("res://addons/ffmpeg/live-audio-hygiene.patch"), "live-audio-hygiene.patch exists")
	check(FileAccess.get_file_as_string("res://packaging/windows/build-windows.sh").contains("live-audio-hygiene.patch"), "Windows build script applies live-audio-hygiene.patch")
	check(FileAccess.get_file_as_string("res://packaging/linux/build-appimage.sh").contains("live-audio-hygiene.patch"), "Linux build script applies live-audio-hygiene.patch")

	print("RESULT: live_audio_hygiene checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


static func _write_wav(path: String, seconds: float) -> void:
	var rate := 44100
	var frames := int(rate * seconds)
	var data_bytes := frames * 2
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data_bytes)
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(rate)
	file.store_32(rate * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data_bytes)
	var pcm := PackedByteArray()
	pcm.resize(data_bytes)
	file.store_buffer(pcm)
	file.close()
