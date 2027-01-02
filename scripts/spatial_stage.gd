class_name SpatialStage
extends PanelContainer

signal calibrate_center_requested
signal reset_center_requested

const SpeakerTelemetry := preload("res://scripts/speaker_telemetry.gd")
const SpeakerStageHook := preload("res://scripts/speaker_stage_hook.gd")

const SPEAKERS := [
	["C", 0.0, 0.0],
	["FR", 32.0, 1.0],
	["SR", 95.0, 1.0],
	["RR", 142.0, 1.0],
	["RL", -142.0, -1.0],
	["SL", -95.0, -1.0],
	["FL", -32.0, -1.0],
]


class RadarCanvas extends Control:
	signal preview_changed

	var head_yaw := 0.0
	var preview_yaw := 0.0
	var dragging := false
	var left_level := 0.0
	var right_level := 0.0
	var pulse_phase := 0.0
	var active_spatial := false
	var surround_level := 1.35
	var lfe_gain := 1.0
	var live_speakers: Array = []
	var has_live_layout := false
	var muted_levels := false
	var _cone_pts := PackedVector2Array()
	var _nose_pts := PackedVector2Array()

	func _init() -> void:
		custom_minimum_size = Vector2(210, 184)
		mouse_filter = MOUSE_FILTER_STOP
		_cone_pts.resize(14)
		_nose_pts.resize(3)
		Tooltips.set_text(self, "Drag to preview head-tracked 7.1 rotation · double-click to reset")

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.double_click and mb.pressed:
				dragging = false
				preview_yaw = 0.0
				queue_redraw()
				preview_changed.emit()
				accept_event()
				return
			dragging = mb.pressed
			if dragging:
				_aim_at(mb.position)
			accept_event()
		elif event is InputEventMouseMotion and dragging:
			_aim_at((event as InputEventMouseMotion).position)
			accept_event()

	func _aim_at(pos: Vector2) -> void:
		var center := size * 0.5 + Vector2(0.0, 6.0)
		var d := pos - center
		if d.length_squared() > 25.0:
			preview_yaw = atan2(d.x, -d.y)
			queue_redraw()
			preview_changed.emit()

	func _draw() -> void:
		var center := size * 0.5 + Vector2(0.0, 6.0)
		var radius := minf(size.x, size.y) * 0.37
		var accent := VpxTheme.ACCENT if active_spatial else VpxTheme.MUTED
		var accent_hi := VpxTheme.ACCENT_HOVER if active_spatial else VpxTheme.TEXT
		var surround := surround_level
		var lfe := lfe_gain
		var energy := clampf((left_level + right_level) * 0.5, 0.0, 1.0)

		# Concentric acoustic rings
		for frac in [0.36, 0.68, 1.0]:
			var alpha := 0.22 if frac >= 0.99 else 0.09
			draw_arc(center, radius * frac, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, alpha), 1.2, true)

		# LFE sub-bass pulse ring
		if active_spatial and lfe > 0.02:
			var lfe_r := radius * (0.28 + 0.16 * energy * clampf(lfe, 0.2, 1.5))
			draw_circle(center, lfe_r, Color(accent.r, accent.g, accent.b, 0.06 + 0.12 * energy))

		# Front cinema screen arc
		var arc_half := lerpf(0.32, 0.56, clampf(Settings.screen_curve, 0.0, 1.0))
		draw_arc(center, radius + 12.0, -PI * 0.5 - arc_half, -PI * 0.5 + arc_half, 24, Color(accent_hi, 0.85), 3.0, true)

		# Virtual 7.1 speakers
		var font := get_theme_font("font")
		var fsize := 12 if not VpxTheme.is_vr() else 14
		if has_live_layout and not live_speakers.is_empty():
			for slot: Dictionary in SpeakerTelemetry.ghost_slots():
				var gdeg := float(slot["azimuth"])
				var grad := deg_to_rad(-gdeg - 90.0)
				var gpos := center + Vector2(cos(grad), sin(grad)) * radius
				var covered := false
				for sp: Dictionary in live_speakers:
					if bool(sp.get("lfe", false)):
						continue
					var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
					var sdeg := rad_to_deg(atan2(-sdir.x, -sdir.z))
					if absf(wrapf(sdeg - gdeg, -180.0, 180.0)) < 22.0 and absf(float(sp.get("elevation", 0.0))) < 25.0:
						covered = true
						break
				if not covered:
					draw_arc(gpos, 9.0, 0.0, TAU, 18, Color(1.0, 1.0, 1.0, 0.14), 1.0, true)
			for sp: Dictionary in live_speakers:
				var label := str(sp.get("label", ""))
				var is_lfe := bool(sp.get("lfe", false))
				var el := float(sp.get("elevation", 0.0))
				var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
				var deg := rad_to_deg(atan2(sdir.x, -sdir.z))
				var rad := deg_to_rad(deg - 90.0)
				var sp_r := radius * (0.48 if is_lfe else (0.78 if el > 12.0 else (1.02 if el < -12.0 else 1.0)))
				var pos := center + Vector2(cos(rad), sin(rad)) * sp_r
				var rms := 0.0 if muted_levels else clampf(float(sp.get("rms", 0.0)), 0.0, 1.0)
				var low := 0.0 if muted_levels else clampf(float(sp.get("low", 0.0)), 0.0, 1.0)
				var high := 0.0 if muted_levels else clampf(float(sp.get("high", 0.0)), 0.0, 1.0)
				var glow := clampf(rms * 1.4, 0.0, 1.0)
				var sp_col := Color(accent.r + high * 0.25, accent.g + low * 0.15, accent.b + (1.0 - low) * 0.15, 1.0)
				if glow > 0.03:
					draw_circle(pos, 11.0 + glow * 10.0, Color(sp_col.r, sp_col.g, sp_col.b, 0.14 + glow * 0.26))
				var node_r := 11.0 if is_lfe else 12.0
				draw_circle(pos, node_r, VpxTheme.SURFACE_0)
				draw_arc(pos, node_r, 0.0, TAU, 24, accent_hi if glow > 0.3 else Color(accent, 0.65), 1.9 if glow > 0.3 else 1.3, true)
				if absf(el) > 12.0 and not is_lfe:
					draw_arc(pos, node_r + 3.0, 0.0, TAU, 24, Color(accent_hi, 0.45), 1.0, true)
				if font != null:
					var fs := (fsize - 2) if label.length() >= 3 else fsize
					var tsize := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
					draw_string(font, pos + Vector2(-tsize.x * 0.5, tsize.y * 0.32), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, VpxTheme.TEXT)
		else:
			for i in SPEAKERS.size():
				var sp: Array = SPEAKERS[i]
				var label: String = sp[0]
				var deg: float = sp[1]
				var side: float = sp[2]
				var rad := deg_to_rad(deg - 90.0)
				var pos := center + Vector2(cos(rad), sin(rad)) * radius
				var ch_lvl := left_level if side < 0.0 else (right_level if side > 0.0 else energy)
				var rear_scale := 1.0 if absf(deg) < 60.0 else clampf(surround * 0.65, 0.6, 1.35)
				var glow := clampf(ch_lvl * rear_scale, 0.0, 1.0) if active_spatial else 0.0
				if glow > 0.03:
					draw_circle(pos, 11.0 + glow * 9.0, Color(accent.r, accent.g, accent.b, 0.14 + glow * 0.22))
				draw_circle(pos, 12.0, VpxTheme.SURFACE_0)
				draw_arc(pos, 12.0, 0.0, TAU, 24, accent_hi if glow > 0.35 else Color(accent, 0.55 if active_spatial else 0.28), 1.8 if glow > 0.35 else 1.2, true)
				if font != null:
					var tsize := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
					draw_string(font, pos + Vector2(-tsize.x * 0.5, tsize.y * 0.32), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, VpxTheme.TEXT if active_spatial else VpxTheme.MUTED)

		var yaw := head_yaw + preview_yaw
		var cone_r := radius * 0.62
		var dir_a := yaw - PI * 0.5
		_cone_pts[0] = center
		for step in 13:
			var a := dir_a - 0.52 + float(step) / 12.0 * 1.04
			_cone_pts[step + 1] = center + Vector2(cos(a), sin(a)) * cone_r
		draw_colored_polygon(_cone_pts, Color(accent.r, accent.g, accent.b, 0.18 if active_spatial else 0.08))

		draw_circle(center, 13.0, VpxTheme.SURFACE_2)
		draw_arc(center, 13.0, 0.0, TAU, 24, accent_hi, 2.0, true)
		var fwd := Vector2(sin(yaw), -cos(yaw))
		var right := Vector2(cos(yaw), sin(yaw))
		_nose_pts[0] = center + fwd * 20.0
		_nose_pts[1] = center + fwd * 12.0 + right * 5.0
		_nose_pts[2] = center + fwd * 12.0 - right * 5.0
		draw_colored_polygon(_nose_pts, accent_hi)


