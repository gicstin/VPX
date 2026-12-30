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
	create_timer(30).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	_check_one_euro()
	_check_vr_vrs()
	_check_languages()
	_check_media_probe()
	_check_time_entry()
	_check_disc_image()
	_check_watch_history()
	_check_scene_marks()
	_check_music_map_store()
	_check_popup_dismiss()
	await _check_ui_widgets()
	print("micro_fixes_w1: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_one_euro() -> void:
	var f = load("res://scripts/one_euro.gd").new()
	f.reset(2.5)
	check(is_equal_approx(f.filter(NAN, 0.016), 2.5), "one_euro ignores NaN sample")
	check(is_equal_approx(f.filter(INF, 0.016), 2.5), "one_euro ignores Inf sample")
	check(is_equal_approx(f.filter(4.0, NAN), 2.5), "one_euro ignores NaN delta")
	check(is_equal_approx(f.filter(4.0, INF), 2.5), "one_euro ignores Inf delta")
	check(f._alpha(0.0, 0.016) == 0.0 and f._alpha(1.0, 0.0) == 0.0, "one_euro alpha rejects non-positive cutoff or delta")


func _check_vr_vrs() -> void:
	var vrs = load("res://scripts/vr_vrs.gd")
	var xr := XRInterfaceExtension.new()
	check(vrs.preferred_refresh_rate(null, null, NAN, 0.02) == 0.0, "vr_vrs rejects null xr_interface and NaN video_fps")
	check(vrs.preferred_refresh_rate(xr, null, NAN, 0.02) == 0.0, "vr_vrs rejects NaN video_fps")
	check(vrs.preferred_refresh_rate(xr, null, INF, 0.02) == 0.0, "vr_vrs rejects Inf video_fps")


func _check_languages() -> void:
	var langs = load("res://scripts/languages.gd")
	check(langs.display_name("UND") == "", "languages normalizes uppercase UND")
	check(langs.display_name("  en  ") == langs.display_name("en"), "languages trims and lowercases code")
	check(langs.index_of("pt-BR") == langs.index_of("pt"), "languages matches BCP-47 hyphen subtag")
	check(langs.index_of("en_US") == langs.index_of("en"), "languages matches underscore subtag")


func _check_media_probe() -> void:
	var probe = load("res://scripts/media_probe_native.gd")
	check(probe.parse_crop("crop=0:100:0:0") == Rect2i(), "media_probe rejects zero-width crop")
	check(probe.parse_crop("crop=100:-20:0:0") == Rect2i(), "media_probe rejects negative-height crop")
	check(probe.parse_crop("crop=1280:720:10:20") == Rect2i(10, 20, 1280, 720), "media_probe parses valid crop")


func _check_time_entry() -> void:
	var te = load("res://scripts/time_entry.gd")
	check(te.parse("9".repeat(400), 0.0, 0.0) < 0.0, "time_entry rejects INF overflow")
	check(is_equal_approx(te.parse("1h30", 0.0, 0.0), 5400.0), "time_entry preserves valid clock parse")


func _check_disc_image() -> void:
	var di = load("res://scripts/disc_image.gd")
	var uri: String = di.sacd_track_uri("/a/b.iso", "t/1", "Track 1/2?a#b%c")
	var tail := uri.get_slice("/", 4)
	check(not tail.contains("?") and not tail.contains("#") and tail.contains("%2F"), "disc_image uri-encodes SACD title")


func _check_watch_history() -> void:
	var wh = load("res://scripts/watch_history.gd").new()
	wh.begin("/tmp/w1_nonexistent_watch_test.mp4")
	wh.sample(NAN, 100.0, true, false)
	check(not wh.counted, "watch_history ignores NaN position")
	wh.sample(10.0, NAN, true, false)
	check(not wh.counted, "watch_history ignores NaN length")


func _check_scene_marks() -> void:
	var sm = load("res://scripts/scene_marks.gd").new()
	var parsed: Array = sm._parse_log("pts_time:N/A\nscene_score=0.9\npts_time:25.5 foo\nscene_score=inf\npts_time:40.0\nscene_score=0.4\n")
	check(parsed.size() == 1 and is_equal_approx(float(parsed[0]["time"]), 40.0), "scene_marks rejects N/A pts_time and inf scene_score")
	var tmp := ProjectSettings.globalize_path("user://w1_scene_cache_test.json")
	var sample_times: Array[float] = [12.0, 34.0]
	sm._write_cache(tmp, sample_times)
	check(FileAccess.file_exists(tmp) and not FileAccess.file_exists(tmp + ".tmp"), "scene_marks writes cache atomically")
	var read_back: Array = sm._read_cache(FileAccess.get_file_as_string(tmp))
	check(read_back.size() == 2 and is_equal_approx(float(read_back[1]), 34.0), "scene_marks cache round-trips")
	DirAccess.remove_absolute(tmp)
	sm.free()


func _check_music_map_store() -> void:
	var store = load("res://scripts/music_map_store.gd").new()
	var dir := "user://w1_music_map_test"
	var abs_dir := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	store.directory = dir
	var corrupt: String = store.cache_file("badzstd")
	var f := FileAccess.open(corrupt, FileAccess.WRITE)
	f.store_string("not zstd data")
	f.close()
	var loaded_bad = store._load("badzstd")
	var exists_bad := FileAccess.file_exists(corrupt)
	check(loaded_bad == null and not exists_bad, "music_map_store deletes corrupt zstd cache (err=%d exists=%s)" % [FileAccess.get_open_error(), exists_bad])
	var tmp: String = store.cache_file("keep") + ".tmp"
	var ft := FileAccess.open(tmp, FileAccess.WRITE)
	ft.store_string("leftover")
	ft.close()
	var good: String = store.cache_file("map_000")
	var fg := FileAccess.open(good, FileAccess.WRITE)
	fg.store_string("x")
	fg.close()
	for i in range(1, store.LIMIT + 1):
		var extra: String = store.cache_file("map_%03d" % i)
		var fe := FileAccess.open(extra, FileAccess.WRITE)
		fe.store_string("y")
		fe.close()
	if OS.get_name() == "Linux":
		OS.execute("touch", ["-d", "@1000", ProjectSettings.globalize_path(good)])
	store._prune(good)
	var remaining_maps := 0
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".map"):
			remaining_maps += 1
	check(FileAccess.file_exists(good) and remaining_maps == store.LIMIT and FileAccess.file_exists(tmp), "music_map_store prune preserves keep_path and ignores tmp above LIMIT")
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(abs_dir.path_join(name))
	DirAccess.remove_absolute(abs_dir)


