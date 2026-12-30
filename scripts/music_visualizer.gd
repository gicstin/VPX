extends FloatPanel

const BUS := "VPX media analysis"
const MusicWaveform := preload("res://scripts/music_waveform.gd")
const BANDS := 48
const ANALYSIS_INTERVAL := 1.0 / 90.0
const NATIVE_GAP_TIMEOUT := 0.05
const NATIVE_RECOVERY_HOLD := 0.25
const SPATIAL_STALE_TIMEOUT := 0.5
const WAVE_SAMPLES := 256
const WAVE_RATE := 4000.0
const WAVE_HISTORY := 4096
const SCOPE_HISTORY := 65536
const SCOPE_WINDOW := 0.024
const SCOPE_SEARCH := 0.025
const SCOPE_POINTS := 320
const OSCILLOSCOPE := 2

var player: VPXPlayer
var camera: Camera3D
var menu: Node3D
var field: Node3D
var analyzer: AudioEffectSpectrumAnalyzerInstance
var bus_index := -1
var output_bus: StringName = &"Master"
var effect: AudioEffectSpectrumAnalyzer
var spectrum: SpectrumCanvas
var desktop_rect: TextureRect
var elapsed := 0.0
var enabled := false
var mini_active := false
var mini_enabled := true
var mini_oscilloscope := false
var analysing := false
var levels := PackedFloat32Array()
var targets := PackedFloat32Array()
var frequencies := PackedFloat32Array()
var fallback_axes := PackedVector3Array()
var bound_playback: FFmpegVideoStreamPlayback
var native_analysis := false
var last_position := -1.0
var waveform_clean := false
var last_title_path := ""
var cached_title := ""
var last_feature_time := -1.0
var last_window_msec := -1.0
var was_silent := false
var sample_age := 0.0
var fallback_hold := 0.0
var capture_effect: AudioEffectCapture
var analyzer_enabled := false
var capturing := false
var wave_left := PackedFloat32Array()
var wave_right := PackedFloat32Array()
var wave_position := 0
var wave_phase := 0.0
var wave_dc := Vector2.ZERO
var wave_low := Vector2.ZERO
var wave_filtered := Vector2.ZERO
var wave_smooth := Vector2.ZERO
var wave_bass := Vector2.ZERO
var scope_left := PackedFloat32Array()
var scope_right := PackedFloat32Array()
var scope_low := Vector2.ZERO
var scope_tone := Vector2.ZERO
var mono := PackedFloat32Array()
var mono_trigger := PackedFloat32Array()
var mono_position := 0
var mono_low := 0.0
var mono_smooth := 0.0
var scope_gain := 1.0
var native_features := {}
var audio_power := Vector3.ZERO
var audio_envelope := 0.0
var audio_onset := 0.0
var source_channels := 2
var analysis_history: Array[Dictionary] = []
var last_analysis_time := -1.0
var map_store := MusicMapStore.new()
var map_requested := false


func _ready() -> void:
	panel_size = Vector2(0.6, 0.15)
	distance = 1.4
	drop = 0.55
	tilt = 0.0
	levels.resize(BANDS)
	targets.resize(BANDS)
	for i in BANDS + 1:
		frequencies.append(30.0 * pow(600.0, float(i) / BANDS))
	for cell in 48:
		var az := float(cell % 16) * TAU / 16.0
		var el := float(cell / 16 - 1) * PI / 4.0
		var direction := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
		fallback_axes.append(direction)
	super._ready()
	bus_index = AudioServer.get_bus_index(BUS)
	if bus_index < 0:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, BUS)
	output_bus = StringName(AudioServer.get_bus_send(bus_index)) if player.bus == BUS else player.bus
	if output_bus == BUS:
		output_bus = &"Master"
	AudioServer.set_bus_send(bus_index, output_bus)
	effect = AudioEffectSpectrumAnalyzer.new()
	effect.buffer_length = 0.1
	effect.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
	AudioServer.add_bus_effect(bus_index, effect)
	_set_effect_enabled(effect, false)
	capture_effect = AudioEffectCapture.new()
	capture_effect.buffer_length = 0.15
	AudioServer.add_bus_effect(bus_index, capture_effect)
	var b_idx := _bus_index()
	var fx_idx := _effect_index()
	analyzer = AudioServer.get_bus_effect_instance(b_idx, fx_idx) if b_idx >= 0 and fx_idx >= 0 else null
	_set_effect_enabled(capture_effect, false)
	wave_left.resize(WAVE_HISTORY)
	wave_right.resize(WAVE_HISTORY)
	scope_left.resize(WAVE_HISTORY)
	scope_right.resize(WAVE_HISTORY)
	var scope_history := maxi(SCOPE_HISTORY, ceili(AudioServer.get_mix_rate() * (0.5 + SCOPE_WINDOW + SCOPE_SEARCH)) + 1)
	mono.resize(scope_history)
	mono_trigger.resize(scope_history)
	player.bus = BUS
	if desktop_rect != null:
		desktop_rect.texture = viewport.get_texture()
		spectrum.embedded = true
		desktop_rect.resized.connect(_sync_embedded_viewport)
		_sync_embedded_viewport()


