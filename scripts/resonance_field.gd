class_name ResonanceField
extends Node3D

signal activity_changed

const RESPONSE_PROFILES := preload("res://scripts/visualizer_response_profiles.gd")
const BANDS := 48
const ROWS := 50
const COUNTS := [Vector4i(24, 900, 12, 4), Vector4i(40, 2400, 20, 6), Vector4i(64, 5200, 32, 8)]
const LEGACY_COUNTS := [Vector4i(12, 900, 8, 0), Vector4i(20, 2400, 14, 0), Vector4i(32, 5200, 24, 0)]
const DEPTH_COUNTS := [Vector4i(48, 0, 2, 0), Vector4i(72, 0, 2, 0), Vector4i(96, 0, 2, 0)]
const PULSE_COUNTS := [Vector4i(64, 1600, 32, 3), Vector4i(96, 3200, 48, 3), Vector4i(128, 5200, 64, 3)]
const PULSE_START := 17
const STEREO_COUNTS := [Vector4i(96, 2000, 48, 16), Vector4i(128, 3600, 64, 16), Vector4i(160, 5200, 96, 16)]
const STEREO_START := 22
const PSYCHE_COUNTS := [Vector4i(127, 900, 24, 24), Vector4i(191, 1400, 32, 32), Vector4i(255, 2000, 48, 48)]
const PSYCHE_LIMITS := [Vector4i(160, 2000, 6, 20), Vector4i(255, 1400, 10, 0), Vector4i(55, 1600, 7, 48), Vector4i(96, 1400, 24, 4), Vector4i(128, 1400, 6, 0), Vector4i(47, 2000, 48, 48), Vector4i(72, 1728, 6, 0), Vector4i(96, 1400, 5, 0)]
const PSYCHE_SEGMENTS := [96, 8, 192, 96, 64, 32, 48, 96]
const PSYCHE_START := 68
const LIVE_START := 80
const SPECTROGRAM_START := 102
const SPECTROGRAM_COUNTS := [Vector4i(8, 0, 192, 0), Vector4i(8, 0, 384, 0), Vector4i(8, 0, 384, 0)]
const WORLD_START := 110
const WORLD_COUNTS := [Vector4i(1, 1400, 24, 40), Vector4i(1, 2800, 24, 40), Vector4i(1, 4600, 24, 40)]
const WORLD_STRUCTURES := [24, 32, 40]
const WORLD_GROUND := [-1.5, -1.6, -4.0]
const WORLD_PALETTES := [
	[[Color(0.12, 0.42, 1.0), Color(0.95, 0.3, 0.75), Color(1.0, 0.78, 0.32)], [Color(0.1, 0.85, 0.65), Color(0.3, 0.35, 1.0), Color(0.95, 0.95, 0.6)], [Color(1.0, 0.35, 0.15), Color(0.65, 0.15, 0.9), Color(1.0, 0.85, 0.5)], [Color(0.3, 0.6, 1.0), Color(0.15, 1.0, 0.8), Color(1.0, 0.5, 0.75)]],
	[[Color(1.0, 0.62, 0.22), Color(0.55, 0.25, 1.0), Color(1.0, 0.92, 0.7)], [Color(0.25, 0.55, 1.0), Color(1.0, 0.3, 0.45), Color(0.85, 0.95, 1.0)], [Color(0.95, 0.85, 0.35), Color(0.2, 0.75, 0.9), Color(1.0, 0.55, 0.3)], [Color(0.75, 0.2, 0.55), Color(1.0, 0.7, 0.3), Color(0.6, 0.85, 1.0)]],
	[[Color(0.05, 0.55, 0.9), Color(0.25, 1.0, 0.75), Color(0.75, 0.4, 1.0)], [Color(0.1, 0.35, 0.85), Color(1.0, 0.45, 0.75), Color(0.3, 1.0, 0.9)], [Color(0.0, 0.7, 0.75), Color(0.6, 0.95, 0.3), Color(1.0, 0.65, 0.4)], [Color(0.2, 0.25, 0.9), Color(0.15, 0.9, 1.0), Color(1.0, 0.95, 0.6)]],
]
const IMMERSIVE_START := 92
const IMMERSIVE_COUNTS := [Vector4i(64, 240, 128, 0), Vector4i(64, 480, 144, 0), Vector4i(64, 900, 192, 0)]
const IMMERSIVE_LIMITS := [Vector2i(18, 36), Vector2i(12, 96), Vector2i(12, 48), Vector2i(54, 108), Vector2i(28, 56), Vector2i(8, 16), Vector2i(64, 128), Vector2i(8, 32), Vector2i(48, 96), Vector2i(16, 64)]
const PROJECTM_START := 86
const PROJECTM_COUNTS := [Vector4i(48, 480, 12, 0), Vector4i(72, 900, 18, 0), Vector4i(96, 1500, 24, 0)]
const LIVE_COUNTS := [Vector4i(48, 900, 12, 4), Vector4i(72, 1700, 20, 6), Vector4i(96, 2800, 28, 8)]
const MILKDROP_START := 76
const MILKDROP_COUNTS := [Vector4i(32, 700, 8, 0), Vector4i(48, 1400, 12, 0), Vector4i(64, 2000, 16, 0)]
const SPECTRAL_HISTORY_RATE := 45.0
const WAVE_SAMPLES := 256
const HISTORY_SAMPLES := 192
const HISTORY_RATE := 90.0
static var _shader_cache := {}

