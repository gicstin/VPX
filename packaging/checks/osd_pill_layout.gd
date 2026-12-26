extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 4) -> void:
	for i in n:
		await process_frame


func _gaps(osd: Node3D) -> Dictionary:
	var root_r: Rect2 = osd.root.get_global_rect()
	var title_r: Rect2 = osd.title_label.get_global_rect()
	var icon_r: Rect2 = osd.icon_rect.get_global_rect()
	var left_edge: float = icon_r.position.x if osd.icon_rect.visible else title_r.position.x
	var right_edge: float = osd.time_label.get_global_rect().end.x if osd.time_label.visible else title_r.end.x
	var bottom_edge: float = osd.progress.get_global_rect().end.y if osd.progress.visible else title_r.end.y
	return {
		"left": left_edge - root_r.position.x,
		"right": root_r.end.x - right_edge,
		"top": title_r.position.y - root_r.position.y,
		"bottom": root_r.end.y - bottom_edge,
		"root": root_r,
	}


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(10)
	main.panel.close()
	main.panel.visible = false
	var img_path := OS.get_user_data_dir().path_join("01984108_360.png")
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.7, 0.9))
	img.save_png(img_path)
	check(await main.player.open(img_path), "fixture photo opens")
	main.panel.close()
	main.panel.visible = false
	await frames(4)

	var osd = main.osd
	osd.show_status("01984108_360.jpg", main.camera, false)
	osd.remaining = 10.0
	await frames(4)
	var g := _gaps(osd)
	var box := osd.root.get_theme_stylebox("panel") as StyleBoxFlat
	check(not osd.time_label.visible and not osd.progress.visible, "compact photo pill hides time_label and progress")
	check(osd.viewport.size_2d_override.x < 400, "compact photo pill hugs filename width (%d px)" % osd.viewport.size_2d_override.x)
	check(absf(g["left"] - g["right"]) <= 2.0, "compact photo pill centers label horizontally (L=%.1f R=%.1f)" % [g["left"], g["right"]])
	check(absf(g["top"] - g["bottom"]) <= 2.0, "compact photo pill centers label vertically (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])
	check(box.corner_radius_top_left == int(osd.viewport.size_2d_override.y) / 2 and box.shadow_size == 0, "compact photo pill uses full capsule radius without outer shadow")

	osd.show_status("Volume 80%", main.camera, false)
	osd.remaining = 10.0
	await frames(4)
	g = _gaps(osd)
	check(osd.icon_rect.visible and not osd.time_label.visible, "icon status pill shows icon and hides empty time label")
	check(absf(g["left"] - g["right"]) <= 2.0, "icon status pill centers icon+label horizontally (L=%.1f R=%.1f)" % [g["left"], g["right"]])
	check(absf(g["top"] - g["bottom"]) <= 2.0, "icon status pill centers icon+label vertically (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])

	osd.show_status("2026_summer_alps_panorama_hdr_8k_equirectangular_360_final_export.jpg", main.camera, false)
	osd.remaining = 10.0
	await frames(4)
	g = _gaps(osd)
	check(osd.viewport.size_2d_override.x == int(round(osd.STATUS_MAX_WIDTH * osd.texture_density)), "long filename clamps pill at max status width (%d px)" % osd.viewport.size_2d_override.x)
	check(absf(g["top"] - g["bottom"]) <= 2.0, "long filename pill remains vertically centered (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])

	osd.show_status("Paused", main.camera, false)
	osd.remaining = 10.0
	await frames(4)
	g = _gaps(osd)
	check(osd.viewport.size_2d_override.x <= 200 and int(g["root"].size.x) == osd.viewport.size_2d_override.x, "shrinking from long filename to short status resizes viewport and root cleanly")
	check(absf(g["left"] - g["right"]) <= 2.0 and absf(g["top"] - g["bottom"]) <= 2.0, "shrunk status pill remains centered on both axes")

	osd.show_loading("Decoding image…", main.camera)
	await frames(4)
	g = _gaps(osd)
	check(osd.progress.visible and not osd.time_label.visible and absf(g["top"] - g["bottom"]) <= 2.0, "loading pill vertically centers header and bar symmetrically (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])
	osd.clear_loading()

	osd.show_hold("Hold to recenter", 0.5, main.camera)
	await frames(4)
	g = _gaps(osd)
	check(osd.progress.visible and not osd.time_label.visible and absf(g["top"] - g["bottom"]) <= 2.0, "hold pill vertically centers header and bar symmetrically (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])
	osd.end_hold()

	main.player.image = null
	main.player.current_path = "/tmp/sample_video.mp4"
	main.player.stream_metadata["audio_only"] = false
	osd.show_status("sample_video.mp4", main.camera, true)
	await frames(4)
	g = _gaps(osd)
	check(osd.is_timeline_visible() and osd.time_label.visible, "video timeline pill shows progress and time")
	check(osd.viewport.size_2d_override.x == int(round(osd.TIMELINE_WIDTH * osd.texture_density)), "video timeline pill keeps full scrub width")
	check(absf(g["top"] - g["bottom"]) <= 2.0, "video timeline pill vertically centers header and seek bar (T=%.1f B=%.1f)" % [g["top"], g["bottom"]])

	await main.player.open(img_path)
	main.panel.close()
	main.panel.visible = false
	settings.apply("text_size", 1.25)
	await frames(4)
	osd.show_status("01984108_360.jpg", main.camera, false)
	osd.remaining = 10.0
	await frames(4)
	g = _gaps(osd)
	check(osd.viewport.size_2d_override.y >= 54 and absf(g["top"] - g["bottom"]) <= 2.0, "large text size expands pill height and preserves vertical centering")
	settings.apply("text_size", 1.0)
	DirAccess.remove_absolute(img_path)
	print("RESULT: osd_pill_layout checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
