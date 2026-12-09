extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	var settings := root.get_node("Settings")
	var theme_cls := load("res://scripts/theme.gd")
	var stepper_cls := load("res://scripts/stepper.gd")
	var orig_accent: Color = settings.accent_color
	var orig_dynamic: bool = settings.dynamic_accent
	var orig_bg: int = settings.background
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame

	# 1. Spatial glass shaders bound on 3D panel and desktop overlay
	var panel_mat := main.panel.quad.material_override as ShaderMaterial
	check(panel_mat != null and panel_mat.shader != null, "3D panel uses spatial glass shader")
	check(panel_mat in main.screen.glow_materials, "3D panel registered in screen.glow_materials for video-lit glass")
	if main.desktop_view != null:
		check(main.desktop_view.menu_glass != null and main.desktop_view.osd_glass != null and main.desktop_view.radial_glass != null, "desktop view binds frosted glass shaders to menu, OSD, and radial wheel")

	# 2. Dynamic media accent extraction & clean restoration
	var amber_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	amber_img.fill(Color("d96b27"))
	var extracted: Color = theme_cls.extract_accent(amber_img)
	check(extracted.a > 0.9 and extracted.r > extracted.b + 0.25, "extract_accent picks warm vibrant accent from Mars-like image (%s)" % extracted.to_html(false))
	settings.set_media_accent(extracted)
	settings.apply("dynamic_accent", true)
	await process_frame
	check(theme_cls.ACCENT.is_equal_approx(extracted), "dynamic_accent applies extracted media colour to VpxTheme")
	settings.apply("dynamic_accent", false)
	await process_frame
	check(theme_cls.ACCENT.is_equal_approx(orig_accent), "disabling dynamic_accent restores user accent_color")

	# 3. Peek-through slider tuning dims menu sheet while dragging picture sliders
	main.panel.open()
	for i in 15:
		await process_frame
	var full_opacity: float = main.panel.effective_opacity()
	stepper_cls.peek_count = 1
	for i in 25:
		await process_frame
	check(main.panel.peeking and main.panel.effective_opacity() < full_opacity * 0.5, "peek-through tuning fades menu opacity while dragging picture sliders (%.2f -> %.2f)" % [full_opacity, main.panel.effective_opacity()])
	stepper_cls.peek_count = 0
	for i in 25:
		await process_frame
	check(not main.panel.peeking and main.panel.effective_opacity() > full_opacity * 0.9, "releasing slider restores full menu opacity")

	# 4. Geometric format icons on main Format page and QuickPanel Format tab
	var ui = main.ui
	check(ui.preset_buttons.size() == settings.FORMAT_PRESETS.size(), "all format preset buttons built")
	var all_main_icons := true
	for btn: Button in ui.preset_buttons:
		if btn.icon == null:
			all_main_icons = false
	check(all_main_icons, "every main Format preset button has a geometric projection icon")
	var all_quick_icons := true
	for btn: Button in ui.quick.preset_buttons:
		if btn.icon == null:
			all_quick_icons = false
	check(all_quick_icons, "every QuickPanel Format preset button has a geometric projection icon")

	# 5. Interactive 7.1 SpatialStage exists in SpatialControls and tracks head yaw
	check(ui.spatial_controls != null and ui.spatial_controls.stage != null, "SpatialStage embedded in SpatialControls")
	ui.spatial_controls.stage.set_head_yaw(deg_to_rad(45.0))
	check(is_equal_approx(ui.spatial_controls.stage.live_yaw, deg_to_rad(45.0)), "SpatialStage accepts live head-tracked yaw")

	# 6. Subtitle OSD clearance updates when OSD timeline is active
	main.panel.close()
	for i in 30:
		if not main.panel.visible:
			break
		await process_frame
	main.osd.show_status("Test playback", main.camera, true)
	for i in 20:
		await process_frame
	check(main.subtitle_view.osd_clearance > 0.08, "SubtitleView receives positive osd_clearance when OSD timeline is visible (%.3f)" % main.subtitle_view.osd_clearance)
	main.osd.release()
	main.osd.dismiss()
	for i in 30:
		await process_frame
	check(main.subtitle_view.osd_clearance < 0.01, "SubtitleView osd_clearance clears when OSD hides")

	# 7. Radial quick-wheel open, sector selection, action trigger, and cancel
	var radial = main.radial_menu
	check(radial != null, "RadialMenu instantiated on main")
	radial.open_wheel(main.camera)
	check(radial.active and radial.selected == -1, "RadialMenu opens cleanly in neutral state")
	radial.select_vector(Vector2(0.0, 1.0))
	check(radial.selected == 0, "north vector selects Recenter (slice 0)")
	radial.select_vector(Vector2(-0.75, 0.75))
	check(radial.selected == 7, "north-west vector selects Cinema (slice 7)")
	settings.apply("background", settings.Background.CINEMA)
	var ran: String = radial.confirm_wheel()
	check(ran == "cinema" and not radial.active and settings.background == settings.Background.BLACK, "confirming Cinema slice toggles cinema room / void")
	radial.open_wheel(main.camera)
	radial.cancel_wheel()
	check(not radial.active, "cancel_wheel closes without firing")

	# 8. MusicControls inside CanvasGroup must not nest clip_children (prevents greyed-out/invisible mini player)
	if main.photo_bar != null and main.photo_bar.root != null:
		var mc = main.photo_bar.root
		check(mc.panel.clip_children == CanvasItem.CLIP_CHILDREN_DISABLED and mc.spectrum_frame.clip_children == CanvasItem.CLIP_CHILDREN_DISABLED, "MusicControls avoids nested clip_children inside CanvasGroup")
		check(mc.album_glow.material is ShaderMaterial and mc.spectrum_view.material is ShaderMaterial, "MusicControls clips album glow and spectrum with rounded shader masks")

	# Restore settings cleanly
	settings.apply("background", orig_bg)
	settings.apply("dynamic_accent", orig_dynamic)
	settings.apply("accent_color", orig_accent)
	settings.set_media_accent(Color(0, 0, 0, 0))
	main.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
