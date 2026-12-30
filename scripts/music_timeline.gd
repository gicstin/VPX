class_name MusicTimeline
extends RefCounted

const FLASH_INTERVAL := 1.0 / 3.0
const FLASH_LIMIT := 0.6
const FLASH_DECAY := 7.0
const SEEK_JUMP := 1.5
const ANTICIPATION_BEATS := 2.0

var map: MusicMap
var active := false
var time := -1.0
var beat_phase := 0.0
var bar_phase := 0.0
var period := 0.5
var beat_count := 0
var beat_age := 4.0
var beat_pulse := 0.0
var bar_pulse := 0.0
var percussive := 0.0
var harmonic := 0.0
var intensity := 0.0
var brightness := 0.0
var build := 0.0
var drop_pulse := 0.0
var drop_age := MusicMap.FAR
var section := 0
var section_progress := 0.0
var section_energy := 0.5
var next_energy := 0.5
var section_change := 0.0
var palette_group := 0.0
var anticipation := 0.0
var flash := 0.0
var flash_clock := 0.0
var last_flash := -INF
var flash_count := 0
var _beats_before := -1
var _bars_before := -1
var _drops_before := -1
var _live_release := 0.0
var _live_beats := 0
var _last_live_kick_at := -10.0
var map_confidence := 0.7


func set_map(value: MusicMap) -> void:
	map = value
	beat_count = 0
	beat_age = 4.0
	section = 0
	_beats_before = -1
	_bars_before = -1
	_drops_before = -1
	time = -1.0
	active = false
	map_confidence = 0.7


func reset() -> void:
	beat_count = 0
	beat_age = 4.0
	section = 0
	beat_pulse = 0.0
	bar_pulse = 0.0
	drop_pulse = 0.0
	section_change = 0.0
	anticipation = 0.0
	flash = 0.0
	build = 0.0
	percussive = 0.0
	harmonic = 0.0
	intensity = 0.0
	_beats_before = -1
	_bars_before = -1
	_drops_before = -1
	_live_beats = 0
	_last_live_kick_at = -10.0
	map_confidence = 0.7
	time = -1.0


func request_flash(strength: float) -> bool:
	if flash_clock - last_flash < FLASH_INTERVAL:
		return false
	last_flash = flash_clock
	flash_count += 1
	flash = maxf(flash, clampf(strength, 0.0, 1.0) * FLASH_LIMIT)
	return true


func update(now: float, delta: float, playing: bool, live: Dictionary) -> void:
	flash_clock += delta
	var beat_decay := clampf(4.5 / maxf(period, 0.25), 3.0, 18.0)
	var bar_decay := clampf(2.0 / maxf(period, 0.25), 1.5, 8.0)
	beat_pulse *= exp(-delta * beat_decay)
	bar_pulse *= exp(-delta * bar_decay)
	drop_pulse *= exp(-delta * 1.2)
	section_change *= exp(-delta * 2.0)
	flash *= exp(-delta * FLASH_DECAY)
	beat_age = minf(4.0, beat_age + (delta if playing else 0.0))
	var mapped := map != null and map.covers(now) and map.has_beats()
	if mapped != active:
		active = mapped
		_beats_before = -1
	if active:
		_update_mapped(now, delta, live)
	else:
		_update_live(delta, live)
	time = now


func _update_mapped(now: float, delta: float, live: Dictionary) -> void:
	var jumped := time < 0.0 or absf(now - time) > SEEK_JUMP or now < time
	if jumped:
		_last_live_kick_at = -10.0
	var beats := map.beats_until(now)
	var bars := map.downbeats.bsearch(now, false)
	var drops := map.drops.bsearch(now, false)
	var index := map.section_index(now)
	period = map.beat_period(now)
	beat_phase = map.beat_phase(now)
	bar_phase = map.bar_phase(now)
	var live_kick := clampf(float(live.get("kick_confidence", 0.0)), 0.0, 1.0)
	var live_audio := bool(live.get("has_live_audio", false))
	var live_beats_now := int(live.get("beat_count", _live_beats))
	if live_kick > 0.0:
		_last_live_kick_at = now
		var phase_err := minf(beat_phase, 1.0 - beat_phase) * period
		if phase_err <= 0.045:
			map_confidence = lerpf(map_confidence, 1.0, 0.35)
		else:
			map_confidence = lerpf(map_confidence, 0.25, 0.22)
		if live_kick >= 0.55 and not jumped:
			beat_pulse = maxf(beat_pulse, live_kick)
			beat_age = 0.0
	if jumped or _beats_before < 0:
		if _beats_before >= 0 and beats != _beats_before:
			beat_count += 1
	else:
		if beats > _beats_before:
			beat_count += beats - _beats_before
			var agreed := now >= _last_live_kick_at and (now - _last_live_kick_at) <= 0.12
			var strength := 1.0 if (agreed or not live_audio) else lerpf(0.35, 0.85, map_confidence)
			beat_pulse = maxf(beat_pulse, strength)
			if agreed:
				map_confidence = lerpf(map_confidence, 1.0, 0.2)
			elif live_audio:
				map_confidence = lerpf(map_confidence, 0.4, 0.06)
			beat_age = now - map.beats[beats - 1]
		if bars > _bars_before:
			bar_pulse = maxf(bar_pulse, lerpf(0.45, 1.0, map_confidence))
		if drops > _drops_before:
			drop_pulse = 1.0
			request_flash(1.0)
		if index != section:
			section_change = 1.0
			if map.energy_of(index) > map.energy_of(section) + 0.2 and drops == _drops_before:
				request_flash(0.5)
	_live_beats = live_beats_now
	_beats_before = beats
	_bars_before = bars
	_drops_before = drops
	section = index
	percussive = maxf(map.sample("percussive", now), percussive * exp(-delta * 10.0))
	harmonic = lerpf(harmonic, map.sample("harmonic", now), 1.0 - exp(-delta * 6.0))
	intensity = lerpf(intensity, map.sample("intensity", now), 1.0 - exp(-delta * 4.0))
	brightness = lerpf(brightness, map.sample("brightness", now), 1.0 - exp(-delta * 6.0))
	var ramp := map.build_amount(now)
	build = ramp * ramp * (3.0 - 2.0 * ramp) if not map.drops.is_empty() else clampf(float(live.get("tension", 0.0)), 0.0, 1.0)
	drop_age = map.drop_age(now)
	section_progress = map.section_progress(now)
	section_energy = lerpf(section_energy, map.energy_of(index), 1.0 - exp(-delta * 1.5))
	next_energy = map.energy_of(index + 1) if index + 1 < map.sections.size() else map.energy_of(index)
	palette_group = float(map.group_of(index))
	var remaining := map.next_section_in(now)
	var window := maxf(ANTICIPATION_BEATS * period, 0.001)
	anticipation = clampf(1.0 - remaining / window, 0.0, 1.0) if remaining < window and next_energy > map.energy_of(index) + 0.15 else 0.0


