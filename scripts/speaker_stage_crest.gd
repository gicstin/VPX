class_name SpeakerStageCrest
extends Node3D

const SpeakerTelemetry := preload("res://scripts/speaker_telemetry.gd")
const CANVAS_SIZE := Vector2i(440, 96)
const CREST_OFFSET := Vector3(0.0, -0.64, -2.52)
const REDRAW_INTERVAL := 0.033
const LEVEL_EPS := 0.018


class CrestCanvas extends Control:
	var title := "NO AUDIO"
	var subtitle := ""
	var speakers: Array = []
	var levels: PackedFloat32Array
	var show_waves := false
	var paused := false
	var accent := Color(0.32, 0.65, 1.0)
	var _box: StyleBoxFlat

	func _init() -> void:
		size = Vector2(CANVAS_SIZE)
		custom_minimum_size = Vector2(CANVAS_SIZE)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if _box == null:
			_box = StyleBoxFlat.new()
			_box.set_corner_radius_all(18)
			_box.set_border_width_all(2)
		_box.bg_color = Color(VpxTheme.SURFACE_0, 0.78)
		_box.border_color = Color(accent, 0.55)
		draw_style_box(_box, Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)))

		var font := get_theme_font("font")
		if font != null:
			var t_col := Color(VpxTheme.TEXT, 0.96 if not paused else 0.68)
			var s_col := Color(VpxTheme.ACCENT_HOVER if show_waves and not paused else VpxTheme.MUTED, 0.88)
			draw_string(font, Vector2(20.0, 42.0), title, HORIZONTAL_ALIGNMENT_LEFT, 300.0, 18, t_col)
			draw_string(font, Vector2(20.0, 68.0), subtitle, HORIZONTAL_ALIGNMENT_LEFT, 300.0, 12, s_col)

		var center := Vector2(376.0, 48.0)
		var radius := 31.0
		draw_arc(center, radius, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.16), 1.2, true)
		draw_arc(center, radius + 5.0, -PI * 0.5 - 0.42, -PI * 0.5 + 0.42, 16, Color(accent, 0.75), 2.2, true)

		for slot: Dictionary in SpeakerTelemetry.ghost_slots():
			var gdeg := float(slot["azimuth"])
			var grad := deg_to_rad(-gdeg - 90.0)
			var gpos := center + Vector2(cos(grad), sin(grad)) * radius
			var covered := false
			for sp: Dictionary in speakers:
				if bool(sp.get("lfe", false)):
					continue
				var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
				var sdeg := rad_to_deg(atan2(-sdir.x, -sdir.z))
				if absf(wrapf(sdeg - gdeg, -180.0, 180.0)) < 22.0 and absf(float(sp.get("elevation", 0.0))) < 25.0:
					covered = true
					break
			if not covered:
				draw_arc(gpos, 3.2, 0.0, TAU, 12, Color(1.0, 1.0, 1.0, 0.22), 1.0, true)

		var lfe_col := Color(1.0, 0.56, 0.18)
		for i in speakers.size():
			var sp: Dictionary = speakers[i]
			var is_lfe := bool(sp.get("lfe", false))
			var lvl := levels[i] if i < levels.size() else 0.0
			if paused:
				lvl = 0.0
			var pos: Vector2
			if is_lfe:
				pos = center + Vector2(0.0, -radius * 0.42)
			else:
				var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
				var deg := rad_to_deg(atan2(sdir.x, -sdir.z))
				var rad := deg_to_rad(deg - 90.0)
				pos = center + Vector2(cos(rad), sin(rad)) * radius
			var base_col := lfe_col if is_lfe else accent
			if lvl > 0.03:
				draw_circle(pos, 5.0 + lvl * 6.0, Color(base_col, 0.22 + lvl * 0.34))
			var dot_r := 3.8 + lvl * 1.8
			draw_circle(pos, dot_r, base_col.lerp(Color.WHITE, lvl * 0.45))

		draw_circle(center, 2.5, Color(1.0, 1.0, 1.0, 0.55))


var _viewport: SubViewport
var _canvas: CrestCanvas
var _quad: MeshInstance3D
var _material: StandardMaterial3D
var _last_sig := ""
var _last_levels: PackedFloat32Array
var _redraw_timer := 0.0
var _dirty := true


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = CANVAS_SIZE
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.msaa_2d = SubViewport.MSAA_4X
	_viewport.set_meta("vpx_text_size_exempt", true)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	_canvas = CrestCanvas.new()
	_viewport.add_child(_canvas)

	var qm := QuadMesh.new()
	qm.size = Vector2(0.72, 0.156)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true
	_material.cull_mode = BaseMaterial3D.CULL_BACK
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_material.render_priority = 3
	_material.albedo_texture = _viewport.get_texture()

	_quad = MeshInstance3D.new()
	_quad.mesh = qm
	_quad.material_override = _material
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visible = false
	add_child(_quad)
	transform = Transform3D(Basis.looking_at(CREST_OFFSET, Vector3.UP), CREST_OFFSET)
	_last_levels.resize(16)
	visible = false


func set_active(active: bool) -> void:
	if visible == active:
		return
	visible = active
	if _quad != null:
		_quad.visible = false
	if not active:
		if _viewport != null:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_dirty = true


func update_state(dt: float, meta: Dictionary, speakers: Array, smooth_rms: PackedFloat32Array, show_waves: bool, paused: bool) -> void:
	if not visible or _canvas == null or _viewport == null:
		return
	var count := mini(speakers.size(), 16)
	var raw_title := str(meta.get("stage_title", "NO AUDIO")).to_upper()
	var title := raw_title.trim_suffix(" STAGE")
	if count == 0:
		title = "NO AUDIO"
	var subtitle: String
	if count == 0:
		subtitle = "PLAY AUDIO TO INSPECT"
	elif paused:
		subtitle = "%d CH · PAUSED" % count
	else:
		subtitle = "%d CH · %s" % [count, "WAVES" if show_waves else "STAGE"]

	var spk_sig := ""
	var max_delta := 0.0
	for i in count:
		var sp: Dictionary = speakers[i]
		spk_sig += "%s:%d," % [str(sp.get("label", "")), roundi(float(sp.get("azimuth", 0.0)))]
		var lvl := 0.0 if paused else (smooth_rms[i] if i < smooth_rms.size() else 0.0)
		max_delta = maxf(max_delta, absf(lvl - _last_levels[i]))
	var sig := "%s|%s|%s|%s|%s" % [title, subtitle, str(show_waves), str(paused), spk_sig]
	_redraw_timer += dt
	var sig_changed := sig != _last_sig or _dirty or not _canvas.accent.is_equal_approx(VpxTheme.ACCENT)
	if not sig_changed and (max_delta <= LEVEL_EPS or _redraw_timer < REDRAW_INTERVAL):
		return
	_last_sig = sig
	_dirty = false
	_redraw_timer = 0.0
	_canvas.title = title
	_canvas.subtitle = subtitle
	_canvas.speakers = speakers
	_canvas.levels = smooth_rms
	_canvas.show_waves = show_waves
	_canvas.paused = paused
	_canvas.accent = VpxTheme.ACCENT
	for i in 16:
		_last_levels[i] = 0.0 if (paused or i >= count) else (smooth_rms[i] if i < smooth_rms.size() else 0.0)
	_quad.visible = true
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
