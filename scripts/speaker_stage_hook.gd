class_name SpeakerStageHook
extends RefCounted

const FormatInspector := preload("res://scripts/format_inspector.gd")
const SpeakerTelemetry := preload("res://scripts/speaker_telemetry.gd")
const Rows := preload("res://scripts/rows.gd")


static func inspect_player(player: VPXPlayer) -> Dictionary:
	if player == null or player.current_path.is_empty():
		return {}
	var is_img := player.is_image()
	var is_audio: bool = not is_img and (bool(player.stream_metadata.get("audio_only", false)) or player._audio_only_playing())
	var cube_img: bool = is_img and int(player.image_info.get("layout", -1)) == VPXPanorama.LAYOUT_CUBE
	var probe := int(Library.get_pref(player.current_path, VPXPlayer.ALPHA_PROBE_KEY, Settings.AlphaMask.NONE))
	var saved: Variant = Library.get_pref(player.current_path, "format")
	var aspect := 16.0 / 9.0
	if not is_img or player.image_info.has("source_width") or player.image_info.has("width"):
		aspect = player.aspect_ratio()
	return FormatInspector.inspect(
		player.current_path,
		aspect,
		player.stream_metadata,
		player.source_title,
		probe,
		saved,
		Settings.projection,
		Settings.stereo,
		Settings.alpha_mask,
		Settings.fisheye_fov,
		is_img,
		cube_img,
		is_audio,
		1 if Settings.swap_eyes else 0,
		Settings.equirect_fov,
		player.detected_content_format
	)


static func apply_detected(info: Dictionary) -> void:
	if info.is_empty():
		return
	var was_detecting := Settings.detecting
	Settings.detecting = true
	if not Settings.format_path.is_empty():
		Library.erase_pref(Settings.format_path, "format")
	Settings.apply("projection", int(info["detected_proj"]))
	Settings.apply("stereo", int(info["detected_stereo"]))
	Settings.apply("swap_eyes", bool(info["detected_swap"]))
	Settings.apply("fisheye_fov", float(info["detected_fov"]))
	Settings.apply("equirect_fov", float(info["detected_equirect_fov"]))
	Settings.apply("alpha_mask", int(info["detected_alpha"]))
	Settings.detecting = was_detecting
	Settings.changed.emit()


static func radial_format_hint(player: VPXPlayer) -> Dictionary:
	var info := inspect_player(player)
	if info.is_empty():
		return {"differs": false, "suffix": ""}
	var analyzing := str(info.get("detected_reason", "")) == "Analyzing picture…"
	if analyzing or not bool(info.get("differs", false)):
		return {"differs": false, "suffix": ""}
	return {
		"differs": true,
		"suffix": " · VPX thinks: %s" % str(info["detected_label"]),
	}


static func style_tune_button(ui: Control) -> void:
	var btn := ui.get_node_or_null("%TuneButton") as Button
	if btn == null:
		return
	var vr := VpxTheme.is_vr()
	btn.text = "Quick"
	btn.icon = VpxTheme.icon("tune", 22 if vr else 18)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_theme_constant_override("h_separation", 6 if vr else 5)
	btn.custom_minimum_size = Vector2(0, VpxTheme.min_hit())
	var pad_h := 14 if vr else 10
	var r := VpxTheme.radius_sm()
	btn.add_theme_stylebox_override("normal", VpxTheme.flat(VpxTheme.TRANSPARENT, r, pad_h, 4))
	btn.add_theme_stylebox_override("hover", VpxTheme.hover(VpxTheme.RAISED, r, pad_h, 4))
	btn.add_theme_stylebox_override("pressed", VpxTheme.accent_flat(r, pad_h, 4, &"accent"))
	Tooltips.set_text(btn, "Open Quick Panel (Custom, Screen, Format, Audio, Subtitles) · Shift+Q")