func _update_live(delta: float, live: Dictionary) -> void:
	var transients: Vector3 = live.get("transients", Vector3.ZERO)
	percussive = maxf(clampf(transients.x * 0.6 + transients.z * 0.5 + float(live.get("impulse", 0.0)) * 0.5, 0.0, 1.0), percussive * exp(-delta * 10.0))
	harmonic = lerpf(harmonic, clampf(float(live.get("mids", 0.0)) * 1.4, 0.0, 1.0), 1.0 - exp(-delta * 4.0))
	intensity = lerpf(intensity, clampf(float(live.get("arousal", 0.0)), 0.0, 1.0), 1.0 - exp(-delta * 2.0))
	brightness = lerpf(brightness, clampf(float(live.get("centroid", 0.5)), 0.0, 1.0), 1.0 - exp(-delta * 3.0))
	beat_phase = float(live.get("beat_phase", 0.0))
	bar_phase = float(live.get("bar_phase", 0.0))
	period = float(live.get("period", 0.5))
	var live_kick := clampf(float(live.get("kick_confidence", 0.0)), 0.0, 1.0)
	var live_beats_now := int(live.get("beat_count", _live_beats))
	if live_beats_now != _live_beats or live_kick > 0.0:
		var hit_strength := maxf(live_kick, 0.85 if live_beats_now > _live_beats else 0.0)
		if hit_strength > 0.0:
			beat_pulse = maxf(beat_pulse, hit_strength)
			beat_age = 0.0
			if live_beats_now > _live_beats and posmod(live_beats_now, 4) == 0:
				bar_pulse = maxf(bar_pulse, clampf(hit_strength, 0.65, 1.0))
		if live_beats_now > _live_beats:
			beat_count += live_beats_now - _live_beats
		_live_beats = live_beats_now
	build = clampf(float(live.get("tension", 0.0)), 0.0, 1.0)
	var release := float(live.get("release", 0.0))
	if release > 0.95 and _live_release <= 0.95:
		drop_pulse = 1.0
		drop_age = 0.0
		request_flash(0.8)
	_live_release = release
	drop_age = minf(MusicMap.FAR, drop_age + delta)
	section_energy = lerpf(section_energy, intensity, 1.0 - exp(-delta * 0.5))
	next_energy = section_energy
	section_progress = 0.0
	anticipation = 0.0


func apply_affect_overrides(material: ShaderMaterial) -> void:
	if not active:
		return
	if map_confidence >= 0.5:
		material.set_shader_parameter(&"beat_phase", beat_phase)
		material.set_shader_parameter(&"bar_phase", bar_phase)
		material.set_shader_parameter(&"groove", 1.0)
	if not map.drops.is_empty():
		material.set_shader_parameter(&"tension", build)
		material.set_shader_parameter(&"release", drop_pulse)


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"music_map", 1.0 if active else 0.0)
	material.set_shader_parameter(&"beat_pulse", beat_pulse)
	material.set_shader_parameter(&"bar_pulse", bar_pulse)
	material.set_shader_parameter(&"percussive", percussive)
	material.set_shader_parameter(&"harmonic", harmonic)
	material.set_shader_parameter(&"map_intensity", intensity)
	material.set_shader_parameter(&"brightness", brightness)
	material.set_shader_parameter(&"build", build)
	material.set_shader_parameter(&"drop_pulse", drop_pulse)
	material.set_shader_parameter(&"drop_age", minf(drop_age, 1000.0))
	material.set_shader_parameter(&"section_energy", section_energy)
	material.set_shader_parameter(&"next_energy", next_energy)
	material.set_shader_parameter(&"section_progress", section_progress)
	material.set_shader_parameter(&"section_change", section_change)
	material.set_shader_parameter(&"palette_group", palette_group)
	material.set_shader_parameter(&"anticipation", anticipation)
	material.set_shader_parameter(&"flash", flash)
	apply_affect_overrides(material)


func apply_pulse_uniforms(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"beat_pulse", beat_pulse)
	material.set_shader_parameter(&"bar_pulse", bar_pulse)
	material.set_shader_parameter(&"drop_pulse", drop_pulse)
	material.set_shader_parameter(&"beat_period", period)
	if active and map_confidence >= 0.5:
		material.set_shader_parameter(&"beat_phase", beat_phase)
		material.set_shader_parameter(&"bar_phase", bar_phase)