func _sync_embedded_viewport() -> void:
	if desktop_rect == null or viewport == null:
		return
	var target := desktop_rect.size.round()
	if target.x < 32.0 or target.y < 16.0:
		return
	var logical := Vector2i(int(target.x), int(target.y))
	var backing := Vector2i(int(roundf(target.x * 2.0)), int(roundf(target.y * 2.0)))
	if viewport.size_2d_override != logical or viewport.size != backing:
		viewport.size_2d_override = logical
		viewport.size = backing
		spectrum.queue_redraw()


func _bus_index() -> int:
	if bus_index < 0 or bus_index >= AudioServer.bus_count or AudioServer.get_bus_name(bus_index) != BUS:
		bus_index = AudioServer.get_bus_index(BUS)
	return bus_index


func _effect_index(target_effect: AudioEffect = null) -> int:
	var idx := _bus_index()
	var want := effect if target_effect == null else target_effect
	for i in (AudioServer.get_bus_effect_count(idx) if idx >= 0 else 0):
		if AudioServer.get_bus_effect(idx, i) == want:
			return i
	return -1


func _set_effect_enabled(target_effect: AudioEffect, active: bool) -> void:
	var fx := _effect_index(target_effect)
	if fx >= 0:
		AudioServer.set_bus_effect_enabled(bus_index, fx, active)


func _build() -> Control:
	spectrum = SpectrumCanvas.new()
	return spectrum


func _bind() -> void:
	if is_instance_valid(bound_playback) and native_analysis:
		bound_playback.set_visualizer_enabled(false)
	bound_playback = player.playback
	source_channels = int(bound_playback.get_audio_info().get("channels", 2)) if bound_playback != null else 2
	native_analysis = bound_playback != null and bound_playback.has_method("get_visualizer_state") and bound_playback.has_method("set_visualizer_enabled")
	if native_analysis:
		bound_playback.set_visualizer_enabled(analysing)
	analyzer_enabled = analysing and not native_analysis
	_set_effect_enabled(effect, analyzer_enabled)
	_reset()
	_request_map()


func _request_map() -> void:
	map_requested = false
	map_store.clear()
	if field != null:
		field.set_music_map(null)


func _music_source() -> String:
	if not player.music_path.is_empty():
		return player.music_path
	return player.current_path if player.is_music_mode() else ""


func _poll_map(immersive: bool) -> void:
	if not map_requested and bound_playback != null and immersive:
		var source := _music_source()
		if not source.is_empty():
			map_requested = true
			var cached := map_store.request(source)
			if cached != null and field != null:
				field.set_music_map(cached)
	var map := map_store.poll()
	if map != null and field != null:
		field.set_music_map(map)


func _reset() -> void:
	levels.fill(0.0)
	targets.fill(0.0)
	last_feature_time = -1.0
	last_window_msec = -1.0
	last_position = -1.0
	sample_age = 0.0
	fallback_hold = 0.0
	native_features.clear()
	analysis_history.clear()
	_reset_waveform()
	if field != null:
		field.reset()