var SPECTROGRAM_SHADER: Shader:
	get:
		return _shader("resonance_spectrogram")

static func _shader(shader_name: String) -> Shader:
	var cached: Shader = _shader_cache.get(shader_name)
	if cached == null:
		cached = load("res://shaders/" + shader_name + ".gdshader")
		_shader_cache[shader_name] = cached
	return cached

var camera: Camera3D
var anchor: Node3D
var audio_anchor: Node3D
var menu: Node3D
var player: VPXPlayer
var active := false
var texture: ImageTexture
var layers: Array[MultiMeshInstance3D] = []
var materials: Array[ShaderMaterial] = []
var sky_material: ShaderMaterial
var sky: MeshInstance3D
var vr_zoom := false
var clock := 0.0
var presence := 0.0
var bass := 0.0
var mids := 0.0
var treble := 0.0
var impulse := 0.0
var stereo_width := 0.0
var correlation := 1.0
var preset := Vector3(1, 0, 0)
var response_profile := Vector3.ONE
var preset_index := 0
var selected_preset := -1
var has_audio := false
var preset_elapsed := 0.0
var quality := 1
var quality_elapsed := 0.0
var slow_frames := 0.0
var fast_frames := 0.0
var menu_covered := false
var audio_basis := Basis.IDENTITY
var wave_image: Image
var wave_texture: ImageTexture
var wave_active := false
var domain_targets := Vector3.ZERO
var transients := Vector3.ZERO
var beat_age := 4.0
var beat_count := 0
var travel := 0.0
var spin := 0.0
var surge := 0.0
var desired_presence := 0.0
var image: Image
var spectrum_targets := PackedFloat32Array()
var spectrum_levels := PackedFloat32Array()
var spectrum_settled := true
var spectrum_settled_delta := INF
var source_count := 2
var channel_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var channel_levels: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var history_image: Image
var history_texture: ImageTexture
var history_position := 0
var history_elapsed := 0.0
var spectral_history_image: Image
var spectral_history_row: Image
var spectral_history_texture: ImageTexture
var spectral_history_position := 0
var spectral_history_elapsed := 0.0
var spectral_history_duration := 0.0
var scene_opacity := 1.0
var compositing_overlay := false
var overlay_shaders: Dictionary = {}
var overlay_sources: Dictionary = {}
var live_particle_mesh: QuadMesh
var particle_mesh: ArrayMesh
var live_mesh: ArrayMesh
var strip_mesh: ArrayMesh
var surface_mesh: ArrayMesh
var spectrogram_meshes: Array[ArrayMesh] = []
var immersive_mesh: ArrayMesh
var immersive_hex_mesh: ArrayMesh
var immersive_poly_mesh: ArrayMesh
var immersive_sail_mesh: ArrayMesh
var projectm_sun_mesh: SphereMesh
var psyche_meshes: Array[ArrayMesh] = []
var ring_mesh: ArrayMesh
var line_mesh: ArrayMesh
var psyche_bass := 0.0
const MusicSignals := preload("res://scripts/music_signals.gd")
var stereo := StereoImage.new()
var affect := MusicAffect.new()
var timeline := MusicTimeline.new()
var signals := MusicSignals.new()
var music_time := -1.0
var timeline_beats := 0
var _last_feed_time := -1.0
var _pending_kick_conf := 0.0
var world_ground_mesh: ArrayMesh
var world_colours: Array[Color] = [Color(0.12, 0.42, 1.0), Color(0.95, 0.3, 0.75), Color(1.0, 0.78, 0.32)]


