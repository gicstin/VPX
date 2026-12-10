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
	var orig_bg: int = settings.background
	var orig_proj: int = settings.projection
	var orig_ui_size: float = settings.ui_size
	var orig_vr_panel_w: float = settings.vr_panel_width
	var orig_vr_panel_h: float = settings.vr_panel_height
	var orig_menu_follow: bool = settings.menu_follow
	var orig_curve: float = settings.screen_curve
	var orig_stereo: int = settings.stereo
	var orig_swap: bool = settings.swap_eyes
	var orig_radial_sticky: bool = settings.radial_sticky
	var orig_spatial_yaw: float = settings.spatial_yaw_offset
	var orig_vis_imm: bool = settings.immersive_music_visualizer
	var orig_vis_ov: bool = settings.visualizer_overlay
	var orig_vis_preset: int = settings.visualizer_preset
	var orig_vis_int: float = settings.visualizer_intensity
	var orig_bright: float = settings.brightness
	var orig_depth: float = settings.stereo_depth
	var orig_muted: bool = settings.muted
	var orig_vol: int = settings.volume
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 15:
		await process_frame

	var panel_shader: Shader = (main.panel.quad.material_override as ShaderMaterial).shader
	check(not panel_shader.code.contains("halo * 0.11"), "ui_panel shader removes distracting cursor glare bloom")
	check(panel_shader.code.contains("sample_video_ambient()") and panel_shader.code.contains("packed_rgb") and panel_shader.code.contains("video_to_linear"), "ui_panel shader uses uniform linear ambient tint with packed_rgb support")
	var cinema_shader: Shader = load("res://shaders/cinema_room.gdshader")
	check(cinema_shader.code.contains("packed_rgb"), "cinema_room shader handles packed_rgb video frames")

	var theme_res := VpxTheme.build()
	check((theme_res.get_stylebox("panel", "Sheet") as StyleBoxFlat).shadow_size == 0, "Sheet has no clipped outer shadow")
	check((theme_res.get_stylebox("pressed", "NavItem") as StyleBoxFlat).shadow_size == 0, "NavItem has no clipped shadow")
	check((theme_res.get_stylebox("normal", "PlayButton") as StyleBoxFlat).shadow_size == 0, "PlayButton has no clipped shadow")
	check((theme_res.get_stylebox("hover", "Card") as StyleBoxFlat).shadow_size == 0, "Card hover has no clipped shadow")
	check((theme_res.get_stylebox("panel", "PlayerBar") as StyleBoxFlat).shadow_size == 0, "PlayerBar has no clipped shadow")
	check((main.osd.root.get_theme_stylebox("panel") as StyleBoxFlat).shadow_size == 0, "Osd pill has no clipped outer shadow")
	check(main.osd.viewport.msaa_2d == SubViewport.MSAA_4X, "FloatPanel enables 4x 2D MSAA for clean rounded edges")
	var vr_seek_cls := load("res://scripts/vr_seek_bar.gd")
	var vr_seek = vr_seek_cls.new()
	vr_seek.player = main.player
	vr_seek.previews = main.ui.previews
	main.add_child(vr_seek)
	await process_frame
	check((vr_seek._surface_box(22) as StyleBoxFlat).shadow_size == 0, "VRSeekBar has no clipped outer shadow")
	check(vr_seek.preview_image.material is ShaderMaterial, "VRSeekBar preview image uses rounded corner mask")
	vr_seek.queue_free()

	var card_cls := load("res://scripts/media_card.gd")
	var card = card_cls.new()
	card.setup("/tmp/test_square.flac", false, card_cls.Layout.CARD, Callable())
	main.ui.add_child(card)
	await process_frame
	var sq_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	sq_img.fill(Color.WHITE)
	card.set_thumbnail(ImageTexture.create_from_image(sq_img))
	await process_frame
	var thumb_mat := card.thumb.material as ShaderMaterial
	check(card.hover_sheen != null and card.hover_sheen.material is ShaderMaterial, "MediaCard hover sheen uses rounded corner mask")
	check(card.scrub_bar is Panel and card.scrub_bar.offset_left > 0.0, "MediaCard scrub bar is inset and rounded")
	check(card.progress.offset_left > 0.0 and card.progress.offset_bottom < 0.0, "MediaCard progress bar is inset inside rounded bottom")
	check(thumb_mat != null and (thumb_mat.get_shader_parameter("rect_offset") as Vector2).x > 0.5, "Centered MediaCard thumbnail computes exact rounded rect offset")
	card.queue_free()

	var left: XRController3D = main.get_node("Origin/Left")
	var right: XRController3D = main.get_node("Origin/Right")
	check(left.radial_menu == main.radial_menu and right.radial_menu == main.radial_menu, "Both VR controllers are wired to RadialMenu")

	right._scale_laser(2.75)
	check(is_equal_approx(right.laser.scale.y, 2.75) and is_equal_approx(right.laser.scale.x, 1.0) and is_equal_approx(right.laser.scale.z, 1.0), "VR pointer laser scales along cylinder height (local Y) not radius (local Z)")

	var reticle := main.ui.get_node("Reticle") as Control
	var move_in := InputEventMouseMotion.new()
	move_in.position = Vector2(200, 200)
	reticle._input(move_in)
	reticle._process(0.016)
	check(reticle.visible, "Reticle shows on valid pointer motion")
	var move_out := InputEventMouseMotion.new()
	move_out.position = Vector2(-1, -1)
	reticle._input(move_out)
	check(not reticle.visible, "Reticle hides immediately when pointer leaves panel")

	settings.ui_size = 1.25
	settings.changed.emit()
	await process_frame
	var radial = main.radial_menu
	radial.open_wheel(main.camera, false, right)
	var north_world: Vector3 = radial.quad.to_global(Vector3(0.0, 0.2, 0.0))
	var north_hit: Dictionary = radial.aim_from_ray(main.camera.global_position, (north_world - main.camera.global_position).normalized())
	check(north_hit.get("ok", false) and radial.selected == 0, "RadialMenu ray pointing selects top slice (Recenter) with non-unit ui_size")
	var hub_world: Vector3 = radial.quad.to_global(Vector3(0.01, 0.01, 0.0))
	radial.aim_from_ray(main.camera.global_position, (hub_world - main.camera.global_position).normalized())
	check(radial.selected == -1 and radial.hub_hovered, "RadialMenu ray pointing at inner hub marks hub_hovered and neutral slice")
	var nw_world: Vector3 = radial.quad.to_global(Vector3(-0.18, 0.18, 0.0))
	radial.aim_from_ray(main.camera.global_position, (nw_world - main.camera.global_position).normalized())
	check(radial.selected == 7, "RadialMenu ray pointing selects north-west slice (Scene)")

	right.by_held = true
	right.by_radial_active = true
	right.radial_opened.emit()
	check(radial.owner_controller == right and right._owns_radial() and not left._owns_radial(), "Holding B/Y on right controller locks RadialMenu ownership to right")
	var east_world: Vector3 = radial.quad.to_global(Vector3(0.22, 0.0, 0.0))
	left.global_position = main.camera.global_position
	left.look_at(east_world, Vector3.UP)
	left.aim_primed = false
	left.aim_frame = -1
	left._on_button_pressed("trigger_click")
	left._on_button_pressed("grip_click")
	left._on_button_pressed("by_button")
	left.radial_aimed.emit(Vector2(0.0, 1.0))
	check(radial.active and radial.owner_controller == right and radial.current_menu_id() == "root" and radial.selected == -1, "Non-holding left controller cannot steal control or cancel right-held Quick Wheel")

	right.global_position = main.camera.global_position
	right.look_at(east_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("grip_click")
	check(radial.active and radial.current_menu_id() == "format" and radial.can_go_back(), "Pressing Grip on Format opens Format submenu")
	check(radial.current_items.size() == settings.FORMAT_PRESETS.size() + 1, "Format submenu exposes all format presets plus Swap Eyes")
	var fmt_count: int = radial.current_items.size()
	var fmt_step := TAU / float(fmt_count)
	var a_180_sbs := -PI * 0.5 + 3.0 * fmt_step
	var pt_180_sbs: Vector3 = radial.quad.to_global(Vector3(cos(a_180_sbs) * 0.22, -sin(a_180_sbs) * 0.22, 0.0))
	right.look_at(pt_180_sbs, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and settings.projection == settings.ProjectionMode.EQUIRECT_180 and settings.stereo == settings.Stereo.SIDE_BY_SIDE, "Trigger on Format submenu item previews 180 SBS live while keeping wheel open")
	var a_3d_sbs := -PI * 0.5 + 1.0 * fmt_step
	var pt_3d_sbs: Vector3 = radial.quad.to_global(Vector3(cos(a_3d_sbs) * 0.22, -sin(a_3d_sbs) * 0.22, 0.0))
	right.look_at(pt_3d_sbs, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and settings.projection == settings.ProjectionMode.FLAT and settings.stereo == settings.Stereo.SIDE_BY_SIDE, "Second Trigger click switches live preview to 3D SBS")
	var a_swap := -PI * 0.5 + float(fmt_count - 1) * fmt_step
	var pt_swap: Vector3 = radial.quad.to_global(Vector3(cos(a_swap) * 0.22, -sin(a_swap) * 0.22, 0.0))
	settings.apply("swap_eyes", false)
	right.look_at(pt_swap, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and settings.swap_eyes, "Trigger toggles Swap Eyes live inside Format submenu")
	right._on_button_released("by_button")
	check(not radial.active and settings.swap_eyes, "Releasing B/Y after Trigger toggle closes cleanly without double-toggling")

	right.by_held = true
	right.by_radial_active = true
	right.radial_opened.emit()
	var south_world: Vector3 = radial.quad.to_global(Vector3(0.0, -0.22, 0.0))
	right.look_at(south_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.current_menu_id() == "audio", "Trigger on Audio opens Audio submenu")
	var east_sub: Vector3 = radial.quad.to_global(Vector3(0.22, 0.0, 0.0))
	right.look_at(east_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.current_menu_id() == "stereo" and radial.menu_stack.size() == 3, "Nested submenu navigation enters Audio -> Stereo")
	var hub_sub: Vector3 = radial.quad.to_global(Vector3(0.0, 0.0, 0.0))
	right.look_at(hub_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.current_menu_id() == "audio", "Trigger on submenu center hub acts as Back button")
	right._on_button_pressed("grip_click")
	check(radial.active and radial.current_menu_id() == "root", "Grip on hub/leaf inside submenu pops Back to parent")
	right.look_at(hub_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.pinned, "Trigger on root center hub pins wheel into Back-button mode")
	right._on_button_released("by_button")
	check(radial.active and radial.pinned, "Releasing B/Y keeps pinned Back-button wheel open")
	right.look_at(nw_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.current_menu_id() == "scene", "Pinned wheel enters Scene submenu via Trigger")
	right._on_button_pressed("by_button")
	check(radial.active and radial.current_menu_id() == "root", "B/Y tap in pinned Back-button mode pops back from submenu to root")
	right._on_button_pressed("by_button")
	check(not radial.active, "B/Y tap at root in pinned Back-button mode closes wheel")

	settings.apply("radial_sticky", true)
	right.by_held = true
	right.by_radial_active = true
	right.radial_opened.emit()
	right._on_button_released("by_button")
	check(radial.active and radial.pinned, "Settings.radial_sticky opens Quick Wheel directly in Back-button mode")
	radial.cancel_wheel()
	settings.apply("radial_sticky", false)

	check(radial.material.render_priority > (main.panel.quad.material_override as ShaderMaterial).render_priority and radial.material.render_priority > main.panel.handle_materials[0].render_priority, "RadialMenu renders above panel and resize handles")

	settings.apply("immersive_music_visualizer", true)
	settings.apply("visualizer_overlay", false)
	right.by_held = true
	right.by_radial_active = true
	right.radial_opened.emit()
	var sw_world: Vector3 = radial.quad.to_global(Vector3(-0.18, -0.18, 0.0))
	right.look_at(sw_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.active and radial.current_menu_id() == "visuals", "Trigger on Visuals opens Visuals submenu")
	check(radial.current_items[0].id == "vis_toggle" and radial.current_items[0].label == "Turn Off", "Visuals submenu exposes clear Turn Off option at top when active")
	check(not radial.wheel.subtitle.is_empty() and radial.wheel.subtitle != "Off", "Visuals submenu shows active preset name in subtitle (%s)" % radial.wheel.subtitle)
	var top_sub: Vector3 = radial.quad.to_global(Vector3(0.0, 0.22, 0.0))
	right.look_at(top_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(not settings.immersive_music_visualizer and radial.current_items[0].label == "Turn On" and radial.wheel.subtitle == "Off", "Trigger on Visuals Turn Off disables visualiser immediately")
	var pre_vis_preset: int = settings.visualizer_preset
	var east_vis: Vector3 = radial.quad.to_global(Vector3(0.22, 0.0, 0.0))
	right.look_at(east_vis, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(settings.immersive_music_visualizer and settings.visualizer_preset != pre_vis_preset, "Visuals Next re-enables visualiser and advances preset")
	var south_vis: Vector3 = radial.quad.to_global(Vector3(0.0, -0.22, 0.0))
	right.look_at(south_vis, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.current_menu_id() == "vis_tune", "Visuals Tune opens nested visualizer tuning submenu")
	var pre_int: float = settings.visualizer_intensity
	right.look_at(top_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(settings.visualizer_intensity > pre_int, "Visuals Tune Power + increases visualizer intensity")
	right.look_at(south_vis, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	var drifted_int: float = settings.visualizer_intensity
	right._on_button_released("by_button")
	check(not radial.active and is_equal_approx(settings.visualizer_intensity, drifted_int), "Releasing B/Y after Trigger clicks and pointer drift does not fire neighbor slice")

	right.by_held = true
	right.by_radial_active = true
	right.radial_opened.emit()
	right.look_at(nw_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.current_menu_id() == "scene", "Trigger on Scene enters Scene submenu")
	right.look_at(south_vis, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(radial.current_menu_id() == "picture", "Scene -> Picture enters Picture adjustment submenu")
	settings.apply("brightness", 1.0)
	right.look_at(top_sub, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	right._on_button_pressed("trigger_click")
	check(settings.brightness > 1.05, "Picture Bright + increases brightness live")
	radial.cancel_wheel()

	settings.apply("muted", false)
	settings.apply("volume", 80)
	main._run_radial_action("audio_mute")
	check(settings.muted, "Quick Wheel Mute toggles mute cleanly")
	main._run_radial_action("vol_down")
	check(settings.volume == 70, "Quick Wheel Vol - steps volume cleanly")
	check(main.osd._status_icon_name("Muted") == "volume_off" and main.osd._status_icon_name("Unmuted") == "volume" and main.osd._status_icon_name("Visualiser off") == "sparkle", "OSD resolves valid icons for Muted, Unmuted, and Visualiser status")

	var eq := OpenXRCompositionLayerEquirect.new()
	var cyl := OpenXRCompositionLayerCylinder.new()
	main.video_layer.origin.add_child(eq)
	main.video_layer.origin.add_child(cyl)
	main.video_layer.layers.append(eq)
	main.video_layer.layers.append(cyl)
	settings.projection = settings.ProjectionMode.EQUIRECT_180
	settings.equirect_fov = 180.0
	settings.screen_curve = 0.8
	main.screen.refresh()
	main.video_layer._place()
	check(is_equal_approx(eq.radius, main.video_layer.EQUIRECT_RADIUS) and eq.radius >= 10.0, "Equirect compositor layer sets valid large sphere radius (%.1f)" % eq.radius)
	check(eq.upper_vertical_angle > 1.5 and eq.lower_vertical_angle > 1.5, "Equirect compositor layer accepts full ±90° vertical angles (%.4f / %.4f)" % [eq.upper_vertical_angle, eq.lower_vertical_angle])
	check(is_equal_approx(eq.central_horizontal_angle, PI), "Equirect compositor layer sets matching horizontal span")
	settings.projection = settings.ProjectionMode.FLAT
	main.screen.refresh()
	main.video_layer._place()
	check(cyl.radius > 0.0 and cyl.central_angle > 0.0 and cyl.central_angle <= main.video_layer.MAX_CENTRAL_ANGLE and cyl.aspect_ratio > 1.0, "Cylinder compositor layer sets valid radius, angle, and aspect ratio")
	main.video_layer.layers.clear()
	eq.queue_free()
	cyl.queue_free()

	var cinema: Node3D
	var panorama: Node3D
	for child in main.get_children():
		if child.get_script() == main.CinemaRoom:
			cinema = child
		elif child.get_script() == main.PanoramaScene:
			panorama = child
	settings.projection = settings.ProjectionMode.EQUIRECT_180
	main.screen.visible = false
	main.screen.hidden_by_layer = true
	settings.background = settings.Background.CINEMA
	cinema._process(0.016)
	check(not cinema.visible, "CinemaRoom stays hidden over 180° VR video when compositor layer hides screen mesh")
	settings.background = settings.Background.PANORAMA
	panorama._process(0.016)
	check(not panorama.visible, "PanoramaScene stays hidden over 180° VR video when compositor layer hides screen mesh")
	main.screen.hidden_by_layer = false

	main.panel.open()
	main.panel.reveal = 1.0
	main.panel.scale = Vector3.ONE * 1.25
	main.panel.close()
	check(not main.panel.is_open(), "Closing panel reports is_open() false immediately")
	check(right._panel_hit().uv == Vector2(-1, -1), "VR pointer does not hit a closing menu panel")

	main.desktop_mode = false
	if main.desktop_view != null:
		main.desktop_view.set_process(false)
	VpxTheme.set_profile(true, main)
	main.panel.handles_enabled = true
	settings.menu_follow = true
	settings.apply("vr_panel_size", 1.0)
	main.panel.open()
	main.panel.reveal = 1.0
	main._apply_vr_panel_scale(true)
	await process_frame
	await process_frame
	main.panel.place_in_front(main.camera, main.MENU_DISTANCE)
	check(main.panel.scale.is_equal_approx(Vector3.ONE * 1.25), "Panel place_in_front preserves ui_size scale across look_at")
	check(main.panel.handle_materials[0].albedo_color.a <= 0.16, "Idle VR corner resize handle is subtle and low-glare (alpha %.2f)" % main.panel.handle_materials[0].albedo_color.a)
	main.panel.global_position = main.camera.global_position + Vector3(0.0, 0.0, 1.85)
	main.menu_gliding = true
	main._update_menu_follow(0.05)
	check(main.panel.scale.is_equal_approx(Vector3.ONE * 1.25), "Menu follow preserves panel ui_size scale during glide")

	main.panel.place_in_front(main.camera, main.MENU_DISTANCE)
	var base_cols: int = main.ui.media_grid.columns
	var base_canvas: Vector2i = main.ui_viewport.size_2d_override
	var half_w: float = main.panel.panel_size.x * 0.5
	var half_h: float = main.panel.panel_size.y * 0.5
	var br_local: Vector3 = main.panel._surface_point(half_w + main.panel.HANDLE_OFFSET, -half_h - main.panel.HANDLE_OFFSET)
	var br_world: Vector3 = main.panel.to_global(br_local)
	var bl_local: Vector3 = main.panel._surface_point(-half_w - main.panel.HANDLE_OFFSET, -half_h - main.panel.HANDLE_OFFSET)
	var bl_world: Vector3 = main.panel.to_global(bl_local)
	var center_world: Vector3 = main.panel.to_global(main.panel._surface_point(0.0, 0.0))
	var br_hit: Dictionary = main.panel.hit_resize_handle(main.camera.global_position, (br_world - main.camera.global_position).normalized())
	var bl_hit: Dictionary = main.panel.hit_resize_handle(main.camera.global_position, (bl_world - main.camera.global_position).normalized())
	var mid_hit: Dictionary = main.panel.hit_resize_handle(main.camera.global_position, (center_world - main.camera.global_position).normalized())
	check(br_hit.get("ok", false) and int(br_hit.corner) == 1, "Bottom-right VR corner resize handle hits cleanly")
	check(bl_hit.get("ok", false) and int(bl_hit.corner) == -1, "Bottom-left VR corner resize handle hits cleanly")
	check(not mid_hit.get("ok", false), "Interior panel area does not trigger corner resize handle")
	right.global_position = main.camera.global_position
	right.look_at(br_world, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	main._on_panel_resize_started(1, br_world, right)
	var br_out: Vector3 = main.panel.to_global(main.panel._surface_point(half_w + 0.48, -half_h - 0.25))
	right.look_at(br_out, Vector3.UP)
	right.aim_primed = false
	right.aim_frame = -1
	main._update_grab(0.016)
	main._on_panel_resize_ended(right)
	await process_frame
	await process_frame
	check(settings.vr_panel_width > 1.35 and main.panel.scale.is_equal_approx(Vector3.ONE * settings.ui_size), "Dragging VR corner handle expands workspace instead of stretching node scale (w=%.2f h=%.2f)" % [settings.vr_panel_width, settings.vr_panel_height])
	check(main.panel.panel_size.x > settings.VR_PANEL_BASE_SIZE.x * 1.3 and main.ui_viewport.size_2d_override.x > base_canvas.x + 400, "VR corner resize grows curved panel mesh and logical UI canvas (%s -> %s)" % [str(base_canvas), str(main.ui_viewport.size_2d_override)])
	check(main.ui.media_grid.columns > base_cols, "Larger VR workspace reflows library grid to show more columns (%d -> %d)" % [base_cols, main.ui.media_grid.columns])
	settings.apply("vr_panel_size", settings.VR_PANEL_SIZE_MIN)
	await process_frame
	await process_frame
	var min_sheet: Vector2 = main.ui.get_node("Sheet").size
	check(min_sheet.x <= float(main.ui_viewport.size_2d_override.x) + 1.0, "Minimum VR workspace fits Sheet without horizontal clipping (%s in %s)" % [str(min_sheet), str(main.ui_viewport.size_2d_override)])
	settings.apply("vr_panel_size", 1.0)
	var pre_two_hand: float = settings.vr_panel_size
	main.panel_grabbed = true
	main.grab_controller = left
	left.global_position = Vector3(-0.2, 1.4, 0.0)
	right.global_position = Vector3(0.2, 1.4, 0.0)
	main._on_grab_started(right)
	right.global_position = Vector3(0.35, 1.4, 0.0)
	main._update_grab(0.016)
	main._on_grab_ended(right)
	main._on_grab_ended(left)
	check(settings.vr_panel_size > pre_two_hand, "Two-hand grip spread expands VR workspace larger")
	main.ui.vr_size_value.pressed.emit()
	check(is_equal_approx(settings.vr_panel_width, 1.0) and is_equal_approx(settings.vr_panel_height, 1.0), "VR rail size pill resets workspace width and height to 100%")
	main.ui.vr_size_plus.pressed.emit()
	check(is_equal_approx(settings.vr_panel_width, 1.1) and is_equal_approx(settings.vr_panel_height, 1.1), "VR rail plus button steps workspace size up")

	var mp_cls := load("res://scripts/music_panel.gd")
	var mp = mp_cls.new()
	mp.player = main.player
	mp.ui = main.ui
	mp.menu = main.panel
	mp.camera = main.camera
	mp.anchor = main.screen_anchor
	main.add_child(mp)
	await process_frame
	mp.scale = Vector3.ONE * 1.25
	mp.global_position = main.camera.global_position + Vector3(0.2, -0.2, -1.3)
	mp.begin_grab(right)
	mp._follow_grab()
	check(mp.scale.is_equal_approx(Vector3.ONE * 1.25), "MusicPanel grab drag preserves ui_size scale across look_at")
	mp.queue_free()

	var orig_cam_basis: Basis = main.camera.global_basis
	var orig_scr_basis: Basis = main.screen.global_basis
	main.screen.global_basis = Basis.IDENTITY
	main.camera.global_basis = Basis(Vector3.UP, deg_to_rad(-32.0))
	settings.apply("spatial_yaw_offset", 0.0)
	main._update_listener()
	var stage = main.ui.spatial_controls.stage
	check(absf(rad_to_deg(stage.live_yaw) - 32.0) < 0.5, "SpatialStage reads +32 deg head yaw before calibration (%.1f)" % rad_to_deg(stage.live_yaw))
	stage.radar.preview_yaw = deg_to_rad(15.0)
	stage.calibrate_button.pressed.emit()
	check(absf(settings.spatial_yaw_offset - 32.0) < 0.5 and is_zero_approx(stage.radar.preview_yaw) and absf(rad_to_deg(stage.live_yaw)) < 0.5, "Set Center calibrates current forward facing direction to 0 deg Center")
	main.camera.global_basis = Basis(Vector3.UP, deg_to_rad(-47.0))
	main._update_listener()
	check(absf(rad_to_deg(stage.live_yaw) - 15.0) < 0.5, "Turning +15 deg past calibrated center yields +15 deg spatial yaw")
	stage.reset_button.pressed.emit()
	check(is_zero_approx(settings.spatial_yaw_offset) and absf(rad_to_deg(stage.live_yaw) - 47.0) < 0.5 and stage.reset_button.disabled, "Reset restores screen-aligned spatial orientation")
	main.camera.global_basis = orig_cam_basis
	main.screen.global_basis = orig_scr_basis

	main.subtitle_view.scale = Vector3.ONE * 0.8
	settings.projection = settings.ProjectionMode.EQUIRECT_180
	main.subtitle_view._place(0.016)
	check(main.subtitle_view.scale.is_equal_approx(Vector3.ONE), "SubtitleView resets scale when switching from lifted flat 3D to immersive VR")

	settings.background = orig_bg
	settings.projection = orig_proj
	settings.stereo = orig_stereo
	settings.swap_eyes = orig_swap
	settings.ui_size = orig_ui_size
	settings.vr_panel_width = orig_vr_panel_w
	settings.vr_panel_height = orig_vr_panel_h
	settings.menu_follow = orig_menu_follow
	settings.screen_curve = orig_curve
	settings.radial_sticky = orig_radial_sticky
	settings.spatial_yaw_offset = orig_spatial_yaw
	settings.immersive_music_visualizer = orig_vis_imm
	settings.visualizer_overlay = orig_vis_ov
	settings.visualizer_preset = orig_vis_preset
	settings.visualizer_intensity = orig_vis_int
	settings.brightness = orig_bright
	settings.stereo_depth = orig_depth
	settings.muted = orig_muted
	settings.volume = orig_vol
	main.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
