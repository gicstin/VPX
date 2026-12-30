class_name StereoImage
extends RefCounted

const BANDS := 48
const PAN_BINS := 64
const SLOTS := 8
const RATE := 45.0
const HISTORY := 192
const SOURCE_HISTORY := 64
const SCOPE_SAMPLES := 256
const SCOPE_FRAMES := 48
const SCOPE_RATE := 30.0
const FLOOR := 0.15
const SOURCE_THRESHOLD := 0.2
const SOURCE_PAN_STEP := 0.25
const MATCH_DISTANCE := 0.45
const MASK_BAND := 1
const MASK_FIELD := 2
const MASK_SOURCE := 4
const MASK_CORR := 8
const MASK_IDENTIFY := 16
const MASK_SCALARS := 32
const MASK_ALL := 31

var correlation_ring := Ring.new(1, HISTORY, RATE, &"correlation_head", &"correlation_fraction")
var correlation := 1.0
var band_ring := Ring.new(BANDS, HISTORY, RATE, &"band_head", &"band_fraction")
var field_ring := Ring.new(PAN_BINS, HISTORY, RATE, &"field_head", &"field_fraction")
var source_ring := Ring.new(SLOTS, SOURCE_HISTORY, RATE, &"source_head", &"source_fraction")
var scope_image: Image
var scope_texture: ImageTexture
var scope_head := 0
var scope_elapsed := 0.0
var scope_delta := 0.0
var scope_gain := 1.0
var scope_active := false
var left_targets := PackedFloat32Array()
var right_targets := PackedFloat32Array()
var left_levels := PackedFloat32Array()
var right_levels := PackedFloat32Array()
var pans := PackedFloat32Array()
var levels := PackedFloat32Array()
var slots: Array[Slot] = []
var identities := 0
var mono := false
var active := false
var width := 0.0
var balance := 0.0
var channel_balance := Vector2.ZERO
var sources := PackedVector4Array()
var source_info := PackedVector4Array()
var source_bursts := PackedVector4Array()
var _row_energy := PackedFloat32Array()
var _row_tone := PackedFloat32Array()
var _left_lin := PackedFloat64Array()
var _right_lin := PackedFloat64Array()
var _lin_ready := false
var _runs: Array[Vector4] = []
var _claimed: Array[bool] = []
var update_mask := MASK_ALL


class Ring extends RefCounted:
	var image: Image
	var texture: ImageTexture
	var columns := 0
	var rows := 0
	var rate := 0.0
	var head := -1
	var elapsed := 0.0
	var row := PackedColorArray()
	var _row_img: Image
	var _row_rect: Rect2i
	var head_key: StringName
	var frac_key: StringName

	func _init(column_count: int, row_count: int, frequency: float, p_head := &"", p_frac := &"") -> void:
		columns = column_count
		rows = row_count
		rate = frequency
		head_key = p_head
		frac_key = p_frac
		row.resize(columns)
		image = Image.create_empty(columns, rows, false, Image.FORMAT_RGBAF)
		image.fill(Color(0, 0, 0, 0))
		texture = ImageTexture.create_from_image(image)
		_row_img = Image.create_empty(columns, 1, false, Image.FORMAT_RGBAF)
		_row_rect = Rect2i(0, 0, columns, 1)

	func clear() -> void:
		image.fill(Color(0, 0, 0, 0))
		texture.update(image)
		head = -1
		elapsed = 0.0

	func due(delta: float) -> int:
		elapsed += delta
		var count := int(floor((elapsed + 0.00000001) * rate))
		elapsed = maxf(0.0, elapsed - count / rate)
		return count

	func write() -> void:
		head = (head + 1) % rows
		if columns <= 2:
			for i in columns:
				image.set_pixel(i, head, row[i])
			return
		_row_img.set_data(columns, 1, false, Image.FORMAT_RGBAF, row.to_byte_array())
		image.blit_rect(_row_img, _row_rect, Vector2i(0, head))

	func bind(material: ShaderMaterial, prefix: String) -> void:
		if head_key != &"":
			material.set_shader_parameter(head_key, float(head))
			material.set_shader_parameter(frac_key, elapsed * rate)
		else:
			material.set_shader_parameter(prefix + "_head", float(head))
			material.set_shader_parameter(prefix + "_fraction", elapsed * rate)

	func bind_fast(material: ShaderMaterial) -> void:
		material.set_shader_parameter(head_key, float(head))
		material.set_shader_parameter(frac_key, elapsed * rate)