func _process(delta: float) -> void:
	var musical := player.playback != null and (player.is_music_mode() or (player.is_image() and not player.music_path.is_empty()))
	var immersive := player.is_immersive_visualizer_active() and not mini_active
	var wanted: bool = ((mini_enabled if mini_active else Settings.music_visualizer) and musical) or immersive
	if wanted != analysing:
		analysing = wanted
		if is_instance_valid(bound_playback) and native_analysis:
			bound_playback.set_visualizer_enabled(analysing)
		analyzer_enabled = analysing and not native_analysis
		_set_effect_enabled(effect, analyzer_enabled)
		_reset()
	if bound_playback != player.playback:
		_bind()
	_poll_map(immersive)
	if field != null:
		field.music_time = player.stream_position - Settings.audio_delay - _analysis_delay() * Settings.playback_speed
	var visual_changed := false
	var show_panel := Settings.music_visualizer and musical and not menu.visible and not mini_active
	if show_panel != enabled:
		enabled = show_panel
		if enabled:
			present(camera, true)
			visual_changed = true
		else:
			dismiss()
	if field != null:
		field.set_active(immersive)
	var gap_timeout := maxf(NATIVE_GAP_TIMEOUT, 0.03 / maxf(Settings.playback_speed, 0.25))
	var gap_exceeded := analysing and native_analysis and not (player.paused or not player.is_playing()) and sample_age > gap_timeout
	fallback_hold = maxf(0.0, fallback_hold - delta) if analysing and native_analysis and not (player.paused or not player.is_playing()) else 0.0
	var use_fallback := analysing and (not native_analysis or gap_exceeded or fallback_hold > 0.0)
	if analyzer_enabled != use_fallback:
		analyzer_enabled = use_fallback
		_set_effect_enabled(effect, analyzer_enabled)
	var need_wave_capture: bool = immersive and field != null and (field.needs_wave() or field.needs_scope())
	var need_scope_capture := ((Settings.music_visualizer and enabled) or mini_active) and (mini_oscilloscope if mini_active else Settings.music_visualizer_mode == OSCILLOSCOPE)
	var want_capture := analysing and (need_wave_capture or need_scope_capture or (immersive and use_fallback))
	if capturing != want_capture:
		capturing = want_capture
		_set_effect_enabled(capture_effect, capturing)
		_reset_waveform()
	super._process(delta)
	if desktop_rect != null:
		desktop_rect.modulate.a = opacity
		quad.visible = false
	if not analysing:
		return
	var position_now := player.stream_position
	if last_position >= 0.0 and (position_now < last_position - 0.02 or absf(position_now - last_position) > maxf(0.3, delta * Settings.playback_speed * 4.0)):
		_reset()
	last_position = position_now
	var silent := player.paused or not player.is_playing()
	if silent:
		was_silent = true
		if not waveform_clean:
			_reset_waveform()
		analysis_history.clear()
		targets.fill(0.0)
		if field != null:
			field.silence()
	else:
		if was_silent:
			was_silent = false
			sample_age = 0.0
			last_feature_time = -1.0
			last_window_msec = -1.0
		if capturing:
			_sample_waveform()
		elapsed += delta
		sample_age += delta
		if native_analysis:
			if not _sample_native() and sample_age > gap_timeout:
				fallback_hold = NATIVE_RECOVERY_HOLD
				if not analyzer_enabled:
					analyzer_enabled = true
					_set_effect_enabled(effect, true)
				if elapsed >= ANALYSIS_INTERVAL:
					elapsed = fmod(elapsed, ANALYSIS_INTERVAL)
					_sample_fallback(false)
		elif elapsed >= ANALYSIS_INTERVAL:
			elapsed = fmod(elapsed, ANALYSIS_INTERVAL)
			_sample_fallback(true)
	_smooth_levels(delta)
	PerfHelpers.update_visualizer_spectrum(self, silent, visual_changed, mini_oscilloscope if mini_active else Settings.music_visualizer_mode == OSCILLOSCOPE)


func _smooth_levels(delta: float) -> void:
	var attack := 1.0 - exp(-delta * 60.0)
	var release := 1.0 - exp(-delta * 10.0)
	for i in BANDS:
		levels[i] = lerpf(levels[i], targets[i], attack if targets[i] > levels[i] else release)


