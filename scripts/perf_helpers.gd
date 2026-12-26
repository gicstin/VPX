class_name PerfHelpers
extends RefCounted


static var _audio_sigs := {}
static var _network_cls: Script
const WEB_DIRECT_EXTENSIONS := ["mp4", "mkv", "webm", "mov", "m4v", "ts", "m3u8", "mpd", "avi", "wmv", "flv", "mpg", "mpeg", "jpg", "jpeg", "png", "webp", "mp3", "flac", "wav", "ogg", "opus", "oga", "m4a", "aac", "mka", "ac3", "eac3", "dts", "wma", "aiff", "aif", "m4b", "aob", "dsf"]
static var _config_save_task := -1
static var _last_desktop_screen := -1
static var _last_desktop_rate := 0.0
static var _last_desktop_playback := 0
static var _last_screen_poll_msec := -1000
static var _al_cache := {}


static func _al(key: StringName) -> Node:
	var n: Variant = _al_cache.get(key)
	if is_instance_valid(n):
		return n
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var found := tree.root.get_node_or_null(NodePath(key))
	if found != null:
		_al_cache[key] = found
	return found


static func desktop_refresh_rate() -> float:
	if DisplayServer.get_name() == "headless":
		return 60.0
	var screen := DisplayServer.window_get_current_screen()
	var hz := DisplayServer.screen_get_refresh_rate(screen)
	return hz if hz > 20.0 else 60.0


static func sync_desktop_refresh_rate(playback: Object, desktop_mode: bool) -> void:
	if not desktop_mode or playback == null or DisplayServer.get_name() == "headless":
		return
	var now := Time.get_ticks_msec()
	var pid := playback.get_instance_id()
	if pid == _last_desktop_playback and now - _last_screen_poll_msec < 250:
		return
	_last_screen_poll_msec = now
	var screen := DisplayServer.window_get_current_screen()
	if pid == _last_desktop_playback and screen == _last_desktop_screen and _last_desktop_rate > 0.0:
		return
	_last_desktop_playback = pid
	_last_desktop_screen = screen
	var hz := DisplayServer.screen_get_refresh_rate(screen)
	_last_desktop_rate = hz if hz > 20.0 else 60.0
	playback.call("set_display_rate", _last_desktop_rate)


static func wait_config_save() -> void:
	if _config_save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_config_save_task)
		_config_save_task = -1


static func start_config_save(window_session: Dictionary, persisted: Dictionary, placement_ver: int, depth_ver: int, config_path: String) -> void:
	wait_config_save()
	var ws := window_session.duplicate(true)
	var log_node := _al(&"Log")
	_config_save_task = WorkerThreadPool.add_task(func() -> void:
		var err := save_config_snapshot(ws, persisted, placement_ver, depth_ver, config_path)
		if err != OK and log_node != null:
			log_node.call_deferred("warn", "settings: cannot save: " + error_string(err)))


static func viewport_disabled(node: Node) -> bool:
	var vp := node.get_viewport()
	return vp is SubViewport and (vp as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED


static func is_heavy_video(player: Object) -> bool:
	if player == null or player.get("playback") == null or bool(player.get("paused")) or not player.call("is_playing") or bool(player.call("is_image")):
		return false
	var tex: Texture2D = player.call("get_video_texture")
	return tex != null and tex.get_width() >= 3840


static func apply_desktop_pacing() -> void:
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		Engine.max_fps = 0
		return
	var hz := DisplayServer.screen_get_refresh_rate()
	Engine.max_fps = roundi(hz) if hz > 20.0 else 60


static func audio_processing_sig(playback: Object, viz: bool) -> String:
	var s := _al(&"Settings")
	return "%d|%s|%s|%d|%d|%d|%d|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		playback.get_instance_id(), str(s.spatial_audio), str(s.audio_mono),
		1 if s.dialogue_boost else 0, s.audio_filter, 1 if viz else 0,
		s.stereo_mode, str(s.stereo_tracked), str(s.spatial_preset),
		str(s.spatial_overrides), str(s.stereo_angle), str(s.stereo_amount),
		str(s.crossfeed_db), str(s.crossfeed_hz), str(s.air_db),
		str(s.head_width_cm), str(s.room_amount), str(s.stereo_distance),
		str(s.bass_translate), str(s.upmix_centre), str(s.upmix_ambience)
	]