class Slot extends RefCounted:
	var pan := 0.0
	var band := 0.0
	var span := 0.0
	var level := 0.0
	var target := 0.0
	var hue := 0.0
	var alive := false
	var age := 0.0
	var reference := 0.0
	var burst := Vector4(0, 0, 9.0, 0)
	var flash := 0.0


func _init() -> void:
	for array in [left_targets, right_targets, left_levels, right_levels, pans, levels, _left_lin, _right_lin]:
		array.resize(BANDS)
	for i in SLOTS:
		slots.append(Slot.new())
	sources.resize(SLOTS)
	source_info.resize(SLOTS)
	source_bursts.resize(SLOTS)
	_row_energy.resize(PAN_BINS)
	_row_tone.resize(PAN_BINS)
	_scope_scaled.resize(SCOPE_SAMPLES * 2)
	_scope_frame = Image.create_empty(SCOPE_SAMPLES, 2, false, Image.FORMAT_RF)
	scope_image = Image.create_empty(SCOPE_SAMPLES, SCOPE_FRAMES * 2, false, Image.FORMAT_RF)
	scope_image.fill(Color(0, 0, 0, 0))
	scope_texture = ImageTexture.create_from_image(scope_image)


func feed(data: PackedFloat32Array, single: bool, phase := 1.0) -> void:
	correlation = clampf(phase, -1.0, 1.0)
	mono = single
	for band in BANDS:
		left_targets[band] = data[band]
		right_targets[band] = data[band] if single else data[BANDS + band]
	active = true


var _scope_scaled := PackedFloat32Array()
var _scope_frame: Image


func feed_scope(data: PackedFloat32Array) -> void:
	var peak := 0.0001
	for value in data:
		if is_finite(value):
			peak = maxf(peak, absf(value))
	var speed := -log(0.92 if 0.85 / peak < scope_gain else 0.98) * 90.0
	scope_gain = lerpf(scope_gain, clampf(0.85 / peak, 1.0, 300.0), 1.0 - exp(-scope_delta * speed))
	if _scope_scaled.size() != data.size():
		_scope_scaled.resize(data.size())
	for i in data.size():
		var sample := data[i] if is_finite(data[i]) else 0.0
		_scope_scaled[i] = clampf(sample * scope_gain, -1.2, 1.2)
	_scope_frame.set_data(SCOPE_SAMPLES, 2, false, Image.FORMAT_RF, _scope_scaled.to_byte_array())
	while scope_elapsed >= 1.0 / SCOPE_RATE:
		scope_elapsed -= 1.0 / SCOPE_RATE
		scope_head = (scope_head + 1) % SCOPE_FRAMES
		scope_image.blit_rect(_scope_frame, Rect2i(0, 0, SCOPE_SAMPLES, 2), Vector2i(0, scope_head * 2))
	scope_image.blit_rect(_scope_frame, Rect2i(0, 0, SCOPE_SAMPLES, 2), Vector2i(0, scope_head * 2))
	scope_texture.update(scope_image)
	scope_active = true
	scope_delta = 0.0


func clear_scope() -> void:
	if not scope_active:
		return
	scope_active = false
	scope_image.fill(Color(0, 0, 0, 0))
	scope_texture.update(scope_image)
	scope_gain = 1.0
	scope_elapsed = 0.0
	scope_delta = 0.0
	scope_head = 0


