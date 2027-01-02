class_name SpeakerStage3D
extends Node3D

const SpeakerTelemetry := preload("res://scripts/speaker_telemetry.gd")
const SpeakerStageHook := preload("res://scripts/speaker_stage_hook.gd")
const SpeakerStageCrest := preload("res://scripts/speaker_stage_crest.gd")
const HorizonShader := preload("res://shaders/speaker_horizon.gdshader")
const WavesShader := preload("res://shaders/speaker_waves.gdshader")
const MAX_SPEAKERS := 16
const WAVES_PER_SPEAKER := 8
const RING_RADIUS := 2.6
const LFE_OFFSET := Vector3(0.0, -0.98, -2.40)

var player: VPXPlayer
var camera: Camera3D
var screen: Node3D

var _horizon_mesh: MeshInstance3D
var _horizon_mat: ShaderMaterial
var _crest: SpeakerStageCrest
var _ghost_group: Node3D
var _ghost_nodes: Array[MeshInstance3D] = []
var _pods_group: Node3D
var _pods: Array[Dictionary] = []
var _waves_mm: MultiMeshInstance3D
var _waves_mat: ShaderMaterial
var _smooth_rms: PackedFloat32Array
var _smooth_low: PackedFloat32Array
var _smooth_mid: PackedFloat32Array
var _smooth_high: PackedFloat32Array
var _wave_phase: PackedFloat32Array
var _ribbon_phase: PackedFloat32Array
var _horizon_data: Array[Vector4] = []
var _last_playback_id := 0
var _cached_layout_meta: Dictionary = {}
var _meta_timer := 0.0
var _last_meta_count := -1
var _clock := 0.0
var _built := false
var _last_ghost_sig := "<unset>"


func _ready() -> void:
	_smooth_rms.resize(MAX_SPEAKERS)
	_smooth_low.resize(MAX_SPEAKERS)
	_smooth_mid.resize(MAX_SPEAKERS)
	_smooth_high.resize(MAX_SPEAKERS)
	_wave_phase.resize(MAX_SPEAKERS)
	_ribbon_phase.resize(MAX_SPEAKERS)
	_horizon_data.resize(MAX_SPEAKERS)
	for i in MAX_SPEAKERS:
		_horizon_data[i] = Vector4.ZERO
	sync_settings()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	var ring_torus := TorusMesh.new()
	ring_torus.inner_radius = RING_RADIUS - 0.018
	ring_torus.outer_radius = RING_RADIUS + 0.018
	ring_torus.rings = 96
	ring_torus.ring_segments = 6
	_horizon_mat = ShaderMaterial.new()
	_horizon_mat.shader = HorizonShader
	_horizon_mat.render_priority = 2
	_horizon_mesh = MeshInstance3D.new()
	_horizon_mesh.mesh = ring_torus
	_horizon_mesh.material_override = _horizon_mat
	_horizon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_horizon_mesh)

	_crest = SpeakerStageCrest.new()
	add_child(_crest)

	_ghost_group = Node3D.new()
	add_child(_ghost_group)
	var ghost_torus := TorusMesh.new()
	ghost_torus.inner_radius = 0.085
	ghost_torus.outer_radius = 0.10
	ghost_torus.rings = 24
	ghost_torus.ring_segments = 6
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.no_depth_test = true
	ghost_mat.render_priority = 2
	ghost_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.14)
	for slot: Dictionary in SpeakerTelemetry.ghost_slots():
		var gm := MeshInstance3D.new()
		gm.mesh = ghost_torus
		gm.material_override = ghost_mat
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var az := deg_to_rad(float(slot["azimuth"]))
		var pos := Vector3(-sin(az), 0.0, -cos(az)) * RING_RADIUS
		gm.transform = Transform3D(Basis.looking_at(-pos, Vector3.UP), pos)
		gm.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		gm.set_meta("azimuth", float(slot["azimuth"]))
		_ghost_group.add_child(gm)
		_ghost_nodes.append(gm)

	_pods_group = Node3D.new()
	add_child(_pods_group)
	var pod_ring := TorusMesh.new()
	pod_ring.inner_radius = 0.115
	pod_ring.outer_radius = 0.145
	pod_ring.rings = 28
	pod_ring.ring_segments = 6
	var pod_core := SphereMesh.new()
	pod_core.radius = 0.048
	pod_core.height = 0.096
	pod_core.radial_segments = 16
	pod_core.rings = 8
	for _i in MAX_SPEAKERS:
		var root := Node3D.new()
		root.visible = false
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.no_depth_test = true
		rmat.render_priority = 5
		rmat.albedo_color = Color(VpxTheme.ACCENT, 0.85)
		var ring_mi := MeshInstance3D.new()
		ring_mi.mesh = pod_ring
		ring_mi.material_override = rmat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_mi.rotation.x = PI * 0.5
		root.add_child(ring_mi)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.no_depth_test = true
		cmat.render_priority = 5
		cmat.albedo_color = Color(VpxTheme.ACCENT_HOVER, 0.72)
		var core_mi := MeshInstance3D.new()
		core_mi.mesh = pod_core
		core_mi.material_override = cmat
		core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core_mi)
		var lbl := Label3D.new()
		lbl.font_size = 42
		lbl.pixel_size = 0.0028
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.render_priority = 6
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		lbl.position = Vector3(0.0, 0.24, 0.0)
		root.add_child(lbl)
		_pods_group.add_child(root)
		_pods.append({"root": root, "ring": ring_mi, "ring_mat": rmat, "core": core_mi, "core_mat": cmat, "label": lbl})

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	mm.mesh = qm
	mm.instance_count = MAX_SPEAKERS * WAVES_PER_SPEAKER
	mm.custom_aabb = AABB(Vector3(-8.0, -8.0, -8.0), Vector3(16.0, 16.0, 16.0))
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, Color(0, 0, 0, 0))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	_waves_mat = ShaderMaterial.new()
	_waves_mat.shader = WavesShader
	_waves_mat.render_priority = 4
	_waves_mm = MultiMeshInstance3D.new()
	_waves_mm.multimesh = mm
	_waves_mm.material_override = _waves_mat
	_waves_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waves_mm.extra_cull_margin = 8.0
	_waves_mm.visible = false
	add_child(_waves_mm)