static func should_update_listener(panel_open: bool, playback: Object) -> bool:
	if panel_open:
		return true
	if playback == null:
		return false
	var s := _al(&"Settings")
	return s.spatial_audio or (s.stereo_mode != 0 and s.stereo_tracked)


static func apply_audio_processing(playback: Object, viz: bool) -> void:
	if playback == null:
		return
	var s := _al(&"Settings")
	var id := playback.get_instance_id()
	var sig := audio_processing_sig(playback, viz)
	if str(_audio_sigs.get(id, "")) == sig:
		return
	if _audio_sigs.size() > 8:
		_audio_sigs.clear()
	_audio_sigs[id] = sig
	playback.set_spatial_audio(s.spatial_audio)
	if playback.has_method("set_spatial_params"):
		playback.set_spatial_params(s.spatial_values().merged(s.stereo_values()))
	playback.set_audio_mono(s.audio_mono)
	playback.set_dialogue_boost(1.0 if s.dialogue_boost else 0.0)
	playback.set_audio_filter(s.audio_filter)
	if playback.has_method("set_visualizer_enabled"):
		playback.set_visualizer_enabled(viz)


static func add_glass_copy(parent: Node) -> BackBufferCopy:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	copy.visible = false
	parent.add_child(copy)
	return copy


static func sync_glass_copy(copy: BackBufferCopy, menu_rect: Control, osd_rect: Control, radial_rect: Control) -> void:
	if copy == null:
		return
	var any := false
	var bounds := Rect2()
	for rect_ctrl: Control in [menu_rect, osd_rect, radial_rect]:
		if rect_ctrl != null and rect_ctrl.visible:
			var r := rect_ctrl.get_rect()
			if r.size.x > 0.0 and r.size.y > 0.0:
				bounds = r if not any else bounds.merge(r)
				any = true
	copy.visible = any
	if not any:
		return
	var grown := bounds.grow(24.0)
	var vp := copy.get_viewport()
	if vp != null:
		grown = grown.intersection(vp.get_visible_rect())
	if grown.size.x > 0.0 and grown.size.y > 0.0:
		if copy.copy_mode != BackBufferCopy.COPY_MODE_RECT:
			copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
		if not copy.rect.is_equal_approx(grown):
			copy.rect = grown
	else:
		copy.visible = false


static func sync_ui_calibration(rows: Dictionary) -> void:
	if rows.is_empty():
		return
	var s := _al(&"Settings")
	rows["equirect_fov"].visible = s.projection == s.ProjectionMode.EQUIRECT_180
	rows["lens_k1"].visible = s.projection == s.ProjectionMode.FISHEYE
	rows["lens_k2"].visible = s.projection == s.ProjectionMode.FISHEYE
	rows["eye_roll"].visible = s.stereo != s.Stereo.MONO


static func on_ui_opened(ui: Node) -> void:
	ui.call("_sync")
	ui.call("_refresh_rename")
	ui.call("_refresh_cards")
	ui.call("show_main")
	if _al(&"Settings").rail_collapsed:
		ui.set("rail_open", false)
		ui.set("rail_suppressed", false)
		ui.set("rail_hover_time", 0.0)
		ui.set("rail_away_time", 0.0)
		ui.set("rail_width", ui.call("_rail_collapsed_width"))
		ui.call("_layout_rail")


static func make_music_visualizer(main: Node) -> Node3D:
	var visualizer: Node3D = load("res://scripts/music_visualizer.gd").new()
	visualizer.field = main.resonance_field
	visualizer.player = main.player
	visualizer.camera = main.camera
	visualizer.menu = main.panel
	visualizer.desktop_rect = main.photo_bar.root.spectrum_view if main.desktop_mode else main.music_panel.view.spectrum_view
	main.add_child(visualizer)
	return visualizer


