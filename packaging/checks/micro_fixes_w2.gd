extends SceneTree

var checks := 0
var failures := 0


class FakeViz extends RefCounted:
	var audio_power := Vector3.ZERO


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
	_check_music_map_and_timeline()
	_check_panorama_files()
	_check_settings_backup()
	_check_shuffle()
	_check_radio_metadata()
	_check_format_inspector()
	_check_remote_control()
	_check_spatial_presets()
	_check_music_signals_and_waveform()
	_check_screen_frame_binder()
	await _check_ui_widgets()
	print("micro_fixes_w2: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_music_map_and_timeline() -> void:
	var mm = load("res://scripts/music_map.gd")
	check(mm.from_dictionary({"version": 1, "rate": NAN, "duration": 10.0}) == null, "music_map rejects NaN rate")
	check(mm.from_dictionary({"version": 1, "rate": INF, "duration": 10.0}) == null, "music_map rejects Inf rate")
	var valid_map = mm.from_dictionary({"version": 1, "rate": 10.0, "duration": 10.0, "sections": PackedFloat32Array()})
	check(valid_map != null and valid_map.sections.size() == 1 and is_equal_approx(valid_map.section_start(0), 0.0), "music_map defaults empty sections to [0.0]")
	var tl = load("res://scripts/music_timeline.gd").new()
	tl.beat_count = 17
	tl.beat_age = 0.05
	tl.section = 3
	tl._last_live_kick_at = 100.0
	tl.reset()
	check(tl.beat_count == 0 and tl.section == 0 and is_equal_approx(tl.beat_age, 4.0) and tl._last_live_kick_at < 0.0, "music_timeline reset clears beat_count, section, beat_age, kick timestamp")
	tl.beat_count = 9
	tl.section = 2
	tl.set_map(valid_map)
	check(tl.beat_count == 0 and tl.section == 0 and is_equal_approx(tl.beat_age, 4.0), "music_timeline set_map clears stale counters")


func _check_panorama_files() -> void:
	var pf = load("res://scripts/panorama_files.gd")
	var names: Array[String] = ["scene_front.mp4", "scene_px.jpg", "scene_nx.jpg", "scene_py.jpg", "scene_ny.jpg", "scene_pz.jpg", "scene_nz.jpg"]
	var vis: Array[String] = pf.visible_images("/tmp", names)
	check(vis.has("scene_front.mp4") and vis.has("scene_pz.jpg"), "panorama_files non-image face name does not hide cubemap set")


func _check_settings_backup() -> void:
	var sb = load("res://scripts/settings_backup.gd")
	check(sb._strip_password("rtsp://user:p@ss@host:554/stream?x=1@2") == "rtsp://user@host:554/stream?x=1@2", "settings_backup strips password containing @ without touching query")
	check(sb._strip_password("http://host/path?a:b@c") == "http://host/path?a:b@c", "settings_backup keeps URL without userinfo intact")
	var bad_cfg := ProjectSettings.globalize_path("user://w2_bad_backup.cfg")
	var f := FileAccess.open(bad_cfg, FileAccess.WRITE)
	f.store_string("[backup]\nversion=\"2\"\n[settings]\nprojection=0\n")
	f.close()
	var res: Dictionary = sb.import_settings(bad_cfg, false)
	check(not bool(res.get("ok", true)), "settings_backup rejects non-int backup version string")
	DirAccess.remove_absolute(bad_cfg)
	var bad_place := ProjectSettings.globalize_path("user://w2_bad_place.cfg")
	var fp := FileAccess.open(bad_place, FileAccess.WRITE)
	fp.store_string("[backup]\nversion=2\nscreen_placement_version=\"bad\"\n[settings]\nprojection=0\n")
	fp.close()
	var res_p: Dictionary = sb.import_settings(bad_place, false)
	check(not bool(res_p.get("ok", true)), "settings_backup rejects non-int screen_placement_version")
	DirAccess.remove_absolute(bad_place)
	check(not sb._valid_library({"/a.mp4": {"favorite": "yes"}}), "settings_backup rejects non-bool favorite")
	check(not sb._valid_library({"/a.mp4": {"rating": NAN}}), "settings_backup rejects NaN rating")
	check(sb._valid_library({"/a.mp4": {"favorite": true, "rating": 4, "format": {"projection": 2.0, "stereo": 1.0}}}), "settings_backup accepts valid library prefs with float format ints")
	check(not sb._valid_setting("visualizer_overlay_opacity", 5.0), "settings_backup rejects out-of-range visualizer_overlay_opacity")


func _check_shuffle() -> void:
	var sh = load("res://scripts/shuffle.gd").new()
	var items := PackedStringArray(["a.jpg", "b.jpg", "c.jpg"])
	sh.sync(items, "a.jpg")
	sh.visit("b.jpg")
	sh.visit("c.jpg")
	var _ahead: Array = sh.peek_ahead(1)
	check(sh.seen_count() == 3, "shuffle peek_ahead at round end keeps seen_count at N")


func _check_radio_metadata() -> void:
	var rm = load("res://scripts/radio_metadata.gd")
	var parsed: Dictionary = rm.normalize({"streamtitle": "Artist - "})
	check(str(parsed.get("title", "")) == "Artist -" and str(parsed.get("artist", "")).is_empty(), "radio_metadata does not split trailing dash into empty title")
	var parsed2: Dictionary = rm.normalize({"streamtitle": " - Song"})
	check(str(parsed2.get("title", "")) == "- Song" and str(parsed2.get("artist", "")).is_empty(), "radio_metadata does not split leading dash into empty artist")
	var inst = rm.new()
	inst.apply_stream({"radio_tags": {"icy-metadata-url": "   ", "metadata_url": "https://example.com/meta.json"}})
	check(inst.api_url == "https://example.com/meta.json", "radio_metadata skips blank icy-metadata-url")
	inst.free()


func _check_format_inspector() -> void:
	var fi = load("res://scripts/format_inspector.gd")
	var s := root.get_node("Settings")
	check(fi.format_name(s.ProjectionMode.FISHEYE, s.Stereo.SIDE_BY_SIDE, NAN) == "Fisheye SBS", "format_inspector handles NaN FOV without error")
	var saved := {"projection": s.ProjectionMode.EQUIRECT_180, "stereo": s.Stereo.SIDE_BY_SIDE, "alpha_mask": s.AlphaMask.NONE, "equirect_fov": 180.0, "swap_eyes": false}
	var res: Dictionary = fi.inspect("/v/plain.mp4", 16.0 / 9.0, {}, "", s.AlphaMask.NONE, saved, s.ProjectionMode.FLAT, s.Stereo.MONO, s.AlphaMask.NONE, 180.0, false, false, false)
	check(res["status_kind"] != "saved_override", "format_inspector does not report saved_override when active differs from saved")


func _check_remote_control() -> void:
	var rc = load("res://scripts/remote_control.gd").new()
	check(not rc._valid_number(null) and not rc._valid_number({}) and not rc._valid_number(INF) and not rc._valid_number(NAN) and rc._valid_number(1.5), "remote_control _valid_number rejects null/dict/Inf/NaN")
	rc.free()


func _check_spatial_presets() -> void:
	var sp = load("res://scripts/spatial_presets.gd")
	check(sp.is_builtin("classic") and sp.is_builtin("CLASSIC"), "spatial_presets is_builtin is case-insensitive")


func _check_music_signals_and_waveform() -> void:
	var ms = load("res://scripts/music_signals.gd")
	var mw = load("res://scripts/music_waveform.gd")
	check(ms._finite(NAN) == 0.0 and ms._finite(INF) == 0.0 and is_equal_approx(ms._finite(0.5), 0.5), "music_signals _finite clamps non-finite values")
	var viz := FakeViz.new()
	var frames := PackedVector2Array([Vector2(0.5, -0.5), Vector2(0.2, 0.2)])
	mw.capture_frames(viz, frames, 0.0, false, false)
	check(is_finite(viz.audio_power.x) and is_finite(viz.audio_power.y), "music_waveform capture_frames tolerates zero rate")


func _check_screen_frame_binder() -> void:
	var binder = load("res://scripts/screen_frame_binder.gd").new()
	var mat := ShaderMaterial.new()
	var key := mat.get_instance_id()
	binder._target_fmt_gen[key] = 1
	binder.invalidate(mat)
	check(not binder._target_fmt_gen.has(key), "screen_frame_binder invalidate clears instance_id entry")


func _check_ui_widgets() -> void:
	var s := root.get_node("Settings")
	var prev_stereo: float = s.stereo_depth
	var st = load("res://scripts/stepper.gd").new()
	st.title = "Depth"
	st.setting = &"stereo_depth"
	st.min_value = -5.0
	st.max_value = 5.0
	st.step = 0.1
	st.decimals = 1
	root.add_child(st)
	await process_frame
	st.show_value(-0.001)
	check(not st.value_label.text.begins_with("-0"), "stepper avoids negative zero formatting (%s)" % st.value_label.text)
	st.direction = 1
	st.set_process(true)
	st.hide()
	await process_frame
	check(st.direction == 0 and not st.is_processing(), "stepper cancels hold repeat on hide")
	st.show()
	st.direction = 1
	st.set_process(true)
	st._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(st.direction == 0 and not st.is_processing(), "stepper cancels hold repeat on window focus out")
	st.queue_free()
	var sl = load("res://scripts/spirit_level.gd").new()
	root.add_child(sl)
	await process_frame
	sl.dragging_axis = 0
	sl._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(sl.dragging_axis == -1 and sl.hovered_axis == -1, "spirit_level clears drag and hover on focus out")
	sl.dragging_axis = 1
	sl._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(sl.dragging_axis == -1 and sl.hovered_axis == -1, "spirit_level clears drag and hover on window focus out")
	sl.queue_free()
	var card = load("res://scripts/vr_seek_preview_card.gd").new()
	var card_root := Control.new()
	root.add_child(card_root)
	card.build(card_root, FontVariation.new(), StyleBoxFlat.new())
	card.preview_image.texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	await process_frame
	var d1: bool = card.sync_delta(15.0, 10.0)
	var d2: bool = card.sync_delta(15.0, 10.0)
	check(d1 and not d2, "vr_seek_preview_card sync_delta returns bool change flag")
	card_root.queue_free()
	var ss = load("res://scripts/spatial_stage.gd").new()
	root.add_child(ss)
	await process_frame
	ss.radar.dragging = true
	ss._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not ss.radar.dragging, "spatial_stage clears radar dragging on focus out")
	ss.set_head_yaw(NAN)
	check(is_finite(ss.radar.head_yaw), "spatial_stage ignores NaN head_yaw")
	ss.queue_free()
	var hc = load("res://scripts/help_card.gd").new()
	check(hc._format_time(-5.0) == "0:00:00" and hc._format_time(NAN) == "0:00:00", "help_card clamps negative and NaN time")
	hc.free()
	var ac = load("res://scripts/auto_crop.gd").new()
	root.add_child(ac)
	await process_frame
	var prev_serial: int = ac.job_serial
	ac.cancel()
	check(ac.job_serial == prev_serial + 1 and not ac.is_processing(), "auto_crop cancel bumps job_serial and disables _process")
	var bad_crop_path := "/tmp/w2_bad_crop.mp4"
	var bad_emitted := [false]
	var on_det := func(_p: String, _st: int, _r: Vector4) -> void: bad_emitted[0] = true
	ac.detected.connect(on_det)
	root.get_node("Library").set_pref(bad_crop_path, ac.PREF_KEY, {"stereo": 0, "rect": ["x", 0, 0, 0]})
	ac.request(bad_crop_path, 0, 0.0)
	check(not bad_emitted[0], "auto_crop ignores non-numeric cached rect entries")
	ac.detected.disconnect(on_det)
	root.get_node("Library").erase_pref(bad_crop_path, ac.PREF_KEY)
	ac.queue_free()
	var vp = load("res://scripts/view_profiles.gd").new()
	check(not vp.select("missing_id") and not vp.error.is_empty(), "view_profiles select sets error on missing id")
	var sc = load("res://scripts/vr_seek_controller.gd").new()
	check(sc._fmt(-1.0) == "0:00:00" and sc._fmt(NAN) == "0:00:00", "vr_seek_controller formats negative and NaN time safely")
	s.apply("stereo_depth", prev_stereo)
	await process_frame