func sync_settings() -> void:
	var mode := Settings.speaker_display
	var active := mode != Settings.SpeakerDisplay.OFF
	if active:
		_ensure_built()
	visible = active
	set_process(active)
	_last_meta_count = -1
	_meta_timer = 0.0
	if not active:
		_last_playback_id = 0
		_smooth_rms.fill(0.0)
		_smooth_low.fill(0.0)
		_smooth_mid.fill(0.0)
		_smooth_high.fill(0.0)
		_last_ghost_sig = "<unset>"
		for i in _horizon_data.size():
			_horizon_data[i] = Vector4.ZERO
		for pod: Dictionary in _pods:
			(pod["root"] as Node3D).visible = false
		for gm: MeshInstance3D in _ghost_nodes:
			gm.visible = true
		if _horizon_mat != null:
			_horizon_mat.set_shader_parameter(&"speaker_count", 0)
			_horizon_mat.set_shader_parameter(&"lfe_energy", 0.0)
			_horizon_mat.set_shader_parameter(&"wave_mode", 0.0)
			_horizon_mat.set_shader_parameter(&"speaker_data", _horizon_data)
	if _waves_mm != null and mode != Settings.SpeakerDisplay.WAVES:
		_waves_mm.visible = false
		_waves_mm.multimesh.visible_instance_count = 0
	if _crest != null:
		_crest.set_active(active)
	SpeakerStageHook.sync_playback_telemetry(player)