static func update_listener(main: Node) -> void:
	var panel: Object = main.get("panel")
	var ui: Object = main.get("ui")
	var player: Object = main.get("player")
	var panel_open: bool = panel != null and bool(panel.call("is_open"))
	var playback: Object = player.get("playback")
	if not should_update_listener(panel_open, playback):
		return
	var raw: Basis = main.call("_raw_listener_basis")
	var calibrated := (Basis(Vector3.UP, deg_to_rad(_al(&"Settings").spatial_yaw_offset)) * raw).orthonormalized()
	var preview_rad := 0.0
	var sc: Object = ui.get("_spatial_controls") if ui != null else null
	if sc != null and sc.get("stage") != null:
		var fwd := -calibrated.z
		var stage: Object = sc.get("stage")
		stage.call("set_head_yaw", atan2(fwd.x, -fwd.z))
		if panel_open and bool(stage.call("is_visible_in_tree")):
			preview_rad = float(stage.get("radar").get("preview_yaw"))
	if playback == null:
		return
	var listener := (Basis(Vector3.UP, -preview_rad) * calibrated).orthonormalized() if absf(preview_rad) > 0.0001 else calibrated
	playback.call("set_listener_orientation", listener)


static func snap_seek_mark(bookmarks: Variant, chapters: Array, local_x: float, bar_w: float, length: float, prev_snapped: float) -> float:
	var snapped := -1.0
	var best_px := INF
	for mark: float in bookmarks:
		var px := absf(local_x - clampf(mark / length, 0.0, 1.0) * bar_w)
		if px < (16.0 if is_equal_approx(mark, prev_snapped) else 12.0) and px < best_px:
			best_px = px
			snapped = mark
	if snapped < 0.0:
		for ch: Dictionary in chapters:
			var st := float(ch["start"])
			if st <= 0.5:
				continue
			var px := absf(local_x - clampf(st / length, 0.0, 1.0) * bar_w)
			if px < (16.0 if is_equal_approx(st, prev_snapped) else 12.0) and px < best_px:
				best_px = px
				snapped = st
	return snapped


static func update_visualizer_spectrum(viz: Object, silent: bool, visual_changed: bool, next_scope: bool) -> void:
	var spectrum: Object = viz.get("spectrum")
	if bool(spectrum.get("oscilloscope")) != next_scope:
		visual_changed = true
	var levels: PackedFloat32Array = viz.get("levels")
	spectrum.set("levels", levels)
	spectrum.set("oscilloscope", next_scope)
	var player: Object = viz.get("player")
	var mp := str(player.get("music_path"))
	var title_path := mp if not mp.is_empty() else str(player.get("current_path"))
	if title_path != str(viz.get("last_title_path")):
		viz.set("last_title_path", title_path)
		viz.set("cached_title", title_path.get_file().get_basename())
		visual_changed = true
	spectrum.set("title", str(viz.get("cached_title")))
	if bool(viz.get("enabled")):
		var quiet := silent and not visual_changed
		if quiet:
			for v in levels:
				if v > 0.001:
					quiet = false
					break
		if not quiet:
			spectrum.call("queue_redraw")


static func tick_ui_timers(ui: Node, delta: float, stats_interval: float) -> void:
	var ct := float(ui.get("clock_timer")) + delta
	if ct >= 1.0:
		ct = 0.0
		ui.call("_update_clock")
	ui.set("clock_timer", ct)
	var st := float(ui.get("stats_timer")) + delta
	if st >= stats_interval:
		st = 0.0
		ui.call("_update_stats")
	ui.set("stats_timer", st)
	ui.call("_update_fling", delta)
	ui.call("_update_scan_hint")
	ui.call("_update_refocus")
	var srch := float(ui.get("search_timer"))
	if srch >= 0.0:
		srch -= delta
		ui.set("search_timer", srch)
		if srch < 0.0:
			ui.call("refresh_directory")
	var prio := float(ui.get("prioritize_timer"))
	if prio >= 0.0:
		prio -= delta
		ui.set("prioritize_timer", prio)
		if prio < 0.0:
			_al(&"MediaInfo").prioritize(ui.call("_visible_paths"))