func _reset_waveform() -> void:
	if waveform_clean:
		return
	waveform_clean = true
	wave_left.fill(0.0)
	wave_right.fill(0.0)
	wave_position = 0
	wave_phase = 0.0
	wave_dc = Vector2.ZERO
	wave_low = Vector2.ZERO
	wave_filtered = Vector2.ZERO
	wave_smooth = Vector2.ZERO
	wave_bass = Vector2.ZERO
	scope_left.fill(0.0)
	scope_right.fill(0.0)
	scope_low = Vector2.ZERO
	scope_tone = Vector2.ZERO
	mono.fill(0.0)
	mono_trigger.fill(0.0)
	mono_position = 0
	mono_low = 0.0
	mono_smooth = 0.0
	scope_gain = 1.0
	audio_power = Vector3.ZERO
	audio_envelope = 0.0
	audio_onset = 0.0
	last_analysis_time = -1.0
	spectrum.wave = PackedFloat32Array()
	if capture_effect != null:
		capture_effect.clear_buffer()
	if field != null:
		field.clear_waveform()


func _sample_waveform() -> void:
	var available := capture_effect.get_frames_available()
	if available == 0:
		return
	waveform_clean = false
	var frames := capture_effect.get_buffer(available)
	var rate := AudioServer.get_mix_rate()
	var need_scope := (Settings.music_visualizer or mini_active) and (mini_oscilloscope if mini_active else Settings.music_visualizer_mode == OSCILLOSCOPE) and (enabled or mini_active)
	var need_wave: bool = field != null and bool(field.active) and (field.needs_wave() or field.needs_scope())
	_capture_frames(frames, rate, need_scope, need_wave)
	if need_scope:
		_update_scope(rate, frames.size() / rate)
	if need_wave:
		_update_waveform()


func _capture_frames(frames: PackedVector2Array, rate: float, capture_scope := true, capture_wave := true) -> void:
	MusicWaveform.capture_frames(self, frames, rate, capture_scope, capture_wave)


var _wave_out := PackedFloat32Array()
var _scope_out := PackedFloat32Array()
var _fallback_data := PackedFloat32Array()
var _fallback_mags := PackedVector2Array()
var _feed_clock := 0


func _update_waveform() -> void:
	if field == null or not field.active:
		return
	var want_wave: bool = field.needs_wave()
	var want_scope: bool = field.needs_scope()
	if not want_wave and not want_scope:
		return
	var delay_samples := maxi(0, int(_analysis_delay() * WAVE_RATE))
	var base := wave_position - WAVE_SAMPLES - delay_samples
	if want_wave:
		if _wave_out.size() != WAVE_SAMPLES * 2:
			_wave_out.resize(WAVE_SAMPLES * 2)
		for i in WAVE_SAMPLES:
			var index := (base + i) & 4095
			_wave_out[i] = wave_left[index]
			_wave_out[WAVE_SAMPLES + i] = wave_right[index]
		field.feed_waveform(_wave_out)
	if want_scope:
		if _scope_out.size() != WAVE_SAMPLES * 2:
			_scope_out.resize(WAVE_SAMPLES * 2)
		for i in WAVE_SAMPLES:
			var index := (base + i) & 4095
			_scope_out[i] = scope_left[index]
			_scope_out[WAVE_SAMPLES + i] = scope_right[index]
		field.feed_scope(_scope_out)


func _presentation_lead() -> float:
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy":
		return 0.0
	if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED:
		return 0.0
	return 0.5 / PerfHelpers.desktop_refresh_rate()


func _analysis_delay() -> float:
	var min_delay := -0.25 if native_analysis else 0.0
	return clampf(AudioServer.get_output_latency() - _presentation_lead() - minf(Settings.visualizer_sync, Settings.visualizer_advance_limit()), min_delay, 0.5)


func _update_scope(rate: float, delta: float) -> void:
	MusicWaveform.update_scope(self, rate, delta)


static func _mix(left: float, right: float) -> float:
	var amplitude := (db_to_linear(left * 60.0 - 60.0) + db_to_linear(right * 60.0 - 60.0)) * 0.5
	return clampf((linear_to_db(maxf(amplitude, 0.000001)) + 60.0) / 60.0, 0.0, 1.0)


