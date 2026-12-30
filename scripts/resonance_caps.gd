extends RefCounted

const CAP_SPECTRUM := 1
const CAP_WAVE := 2
const CAP_HISTORY := 4
const CAP_SPECTRAL := 8
const CAP_STEREO := 16
const CAP_SCOPE := 32
const CAP_DIRECTIONS := 64
const CAP_AFFECT := 128
const CAP_TIMELINE := 256
const CAP_CHANNELS := 512

const STEREO_SCOPE_STYLES := {1: true, 2: true, 20: true, 21: true, 22: true, 23: true, 24: true, 31: true, 36: true, 40: true}

const STEREO_MASKS := [
	19, 32, 0, 19, 2, 18, 19, 2, 18, 2, 17, 2, 22, 1, 2, 22,
	1, 1, 18, 1, 0, 0, 0, 0, 0, 2, 1, 2, 2, 2, 1, 0,
	1, 1, 1, 1, 0, 8, 1, 1, 0, 1, 3, 3, 1, 3,
]

const STEREO_LIMITS := [
	[9999, 9999, 9999, 1], [24, 1536, 5, 3], [48, 9999, 0, 0], [12, 9999, 0, 8], [9999, 1501, 9999, 0], [9999, 9999, 0, 8], [80, 320, 48, 0], [9999, 9999, 9999, 0],
	[9999, 480, 0, 8], [9999, 2000, 2, 0], [29, 576, 0, 8], [9999, 1200, 9999, 0], [32, 2400, 0, 8], [9999, 1600, 9999, 0], [9999, 2500, 2, 0], [9999, 1600, 0, 8],
	[3, 9999, 0, 0], [20, 9999, 0, 2], [48, 960, 46, 8], [96, 960, 0, 1], [24, 1536, 18, 0], [9999, 4096, 6, 1], [24, 768, 2, 0], [72, 1536, 0, 1],
	[16, 1024, 1, 0], [9999, 1500, 9999, 0], [48, 768, 1, 0], [9999, 1500, 9999, 0], [9999, 0, 9999, 1], [0, 9999, 9999, 0], [96, 96, 7, 0], [40, 0, 12, 0],
	[9999, 0, 9999, 0], [96, 1536, 5, 0], [9999, 0, 9999, 0], [96, 48, 7, 0], [48, 512, 0, 0], [20, 172, 9, 0], [9999, 0, 18, 0], [48, 1536, 6, 0],
	[48, 0, 6, 0], [9999, 0, 9, 0], [9999, 9999, 9999, 9999], [9999, 9999, 9999, 0], [9999, 9999, 9999, 9999], [9999, 9999, 9999, 9999],
]

const STEREO_LINE_SHAPES := {
	0: [0], 11: [2], 16: [0], 21: [0], 29: [2], 30: [0], 33: [2],
	35: [0], 37: [2], 38: [2], 40: [2], 41: [2], 44: [2],
}

const PULSE_LIMITS := [
	[9999, 9999, 9999, 3], [9999, 1601, 9999, 2], [9999, 2601, 9999, 3], [9999, 9999, 12, 2], [9999, 9999, 9999, 2],
]

static var _wg_geo := PackedVector4Array()
static var _wg_col := PackedVector4Array()
static var _wg_pool := PackedFloat32Array()


static func stereo_mask_for(preset_index: int, stereo_start: int, psyche_start: int, milkdrop_start: int, world_start: int) -> int:
	if preset_index >= world_start:
		return 18
	if preset_index >= psyche_start and preset_index < milkdrop_start:
		return 3
	if preset_index >= stereo_start and preset_index < psyche_start:
		var style := preset_index - stereo_start
		if style >= 0 and style < STEREO_MASKS.size():
			return STEREO_MASKS[style]
	return 0