func clear() -> void:
	active = false
	left_targets.fill(0.0)
	right_targets.fill(0.0)
	left_levels.fill(0.0)
	right_levels.fill(0.0)
	_left_lin.fill(0.0)
	_right_lin.fill(0.0)
	_lin_ready = false
	levels.fill(0.0)
	pans.fill(0.0)
	correlation_ring.clear()
	correlation = 1.0
	band_ring.clear()
	field_ring.clear()
	source_ring.clear()
	for slot in slots:
		slot.level = 0.0
		slot.target = 0.0
		slot.alive = false
		slot.burst = Vector4(0, 0, 9.0, 0)
		slot.flash = 0.0
	width = 0.0
	balance = 0.0
	channel_balance = Vector2.ZERO
	identities = 0
	_publish()


func sync_mask(next_mask: int) -> void:
	var dropped := update_mask & ~next_mask
	update_mask = next_mask
	if dropped == 0:
		return
	if (dropped & MASK_BAND) != 0:
		band_ring.clear()
	if (dropped & MASK_FIELD) != 0:
		field_ring.clear()
	if (dropped & MASK_SOURCE) != 0:
		source_ring.clear()
	if (dropped & MASK_CORR) != 0:
		correlation_ring.clear()
		correlation = 1.0
	if (dropped & MASK_IDENTIFY) != 0:
		for slot in slots:
			slot.level = 0.0
			slot.target = 0.0
			slot.alive = false
			slot.burst = Vector4(0, 0, 9.0, 0)
			slot.flash = 0.0
		identities = 0
		_publish()
	if next_mask == 0:
		active = false
		left_targets.fill(0.0)
		right_targets.fill(0.0)
		left_levels.fill(0.0)
		right_levels.fill(0.0)
		_left_lin.fill(0.0)
		_right_lin.fill(0.0)
		_lin_ready = false
		levels.fill(0.0)
		pans.fill(0.0)
		width = 0.0
		balance = 0.0
		channel_balance = Vector2.ZERO


func update(delta: float) -> void:
	scope_elapsed = minf(scope_elapsed + delta, 4.0 / SCOPE_RATE)
	scope_delta = minf(scope_delta + delta, 1.0)
	var mask := update_mask
	if mask == 0:
		return
	var attack := 1.0 - exp(-delta * 35.0)
	var release := 1.0 - exp(-delta * 9.0)
	var steer := 1.0 - exp(-delta * 10.0)
	var sum := Vector2.ZERO
	for band in BANDS:
		var lt := left_targets[band]
		var ll := left_levels[band]
		left_levels[band] = lerpf(ll, lt, attack if lt > ll else release)
		ll = left_levels[band]
		var rt := right_targets[band]
		var rl := right_levels[band]
		right_levels[band] = lerpf(rl, rt, attack if rt > rl else release)
		rl = right_levels[band]
		var lv := maxf(ll, rl)
		levels[band] = lv
		var lm := db_to_linear(ll * 60.0 - 60.0) if ll > 0.0 else 0.0
		var rm := db_to_linear(rl * 60.0 - 60.0) if rl > 0.0 else 0.0
		var left := lm * lm
		var right := rm * rm
		_left_lin[band] = sqrt(left)
		_right_lin[band] = sqrt(right)
		if left + right > 0.000001:
			var target_pan := 0.0 if mono else _expand((right - left) / (right + left))
			pans[band] = lerpf(pans[band], target_pan, steer * clampf(lv * 3.0, 0.2, 1.0))
		sum += Vector2(ll, rl) / BANDS
	_lin_ready = true
	channel_balance = sum
	var need_id := (mask & MASK_IDENTIFY) != 0
	if need_id:
		var source_attack := 1.0 - exp(-delta * 20.0)
		var source_release := 1.0 - exp(-delta * 5.0)
		var flash_decay := exp(-delta * 8.0)
		for slot in slots:
			slot.level = lerpf(slot.level, slot.target, source_attack if slot.target > slot.level else source_release)
			slot.burst.z = minf(9.0, slot.burst.z + delta)
			slot.flash *= flash_decay
			if slot.alive:
				slot.age += delta
			elif slot.level < 0.01:
				slot.level = 0.0
	if active:
		var ticks := band_ring.due(delta)
		correlation_ring.elapsed = band_ring.elapsed
		field_ring.elapsed = band_ring.elapsed
		source_ring.elapsed = band_ring.elapsed
		for tick in ticks:
			if need_id:
				_identify()
			_write_rows()
		if ticks > 0 and (mask & MASK_ALL) != 0:
			if (mask & MASK_CORR) != 0:
				correlation_ring.texture.update(correlation_ring.image)
			if (mask & MASK_BAND) != 0:
				band_ring.texture.update(band_ring.image)
			if (mask & MASK_FIELD) != 0:
				field_ring.texture.update(field_ring.image)
			if (mask & MASK_SOURCE) != 0:
				source_ring.texture.update(source_ring.image)
	if need_id:
		_publish()


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"correlation_texture", correlation_ring.texture)
	material.set_shader_parameter(&"band_texture", band_ring.texture)
	material.set_shader_parameter(&"field_texture", field_ring.texture)
	material.set_shader_parameter(&"source_texture", source_ring.texture)
	material.set_shader_parameter(&"scope_texture", scope_texture)