static func mini_player_unchanged(mp: Variant, player: Variant, radio_active: bool) -> bool:
	var s := _al(&"Settings")
	var lib := _al(&"Library")
	var mi := _al(&"MediaInfo")
	var pos_val: float = mp.progress.value if mp.seeking else player.stream_position
	var len_val: float = player.get_stream_length()
	var r: Node = player._radio
	var tex: Texture2D = r.artwork if radio_active and r != null else mi.thumbnail(mp.path)
	var tracks: Node = player.tracks
	var win: Window = mp.get_window()
	var sig := [mp.path, radio_active, r.metadata.duplicate() if radio_active and r != null else {}, mp.picture, mp.cover_mode, mp.ui_factor, mp.size, player.paused, player.is_playing(), player.playback != null, player.can_seek(), player.is_live(), player.is_image(), player._audio_only_playing(), int(len_val), s.muted, s.volume, mp.adjusting_volume, mp.seeking, win.always_on_top, mp.visualizer_mode, s.music_visualizer_mode, tex, lib.is_favorite(mp.path), tracks.subtitle_choice, tracks.subtitle_tracks.size(), mp.quality_timer <= 0.0, VpxTheme.ACCENT, VpxTheme.text_size, mp.hint_remaining > 0.0, mp.visualizer_menu.visible, mp.subtitle_menu.visible, mp.window_menu.visible, mp.toolbar_alpha, mp.content_expansion, mp.pointer_inside, mp.keyboard_mode]
	if sig == mp._refresh_sig:
		if not mp.seeking:
			mp.progress.set_value_no_signal(pos_val)
		var pos_sec := int(pos_val)
		if pos_sec != mp._last_clock_sec:
			mp._last_clock_sec = pos_sec
			mp.clock.text = mp._time(pos_val)
		if mp.spectrum.visible:
			var visualizer: Node = mp.desktop.main.music_visualizer
			mp.spectrum.levels = visualizer.spectrum.levels
			mp.spectrum.wave = visualizer.spectrum.wave
			if not player.paused and player.is_playing():
				mp.spectrum.queue_redraw()
		mp._update_captions()
		mp._update_transport()
		return true
	mp._refresh_sig = sig
	mp._last_clock_sec = int(pos_val)
	return false


static func save_config_snapshot(window_session: Dictionary, persisted: Dictionary, placement_ver: int, depth_ver: int, config_path: String) -> Error:
	var config := ConfigFile.new()
	config.set_value("window", "session", window_session)
	for key in persisted:
		config.set_value("player", key, persisted[key])
	config.set_value("player", "screen_placement_version", placement_ver)
	config.set_value("player", "subtitle_depth_version", depth_ver)
	var tmp := config_path + ".tmp"
	var error := config.save(tmp)
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(config_path))
	return error


static func init_startup_profile(active_runtime := "__init__") -> void:
	var args := OS.get_cmdline_args()
	var xr_mode := ""
	for i in args.size():
		if args[i] == "--xr-mode" and i + 1 < args.size():
			xr_mode = args[i + 1].to_lower()
		elif args[i].begins_with("--xr-mode="):
			xr_mode = args[i].substr(10).to_lower()
	var want_xr := OS.has_environment("VPX_WANT_XR") or xr_mode == "on"
	var settings_node := _al(&"Settings")
	var prefer_desktop := bool(settings_node.get("prefer_desktop")) if settings_node != null else false
	var desktop_requested := "--desktop" in OS.get_cmdline_user_args() or xr_mode == "off" or (prefer_desktop and not want_xr)
	if desktop_requested:
		VpxTheme.set_profile(false)
		return
	if not want_xr:
		var xr := XRServer.find_interface("OpenXR")
		if xr == null or not xr.is_initialized():
			VpxTheme.set_profile(false)
			return
	if active_runtime != "__init__" and active_runtime.is_empty():
		var xr := XRServer.find_interface("OpenXR")
		if xr == null or not xr.is_initialized():
			VpxTheme.set_profile(false)