func _sample_native() -> bool:
	var offset := -_analysis_delay() * 1000.0
	var features: Dictionary = bound_playback.get_visualizer_state_window(offset, last_window_msec) if bound_playback.has_method("get_visualizer_state_window") else bound_playback.get_visualizer_state(offset)
	if features.is_empty():
		return false
	var data: PackedFloat32Array = features.get("spectrum", PackedFloat32Array())
	if data.size() != BANDS * 50:
		return false
	var time := float(features.get("time", -1.0))
	var window_msec := float(features.get("window_time_msec", time * 1000.0))
	if time < last_feature_time - 0.002:
		last_feature_time = -1.0
		last_window_msec = -1.0
	elif time == last_feature_time and window_msec == last_window_msec:
		return sample_age <= maxf(NATIVE_GAP_TIMEOUT, 0.03 / maxf(Settings.playback_speed, 0.25))
	last_feature_time = time
	last_window_msec = window_msec
	sample_age = 0.0
	native_features = features
	source_channels = int(features.get("channels", source_channels))
	for i in BANDS:
		targets[i] = _mix(data[i], data[BANDS + i])
	if field != null and field.active:
		if _feed_clock != 1: _feed_clock = 1; field._last_feed_time = -1.0
		var feed_features := features.duplicate()
		feed_features["spatial"] = bound_playback.get_audio_info().get("spatial", false)
		field.feed(data, feed_features)
	return true


func _sample_fallback(reset_age := true) -> void:
	if analyzer == null or (not reset_age and native_analysis and sample_age <= NATIVE_GAP_TIMEOUT):
		return
	if _fallback_data.size() != BANDS * 50:
		_fallback_data.resize(BANDS * 50)
	_fallback_data.fill(0.0)
	var data := _fallback_data
	var magnitudes := PackedVector2Array()
	magnitudes.resize(BANDS)
	for i in BANDS:
		magnitudes[i] = analyzer.get_magnitude_for_frequency_range(frequencies[i], frequencies[i + 1], AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX) * 2.0
	var now := Time.get_ticks_usec() * 0.000001
	var delta := maxf(0.0, now - last_analysis_time) if last_analysis_time >= 0.0 else ANALYSIS_INTERVAL
	last_analysis_time = now
	analysis_history.append({"time": now, "magnitudes": magnitudes, "power": audio_power})
	while analysis_history.size() > 128 or (analysis_history.size() > 1 and now - float(analysis_history[0]["time"]) > 0.65):
		analysis_history.pop_front()
	var selected := {}
	var selected_time := now - maxf(0.0, _analysis_delay())
	for i in range(analysis_history.size() - 1, -1, -1):
		if float(analysis_history[i]["time"]) <= selected_time:
			selected = analysis_history[i]
			break
	var power: Vector3 = selected.get("power", Vector3.ZERO)
	magnitudes = selected.get("magnitudes", PackedVector2Array())
	if magnitudes.is_empty():
		magnitudes.resize(BANDS)
	var rms := sqrt(maxf(0.0, (power.x + power.y) * 0.5))
	var correlation := clampf(power.z / sqrt(power.x * power.y), -1.0, 1.0) if power.x * power.y > 0.000000000001 else 1.0
	var width := sqrt(clampf((power.x + power.y - 2.0 * power.z) / maxf(0.000000000001, 2.0 * (power.x + power.y)), 0.0, 1.0))
	audio_onset = maxf(maxf(0.0, rms - audio_envelope * 1.15), audio_onset * exp(-delta * 22.0))
	audio_envelope = lerpf(audio_envelope, rms, 1.0 - exp(-delta * (40.0 if rms > audio_envelope else 4.0)))
	var features := {"time": now, "rms": rms, "onset": audio_onset, "width": width, "correlation": correlation, "channels": 1 if source_channels == 1 else 2}
	var native_data: PackedFloat32Array = native_features.get("spectrum", PackedFloat32Array())
	var spatial := native_analysis and sample_age <= SPATIAL_STALE_TIMEOUT and int(native_features.get("channels", 2)) > 2 and native_data.size() == BANDS * 50
	if spatial:
		features["channels"] = native_features["channels"]
		features["ambisonic"] = native_features.get("ambisonic", false)
		features["spatial"] = bound_playback.get_audio_info().get("spatial", false)
		features["lfe"] = float(native_features.get("lfe", 0.0))
	for i in BANDS:
		var magnitude := magnitudes[i]
		data[i] = clampf((linear_to_db(maxf(magnitude.x, 0.000001)) + 60.0) / 60.0, 0.0, 1.0)
		data[BANDS + i] = clampf((linear_to_db(maxf(magnitude.y, 0.000001)) + 60.0) / 60.0, 0.0, 1.0)
		targets[i] = clampf((linear_to_db(maxf((magnitude.x + magnitude.y) * 0.5, 0.000001)) + 60.0) / 60.0, 0.0, 1.0)
	if reset_age:
		sample_age = 0.0
	if field != null and field.active:
		if _feed_clock != 2: _feed_clock = 2; field._last_feed_time = -1.0
		if field.needs_directions():
			_fill_directions(data, magnitudes, correlation, native_data if spatial else PackedFloat32Array())
		field.feed(data, features)