var radar: RadarCanvas
var heading_label: Label
var preset_label: Label
var yaw_label: Label
var gain_label: Label
var calibrate_button: Button
var reset_button: Button
var player: VPXPlayer
var live_yaw := 0.0
var _last_stage_title := "7.1 SPATIAL STAGE"
var _last_spk_sig := ""
var _prev_max_spk := 0.0
var _last_playback_id := 0


func _ready() -> void:
	add_theme_stylebox_override("panel", _card_style())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", VpxTheme.gap_group())
	add_child(row)
	radar = RadarCanvas.new()
	radar.size_flags_vertical = SIZE_SHRINK_CENTER
	radar.preview_changed.connect(_on_preview_changed)
	row.add_child(radar)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.size_flags_vertical = SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 6)
	row.add_child(info)
	heading_label = Label.new()
	heading_label.theme_type_variation = &"SectionTitle"
	heading_label.text = "7.1 SPATIAL STAGE"
	info.add_child(heading_label)
	preset_label = Label.new()
	preset_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preset_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	info.add_child(preset_label)
	yaw_label = Label.new()
	yaw_label.theme_type_variation = &"Caption"
	VpxTheme.apply_tabular_numerals(yaw_label)
	info.add_child(yaw_label)
	gain_label = Label.new()
	gain_label.theme_type_variation = &"Caption"
	gain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	VpxTheme.apply_tabular_numerals(gain_label)
	info.add_child(gain_label)
	var cal_row := HBoxContainer.new()
	cal_row.add_theme_constant_override("separation", 8)
	info.add_child(cal_row)
	calibrate_button = Button.new()
	calibrate_button.text = "Set Center"
	calibrate_button.icon = VpxTheme.icon("recenter", 20)
	calibrate_button.custom_minimum_size.y = VpxTheme.min_hit()
	calibrate_button.size_flags_horizontal = SIZE_EXPAND_FILL
	calibrate_button.focus_mode = FOCUS_NONE
	Tooltips.set_text(calibrate_button, "Look forward and click to calibrate your current facing direction as Center (0°)")
	calibrate_button.pressed.connect(calibrate_center_requested.emit)
	cal_row.add_child(calibrate_button)
	reset_button = Button.new()
	reset_button.text = "Reset"
	reset_button.icon = VpxTheme.icon("reset", 20)
	reset_button.custom_minimum_size.y = VpxTheme.min_hit()
	reset_button.focus_mode = FOCUS_NONE
	Tooltips.set_text(reset_button, "Reset spatial center calibration and preview to screen center")
	reset_button.pressed.connect(reset_center_requested.emit)
	cal_row.add_child(reset_button)
	Settings.changed.connect(_sync)
	_sync()
	var vis := is_visible_in_tree()
	set_process(vis)
	SpeakerStageHook.set_radar_telemetry_demand(player, vis)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		var visible_now := is_visible_in_tree()
		set_process(visible_now)
		SpeakerStageHook.set_radar_telemetry_demand(player, visible_now)
		if not visible_now:
			_last_playback_id = 0
			if radar != null:
				radar.dragging = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if radar != null:
			radar.dragging = false