func _ready() -> void:
	name = "ResonanceField"
	visible = false
	var empty := PackedByteArray()
	empty.resize(BANDS * ROWS * 4)
	image = Image.create_from_data(BANDS, ROWS, false, Image.FORMAT_RF, empty)
	texture = ImageTexture.create_from_image(image)
	spectrum_targets.resize(BANDS * ROWS)
	spectrum_levels.resize(BANDS * ROWS)
	history_image = Image.create_empty(HISTORY_SAMPLES, 2, false, Image.FORMAT_RGBAF)
	history_image.fill(Color(0, 0, 0, 0))
	history_texture = ImageTexture.create_from_image(history_image)
	spectral_history_image = Image.create_empty(BANDS, HISTORY_SAMPLES * 2, false, Image.FORMAT_RF)
	spectral_history_image.fill(Color(0, 0, 0, 0))
	spectral_history_texture = ImageTexture.create_from_image(spectral_history_image)
	spectral_history_row = Image.create_empty(BANDS, 2, false, Image.FORMAT_RF)
	var wave_empty := PackedByteArray()
	wave_empty.resize(WAVE_SAMPLES * 2 * 4)
	wave_image = Image.create_from_data(WAVE_SAMPLES, 2, false, Image.FORMAT_RF, wave_empty)
	wave_texture = ImageTexture.create_from_image(wave_image)
	spectrogram_meshes.resize(3)
	psyche_meshes.resize(PSYCHE_SEGMENTS.size())
	Settings.changed.connect(_settings_changed)
	_settings_changed()


var _scene_built := false


func _ensure_scene() -> void:
	if _scene_built:
		return
	_scene_built = true
	sky = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 65.0
	sphere.height = 130.0
	sphere.radial_segments = 32
	sphere.rings = 16
	sky.mesh = sphere
	sky_material = ShaderMaterial.new()
	sky_material.shader = _shader("resonance_sky")
	sky.material_override = sky_material
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sky)
	strip_mesh = _strip(256)
	particle_mesh = _octahedron()
	live_particle_mesh = QuadMesh.new()
	live_particle_mesh.size = Vector2(2, 2)
	for kind in 4:
		var layer := MultiMeshInstance3D.new()
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = particle_mesh if kind == 1 else strip_mesh
		instances.instance_count = maxi(WORLD_COUNTS[2][kind], maxi(SPECTROGRAM_COUNTS[2][kind], maxi(IMMERSIVE_COUNTS[2][kind], maxi(maxi(maxi(COUNTS[2][kind], DEPTH_COUNTS[2][kind]), maxi(PULSE_COUNTS[2][kind], STEREO_COUNTS[2][kind])), PSYCHE_COUNTS[2][kind]))))
		instances.custom_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x52534E43 + kind
		for i in instances.instance_count:
			instances.set_instance_transform(i, Transform3D.IDENTITY)
			instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.03, 0.98), rng.randf(), fmod(float(i) * 0.61803398875, 1.0)))
		layer.multimesh = instances
		var material := ShaderMaterial.new()
		material.shader = _shader("resonance")
		material.set_shader_parameter("shape", kind)
		material.set_shader_parameter("spectrum_texture", texture)
		material.set_shader_parameter("wave_texture", wave_texture)
		material.set_shader_parameter("history_texture", history_texture)
		layer.material_override = material
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.extra_cull_margin = 40.0
		add_child(layer)
		layers.append(layer)
		materials.append(material)
	_apply_preset()
	_apply_quality()


func _settings_changed() -> void:
	if selected_preset != Settings.visualizer_preset:
		selected_preset = Settings.visualizer_preset
		preset_index = selected_preset
		preset_elapsed = 0.0
		_apply_preset()
	if Settings.visualizer_quality > 0:
		quality = Settings.visualizer_quality - 1
	_apply_quality()
	_apply_compositing()


func cycle_preset() -> void:
	preset_elapsed = 0.0
	Settings.cycle_visualizer_preset(1)


const ResonanceCaps := preload("res://scripts/resonance_caps.gd")
var _caps := ResonanceCaps.CAP_SPECTRUM | ResonanceCaps.CAP_WAVE | ResonanceCaps.CAP_HISTORY
var _cached_refresh := 0.0
var _quality_check := 0.0
var _stereo_mask := StereoImage.MASK_ALL
var _timeline_live := {}


func needs_directions() -> bool:
	return (_caps & ResonanceCaps.CAP_DIRECTIONS) != 0


func needs_wave() -> bool:
	return (_caps & ResonanceCaps.CAP_WAVE) != 0


func needs_scope() -> bool:
	return (_caps & ResonanceCaps.CAP_SCOPE) != 0


func _apply_preset() -> void:
	response_profile = RESPONSE_PROFILES.VALUES.get(Settings.VISUALIZER_PRESETS[preset_index], Vector3.ONE)
	var prev_caps := _caps
	_caps = ResonanceCaps.caps_for(preset_index, PULSE_START, STEREO_START, PSYCHE_START, MILKDROP_START, LIVE_START, PROJECTM_START, SPECTROGRAM_START, WORLD_START)
	_stereo_mask = ResonanceCaps.stereo_mask_for(preset_index, STEREO_START, PSYCHE_START, MILKDROP_START, WORLD_START)
	stereo.sync_mask(_stereo_mask)
	ResonanceCaps.sync_preset_buffers(self, prev_caps, _caps)
	if not _scene_built:
		return
	ResonanceCaps.apply_preset_resources(self)
	scene_opacity = 0.0
	_apply_compositing(true)


