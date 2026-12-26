extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1


func _run() -> void:
	create_timer(30).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var native := load("res://scripts/media_probe_native.gd")
	var network := load("res://scripts/network.gd")
	var library := root.get_node("Library")
	check(native.available(), "VPXMediaTools GDExtension class is registered")

	check(FileAccess.file_exists("res://addons/ffmpeg/engine-hardening.patch"), "engine-hardening.patch exists")
	check(FileAccess.file_exists("res://addons/ffmpeg/media-tools.patch"), "media-tools.patch exists")
	for script_path in ["res://packaging/linux/build-appimage.sh", "res://packaging/windows/build-windows.sh"]:
		var text := FileAccess.get_file_as_string(script_path)
		check(text.contains("engine-hardening.patch") and text.contains("media-tools.patch"), script_path.get_file() + " applies both new patches")

	check(network.strip_password("https://example.com:8080/videos/@ch/v.mp4") == "https://example.com:8080/videos/@ch/v.mp4", "strip_password preserves @ in URL path")
	check(network.strip_password("https://user:secret@example.com:8080/videos/@ch/v.mp4") == "https://user@example.com:8080/videos/@ch/v.mp4", "strip_password removes only authority password")
	check(network.display_name("https://youtube.com/@channel/videos") == "youtube.com/@channel/videos", "display_name preserves @channel path")
	var didl := "<DIDL-Lite><item id=\"1\"><dc:title>Clip</dc:title><upnp:class>object.item.videoItem</upnp:class><res protocolInfo=\"http-get:*:image/jpeg:*\">http://host/thumb.jpg</res><res protocolInfo=\"http-get:*:video/mp4:*\">http://host/movie.mp4</res></item></DIDL-Lite>"
	var parsed: Dictionary = network.parse_didl(didl)
	check(parsed["items"].size() == 1 and parsed["items"][0]["url"] == "http://host/movie.mp4", "parse_didl prefers video <res> over leading thumbnail <res>")

	library.set_favorite("/tmp/vpx-forget-test.mp4", true)
	library.set_rating("/tmp/vpx-forget-test.mp4", 4)
	library.forget("/tmp/vpx-forget-test.mp4")
	check(not library.is_favorite("/tmp/vpx-forget-test.mp4") and library.rating("/tmp/vpx-forget-test.mp4") == 0, "Library.forget clears favorites and ratings indices")

	library.set_pref("/tmp/a.mp4", "position", 10.0)
	library.set_pref("/tmp/b.mp4", "position", 20.0)
	library.rekey_paths({"/tmp/a.mp4": "/tmp/b.mp4", "/tmp/b.mp4": "/tmp/c.mp4"})
	check(is_equal_approx(float(library.get_pref("/tmp/b.mp4", "position", -1.0)), 10.0) and is_equal_approx(float(library.get_pref("/tmp/c.mp4", "position", -1.0)), 20.0), "Library.rekey_paths handles chained renames without clobbering")
	library.rekey_paths({"/tmp/b.mp4": "/tmp/b.mp4"})
	check(is_equal_approx(float(library.get_pref("/tmp/b.mp4", "position", -1.0)), 10.0), "Library.rekey_paths preserves identity mapping")

	var tmp_root := ProjectSettings.globalize_path("user://vpx-media-tools-test")
	DirAccess.make_dir_recursive_absolute(tmp_root.path_join("sub"))
	var video_path := tmp_root.path_join("sample.mp4")
	var thumb_path := tmp_root.path_join("thumb.jpg")
	var out: Array = []
	var mk := OS.execute("ffmpeg", ["-v", "error", "-y", "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=10", "-t", "2", "-g", "10", "-c:v", "libx264", "-pix_fmt", "yuv420p", video_path], out, true)
	if mk != 0:
		mk = OS.execute("ffmpeg", ["-v", "error", "-y", "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=10", "-t", "2", "-g", "10", "-c:v", "mpeg4", "-pix_fmt", "yuv420p", video_path], out, true)
	check(mk == 0 and FileAccess.file_exists(video_path), "created temporary test video fixture")
	if mk == 0:
		var probed: Dictionary = native.probe(video_path)
		var streams: Array = probed.get("streams", [])
		check(streams.size() == 1 and int(streams[0].get("width", 0)) == 320 and int(streams[0].get("height", 0)) == 180, "VPXMediaTools.probe extracts exact dimensions")
		check(float(probed.get("format", {}).get("duration", 0.0)) >= 1.5, "VPXMediaTools.probe extracts duration")
		var img: Image = native.extract_frame(video_path, thumb_path, 0.5, "crop=320:180:0:0,scale=160:90:flags=bicubic", Vector2i(160, 90), false, false, false, false, 0.85)
		check(img != null and img.get_width() == 160 and img.get_height() == 90 and FileAccess.file_exists(thumb_path) and FileAccess.get_size(thumb_path) > 500, "VPXMediaTools.extract_frame decodes and writes JPEG in-process")
		var padded: Image = native.extract_frame(video_path, "", 1.0, "crop=160:180:0:0,scale=352:198", Vector2i(352, 198), false, true, false, true, 0.8)
		check(padded != null and padded.get_width() == 352 and padded.get_height() == 198, "VPXMediaTools.extract_frame exact + pad_black works in-process")
		var keyframes: PackedFloat64Array = native.list_keyframes(video_path)
		check(keyframes.size() >= 2, "VPXMediaTools.list_keyframes reads container keyframes (%d)" % keyframes.size())
		var scan: Dictionary = native.scan_directory(tmp_root, false, 100, 4, PackedStringArray(["mp4"]))
		check((scan.get("files", PackedStringArray()) as PackedStringArray).has("sample.mp4") and (scan.get("folders", PackedStringArray()) as PackedStringArray).has("sub"), "VPXMediaTools.scan_directory finds media and folders natively")
	var corrupt := tmp_root.path_join("corrupt.mp4")
	var cf := FileAccess.open(corrupt, FileAccess.WRITE)
	if cf != null:
		cf.store_string("not a valid mp4")
		cf.close()
	check(native.probe(corrupt).is_empty(), "VPXMediaTools.probe rejects corrupt file cleanly")

	var big_video := tmp_root.path_join("oversized_h264.mp4")
	var big_out: Array = []
	var big_mk := OS.execute("ffmpeg", ["-v", "error", "-y", "-f", "lavfi", "-i", "color=c=blue:s=4352x2176:r=30:d=4", "-g", "30", "-bf", "2", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "38", "-pix_fmt", "yuv420p", big_video], big_out, true)
	if big_mk == 0 and FileAccess.file_exists(big_video):
		var big_stream := FFmpegVideoStream.new()
		big_stream.file = big_video
		var big_player := VideoStreamPlayer.new()
		root.add_child(big_player)
		big_player.stream = big_stream
		big_player.play()
		var pb := big_stream.get_playback()
		var start_ms := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start_ms < 8000 and pb.get_frame_serial() <= 0:
			await process_frame
		check(pb.get_frame_serial() > 0, "oversized H.264 video produces initial frame")
		var seek_ok := true
		for target in [2.0, 0.5]:
			var prev_serial: int = pb.get_frame_serial()
			big_player.stream_position = target
			var seek_ms := Time.get_ticks_msec()
			while Time.get_ticks_msec() - seek_ms < 5000 and pb.get_frame_serial() <= prev_serial:
				await process_frame
			if pb.get_frame_serial() <= prev_serial:
				seek_ok = false
				break
		check(seek_ok, "oversized H.264 seeks cleanly after HW fallback without crashing")
		big_player.stop()
		big_player.queue_free()

	print("RESULT: media_tools_and_hardening checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