static func caps_for(preset_index: int, pulse_start: int, stereo_start: int, psyche_start: int, milkdrop_start: int, live_start: int, projectm_start: int, spectrogram_start: int, world_start: int) -> int:
	if preset_index >= world_start:
		return CAP_STEREO | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= spectrogram_start:
		return CAP_SPECTRAL
	if preset_index >= projectm_start:
		return CAP_SPECTRUM | CAP_WAVE | CAP_SPECTRAL | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= live_start:
		return CAP_SPECTRUM | CAP_WAVE | CAP_HISTORY | CAP_SPECTRAL | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= milkdrop_start:
		return CAP_WAVE | CAP_SPECTRAL | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= psyche_start:
		return CAP_STEREO | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= stereo_start:
		var style := preset_index - stereo_start
		return CAP_STEREO | (CAP_SCOPE if STEREO_SCOPE_STYLES.has(style) else 0) | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= pulse_start:
		return CAP_SPECTRUM | CAP_HISTORY | CAP_SPECTRAL | CAP_CHANNELS | CAP_AFFECT | CAP_TIMELINE
	if preset_index >= 7:
		return CAP_SPECTRAL | CAP_CHANNELS | CAP_AFFECT | CAP_TIMELINE
	if preset_index < 3:
		return CAP_SPECTRUM | CAP_WAVE | CAP_DIRECTIONS | CAP_AFFECT | CAP_TIMELINE
	if preset_index < 6:
		return CAP_SPECTRUM | CAP_WAVE | CAP_HISTORY | CAP_DIRECTIONS | CAP_CHANNELS | CAP_AFFECT | CAP_TIMELINE
	return CAP_SPECTRUM | CAP_WAVE | CAP_HISTORY | CAP_CHANNELS | CAP_AFFECT | CAP_TIMELINE


static func sync_preset_buffers(field: Variant, prev_caps: int, next_caps: int) -> void:
	if ((next_caps & ~prev_caps) & CAP_SPECTRUM) != 0:
		field.spectrum_settled = false
	var dropped := prev_caps & ~next_caps
	if dropped == 0:
		return
	if (dropped & CAP_HISTORY) != 0 and field.history_image != null:
		field.history_image.fill(Color(0, 0, 0, 0))
		field.history_texture.update(field.history_image)
		field.history_position = 0
		field.history_elapsed = 0.0
	if (dropped & CAP_SPECTRAL) != 0 and field.spectral_history_image != null:
		field.spectral_history_image.fill(Color(0, 0, 0, 0))
		field.spectral_history_texture.update(field.spectral_history_image)
		field.spectral_history_position = 0
		field.spectral_history_elapsed = 0.0
		field.spectral_history_duration = 0.0
	if (dropped & CAP_WAVE) != 0:
		field.clear_waveform()
	if (dropped & CAP_SCOPE) != 0:
		field.stereo.clear_scope()


static func _palette3(x: float, ca: Color, cb: Color, cc: Color) -> Color:
	var f := fposmod(x, 1.0) * 3.0
	if f < 1.0:
		return ca.lerp(cb, smoothstep(0.0, 1.0, f))
	if f < 2.0:
		return cb.lerp(cc, smoothstep(0.0, 1.0, f - 1.0))
	return cc.lerp(ca, smoothstep(0.0, 1.0, f - 2.0))


static func apply_world_ground_sources(material: ShaderMaterial, stereo: Object, world_style: int, spread: float, colours: Array[Color]) -> void:
	var src_dist := 10.5 if world_style == 1 else (8.0 if world_style == 2 else 9.0)
	var pool_scale := 0.15 if world_style == 2 else 0.3
	var sources: PackedVector4Array = stereo.sources
	var infos: PackedVector4Array = stereo.source_info
	var bursts: PackedVector4Array = stereo.source_bursts
	if _wg_geo.size() != 8:
		_wg_geo.resize(8)
		_wg_col.resize(8)
		_wg_pool.resize(8)
	var count := 0
	var ca := colours[0]
	var cb := colours[1]
	var cc := colours[2]
	for i in 8:
		var s := sources[i]
		var info := infos[i]
		var alive := info.w * smoothstep(0.03, 0.18, s.z)
		if alive <= 0.0:
			continue
		var a := clampf(s.x, -1.0, 1.0) * spread
		var d := src_dist - s.z * 1.2
		var b := bursts[i]
		var wave_gain := clampf(b.w, 0.0, 1.0) * exp(-b.z * 1.4) * 0.55 * alive
		var c := _palette3(info.x, ca, cb, cc)
		_wg_geo[count] = Vector4(sin(a) * d, -cos(a) * d, b.z * 7.0, wave_gain)
		_wg_col[count] = Vector4(c.r, c.g, c.b, 1.0)
		_wg_pool[count] = s.z * pool_scale * alive
		count += 1
	material.set_shader_parameter(&"world_src_count", count)
	material.set_shader_parameter(&"world_src_geo", _wg_geo)
	material.set_shader_parameter(&"world_src_col", _wg_col)
	material.set_shader_parameter(&"world_src_pool", _wg_pool)