func apply(material: ShaderMaterial, mask := MASK_ALL, has_scope := true) -> void:
	if (mask & MASK_CORR) != 0:
		correlation_ring.bind_fast(material)
	if (mask & MASK_BAND) != 0:
		band_ring.bind_fast(material)
	if (mask & MASK_FIELD) != 0:
		field_ring.bind_fast(material)
	if (mask & MASK_SOURCE) != 0:
		source_ring.bind_fast(material)
	if has_scope:
		material.set_shader_parameter(&"scope_head", float(scope_head))
	if (mask & MASK_IDENTIFY) != 0:
		material.set_shader_parameter(&"sources", sources)
		material.set_shader_parameter(&"source_info", source_info)
		material.set_shader_parameter(&"source_bursts", source_bursts)
	material.set_shader_parameter(&"channel_balance", channel_balance)
	material.set_shader_parameter(&"balance", balance)
	material.set_shader_parameter(&"width", width)


func apply_sky(material: ShaderMaterial, mask: int) -> void:
	if (mask & MASK_FIELD) != 0:
		field_ring.bind_fast(material)
	material.set_shader_parameter(&"width", width)


func _expand(pan: float) -> float:
	return signf(pan) * pow(absf(pan), 0.65)


func _power(value: float) -> float:
	if value <= 0.0:
		return 0.0
	var magnitude := db_to_linear(value * 60.0 - 60.0)
	return magnitude * magnitude


func _weight(level: float) -> float:
	return pow(maxf(0.0, level - FLOOR) / (1.0 - FLOOR), 1.5)


func _write_rows() -> void:
	var mask := update_mask
	var need_field := (mask & MASK_FIELD) != 0
	var need_band := (mask & MASK_BAND) != 0
	var need_source := (mask & MASK_SOURCE) != 0
	var need_corr := (mask & MASK_CORR) != 0
	if need_field:
		_row_energy.fill(0.0)
		_row_tone.fill(0.0)
	var side := 0.0
	var total := 0.0
	var pan_sum := 0.0
	var weights := 0.0
	var max_level := 0.0
	var band_row := band_ring.row
	for band in BANDS:
		var ll := left_levels[band]
		var rl := right_levels[band]
		var left := _left_lin[band] if _lin_ready else sqrt(_power(ll))
		var right := _right_lin[band] if _lin_ready else sqrt(_power(rl))
		side += absf(right - left)
		total += right + left
		var lv := levels[band]
		max_level = maxf(max_level, lv)
		var p := pans[band]
		if need_band:
			band_row[band] = Color(p, lv, ll, rl)
		if lv <= FLOOR:
			continue
		var weight := pow((lv - FLOOR) / (1.0 - FLOOR), 1.5)
		weights += weight
		pan_sum += p * weight
		if not need_field:
			continue
		var centre := (p * 0.5 + 0.5) * (PAN_BINS - 1)
		var ci := int(centre)
		var bin := maxi(0, ci - 6)
		var hi := mini(PAN_BINS - 1, ci + 7)
		var band_f := float(band)
		while bin <= hi:
			var spread := (bin - centre) / 2.2
			var share := exp(-spread * spread) * weight
			_row_energy[bin] += share
			_row_tone[bin] += share * band_f / 47.0
			bin += 1
	width = lerpf(width, side / maxf(total, 0.000001), 0.25)
	balance = lerpf(balance, pan_sum / weights if weights > 0.0 else 0.0, 0.2)
	if need_field:
		var field_row := field_ring.row
		for bin in PAN_BINS:
			var e := _row_energy[bin]
			field_row[bin] = Color(e, _row_tone[bin] / e if e > 0.0 else 0.5, 0.0, width)
		field_ring.write()
	if need_band:
		band_ring.write()
	if need_source:
		var src_row := source_ring.row
		for i in SLOTS:
			var slot := slots[i]
			src_row[i] = Color(slot.pan, slot.band, slot.level, slot.hue)
		source_ring.write()
	if need_corr:
		correlation_ring.row[0] = Color(correlation, maxf(maxf(channel_balance.x, channel_balance.y), max_level), 0.0, 0.0)
		correlation_ring.write()