func _process(delta: float) -> void:
	var mode := Settings.speaker_display
	if mode == Settings.SpeakerDisplay.OFF:
		visible = false
		set_process(false)
		return
	var dt := minf(delta, 0.1)
	if camera != null:
		global_position = camera.global_position
	var screen_basis := screen.global_basis.orthonormalized() if screen != null else Basis.IDENTITY
	var cal := Basis(Vector3.UP, -deg_to_rad(Settings.spatial_yaw_offset))
	global_basis = (screen_basis * cal).orthonormalized()
	_clock = wrapf(_clock + dt, 0.0, TAU * 100.0)

	var playback: Object = player.playback if player != null else null
	var pb_id := playback.get_instance_id() if playback != null and is_instance_valid(playback) else 0
	var pb_changed := pb_id != _last_playback_id
	if pb_changed:
		_last_playback_id = pb_id
		SpeakerStageHook.sync_playback_telemetry(player)
	var speakers: Array = SpeakerTelemetry.speakers_only(playback)
	var count := mini(speakers.size(), MAX_SPEAKERS)
	_meta_timer += dt
	if pb_changed or count != _last_meta_count or _meta_timer >= 0.25:
		_last_meta_count = count
		_meta_timer = 0.0
		var info: Dictionary = playback.get_audio_info() if playback != null and playback.has_method("get_audio_info") else {}
		_cached_layout_meta = SpeakerTelemetry.layout_meta(info)
	var show_waves := mode == Settings.SpeakerDisplay.WAVES
	var audio_active := player != null and player.is_playing() and not player.paused
	var mm := _waves_mm.multimesh
	mm.visible_instance_count = (count * WAVES_PER_SPEAKER) if (show_waves and count > 0) else 0
	_waves_mm.visible = show_waves and count > 0
	if show_waves and count > 0:
		_waves_mat.set_shader_parameter(&"clock", _clock)
		_waves_mat.set_shader_parameter(&"intensity", clampf(maxf(Settings.visualizer_intensity, 0.75), 0.35, 1.5))
		_waves_mat.set_shader_parameter(&"accent_color", Vector3(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b))

	var ghost_sig := ""
	for i in count:
		var sp_g: Dictionary = speakers[i]
		ghost_sig += "%s:%d," % [str(sp_g.get("label", "")), roundi(float(sp_g.get("azimuth", 0.0)))]
	if ghost_sig != _last_ghost_sig:
		_last_ghost_sig = ghost_sig
		for gm: MeshInstance3D in _ghost_nodes:
			var g_az := float(gm.get_meta("azimuth", 0.0))
			var covered := false
			for i in count:
				var sp: Dictionary = speakers[i]
				if bool(sp.get("lfe", false)):
					continue
				var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
				var sdeg := rad_to_deg(atan2(-sdir.x, -sdir.z))
				if absf(wrapf(sdeg - g_az, -180.0, 180.0)) < 22.0 and absf(float(sp.get("elevation", 0.0))) < 25.0:
					covered = true
					break
			gm.visible = not covered

	var atk := 1.0 - exp(-dt * 24.0)
	var rel := 1.0 - exp(-dt * 7.5)
	var h_count := 0
	var lfe_e := 0.0
	for i in MAX_SPEAKERS:
		var pod: Dictionary = _pods[i]
		var root := pod["root"] as Node3D
		if i >= count:
			root.visible = false
			_smooth_rms[i] = 0.0
			_smooth_low[i] = 0.0
			_smooth_mid[i] = 0.0
			_smooth_high[i] = 0.0
			continue
		var sp: Dictionary = speakers[i]
		var is_lfe := bool(sp.get("lfe", false))
		var raw_rms := clampf(float(sp.get("rms", 0.0)) * 2.2, 0.0, 1.0) if audio_active else 0.0
		var raw_low := clampf(float(sp.get("low", 0.0)) * 2.4, 0.0, 1.0) if audio_active else 0.0
		var raw_mid := clampf(float(sp.get("mid", 0.0)) * 2.4, 0.0, 1.0) if audio_active else 0.0
		var raw_high := clampf(float(sp.get("high", 0.0)) * 2.8, 0.0, 1.0) if audio_active else 0.0
		_smooth_rms[i] = lerpf(_smooth_rms[i], raw_rms, atk if raw_rms > _smooth_rms[i] else rel)
		_smooth_low[i] = lerpf(_smooth_low[i], raw_low, atk if raw_low > _smooth_low[i] else rel)
		_smooth_mid[i] = lerpf(_smooth_mid[i], raw_mid, atk if raw_mid > _smooth_mid[i] else rel)
		_smooth_high[i] = lerpf(_smooth_high[i], raw_high, atk if raw_high > _smooth_high[i] else rel)
		var e := _smooth_rms[i]
		_wave_phase[i] = wrapf(_wave_phase[i] + dt * (0.48 + 0.55 * e), 0.0, 1000.0)
		_ribbon_phase[i] = wrapf(_ribbon_phase[i] + dt * (1.6 + _smooth_high[i] * 1.4), 0.0, TAU * 100.0)

		var sdir: Vector3 = sp.get("dir", Vector3.FORWARD)
		if sdir.length_squared() < 0.001:
			sdir = Vector3.FORWARD
		if is_lfe:
			lfe_e = maxf(lfe_e, e)
		else:
			_horizon_data[h_count] = Vector4(atan2(-sdir.x, -sdir.z), e, _smooth_low[i], _smooth_high[i])
			h_count += 1
		var pos := LFE_OFFSET if is_lfe else sdir.normalized() * RING_RADIUS
		root.visible = true
		var up_ref := Vector3.FORWARD if absf(pos.normalized().y) > 0.94 else Vector3.UP
		root.transform = Transform3D(Basis.looking_at(-pos, up_ref), pos)
		var scale_f := 1.0 + e * 0.45
		(pod["ring"] as Node3D).scale = Vector3.ONE * scale_f
		(pod["core"] as Node3D).scale = Vector3.ONE * (0.85 + e * 0.85)
		var lfe_col := Color(1.0, 0.56, 0.18)
		var base_col := lfe_col if is_lfe else VpxTheme.ACCENT
		var hi_col := Color(1.0, 0.82, 0.48) if is_lfe else VpxTheme.ACCENT_HOVER
		var rmat := pod["ring_mat"] as StandardMaterial3D
		rmat.albedo_color = Color(base_col.lerp(hi_col, e), 0.42 + e * 0.55)
		var cmat := pod["core_mat"] as StandardMaterial3D
		cmat.albedo_color = Color(hi_col, 0.25 + e * 0.72)
		var lbl := pod["label"] as Label3D
		var sp_label := str(sp.get("label", ""))
		if lbl.text != sp_label:
			lbl.text = sp_label
		lbl.modulate = Color(1.0, 1.0, 1.0, 0.65 + e * 0.35)
		lbl.position = Vector3(0.0, -0.22 if is_lfe else 0.24, 0.0)

		if show_waves:
			var wave_basis := root.transform.basis.orthonormalized()
			for w in WAVES_PER_SPEAKER:
				var idx := i * WAVES_PER_SPEAKER + w
				var is_ribbon := w >= 5
				var depth_frac := float(w % 5) / 4.0 if not is_ribbon else float(w - 5) / 2.0
				var travel := (0.10 + depth_frac * 0.72) if not is_ribbon else (0.18 + depth_frac * 0.48)
				var w_pos := pos.lerp(Vector3.ZERO, travel * 0.60)
				var quad_sz := (0.55 + e * 0.75 + depth_frac * 0.55) if not is_ribbon else (0.70 + e * 0.90)
				var phase_val := (_ribbon_phase[i] + float(w - 5) * (TAU / 3.0)) if is_ribbon else (_wave_phase[i] + float(w) / 5.0 + float(i) * 0.13)
				mm.set_instance_transform(idx, Transform3D(wave_basis.scaled_local(Vector3(quad_sz, quad_sz, 1.0)), w_pos))
				mm.set_instance_color(idx, Color(_smooth_low[i], _smooth_mid[i], _smooth_high[i], e))
				mm.set_instance_custom_data(idx, Color(phase_val, 1.0 if is_ribbon else 0.0, e, 1.0 if is_lfe else 0.0))

	if _horizon_mat != null:
		_horizon_mat.set_shader_parameter(&"clock", _clock)
		_horizon_mat.set_shader_parameter(&"wave_mode", 1.0 if show_waves else 0.0)
		_horizon_mat.set_shader_parameter(&"lfe_energy", lfe_e)
		_horizon_mat.set_shader_parameter(&"speaker_count", h_count)
		_horizon_mat.set_shader_parameter(&"speaker_data", _horizon_data)
		_horizon_mat.set_shader_parameter(&"accent_color", Vector3(VpxTheme.ACCENT.r, VpxTheme.ACCENT.g, VpxTheme.ACCENT.b))
	if _crest != null:
		_crest.update_state(dt, _cached_layout_meta, speakers, _smooth_rms, show_waves, not audio_active)