static func apply_frame_uniforms(field: Variant, caps: int, stereo_mask: int, response_intensity: float, response_sensitivity: float, response_motion: float, dim: float, palette: float, world: bool) -> void:
	var has_spectral := (caps & CAP_SPECTRAL) != 0
	var has_history := (caps & CAP_HISTORY) != 0
	var has_stereo := (caps & CAP_STEREO) != 0
	var has_scope := (caps & CAP_SCOPE) != 0
	var use_affect := (caps & CAP_AFFECT) != 0
	var use_timeline := (caps & CAP_TIMELINE) != 0
	var sh_head := posmod(int(field.spectral_history_position) - 1, 192) if float(field.spectral_history_duration) >= 1.0 / 45.0 else -1
	var sh_frac := float(field.spectral_history_elapsed) * 45.0
	var sh_ch := 1 if int(field.source_count) == 1 else 2
	var sh_valid := minf(1.0, float(field.spectral_history_duration) / 3.8)
	var h_head := float(int(field.history_position) - 1) / 192.0
	var h_frac := float(field.history_elapsed) * 90.0
	var layer_dim := dim * (Settings.visualizer_overlay_opacity if bool(field.compositing_overlay) else 1.0)
	var pres := 0.35 + float(field.presence) * 0.65
	var bcount := float(field.beat_count)
	var pidx: int = field.preset_index
	var milkdrop: bool = pidx >= field.MILKDROP_START and pidx < field.LIVE_START
	var live: bool = pidx >= field.LIVE_START and pidx < field.PROJECTM_START
	var studio: bool = pidx >= field.STEREO_START + 30 and pidx < field.PSYCHE_START
	var spread: float = field.source_spread() if studio else 0.9
	var layer_affect := use_affect
	var sky_affect := use_affect
	var mats: Array = field.materials
	var lyrs: Array = field.layers
	for kind in mats.size():
		if lyrs[kind].multimesh.visible_instance_count == 0:
			continue
		var material: ShaderMaterial = mats[kind]
		if pidx >= 3 and pidx < 7:
			material.set_shader_parameter(&"source_count", field.source_count if pidx == 6 else 0)
		if has_spectral:
			material.set_shader_parameter(&"spectral_history_head", sh_head)
			material.set_shader_parameter(&"spectral_history_fraction", sh_frac)
			material.set_shader_parameter(&"spectral_channel_count", sh_ch)
			material.set_shader_parameter(&"spectral_history_valid", sh_valid)
		if has_history:
			material.set_shader_parameter(&"history_head", h_head)
			material.set_shader_parameter(&"history_fraction", h_frac)
		if pidx < 7:
			material.set_shader_parameter(&"audio_basis", field.audio_basis)
			material.set_shader_parameter(&"presence", pres)
			material.set_shader_parameter(&"preset", field.preset)
		material.set_shader_parameter(&"clock", field.clock)
		material.set_shader_parameter(&"intensity", response_intensity)
		material.set_shader_parameter(&"sensitivity", response_sensitivity)
		material.set_shader_parameter(&"motion", response_motion)
		material.set_shader_parameter(&"bass", field.bass)
		material.set_shader_parameter(&"mids", field.mids)
		material.set_shader_parameter(&"treble", field.treble)
		material.set_shader_parameter(&"impulse", field.impulse)
		material.set_shader_parameter(&"transients", field.transients)
		material.set_shader_parameter(&"beat_age", field.beat_age)
		material.set_shader_parameter(&"beat_count", bcount)
		material.set_shader_parameter(&"travel", field.travel)
		material.set_shader_parameter(&"spin", field.spin)
		material.set_shader_parameter(&"surge", field.surge)
		material.set_shader_parameter(&"stereo_width", field.stereo_width)
		material.set_shader_parameter(&"correlation", field.correlation)
		material.set_shader_parameter(&"palette", palette)
		material.set_shader_parameter(&"dim", layer_dim)
		if has_stereo:
			field.stereo.apply(material, stereo_mask, has_scope)
		if studio:
			material.set_shader_parameter(&"source_spread", spread)
		if layer_affect:
			field.affect.apply(material)
		if use_timeline:
			if world:
				field.timeline.apply(material)
			else:
				field.timeline.apply_affect_overrides(material)
				field.timeline.apply_pulse_uniforms(material)
		if not studio and (caps & CAP_TIMELINE) != 0:
			field.signals.apply_uniforms(material, field.timeline.period)
		if world:
			field._apply_world(material)
			if kind == 0:
				apply_world_ground_sources(material, field.stereo, field.world_style(), field.source_spread(), field.world_colours)
	var sky_mat: ShaderMaterial = field.sky_material
	if pidx < field.PULSE_START:
		sky_mat.set_shader_parameter(&"source_count", field.source_count if pidx >= 6 else 0)
	if (caps & (CAP_HISTORY | CAP_CHANNELS)) != 0:
		sky_mat.set_shader_parameter(&"channel_left", field.channel_levels[0])
		sky_mat.set_shader_parameter(&"channel_right", field.channel_levels[1])
	sky_mat.set_shader_parameter(&"clock", float(field.clock) * response_motion)
	sky_mat.set_shader_parameter(&"bass", field.bass)
	sky_mat.set_shader_parameter(&"mids", field.mids)
	sky_mat.set_shader_parameter(&"treble", field.treble)
	sky_mat.set_shader_parameter(&"transients", field.transients)
	sky_mat.set_shader_parameter(&"palette", palette)
	sky_mat.set_shader_parameter(&"beat_age", field.beat_age)
	sky_mat.set_shader_parameter(&"beat_count", bcount)
	sky_mat.set_shader_parameter(&"travel", field.travel)
	sky_mat.set_shader_parameter(&"spin", field.spin)
	sky_mat.set_shader_parameter(&"sensitivity", response_sensitivity)
	sky_mat.set_shader_parameter(&"intensity", response_intensity)
	sky_mat.set_shader_parameter(&"dim", dim)
	if bool(field.compositing_overlay):
		sky_mat.set_shader_parameter(&"overlay_opacity", Settings.visualizer_atmosphere * Settings.visualizer_overlay_opacity)
	if has_stereo:
		field.stereo.apply_sky(sky_mat, stereo_mask)
	if sky_affect:
		field.affect.apply(sky_mat)
	if use_timeline:
		if world:
			field.timeline.apply(sky_mat)
		else:
			field.timeline.apply_affect_overrides(sky_mat)
			field.timeline.apply_pulse_uniforms(sky_mat)
	if not studio and (caps & CAP_TIMELINE) != 0:
		field.signals.apply_uniforms(sky_mat, field.timeline.period)
	if world:
		field._apply_world(sky_mat)


