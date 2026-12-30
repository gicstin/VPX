extends RefCounted

const WAVE_RATE := 4000.0
const WAVE_HISTORY := 4096
const SCOPE_WINDOW := 0.024
const SCOPE_SEARCH := 0.025
const SCOPE_POINTS := 320


static var _scope_wave := PackedFloat32Array()


static func capture_frames(viz: Variant, frames: PackedVector2Array, rate: float, capture_scope := true, capture_wave := true) -> void:
	if frames.is_empty():
		return
	var power: Vector3 = viz.audio_power
	var safe_rate := maxf(rate, 1.0)
	var power_blend := 1.0 - exp(-48000.0 / (256.0 * safe_rate))
	if not capture_scope and not capture_wave:
		for frame: Vector2 in frames:
			power = power.lerp(Vector3(frame.x * frame.x, frame.y * frame.y, frame.x * frame.y), power_blend)
		viz.audio_power = power
		return
	var phase: float = viz.wave_phase
	var dc: Vector2 = viz.wave_dc
	var low: Vector2 = viz.wave_low
	var filtered: Vector2 = viz.wave_filtered
	var smooth: Vector2 = viz.wave_smooth
	var bass: Vector2 = viz.wave_bass
	var scope_filter: Vector2 = viz.scope_low
	var tone: Vector2 = viz.scope_tone
	var wave_index: int = viz.wave_position
	var wave_left: PackedFloat32Array = viz.wave_left
	var wave_right: PackedFloat32Array = viz.wave_right
	var scope_left: PackedFloat32Array = viz.scope_left
	var scope_right: PackedFloat32Array = viz.scope_right
	var wave_step := WAVE_RATE / safe_rate
	var low_blend := 1.0 - exp(-TAU * 180.0 / safe_rate)
	var dc_blend := 1.0 - exp(-TAU * 25.0 / safe_rate)
	var scope_blend := 1.0 - exp(-TAU * 1600.0 / safe_rate)
	if capture_scope:
		var trigger: float = viz.mono_low
		var display: float = viz.mono_smooth
		var mono_index: int = viz.mono_position
		var mono_buf: PackedFloat32Array = viz.mono
		var trig_buf: PackedFloat32Array = viz.mono_trigger
		var mono_size := mono_buf.size()
		var trigger_blend := 1.0 - exp(-TAU * 300.0 / safe_rate)
		var display_blend := 1.0 - exp(-TAU * 3000.0 / safe_rate)
		for frame: Vector2 in frames:
			power = power.lerp(Vector3(frame.x * frame.x, frame.y * frame.y, frame.x * frame.y), power_blend)
			phase += wave_step
			dc = dc.lerp(frame, dc_blend)
			var centered := frame - dc
			low = low.lerp(centered, low_blend)
			filtered = filtered.lerp(low, low_blend)
			smooth = smooth.lerp(filtered, low_blend)
			bass = bass.lerp(smooth, low_blend)
			scope_filter = scope_filter.lerp(centered, scope_blend)
			tone = tone.lerp(scope_filter, scope_blend)
			var mixed := (frame.x + frame.y - dc.x - dc.y) * 0.5
			trigger = lerpf(trigger, mixed, trigger_blend)
			display = lerpf(display, mixed, display_blend)
			mono_buf[mono_index] = display
			trig_buf[mono_index] = trigger
			mono_index += 1
			if mono_index == mono_size:
				mono_index = 0
			if phase >= 1.0:
				phase -= 1.0
				wave_left[wave_index] = bass.x
				wave_right[wave_index] = bass.y
				scope_left[wave_index] = tone.x
				scope_right[wave_index] = tone.y
				wave_index += 1
				if wave_index == WAVE_HISTORY:
					wave_index = 0
		viz.mono_low = trigger
		viz.mono_smooth = display
		viz.mono_position = mono_index
	else:
		for frame: Vector2 in frames:
			power = power.lerp(Vector3(frame.x * frame.x, frame.y * frame.y, frame.x * frame.y), power_blend)
			phase += wave_step
			dc = dc.lerp(frame, dc_blend)
			var centered := frame - dc
			low = low.lerp(centered, low_blend)
			filtered = filtered.lerp(low, low_blend)
			smooth = smooth.lerp(filtered, low_blend)
			bass = bass.lerp(smooth, low_blend)
			scope_filter = scope_filter.lerp(centered, scope_blend)
			tone = tone.lerp(scope_filter, scope_blend)
			if phase >= 1.0:
				phase -= 1.0
				wave_left[wave_index] = bass.x
				wave_right[wave_index] = bass.y
				scope_left[wave_index] = tone.x
				scope_right[wave_index] = tone.y
				wave_index += 1
				if wave_index == WAVE_HISTORY:
					wave_index = 0
	viz.audio_power = power
	viz.wave_phase = phase
	viz.wave_dc = dc
	viz.wave_low = low
	viz.wave_filtered = filtered
	viz.wave_smooth = smooth
	viz.wave_bass = bass
	viz.scope_low = scope_filter
	viz.scope_tone = tone
	viz.wave_position = wave_index


