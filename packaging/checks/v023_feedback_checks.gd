extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 4) -> void:
	for _i in n:
		await process_frame


func _write_wav(path: String, channels: int, sample_rate: int, duration_s: float, active_ch: int, freq_hz: float) -> void:
	var n_frames := int(sample_rate * duration_s)
	var data_bytes := n_frames * channels * 2
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data_bytes)
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(channels)
	f.store_32(sample_rate)
	f.store_32(sample_rate * channels * 2)
	f.store_16(channels * 2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data_bytes)
	var buf := PackedByteArray()
	buf.resize(data_bytes)
	for i in n_frames:
		var s := sin(TAU * freq_hz * float(i) / float(sample_rate)) * 0.5
		var v := clampi(roundi(s * 32767.0), -32767, 32767)
		for c in channels:
			var off := (i * channels + c) * 2
			buf.encode_s16(off, v if c == active_ch else 0)
	f.store_buffer(buf)
	f.close()


func _run() -> void:
	create_timer(90).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	var settings := root.get_node("Settings")
	var fd: GDScript = load("res://scripts/format_detector.gd")
	var fi: GDScript = load("res://scripts/format_inspector.gd")
	var mr: GDScript = load("res://scripts/media_rename.gd")
	var scanner: GDScript = load("res://scripts/file_format_scanner.gd")
	var probe: GDScript = load("res://scripts/content_format_probe.gd")
	var backup: GDScript = load("res://scripts/settings_backup.gd")
	var qpc: GDScript = load("res://scripts/quick_panel_custom.gd")
	var st: GDScript = load("res://scripts/speaker_telemetry.gd")

	var t1: Dictionary = fd.tags_from_name("/v/clip_360EAC.mp4")
	var t2: Dictionary = fd.tags_from_name("/v/clip_EAC360.mp4")
	var t3: Dictionary = fd.tags_from_name("/v/clip_360CUBE_MONO.mp4")
	check(int(t1["projection"]) == settings.ProjectionMode.EAC, "360EAC parses as EAC")
	check(int(t2["projection"]) == settings.ProjectionMode.EAC, "EAC360 parses as EAC")
	check(int(t3["projection"]) == settings.ProjectionMode.CUBEMAP and int(t3["stereo"]) == settings.Stereo.MONO, "360CUBE_MONO parses as CUBEMAP MONO")
	var insp_eac: Dictionary = fi.inspect("/v/clip_360EAC.mp4", 1.5, {}, "", 0, null, settings.ProjectionMode.EAC, settings.Stereo.MONO)
	check(insp_eac["filename_tags"].has("360EAC"), "FormatInspector shows 360EAC tag chip")

	var tmp_dir := OS.get_data_dir().path_join("v023_checks")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var eac_file := tmp_dir.path_join("clip_EAC_MONO.mp4")
	var fh := FileAccess.open(eac_file, FileAccess.WRITE)
	fh.store_string("stale eac cache test")
	fh.close()
	var fp: String = scanner.fingerprint(eac_file)
	scanner.put_cached(fp, {"projection": settings.ProjectionMode.FLAT, "stereo": settings.Stereo.MONO, "confidence": 0.99, "reason": "Picture geometry"})

	settings.projection = settings.ProjectionMode.EAC
	settings.stereo = settings.Stereo.MONO
	settings.swap_eyes = false
	check(mr.suggested_name("/tmp/clip_360_EAC.mp4") == "clip_EAC_MONO.mp4", "suggested_name deduplicates 360_EAC")
	check(mr.suggested_name("/tmp/clip_360EAC.mp4") == "clip_EAC_MONO.mp4", "suggested_name deduplicates 360EAC")
	check(mr.suggested_name("/tmp/clip_EAC.mp4") == "clip_EAC_MONO.mp4", "suggested_name deduplicates EAC")
	var val_ok: Dictionary = mr.validate(eac_file, "other_360_EAC.mp4")
	check(bool(val_ok["ok"]), "validate allows omitting MONO on 360_EAC")

	check(settings.FORMAT_PRESETS.size() == 12, "FORMAT_PRESETS includes 360 EAC and 360 Cube (12 total)")
	check(settings.FORMAT_PRESETS[10][1] == settings.ProjectionMode.EAC and settings.FORMAT_PRESETS[11][1] == settings.ProjectionMode.CUBEMAP, "FORMAT_PRESETS tail has EAC and Cube")

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	var ui: Control = main.ui
	var player: Node = main.player

	player.current_path = eac_file
	player.source_title = ""
	player.stream_metadata = {}
	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	probe.apply_initial(player, eac_file, true)
	check(settings.projection == settings.ProjectionMode.EAC and not player.probe_wanted and player.detected_content_format.is_empty(), "filename tag overrides stale fingerprint cache")

	check(ui.get_node("%TuneButton").text == "Quick", "TuneButton displays visible Quick label")
	ui.open_quick()
	await frames(4)
	check(ui.quick.current_tab == 6, "first open_quick() lands on Custom tab (index 6)")
	ui.quick.show_tab(2)
	await frames(2)
	ui.open_quick()
	await frames(2)
	check(ui.quick.current_tab == 2, "subsequent open_quick() preserves active tab")

	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_Q
	ev.shift_pressed = true
	main._handle_key(ev)
	await frames(2)
	check(not main.panel.is_open(), "Shift+Q closes open Quick Panel")
	main._handle_key(ev)
	await frames(2)
	check(main.panel.is_open() and ui.quick.visible, "Shift+Q opens Quick Panel")

	var scene_menu: Dictionary = main._build_radial_menu("scene")
	var posture_label := ""
	for item in scene_menu.get("items", []):
		if str(item.get("id", "")) == "toggle:follow_posture":
			posture_label = str(item.get("label", ""))
	check(posture_label == "Lying down", "Quick Wheel scene labels follow_posture as Lying down")

	var view_menu: Dictionary = main._build_radial_menu("view")
	var has_view_quick := false
	for item in view_menu.get("items", []):
		if str(item.get("id", "")) == "open_quick_custom":
			has_view_quick = true
	check(has_view_quick, "Quick Wheel View submenu includes Quick Panel shortcut")

	settings.apply("projection", settings.ProjectionMode.FLAT)
	settings.apply("stereo", settings.Stereo.MONO)
	player.current_path = "/tmp/guess_360_EAC.mp4"
	var fmt_menu: Dictionary = main._build_radial_menu("format")
	check(str(fmt_menu.get("subtitle", "")).contains("VPX thinks: 360° EAC"), "Quick Wheel Format subtitle shows VPX thinks hint")
	ui.format_presets_popup.hide()
	ui._toggle_format_presets_popup()
	var popup_card := ui.get_meta("_fmt_popup_card") as Control if ui.has_meta("_fmt_popup_card") else null
	var popup_file := ui.get_meta("_fmt_popup_file") as Label if ui.has_meta("_fmt_popup_file") else null
	var popup_guess := ui.get_meta("_fmt_popup_guess") as Label if ui.has_meta("_fmt_popup_guess") else null
	var popup_apply := ui.get_meta("_fmt_popup_apply") as Button if ui.has_meta("_fmt_popup_apply") else null
	check(popup_card != null and popup_card.visible and popup_file != null and popup_file.text.begins_with("Filename:") and popup_guess != null and popup_guess.text.contains("360° EAC") and popup_apply != null and not popup_apply.disabled and ui.format_presets_popup.size.y >= int(ui.format_presets_popup.get_contents_minimum_size().y), "toggle_format_presets_popup populates Filename + VPX thinks + Apply and sizes card before popup")
	ui.format_presets_popup.hide()

	check(settings.speaker_display == settings.SpeakerDisplay.OFF, "speaker_display defaults to OFF")
	settings.apply("speaker_display", 9)
	check(settings.speaker_display == settings.SpeakerDisplay.WAVES, "speaker_display clamps to WAVES")
	check(backup._valid_setting("speaker_display", 1), "SettingsBackup accepts speaker_display")
	check(qpc.valid_ids().has("speaker_display"), "QuickPanelCustom catalog includes speaker_display")

	var stage: Node3D = main.get_meta("_speaker_stage_3d", null)
	check(stage != null, "SpeakerStage3D mounted on main")
	settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
	await frames(2)
	check(not stage.visible and not stage.is_processing(), "SpeakerStage3D idle when OFF")
	settings.apply("speaker_display", settings.SpeakerDisplay.STAGE)
	await frames(3)
	check(stage.visible and not stage._waves_mm.visible, "SpeakerStage3D pods visible in STAGE mode")
	settings.apply("speaker_display", settings.SpeakerDisplay.WAVES)
	await frames(3)
	check(stage.visible and not stage._waves_mm.visible, "SpeakerStage3D hides Milk waves when no audio track is active")

	main._run_radial_action("cycle_speaker_display")
	check(settings.speaker_display == settings.SpeakerDisplay.OFF, "Quick Wheel cycles speaker_display WAVES -> OFF")
	main._run_radial_action("cycle_speaker_display")
	check(settings.speaker_display == settings.SpeakerDisplay.STAGE, "Quick Wheel cycles speaker_display OFF -> STAGE")

	var st_wav := tmp_dir.path_join("stereo_left.wav")
	_write_wav(st_wav, 2, 48000, 1.5, 0, 1000.0)
	check(await player.open(st_wav), "opens synthetic stereo wav")
	await frames(20)
	if player.playback != null and player.playback.has_method("get_audio_speakers"):
		var s_data: Dictionary = st.sample(player.playback)
		check(int(s_data["channels"]) == 2 and s_data["layout_badge"] == "2.0 Stereo", "native telemetry reports 2.0 Stereo (%s)" % str(s_data["layout_badge"]))
		check(s_data["speakers"].size() == 2, "native telemetry returns 2 speakers for stereo")
	var sur_wav := tmp_dir.path_join("surround_51_sl.wav")
	_write_wav(sur_wav, 6, 48000, 1.5, 4, 1000.0)
	check(await player.open(sur_wav), "opens synthetic 5.1 wav")
	await frames(20)
	if player.playback != null and player.playback.has_method("get_audio_speakers"):
		var s51: Dictionary = st.sample(player.playback)
		check(int(s51["channels"]) == 6 and s51["layout_badge"] == "5.1 Surround", "native telemetry reports 5.1 Surround (%s)" % str(s51["layout_badge"]))
		check(s51["speakers"].size() == 6, "native telemetry returns 6 speakers for 5.1")

	settings.apply("speaker_display", settings.SpeakerDisplay.WAVES)
	await frames(6)
	check(stage.visible and stage._waves_mm.visible, "SpeakerStage3D Milk waves visible with active 5.1 speakers")
	var pre_pause_rms: float = stage._smooth_rms[4]
	player.paused = true
	await frames(6)
	check(stage._smooth_rms[4] < pre_pause_rms or pre_pause_rms <= 0.001, "SpeakerStage3D decays level smoothly when paused")
	player.paused = false

	ui.open_quick(3)
	await frames(4)
	var qp_badge := ui.quick.get_meta("_audio_layout_badge", null) as Label
	check(qp_badge != null and qp_badge.text == "5.1 Surround", "Quick Panel Audio tab displays live 5.1 Surround badge")

	var audio_menu: Dictionary = main._build_radial_menu("audio")
	check(str(audio_menu.get("subtitle", "")).contains("5.1"), "Quick Wheel Audio subtitle shows 5.1 badge")

	await _check_round1_format_rename(main, ui, player, settings, fd, mr, st)
	await _check_round1_stage_audio(main, player, stage, settings)

	settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
	main.queue_free()
	await frames(3)
	print("v023_feedback_checks: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_round1_format_rename(main: Node, ui: Control, player: Node, settings: Node, fd: GDScript, mr: GDScript, st: GDScript) -> void:
	var tune_btn := ui.get_node("%TuneButton") as Button
	check(tune_btn.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT, "TuneButton aligns icon left of Quick text")
	check(tune_btn.get_combined_minimum_size().x > VpxTheme.min_hit() + 20.0, "TuneButton min width fits icon + Quick label")

	var raw_mounts: String = mr._read_proc_mounts()
	check(not raw_mounts.is_empty(), "MediaRename reads non-empty /proc/mounts on Linux")
	var sample_mounts := "nas:/share /mnt/nas nfs4 rw 0 0\n//srv/v /mnt/my\\040smb cifs rw 0 0\nuser@h:/ /mnt/ssh fuse.sshfs rw 0 0\n/dev/sdb1 /run/media/disk ext4 rw 0 0\n"
	var parsed: PackedStringArray = mr._parse_net_mounts(sample_mounts)
	check(parsed.has("/mnt/nas/") and parsed.has("/mnt/my smb/") and parsed.has("/mnt/ssh/") and not parsed.has("/run/media/disk/"), "MediaRename parses net mounts and allows /run/media/")

	settings.projection = settings.ProjectionMode.FLAT
	settings.stereo = settings.Stereo.MONO
	settings.swap_eyes = false
	check(mr.suggested_name("/tmp/ice_cube.mp4") == "ice_cube_FLAT_MONO.mp4", "suggested_name preserves ice_cube stem")
	settings.projection = settings.ProjectionMode.EAC
	check(mr.suggested_name("/tmp/clip_360EACSBS.mp4") == "clip_EAC_MONO.mp4", "suggested_name strips compound 360EACSBS")
	check(mr.suggested_name("/tmp/clip_180SBS.mp4") == "clip_EAC_MONO.mp4", "suggested_name strips compound 180SBS")
	check(mr.suggested_name("/tmp/clip 360 EAC.mp4") == "clip_EAC_MONO.mp4", "suggested_name strips space-delimited 360 EAC")
	check(mr.suggested_name("/tmp/my video 180 SBS.mp4") == "my video_EAC_MONO.mp4", "suggested_name strips space-delimited 180 SBS")
	check(bool(mr.validate("/tmp/clip 360 EAC.mp4", "clip_EAC_MONO.mp4")["ok"]), "validate accepts renamed space-delimited 360 EAC")

	var tc3d: Dictionary = fd.tags_from_name("/v/Cube3D.mp4")
	var tc2d: Dictionary = fd.tags_from_name("/v/Cube2D.mp4")
	var tp: Dictionary = fd.tags_from_name("/v/peace.mp4")
	check(int(tc3d["projection"]) == -1 and int(tc2d["projection"]) == -1 and int(tp["projection"]) == -1, "Cube3D/Cube2D/peace do not false-positive as EAC/CUBEMAP")
	check(mr.suggested_name("/tmp/clip_CUBESBS.mp4") == "clip_EAC_MONO.mp4", "suggested_name strips compound CUBESBS")
	var tc_conf: Dictionary = fd.tags_from_name("/v/fake_360_SBS_FISHEYE200.mp4")
	check(bool(tc_conf["projection_conflict"]), "360 + FISHEYE200 flagged as projection_conflict")

	var meta_714: Dictionary = st.layout_meta({"channels": 12, "layout": "7.1.4", "spatial": true})
	check(str(meta_714["detail"]).contains("12-channel"), "7.1.4 detail reports 12 channels")

	main.panel.close()
	await frames(2)
	var radial: Node = main.get("_radial_menu")
	if radial != null:
		radial.open_menu(main._build_radial_menu("root"))
		radial.pinned = true
		var ev_sq := InputEventKey.new()
		ev_sq.pressed = true
		ev_sq.keycode = KEY_Q
		ev_sq.shift_pressed = true
		main._handle_key(ev_sq)
		await frames(2)
		check(not radial.active and main.panel.is_open() and ui.quick.visible, "Shift+Q closes pinned Quick Wheel and opens Quick Panel")

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	var fresh_player: Node = load("res://scripts/player.gd").new()
	var fresh_ui: Control = load("res://scenes/ui.tscn").instantiate()
	fresh_ui.player = fresh_player
	sv.add_child(fresh_player)
	sv.add_child(fresh_ui)
	root.add_child(sv)
	await frames(2)
	fresh_ui.open_quick()
	await frames(2)
	var fresh_qp: Control = fresh_ui.get("_quick")
	check(fresh_qp._page_built[0] == 0 and fresh_qp._page_built[6] == 1, "first open_quick builds Custom tab without eagerly building Screen tab")
	sv.queue_free()
	await frames(2)


func _check_round1_stage_audio(main: Node, player: Node, stage: Node3D, settings: Node) -> void:
	if player.playback != null and player.playback.has_method("is_speaker_telemetry_enabled"):
		settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
		main.panel.close()
		await frames(4)
		check(not bool(player.playback.call("is_speaker_telemetry_enabled")), "native telemetry disabled when stage OFF and panel closed")
		settings.apply("speaker_display", settings.SpeakerDisplay.WAVES)
		await frames(4)
		check(bool(player.playback.call("is_speaker_telemetry_enabled")), "native telemetry enabled in WAVES mode")
		check(stage._waves_mm.multimesh.visible_instance_count == 48, "5.1 WAVES sets visible_instance_count to 48")
		var old_vol: int = settings.volume
		settings.apply("volume", 65 if old_vol != 65 else 70)
		check(stage._waves_mm.visible, "WAVES stays visible without flash on unrelated volume change")
		settings.apply("volume", old_vol)
		var rp_ok: bool = stage._horizon_mesh.material_override.render_priority < 8 and stage._ghost_nodes[0].material_override.render_priority < 8 and stage._waves_mat.render_priority < 8 and stage._pods[0]["ring_mat"].render_priority < 8 and stage._pods[0]["core_mat"].render_priority < 8 and stage._pods[0]["label"].render_priority < 8
		check(rp_ok, "SpeakerStage3D render priorities stay below SubtitleView (8)")
		var hmat := stage._horizon_mesh.material_override as ShaderMaterial
		check(hmat != null and hmat.render_priority == 2 and int(hmat.get_shader_parameter(&"speaker_count")) == 5, "horizon ring shader active with 5 non-LFE speakers on 5.1")
		var crest: Node3D = stage._crest
		var crest_fwd: Vector3 = crest.transform.basis.z.normalized()
		var to_origin: Vector3 = (Vector3.ZERO - crest.position).normalized()
		check(crest != null and crest_fwd.dot(to_origin) > 0.99 and crest.transform.basis.x.x > 0.99, "3D stage crest faces origin unmirrored")
		check(crest._material.render_priority == 3 and crest.position.y > stage.LFE_OFFSET.y + 0.25, "3D stage crest priority below subtitles and clears LFE")
		check(crest._canvas.title == "5.1 SURROUND", "3D stage crest displays 5.1 SURROUND (%s)" % crest._canvas.title)
		var sp_51_live: Array = player.playback.call("get_audio_speakers")
		var ortho_ok := true
		for si in sp_51_live.size():
			var sd: Vector3 = sp_51_live[si].get("dir", Vector3.FORWARD)
			if absf(sd.x) > 0.5:
				var wb: Basis = stage._waves_mm.multimesh.get_instance_transform(si * 8).basis
				if absf(wb.x.dot(wb.y)) > 0.01 or absf(wb.x.dot(wb.z)) > 0.01 or not is_equal_approx(wb.x.length(), wb.y.length()):
					ortho_ok = false
		check(ortho_ok, "side speaker Milk Wave quad basis stays orthogonal and circular")
		check(stage._last_playback_id == player.playback.get_instance_id() and stage._last_playback_id != 0 and not ("_last_playback" in stage), "SpeakerStage3D tracks playback by instance id without strong ref")
		var covered_51 := 0
		for gm: MeshInstance3D in stage._ghost_nodes:
			if not gm.visible:
				covered_51 += 1
		check(covered_51 >= 5, "5.1 hides covered ghost slots (%d)" % covered_51)
		var old_yaw: float = settings.spatial_yaw_offset
		settings.apply("spatial_yaw_offset", 45.0)
		stage._process(0.016)
		var pod0: Node3D = stage._pods[0]["root"] as Node3D
		var wb0: Basis = stage._waves_mm.multimesh.get_instance_transform(0).basis.orthonormalized()
		check(absf(pod0.position.y) < 0.01 and is_equal_approx(pod0.position.length(), stage.RING_RADIUS) and pod0.global_position.is_equal_approx(stage.to_global(pod0.position)) and main.camera.global_position.y > 1.0 and absf(pod0.global_position.y - main.camera.global_position.y) < 0.05, "5.1 pod stays in local stage space at camera height under 45° yaw")
		var rad0: Vector3 = pod0.position.normalized()
		var pb0: Basis = pod0.transform.basis.orthonormalized()
		var wave_align_ok: bool = pb0.z.normalized().dot(rad0) > 0.99
		if DisplayServer.get_name() != "headless":
			wave_align_ok = wave_align_ok and wb0.z.normalized().dot(rad0) > 0.99
		check(wave_align_ok, "5.1 Milk Wave quad basis stays aligned to local pod radial under 45° yaw")
		var lfe_idx := -1
		for si in sp_51_live.size():
			if bool(sp_51_live[si].get("lfe", false)):
				lfe_idx = si
				break
		var lfe_ok := false
		if lfe_idx >= 0:
			var lfe_pod: Node3D = stage._pods[lfe_idx]["root"] as Node3D
			lfe_ok = lfe_pod.position.is_equal_approx(stage.LFE_OFFSET) and lfe_pod.global_position.is_equal_approx(stage.to_global(stage.LFE_OFFSET))
		check(lfe_ok, "5.1 LFE pod stays at local LFE_OFFSET relative to camera height")
		settings.apply("spatial_yaw_offset", old_yaw)
		stage._process(0.016)
		var xf_parent := Node3D.new()
		xf_parent.position = Vector3(1.2, 1.6, -0.5)
		xf_parent.rotation_degrees = Vector3(15.0, 45.0, 0.0)
		root.add_child(xf_parent)
		var stage_xf: Node3D = load("res://scripts/speaker_stage_3d.gd").new()
		xf_parent.add_child(stage_xf)
		stage_xf._ensure_built()
		stage_xf.set_process(false)
		var gm_xf: MeshInstance3D = stage_xf._ghost_nodes[0]
		var gm_ok: bool = absf(gm_xf.position.y) < 0.01 and is_equal_approx(gm_xf.position.length(), stage_xf.RING_RADIUS) and gm_xf.global_position.is_equal_approx(stage_xf.to_global(gm_xf.position)) and absf(gm_xf.transform.basis.y.normalized().dot(gm_xf.position.normalized())) > 0.99
		check(gm_ok, "ghost ring stays in local stage space under translated/rotated parent")
		var crest_xf: Node3D = stage_xf._crest
		var crest_ok: bool = crest_xf.position.is_equal_approx(crest_xf.CREST_OFFSET) and crest_xf.global_position.is_equal_approx(stage_xf.to_global(crest_xf.CREST_OFFSET)) and crest_xf.transform.basis.z.normalized().dot((Vector3.ZERO - crest_xf.position).normalized()) > 0.99 and crest_xf.transform.basis.x.x > 0.99
		check(crest_ok, "crest stays at local CREST_OFFSET facing local origin under translated/rotated parent")
		xf_parent.queue_free()
		await frames(2)

	stage._clock = 600.0
	stage._smooth_rms[0] = 0.9
	stage._wave_phase[0] = 10.0
	var p0: float = stage._wave_phase[0]
	stage._process(0.016)
	var p1: float = stage._wave_phase[0]
	stage._smooth_rms[0] = 0.1
	stage._process(0.016)
	var p2: float = stage._wave_phase[0]
	check(p1 > p0 and p2 > p1 and (p2 - p1) < 0.1, "wave phase advances monotonically across energy drop at clock=600")

	var hmat_r2 := stage._horizon_mesh.material_override as ShaderMaterial
	settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
	check(stage._last_playback_id == 0 and stage._last_ghost_sig == "<unset>", "OFF clears playback id and resets ghost_sig sentinel")
	check(int(hmat_r2.get_shader_parameter(&"speaker_count")) == 0 and is_equal_approx(float(hmat_r2.get_shader_parameter(&"wave_mode")), 0.0) and is_equal_approx(float(hmat_r2.get_shader_parameter(&"lfe_energy")), 0.0) and not stage._pods[0]["root"].visible, "OFF clears horizon shader uniforms and hides stale pods immediately")

	if player.playback != null and player.playback.has_method("get_audio_speakers"):
		player.tracks.select_audio(-1)
		await frames(2)
		settings.apply("speaker_display", settings.SpeakerDisplay.STAGE)
		stage._ghost_nodes[0].visible = false
		stage._process(0.016)
		var off_sp: Array = player.playback.call("get_audio_speakers")
		check(off_sp.is_empty() and not stage._waves_mm.visible, "selecting audio track Off clears telemetry and hides waves")
		var all_ghosts_visible: bool = stage._ghost_nodes.size() == 7
		for gm: MeshInstance3D in stage._ghost_nodes:
			if not gm.visible:
				all_ghosts_visible = false
		check(stage._last_ghost_sig == "" and all_ghosts_visible, "OFF -> audio Off -> STAGE re-runs ghost pass and restores all 7 ghost rings")

	settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
	var old_angle: float = settings.stereo_angle
	var old_sm: int = settings.stereo_mode
	settings.apply("stereo_mode", settings.StereoMode.SPEAKERS)
	settings.apply("stereo_angle", 20.0)
	var st_wav2 := OS.get_data_dir().path_join("v023_checks/stereo_left.wav")
	if await player.open(st_wav2):
		await frames(2)
		var rc_before: int = player.playback.get_reference_count()
		settings.apply("speaker_display", settings.SpeakerDisplay.WAVES)
		await frames(6)
		stage._process(0.016)
		var rc_after: int = player.playback.get_reference_count()
		check(stage._last_playback_id == player.playback.get_instance_id() and rc_after == rc_before, "activating WAVES does not add strong reference to playback (id %d/%d rc %d->%d)" % [stage._last_playback_id, player.playback.get_instance_id(), rc_before, rc_after])
		var sig_20: String = stage._last_ghost_sig
		var vis_count_20: int = stage._waves_mm.multimesh.visible_instance_count
		settings.apply("stereo_angle", 60.0)
		await frames(4)
		stage._process(0.016)
		var sig_60: String = stage._last_ghost_sig
		check(vis_count_20 == 16, "2.0 WAVES sets visible_instance_count to 16")
		check(sig_20 != sig_60 and sig_60.contains(":"), "ghost_sig updates on stereo_angle 20 -> 60 (%s -> %s)" % [sig_20, sig_60])
		var hmat2 := stage._horizon_mesh.material_override as ShaderMaterial
		check(int(hmat2.get_shader_parameter(&"speaker_count")) == 2, "horizon ring shader reports 2 speakers on 2.0 stereo")
		check(stage._crest._canvas.title == "2.0 VIRTUAL SPEAKERS" or stage._crest._canvas.title == "2.0 STEREO", "3D stage crest updates on 2.0 stereo (%s)" % stage._crest._canvas.title)
		settings.apply("speaker_display", settings.SpeakerDisplay.OFF)
		await frames(2)
		check(stage._crest._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and not stage._crest.visible, "3D stage crest disables SubViewport when OFF")
		settings.apply("speaker_display", settings.SpeakerDisplay.STAGE)
		check(not stage._crest._quad.visible and is_equal_approx(stage._smooth_rms[0], 0.0), "OFF -> STAGE hides crest quad until first update and starts with zero rms")
		stage._process(0.016)
		var old_accent := VpxTheme.ACCENT
		player.paused = true
		VpxTheme.set_accent(Color(0.95, 0.35, 0.25))
		stage._process(0.016)
		check(stage._crest._canvas.accent.is_equal_approx(VpxTheme.ACCENT) and stage._crest._viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "crest updates immediately when VpxTheme accent changes while paused")
		var old_v2: int = settings.volume
		settings.apply("volume", 55 if old_v2 != 55 else 60)
		check(not stage._crest._dirty and stage._crest._viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "unrelated volume change preserves pending crest UPDATE_ONCE")
		settings.apply("volume", old_v2)
		VpxTheme.set_accent(old_accent)
		player.paused = false
		settings.apply("stereo_mode", settings.StereoMode.OFF)
		stage._process(0.016)
		var t_off: String = stage._crest._canvas.title
		settings.apply("stereo_mode", settings.StereoMode.SPEAKERS)
		stage._process(0.016)
		var t_spk: String = stage._crest._canvas.title
		settings.apply("stereo_mode", settings.StereoMode.CROSSFEED)
		stage._process(0.016)
		var t_cf: String = stage._crest._canvas.title
		check(t_off != t_spk and t_spk != t_cf, "crest title updates on single _process after stereo_mode switch (%s -> %s -> %s)" % [t_off, t_spk, t_cf])
	var ss_tmp: Control = load("res://scripts/spatial_stage.gd").new()
	check(not ("_last_playback" in ss_tmp) and int(ss_tmp.get("_last_playback_id")) == 0, "SpatialStage tracks playback by instance id without strong ref")
	ss_tmp.free()
	settings.apply("stereo_angle", old_angle)
	settings.apply("stereo_mode", old_sm)