func _overlay_shader(source: Shader, atmosphere: bool) -> Shader:
	source = overlay_sources.get(source, source)
	if overlay_shaders.has(source):
		return overlay_shaders[source]
	var shader := Shader.new()
	var code := source.code.replace("render_mode unshaded,", "render_mode unshaded, depth_test_disabled,")
	if atmosphere:
		code = code.replace("cull_front,", "depth_draw_never, cull_front,")
		if not code.contains("uniform float overlay_opacity"):
			code = code.replace("shader_type spatial;", "shader_type spatial;\nuniform float overlay_opacity = 1.0;")
		var end := code.rfind("}")
		code = code.insert(end, "\tALPHA = overlay_opacity;\n")
	shader.code = code
	overlay_shaders[source] = shader
	overlay_sources[shader] = source
	return shader


func _apply_compositing(force := false) -> void:
	if not _scene_built:
		return
	var overlay := player != null and player.is_visualizer_overlay_active()
	if overlay == compositing_overlay and not force:
		return
	compositing_overlay = overlay
	if is_world_scene() and not force:
		_apply_quality()
	var world_scene := is_world_scene()
	for kind in materials.size():
		var material := materials[kind]
		material.shader = _overlay_shader(material.shader, false) if overlay else overlay_sources.get(material.shader, material.shader)
		material.render_priority = -14 if overlay else (-2 if kind == 0 and world_scene else 0)
	sky_material.shader = _overlay_shader(sky_material.shader, true) if overlay else overlay_sources.get(sky_material.shader, sky_material.shader)
	sky_material.render_priority = -15 if overlay else 0


func _desktop_menu_covered() -> bool:
	return not vr_zoom and active and menu != null and menu.visible and not bool(menu.get("peeking"))


func _effective_quality() -> int:
	return 0 if menu_covered else clampi(quality, 0, 2)


func _spectrogram_mesh() -> ArrayMesh:
	var tier := _effective_quality()
	if spectrogram_meshes[tier] == null:
		spectrogram_meshes[tier] = _surface(96 if tier == 2 else 48, 96 if tier == 0 else 192)
	return spectrogram_meshes[tier]


func _apply_quality() -> void:
	if not _scene_built:
		return
	var tier := _effective_quality()
	var world_scene := is_world_scene()
	if preset_index >= SPECTROGRAM_START and not world_scene:
		layers[0].multimesh.mesh = _spectrogram_mesh()
	var counts: Array = WORLD_COUNTS if world_scene else SPECTROGRAM_COUNTS if preset_index >= SPECTROGRAM_START else IMMERSIVE_COUNTS if preset_index >= IMMERSIVE_START else PROJECTM_COUNTS if preset_index >= PROJECTM_START else LIVE_COUNTS if preset_index >= LIVE_START else MILKDROP_COUNTS if preset_index >= MILKDROP_START else LEGACY_COUNTS if preset_index < 3 else (PSYCHE_COUNTS if preset_index >= PSYCHE_START else (STEREO_COUNTS if preset_index >= STEREO_START else (PULSE_COUNTS if preset_index >= PULSE_START else (DEPTH_COUNTS if preset_index >= 7 else COUNTS))))
	for kind in layers.size():
		var count: int = counts[tier][kind]
		if world_scene:
			if kind == 0 and compositing_overlay:
				count = 0
			elif kind == 3:
				count = WORLD_STRUCTURES[world_style()]
		elif preset_index >= SPECTROGRAM_START:
			if preset_index == SPECTROGRAM_START + 4:
				count /= 2
		elif preset_index >= IMMERSIVE_START:
			if kind == 0 or kind == 2:
				count = mini(count, IMMERSIVE_LIMITS[preset_index - IMMERSIVE_START][0 if kind == 0 else 1])
		elif preset_index >= PROJECTM_START:
			if kind == 3:
				count = 1 if preset_index in [PROJECTM_START + 3, PROJECTM_START + 4] else 0
			elif kind == 2 and preset_index == PROJECTM_START + 5:
				count = 0
		elif preset_index >= MILKDROP_START and preset_index < LIVE_START:
			if kind == 1 and preset_index != MILKDROP_START + 3:
				count = 0
		elif preset_index >= PSYCHE_START and preset_index < MILKDROP_START:
			var p_style := preset_index - PSYCHE_START
			var limit: int = PSYCHE_LIMITS[p_style][kind]
			count = mini(count, limit)
			if kind == 0 and p_style == 1:
				count = [63, 127, 255][tier]
			elif p_style == 6:
				var gl_layers: int = [3, 4, 6][tier]
				if kind == 0:
					count = 12 * gl_layers
				elif kind == 1:
					count = 24 * 12 * gl_layers
		elif preset_index >= STEREO_START and preset_index < PSYCHE_START:
			count = mini(count, ResonanceCaps.STEREO_LIMITS[preset_index - STEREO_START][kind])
		elif preset_index >= PULSE_START and preset_index < STEREO_START:
			count = mini(count, ResonanceCaps.PULSE_LIMITS[preset_index - PULSE_START][kind])
		layers[kind].visible = count > 0
		layers[kind].multimesh.visible_instance_count = count
		materials[kind].set_shader_parameter(&"seed_count", mini(counts[tier][1], 1600))
		materials[kind].set_shader_parameter(&"instance_count", count)
	if active:
		apply_render_quality()


