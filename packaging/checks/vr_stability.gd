extends SceneTree

var failures := 0
var checks := 0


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


func frames(n := 2) -> void:
	for i in n:
		await process_frame


func _make_pointer() -> XRController3D:
	var ctrl: XRController3D = load("res://scripts/pointer.gd").new()
	var ray := RayCast3D.new()
	ray.name = "Ray"
	ctrl.add_child(ray)
	var laser := MeshInstance3D.new()
	laser.name = "Laser"
	laser.mesh = CylinderMesh.new()
	laser.set_surface_override_material(0, StandardMaterial3D.new())
	ctrl.add_child(laser)
	root.add_child(ctrl)
	return ctrl


func _check_pointer() -> void:
	var ctrl := _make_pointer()
	check(not ctrl.laser.visible, "pointer hides laser in _ready before _process")
	await frames()
	var counts := {"grab": 0, "trig": 0, "recenter": 0, "radial": 0, "grab_s": 0, "trig_s": 0}
	var on_grab_ended := func(bound_ctrl: XRController3D) -> void:
		if bound_ctrl == ctrl:
			counts["grab"] += 1
	ctrl.grab_ended.connect(on_grab_ended.bind(ctrl))
	ctrl.trigger_held_changed.connect(func(held: bool) -> void:
		counts["trig_s" if held else "trig"] += 1)
	ctrl.recenter_progress.connect(func(val: float) -> void:
		if val < 0.0:
			counts["recenter"] += 1)
	ctrl.radial_cancelled.connect(func() -> void: counts["radial"] += 1)
	var wheel: Node3D = load("res://scripts/vr_radial_menu.gd").new()
	root.add_child(wheel)
	await frames()
	wheel.active = true
	wheel.pinned = false
	ctrl.radial_menu = wheel
	ctrl.grip_held = true
	ctrl.trigger_held = true
	ctrl.by_held = true
	ctrl.by_radial_active = true
	ctrl.stick_clicked = true
	ctrl.stick_click_time = ctrl.RECENTER_SHOW_AFTER + 0.1
	ctrl._process(0.016)
	check(counts["grab"] == 1 and not ctrl.grip_held, "pointer tracking loss emits zero-arg grab_ended cleanly")
	check(counts["trig"] == 1 and not ctrl.trigger_held, "pointer tracking loss releases trigger_held cleanly")
	check(counts["radial"] == 1 and not ctrl.by_held and not ctrl.by_radial_active, "pointer tracking loss cancels unpinned radial hold")
	check(counts["recenter"] == 1 and not ctrl.stick_clicked, "pointer tracking loss clears recenter hold progress")
	wheel.active = false
	ctrl.grab_started.connect(func() -> void: counts["grab_s"] += 1)
	ctrl.resizing_panel = true
	ctrl.grip_held = true
	ctrl._on_button_pressed("trigger_click")
	check(not ctrl.trigger_held and counts["trig_s"] == 0, "trigger press ignored during grip corner resize")
	ctrl.grip_held = false
	ctrl.trigger_held = true
	ctrl._on_button_pressed("grip_click")
	check(not ctrl.grip_held and counts["grab_s"] == 0, "grip press ignored during trigger corner resize")
	ctrl.resizing_panel = false
	ctrl.trigger_held = false
	wheel.queue_free()
	ctrl.queue_free()
	await frames()


