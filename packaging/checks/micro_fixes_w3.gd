extends SceneTree

var checks := 0
var failures := 0


class FakePanoramaPlayer extends Node:
	var image: Object = Object.new()
	var image_loader: Object = null
	var image_path := "/tmp/w3_missing_preview.jpg"
	var image_info := {"preview": true}
	var image_file_info := {"exists": true}
	var prefetched := {}
	var discarded_loaders: Array = []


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
	_check_format_detector()
	_check_network_resolve()
	_check_web_video()
	_check_media_tracks()
	_check_media_rename()
	_check_osd()
	_check_subtitle_view()
	_check_stereo_image()
	_check_seek_preview_tiles()
	_check_panorama_cache()
	await _check_ui_controls()
	print("micro_fixes_w3: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_format_detector() -> void:
	var fd = load("res://scripts/format_detector.gd")
	var s := root.get_node("Settings")
	var g: Dictionary = fd.guess_format("https://example.com/pano.jpg?sig=1#frag", 2.0)
	check(int(g.get("projection", -1)) == s.ProjectionMode.EQUIRECT_360, "format_detector strips query/fragment before image ext check")
	var tags: Dictionary = fd.tags_from_name("clip_180FOU.mp4")
	check(int(tags.get("projection", -1)) == s.ProjectionMode.EQUIRECT_180 and int(tags.get("stereo", -1)) == s.Stereo.OVER_UNDER, "format_detector parses compound 180FOU suffix")


func _check_network_resolve() -> void:
	var net = load("res://scripts/network.gd")
	check(net.resolve("http://192.168.1.5:8080/a/b?x=/y#z", "ctl") == "http://192.168.1.5:8080/a/ctl", "network resolve ignores slash in query/fragment")
	check(net.resolve("https://host/dir/desc.xml", "//cdn/ctl") == "https://cdn/ctl", "network resolve handles protocol-relative URL")
	check(net.resolve("not-a-url", "ctl") == "ctl", "network resolve guards missing scheme")


func _check_web_video() -> void:
	var wv = load("res://scripts/web_video.gd")
	check(not wv.needs_resolve("http://[::1]:8080/v.mp4"), "web_video skips IPv6 loopback")
	check(not wv.needs_resolve("http://169.254.1.1/v.mp4"), "web_video skips link-local IPv4")
	check(not wv.needs_resolve("http://100.64.0.1/v.mp4"), "web_video skips CGNAT IPv4")
	check(wv.needs_resolve("http://172.16.example.com/watch?v=1"), "web_video does not treat 172.16.example.com as RFC1918")
	check(wv.needs_resolve("http://169.254.example.com/watch?v=1"), "web_video does not treat 169.254.example.com as link-local")
	check(not wv.needs_resolve("http://[::ffff:127.0.0.1]/v.mp4"), "web_video skips IPv4-mapped IPv6 loopback")
	var bad_json: Dictionary = wv.parse("{\"url\":\"https://example.com/a.mp4\",\"http_headers\":null,\"requested_formats\":[null,{\"url\":\"https://example.com/v.mp4\",\"vcodec\":\"h264\",\"http_headers\":null},{\"url\":\"https://example.com/a.m4a\",\"acodec\":\"aac\",\"http_headers\":null}]}")
	check(bool(bad_json.get("ok", false)) and str(bad_json.get("stream", "")) == "https://example.com/v.mp4", "web_video parse survives null headers and null requested_formats entry")


func _check_media_tracks() -> void:
	var mt = load("res://scripts/media_tracks.gd").new()
	var hi_only: Dictionary = mt._external_track("/tmp/movie.hi.srt", ".hi.srt")
	check(str(hi_only.get("language", "")) == "hi" and not bool(hi_only.get("hearing_impaired", false)), "media_tracks keeps standalone .hi.srt as Hindi")
	var en_hi: Dictionary = mt._external_track("/tmp/movie.en.hi.srt", ".en.hi.srt")
	check(str(en_hi.get("language", "")) == "en" and bool(en_hi.get("hearing_impaired", false)), "media_tracks treats .en.hi.srt as English SDH")
	check(not mt.add_external_file("/tmp/vpx_missing_sub_w3.srt"), "media_tracks rejects missing external subtitle file")
	mt.free()


func _check_media_rename() -> void:
	var mr = load("res://scripts/media_rename.gd")
	var s := root.get_node("Settings")
	var prev_proj: int = s.projection
	var prev_stereo: int = s.stereo
	s.projection = s.ProjectionMode.EQUIRECT_180
	s.stereo = s.Stereo.OVER_UNDER
	var proposed: String = mr.suggested_name("/tmp/clip_180_HSBS.mp4")
	s.projection = prev_proj
	s.stereo = prev_stereo
	check(not proposed.contains("HSBS") and proposed.contains("OU"), "media_rename replaces HSBS suffix (%s)" % proposed)


func _check_osd() -> void:
	var osd = load("res://scripts/osd.gd")
	check(osd.format_time(-5.0) == "0:00:00" and osd.format_time(NAN) == "0:00:00", "osd format_time clamps negative and NaN")


func _check_subtitle_view() -> void:
	var sv = load("res://scripts/subtitle_view.gd")
	var open := {"i": false, "b": false, "u": false, "s": false, "color": false}
	var res: Dictionary = sv._apply_tag("c&HZZZZZZ&", open)
	check(not str(res.get("bbcode", "")).contains("[color="), "subtitle_view drops invalid hex ASS color tag")
	var res_ok: Dictionary = sv._apply_tag("1c&h00ffaa&", open)
	check(str(res_ok.get("bbcode", "")) == "[color=#aaff00]", "subtitle_view parses lowercase 1c&h color tag")


func _check_stereo_image() -> void:
	var si = load("res://scripts/stereo_image.gd").new()
	si.update(1000.0)
	check(si.scope_elapsed <= (4.0 / si.SCOPE_RATE) + 0.0001 and si.scope_delta <= 1.0001, "stereo_image caps scope_elapsed and scope_delta")
	var samples := PackedFloat32Array()
	samples.resize(512)
	samples[0] = NAN
	samples[1] = INF
	samples[2] = 0.25
	samples[3] = -0.25
	si.feed_scope(samples)
	check(is_finite(si.scope_gain), "stereo_image feed_scope ignores non-finite samples")


func _check_seek_preview_tiles() -> void:
	var spt = load("res://scripts/seek_preview_tiles.gd").new()
	var dir := "user://w3_tiles_test"
	var abs_dir := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var manifest := abs_dir.path_join("manifest.json")
	var f := FileAccess.open(manifest, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "times": [1.0, 0.5], "files": ["a.jpg", "../b.jpg"]}))
	f.close()
	check(not spt._read_manifest(manifest), "seek_preview_tiles rejects non-monotonic times and traversal filename")
	f = FileAccess.open(manifest, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "times": [1.0, 2.0], "files": ["..", "a\\b.jpg"]}))
	f.close()
	check(not spt._read_manifest(manifest), "seek_preview_tiles rejects dotdot and backslash filenames")
	DirAccess.remove_absolute(manifest)
	DirAccess.remove_absolute(abs_dir)