func set_active(value: bool) -> void:
	if active == value:
		return
	if value:
		_ensure_scene()
	active = value
	visible = value
	if value:
		var viewport := get_viewport()
		if viewport != null:
			RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
		_cached_refresh = ResonanceCaps.display_refresh_rate()
	if active:
		menu_covered = _desktop_menu_covered()
		_apply_quality()
		place()
	else:
		menu_covered = false
		silence()
	activity_changed.emit()


func apply_render_quality() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	if menu_covered:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.scaling_3d_scale = 0.5
	elif compositing_overlay or viewport.use_xr:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.scaling_3d_scale = 1.0
	else:
		viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(quality, 0, 2)]
		viewport.scaling_3d_scale = 1.0


func feed(data: PackedFloat32Array, features: Dictionary) -> void:
	if data.size() != BANDS * ROWS:
		return
	var clean_data := data
	var copied := false
	for i in data.size():
		if not is_finite(data[i]):
			if not copied:
				clean_data = data.duplicate()
				copied = true
			clean_data[i] = 0.0
	has_audio = true
	if (_caps & (ResonanceCaps.CAP_SPECTRUM | ResonanceCaps.CAP_SPECTRAL)) != 0 and spectrum_targets != clean_data:
		spectrum_targets = clean_data if copied else clean_data.duplicate()
		spectrum_settled = false
	var channels := int(features.get("channels", 2))
	var spatial := bool(features.get("spatial", Settings.spatial_audio))
	source_count = 0
	if channels == 1:
		source_count = 1
	elif (channels == 2 and not features.get("ambisonic", false)) or not spatial:
		source_count = 2
	if (_caps & ResonanceCaps.CAP_STEREO) != 0 and _stereo_mask != 0:
		stereo.feed(clean_data, source_count == 1, float(features.get("correlation", 1.0)))
	if (_caps & ResonanceCaps.CAP_AFFECT) != 0:
		affect.feed(clean_data, float(features.get("rms", 0.0)))
	for channel in 2:
		var power := Vector3.ZERO
		for band in BANDS:
			var value := clean_data[channel * BANDS + band]
			var magnitude := db_to_linear(value * 60.0 - 60.0) if value > 0.0 else 0.0
			var domain := 0 if band < 14 else (1 if band < 34 else 2)
			power[domain] += magnitude * magnitude / (20.0 if domain == 1 else 14.0)
		channel_targets[channel] = Vector3(sqrt(power.x), sqrt(power.y), sqrt(power.z)) * 5.0
	signals.feed_field(self, clean_data, features)


func silence() -> void:
	if has_audio:
		_clear_spectrum()
		stereo.clear()
		affect.silence()
		signals.silence()
		psyche_bass = 0.0
		channel_targets = [Vector3.ZERO, Vector3.ZERO]
		channel_levels = [Vector3.ZERO, Vector3.ZERO]
		history_image.fill(Color(0, 0, 0, 0))
		history_texture.update(history_image)
		history_position = 0
		history_elapsed = 0.0
		spectral_history_image.fill(Color(0, 0, 0, 0))
		spectral_history_texture.update(spectral_history_image)
		spectral_history_position = 0
		spectral_history_elapsed = 0.0
		spectral_history_duration = 0.0
	desired_presence = 0.0
	stereo_width = 0.0
	correlation = 1.0
	domain_targets = Vector3.ZERO
	clear_waveform()


func reset() -> void:
	silence()
	presence = 0.0
	impulse = 0.0
	transients = Vector3.ZERO
	beat_age = 4.0
	beat_count = 0
	travel = 0.0
	spin = 0.0
	surge = 0.0
	affect.reset()
	timeline.reset()
	signals.reset()
	timeline_beats = 0
	_last_feed_time = -1.0
	_pending_kick_conf = 0.0
	psyche_bass = 0.0
	bass = 0.0
	mids = 0.0
	treble = 0.0
	clock = 0.0
	spectrum_levels.fill(0.0)
	preset_elapsed = 0.0
	_clear_spectrum()