func _check_video_layer() -> void:
	var host := Node3D.new()
	var origin := XROrigin3D.new()
	var anchor := Node3D.new()
	var fake_screen := MeshInstance3D.new()
	var stub_script := GDScript.new()
	stub_script.source_code = "extends MeshInstance3D\nvar hidden_by_layer := true\n"
	stub_script.reload()
	fake_screen.set_script(stub_script)
	anchor.add_child(fake_screen)
	var overlay := Node3D.new()
	overlay.visible = false
	var vl: Node = load("res://scripts/video_layer.gd").new()
	vl.xr_active = true
	vl.origin = origin
	vl.screen = fake_screen
	host.add_child(origin)
	host.add_child(anchor)
	host.add_child(overlay)
	host.add_child(vl)
	root.add_child(host)
	await frames()
	vl._sync_main_vp_scale()
	check(vl._scaled_main_vp and is_equal_approx(root.scaling_3d_scale, 0.5), "video_layer scales main viewport to 0.5 when no 3D overlay is visible")
	overlay.visible = true
	vl._sync_main_vp_scale()
	check(not vl._scaled_main_vp and is_equal_approx(root.scaling_3d_scale, 1.0), "video_layer restores 1.0 scaling when any 3D HUD or environment is visible")
	overlay.visible = false
	vl._sync_main_vp_scale()
	check(vl._scaled_main_vp and is_equal_approx(root.scaling_3d_scale, 0.5), "video_layer returns to 0.5 scaling when 3D overlay hides")
	vl._teardown()
	check(is_equal_approx(root.scaling_3d_scale, 1.0), "video_layer teardown restores 1.0 scaling")
	host.queue_free()
	await frames()


func _check_radial_hysteresis() -> void:
	var wheel: Node3D = load("res://scripts/vr_radial_menu.gd").new()
	root.add_child(wheel)
	await frames()
	var cam := Camera3D.new()
	root.add_child(cam)
	wheel.open_wheel(cam, false)
	var flips := {"hub": 0, "slice": 0}
	wheel.hub_hover_changed.connect(func(_v: bool) -> void: flips["hub"] += 1)
	wheel.slice_changed.connect(func(_i: int) -> void: flips["slice"] += 1)
	wheel.aim_from_2d(Vector2(0.0, 0.2))
	flips["hub"] = 0
	flips["slice"] = 0
	for i in 10:
		var r := 0.39 if i % 2 == 0 else 0.37
		wheel.aim_from_2d(Vector2(0.0, r))
	check(flips["hub"] == 0 and flips["slice"] == 0 and wheel.hub_hovered, "radial menu hub deadzone hysteresis prevents boundary buzz")
	wheel.aim_from_2d(Vector2(0.0, 0.7))
	check(not wheel.hub_hovered and wheel.selected == 0, "radial menu exits hub cleanly past hysteresis band")
	flips["slice"] = 0
	var edge := PI / float(wheel.current_items.size())
	for i in 10:
		var a := edge + (0.02 if i % 2 == 0 else -0.02)
		wheel.aim_from_2d(Vector2(sin(a), cos(a)) * 0.7)
	check(flips["slice"] == 0 and wheel.selected == 0, "radial menu slice boundary hysteresis prevents divider chatter")
	var far_a := edge + 0.08
	wheel.aim_from_2d(Vector2(sin(far_a), cos(far_a)) * 0.7)
	check(wheel.selected == 1, "radial menu advances slice cleanly past angular hysteresis")
	check(wheel.has_method("cancel_wheel") and not wheel.has_method("cancel"), "radial menu exposes cancel_wheel used by mini_player")
	wheel.cancel_wheel()
	check(not wheel.active, "radial menu cancel_wheel closes wheel")
	cam.queue_free()
	wheel.queue_free()
	await frames()


func _check_tooltip_overlay() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.handle_input_locally = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var overlay: CanvasLayer = load("res://scripts/tooltip_overlay.gd").new()
	vp.add_child(overlay)
	var btn := Button.new()
	btn.size = Vector2(100, 40)
	vp.add_child(btn)
	root.add_child(vp)
	await frames()
	overlay.pointer_position = Vector2(50, 20)
	overlay.source = btn
	overlay.text = "Hover tip"
	overlay.panel.show()
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await frames()
	check(not overlay.panel.visible and overlay.source == null and overlay.pointer_position == Vector2(-1, -1), "tooltip overlay clears stale tooltip and pointer on SubViewport UPDATE_DISABLED")
	vp.queue_free()
	await frames()