static func ensure_radial_menu(main: Node) -> Node3D:
	var rm: Node3D = main.get("_radial_menu")
	if rm != null:
		return rm
	rm = load("res://scripts/vr_radial_menu.gd").new()
	rm.set("desktop_mode", bool(main.get("desktop_mode")))
	rm.set("menu_provider", Callable(main, "_build_radial_menu"))
	rm.connect("action_triggered", Callable(main, "_run_radial_action"))
	rm.connect("slice_changed", func(_idx: int) -> void:
		if not bool(main.get("desktop_mode")):
			var h: Variant = main.call("_radial_haptic_hand")
			if h != null:
				h.call("pulse", h.get("PULSE_HOVER")))
	rm.connect("hub_hover_changed", func(_hov: bool) -> void:
		if not bool(main.get("desktop_mode")):
			var h: Variant = main.call("_radial_haptic_hand")
			if h != null:
				h.call("pulse", h.get("PULSE_HOVER")))
	main.set("_radial_menu", rm)
	main.add_child(rm)
	for path in ["Origin/Left", "Origin/Right"]:
		var ctrl := main.get_node_or_null(path)
		if ctrl != null:
			ctrl.set("radial_menu", rm)
	var dv: Variant = main.get("desktop_view")
	if dv != null and dv.has_method("bind_radial_menu"):
		dv.call("bind_radial_menu", rm)
	return rm


static func ensure_subtitle_view(main: Node) -> Node3D:
	var sv: Node3D = main.get("_subtitle_view")
	if sv != null:
		return sv
	sv = load("res://scripts/subtitle_view.gd").new()
	sv.set("player", main.get("player"))
	sv.set("screen", main.get("screen"))
	sv.set("camera", main.get("camera"))
	sv.set("origin", main.get_node_or_null("Origin"))
	var vl: Variant = main.get("_video_layer")
	if vl != null:
		sv.set("video_layer", vl)
		vl.set("subtitle_view", sv)
	main.set("_subtitle_view", sv)
	main.add_child(sv)
	if main.has_method("_update_subtitle_clearance"):
		main.call("_update_subtitle_clearance")
	return sv


static func ensure_video_layer(main: Node) -> Node:
	var vl: Node = main.get("_video_layer")
	if vl != null:
		return vl
	vl = load("res://scripts/video_layer.gd").new()
	vl.set("player", main.get("player"))
	var scr: Node = main.get("screen")
	vl.set("screen", scr)
	vl.set("menu_panel", main.get("panel"))
	var sv: Node3D = ensure_subtitle_view(main)
	vl.set("subtitle_view", sv)
	vl.set("origin", main.get_node_or_null("Origin"))
	vl.set("xr_active", not bool(main.get("desktop_mode")))
	vl.set("force_offscreen", OS.has_environment("VPX_LAYER_DEBUG"))
	main.set("_video_layer", vl)
	main.add_child(vl)
	sv.set("video_layer", vl)
	scr.set("video_layer", vl)
	var log_node := _al(&"Log")
	if log_node != null:
		log_node.call("bind_render_state", scr, vl)
	return vl


static func ensure_help_card(main: Node) -> Node3D:
	var hc: Node3D = main.get("_help_card")
	if hc != null:
		return hc
	hc = load("res://scripts/help_card.gd").new()
	hc.name = "HelpCard"
	hc.set("player", main.get("player"))
	main.set("_help_card", hc)
	main.add_child(hc)
	return hc