func _clear_spectrum() -> void:
	has_audio = false
	spectrum_settled = true
	spectrum_settled_delta = INF
	spectrum_targets.fill(0.0)
	spectrum_levels.fill(0.0)
	var empty := PackedByteArray()
	empty.resize(BANDS * ROWS * 4)
	image.set_data(BANDS, ROWS, false, Image.FORMAT_RF, empty)
	texture.update(image)


func feed_waveform(data: PackedFloat32Array) -> void:
	if (_caps & ResonanceCaps.CAP_WAVE) == 0 or data.size() != WAVE_SAMPLES * 2:
		return
	wave_image.set_data(WAVE_SAMPLES, 2, false, Image.FORMAT_RF, data.to_byte_array())
	wave_texture.update(wave_image)
	wave_active = true


func feed_scope(data: PackedFloat32Array) -> void:
	if (_caps & ResonanceCaps.CAP_SCOPE) != 0 and data.size() == WAVE_SAMPLES * 2:
		stereo.feed_scope(data)


func clear_waveform() -> void:
	stereo.clear_scope()
	if not wave_active or wave_image == null:
		return
	var empty := PackedByteArray()
	empty.resize(WAVE_SAMPLES * 2 * 4)
	wave_image.set_data(WAVE_SAMPLES, 2, false, Image.FORMAT_RF, empty)
	wave_texture.update(wave_image)
	wave_active = false


func place() -> void:
	if camera == null:
		return
	global_position = camera.global_position
	global_basis = anchor.global_basis.orthonormalized() if anchor != null else Basis.IDENTITY
	var source_basis := audio_anchor.global_basis if audio_anchor != null else global_basis
	audio_basis = source_basis.orthonormalized().inverse() * global_basis.orthonormalized()


func rotate_scene(rotation: Basis) -> void:
	global_basis = (rotation * global_basis).orthonormalized()
	var source_basis := audio_anchor.global_basis if audio_anchor != null else global_basis
	audio_basis = source_basis.orthonormalized().inverse() * global_basis


func _process(delta: float) -> void:
	visible = active
	if not active:
		return
	if not _scene_built:
		_ensure_scene()
	var covered_now := _desktop_menu_covered()
	if covered_now != menu_covered:
		menu_covered = covered_now
		_apply_quality()
	_apply_compositing()
	_update_zoom()
	var response_intensity := clampf(Settings.visualizer_intensity * response_profile.x, 0.0, 1.5)
	var response_sensitivity := clampf(Settings.visualizer_sensitivity * response_profile.y, 0.5, 4.0)
	var response_motion := clampf(Settings.visualizer_motion * response_profile.z, 0.0, 1.0)
	var playing := player != null and not player.paused and player.is_playing()
	if playing:
		clock += minf(delta, 0.1)
		beat_age = minf(4.0, beat_age + delta)
		preset_elapsed += delta
	if Settings.visualizer_auto_change and preset_elapsed >= 90.0:
		cycle_preset()
	var target := Vector3.ZERO
	target[preset_index % 3 if preset_index < 6 else 0] = 1.0
	preset = preset.lerp(target, 1.0 - exp(-delta * 1.4))
	signals.step_field(self, delta, playing)
	var drive := (0.6 + bass * 2.2 + impulse * 2.5 + transients.x * 1.5) * response_motion
	surge = lerpf(surge, drive if playing else 0.0, 1.0 - exp(-delta * 10.0))
	travel = fmod(travel + surge * delta, 1000.0)
	spin += (0.5 + mids * 1.6 + transients.y) * response_motion * delta * (1.0 if playing else 0.0)
	var step_delta := minf(delta, 0.1)
	if (_caps & (ResonanceCaps.CAP_SPECTRUM | ResonanceCaps.CAP_SPECTRAL)) != 0:
		_smooth_spectrum(step_delta)
	if (_caps & ResonanceCaps.CAP_HISTORY) != 0:
		_update_history(step_delta)
	else:
		_smooth_channels(step_delta)
	if (_caps & ResonanceCaps.CAP_SPECTRAL) != 0:
		_update_spectral_history(step_delta)
	if (_caps & ResonanceCaps.CAP_STEREO) != 0:
		stereo.update(step_delta)
	if _pending_kick_conf > 0.0 and not timeline.active and beat_age > 0.15:
		beat_age = 0.0
		beat_count += 1
	if (_caps & ResonanceCaps.CAP_AFFECT) != 0:
		affect.update(delta, beat_count, psyche_bass, response_motion)
	if (_caps & ResonanceCaps.CAP_TIMELINE) != 0 or timeline.map != null:
		_update_timeline(delta, playing)
	_pending_kick_conf = 0.0
	scene_opacity = lerpf(scene_opacity, 1.0, 1.0 - exp(-delta * 8.0))
	var dim := (0.2 if menu != null and menu.visible else 1.0) * scene_opacity
	var palette := clock * response_motion * 0.0025 + preset.dot(Vector3(0.0, 0.17, 0.38))
	var world := is_world_scene()
	if world:
		_update_world_palette(delta)
	ResonanceCaps.apply_frame_uniforms(self, _caps, _stereo_mask, response_intensity, response_sensitivity, response_motion, dim, palette, world)
	_auto_quality(delta)