static func apply_preset_resources(field: Variant) -> void:
	var pidx: int = field.preset_index
	var pulse: bool = pidx >= field.PULSE_START and pidx < field.STEREO_START
	var world_scene: bool = field.is_world_scene()
	var spectrogram_scene: bool = pidx >= field.SPECTROGRAM_START and not world_scene
	var immersive_scene: bool = pidx >= field.IMMERSIVE_START and pidx < field.SPECTROGRAM_START
	var projectm_scene: bool = pidx >= field.PROJECTM_START and pidx < field.IMMERSIVE_START
	var live_scene: bool = pidx >= field.LIVE_START and pidx < field.PROJECTM_START
	var milkdrop: bool = pidx >= field.MILKDROP_START and pidx < field.LIVE_START
	var psyche: bool = pidx >= field.PSYCHE_START and pidx < field.MILKDROP_START
	var image_scene: bool = pidx >= field.STEREO_START and pidx < field.PSYCHE_START
	var s_style: int = pidx - field.STEREO_START
	var stereo_shader := "resonance_stereo" if s_style < 20 else ("resonance_stereo_scope" if s_style < 30 else "resonance_studio")
	var shader_name := "resonance_world" if world_scene else "resonance_spectrogram" if spectrogram_scene else "resonance_immersive" if immersive_scene else "resonance_projectm" if projectm_scene else "resonance_live" if live_scene else "resonance_milkdrop" if milkdrop else "resonance_legacy" if pidx < 3 else ("resonance_psyche" if psyche else (stereo_shader if image_scene else ("resonance_pulse" if pulse else ("resonance_depth" if pidx >= 7 else "resonance"))))
	var shader: Shader = field._shader(shader_name)
	for kind in field.materials.size():
		var material: ShaderMaterial = field.materials[kind]
		material.shader = shader
		material.set_shader_parameter("shape", kind)
		material.set_shader_parameter("spectrum_texture", field.texture)
		material.set_shader_parameter("wave_texture", field.wave_texture)
		material.set_shader_parameter("history_texture", field.history_texture)
		material.set_shader_parameter("spectral_history_texture", field.spectral_history_texture)
		material.set_shader_parameter("depth_style", maxi(0, pidx - 7))
		material.set_shader_parameter("pulse_style", maxi(0, pidx - field.PULSE_START))
		material.set_shader_parameter("stereo_style", maxi(0, s_style))
		material.set_shader_parameter("psyche_style", maxi(0, pidx - field.PSYCHE_START))
		material.set_shader_parameter("live_style", maxi(0, pidx - field.LIVE_START))
		material.set_shader_parameter("projectm_style", maxi(0, pidx - field.PROJECTM_START))
		material.set_shader_parameter("spectrogram_style", maxi(0, pidx - field.SPECTROGRAM_START))
		material.set_shader_parameter("immersive_style", maxi(0, pidx - field.IMMERSIVE_START))
		material.set_shader_parameter("object_count", field.IMMERSIVE_LIMITS[pidx - field.IMMERSIVE_START].x if immersive_scene else 0)
		material.set_shader_parameter("milkdrop_style", maxi(0, pidx - field.MILKDROP_START))
		material.set_shader_parameter("world_style", field.world_style())
		field.stereo.bind(material)
	if world_scene:
		field.materials[0].shader = field._shader("resonance_world_ground")
	field.layers[1].multimesh.mesh = field.live_particle_mesh if live_scene else field.particle_mesh
	if (live_scene or spectrogram_scene or immersive_scene) and field.live_mesh == null:
		field.live_mesh = build_strip(160)
	if (live_scene or psyche or world_scene or (image_scene and s_style == 11) or (pulse and pidx - field.PULSE_START == 1)) and field.ring_mesh == null:
		field.ring_mesh = build_strip(64)
	if ((image_scene and STEREO_LINE_SHAPES.has(s_style)) or (pulse and pidx - field.PULSE_START == 1)) and field.line_mesh == null:
		field.line_mesh = build_strip(2)
	if psyche:
		var p_idx: int = pidx - field.PSYCHE_START
		if field.psyche_meshes[p_idx] == null:
			field.psyche_meshes[p_idx] = build_strip(field.PSYCHE_SEGMENTS[p_idx])
	if ((pidx >= 7 and pidx < field.PULSE_START) or (projectm_scene and pidx != field.PROJECTM_START + 4)) and field.surface_mesh == null:
		field.surface_mesh = build_surface(48, 192)
		field.spectrogram_meshes[1] = field.surface_mesh
	for kind in [0, 2, 3]:
		field.layers[kind].multimesh.mesh = (field.live_mesh if kind == 0 else (field.strip_mesh if kind == 3 else field.ring_mesh)) if live_scene else (field.psyche_meshes[pidx - field.PSYCHE_START] if kind == 0 else field.ring_mesh) if psyche else (field.surface_mesh if kind == 2 and pidx >= 7 and pidx < field.PULSE_START else field.strip_mesh)
	if pulse and pidx - field.PULSE_START == 1:
		field.layers[0].multimesh.mesh = field.ring_mesh
		field.layers[2].multimesh.mesh = field.ring_mesh
		field.layers[3].multimesh.mesh = field.line_mesh
	if image_scene:
		if s_style == 11:
			field.layers[0].multimesh.mesh = field.ring_mesh
		for kind: int in STEREO_LINE_SHAPES.get(s_style, []):
			field.layers[kind].multimesh.mesh = field.line_mesh
	if spectrogram_scene:
		field.layers[0].multimesh.mesh = field._spectrogram_mesh()
		field.layers[2].multimesh.mesh = field.live_mesh
	if immersive_scene:
		var im_style: int = pidx - field.IMMERSIVE_START
		if im_style == 3:
			if field.immersive_hex_mesh == null:
				field.immersive_hex_mesh = build_surface(24, 4)
			field.layers[0].multimesh.mesh = field.immersive_hex_mesh
		elif im_style == 6:
			if field.immersive_poly_mesh == null:
				field.immersive_poly_mesh = build_surface(12, 2)
			field.layers[0].multimesh.mesh = field.immersive_poly_mesh
		elif im_style == 8:
			if field.immersive_sail_mesh == null:
				field.immersive_sail_mesh = build_surface(16, 2)
			field.layers[0].multimesh.mesh = field.immersive_sail_mesh
		else:
			if field.immersive_mesh == null:
				field.immersive_mesh = build_surface(128, 12)
			field.layers[0].multimesh.mesh = field.immersive_mesh
		field.layers[2].multimesh.mesh = field.live_mesh
	if world_scene:
		if field.world_ground_mesh == null:
			field.world_ground_mesh = build_surface(192, 96)
		field.layers[0].multimesh.mesh = field.world_ground_mesh
		field.layers[1].multimesh.mesh = field.live_particle_mesh
		field.layers[2].multimesh.mesh = field.ring_mesh
		field.layers[3].multimesh.mesh = field.ring_mesh
		field.world_colours = field._world_palette(0)
	if projectm_scene:
		if pidx == field.PROJECTM_START + 4 and field.projectm_sun_mesh == null:
			field.projectm_sun_mesh = SphereMesh.new()
			field.projectm_sun_mesh.radius = 1.0
			field.projectm_sun_mesh.height = 2.0
			field.projectm_sun_mesh.radial_segments = 64
			field.projectm_sun_mesh.rings = 32
		field.layers[3].multimesh.mesh = field.projectm_sun_mesh if pidx == field.PROJECTM_START + 4 else field.surface_mesh
	var sky_name := "resonance_world_sky" if world_scene else "resonance_spectrogram_sky" if spectrogram_scene else "resonance_immersive_sky" if immersive_scene else "resonance_projectm_sky" if projectm_scene else "resonance_live_sky" if live_scene else "resonance_psyche_sky" if milkdrop else "resonance_sky_legacy" if pidx < 3 else ("resonance_psyche_sky" if psyche else ("resonance_stereo_sky" if image_scene else ("resonance_pulse_sky" if pulse else "resonance_sky")))
	field.sky_material.shader = field._shader(sky_name)
	field.sky_material.set_shader_parameter("spectrogram_style", maxi(0, pidx - field.SPECTROGRAM_START))
	field.sky_material.set_shader_parameter("world_style", field.world_style())
	field.sky_material.set_shader_parameter("live_style", maxi(0, pidx - field.LIVE_START))
	field.sky_material.set_shader_parameter("projectm_style", maxi(0, pidx - field.PROJECTM_START))
	field.sky_material.set_shader_parameter("immersive_style", maxi(0, pidx - field.IMMERSIVE_START))
	field.sky_material.set_shader_parameter("pulse_style", maxi(0, pidx - field.PULSE_START))
	field.sky_material.set_shader_parameter("stereo_style", maxi(0, s_style))
	field.sky_material.set_shader_parameter("psyche_style", 0 if live_scene else 1 if milkdrop else maxi(0, pidx - field.PSYCHE_START))
	field.stereo.bind(field.sky_material)
	field.sky_material.set_shader_parameter("spectrum_texture", field.texture)


