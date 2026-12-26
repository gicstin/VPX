extends SceneTree

var failures := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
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
		check(main.desktop_view.backdrop.get_index() < main.desktop_view.glass_copy.get_index(), "desktop backdrop draws before glass BackBufferCopy")
	await _check_glass_contrast()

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
		check(mc.cover_image.material is ShaderMaterial and mc.spectrum_view.material is ShaderMaterial, "MusicControls clips cover art and spectrum with rounded shader masks")

	# Restore settings cleanly
	settings.apply("background", orig_bg)
	settings.apply("dynamic_accent", orig_dynamic)
	settings.apply("accent_color", orig_accent)
	settings.set_media_accent(Color(0, 0, 0, 0))
	main.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


func _render_glass_sample(bg_color: Color) -> Color:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var bg := ColorRect.new()
	bg.size = Vector2(128, 128)
	bg.color = bg_color
	vp.add_child(bg)
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	vp.add_child(copy)
	var ui_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	ui_img.fill(Color(VpxTheme.SURFACE_0, VpxTheme.SHEET_ALPHA))
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(ui_img)
	rect.size = Vector2(128, 128)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/desktop_glass.gdshader")
	mat.set_shader_parameter("glass_strength", 1.0)
	mat.set_shader_parameter("backdrop_mix", 0.28)
	rect.material = mat
	vp.add_child(rect)
	root.add_child(vp)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var sample := vp.get_texture().get_image().get_pixel(64, 64)
	vp.queue_free()
	await process_frame
	return sample


func _render_vr_panel_sample(bg_color: Color) -> Color:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 1.5)
	vp.add_child(cam)
	var bg_mesh := MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(6.0, 6.0)
	bg_mesh.mesh = bg_quad
	bg_mesh.position = Vector3(0.0, 0.0, -1.0)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = bg_color
	bg_mesh.material_override = bg_mat
	vp.add_child(bg_mesh)
	var ui_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	ui_img.fill(Color(VpxTheme.SURFACE_0, VpxTheme.SHEET_ALPHA))
	var vid_img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	vid_img.fill(bg_color)
	var panel_mesh := MeshInstance3D.new()
	var panel_quad := QuadMesh.new()
	panel_quad.size = Vector2(2.0, 2.0)
	panel_mesh.mesh = panel_quad
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ui_panel.gdshader")
	mat.set_shader_parameter("panel_texture", ImageTexture.create_from_image(ui_img))
	mat.set_shader_parameter("glass_strength", 1.0)
	mat.set_shader_parameter("video_glow", true)
	mat.set_shader_parameter("packed_rgb", true)
	mat.set_shader_parameter("plane_y", ImageTexture.create_from_image(vid_img))
	mat.set_shader_parameter("opacity", 1.0)
	panel_mesh.material_override = mat
	vp.add_child(panel_mesh)
	root.add_child(vp)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var sample := vp.get_texture().get_image().get_pixel(64, 64)
	vp.queue_free()
	await process_frame
	return sample


func _check_glass_contrast() -> void:
	var desktop_shader: Shader = load("res://shaders/desktop_glass.gdshader")
	var panel_shader: Shader = load("res://shaders/ui_panel.gdshader")
	check(desktop_shader.code.contains("dark_glass_tint"), "desktop_glass shader caps backdrop luminance for bright backgrounds")
	check(panel_shader.code.contains("capped_ambient"), "ui_panel shader caps ambient video glow for bright backgrounds")
	check(not desktop_shader.code.contains("pointer_glow") and not panel_shader.code.contains("pointer_glow"), "glass shaders omit cursor spotlight hover glow")
	var neutral_ok := VpxTheme.SURFACE_0.r >= 0.05
	for c: Color in [VpxTheme.SURFACE_0, VpxTheme.SURFACE_1, VpxTheme.SURFACE_2, VpxTheme.SURFACE_3, VpxTheme.HOVER]:
		if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.01:
			neutral_ok = false
	check(neutral_ok, "core UI surfaces use neutral charcoal shades above pure black")
	if DisplayServer.get_name() == "headless":
		return
	var desktop_white := await _render_glass_sample(Color.WHITE)
	var desktop_white_luma := desktop_white.r * 0.299 + desktop_white.g * 0.587 + desktop_white.b * 0.114
	check(desktop_white_luma < 0.18, "desktop glass stays dark over pure white background (luma=%.3f)" % desktop_white_luma)
	var desktop_blue := await _render_glass_sample(Color(0.08, 0.35, 0.95))
	check(desktop_blue.b > desktop_blue.r + 0.04, "desktop glass keeps subtle color tint over colored background (r=%.3f b=%.3f)" % [desktop_blue.r, desktop_blue.b])
	var vr_white := await _render_vr_panel_sample(Color.WHITE)
	var vr_white_luma := vr_white.r * 0.299 + vr_white.g * 0.587 + vr_white.b * 0.114
	check(vr_white_luma < 0.20, "VR panel stays dark over pure white video (luma=%.3f)" % vr_white_luma)