static func ensure_recovery(ui: Control) -> Control:
	var rec: Control = ui.get("_recovery")
	if rec != null:
		return rec
	rec = load("res://scripts/playback_recovery.gd").new()
	rec.set("ui", ui)
	rec.set("player", ui.get("player"))
	ui.set("_recovery", rec)
	ui.add_child(rec)
	return rec


static func ensure_previews(ui: Control) -> Node:
	var prev: Node = ui.get("_previews")
	if prev != null:
		return prev
	prev = load("res://scripts/seek_previews.gd").new()
	ui.set("_previews", prev)
	var host: Node = ui.get("previews_host")
	(host if is_instance_valid(host) else ui).add_child(prev)
	prev.connect("ready_for", Callable(ui, "_on_preview_ready"))
	prev.connect("cleared", Callable(ui, "_on_preview_cleared"))
	return prev


static func ensure_marks(ui: Control) -> Control:
	var m: Control = ui.get("_marks")
	if m != null:
		return m
	m = load("res://scripts/seek_marks.gd").new()
	ui.set("_marks", m)
	var slider: Range = ui.get("seek_slider")
	slider.add_child(m)
	m.connect("mark_hovered", Callable(ui, "_on_mark_hovered"))
	m.connect("mark_selected", Callable(ui, "_on_mark_selected"))
	m.connect("mouse_entered", func() -> void: ui.set("marks_hover_active", true))
	m.connect("mouse_exited", func() -> void:
		ui.set("marks_hover_active", false)
		ui.call_deferred("_maybe_hide_seek_bubble"))
	return m


static func bind_desktop_radial(dv: CanvasLayer, rm: Node3D) -> void:
	var rect: TextureRect = dv.get("radial_rect")
	if rect == null:
		rect = dv.call("_texture_rect", null)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.visible = false
		var glass: ShaderMaterial = dv.call("_make_glass_material", 10.0, 0.22, 0.14)
		rect.material = glass
		dv.set("radial_rect", rect)
		dv.set("radial_glass", glass)
		dv.add_child(rect)
	if rm != null:
		rm.quad.visible = false
		rect.texture = rm.viewport.get_texture()


static func ensure_desktop_previews(dv: CanvasLayer) -> Node:
	var prev: Node = dv.get("_previews")
	if prev != null:
		return prev
	var ui_vp: Node = dv.get("ui_viewport")
	if ui_vp == null:
		return null
	prev = ui_vp.get_node("UI").get("previews")
	dv.set("_previews", prev)
	if prev != null:
		prev.connect("ready_for", Callable(dv, "_on_preview_ready"))
	return prev


static func ensure_web(ui: Node) -> Node:
	var w: Node = ui.get("_web")
	if w != null:
		return w
	w = load("res://scripts/web_video.gd").new()
	ui.set("_web", w)
	ui.add_child(w)
	w.connect("probed", Callable(ui, "_refresh_integrations"))
	w.connect("install_finished", func(ok: bool, message: String) -> void:
		ui.set("network_status", message if not ok else "")
		ui.call("_refresh_integrations")
		var s := _al(&"Settings")
		if s != null and int(s.get("library_source")) == int(s.get("LibrarySource").NETWORK):
			ui.call("refresh_directory"))
	return w


static func ensure_auto_crop(player: Node) -> Node:
	var ac: Node = player.get("_auto_crop")
	if ac != null:
		return ac
	ac = load("res://scripts/auto_crop.gd").new()
	player.set("_auto_crop", ac)
	player.add_child(ac)
	ac.connect("detected", Callable(player, "_on_crop_detected"))
	return ac


static func ensure_radio(player: Node) -> Node:
	var r: Node = player.get("_radio")
	if r != null:
		return r
	r = load("res://scripts/radio_metadata.gd").new()
	player.set("_radio", r)
	player.add_child(r)
	r.connect("changed", func() -> void: player.emit_signal("music_metadata_changed"))
	return r