static func display_refresh_rate() -> float:
	var refresh := 90.0
	if DisplayServer.get_name() != "headless":
		refresh = maxf(60.0, DisplayServer.screen_get_refresh_rate())
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized() and xr.has_method("get_display_refresh_rate"):
		refresh = maxf(60.0, xr.get_display_refresh_rate())
	return refresh


static func build_strip(segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	vertices.resize((segments + 1) * 2)
	var indices := PackedInt32Array()
	indices.resize(segments * 6)
	var idx := 0
	for i in segments + 1:
		var u := float(i) / segments
		vertices[i * 2] = Vector3(u, -1.0, 0.0)
		vertices[i * 2 + 1] = Vector3(u, 1.0, 0.0)
		if i < segments:
			var a := i * 2
			indices[idx] = a; indices[idx + 1] = a + 1; indices[idx + 2] = a + 2
			indices[idx + 3] = a + 1; indices[idx + 4] = a + 3; indices[idx + 5] = a + 2
			idx += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func build_octahedron() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 4, 2, 1, 3, 4, 1, 5, 3, 1, 2, 5])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func build_surface(frequency_segments: int, time_segments: int) -> ArrayMesh:
	var cols := frequency_segments + 1
	var vertices := PackedVector3Array()
	vertices.resize(cols * (time_segments + 1))
	var indices := PackedInt32Array()
	indices.resize(frequency_segments * time_segments * 6)
	var vidx := 0
	var idx := 0
	for row in time_segments + 1:
		var v := float(row) / time_segments
		for column in cols:
			vertices[vidx] = Vector3(float(column) / frequency_segments, v, 0.0)
			if row < time_segments and column < frequency_segments:
				var a := vidx
				var b := a + cols
				indices[idx] = a; indices[idx + 1] = b; indices[idx + 2] = a + 1
				indices[idx + 3] = a + 1; indices[idx + 4] = b; indices[idx + 5] = b + 1
				idx += 6
			vidx += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
