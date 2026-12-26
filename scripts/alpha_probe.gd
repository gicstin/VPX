class_name AlphaProbe
extends Node

signal detected(mode: int)

const TILES := 20
const FIRST_DELAY := 0.5
const FAST_INTERVAL := 1.0
const FAST_UNTIL := 20.0
const SLOW_INTERVAL := 5.0
const GIVE_UP := 120.0
const CONFIRMATIONS := 3
const MIN_MASK := 0.02
const MAX_MASK := 0.6
const MAX_OTHER := 0.02
const MIN_OVERLAP := 0.6
const RGBA8_FORMATS := [RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB]
const BGRA8_FORMATS := [RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM, RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB]

static var _rd_cache := {}
static var _negative_paths := {}

var player: VPXPlayer
var material := ShaderMaterial.new()
var viewport: SubViewport
var elapsed := 0.0
var next_probe := FIRST_DELAY
var busy := false
var streak := 0
var streak_mode := Settings.AlphaMask.NONE
var probes := 0


func _ready() -> void:
	player.opened.connect(func(_path: String) -> void: restart())


func _ensure_viewport() -> void:
	if viewport != null:
		return
	material.shader = load("res://shaders/alpha_probe.gdshader")
	viewport = SubViewport.new()
	viewport.size = Vector2i(TILES, TILES)
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = material
	viewport.add_child(rect)
	add_child(viewport)


func restart() -> void:
	elapsed = 0.0
	next_probe = FIRST_DELAY
	streak = 0
	streak_mode = Settings.AlphaMask.NONE
	probes = 0


func tick(delta: float, frame_bound: bool) -> void:
	if not player.probe_wanted or busy or not frame_bound or player.paused:
		return
	if _negative_paths.has(player.current_path):
		player.probe_wanted = false
		return
	var aspect := player.aspect_ratio()
	if aspect < 1.8 or aspect > 2.2:
		player.probe_wanted = false
		return
	elapsed += delta
	if elapsed < next_probe:
		return
	if elapsed > GIVE_UP:
		player.probe_wanted = false
		if not player.current_path.is_empty():
			_negative_paths[player.current_path] = true
		Log.info("alpha probe: no packed mask found in %d probes" % probes)
		return
	next_probe = elapsed + (FAST_INTERVAL if elapsed < FAST_UNTIL else SLOW_INTERVAL)
	_run()


func _run() -> void:
	_ensure_viewport()
	busy = true
	var serial := player.open_serial
	probes += 1
	var parent := get_parent()
	if parent != null and parent.has_method("bind_material_now"):
		parent.call("bind_material_now", material)
	material.set_shader_parameter("jitter", Vector2(randf() - 0.5, randf() - 0.5))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(viewport) or serial != player.open_serial:
		busy = false
		return
	read_pixels(viewport, func(bytes: PackedByteArray, swapped: bool) -> void:
		if is_instance_valid(self):
			_on_bytes(bytes, swapped, serial))


static func read_pixels(source: SubViewport, done: Callable) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd != null:
		var tex_rid := source.get_texture().get_rid()
		var key := tex_rid.get_id()
		var entry: Array = _rd_cache.get(key, [])
		var rd_texture: RID = entry[0] if entry.size() == 3 else RID()
		var supported: bool = bool(entry[1]) if entry.size() == 3 else false
		var swapped: bool = bool(entry[2]) if entry.size() == 3 else false
		if entry.is_empty() or (supported and not rd_texture.is_valid()):
			rd_texture = RenderingServer.texture_get_rd_texture(tex_rid)
			supported = false
			swapped = false
			if rd_texture.is_valid():
				var format := rd.texture_get_format(rd_texture).format
				swapped = format in BGRA8_FORMATS
				supported = (format in RGBA8_FORMATS) or swapped
			_rd_cache[key] = [rd_texture, supported, swapped]
		if supported and rd_texture.is_valid():
			if rd.texture_get_data_async(rd_texture, 0, func(bytes: PackedByteArray) -> void: done.call(bytes, swapped)) == OK:
				return
			_rd_cache.erase(key)
	var image := source.get_texture().get_image()
	if image == null:
		done.call(PackedByteArray(), false)
		return
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	done.call(image.get_data(), false)


func _on_bytes(bytes: PackedByteArray, swapped: bool, serial: int) -> void:
	busy = false
	var pixels := TILES * TILES
	if serial != player.open_serial or bytes.size() < pixels * 4 or not player.probe_wanted:
		return
	var l_mask := 0
	var l_other := 0
	var r_mask := 0
	var r_other := 0
	var both := 0
	var either := 0
	var count := 0
	var r_off := 2 if swapped else 0
	var b_off := 0 if swapped else 2
	for i in pixels:
		var base := i * 4
		var rv := bytes[base + r_off]
		var gv := bytes[base + 1]
		var bv := bytes[base + b_off]
		count += rv / 25
		var rem := rv % 25
		l_mask += rem / 5
		l_other += rem % 5
		r_mask += gv / 5
		r_other += gv % 5
		both += bv / 5
		either += bv % 5
	if count <= 0:
		return
	var fcount := float(count)
	var columns: Array[Color] = [
		Color(l_mask / fcount, maxf(0.0, 1.0 - (l_mask + l_other) / fcount), l_other / fcount, 1.0),
		Color(r_mask / fcount, maxf(0.0, 1.0 - (r_mask + r_other) / fcount), r_other / fcount, 1.0),
		Color(float(both) / maxf(float(either), 1.0), float(either) / fcount, float(both) / fcount, 1.0),
	]
	var mode := _judge(columns)
	if probes == 1 or mode != Settings.AlphaMask.NONE:
		Log.info("alpha probe %d: left %s right %s overlap %s -> %d" % [probes, _fmt(columns[0]), _fmt(columns[1]), _fmt(columns[2]), mode])
	if mode == Settings.AlphaMask.NONE or mode != streak_mode:
		streak = 0
		streak_mode = mode
	if mode == Settings.AlphaMask.NONE:
		return
	streak += 1
	if streak >= CONFIRMATIONS:
		detected.emit(mode)


func _judge(columns: Array[Color]) -> int:
	var left := columns[0]
	var right := columns[1]
	var overlap := columns[2]
	var aspect := player.aspect_ratio()
	if aspect < 1.8 or aspect > 2.2:
		return Settings.AlphaMask.NONE
	if left.b > MAX_OTHER or right.b > MAX_OTHER:
		return Settings.AlphaMask.NONE
	if left.r < MIN_MASK or right.r < MIN_MASK or left.r > MAX_MASK or right.r > MAX_MASK:
		return Settings.AlphaMask.NONE
	if overlap.r < MIN_OVERLAP:
		return Settings.AlphaMask.NONE
	return Settings.AlphaMask.PACKED_CORNERS


func _fmt(c: Color) -> String:
	return "(%.3f %.3f %.3f %.2f)" % [c.r, c.g, c.b, c.a]
