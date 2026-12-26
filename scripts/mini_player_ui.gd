extends RefCounted

const MusicVisualizer := preload("res://scripts/music_visualizer.gd")
const MiniStyle := preload("res://scripts/mini_player_style.gd")


static func build(mp: Control) -> void:
	mp.theme = VpxTheme.build()
	_build_metadata(mp)
	_build_visuals(mp)
	_build_controls(mp)
	_build_menus(mp)
	_connect_window(mp)


static func _build_metadata(mp: Control) -> void:
	mp.gradient = MiniStyle.make_background_gradient()
	var title: Label = mp._label(22, VpxTheme.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = -1
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	mp.title = title
	var details: Label = mp._label(14, VpxTheme.MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.max_lines_visible = 2
	mp.details = details
	var metadata := VBoxContainer.new()
	metadata.mouse_filter = Control.MOUSE_FILTER_IGNORE
	metadata.add_theme_constant_override("separation", 6)
	mp.add_child(metadata)
	mp.metadata = metadata
	var title_clip := Control.new()
	title_clip.clip_contents = true
	title_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	mp.title_clip = title_clip
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 8)
	metadata.add_child(title_row)
	mp.title_row = title_row
	title_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_clip)
	title.reparent(title_clip)
	details.reparent(metadata)
	var quality: Label = mp._label(11, VpxTheme.FAINT)
	quality.reparent(metadata)
	mp.quality = quality
	var favorite_button: Button = mp._button("star_outline", "Add to favourites", mp._toggle_favorite)
	favorite_button.toggle_mode = true
	favorite_button.custom_minimum_size = Vector2(32, 32)
	favorite_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	favorite_button.reparent(title_row)
	MiniStyle.style_favorite_button(favorite_button, mp.BUTTON_RADIUS)
	mp.favorite_button = favorite_button
	var clock: Label = mp._label(12, VpxTheme.MUTED)
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mp.clock = clock
	var duration: Label = mp._label(12, VpxTheme.MUTED)
	duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	duration.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mp.duration = duration
	mp._apply_tabular_numerals()


static func _build_visuals(mp: Control) -> void:
	var artwork := TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var artwork_material := ShaderMaterial.new()
	artwork_material.shader = preload("res://shaders/rounded_artwork.gdshader")
	artwork_material.set_shader_parameter("corner_radius", float(mp.ART_RADIUS))
	artwork.material = artwork_material
	artwork.resized.connect(func() -> void: artwork_material.set_shader_parameter("bounds", artwork.size))
	mp.add_child(artwork)
	mp.artwork = artwork
	mp.artwork_material = artwork_material
	var fallback := TextureRect.new()
	fallback.texture = VpxTheme.icon("audio", 36)
	fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fallback.modulate = VpxTheme.MUTED
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mp.add_child(fallback)
	mp.fallback = fallback
	var caption_bitmaps := Control.new()
	caption_bitmaps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mp.add_child(caption_bitmaps)
	mp.caption_bitmaps = caption_bitmaps
	mp.caption_bottom = mp._caption_label()
	mp.caption_top = mp._caption_label()
	var transport_overlay := Panel.new()
	transport_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var transport_overlay_style := VpxTheme.flat(MiniStyle.OVERLAY_BG, mp.ART_RADIUS, 0, 0)
	transport_overlay.add_theme_stylebox_override("panel", transport_overlay_style)
	transport_overlay.z_index = 1
	transport_overlay.visible = false
	mp.add_child(transport_overlay)
	mp.transport_overlay = transport_overlay
	mp.transport_overlay_style = transport_overlay_style


