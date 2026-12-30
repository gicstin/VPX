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
	progress.drag_started.connect(func() -> void:
		mp.seeking = true
		mp._seek_canceled = false
		mp.set_meta("seek_via_mouse", Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)))
	progress.drag_ended.connect(func(changed: bool) -> void:
		if changed and not mp._seek_canceled:
			mp.desktop.player.seek_to(progress.value)
		mp.seeking = false
		mp._seek_canceled = false
		mp.set_meta("seek_via_mouse", false))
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


static func cancel_drag(mp: Control) -> void:
	if mp.seeking:
		mp._seek_canceled = true
	mp.seeking = false
	mp.adjusting_volume = false
	mp.set_meta("seek_via_mouse", false)


static func clear_stuck_drag(mp: Control) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	if mp.seeking and bool(mp.get_meta("seek_via_mouse", false)):
		mp._seek_canceled = true
		mp.seeking = false
		mp.set_meta("seek_via_mouse", false)
	mp.adjusting_volume = false


static func _connect_window(mp: Control) -> void:
	var window := mp.get_window()
	mp._window = window
	mp._on_window_focus_exited = func() -> void:
		mp.keyboard_mode = false
		cancel_drag(mp)
		mp._release_focus()
		mp._close_menus()
		mp._update_transport()
	mp._on_window_mouse_entered = func() -> void:
		mp.pointer_inside = true
		mp.pointer_position = mp.get_local_mouse_position()
	mp._on_window_mouse_exited = func() -> void:
		mp.pointer_inside = false
		mp._update_transport()
	window.focus_exited.connect(mp._on_window_focus_exited)
	window.mouse_entered.connect(mp._on_window_mouse_entered)
	window.mouse_exited.connect(mp._on_window_mouse_exited)
	mp.gui_input.connect(mp._drag)
	mp.resized.connect(mp.queue_redraw)


static func disconnect_window(mp: Control) -> void:
	if is_instance_valid(mp._window):
		if mp._on_window_focus_exited.is_valid() and mp._window.focus_exited.is_connected(mp._on_window_focus_exited):
			mp._window.focus_exited.disconnect(mp._on_window_focus_exited)
		if mp._on_window_mouse_entered.is_valid() and mp._window.mouse_entered.is_connected(mp._on_window_mouse_entered):
			mp._window.mouse_entered.disconnect(mp._on_window_mouse_entered)
		if mp._on_window_mouse_exited.is_valid() and mp._window.mouse_exited.is_connected(mp._on_window_mouse_exited):
			mp._window.mouse_exited.disconnect(mp._on_window_mouse_exited)
	mp._window = null


static func desired_size(mp: Control, picture_on: bool, cover_on: bool) -> Vector2:
	if cover_on and picture_on:
		var aspect := clampf(mp._picture_aspect(), 0.4, 2.5)
		return (Vector2(mp.COVER_SIZE * sqrt(aspect), mp.COVER_SIZE / sqrt(aspect))).round()
	return Vector2.ONE * mp.COVER_SIZE if cover_on else Vector2(mp.WIDTH, mp.VIDEO_HEIGHT if picture_on else mp.MUSIC_HEIGHT)


static func suspend_visuals(mp: Control, value: bool) -> void:
	if mp.suspended == value:
		return
	mp.suspended = value
	var field: Node = mp.desktop.main.get("_resonance_field")
	var visualizer: Node = mp.desktop.main.get("_music_visualizer")
	if value:
		if field != null:
			mp.field_was_active = field.active
			mp.field_transform = field.transform
			field.set_active(false)
			mp.field_processing = field.is_processing()
			field.set_process(false)
		else:
			mp.field_was_active = false
		if visualizer == null and not mp.picture and not mp.cover_mode and mp.visualizer_mode != 0:
			visualizer = mp.desktop.main.music_visualizer
		if visualizer != null:
			mp.visualizer_processing = visualizer.is_processing()
			visualizer.mini_active = true
			visualizer.mini_enabled = not mp.picture and not mp.cover_mode and mp.visualizer_mode != 0
			visualizer.mini_oscilloscope = mp.visualizer_mode == 2
			visualizer.set_process(true)
	else:
		if field != null:
			field.set_active(mp.desktop.player.is_immersive_visualizer_active())
			if mp.field_was_active and field.active:
				field.transform = mp.field_transform
			field.set_process(mp.field_processing)
		if visualizer != null:
			visualizer.set_process(mp.visualizer_processing)
			visualizer.mini_active = false
			visualizer.mini_enabled = false
			visualizer.mini_oscilloscope = false


static func sync_visualizer(mp: Control) -> void:
	var active_vis: bool = not mp.picture and not mp.cover_mode and mp.visualizer_mode != 0
	var visualizer: Node = mp.desktop.main.get("_music_visualizer")
	if visualizer == null and active_vis:
		visualizer = mp.desktop.main.music_visualizer
		mp.visualizer_processing = visualizer.is_processing()
		visualizer.mini_active = true
		visualizer.set_process(true)
	if visualizer != null:
		visualizer.mini_enabled = active_vis
		visualizer.mini_oscilloscope = mp.visualizer_mode == 2
		mp.spectrum.levels = visualizer.spectrum.levels
		mp.spectrum.wave = visualizer.spectrum.wave


