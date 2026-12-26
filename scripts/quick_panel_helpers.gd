extends RefCounted

const Rows := preload("res://scripts/rows.gd")
const PanoramaFiles := preload("res://scripts/panorama_files.gd")


static func rebuild_tracks(qp: Control) -> void:
	if qp.audio_list == null and qp.subtitle_list == null:
		return
	var tracks: Node = qp.player.tracks
	if qp.audio_list != null:
		var audio := []
		for track in tracks.audio_tracks:
			audio.append([tracks.audio_label(track["index"]), track["index"]])
		if not audio.is_empty():
			audio.append(["Off", -1])
		qp._fill_list(qp.audio_list, audio, tracks.audio_choice, func(value: int) -> void: tracks.select_audio(value), "No audio in this video")
	if qp.subtitle_list == null:
		return
	var query: String = qp.subtitle_query.strip_edges().to_lower()
	var subtitles := [["Off", -1]]
	for i in tracks.subtitle_tracks.size():
		var label: String = tracks.subtitle_label(i)
		if not query.is_empty() and not query in label.to_lower():
			continue
		subtitles.append([label, i])
	qp._fill_list(qp.subtitle_list, subtitles, tracks.subtitle_choice, func(value: int) -> void: tracks.select_subtitle(value), "")
	if tracks.subtitle_tracks.is_empty():
		Rows.hint(qp.subtitle_list, "No subtitles loaded. Subtitles beside the video are also found automatically.")
	elif subtitles.size() == 1 and not query.is_empty():
		Rows.hint(qp.subtitle_list, "No subtitle matches.")


static func sync_panel(qp: Control) -> void:
	var flat := Settings.projection == Settings.ProjectionMode.FLAT
	if qp.spirit_level != null:
		qp.spirit_level.visible = SpiritLevel.applicable(qp.player, flat)
	if qp.level_button != null:
		qp.level_button.visible = qp.spirit_level.visible
	var vr := VpxTheme.is_vr()
	for row in qp.flat_rows:
		row.visible = flat
	for row in qp.vr_flat_rows:
		row.visible = flat and vr
	for row in qp.immersive_rows:
		row.visible = not flat
	for row in qp.vr_immersive_rows:
		row.visible = not flat and vr
	for row in qp.vr_only_rows:
		row.visible = vr
	if qp.screen_hint != null:
		qp.screen_hint.visible = not flat
	var hdr: bool = qp.player.is_image() and qp.player.current_path.get_extension().to_lower() in PanoramaFiles.HDR_EXTENSIONS
	for row in qp.hdr_rows:
		row.visible = hdr
	if not qp._preset_buttons.is_empty():
		var matching := Settings.matching_preset()
		for i in qp._preset_buttons.size():
			qp._preset_buttons[i].set_pressed_no_signal(i == matching)


static func ensure_page(qp: Control, index: int) -> void:
	if index < 0 or index >= qp._page_built.size() or qp._page_built[index] != 0:
		return
	qp._page_built[index] = 1
	qp._page_builders[index].call(qp.pages[index])
	if index == 3 or index == 4:
		rebuild_tracks(qp)
	elif index == 5:
		qp._rebuild_marks()
	sync_panel(qp)