static func _build_controls(mp: Control) -> void:
	mp.pin_button = mp._button("pin", "Keep on top", mp._pin)
	mp._style_toggle_button(mp.pin_button)
	mp.restore_button = mp._button("expand", "Restore VPX · Esc / Ctrl+Shift+M", mp.leave)
	mp.minimize_button = mp._button("minus", "Minimize", func() -> void: mp.get_window().mode = Window.MODE_MINIMIZED)
	mp.close_button = mp._button("close", "Quit VPX", func() -> void: mp.get_tree().quit())
	mp.previous_button = mp._button("prev", "Previous track", mp._track.bind(-1))
	mp.next_button = mp._button("next", "Next track", mp._track.bind(1))
	for button in [mp.previous_button, mp.next_button]:
		MiniStyle.style_transport_secondary(button)
	var play_button: Button = mp._button("play", "Play / pause · Space", func() -> void: mp.desktop.player.toggle_pause())
	play_button.add_theme_constant_override("icon_max_width", 22)
	mp.play_button = play_button
	for button in [mp.previous_button, play_button, mp.next_button]:
		button.z_index = 2
		button.visible = false
	MiniStyle.style_play_button(play_button)
	var progress: HSlider = mp._slider("Seek")
	progress.drag_started.connect(func() -> void: mp.seeking = true)
	progress.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			mp.desktop.player.seek_to(progress.value)
		mp.seeking = false)
	mp.progress = progress
	var volume: HSlider = mp._slider("Volume · mouse wheel adjusts 5%")
	volume.max_value = 100
	volume.step = 1
	volume.drag_started.connect(func() -> void: mp.adjusting_volume = true)
	volume.drag_ended.connect(func(_changed: bool) -> void: mp.adjusting_volume = false)
	volume.value_changed.connect(func(value: float) -> void:
		Settings.apply("volume", int(value))
		if value > 0 and Settings.muted:
			Settings.apply("muted", false))
	mp.volume = volume
	mp.mute_button = mp._button("volume", "Mute / unmute", mp._mute)
	var spectrum := MusicVisualizer.SpectrumCanvas.new()
	spectrum.embedded = true
	spectrum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mp.add_child(spectrum)
	mp.spectrum = spectrum
	mp.spectrum_button = mp._button("audio", "Choose visualizer", mp._toggle_visualizer_menu)
	mp.subtitle_button = mp._button("subtitles", "Subtitles · V", mp._toggle_subtitle_menu)
	mp.cover_button = mp._button("cover_mode", "Cover mode · Ctrl+Shift+C", mp._toggle_cover)
	mp.fade_button = mp._button("opacity", "Fade float when idle", mp._toggle_idle_fade)
	mp._style_toggle_button(mp.fade_button)
	mp.more_button = mp._button("more", "Window actions", mp._toggle_window_menu)


static func _build_menus(mp: Control) -> void:
	var visualizer_menu: PanelContainer = mp._menu_panel()
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 4)
	visualizer_menu.add_child(choices)
	for index in mp.VISUALIZER_NAMES.size():
		var option: Button = mp._button("check", mp.VISUALIZER_NAMES[index], mp._select_visualizer.bind(index))
		mp._style_menu_button(option, mp.VISUALIZER_NAMES[index], 164)
		option.reparent(choices)
		mp.visualizer_options.append(option)
	mp.visualizer_menu = visualizer_menu
	var subtitle_menu: PanelContainer = mp._menu_panel()
	var subtitle_scroll := ScrollContainer.new()
	subtitle_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	subtitle_scroll.follow_focus = true
	subtitle_menu.add_child(subtitle_scroll)
	var subtitle_choices := VBoxContainer.new()
	subtitle_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_choices.add_theme_constant_override("separation", 4)
	subtitle_scroll.add_child(subtitle_choices)
	mp.subtitle_menu = subtitle_menu
	mp.subtitle_scroll = subtitle_scroll
	mp.subtitle_choices = subtitle_choices
	var window_menu: PanelContainer = mp._menu_panel()
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	window_menu.add_child(actions)
	for button in [mp.minimize_button, mp.close_button]:
		mp._style_menu_button(button, "Minimize" if button == mp.minimize_button else "Quit VPX", 152)
		button.reparent(actions)
		button.pressed.connect(mp._close_menus)
	mp.window_menu = window_menu
	var hint: Label = mp._label(10, VpxTheme.TEXT)
	hint.text = "Hover or press Tab\nfor controls"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var hint_style := VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.94), VpxTheme.RIM_BORDER, 1, mp.BUTTON_RADIUS, 10, 6)
	hint_style.shadow_color = Color(0.0, 0.0, 0.0, 0.44)
	hint_style.shadow_size = 10
	hint_style.shadow_offset = Vector2(0.0, 3.0)
	hint.add_theme_stylebox_override("normal", hint_style)
	hint.z_index = 3
	mp.hint = hint
	var appearance_layer := CanvasLayer.new()
	appearance_layer.layer = 200
	appearance_layer.visible = false
	mp.add_child(appearance_layer)
	var appearance_rect := ColorRect.new()
	appearance_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var appearance_material := ShaderMaterial.new()
	appearance_material.shader = preload("res://shaders/mini_window.gdshader")
	appearance_rect.material = appearance_material
	appearance_layer.add_child(appearance_rect)
	mp.appearance_layer = appearance_layer
	mp.appearance_rect = appearance_rect
	mp.appearance_material = appearance_material


static func _connect_window(mp: Control) -> void:
	mp.get_window().focus_exited.connect(func() -> void:
		mp.keyboard_mode = false
		mp._release_focus()
		mp._close_menus()
		mp._update_transport())
	mp.get_window().mouse_entered.connect(func() -> void:
		mp.pointer_inside = true
		mp.pointer_position = mp.get_local_mouse_position())
	mp.get_window().mouse_exited.connect(func() -> void:
		mp.pointer_inside = false
		mp._update_transport())
	mp.gui_input.connect(mp._drag)
	mp.resized.connect(mp.queue_redraw)