static func _compare_runs(a: Vector4, b: Vector4) -> bool:
	return a.z * sqrt(a.w) > b.z * sqrt(b.w)


func _identify() -> void:
	_runs.clear()
	var start := -1
	var weight_sum := 0.0
	var pan_sum := 0.0
	var band_sum := 0.0
	var peak := 0.0
	var last := 0.0
	for band in BANDS + 1:
		var level := levels[band] if band < BANDS else 0.0
		var pan := pans[band] if band < BANDS else 0.0
		var on := level > SOURCE_THRESHOLD
		if start >= 0 and (not on or absf(pan - last) > SOURCE_PAN_STEP):
			_runs.append(Vector4(pan_sum / weight_sum, band_sum / weight_sum / (BANDS - 1), peak, float(band - start) / BANDS))
			start = -1
		if on:
			if start < 0:
				start = band
				weight_sum = 0.0
				pan_sum = 0.0
				band_sum = 0.0
				peak = 0.0
			var weight := level * level
			weight_sum += weight
			pan_sum += pan * weight
			band_sum += band * weight
			peak = maxf(peak, level)
			last = pan
	_runs.sort_custom(_compare_runs)
	var run_count := mini(_runs.size(), SLOTS)
	_claimed.resize(run_count)
	_claimed.fill(false)
	for slot in slots:
		if not slot.alive:
			continue
		var best := -1
		var best_distance := MATCH_DISTANCE
		for i in run_count:
			if _claimed[i]:
				continue
			var distance := absf(_runs[i].x - slot.pan) + absf(_runs[i].y - slot.band) * 2.0
			if distance < best_distance:
				best_distance = distance
				best = i
		if best < 0:
			slot.target = 0.0
			if slot.level < 0.04:
				slot.alive = false
			continue
		_claimed[best] = true
		_assign(slot, _runs[best], 0.35)
	for i in run_count:
		if _claimed[i]:
			continue
		for slot in slots:
			if not slot.alive and slot.level < 0.04:
				identities += 1
				slot.alive = true
				slot.age = 0.0
				slot.hue = fmod(identities * 0.61803398875, 1.0)
				slot.reference = 0.0
				slot.pan = _runs[i].x
				slot.band = _runs[i].y
				_assign(slot, _runs[i], 1.0)
				break


func _assign(slot: Slot, run: Vector4, blend: float) -> void:
	slot.pan = lerpf(slot.pan, run.x, blend)
	slot.band = lerpf(slot.band, run.y, blend)
	slot.span = lerpf(slot.span, run.w, blend)
	slot.target = run.z
	if run.z > slot.reference + 0.1 and slot.burst.z > 0.3:
		slot.burst = Vector4(slot.pan, slot.band, 0.0, run.z)
		slot.flash = 1.0
	slot.reference = lerpf(slot.reference, run.z, 0.25)


func _publish() -> void:
	for i in SLOTS:
		var slot := slots[i]
		sources[i] = Vector4(slot.pan, slot.band, slot.level, slot.span)
		source_info[i] = Vector4(slot.hue, slot.age, slot.flash, 1.0 if slot.alive else 0.0)
		source_bursts[i] = slot.burst