func _check_panorama_cache() -> void:
	var pc = load("res://scripts/panorama_cache.gd").new()
	var fp := FakePanoramaPlayer.new()
	pc.failed_upgrade[fp.image_path] = true
	pc._sync_needs_poll(fp)
	check(not pc.needs_poll, "panorama_cache stops polling when failed_upgrade marks image")
	pc._poll_upgrade(fp, 1.0)
	check(not pc.needs_poll and pc.upgrade_loader == null, "panorama_cache _poll_upgrade does not retry failed_upgrade")
	fp.image.free()
	fp.free()


func _check_ui_controls() -> void:
	var kb = load("res://scripts/keyboard.gd").new()
	root.add_child(kb)
	await process_frame
	var texts := {}
	kb.symbols = true
	kb._relabel()
	for btn: Button in kb.letter_buttons:
		if btn.visible:
			texts[btn.text] = true
	check(texts.has("'") and texts.has(">") and texts.has("^"), "keyboard builds missing symbol keys ', >, ^")
	var le := LineEdit.new()
	root.add_child(le)
	kb.field = le
	le.text = "abcdef"
	le.select(1, 4)
	kb._backspace()
	check(le.text == "aef", "keyboard backspace deletes active selection (%s)" % le.text)
	le.queue_free()
	kb.queue_free()
	var sm = load("res://scripts/seek_marks.gd").new()
	root.add_child(sm)
	await process_frame
	sm.size = Vector2(10, 20)
	sm.hovered = 5.0
	sm.hovered_bookmark = true
	sm.mouse_exited.emit()
	check(sm.hovered < 0.0 and not sm.hovered_bookmark, "seek_marks clears hovered_bookmark on mouse_exited")
	check(sm._x(1.0) >= sm._x(0.0), "seek_marks _x does not invert on narrow width")
	sm.hovered = 5.0
	sm.hovered_bookmark = true
	var move_out := InputEventMouseMotion.new()
	move_out.position = Vector2(-20, -20)
	sm._gui_input(move_out)
	check(sm.hovered < 0.0 and not sm.hovered_bookmark, "seek_marks clears hovered_bookmark on off-bar motion")
	sm.queue_free()
	var ss = load("res://scripts/settings_search.gd").new()
	var page := VBoxContainer.new()
	var vr_wrap := VBoxContainer.new()
	vr_wrap.set_meta("vr_only", true)
	vr_wrap.visible = false
	page.add_child(vr_wrap)
	var btn := Button.new()
	vr_wrap.add_child(btn)
	root.add_child(page)
	await process_frame
	if not VpxTheme.is_vr():
		ss.expand_ancestors(btn, page)
		check(not vr_wrap.visible, "settings_search keeps vr_only hidden on desktop")
	page.queue_free()
	ss.free()
	var lt = load("res://scripts/library_tabs.gd").new()
	lt.views.append({"id": 1})
	var tab_ev := InputEventKey.new()
	tab_ev.pressed = true
	tab_ev.ctrl_pressed = true
	tab_ev.keycode = KEY_TAB
	check(not lt.handle_key(tab_ev), "library_tabs lets Ctrl+Tab pass through with single tab")
	lt.free()
	var fgc = load("res://scripts/format_guide_card.gd").new()
	root.add_child(fgc)
	await process_frame
	fgc._preview_active = true
	fgc.hide()
	await process_frame
	check(not fgc._preview_active, "format_guide_card clears preview on hide")
	fgc.queue_free()
	await process_frame