static func prune_cache_dir(base_dir: String, stamp_file: String, keep: int) -> void:
	var root := ProjectSettings.globalize_path(base_dir)
	var dir := DirAccess.open(root)
	if dir == null:
		return
	var stamped := []
	for name in dir.get_directories():
		var folder := root.path_join(name)
		var target := folder.path_join(stamp_file) if not stamp_file.is_empty() else folder
		var mtime := FileAccess.get_modified_time(target)
		if mtime == 0 and target != folder:
			mtime = FileAccess.get_modified_time(folder)
		stamped.append([mtime, folder])
	if stamped.size() <= keep:
		return
	stamped.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for index in range(keep, stamped.size()):
		var folder: String = stamped[index][1]
		clear_dir(folder)
		DirAccess.remove_absolute(folder)


static func clear_dir(target: String) -> void:
	var dir := DirAccess.open(target)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(target.path_join(name))


static func web_needs_resolve(url: String) -> bool:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		return false
	var authority := url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	var host := authority.get_slice("@", authority.count("@")).get_slice(":", 0).to_lower()
	if host == "localhost" or host.ends_with(".local") or host.begins_with("10.") or host.begins_with("192.168.") or host.begins_with("127."):
		return false
	if host.begins_with("172.") and int(host.get_slice(".", 1)) >= 16 and int(host.get_slice(".", 1)) <= 31:
		return false
	return url.get_slice("?", 0).get_slice("#", 0).get_file().get_extension().to_lower() not in WEB_DIRECT_EXTENSIONS


static func network_script() -> Script:
	if _network_cls == null:
		_network_cls = load("res://scripts/network.gd")
	return _network_cls


static func ensure_network(ui: Control) -> Node:
	var net: Node = ui.get("_network")
	if net != null:
		return net
	net = network_script().new()
	ui.set("_network", net)
	ui.add_child(net)
	var s := _al(&"Settings")
	net.connect("servers_changed", func() -> void:
		if int(s.get("library_source")) == int(s.get("LibrarySource").NETWORK) and ui.get("dlna_stack").is_empty():
			ui.call("refresh_directory"))
	net.connect("mounted", func(url: String, path: String) -> void:
		var rec: Variant = ui.get("recovery")
		if rec.mount_source != url:
			return
		rec.mount_source = ""
		ui.set("network_status", "")
		rec.complete(false)
		if bool(net.get("mounted_is_directory")):
			ui.call("open_directory", path)
			return
		ui.call("open_directory", path.get_base_dir())
		ui.call("_request_playlist", path)
		ui.call("open_media", path))
	net.connect("mount_failed", func(url: String, message: String) -> void:
		var rec: Variant = ui.get("recovery")
		if rec.mount_source != url:
			return
		rec.mount_source = ""
		rec.fail("Could not connect to this share. Check that its server and drive are available, then retry.", message, "connection")
		var cls := network_script()
		ui.set("network_status", "Could not open %s: %s" % [cls.display_name(cls.strip_password(url)), message])
		if int(s.get("library_source")) == int(s.get("LibrarySource").NETWORK):
			ui.call("refresh_directory"))
	return net


static func ensure_resonance_field(main: Node) -> Node3D:
	var rf: Node3D = main.get("_resonance_field")
	if rf != null:
		return rf
	rf = load("res://scripts/resonance_field.gd").new()
	rf.set("vr_zoom", not bool(main.get("desktop_mode")))
	rf.set("camera", main.get("camera"))
	rf.set("anchor", main.get("screen_anchor"))
	rf.set("audio_anchor", main.get("screen"))
	rf.set("menu", main.get("panel"))
	rf.set("player", main.get("player"))
	main.set("_resonance_field", rf)
	main.add_child(rf)
	rf.connect("activity_changed", Callable(main, "_apply_settings"))
	var room: Node = main.get("_room")
	if room != null:
		room.set("resonance", rf)
	var pano: Node = main.get("_panorama_scene")
	if pano != null:
		pano.set("resonance", rf)
	for path in ["Origin/Left", "Origin/Right"]:
		var ctrl := main.get_node_or_null(path)
		if ctrl != null:
			ctrl.set("visualizer", rf)
	return rf