static func update_scope(viz: Variant, rate: float, delta: float) -> void:
	var mono_buf: PackedFloat32Array = viz.mono
	var trig_buf: PackedFloat32Array = viz.mono_trigger
	var history := mono_buf.size()
	var window := int(SCOPE_WINDOW * rate)
	var delay := int(maxf(0.0, float(viz._analysis_delay())) * rate)
	var start: int = viz.mono_position - delay - window
	var trigger := start
	var search := int(SCOPE_SEARCH * rate)
	if search > 0:
		var idx := posmod(start, history)
		var prev := idx - 1 if idx > 0 else history - 1
		var cur_v := trig_buf[idx]
		for offset in search:
			var prev_v := trig_buf[prev]
			if prev_v < 0.0 and cur_v >= 0.0:
				trigger = start - offset
				break
			cur_v = prev_v
			prev = prev - 1 if prev > 0 else history - 1
	var peak := 0.0
	if _scope_wave.size() != SCOPE_POINTS:
		_scope_wave.resize(SCOPE_POINTS)
	var wave := _scope_wave
	var base := posmod(trigger, history)
	if window >= SCOPE_POINTS and base + window <= history:
		for point in SCOPE_POINTS:
			var from := base + point * window / SCOPE_POINTS
			var to := base + (point + 1) * window / SCOPE_POINTS
			var total := 0.0
			for idx in range(from, to):
				total += mono_buf[idx]
			wave[point] = total / (to - from)
			peak = maxf(peak, absf(wave[point]))
	else:
		for point in SCOPE_POINTS:
			var from := trigger + point * window / SCOPE_POINTS
			var to := maxi(trigger + (point + 1) * window / SCOPE_POINTS, from + 1)
			var total := 0.0
			var cur := posmod(from, history)
			var rem := to - from
			for k in rem:
				total += mono_buf[cur]
				cur += 1
				if cur == history:
					cur = 0
			wave[point] = total / (to - from)
			peak = maxf(peak, absf(wave[point]))
	if is_finite(peak):
		var wanted_gain := clampf(0.8 / maxf(peak, 0.0001), 1.0, 10.0)
		var gain: float = viz.scope_gain
		gain = lerpf(gain, wanted_gain, 1.0 - exp(-delta * (12.0 if wanted_gain < gain else 2.0)))
		viz.scope_gain = gain
	var scope_gain: float = viz.scope_gain
	for point in SCOPE_POINTS:
		wave[point] = tanh(wave[point] * scope_gain * 1.2)
	viz.spectrum.wave = wave


static func fill_directions(fallback_axes: PackedVector3Array, data: PackedFloat32Array, magnitudes: PackedVector2Array, correlation: float, spatial_data := PackedFloat32Array()) -> void:
	const BANDS := 48
	if not spatial_data.is_empty():
		for band in BANDS:
			var native_peak := maxf(spatial_data[band], spatial_data[BANDS + band])
			var peak := maxf(data[band], data[BANDS + band])
			for cell in 48:
				var index := (cell + 2) * BANDS + band
				data[index] = clampf(spatial_data[index] + peak - native_peak, 0.0, 1.0) if spatial_data[index] > 0.0 else 0.0
		return
	var diffuse := (1.0 - correlation) * 0.35
	for band in BANDS:
		var magnitude := magnitudes[band]
		var peak := maxf(magnitude.x, magnitude.y)
		if peak <= 0.000001:
			continue
		var pan := (magnitude.y * magnitude.y - magnitude.x * magnitude.x) / maxf(0.000000000001, magnitude.length_squared())
		var direction := Vector3(pan, 0, -sqrt(maxf(0.0, 1.0 - pan * pan)))
		for cell in 32:
			var dot := fallback_axes[cell].dot(direction)
			if dot <= 0.0:
				continue
			var d2 := dot * dot
			var d4 := d2 * d2
			var weight := d4 * d4 * d2 * (1.0 - diffuse) + d2 * diffuse
			var value := clampf((linear_to_db(maxf(peak * weight, 0.000001)) + 60.0) / 60.0, 0.0, 1.0)
			data[(cell + 2) * BANDS + band] = value
			if cell < 16:
				data[(cell + 34) * BANDS + band] = value