func is_world_scene() -> bool:
	return preset_index >= WORLD_START


func world_style() -> int:
	return clampi(preset_index - WORLD_START, 0, WORLD_STRUCTURES.size() - 1)


func set_music_map(map: MusicMap) -> void:
	timeline.set_map(map)


func _update_timeline(delta: float, playing: bool) -> void:
	_timeline_live["transients"] = transients
	_timeline_live["impulse"] = impulse
	_timeline_live["mids"] = mids
	_timeline_live["arousal"] = affect.arousal
	_timeline_live["centroid"] = affect.centroid
	_timeline_live["beat_phase"] = affect.beat_phase
	_timeline_live["bar_phase"] = affect.bar_phase
	_timeline_live["period"] = affect.period
	_timeline_live["tension"] = affect.tension
	_timeline_live["release"] = affect.release
	_timeline_live["kick_confidence"] = _pending_kick_conf
	_timeline_live["beat_count"] = beat_count
	_timeline_live["has_live_audio"] = has_audio and desired_presence > 0.05
	timeline.update(music_time, delta, playing, _timeline_live)
	if timeline.active:
		beat_count += maxi(0, timeline.beat_count - timeline_beats)
		beat_age = timeline.beat_age
	timeline_beats = timeline.beat_count


func _world_palette(group: int) -> Array[Color]:
	var choices: Array = WORLD_PALETTES[world_style()]
	var chosen: Array = choices[posmod(group, choices.size())]
	var colours: Array[Color] = []
	for colour: Color in chosen:
		colours.append(colour)
	return colours


func _update_world_palette(delta: float) -> void:
	var choices: Array = WORLD_PALETTES[world_style()]
	var chosen: Array = choices[posmod(int(timeline.palette_group), choices.size())]
	var blend := 1.0 - exp(-delta * 0.8)
	for i in world_colours.size():
		world_colours[i] = world_colours[i].lerp(chosen[i], blend)


func _apply_world(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"world_style", world_style())
	material.set_shader_parameter(&"ground_level", ground_level())
	material.set_shader_parameter(&"colour_a", world_colours[0])
	material.set_shader_parameter(&"colour_b", world_colours[1])
	material.set_shader_parameter(&"colour_c", world_colours[2])
	material.set_shader_parameter(&"breath", affect.breath)
	material.set_shader_parameter(&"source_spread", source_spread())


func ground_level() -> float:
	var level: float = WORLD_GROUND[world_style()]
	var origin := camera.get_parent() as XROrigin3D if camera != null else null
	if not vr_zoom or origin == null:
		return level
	var floor_offset := origin.global_position.y - global_position.y
	if floor_offset < -2.1 or floor_offset > -0.8:
		return level
	return floor_offset + (level - WORLD_GROUND[0])


func source_spread() -> float:
	if vr_zoom or camera == null:
		return 0.9
	var size := get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(camera.fov) * 0.5) * size.x / maxf(size.y, 1.0))
	return clampf(half * 0.72, 0.45, 0.9)


func _update_zoom() -> void:
	if not _scene_built:
		return
	var transform := Transform3D.IDENTITY
	if (vr_zoom or compositing_overlay) and camera != null and not is_equal_approx(Settings.visualizer_zoom, 1.0):
		var view := global_basis.inverse() * camera.global_basis.orthonormalized()
		var depth := view * Basis.from_scale(Vector3(1.0, 1.0, 1.0 / Settings.visualizer_zoom)) * view.inverse()
		var origin := to_local(camera.global_position)
		transform = Transform3D(depth, origin - depth * origin)
	for layer in layers:
		if not layer.transform.is_equal_approx(transform):
			layer.transform = transform
	if not sky.transform.is_equal_approx(transform):
		sky.transform = transform