func _check_media_card_and_grid() -> void:
	var card_cls = load("res://scripts/media_card.gd")
	var theme_cls = load("res://scripts/theme.gd")
	var card: Button = card_cls.new()
	card.setup("/tmp/movie.mp4", false, card_cls.Layout.CARD, Callable())
	root.add_child(card)
	await frames()
	var old_icon: Texture2D = card.placeholder.texture
	card.set_playing(true)
	card.hover_amount = 1.0
	card.thumb.scale = Vector2(1.06, 1.06)
	card.hover_sheen.visible = true
	card.hover_sheen.modulate.a = 0.22
	card.placeholder.modulate = Color(theme_cls.FAINT, 0.6)
	card.set_meta("vpx_tooltip_text", "Stale tooltip")
	var dummy_tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	card.base_thumbnail = null
	card.scrubbing_preview = true
	card.thumb.texture = dummy_tex
	card.thumb.visible = true
	card._clear_hover_scrub()
	check(card.thumb.texture == null and not card.thumb.visible and card.placeholder.visible, "MediaCard _clear_hover_scrub restores placeholder when base_thumbnail is null")
	card.rebind_card("/tmp/song.mp3")
	check(not card.playing_badge.visible, "MediaCard rebind_card clears playing badge")
	check(card.thumb.scale.is_equal_approx(Vector2.ONE) and not card.hover_sheen.visible and is_zero_approx(card.hover_sheen.modulate.a), "MediaCard rebind_card resets hover zoom and sheen")
	check(not card.has_meta("vpx_tooltip_text"), "MediaCard rebind_card clears stale tooltip meta")
	check(card.placeholder.modulate.is_equal_approx(theme_cls.FAINT) and card.placeholder.texture != old_icon, "MediaCard rebind_card refreshes placeholder icon and modulate")
	card.queue_free()
	var grid: Control = load("res://scripts/virtual_grid.gd").new()
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(800, 600)
	scroll.add_child(grid)
	root.add_child(scroll)
	grid.setup(scroll, 2, 8, 8, func(_w: float) -> float: return 200.0, func(k: String, p: Control) -> Control:
		var c: Button = card_cls.new()
		p.add_child(c)
		c.setup(k, false, card_cls.Layout.CARD, Callable())
		return c
	, func(_k: String, _c: Control) -> void: pass)
	grid.set_items(PackedStringArray(["/tmp/a.mp4", "/tmp/b.mp4"]))
	await frames()
	grid.control_at(0)
	grid._drop(0, true)
	check(grid._pool.size() == 1, "VirtualGrid pools recycled card")
	grid.refresh_profile()
	check(grid._pool.is_empty(), "VirtualGrid refresh_profile clears stale pooled cards")
	grid.control_at(1)
	grid._drop(1, true)
	var orig_text: float = theme_cls.text_size
	theme_cls.text_size = 1.25
	grid._relayout()
	theme_cls.text_size = orig_text
	check(grid._pool.is_empty(), "VirtualGrid relayout clears pooled cards on text_size change")
	scroll.queue_free()
	await frames()


func _check_seek_previews() -> void:
	var sp: Node = load("res://scripts/seek_previews.gd").new()
	root.add_child(sp)
	await frames()
	var state := {"cleared": 0}
	sp.cleared.connect(func() -> void: state["cleared"] += 1)
	var gen0: int = sp.generation
	sp.clear()
	check(state["cleared"] == 1 and sp.generation == gen0 + 1, "SeekPreviews clear emits cleared and increments generation")
	var job_script := GDScript.new()
	job_script.source_code = "extends Node\nvar cancelled := false\nfunc cancel() -> void:\n\tcancelled = true\n"
	job_script.reload()
	var job1 := Node.new()
	job1.set_script(job_script)
	root.add_child(job1)
	sp.frame_job = job1
	sp.tile_ready = true
	sp._process(0.016)
	check(job1.cancelled and sp.frame_job == null, "SeekPreviews cancels native frame_job when tile_ready becomes true")
	job1.queue_free()
	var job2 := Node.new()
	job2.set_script(job_script)
	root.add_child(job2)
	sp.tile_ready = false
	sp.frame_job = job2
	sp.active = 5
	sp.desired = 20
	sp.started = Time.get_ticks_msec() - sp.CANCEL_STALE_MSEC - 100
	sp.wanted_at = Time.get_ticks_msec() - sp.SETTLE_MSEC - 100
	sp._process(0.016)
	check(job2.cancelled and sp.frame_job != job2, "SeekPreviews cancels stale native frame_job")
	sp.clear()
	job2.queue_free()
	sp.queue_free()
	await frames()