static func attach_format_popup_info(ui: Control, vbox: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"SectionCard"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)
	var file_lbl := Label.new()
	file_lbl.theme_type_variation = &"Caption"
	file_lbl.add_theme_color_override("font_color", VpxTheme.MUTED)
	file_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(file_lbl)
	var guess_lbl := Label.new()
	guess_lbl.theme_type_variation = &"Caption"
	guess_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(guess_lbl)
	var reason_lbl := Label.new()
	reason_lbl.theme_type_variation = &"Hint"
	reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(reason_lbl)
	var apply_btn := Button.new()
	apply_btn.text = "Apply"
	apply_btn.theme_type_variation = &"Chip"
	apply_btn.focus_mode = Control.FOCUS_NONE
	apply_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	apply_btn.pressed.connect(func() -> void:
		var cached: Variant = ui.get_meta("_fmt_popup_info", {})
		if cached is Dictionary and not cached.is_empty():
			apply_detected(cached)
			ui.format_presets_popup.hide())
	row.add_child(apply_btn)
	vbox.add_child(card)
	ui.set_meta("_fmt_popup_card", card)
	ui.set_meta("_fmt_popup_file", file_lbl)
	ui.set_meta("_fmt_popup_guess", guess_lbl)
	ui.set_meta("_fmt_popup_reason", reason_lbl)
	ui.set_meta("_fmt_popup_apply", apply_btn)
	sync_format_popup_info(ui, true)


static func sync_format_popup_info(ui: Control, force := false) -> void:
	var card := ui.get_meta("_fmt_popup_card") as Control if ui.has_meta("_fmt_popup_card") else null
	if card == null or (not force and (ui.format_presets_popup == null or not ui.format_presets_popup.visible)):
		return
	var info := inspect_player(ui.player)
	ui.set_meta("_fmt_popup_info", info)
	card.visible = not info.is_empty()
	if info.is_empty():
		return
	var guess_lbl := ui.get_meta("_fmt_popup_guess") as Label
	var reason_lbl := ui.get_meta("_fmt_popup_reason") as Label
	var apply_btn := ui.get_meta("_fmt_popup_apply") as Button
	if ui.has_meta("_fmt_popup_file"):
		(ui.get_meta("_fmt_popup_file") as Label).text = "Filename: %s" % str(info["filename_label"])
	guess_lbl.text = "VPX thinks: %s" % str(info["detected_label"])
	reason_lbl.text = str(info["detected_reason"])
	var analyzing := str(info.get("detected_reason", "")) == "Analyzing picture…"
	apply_btn.disabled = analyzing or not bool(info["differs"])
	apply_btn.custom_minimum_size.y = 38 if VpxTheme.is_vr() else 30


static func build_quick_audio_header(qp: Control, page: VBoxContainer) -> void:
	var card := Rows.section(page, "Speaker layout")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 4)
	card.add_child(row)
	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override("panel", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.16), Color(VpxTheme.ACCENT, 0.52), 1, 6, 10, 3))
	var badge_lbl := Label.new()
	badge_lbl.theme_type_variation = &"Caption"
	badge_lbl.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER)
	badge_panel.add_child(badge_lbl)
	row.add_child(badge_panel)
	var detail_lbl := Label.new()
	detail_lbl.theme_type_variation = &"Hint"
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(detail_lbl)
	Rows.choice(card, "Show speakers", &"speaker_display", PackedStringArray(["Off", "Stage", "Waves"]))
	qp.set_meta("_audio_layout_badge", badge_lbl)
	qp.set_meta("_audio_layout_detail", detail_lbl)
	sync_quick_audio(qp, true)


static func sync_quick_audio(qp: Control, force := false) -> void:
	var badge_lbl := qp.get_meta("_audio_layout_badge") as Label if qp.has_meta("_audio_layout_badge") else null
	if badge_lbl == null or (not force and not qp.is_visible_in_tree()):
		return
	var detail_lbl := qp.get_meta("_audio_layout_detail") as Label
	var playback: Object = qp.player.playback if qp.player != null else null
	var info: Dictionary = playback.get_audio_info() if playback != null and playback.has_method("get_audio_info") else {}
	var meta := SpeakerTelemetry.layout_meta(info)
	var next_badge := str(meta["layout_badge"])
	var next_detail := str(meta["detail"])
	if badge_lbl.text != next_badge:
		badge_lbl.text = next_badge
	if detail_lbl.text != next_detail:
		detail_lbl.text = next_detail


static func radial_audio_info(player: VPXPlayer) -> Dictionary:
	var badge := SpeakerTelemetry.short_badge(player.playback if player != null else null)
	var spk_names := SpeakerTelemetry.MODE_LABELS
	var spk_idx := clampi(Settings.speaker_display, 0, spk_names.size() - 1)
	var parts := PackedStringArray()
	if Settings.muted:
		parts.append("Muted")
	else:
		parts.append("%d%%" % Settings.volume)
	if not badge.is_empty():
		parts.append(badge)
	if Settings.spatial_audio:
		parts.append("Spatial")
	return {
		"subtitle": " · ".join(parts),
		"speaker_badge": spk_names[spk_idx],
		"speaker_active": spk_idx > 0,
	}