func _smooth_spectrum(delta: float) -> void:
	if (spectrum_settled and delta <= spectrum_settled_delta) or delta == 0.0:
		return
	var attack := 1.0 - exp(-delta * 45.0)
	var release := 1.0 - exp(-delta * 14.0)
	var changed := false
	var count := spectrum_levels.size() if (_caps & ResonanceCaps.CAP_DIRECTIONS) != 0 else BANDS * 2
	for i in count:
		var previous := spectrum_levels[i]
		var target := spectrum_targets[i] if is_finite(spectrum_targets[i]) else 0.0
		var base := previous if is_finite(previous) else 0.0
		var value := lerpf(base, target, attack if target > base else release)
		spectrum_levels[i] = 0.0 if (not is_finite(value) or value < 0.00001) else value
		changed = changed or spectrum_levels[i] != previous
	spectrum_settled = not changed
	spectrum_settled_delta = delta
	if changed and (_caps & ResonanceCaps.CAP_SPECTRUM) != 0:
		image.set_data(BANDS, ROWS, false, Image.FORMAT_RF, spectrum_levels.to_byte_array())
		texture.update(image)


func _smooth_channels(delta: float) -> void:
	var attack := 1.0 - exp(-delta * 45.0)
	var release := 1.0 - exp(-delta * 14.0)
	for channel in 2:
		for domain in 3:
			channel_levels[channel][domain] = lerpf(channel_levels[channel][domain], channel_targets[channel][domain], attack if channel_targets[channel][domain] > channel_levels[channel][domain] else release)


func _update_history(delta: float) -> void:
	var previous_left := channel_levels[0]
	var previous_right := channel_levels[1]
	_smooth_channels(delta)
	if not has_audio:
		return
	history_elapsed += delta
	var wrote := false
	while history_elapsed >= 1.0 / HISTORY_RATE:
		history_elapsed -= 1.0 / HISTORY_RATE
		for channel in 2:
			var previous := previous_left if channel == 0 else previous_right
			var energy: Vector3 = previous.lerp(channel_levels[channel], clampf(1.0 - history_elapsed / maxf(delta, 0.00001), 0.0, 1.0))
			history_image.set_pixel(history_position, channel, Color(energy.x, energy.y, energy.z, maxf(energy.x, maxf(energy.y, energy.z))))
		history_position = (history_position + 1) % HISTORY_SAMPLES
		wrote = true
	if wrote:
		history_texture.update(history_image)


func _update_spectral_history(delta: float) -> void:
	if not has_audio:
		return
	spectral_history_duration = minf(4.2, spectral_history_duration + delta)
	spectral_history_elapsed += delta
	if spectral_history_elapsed < 1.0 / SPECTRAL_HISTORY_RATE:
		return
	spectral_history_row.set_data(BANDS, 2, false, Image.FORMAT_RF, spectrum_levels.slice(0, BANDS * 2).to_byte_array())
	var wrote := false
	while spectral_history_elapsed >= 1.0 / SPECTRAL_HISTORY_RATE:
		spectral_history_elapsed -= 1.0 / SPECTRAL_HISTORY_RATE
		for channel in 2:
			spectral_history_image.blit_rect(spectral_history_row, Rect2i(0, channel, BANDS, 1), Vector2i(0, channel * HISTORY_SAMPLES + spectral_history_position))
		spectral_history_position = (spectral_history_position + 1) % HISTORY_SAMPLES
		wrote = true
	if wrote:
		spectral_history_texture.update(spectral_history_image)


func _auto_quality(delta: float) -> void:
	if Settings.visualizer_quality != 0 or menu_covered:
		return
	quality_elapsed += delta
	if quality_elapsed < 3.0:
		return
	_quality_check += delta
	if _quality_check < 0.25:
		return
	var step := _quality_check
	_quality_check = 0.0
	if _cached_refresh <= 0.0:
		_cached_refresh = ResonanceCaps.display_refresh_rate()
	var budget := 1.0 / _cached_refresh
	var rid := get_viewport().get_viewport_rid()
	var measured := maxf(RenderingServer.viewport_get_measured_render_time_gpu(rid), RenderingServer.viewport_get_measured_render_time_cpu(rid)) * 0.001
	if measured <= 0.0:
		return
	slow_frames = slow_frames + step if measured > budget * 0.75 else maxf(0.0, slow_frames - step * 0.5)
	fast_frames = fast_frames + step if measured < budget * 0.45 else 0.0
	if slow_frames > 1.0 and quality > 0:
		quality -= 1; slow_frames = 0.0; fast_frames = 0.0; _apply_quality()
	elif fast_frames > 15.0 and quality < 2:
		quality += 1; fast_frames = 0.0; _apply_quality()


static func _strip(segments: int) -> ArrayMesh:
	return ResonanceCaps.build_strip(segments)


static func _surface(frequency_segments: int, time_segments: int) -> ArrayMesh:
	return ResonanceCaps.build_surface(frequency_segments, time_segments)


static func _octahedron() -> ArrayMesh:
	return ResonanceCaps.build_octahedron()