func _check_vr_seek_bar_and_desktop() -> void:
	var clip := "/tmp/vpx_vr_stability_clip.mp4"
	var ff_out: Array = []
	var gen := OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "color=c=black:s=64x64:r=2", "-t", "100", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-y", clip], ff_out, true)
	var player: Node = load("res://scripts/player.gd").new()
	var sp: Node = load("res://scripts/seek_previews.gd").new()
	var bar: Node3D = load("res://scripts/vr_seek_bar.gd").new()
	bar.player = player
	bar.previews = sp
	root.add_child(player)
	root.add_child(sp)
	root.add_child(bar)
	await frames()
	check(gen == 0 and await player.open(clip, {"paused": true}), "stability clip opens for VRSeekBar check")
	var library := root.get_node("Library")
	library.set_pref(clip, "bookmarks", [30.0])
	player.rename_bookmark(30.0, "Opening")
	var cam := Camera3D.new()
	root.add_child(cam)
	bar.show_bar(cam)
	bar.opacity = 1.0
	await frames()
	var bar_x30: float = bar.BAR_RECT.position.x + 0.3 * bar.BAR_RECT.size.x
	var near_px: float = bar_x30 - 12.0
	var local_pt := Vector3((near_px / bar.canvas.CANVAS_SIZE.x - 0.5) * bar.panel_size.x, (0.5 - bar.BAR_CENTER_Y / bar.canvas.CANVAS_SIZE.y) * bar.panel_size.y, 0.0)
	var world_pt: Vector3 = bar.quad.to_global(local_pt)
	var ray_origin: Vector3 = bar.quad.to_global(local_pt + Vector3(0, 0, 1.0))
	bar.update_hover(ray_origin, (world_pt - ray_origin).normalized())
	var expected_x: float = bar_x30 - bar.cursor.size.x * 0.5
	check(absf(bar.cursor.position.x - expected_x) < 0.5 and is_equal_approx(bar.seek_time(), 30.0), "VRSeekBar first-frame hover spawns directly at snapped bookmark position")
	var dummy_tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	bar.preview_image.texture = dummy_tex
	sp.clear()
	check(bar.preview_image.texture == null, "VRSeekBar clears preview texture when SeekPreviews clears")
	var osd: Node3D = load("res://scripts/osd.gd").new()
	osd.player = player
	root.add_child(osd)
	await frames()
	osd.show_status("Test", cam, true)
	osd.opacity = 1.0
	await frames()
	var dv_script := GDScript.new()
	dv_script.source_code = "extends \"res://scripts/desktop_view.gd\"\nfunc _ready() -> void:\n\tset_process(false)\n\tset_process_input(false)\n"
	dv_script.reload()
	var dv: CanvasLayer = dv_script.new()
	dv.player = player
	dv.osd = osd
	dv.previews = sp
	dv._build_seek_preview()
	dv.osd_rect = TextureRect.new()
	dv.osd_rect.position = Vector2(100, 500)
	dv.osd_rect.size = Vector2(osd.viewport.size_2d_override)
	dv.osd_rect.visible = true
	dv.panel = Node3D.new()
	dv.panel.visible = false
	root.add_child(dv)
	var settings := root.get_node("Settings")
	settings.seek_previews = true
	sp.path = clip
	sp.duration = 100.0
	dv.preview_image.texture = dummy_tex
	dv.preview_generation = sp.generation - 1
	var osd_bar: Rect2 = osd.progress.get_global_rect()
	var bm_screen_x: float = dv.osd_rect.position.x + osd_bar.position.x + 0.3 * osd_bar.size.x
	var bm_screen_y: float = dv.osd_rect.position.y + osd_bar.position.y + osd_bar.size.y * 0.5
	dv._update_seek_preview(Vector2(bm_screen_x - 11.0, bm_screen_y))
	check(not dv.preview_image.visible and dv.preview_image.texture == null, "DesktopView hides seek preview image when texture is null and clears on generation change")
	check(is_equal_approx(dv.preview_time, 30.0), "DesktopView snaps to bookmark within 12px")
	dv._update_seek_preview(Vector2(bm_screen_x - 14.0, bm_screen_y))
	check(is_equal_approx(dv.preview_time, 30.0), "DesktopView sticky mark hysteresis keeps bookmark snapped across 12px edge")
	dv.panel.queue_free()
	dv.osd_rect.queue_free()
	dv.queue_free()
	osd.queue_free()
	cam.queue_free()
	bar.queue_free()
	sp.queue_free()
	player.stop()
	player.queue_free()
	await frames()
	DirAccess.remove_absolute(clip)