static func subtitle_menu_track_sig(tracks: Node) -> Array:
	var sig: Array = []
	for i in tracks.subtitle_tracks.size():
		var track: Dictionary = tracks.subtitle_tracks[i]
		sig.append([track.get("kind", ""), track.get("index", -1), track.get("path", ""), tracks.subtitle_label(i)])
	return sig


static func rebuild_subtitle_menu(mp: Control) -> void:
	for option in mp.subtitle_options:
		if is_instance_valid(option):
			if option.get_parent() != null:
				option.get_parent().remove_child(option)
			option.queue_free()
	mp.subtitle_options.clear()
	var tracks: Node = mp.desktop.player.tracks
	mp._subtitle_track_sig = subtitle_menu_track_sig(tracks)
	mp._subtitle_choice_sig = tracks.subtitle_choice
	var labels := PackedStringArray()
	for choice in range(-1, tracks.subtitle_tracks.size()):
		labels.append(tracks.subtitle_label(choice))
	for choice in range(-1, tracks.subtitle_tracks.size()):
		var label := labels[choice + 1]
		if choice >= 0 and labels.count(label) > 1:
			var track: Dictionary = tracks.subtitle_tracks[choice]
			label += " · " + (str(track["path"]).get_file() if track["kind"] == "external" else "Stream %d" % track["index"])
		var selected: bool = choice == tracks.subtitle_choice
		var option: Button = mp._button("check" if selected else "radio_unchecked", label, mp._select_subtitle.bind(choice))
		option.icon = VpxTheme.icon(str(option.get_meta("mini_icon")), ceili(16 * mp.ui_factor))
		mp._style_menu_button(option, label, minf(mp.size.x - 72, 280))
		mp._set_menu_option_selected(option, selected)
		option.reparent(mp.subtitle_choices)
		mp.subtitle_options.append(option)
	var reveal_index := clampi(tracks.subtitle_choice + 1, 0, maxi(0, mp.subtitle_options.size() - 1))
	mp.subtitle_reveal = mp.subtitle_options[reveal_index] if not mp.subtitle_options.is_empty() else null


static func close_menus_releasing_focus(mp: Control) -> void:
	var focused := mp.get_viewport().gui_get_focus_owner()
	for menu in [mp.visualizer_menu, mp.window_menu, mp.subtitle_menu]:
		if menu != null and menu.visible and focused != null and menu.is_ancestor_of(focused):
			mp._release_focus()
			break
	mp._close_menus()


static func _auto_close_menu(mp: Control, menu: Control, return_button: Control) -> void:
	if not menu.visible:
		return
	var focused := mp.get_viewport().gui_get_focus_owner()
	if focused != null and menu.is_ancestor_of(focused):
		if return_button != null and return_button.is_visible_in_tree() and (return_button is not BaseButton or not return_button.disabled):
			mp._close_menus(return_button)
		else:
			mp._release_focus()
			mp._close_menus()
	else:
		menu.hide()
		if menu == mp.subtitle_menu:
			mp.subtitle_reveal = null


static func sync_subtitle_menu(mp: Control, tracks: Node) -> void:
	if mp.subtitle_menu.visible and (not mp.picture or tracks.subtitle_tracks.is_empty()):
		_auto_close_menu(mp, mp.subtitle_menu, mp.subtitle_button if mp.picture else null)
	if mp.visualizer_menu.visible and mp.picture:
		_auto_close_menu(mp, mp.visualizer_menu, null)
	if not mp.subtitle_menu.visible:
		return
	var next_track_sig := subtitle_menu_track_sig(tracks)
	if next_track_sig != mp._subtitle_track_sig or mp.subtitle_options.size() != tracks.subtitle_tracks.size() + 1:
		var focused := mp.get_viewport().gui_get_focus_owner()
		var had_focus: bool = mp.keyboard_mode and focused != null and mp.subtitle_menu.is_ancestor_of(focused)
		rebuild_subtitle_menu(mp)
		if had_focus and mp.subtitle_reveal != null:
			mp.subtitle_reveal.grab_focus()
	elif tracks.subtitle_choice != mp._subtitle_choice_sig:
		mp._subtitle_choice_sig = tracks.subtitle_choice
		for i in mp.subtitle_options.size():
			var option: Button = mp.subtitle_options[i]
			if is_instance_valid(option):
				MiniStyle.sync_subtitle_option(option, i - 1 == tracks.subtitle_choice, mp.ui_factor, mp.BUTTON_RADIUS)
		var reveal_index := clampi(tracks.subtitle_choice + 1, 0, maxi(0, mp.subtitle_options.size() - 1))
		mp.subtitle_reveal = mp.subtitle_options[reveal_index] if not mp.subtitle_options.is_empty() else null
