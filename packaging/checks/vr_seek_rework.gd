extends SceneTree

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func frames(count := 3) -> void:
	for _i in count:
		await process_frame


func _gen_video(path: String, args: PackedStringArray) -> bool:
	var out: Array = []
	return OS.execute("ffmpeg", args, out, true) == 0


func _ray_to_px(bar: Node3D, px: Vector2) -> Dictionary:
	var csize: Vector2 = bar.canvas.CANVAS_SIZE
	var local_pt := Vector3((px.x / csize.x - 0.5) * bar.panel_size.x, (0.5 - px.y / csize.y) * bar.panel_size.y, 0.0)
	var world_pt: Vector3 = bar.quad.to_global(local_pt)
	var origin: Vector3 = bar.quad.to_global(local_pt + Vector3(0.0, 0.0, 1.0))
	return {"origin": origin, "dir": (world_pt - origin).normalized()}


func _save_shot(bar: Node3D, out_path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	bar.canvas.queue_redraw()
	bar.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await frames(3)
	var img: Image = bar.viewport.get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(out_path)


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	create_timer(60).timeout.connect(func() -> void: quit(2))
	var save_shots := OS.has_environment("VPX_VR_SEEK_SHOTS")
	var clip := "/tmp/vpx_vr_seek_rework_main.mp4"
	var clip_1kf := "/tmp/vpx_vr_seek_rework_1kf.mp4"
	var clip_sbs := "/tmp/vpx_vr_seek_rework_sbs.mkv"
	var ok_main := _gen_video(clip, PackedStringArray([
		"-hide_banner", "-loglevel", "error",
		"-f", "lavfi", "-i", "testsrc2=size=640x360:rate=24:duration=40",
		"-c:v", "libx264", "-g", "24", "-bf", "2", "-pix_fmt", "yuv420p", "-y", clip,
	]))
	var ok_1kf := _gen_video(clip_1kf, PackedStringArray([
		"-hide_banner", "-loglevel", "error",
		"-f", "lavfi", "-i", "testsrc2=size=320x180:rate=12:duration=12",
		"-c:v", "libx264", "-g", "300", "-pix_fmt", "yuv420p", "-y", clip_1kf,
	]))
	var ok_sbs := _gen_video(clip_sbs, PackedStringArray([
		"-hide_banner", "-loglevel", "error",
		"-f", "lavfi", "-i", "testsrc2=size=1280x640:rate=24:duration=20",
		"-c:v", "libx265", "-x265-params", "keyint=48:bframes=2:log-level=error", "-pix_fmt", "yuv420p10le", "-y", clip_sbs,
	]))
	check(ok_main and ok_1kf and ok_sbs, "generated test videos for VR seek rework")

	await _test_seek_previews(clip, clip_1kf, clip_sbs)
	await _test_vr_seek_bar_and_controller(clip, save_shots)

	for p in [clip, clip_1kf, clip_sbs]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("vr_seek_rework: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_seek_previews(clip: String, clip_1kf: String, clip_sbs: String) -> void:
	var settings := root.get_node("Settings")
	var orig_proj: int = settings.projection
	var orig_stereo: int = settings.stereo
	var player: Node = load("res://scripts/player.gd").new()
	var sp: Node = load("res://scripts/seek_previews.gd").new()
	root.add_child(player)
	root.add_child(sp)
	await frames(2)

	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	check(await player.open(clip, {"paused": true}), "main clip opens for preview test")
	sp.prepare(player)
	var ready_state := {"hits": 0}
	sp.ready_for.connect(func(_p: String) -> void: ready_state["hits"] += 1)
	var owner := Object.new()
	var non_null := 0
	var distinct := {}
	for step in 24:
		var t := 1.0 + float(step) * 1.5
		var tex: Texture2D = sp.frame(t, owner)
		if tex != null:
			non_null += 1
			distinct[tex] = true
		await create_timer(0.03).timeout
	check(ready_state["hits"] > 0 and non_null >= 12 and distinct.size() >= 3, "continuous 30ms scrubbing streams multiple live preview textures without starvation (hits=%d distinct=%d ready=%d)" % [non_null, distinct.size(), ready_state["hits"]])
	var disk_preview_files := 0
	var pdir := DirAccess.open(sp.output_dir)
	if pdir != null:
		for f in pdir.get_files():
			if f.ends_with(".jpg"):
				disk_preview_files += 1
	check(disk_preview_files == 0, "native on-demand scrubbing stays lossless in RAM with zero disk JPEG writes (%d files)" % disk_preview_files)
	for _w in 60:
		if sp.tile_ready:
			break
		await create_timer(0.05).timeout
	check(sp.tile_ready and sp.tile_files.size() >= 10, "native progressive tile strip completes after scrub cooldown (%d tiles)" % sp.tile_files.size())
	var hi_tex: Texture2D = sp.frame(20.0, owner)
	check(hi_tex != null and hi_tex.get_width() == 448 and hi_tex.get_height() == 252, "main seek preview renders at upgraded 448x252 resolution")

	check(await player.open(clip_1kf, {"paused": true}), "single-keyframe clip opens")
	sp.warm(player)
	for _w in 50:
		if sp.tile_ready or sp.tile_failed:
			break
		await create_timer(0.05).timeout
	check(sp.tile_ready and not sp.tile_failed and sp.tile_files.size() >= 5, "single-keyframe clip builds synthetic native preview tiles cleanly (%d)" % sp.tile_files.size())

	settings.projection = settings.ProjectionMode.EQUIRECT_180
	settings.stereo = settings.Stereo.SIDE_BY_SIDE
	check(await player.open(clip_sbs, {"paused": true}), "10-bit HEVC 180 SBS clip opens")
	sp.prepare(player)
	var sbs_tex: Texture2D = null
	for _w in 40:
		sbs_tex = sp.frame(10.0, owner)
		if sbs_tex != null:
			break
		await create_timer(0.05).timeout
	check(sbs_tex != null and sbs_tex.get_width() == sp.FRAME_SIZE.x and sbs_tex.get_height() == sp.FRAME_SIZE.y, "HEVC 10-bit 180 SBS extracts full-size single-eye preview")

	owner.free()
	sp.queue_free()
	player.stop()
	player.queue_free()
	settings.projection = orig_proj
	settings.stereo = orig_stereo
	await frames(2)


func _test_vr_seek_bar_and_controller(clip: String, save_shots: bool) -> void:
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	var orig_previews: bool = settings.seek_previews
	settings.seek_previews = true
	var main_scene := load("res://scenes/main.tscn")
	var main: Node3D = main_scene.instantiate()
	root.add_child(main)
	await frames(4)
	var player: Node = main.player
	check(await player.open(clip, {"paused": true}), "clip opens in Main for VR seek controller check")
	player.seek_to(8.0)
	library.set_pref(clip, "bookmarks", [12.0, 26.0])
	player.rename_bookmark(26.0, "Highlight")

	var bar: Node3D = load("res://scripts/vr_seek_bar.gd").new()
	bar.player = player
	bar.previews = main.ui.previews
	main.add_child(bar)
	main.seek_bar = bar
	main.vr_seek_ctrl.bind(main)
	await frames(2)
	main.panel.visible = false
	main.ui.seek_bubble.visible = false
	check(main.ui.preview_rect.material is ShaderMaterial, "VR menu SeekBubble preview uses rounded corner mask")

	if main.desktop_view != null:
		main.desktop_view.set_process(false)
		main.desktop_view.set_process_input(false)
	var ctrl: XRController3D = main.get_node("Origin/Right")
	var cam: Camera3D = main.camera
	cam.global_position = Vector3(0.0, 1.6, 0.0)
	cam.rotation_degrees = Vector3(30.0, 0.0, 0.0)
	ctrl.trigger_held = true
	main.trigger_help_controller = ctrl
	bar.show_bar(cam, false)
	bar.opacity = 1.0
	await frames(2)
	var to_bar := (bar.global_position - cam.global_position).normalized()
	var gaze := (-cam.global_basis.z).normalized()
	var angle_deg := rad_to_deg(gaze.angle_to(to_bar))
	check(angle_deg < 18.0 and bar.global_position.y > cam.global_position.y, "VRSeekBar follows upward gaze pitch comfortably (offset %.1f deg)" % angle_deg)

	cam.rotation_degrees = Vector3.ZERO
	bar.place(cam)
	await frames(2)
	var mid_px := Vector2(bar.BAR_RECT.position.x + 0.65 * bar.BAR_RECT.size.x, bar.BAR_CENTER_Y)
	var ray_mid := _ray_to_px(bar, mid_px)
	ctrl.global_position = ray_mid.origin
	ctrl.look_at(ray_mid.origin + ray_mid.dir, Vector3.UP)
	ctrl.aim_primed = false
	ctrl.aim_frame = -1
	bar.update_hover(ray_mid.origin, ray_mid.dir)
	if save_shots:
		await _save_shot(bar, "/tmp/vpx_vr_seek_loading.png")
	for _w in 50:
		bar.update_hover(ray_mid.origin, ray_mid.dir)
		if bar.preview_image.texture != null and bar.previews.tile_ready:
			break
		await create_timer(0.05).timeout
	check(bar.preview_image.texture != null, "VRSeekBar displays live preview frame")
	check(bar.preview_image.size == Vector2(448, 252) and bar.preview_card.get("neighbor_left_panel") == null, "VRSeekBar focuses on single large 448x252 main preview with no neighbor cards")
	check("Highlight" in bar.preview_label.text, "VRSeekBar snaps to bookmark and shows name")
	if save_shots:
		await _save_shot(bar, "/tmp/vpx_vr_seek_scrub.png")

	var seen_textures := {}
	for i in 10:
		var frac := 0.10 + float(i) * 0.08
		var px := Vector2(bar.BAR_RECT.position.x + frac * bar.BAR_RECT.size.x, bar.BAR_CENTER_Y)
		var r := _ray_to_px(bar, px)
		ctrl.global_position = r.origin
		ctrl.look_at(r.origin + r.dir, Vector3.UP)
		ctrl.aim_primed = false
		ctrl.aim_frame = -1
		bar.update_hover(r.origin, r.dir)
		bar.scrub_moved = true
		await create_timer(0.07).timeout
		if bar.preview_image.texture != null:
			seen_textures[bar.preview_image.texture] = true
	check(seen_textures.size() >= 4, "fast continuous scrubbing advances preview_image texture cleanly without sticking on first frame (%d distinct)" % seen_textures.size())

	var fine_px := Vector2(bar.BAR_RECT.position.x + 0.5 * bar.BAR_RECT.size.x, bar.BAR_CENTER_Y - 140.0)
	var r_fine := _ray_to_px(bar, fine_px)
	var r_fine2 := _ray_to_px(bar, fine_px + Vector2(18.0, 0.0))
	ctrl.global_position = r_fine2.origin
	ctrl.look_at(r_fine2.origin + r_fine2.dir, Vector3.UP)
	ctrl.aim_primed = false
	ctrl.aim_frame = -1
	bar.update_hover(r_fine.origin, r_fine.dir)
	bar.scrub_moved = true
	bar.update_hover(r_fine2.origin, r_fine2.dir)
	await frames(6)
	check(bar.fine_scrub_active and bar.fine_scrub_scale < 0.7 and bar.fine_label.size.x > 20.0, "vertical offset enters fine scrub smoothly (%.2fx)" % bar.fine_scrub_scale)
	if save_shots:
		await _save_shot(bar, "/tmp/vpx_vr_seek_fine.png")

	var before_nudge: float = bar.seek_time()
	check(main.vr_seek_ctrl.handle_seek_step(main, 10.0) and bar.seek_time() > before_nudge, "thumbstick step nudges VRSeekBar hover target without closing bar")

	settings.seek_previews = false
	check(settings.seek_previews == true, "Settings.seek_previews stays always on even if set false")
	bar._show_preview_frame()
	await frames(2)
	check(not bar.preview_card.compact and not ("Previews off" in bar.preview_label.text), "VRSeekBar never displays Previews off and keeps full preview card")

	await _test_vr_pins_and_dock(main, bar, ctrl, player, save_shots)
	settings.seek_previews = orig_previews
	main.queue_free()
	await frames(2)


func _aim_ctrl(ctrl: XRController3D, ray: Dictionary) -> void:
	ctrl.global_position = ray.origin
	ctrl.look_at(ray.origin + ray.dir, Vector3.UP)
	ctrl.aim_primed = false
	ctrl.aim_frame = -1


func _test_vr_pins_and_dock(main: Node3D, bar: Node3D, ctrl: XRController3D, player: Node, save_shots: bool) -> void:
	var ax_hover_px := Vector2(bar.BAR_RECT.position.x + 0.45 * bar.BAR_RECT.size.x, bar.BAR_CENTER_Y)
	var ray_ax := _ray_to_px(bar, ax_hover_px)
	_aim_ctrl(ctrl, ray_ax)
	bar.update_hover(ray_ax.origin, ray_ax.dir)
	await frames(2)
	check(absf(bar.hover_time - 18.0) < 1.0, "returning laser to timeline after fine scrub re-aligns cursor accurately (%.1fs)" % bar.hover_time)
	var bm_before: int = player.bookmarks().size()
	main.toggle_pause()
	await frames(2)
	check(player.bookmarks().size() == bm_before + 1 and "Pin set" in bar.hint_label.text, "A/X while hovering timeline sets a pin at hovered timestamp with feedback")
	if save_shots:
		await _save_shot(bar, "/tmp/vpx_vr_seek_pin_set.png")
	bar.update_hover(ray_ax.origin, ray_ax.dir)
	await frames(2)
	main.toggle_pause()
	await frames(2)
	check(player.bookmarks().size() == bm_before and "Pin removed" in bar.hint_label.text, "A/X while hovering existing pin removes that pin cleanly")

	ctrl.trigger_held = false
	main.trigger_help_controller = null
	bar.close_bar()
	await frames(2)
	ctrl.global_position = Vector3(0.0, 1.5, 0.0)
	ctrl.look_at(Vector3(0.0, 1.5, -2.0), Vector3.UP)
	ctrl.aim_primed = false
	ctrl.aim_frame = -1
	ctrl.trigger_held = true
	main._on_trigger_held(true, ctrl)
	check(bar.active and not bar.pinned, "holding trigger opens VRSeekBar")
	ctrl.trigger_held = false
	main._on_trigger_held(false, ctrl)
	check(bar.active and bar.pinned, "releasing trigger without scrubbing pins full VRSeekBar dock open")
	check(absf(player.stream_position - 8.0) < 1.5, "pinning dock open does not alter playback position")

	var pin_btn_rect: Rect2 = bar.canvas.button_rects["pin"]
	var ray_pin_btn := _ray_to_px(bar, pin_btn_rect.get_center())
	_aim_ctrl(ctrl, ray_pin_btn)
	bar.update_hover(ray_pin_btn.origin, ray_pin_btn.dir)
	await frames(2)
	check(bar.hovered_button == "pin", "pinned VRSeekBar highlights hovered Set Pin button")
	if save_shots:
		await _save_shot(bar, "/tmp/vpx_vr_seek_pinned.png")
	var bm_cnt: int = player.bookmarks().size()
	bar.press_pinned(ray_pin_btn.origin, ray_pin_btn.dir)
	bar.release_pinned(ray_pin_btn.origin, ray_pin_btn.dir)
	check(player.bookmarks().size() == bm_cnt + 1, "Set Pin button drops pin at current playback position")

	var loop_rect: Rect2 = bar.canvas.button_rects["loop"]
	var ray_loop := _ray_to_px(bar, loop_rect.get_center())
	bar.press_pinned(ray_loop.origin, ray_loop.dir)
	bar.release_pinned(ray_loop.origin, ray_loop.dir)
	check(player.loop_a >= 0.0, "A-B button sets loop A point on timeline")
	player.clear_loop()

	var play_rect: Rect2 = bar.canvas.button_rects["play_pause"]
	var ray_play := _ray_to_px(bar, play_rect.get_center())
	var was_paused: bool = player.paused
	bar.press_pinned(ray_play.origin, ray_play.dir)
	var play_res: Dictionary = bar.release_pinned(ray_play.origin, ray_play.dir)
	check(play_res.get("id") == "play_pause" and player.paused != was_paused, "pinned Play/Pause button toggles playback")
	player.paused = true

	var fwd_rect: Rect2 = bar.canvas.button_rects["fwd_10"]
	var ray_fwd := _ray_to_px(bar, fwd_rect.get_center())
	bar.press_pinned(ray_fwd.origin, ray_fwd.dir)
	bar.release_pinned(ray_fwd.origin, ray_fwd.dir)
	check(player.stream_position > 15.0, "pinned +10s button seeks forward")

	var drag_start := _ray_to_px(bar, Vector2(bar.BAR_RECT.position.x + 0.25 * bar.BAR_RECT.size.x, bar.BAR_CENTER_Y))
	bar.press_pinned(drag_start.origin, drag_start.dir)
	var drag_res: Dictionary = bar.release_pinned(drag_start.origin, drag_start.dir)
	check(drag_res.get("action") == "seek" and absf(float(drag_res.get("time", -1.0)) - 10.0) < 2.5, "pinned timeline click/drag commits target seek")

	var menu_pin_btn: Button = main.ui.seek_slider.get_parent().get_node_or_null("PinButton")
	check(menu_pin_btn != null, "VR menu PlayerBar exposes direct Pin button beside SeekSlider")
	if menu_pin_btn != null:
		player.seek_to(3.0)
		var menu_bm0: int = player.bookmarks().size()
		menu_pin_btn.pressed.emit()
		check(player.bookmarks().size() == menu_bm0 + 1, "VR menu PlayerBar Pin button sets pin at current position")

	var outside_ray := _ray_to_px(bar, Vector2(550.0, 20.0))
	check(bar.press_pinned(outside_ray.origin, outside_ray.dir) == "outside", "clicking outside pinned VRSeekBar requests light-dismiss")
	bar.close_bar()