static func build_radial_audio_menu(player: VPXPlayer) -> Dictionary:
	var stereo_names := ["Off", "Speakers", "Crossfeed", "Upmix"]
	var cal_badge := "%+.0f°" % Settings.spatial_yaw_offset if absf(Settings.spatial_yaw_offset) > 0.05 else ""
	var a_info := radial_audio_info(player)
	var track_count := player.tracks.audio_tracks.size() if player != null and player.tracks != null else 0
	return {
		"id": "audio",
		"title": "Audio",
		"subtitle": str(a_info["subtitle"]),
		"items": [
			{"id": "toggle:spatial_audio", "label": "Spatial", "icon": "headset", "active": Settings.spatial_audio, "badge": "On" if Settings.spatial_audio else "Off"},
			{"id": "spatial_center", "label": "Set Center", "icon": "recenter", "badge": cal_badge, "active": absf(Settings.spatial_yaw_offset) > 0.05},
			{"id": "stereo_mode", "label": "Stereo", "icon": "audio", "submenu": "stereo", "trigger_opens_submenu": true, "badge": stereo_names[clampi(Settings.stereo_mode, 0, 3)], "active": Settings.stereo_mode > 0},
			{"id": "cycle_speaker_display", "label": "Speakers", "icon": "audio", "active": bool(a_info["speaker_active"]), "badge": str(a_info["speaker_badge"])},
			{"id": "audio_tracks", "label": "Tracks", "icon": "playlist", "submenu": "audio_tracks", "trigger_opens_submenu": true, "badge": "%d" % track_count},
			{"id": "toggle:dialogue_boost", "label": "Dialogue", "icon": "tune", "active": Settings.dialogue_boost, "badge": "On" if Settings.dialogue_boost else "Off"},
			{"id": "audio_mute", "label": "Mute", "icon": "volume_off" if Settings.muted else "volume", "active": Settings.muted, "badge": "Muted" if Settings.muted else "%d%%" % Settings.volume},
			{"id": "vol_down", "label": "Vol −", "icon": "minus"},
			{"id": "vol_up", "label": "Vol +", "icon": "plus", "badge": "%d%%" % Settings.volume},
		],
	}


static func handle_radial_action(main: Node, action_id: String) -> bool:
	match action_id:
		"open_quick", "open_quick_format", "open_quick_custom":
			main._open_menu()
			var target_tab: int = main.ui.QUICK_FORMAT_TAB if action_id == "open_quick_format" else (main.ui.QUICK_CUSTOM_TAB if action_id == "open_quick_custom" else -1)
			main.ui.open_quick(target_tab)
			return true
		"cycle_speaker_display":
			cycle_speaker_display(main)
			return true
		"spatial_center":
			main.calibrate_spatial_center()
			return true
		"stereo_mode":
			var next_stereo := (Settings.stereo_mode + 1) % 4
			Settings.apply("stereo_mode", next_stereo)
			main._show_status("Stereo  " + ["Off", "Speakers", "Crossfeed", "Upmix"][next_stereo])
			return true
		"audio_tracks":
			main._key_action(Settings.StickAction.AUDIO_TRACK, 1)
			return true
		"audio_mute":
			Settings.apply("muted", not Settings.muted)
			main._show_status("Muted" if Settings.muted else "Unmuted")
			return true
		"vol_down":
			Settings.apply("volume", clampi(Settings.volume - main.VOLUME_STEP, 0, 100))
			main._show_status("Volume %d%%" % Settings.volume)
			return true
		"vol_up":
			Settings.apply("volume", clampi(Settings.volume + main.VOLUME_STEP, 0, 100))
			if Settings.muted:
				Settings.apply("muted", false)
			main._show_status("Volume %d%%" % Settings.volume)
			return true
		"vis_toggle", "visualizer":
			if main._radial_visuals_active():
				Settings.apply("immersive_music_visualizer", false)
				if Settings.visualizer_overlay and not main.player.is_music_mode():
					Settings.apply("visualizer_overlay", false)
				main._show_status("Visualiser off")
			else:
				main._ensure_radial_visuals_on()
				var name: String = Settings.VISUALIZER_PRESETS[clampi(Settings.visualizer_preset, 0, Settings.VISUALIZER_PRESETS.size() - 1)]
				main._show_status("Visualiser · " + name)
			return true
		"vis_prev":
			main._ensure_radial_visuals_on()
			Settings.cycle_visualizer_preset(-1)
			return true
		"vis_next":
			main._ensure_radial_visuals_on()
			Settings.cycle_visualizer_preset(1)
			return true
		"vis_random":
			main._ensure_radial_visuals_on()
			Settings.random_visualizer_preset()
			return true
		"vis_star":
			Settings.toggle_visualizer_favorite(Settings.visualizer_preset)
			return true
		"vis_intensity_up":
			Settings.apply("visualizer_intensity", snappedf(clampf(Settings.visualizer_intensity + 0.15, 0.0, 1.5), 0.05))
			return true
		"vis_intensity_down":
			Settings.apply("visualizer_intensity", snappedf(clampf(Settings.visualizer_intensity - 0.15, 0.0, 1.5), 0.05))
			return true
		"vis_quality_cycle":
			Settings.apply("visualizer_quality", (Settings.visualizer_quality + 1) % 4)
			return true
		"vis_compact_mode":
			Settings.apply("music_visualizer_mode", 0 if Settings.music_visualizer_mode == 2 else 2)
			if not Settings.music_visualizer:
				Settings.apply("music_visualizer", true)
			return true
		"vis_overlay_opacity_cycle":
			var stops: Array[float] = [0.35, 0.65, 0.90, 1.0]
			var next_op: float = stops[0]
			for s: float in stops:
				if s > Settings.visualizer_overlay_opacity + 0.05:
					next_op = s
					break
			Settings.apply("visualizer_overlay_opacity", next_op)
			return true
	return false