func _check_music_visualizer_paused() -> void:
	var song_a := "/tmp/vpx_vis_track_a.wav"
	var ff_out: Array = []
	var gen := OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-t", "5", "-y", song_a], ff_out, true)
	var vis: Node3D = load("res://scripts/music_visualizer.gd").new()
	var player: Node = load("res://scripts/player.gd").new()
	var menu := Node3D.new()
	menu.visible = false
	var cam := Camera3D.new()
	vis.player = player
	vis.camera = cam
	vis.menu = menu
	root.add_child(player)
	root.add_child(menu)
	root.add_child(cam)
	root.add_child(vis)
	await frames()
	check(gen == 0 and await player.open(song_a, {"paused": true}), "audio clip opens for MusicVisualizer paused redraw check")
	var settings := root.get_node("Settings")
	settings.music_visualizer = true
	settings.music_visualizer_mode = 0
	var state := {"redraws": 0}
	vis.spectrum.draw.connect(func() -> void: state["redraws"] += 1)
	vis.levels.fill(0.0)
	player.paused = true
	await frames(4)
	state["redraws"] = 0
	player.music_path = "/tmp/vpx_vis_track_b.wav"
	vis._process(0.016)
	check(vis.spectrum.title == "vpx_vis_track_b", "MusicVisualizer updates title when paused track changes")
	settings.music_visualizer_mode = vis.OSCILLOSCOPE
	vis._process(0.016)
	check(vis.spectrum.oscilloscope, "MusicVisualizer updates oscilloscope mode while paused")
	await frames()
	check(state["redraws"] >= 1, "MusicVisualizer redraws spectrum on paused track or mode change")
	vis.queue_free()
	cam.queue_free()
	menu.queue_free()
	player.stop()
	player.queue_free()
	await frames()
	DirAccess.remove_absolute(song_a)


func _check_mini_player_source() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/mini_player.gd")
	check((src.contains("radial_menu.cancel_wheel()") or src.contains("rm.cancel_wheel()")) and not src.contains("radial_menu.cancel()") and not src.contains("rm.cancel()"), "mini_player calls cancel_wheel() on radial menu")


func _check_desktop_controllers_hidden() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main := scene.instantiate()
	root.add_child(main)
	await frames(4)
	var left: XRController3D = main.get_node("Origin/Left")
	var right: XRController3D = main.get_node("Origin/Right")
	check(not left.visible and not left.laser.is_visible_in_tree(), "desktop mode hides left VR controller and laser")
	check(not right.visible and not right.laser.is_visible_in_tree(), "desktop mode hides right VR controller and laser")
	main.queue_free()
	await frames()


func _run() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(2))
	await _check_pointer()
	await _check_desktop_controllers_hidden()
	await _check_video_layer()
	await _check_radial_hysteresis()
	await _check_tooltip_overlay()
	await _check_media_card_and_grid()
	await _check_seek_previews()
	await _check_vr_seek_bar_and_desktop()
	await _check_music_visualizer_paused()
	_check_mini_player_source()
	print("vr_stability: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