func _on_preview_changed() -> void:
	_update_yaw_label()
	_sync_calibration_buttons()


func set_head_yaw(radians: float) -> void:
	if is_finite(radians):
		live_yaw = radians


func snap_head_yaw(radians: float) -> void:
	if not is_finite(radians):
		return
	live_yaw = radians
	if radar != null:
		radar.head_yaw = radians
		radar.queue_redraw()
	_update_yaw_label()


func clear_preview() -> void:
	if radar != null:
		radar.preview_yaw = 0.0
		radar.queue_redraw()
	_update_yaw_label()
	_sync_calibration_buttons()


func _update_yaw_label() -> void:
	if yaw_label == null or radar == null:
		return
	var total_deg := roundi(rad_to_deg(wrapf(radar.head_yaw + radar.preview_yaw, -PI, PI)))
	var cal_note := " · Calibrated %+.0f°" % Settings.spatial_yaw_offset if absf(Settings.spatial_yaw_offset) > 0.05 else ""
	var prev_note := " (preview)" if absf(radar.preview_yaw) > 0.01 else ""
	var next_yaw := "Head orientation: %+d°%s%s" % [total_deg, cal_note, prev_note]
	if yaw_label.text != next_yaw:
		yaw_label.text = next_yaw


func _sync_calibration_buttons() -> void:
	if reset_button == null:
		return
	var has_offset := absf(Settings.spatial_yaw_offset) > 0.05
	var has_preview := radar != null and absf(radar.preview_yaw) > 0.01
	reset_button.disabled = not has_offset and not has_preview


