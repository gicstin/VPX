class_name MusicSignals
extends RefCounted

const BANDS := 48
const SUB_END := 6
const BASS_START := 5
const BASS_END := 14
const KICK_START := 1
const KICK_END := 15
const SNARE_START := 18
const SNARE_END := 36
const HAT_START := 38
const HAT_END := 48
const BASS_ATTACK_RATE := 100.0
const SUB_ATTACK_RATE := 55.0
const RELEASE_RATE := 10.5
const KICK_REFRACTORY := 0.16
const SNARE_REFRACTORY := 0.12
const HAT_REFRACTORY := 0.06

var sub := 0.0
var sub_target := 0.0
var bass_sustained := 0.0
var bass_target := 0.0
var kick := 0.0
var snare := 0.0
var hat := 0.0
var kick_flux := 0.0
var snare_flux := 0.0
var hat_flux := 0.0
var kick_hit := false
var kick_confidence := 0.0
var clock_sec := 0.0
var last_kick_sec := -1.0
var last_snare_sec := -1.0
var last_hat_sec := -1.0
var kick_avg := 0.0
var kick_dev := 0.03
var snare_avg := 0.0
var snare_dev := 0.03
var hat_avg := 0.0
var hat_dev := 0.03
var flux_ref := PackedFloat32Array()
var flux_primed := false
var native_active := false
var live_beat_age := 4.0
var last_native_kick := 0.0


func _init() -> void:
	flux_ref.resize(BANDS)


func reset() -> void:
	sub = 0.0
	sub_target = 0.0
	bass_sustained = 0.0
	bass_target = 0.0
	kick = 0.0
	snare = 0.0
	hat = 0.0
	kick_flux = 0.0
	snare_flux = 0.0
	hat_flux = 0.0
	kick_hit = false
	kick_confidence = 0.0
	clock_sec = 0.0
	last_kick_sec = -1.0
	last_snare_sec = -1.0
	last_hat_sec = -1.0
	kick_avg = 0.0
	kick_dev = 0.03
	snare_avg = 0.0
	snare_dev = 0.03
	hat_avg = 0.0
	hat_dev = 0.03
	flux_ref.fill(0.0)
	flux_primed = false
	native_active = false
	live_beat_age = 4.0
	last_native_kick = 0.0


func silence() -> void:
	sub_target = 0.0
	bass_target = 0.0
	kick_flux = 0.0
	snare_flux = 0.0
	hat_flux = 0.0
	kick_hit = false
	kick_confidence = 0.0
	native_active = false
	last_native_kick = 0.0


static func decay_rate(period: float, mult := 4.5, lo := 3.0, hi := 18.0) -> float:
	return clampf(mult / maxf(period, 0.25), lo, hi)


static func _finite(value: float, fallback := 0.0) -> float:
	return value if is_finite(value) else fallback


static func band_rms(data: PackedFloat32Array, from: int, to: int) -> float:
	var power := 0.0
	var count := maxi(1, to - from)
	for band in range(from, to):
		var value := maxf(_finite(data[band]), _finite(data[BANDS + band]))
		if value > 0.0:
			var mag := db_to_linear(value * 60.0 - 60.0)
			if is_finite(mag):
				power += mag * mag
	return clampf(sqrt(power / count) * 4.5, 0.0, 1.0)


func feed(data: PackedFloat32Array, features: Dictionary, step_dt: float) -> void:
	var dt := clampf(_finite(step_dt, 1.0 / 60.0), 0.001, 0.1)
	var lfe := clampf(_finite(float(features.get("lfe", 0.0))) * 4.0, 0.0, 1.0)
	if features.has("kick_flux") and features.has("sub") and features.has("bass_sustained"):
		native_active = true
		sub_target = maxf(_finite(float(features["sub"])), lfe * 0.8)
		bass_target = _finite(float(features["bass_sustained"]))
		kick_flux = _finite(float(features.get("kick_flux", 0.0)))
		snare_flux = _finite(float(features.get("snare_flux", 0.0)))
		hat_flux = _finite(float(features.get("hat_flux", 0.0)))
		var nk := _finite(float(features.get("kick", 0.0)))
		var ns := _finite(float(features.get("snare", 0.0)))
		var nh := _finite(float(features.get("hat", 0.0)))
		kick = maxf(kick, nk)
		snare = maxf(snare, ns)
		hat = maxf(hat, nh)
		var nhit := bool(features.get("kick_hit", false))
		var rising_kick := not nhit and nk >= 0.45 and nk - last_native_kick >= 0.15 and (last_kick_sec < 0.0 or clock_sec - last_kick_sec >= KICK_REFRACTORY)
		last_native_kick = nk
		if nhit or rising_kick:
			kick_hit = true
			kick_confidence = clampf(maxf(nk, kick_flux * 1.15), 0.55, 1.0)
			kick = maxf(kick, kick_confidence)
			last_kick_sec = clock_sec
			live_beat_age = 0.0
		return
	native_active = false
	sub_target = maxf(band_rms(data, 0, SUB_END), lfe * 0.8)
	bass_target = band_rms(data, BASS_START, BASS_END)
	_detect_fallback_flux(data, dt)