func _check_popup_dismiss() -> void:
	var vp := SubViewport.new()
	vp.gui_embed_subwindows = true
	vp.size = Vector2i(400, 400)
	root.add_child(vp)
	var parent_popup := Popup.new()
	parent_popup.position = Vector2i(10, 10)
	parent_popup.size = Vector2i(200, 200)
	vp.add_child(parent_popup)
	parent_popup.show()
	var child_popup := Popup.new()
	child_popup.position = Vector2i(150, 150)
	child_popup.size = Vector2i(150, 150)
	vp.add_child(child_popup)
	child_popup.show()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(260, 260)
	check(not PopupDismiss.outside_press(vp, ev) and parent_popup.visible and child_popup.visible, "popup_dismiss keeps stacked popups open on click inside child")
	ev.position = Vector2(380, 380)
	check(PopupDismiss.outside_press(vp, ev) and not parent_popup.visible and not child_popup.visible, "popup_dismiss hides popups on outside click")
	vp.queue_free()


func _check_ui_widgets() -> void:
	var s := root.get_node("Settings")
	var prev_dynamic: bool = s.dynamic_accent
	var prev_accent: Color = s.accent_color
	var prev_media: Color = s.media_accent_color
	var prev_zoom: float = s.picture_zoom
	var prev_size: float = s.screen_size
	var dd = load("res://scripts/dropdown.gd").new()
	dd.title = "Empty"
	dd.setting = &"projection"
	root.add_child(dd)
	await process_frame
	check(dd.button.selected == -1, "dropdown handles empty options cleanly")
	dd.queue_free()
	var sw = load("res://scripts/switch.gd").new()
	sw.title = "Test"
	sw.setting = &"hide_menu_on_play"
	var prev_hide: bool = s.hide_menu_on_play
	root.add_child(sw)
	await process_frame
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	sw._on_row_input(rel)
	check(s.hide_menu_on_play == prev_hide, "switch ignores stray mouse release without prior press")
	sw.queue_free()
	var ac = load("res://scripts/accent_choice.gd").new()
	ac.title = "Accent"
	ac.setting = &"accent_color"
	var custom_row := Control.new()
	ac.custom_row = custom_row
	root.add_child(custom_row)
	root.add_child(ac)
	await process_frame
	s.apply("accent_color", Color(0.13, 0.77, 0.33, 1.0))
	ac._pull()
	check(ac.custom_button.button_pressed and custom_row.visible, "accent_choice opens custom row for non-preset")
	s.apply("accent_color", VpxTheme.ACCENT_PRESETS[0][1])
	ac._pull()
	check(not ac.custom_button.button_pressed and not custom_row.visible, "accent_choice clears custom_button when switching to preset")
	ac.queue_free()
	custom_row.queue_free()
	var cust = load("res://scripts/accent_custom.gd").new()
	cust.title = "Custom"
	cust.setting = &"accent_color"
	root.add_child(cust)
	await process_frame
	s.media_accent_color = Color(0.9, 0.1, 0.1, 1.0)
	s.apply("accent_color", VpxTheme.ACCENT_PRESETS[0][1])
	s.apply("dynamic_accent", true)
	var ac_flash = load("res://scripts/accent_choice.gd").new()
	ac_flash.title = "AccentFlash"
	ac_flash.setting = &"accent_color"
	var flash_row := Control.new()
	ac_flash.custom_row = flash_row
	root.add_child(flash_row)
	root.add_child(ac_flash)
	await process_frame
	ac_flash.custom_button.set_pressed_no_signal(true)
	flash_row.visible = true
	var toggles := [0]
	flash_row.visibility_changed.connect(func() -> void: toggles[0] += 1)
	cust.hue_slider.value = 0.42
	cust.saturation_slider.value = 0.75
	cust.brightness_slider.value = 0.85
	cust._commit()
	check(not s.dynamic_accent and flash_row.visible and toggles[0] == 0, "accent_custom commit disables dynamic_accent without toggling custom_row")
	ac_flash.queue_free()
	flash_row.queue_free()
	var committed_accent: Color = s.accent_color
	cust.dragging = true
	cust.hue_slider.value = 0.85
	VpxTheme.set_accent(cust._picked())
	cust.hide()
	await process_frame
	check(not cust.dragging and VpxTheme.ACCENT.is_equal_approx(committed_accent) and cust.shown.is_equal_approx(committed_accent), "accent_custom reverts preview accent when hidden mid-drag")
	s.apply("dynamic_accent", true)
	cust.hue_slider.drag_ended.emit(false)
	check(s.dynamic_accent, "accent_custom ignores stray drag_ended after hide")
	s.apply("dynamic_accent", false)
	cust.queue_free()
	var ret = load("res://scripts/reticle.gd").new()
	root.add_child(ret)
	await process_frame
	check(not ret.visible and not ret.is_processing(), "reticle starts hidden and disables _process when idle")
	var mot := InputEventMouseMotion.new()
	mot.position = Vector2(50, 50)
	ret._input(mot)
	check(ret.visible and ret.is_processing(), "reticle wakes immediately on valid motion")
	ret.queue_free()
	var lg = load("res://scripts/level_gauge.gd").new()
	var zi = load("res://scripts/zoom_indicator.gd").new()
	check(not lg.accepts_input and not zi.accepts_input, "level_gauge and zoom_indicator disable input")
	lg.free()
	zi.free()
	var zc = load("res://scripts/zoom_control.gd").new()
	zc.title = "Zoom"
	zc.setting = &"picture_zoom"
	zc.min_value = s.ZOOM_MIN
	zc.max_value = s.ZOOM_MAX
	zc.step = 0.05
	root.add_child(zc)
	await process_frame
	var changed_hits := [0]
	var on_chg := func() -> void: changed_hits[0] += 1
	s.changed.connect(on_chg)
	zc._release()
	check(changed_hits[0] == 0, "zoom_control _release is a no-op when inactive")
	s.changed.disconnect(on_chg)
	zc.queue_free()
	var zc_size = load("res://scripts/zoom_control.gd").new()
	zc_size.title = "Size"
	zc_size.setting = &"screen_size"
	zc_size.min_value = 20.0
	zc_size.max_value = 140.0
	zc_size.step = 5.0
	s.preview_screen_size(60.0)
	s.commit()
	root.add_child(zc_size)
	await process_frame
	var plus_btn: Button = null
	for child in zc_size.get_children():
		if child is Button and child.text == "+":
			plus_btn = child
	if plus_btn != null:
		plus_btn.button_down.emit()
		zc_size._process(0.1)
		check(is_equal_approx(s.screen_size, 65.0), "zoom_control click does not double-step before repeat delay")
		zc_size._process(0.5)
		check(s.screen_size > 65.0, "zoom_control hold ramps after repeat delay")
		zc_size._release()
	else:
		check(false, "zoom_control plus button found")
	zc_size.queue_free()
	var mm = load("res://scripts/mirror_mode.gd").new()
	root.add_child(mm)
	await process_frame
	mm.screen_rect = Rect2(10, 10, 200, 56)
	var mm_mot := InputEventMouseMotion.new()
	mm_mot.position = Vector2(20, 20)
	mm.handle_input(mm_mot)
	var was_hovered: bool = mm.hovered
	mm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(was_hovered and not mm.hovered and not mm.held and mm.render_target_update_mode == SubViewport.UPDATE_ONCE, "mirror_mode clears hover and queues redraw on focus out")
	var mm_presses := [0]
	mm.button.pressed.connect(func() -> void: mm_presses[0] += 1)
	var mm_down := InputEventMouseButton.new()
	mm_down.button_index = MOUSE_BUTTON_LEFT
	mm_down.pressed = true
	mm_down.position = Vector2(20, 20)
	mm.handle_input(mm_down)
	mm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var after_focus_mode: int = mm.button.get_draw_mode()
	var mm_up := InputEventMouseButton.new()
	mm_up.button_index = MOUSE_BUTTON_LEFT
	mm_up.pressed = false
	mm_up.position = Vector2(20, 20)
	mm.handle_input(mm_up)
	check(not mm.held and mm.hovered and after_focus_mode == BaseButton.DRAW_NORMAL and mm_presses[0] == 0, "mirror_mode cancels held press on focus out without firing pressed")
	mm.handle_input(mm_down)
	var mm_drag_out := InputEventMouseMotion.new()
	mm_drag_out.position = Vector2(500, 500)
	mm.handle_input(mm_drag_out)
	mm._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	after_focus_mode = mm.button.get_draw_mode()
	mm.handle_input(mm_up)
	check(not mm.held and mm.hovered and after_focus_mode == BaseButton.DRAW_NORMAL and mm_presses[0] == 0, "mirror_mode cancels dragged-outside press on focus out without firing pressed")
	mm.queue_free()
	s.media_accent_color = prev_media
	s.apply("accent_color", prev_accent)
	s.apply("dynamic_accent", prev_dynamic)
	s.preview_zoom(prev_zoom)
	s.commit_zoom()
	s.preview_screen_size(prev_size)
	s.commit()
	await process_frame