func refresh_profile() -> void:
	add_theme_stylebox_override("panel", _card_style())
	if radar != null:
		radar.custom_minimum_size = Vector2(232, 200) if VpxTheme.is_vr() else Vector2(196, 174)
	var hit := VpxTheme.min_hit()
	var icon_sz := 22 if VpxTheme.is_vr() else 18
	if calibrate_button != null:
		calibrate_button.custom_minimum_size.y = hit
		calibrate_button.icon = VpxTheme.icon("recenter", icon_sz)
	if reset_button != null:
		reset_button.custom_minimum_size.y = hit
		reset_button.icon = VpxTheme.icon("reset", icon_sz)


func _card_style() -> StyleBoxFlat:
	var border := VpxTheme.RIM_BORDER.lerp(Color(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b, 0.30), 0.25)
	return VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.78), border, 1, VpxTheme.radius_md(), 14, 10)


var _sync_dirty := false


func _sync() -> void:
	if preset_label == null:
		return
	_sync_calibration_buttons()
	if not is_visible_in_tree() or PerfHelpers.viewport_disabled(self):
		_sync_dirty = true
		return
	_sync_dirty = false
	add_theme_stylebox_override("panel", _card_style())
	var active := Settings.spatial_audio
	radar.active_spatial = active
	var values: Dictionary = Settings.spatial_values()
	radar.surround_level = clampf(float(values.get("surround_level", 1.35)), 0.8, 3.0)
	radar.lfe_gain = clampf(float(values.get("lfe_gain", 1.0)), 0.0, 2.0)
	preset_label.text = "%s · %s" % [Settings.spatial_preset, "Head-tracked active" if active else "Spatial audio off"]
	gain_label.text = "Surround %.2f×  ·  LFE %.2f×  ·  Bass %+.1f dB" % [
		float(values.get("surround_level", 1.35)),
		float(values.get("lfe_gain", 1.0)),
		float(values.get("bass_db", 0.0)),
	]
	_update_yaw_label()
	_sync_calibration_buttons()
	radar.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or PerfHelpers.viewport_disabled(self):
		return
	if _sync_dirty:
		_sync()
	var bus := AudioServer.get_bus_index(VPXPlayer.OUTPUT_BUS)
	var target_l := 0.0
	var target_r := 0.0
	if bus >= 0:
		var db_l := AudioServer.get_bus_peak_volume_left_db(bus, 0)
		var db_r := AudioServer.get_bus_peak_volume_right_db(bus, 0)
		if is_finite(db_l):
			target_l = clampf((db_l + 54.0) / 48.0, 0.0, 1.0)
		if is_finite(db_r):
			target_r = clampf((db_r + 54.0) / 48.0, 0.0, 1.0)
	var rate := 1.0 - exp(-delta * 16.0)
	var prev_l := radar.left_level
	var prev_r := radar.right_level
	var prev_yaw := radar.head_yaw
	var playback: Object = player.playback if player != null else null
	var pb_id := playback.get_instance_id() if playback != null and is_instance_valid(playback) else 0
	if pb_id != _last_playback_id:
		_last_playback_id = pb_id
		SpeakerStageHook.set_radar_telemetry_demand(player, true)
	var sample_data := SpeakerTelemetry.sample(playback)
	var spk_list: Array = sample_data["speakers"]
	var spk_sig := ""
	for sp: Dictionary in spk_list:
		spk_sig += "%s:%d," % [str(sp.get("label", "")), roundi(float(sp.get("azimuth", 0.0)))]
	var is_paused := player != null and (player.paused or not player.is_playing())
	var live_changed := radar.has_live_layout != (not spk_list.is_empty()) or spk_sig != _last_spk_sig or radar.muted_levels != is_paused
	_last_spk_sig = spk_sig
	radar.live_speakers = spk_list
	radar.has_live_layout = not spk_list.is_empty()
	radar.muted_levels = is_paused
	var next_title := str(sample_data["stage_title"])
	if next_title != _last_stage_title:
		_last_stage_title = next_title
		heading_label.text = next_title
		live_changed = true
	var max_spk := 0.0
	if not is_paused:
		for sp: Dictionary in spk_list:
			max_spk = maxf(max_spk, float(sp.get("rms", 0.0)))
	var spk_active := max_spk > 0.005 or _prev_max_spk > 0.005
	_prev_max_spk = max_spk
	radar.left_level = lerpf(radar.left_level, target_l, rate)
	radar.right_level = lerpf(radar.right_level, target_r, rate)
	radar.head_yaw = lerp_angle(radar.head_yaw, live_yaw, 1.0 - exp(-delta * 14.0))
	if live_changed or spk_active or absf(radar.left_level - prev_l) > 0.002 or absf(radar.right_level - prev_r) > 0.002 or absf(radar.head_yaw - prev_yaw) > 0.0005:
		_update_yaw_label()
		_sync_calibration_buttons()
		radar.queue_redraw()