func _fill_directions(data: PackedFloat32Array, magnitudes: PackedVector2Array, correlation: float, spatial_data := PackedFloat32Array()) -> void:
	MusicWaveform.fill_directions(fallback_axes, data, magnitudes, correlation, spatial_data)


func _exit_tree() -> void:
	map_store.cancel()
	if is_instance_valid(desktop_rect) and desktop_rect.resized.is_connected(_sync_embedded_viewport):
		desktop_rect.resized.disconnect(_sync_embedded_viewport)
	if is_instance_valid(bound_playback) and native_analysis:
		bound_playback.set_visualizer_enabled(false)
	if is_instance_valid(player) and player.bus == BUS:
		player.bus = output_bus if output_bus != BUS and AudioServer.get_bus_index(output_bus) >= 0 else &"Master"
	if _bus_index() >= 0:
		for fx in [capture_effect, effect]:
			var fx_index := _effect_index(fx) if fx != null else -1
			if fx_index >= 0:
				AudioServer.remove_bus_effect(bus_index, fx_index)
	super._exit_tree()


class SpectrumCanvas extends Control:
	const SMOOTH_STEPS := 4

	var levels := PackedFloat32Array()
	var wave := PackedFloat32Array()
	var oscilloscope := false
	var title := ""
	var embedded := false
	var scope_indices := PackedInt32Array()
	var _scope_points := PackedVector2Array()
	var _scope_fill := PackedVector2Array()
	var _scope_shades := PackedColorArray()
	var gradient_state: Array = []
	var gradients := {}
	var background := _make_background()
	var font := ThemeDB.fallback_font

	static func _make_background() -> StyleBoxFlat:
		return VpxTheme.outlined(Color(VpxTheme.SURFACE_1, VpxTheme.OVERLAY_ALPHA), VpxTheme.RIM_BORDER, 1, VpxTheme.radius_lg(), 12, 10)

	func refresh_profile() -> void:
		background = _make_background()
		queue_redraw()

	func _draw() -> void:
		if not embedded:
			draw_style_box(background, Rect2(Vector2.ZERO, size))
			draw_string(font, Vector2(16, 27), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 32, VpxTheme.font_small(), VpxTheme.TEXT)
		var top := 10.0 if embedded else 44.0
		var area := Rect2(16.0, top, size.x - 32.0, size.y - top - (6.0 if embedded else 12.0))
		if oscilloscope:
			draw_line(Vector2(area.position.x, area.get_center().y), Vector2(area.end.x, area.get_center().y), VpxTheme.RIM_BORDER, 1.0, true)
			_draw_scope(area)
		elif not levels.is_empty():
			draw_line(Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.end.y), Color(1.0, 1.0, 1.0, 0.08), 1.0, true)
			_draw_spectrum(area)

	func _draw_spectrum(area: Rect2) -> void:
		var base := area.end.y
		var points := PackedVector2Array()
		points.resize(levels.size())
		var inv_n := area.size.x / float(levels.size() - 1) if levels.size() > 1 else 0.0
		for i in levels.size():
			points[i] = Vector2(area.position.x + float(i) * inv_n, base - clampf(levels[i], 0.0, 1.0) * area.size.y)
		points = _smooth(points)
		for i in points.size():
			points[i].y = clampf(points[i].y, area.position.y, base)
		var colors := _gradient_ro(points, area, 1.0)
		var fill := points.duplicate()
		var fill_colors := _gradient(points, area, 0.30)
		for i in range(points.size() - 1, -1, -1):
			fill.append(Vector2(points[i].x, base + 1.0))
			fill_colors.append(Color(fill_colors[i], 0.0))
		draw_polygon(fill, fill_colors)
		draw_polyline_colors(points, _gradient_ro(points, area, 0.12), 4.0, true)
		draw_polyline_colors(points, colors, 2.0, true)

	func _draw_scope(area: Rect2) -> void:
		var middle := area.get_center().y
		var half := area.size.y * 0.5
		var n := wave.size()
		if n < 2:
			return
		if _scope_points.size() != n:
			_scope_points.resize(n)
		var inv_n := area.size.x / float(n - 1)
		for i in n:
			_scope_points[i] = Vector2(area.position.x + float(i) * inv_n, middle - wave[i] * half)
		var colors := _gradient_ro(_scope_points, area, 1.0)
		if _scope_fill.size() != n * 2:
			_scope_fill.resize(n * 2)
		for i in n:
			var pt := _scope_points[i]
			_scope_fill[i * 2] = pt
			_scope_fill[i * 2 + 1] = Vector2(pt.x, middle)
		if _scope_shades.size() != n * 2:
			_scope_shades.resize(n * 2)
			for i in n:
				var c := colors[i]
				_scope_shades[i * 2] = Color(c, 0.4)
				_scope_shades[i * 2 + 1] = Color(c, 0.0)
		if scope_indices.size() != (n - 1) * 6:
			scope_indices.resize((n - 1) * 6)
			for i in n - 1:
				var vertex := i * 2
				scope_indices[i * 6] = vertex
				scope_indices[i * 6 + 1] = vertex + 2
				scope_indices[i * 6 + 2] = vertex + 3
				scope_indices[i * 6 + 3] = vertex
				scope_indices[i * 6 + 4] = vertex + 3
				scope_indices[i * 6 + 5] = vertex + 1
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), scope_indices, _scope_fill, _scope_shades)
		draw_polyline_colors(_scope_points, _gradient_ro(_scope_points, area, 0.14), 8.0, true)
		draw_polyline_colors(_scope_points, _gradient_ro(_scope_points, area, 0.3), 4.0, true)
		draw_polyline_colors(_scope_points, colors, 2.0, true)

	func _gradient_ro(points: PackedVector2Array, area: Rect2, alpha: float) -> PackedColorArray:
		var state := [area, points.size(), oscilloscope, VpxTheme.ACCENT, VpxTheme.SPECTRUM_END]
		if gradient_state != state:
			gradient_state = state
			gradients.clear()
			_scope_shades.clear()
		if not gradients.has(alpha):
			var colors := PackedColorArray()
			colors.resize(points.size())
			var inv_w := 1.0 / area.size.x if area.size.x > 0.0 else 0.0
			for i in points.size():
				colors[i] = Color(VpxTheme.ACCENT.lerp(VpxTheme.SPECTRUM_END, clampf((points[i].x - area.position.x) * inv_w, 0.0, 1.0)), alpha)
			gradients[alpha] = colors
		return gradients[alpha]

	func _gradient(points: PackedVector2Array, area: Rect2, alpha: float) -> PackedColorArray:
		return _gradient_ro(points, area, alpha).duplicate()

	static func _smooth(points: PackedVector2Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		var last := points.size() - 1
		for i in last:
			var p0 := points[maxi(i - 1, 0)]
			var p1 := points[i]
			var p2 := points[i + 1]
			var p3 := points[mini(i + 2, last)]
			for step in SMOOTH_STEPS:
				var t := float(step) / SMOOTH_STEPS
				var t2 := t * t
				var t3 := t2 * t
				result.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
		result.append(points[last])
		return result