func _detect_fallback_flux(data: PackedFloat32Array, dt: float) -> void:
	var ref_up := 1.0 - exp(-dt / 0.065)
	var ref_dn := 1.0 - exp(-dt / 0.095)
	var k_sum := 0.0
	var s_sum := 0.0
	var h_sum := 0.0
	var k_pwr := 0.0
	var s_pwr := 0.0
	var h_pwr := 0.0
	for band in BANDS:
		var value := maxf(_finite(data[band]), _finite(data[BANDS + band]))
		var mag := db_to_linear(value * 60.0 - 60.0) if value > 0.0 else 0.0
		if not is_finite(mag):
			mag = 0.0
		var comp := log(1.0 + 12.0 * mag)
		if not is_finite(comp):
			comp = 0.0
		var prev := flux_ref[band] if flux_primed else comp
		var pos := maxf(0.0, comp - prev * 1.08)
		if band >= KICK_START and band < KICK_END:
			k_sum += pos
			k_pwr += mag * mag
		if band >= SNARE_START and band < SNARE_END:
			s_sum += pos
			s_pwr += mag * mag
		if band >= HAT_START and band < HAT_END:
			h_sum += pos
			h_pwr += mag * mag
		flux_ref[band] = prev + (comp - prev) * (ref_up if comp > prev else ref_dn)
	flux_primed = true
	var k_raw := k_sum / float(KICK_END - KICK_START)
	var s_raw := s_sum / float(SNARE_END - SNARE_START)
	var h_raw := h_sum / float(HAT_END - HAT_START)
	if k_raw > s_raw * 2.2:
		s_raw *= 0.25
	kick_flux = clampf(k_raw * 2.2, 0.0, 1.0)
	snare_flux = clampf(s_raw * 2.6, 0.0, 1.0)
	hat_flux = clampf(h_raw * 3.0, 0.0, 1.0)
	var stat_a := 1.0 - exp(-dt / 0.85)
	var k_thr := maxf(0.055, kick_avg + 1.75 * maxf(0.012, kick_dev))
	var s_thr := maxf(0.050, snare_avg + 1.75 * maxf(0.012, snare_dev))
	var h_thr := maxf(0.045, hat_avg + 1.55 * maxf(0.010, hat_dev))
	if k_raw > k_thr and sqrt(k_pwr) > 0.06 and (last_kick_sec < 0.0 or clock_sec - last_kick_sec >= KICK_REFRACTORY):
		var strength := clampf((k_raw - k_thr * 0.45) * 3.2, 0.5, 1.0)
		kick = maxf(kick, strength)
		kick_hit = true
		kick_confidence = strength
		last_kick_sec = clock_sec
		live_beat_age = 0.0
	if s_raw > s_thr and sqrt(s_pwr) > 0.035 and (last_snare_sec < 0.0 or clock_sec - last_snare_sec >= SNARE_REFRACTORY):
		snare = maxf(snare, clampf((s_raw - s_thr * 0.45) * 3.5, 0.35, 1.0))
		last_snare_sec = clock_sec
	if h_raw > h_thr and sqrt(h_pwr) > 0.02 and (last_hat_sec < 0.0 or clock_sec - last_hat_sec >= HAT_REFRACTORY):
		hat = maxf(hat, clampf((h_raw - h_thr * 0.45) * 4.0, 0.3, 1.0))
		last_hat_sec = clock_sec
	var kc := minf(k_raw, kick_avg + 0.3)
	var sc := minf(s_raw, snare_avg + 0.3)
	var hc := minf(h_raw, hat_avg + 0.3)
	kick_avg += (kc - kick_avg) * stat_a
	kick_dev += (absf(kc - kick_avg) - kick_dev) * stat_a
	snare_avg += (sc - snare_avg) * stat_a
	snare_dev += (absf(sc - snare_avg) - snare_dev) * stat_a
	hat_avg += (hc - hat_avg) * stat_a
	hat_dev += (absf(hc - hat_avg) - hat_dev) * stat_a


func update(delta: float, period: float, playing: bool) -> void:
	if playing:
		clock_sec += delta
		live_beat_age = minf(4.0, live_beat_age + delta)
	var sub_rate := SUB_ATTACK_RATE if sub_target > sub else RELEASE_RATE
	var bass_rate := BASS_ATTACK_RATE if bass_target > bass_sustained else RELEASE_RATE
	sub = lerpf(sub, sub_target, 1.0 - exp(-delta * sub_rate))
	bass_sustained = lerpf(bass_sustained, bass_target, 1.0 - exp(-delta * bass_rate))
	kick *= exp(-delta * decay_rate(period, 5.2, 4.0, 18.0))
	snare *= exp(-delta * decay_rate(period, 6.0, 5.0, 20.0))
	hat *= exp(-delta * decay_rate(period, 9.0, 7.5, 26.0))


