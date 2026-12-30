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
	create_timer(45).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	_check_perf_helpers()
	_check_settings()
	_check_media_info()
	await _check_media_card()
	await _check_music_controls()
	await _check_resonance_field()
	await _check_quick_panel_and_radial()
	print("micro_fixes_w4: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_perf_helpers() -> void:
	var ph = load("res://scripts/perf_helpers.gd")
	check(not ph.web_needs_resolve("http://[::1]:8080/v.mp4"), "perf_helpers skips IPv6 loopback")
	check(not ph.web_needs_resolve("http://[::ffff:192.168.1.5]/v.mp4"), "perf_helpers skips IPv4-mapped private IPv6")
	check(ph.web_needs_resolve("http://172.16.example.com/watch?v=1"), "perf_helpers resolves 172.16.example.com")
	check(ph.web_needs_resolve("http://169.254.example.com/watch?v=1"), "perf_helpers resolves 169.254.example.com")


func _check_settings() -> void:
	var s := root.get_node("Settings")
	var prev_sub: float = s.subtitle_size
	var prev_map: Dictionary = s.subtitle_size_by_format.duplicate()
	var hits := [0]
	var on_chg := func() -> void: hits[0] += 1
	s.changed.connect(on_chg)
	s.apply("subtitle_size", 9.0)
	check(is_equal_approx(s.subtitle_size, 2.5) and hits[0] == 1, "settings clamps subtitle_size to 2.5 with single changed emit (size=%.2f hits=%d)" % [s.subtitle_size, hits[0]])
	s.apply("subtitle_size", NAN)
	check(is_finite(s.subtitle_size), "settings guards NaN subtitle_size")
	s.changed.disconnect(on_chg)
	s.subtitle_size_by_format = prev_map
	s.apply("subtitle_size", prev_sub)


func _check_media_info() -> void:
	var mi = root.get_node("MediaInfo")
	check(is_equal_approx(mi._parse_duration({"format": {"duration": "12.5"}}), 12.5), "media_info parses valid duration string")
	check(mi._parse_duration({"format": {"duration": null}}) == 0.0 and mi._parse_duration({"format": {"duration": NAN}}) == 0.0 and mi._parse_duration({"format": {"duration": -3.0}}) == 0.0, "media_info rejects null/NaN/negative duration")
	var p := "/tmp/w4_thumb_timeout_probe.mp4"
	mi.entries[p] = {"width": 1920, "height": 1080, "codec": "h264", "duration": 60.0}
	mi.in_flight[p] = {"thumb": ""}
	mi._finish_thumb({"path": p, "gen": int(mi.generations.get(p, 0)), "timeout": true})
	var entry: Dictionary = mi.entries.get(p, {})
	check(int(entry.get("width", 0)) == 1920 and bool(entry.get("thumb_failed", false)), "media_info thumb timeout preserves probe metadata")
	mi.entries.erase(p)
	mi.texture_order.clear()
	mi.textures.clear()
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	mi.textures["/a"] = tex
	mi.textures["/b"] = tex
	mi.texture_order.assign(["/a", "/b"])
	var _hit = mi.thumbnail("/a")
	check(mi.texture_order.back() == "/a", "media_info thumbnail bumps LRU hit to tail")
	mi.textures.clear()
	mi.texture_order.clear()


func _check_media_card() -> void:
	var mc_script = load("res://scripts/media_card.gd")
	var card = mc_script.new()
	card.setup("/tmp/w4_folder", true, mc_script.Layout.CARD, Callable(), "Folder", "", "folder")
	root.add_child(card)
	await process_frame
	var old_star: Button = card.star
	card._star_state = 2
	card.is_hovered = true
	card.hover_amount = 0.7
	card.set_cover({"cover": "/tmp/w4_cover.jpg", "count": 3})
	check(card.star != null and card.star != old_star and card.star.icon != null and not card.is_hovered and is_zero_approx(card.hover_amount), "media_card set_cover repaints rebuilt star icon and resets hover")
	card.queue_free()
	await process_frame


func _check_music_controls() -> void:
	var mc = load("res://scripts/music_controls.gd").new()
	check(mc._format_time(-5.0) == "0:00" and mc._format_time(NAN) == "0:00", "music_controls clamps negative and NaN time")
	mc.free()


func _check_resonance_field() -> void:
	var rf = load("res://scripts/resonance_field.gd").new()
	rf.stereo_width = 0.85
	rf.silence()
	check(is_zero_approx(rf.stereo_width), "resonance_field silence resets stereo_width")
	var bad_data := PackedFloat32Array()
	bad_data.resize(rf.BANDS * rf.ROWS)
	bad_data.fill(0.2)
	bad_data[0] = NAN
	rf._caps = load("res://scripts/resonance_caps.gd").CAP_SPECTRUM
	rf.spectrum_targets.resize(rf.BANDS * rf.ROWS)
	rf.feed(bad_data, {})
	check(is_finite(rf.spectrum_targets[0]), "resonance_field feed sanitizes NaN bins")
	rf.free()


func _check_quick_panel_and_radial() -> void:
	var rm = load("res://scripts/vr_radial_menu.gd").new()
	rm.aim_from_2d(Vector2(0, 1.5))
	check(rm.selected == -1, "vr_radial_menu aim_from_2d uses tight outer limit")
	rm.free()
	var scr = load("res://scripts/screen.gd").new()
	var mat := ShaderMaterial.new()
	var owner_a := Node3D.new()
	var owner_b := Node3D.new()
	scr.register_glow_material(mat, owner_a)
	scr.register_glow_material(mat, owner_b)
	check(scr._glow_owners.get(mat) == owner_b, "screen register_glow_material swaps owner cleanly")
	owner_a.free()
	owner_b.free()
	scr.free()
	await process_frame