static func cycle_speaker_display(main: Node) -> void:
	var next_mode := (Settings.speaker_display + 1) % 3
	Settings.apply("speaker_display", next_mode)
	var labels := ["Speakers off", "Speaker stage on", "Speaker waves on"]
	main._show_status(labels[next_mode])


static func stats_audio_suffix(player: VPXPlayer) -> String:
	var badge := SpeakerTelemetry.short_badge(player.playback if player != null else null)
	return "" if badge.is_empty() else "  ·  " + badge


static func open_quick_tab_default(ui: Control, tab: int) -> int:
	if tab >= 0:
		ui.set_meta("_quick_opened_once", true)
		return tab
	if not bool(ui.get_meta("_quick_opened_once", false)):
		ui.set_meta("_quick_opened_once", true)
		return 6
	return -1


static func handle_shift_q(main: Node) -> bool:
	var qp: Control = main.ui.get("_quick")
	if main.panel.is_open() and qp != null and qp.visible:
		main.ui.show_main()
		main.panel.close()
	else:
		if main.get("_radial_menu") != null and bool(main.get("_radial_menu").active):
			main._cancel_radial()
		if bool(main.get("picking")):
			main.set("picking", false)
		main._open_menu()
		main.ui.open_quick()
	return true


static func set_radar_telemetry_demand(player: VPXPlayer, active: bool) -> void:
	if player == null:
		return
	player.set_meta("_telemetry_radar", active)
	sync_playback_telemetry(player)


static func sync_playback_telemetry(player: VPXPlayer) -> void:
	if player == null or player.playback == null:
		return
	if not player.playback.has_method("set_speaker_telemetry_enabled"):
		return
	var want := (Settings.speaker_display != Settings.SpeakerDisplay.OFF) or bool(player.get_meta("_telemetry_radar", false))
	player.playback.call("set_speaker_telemetry_enabled", want)


static func init_stage(main: Node) -> void:
	if main.get_node_or_null("SpeakerStage3D") != null:
		return
	var stage: Node3D = load("res://scripts/speaker_stage_3d.gd").new()
	stage.name = "SpeakerStage3D"
	stage.player = main.player
	stage.camera = main.camera
	stage.screen = main.screen
	main.add_child(stage)
	main.set_meta("_speaker_stage_3d", stage)
	if main.player != null and not main.player.opened.is_connected(_on_player_opened_telemetry):
		main.player.opened.connect(_on_player_opened_telemetry.bind(main.player))
	var vl: Node = main.get("_video_layer")
	if vl != null and "blocking_overlays" in vl:
		vl.blocking_overlays.append(stage)
	sync_stage(main)


static func _on_player_opened_telemetry(_path: String, player: VPXPlayer) -> void:
	sync_playback_telemetry(player)


static func sync_stage(main: Node) -> void:
	var stage := main.get_meta("_speaker_stage_3d") as Node3D if main.has_meta("_speaker_stage_3d") else null
	if stage != null and stage.has_method("sync_settings"):
		stage.call("sync_settings")
	sync_playback_telemetry(main.player)