func consume_kick_hit() -> float:
	if not kick_hit:
		return 0.0
	kick_hit = false
	var conf := kick_confidence
	kick_confidence = 0.0
	return conf


func apply_uniforms(material: ShaderMaterial, period: float) -> void:
	material.set_shader_parameter(&"sub", sub)
	material.set_shader_parameter(&"beat_period", period)
	material.set_shader_parameter(&"kick", kick)
	material.set_shader_parameter(&"snare", snare)
	material.set_shader_parameter(&"hat", hat)


func feed_field(field: Variant, data: PackedFloat32Array, features: Dictionary) -> void:
	field.desired_presence = clampf(_finite(float(features.get("rms", 0.0))) * 5.0, 0.0, 1.0)
	var feed_time := _finite(float(features.get("time", -1.0)), -1.0)
	var last_t: float = field._last_feed_time
	var step_dt := feed_time - last_t if feed_time >= 0.0 and last_t >= 0.0 and feed_time > last_t and feed_time - last_t < 0.2 else 1.0 / 60.0
	if feed_time >= 0.0:
		field._last_feed_time = feed_time
	feed(data, features, step_dt)
	field._pending_kick_conf = maxf(float(field._pending_kick_conf), consume_kick_hit())
	field.impulse = maxf(float(field.impulse), maxf(clampf(_finite(float(features.get("onset", 0.0))) * 8.0, 0.0, 1.0), kick))
	field.stereo_width = _finite(float(features.get("width", 0.0)))
	field.correlation = clampf(_finite(float(features.get("correlation", 1.0)), 1.0), -1.0, 1.0)
	var energy := Vector3.ZERO
	for band in BANDS:
		var value := maxf(_finite(data[band]), _finite(data[BANDS + band]))
		if band < 14:
			energy.x += value / 14.0
		elif band < 34:
			energy.y += value / 20.0
		else:
			energy.z += value / 14.0
	energy.x = maxf(energy.x, clampf(_finite(float(features.get("lfe", 0.0))) * 4.0, 0.0, 1.0))
	var rise := (energy - Vector3(field.bass, field.mids, field.treble)).max(Vector3.ZERO)
	var peak := Vector3(kick, snare, hat)
	if not native_active:
		peak = peak.max(rise * Vector3(2.5, 4.0, 5.0))
	field.transients = Vector3(field.transients).max(peak).min(Vector3.ONE)
	if (int(field._caps) & 128) != 0:
		var low_power := 0.0
		for band in 10:
			var value := maxf(_finite(data[band]), _finite(data[BANDS + band]))
			var magnitude := db_to_linear(value * 60.0 - 60.0) if value > 0.0 else 0.0
			if not is_finite(magnitude):
				magnitude = 0.0
			low_power += magnitude * magnitude / 10.0
		field.psyche_bass = sqrt(low_power) * 5.0
	field.domain_targets = energy


func step_field(field: Variant, delta: float, playing: bool) -> void:
	var period: float = field.timeline.period if field.timeline.active else field.affect.period
	update(delta, period, playing or bool(field.has_audio))
	field.presence = lerpf(float(field.presence), float(field.desired_presence), 1.0 - exp(-delta * (45.0 if float(field.desired_presence) > float(field.presence) else 5.0)))
	field.impulse = float(field.impulse) * exp(-delta * decay_rate(period, 5.5, 4.5, 18.0))
	field.transients = Vector3(field.transients) * Vector3(
		exp(-delta * decay_rate(period, 5.2, 4.0, 18.0)),
		exp(-delta * decay_rate(period, 6.0, 5.0, 20.0)),
		exp(-delta * decay_rate(period, 9.0, 7.5, 26.0))
	)
	var energies := Vector3(field.bass, field.mids, field.treble)
	var release_rate := decay_rate(period, 6.0, 6.0, 18.0)
	var bass_in: float = maxf(field.domain_targets.x, bass_sustained) if native_active else float(field.domain_targets.x)
	var targets_vec := Vector3(bass_in, field.domain_targets.y, field.domain_targets.z)
	var attack_rates := Vector3(BASS_ATTACK_RATE, 65.0, 90.0)
	for domain in 3:
		var speed := attack_rates[domain] if targets_vec[domain] > energies[domain] else release_rate
		energies[domain] = lerpf(energies[domain], targets_vec[domain], 1.0 - exp(-delta * speed))
	field.bass = energies.x
	field.mids = energies.y
	field.treble = energies.z
