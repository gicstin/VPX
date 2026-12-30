class_name DepthProbe
extends Node

const COLUMNS := 16
const ROWS := 4
const CHUNKS := 8
const STEPS_PER_CHUNK := 7
const STEPS := 56
const INTERVAL := 0.2
const D_MIN := -0.08
const D_MAX := 0.03
const MAX_RESIDUAL := 0.06
const UNIQUENESS := 0.65
const MIN_COLUMNS := 4
const MIN_ROW_SHARE := 0.25
const STALE_AFTER := 1.5

var material := ShaderMaterial.new()
var viewport: SubViewport
var wanted := false
var disparity := 0.0
var valid := false
var busy := false
var elapsed := 0.0
var probed_serial := -1
var probed_at := 0.0
var config_serial := 0


func _ensure_viewport() -> void:
	if viewport != null:
		return
	material.shader = load("res://shaders/depth_probe.gdshader")
	viewport = SubViewport.new()
	viewport.size = Vector2i(COLUMNS * ROWS, CHUNKS)
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = material
	viewport.add_child(rect)
	add_child(viewport)


func _ready() -> void:
	pass


func configure(swapped: bool) -> void:
	material.set_shader_parameter("stereo_layout", Settings.stereo)
	material.set_shader_parameter("swap_eyes", swapped)
	material.set_shader_parameter("crop", Settings.crop_rect())
	material.set_shader_parameter("alpha_mask", Settings.alpha_mask)
	probed_serial = -1
	config_serial += 1
	valid = false


func tick(delta: float, serial: int) -> void:
	elapsed += delta
	if not wanted:
		valid = false
		probed_serial = -1
		return
	if valid and elapsed - probed_at > STALE_AFTER:
		valid = false
	if busy or serial < 0 or serial == probed_serial or elapsed < probed_at + INTERVAL:
		return
	probed_serial = serial
	_run()


func _run() -> void:
	_ensure_viewport()
	busy = true
	var gen := config_serial
	var parent := get_parent()
	if parent != null and parent.has_method("bind_material_now"):
		parent.call("bind_material_now", material)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(viewport):
		busy = false
		return
	AlphaProbe.read_pixels(viewport, func(bytes: PackedByteArray, swapped: bool) -> void: if is_instance_valid(self): _on_bytes(bytes, swapped, gen))


func _on_bytes(bytes: PackedByteArray, swapped: bool, gen := -1) -> void:
	busy = false
	if gen >= 0 and gen != config_serial:
		probed_serial = -1
		return
	probed_at = elapsed
	var cells := COLUMNS * ROWS
	if bytes.size() < cells * CHUNKS * 4 or not wanted:
		return
	var r_off := 2 if swapped else 0
	var b_off := 0 if swapped else 2
	var found := PackedFloat32Array()
	for col in COLUMNS:
		var nearest := D_MAX
		var valid_rows := 0
		for row in ROWS:
			var cell_idx := row * COLUMNS + col
			if bytes[cell_idx * 4 + b_off] < 16:
				continue
			var best := 1e9
			var best_k := 0
			var mean_sum := 0.0
			for chunk in CHUNKS:
				var base := (chunk * cells + cell_idx) * 4
				var b_byte := bytes[base + b_off]
				if b_byte < 16:
					best = 1e9
					break
				var c_best := float(bytes[base + r_off]) / (255.0 * 4.0)
				mean_sum += float(bytes[base + 1]) / 255.0
				if c_best < best:
					best = c_best
					best_k = chunk * STEPS_PER_CHUNK + clampi((b_byte + 16) / 32 - 1, 0, STEPS_PER_CHUNK - 1)
			var avg_sad := mean_sum / float(CHUNKS)
			if best < MAX_RESIDUAL and best < UNIQUENESS * avg_sad:
				var d := D_MIN + (D_MAX - D_MIN) * float(best_k) / float(STEPS - 1)
				if d < nearest:
					nearest = d
				valid_rows += 1
		if float(valid_rows) / float(ROWS) >= MIN_ROW_SHARE:
			found.append(nearest)
	found.sort()
	valid = found.size() >= MIN_COLUMNS
	if valid:
		disparity = found[found.size() / 4]
