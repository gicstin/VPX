extends Node

const VRFlatGrab := preload("res://scripts/vr_flat_grab.gd")
static var _layer_shader: Shader
const PIXELS_PER_DEGREE := 32.0
const MAX_SIZE := 4096
const MIN_SIZE := 256
const SIZE_BUCKET := 64
const REFRESH_INTERVAL := 0.5
const OUTPUT_FLAT := 1
const OUTPUT_EQUIRECT := 2
const EQUIRECT_RADIUS := 50.0
const EQUIRECT_MAX_VERTICAL := 1.5707
const MAX_CENTRAL_ANGLE := 6.2830

var player: VPXPlayer
var screen: MeshInstance3D
var menu_panel: Node3D
var subtitle_view: Node
var overlays: Array[Node3D] = []
var blocking_overlays: Array[Node3D] = []
var origin: XROrigin3D
var xr_active := false
var force_offscreen := false
var layers: Array[OpenXRCompositionLayer] = []
var viewports: Array[SubViewport] = []
var materials: Array[ShaderMaterial] = []
var config_key := ""
var last_serial := -1
var refresh_timer := 0.0
var dirty := true
var active := false
var unsupported_kinds := {}
var last_span := -1.0
var pending_passes := 0
var _scaled_main_vp := false
var _flat_rot_latched := false
var _latch_path := ""
var _latch_proj := -1


func _ready() -> void:
	process_priority = 10
	if not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	_teardown()
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)


func _on_settings_changed() -> void:
	dirty = true


func _sync_rot_latch() -> void:
	if player != null and (player.current_path != _latch_path or Settings.projection != _latch_proj):
		_latch_path = player.current_path
		_latch_proj = Settings.projection
		_flat_rot_latched = false
	if Settings.projection == Settings.ProjectionMode.FLAT and (absf(Settings.flat_rotation) > 0.001 or (screen != null and screen.get("flat_rotating") == true)):
		_flat_rot_latched = true


func is_active() -> bool:
	return active


func _wanted() -> bool:
	if menu_panel != null and menu_panel.visible:
		return false
	if subtitle_view != null and subtitle_view.has_method("needs_3d_overlay") and bool(subtitle_view.call("needs_3d_overlay")):
		return false
	for node in blocking_overlays:
		if is_instance_valid(node) and node.visible:
			return false
	if not Settings.compositor_layer or (not xr_active and not force_offscreen):
		return false
	if xr_active and unsupported_kinds.get(_kind(), false):
		return false
	if player.is_immersive_visualizer_active():
		return false
	if player.playback == null or player.is_image() or player.current_path.is_empty():
		return false
	var texture := player.get_video_texture()
	return texture != null and texture.get_height() > 0


func _process(delta: float) -> void:
	_sync_rot_latch()
	var wanted := _wanted()
	if not wanted:
		if active:
			_teardown()
		return
	if not active or dirty:
		var sizes := _layer_sizes()
		var eyes := 2 if Settings.stereo != Settings.Stereo.MONO and not Settings.single_eye else 1
		var key := "%s %d %s %s" % [_kind(), eyes, sizes, Settings.background]
		if key != config_key:
			_teardown(false)
			if not _build(eyes, sizes):
				return
			config_key = key
			active = true
			pending_passes = 2
			last_span = clampf(deg_to_rad(_span_degrees()), 0.001, MAX_CENTRAL_ANGLE)
			dirty = false
			last_serial = screen.bound_serial
	_place()
	_sync_main_vp_scale()
	var serial: int = screen.bound_serial
	var need_params := dirty
	if serial != last_serial or dirty:
		last_serial = serial
		dirty = false
		refresh_timer = 0.0
		pending_passes = maxi(pending_passes, 1)
		_sync_materials(need_params)
	if pending_passes > 0:
		pending_passes -= 1
		for viewport in viewports:
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _prune_nodes(list: Array[Node3D]) -> void:
	var write := 0
	for i in list.size():
		if is_instance_valid(list[i]):
			list[write] = list[i]
			write += 1
	list.resize(write)


func set_overlays(nodes: Array) -> void:
	overlays.clear()
	for node in nodes:
		if is_instance_valid(node) and node is Node3D:
			overlays.append(node)


func set_blocking_overlays(nodes: Array) -> void:
	blocking_overlays.clear()
	for node in nodes:
		if is_instance_valid(node) and node is Node3D:
			blocking_overlays.append(node)


func register_overlay(node: Node, blocks_layer := false) -> void:
	_prune_nodes(overlays)
	_prune_nodes(blocking_overlays)
	if not is_instance_valid(node) or not (node is Node3D):
		return
	var node3d := node as Node3D
	if not overlays.has(node3d):
		overlays.append(node3d)
	if blocks_layer and not blocking_overlays.has(node3d):
		blocking_overlays.append(node3d)


var _host_siblings: Array[Node3D] = []
var _host_cached: Node = null


func _refresh_host_siblings() -> void:
	_host_siblings.clear()
	var host := get_parent()
	if host == null:
		return
	var screen_root: Node = screen.get_parent() if screen != null else null
	for child in host.get_children():
		if child is Node3D and child != origin and child != screen and child != screen_root:
			_host_siblings.append(child as Node3D)


func _has_visible_overlay() -> bool:
	if menu_panel != null and menu_panel.visible:
		return true
	if subtitle_view != null and subtitle_view.visible:
		return true
	for node in overlays:
		if is_instance_valid(node) and node.visible:
			return true
	var host := get_parent()
	if host != null:
		if host != _host_cached:
			_host_cached = host
			if not host.child_order_changed.is_connected(_refresh_host_siblings):
				host.child_order_changed.connect(_refresh_host_siblings)
			_refresh_host_siblings()
		for child in _host_siblings:
			if is_instance_valid(child) and child.visible:
				return true
	return false


func _sync_main_vp_scale() -> void:
	var want_low: bool = xr_active and screen != null and bool(screen.get("hidden_by_layer")) and not _has_visible_overlay()
	if want_low == _scaled_main_vp:
		return
	_scaled_main_vp = want_low
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 0.5 if want_low else 1.0


func _sync_materials(sync_params: bool) -> void:
	if materials.is_empty() or screen == null:
		return
	var frame_seed := float(maxi(screen.bound_serial, 0) % 997) * 0.618
	if not sync_params:
		for mat in materials:
			screen.bind_material_now(mat)
			mat.set_shader_parameter("frame_seed", frame_seed)
		return
	var swapped: bool = screen.eyes_swapped()
	var dir_id: bool = screen.is_direction_identity()
	var has_mips := Settings.playback_priority == Settings.PlaybackPriority.SHARP
	var flat_tiles := 1
	var base_w := Settings.flat_screen_width()
	var flat_target := VRFlatGrab.flat_quad_size(base_w, screen.flat_source_aspect(), Settings.flat_rotation)
	var flat_angles := VRFlatGrab.flat_angles(flat_target, base_w)
	var sharpness: float = float(Settings.SHARPNESS_GAINS[clampi(Settings.sharpness_level, 0, Settings.SHARPNESS_GAINS.size() - 1)])
	var deband: Vector2 = Settings.DEBAND_PARAMS[clampi(Settings.deband, 0, Settings.DEBAND_PARAMS.size() - 1)]
	var crop := Settings.crop_rect()
	var media_dim := 1.0 - Settings.visualizer_background_dim if player.is_visualizer_overlay_active() else 1.0
	for mat in materials:
		screen.bind_material_now(mat)
		mat.set_shader_parameter("frame_seed", frame_seed)
		mat.set_shader_parameter("projection", Settings.projection)
		mat.set_shader_parameter("stereo_layout", Settings.stereo)
		mat.set_shader_parameter("swap_eyes", swapped)
		mat.set_shader_parameter("single_eye", Settings.single_eye)
		mat.set_shader_parameter("fisheye_fov", Settings.fisheye_fov)
		mat.set_shader_parameter("brightness", Settings.brightness)
		mat.set_shader_parameter("hdr_exposure", pow(2.0, Settings.hdr_exposure))
		mat.set_shader_parameter("sharpness", sharpness)
		mat.set_shader_parameter("gamma", float(Settings.gamma))
		mat.set_shader_parameter("saturation", float(Settings.saturation))
		mat.set_shader_parameter("background_mode", Settings.background)
		mat.set_shader_parameter("cut_color", Settings.chroma_key_color)
		mat.set_shader_parameter("cut_enabled", Settings.cut_enabled and Settings.background == Settings.Background.CHROMA_KEY)
		mat.set_shader_parameter("cut_invert", Settings.cut_invert)
		mat.set_shader_parameter("cut_similarity", float(Settings.cut_similarity))
		mat.set_shader_parameter("cut_feather", float(Settings.cut_feather))
		mat.set_shader_parameter("edge_fade", float(Settings.edge_fade))
		mat.set_shader_parameter("stereo_depth", float(Settings.stereo_depth))
		mat.set_shader_parameter("stereo_vertical", float(Settings.stereo_vertical))
		mat.set_shader_parameter("picture_zoom", screen.displayed_zoom)
		mat.set_shader_parameter("zoom_forward", screen.zoom_forward)
		mat.set_shader_parameter("flat_repeat", flat_tiles)
		mat.set_shader_parameter("flat_rotation", float(Settings.flat_rotation))
		mat.set_shader_parameter("flat_source_aspect", screen.flat_source_aspect())
		mat.set_shader_parameter("flat_flip_h", Settings.flat_flip_h)
		mat.set_shader_parameter("flat_flip_v", Settings.flat_flip_v)
		mat.set_shader_parameter("photo_pan", Vector2(Settings.photo_pan_x, Settings.photo_pan_y))
		mat.set_shader_parameter("flat_angles", flat_angles)
		mat.set_shader_parameter("alpha_mask", Settings.alpha_mask)
		mat.set_shader_parameter("mask_threshold", float(Settings.mask_threshold))
		mat.set_shader_parameter("mask_trim", float(Settings.mask_trim))
		mat.set_shader_parameter("mask_darken", float(Settings.mask_darken))
		mat.set_shader_parameter("equirect_fov", float(Settings.equirect_fov))
		mat.set_shader_parameter("eye_roll", float(Settings.eye_roll))
		mat.set_shader_parameter("lens_k", Vector2(Settings.lens_k1, Settings.lens_k2))
		mat.set_shader_parameter("crop", crop)
		mat.set_shader_parameter("content_rotation", player.content_rotation)
		mat.set_shader_parameter("cube_padding", player.cube_padding)
		mat.set_shader_parameter("deband", deband)
		mat.set_shader_parameter("menu_dim", screen.menu_dim_value)
		mat.set_shader_parameter("visualizer_media_dim", media_dim)
		mat.set_shader_parameter("has_mipmaps", has_mips)
		mat.set_shader_parameter("direction_identity", dir_id)


func _kind() -> String:
	match Settings.projection:
		Settings.ProjectionMode.FLAT:
			return "cylinder" if screen.curve_inverse_radius() > 0.0001 else "quad"
	return "equirect"


func _span_degrees() -> float:
	match Settings.projection:
		Settings.ProjectionMode.EQUIRECT_180:
			return clampf(Settings.equirect_fov, 90.0, 360.0)
		Settings.ProjectionMode.FISHEYE:
			return clampf(Settings.fisheye_fov, 90.0, 360.0)
	return 360.0


func _source_eye_size() -> Vector2:
	var texture := player.get_video_texture()
	var size := Vector2(texture.get_width(), texture.get_height())
	match Settings.stereo:
		Settings.Stereo.SIDE_BY_SIDE:
			size.x *= 0.5
		Settings.Stereo.OVER_UNDER:
			size.y *= 0.5
	if Settings.alpha_mask == Settings.AlphaMask.STACKED_BELOW:
		size.y *= 0.5
	size.x *= maxf(1.0 - Settings.crop_left - Settings.crop_right, 0.05)
	size.y *= maxf(1.0 - Settings.crop_top - Settings.crop_bottom, 0.05)
	return size


func _layer_sizes() -> Vector2i:
	var source := _source_eye_size()
	if Settings.projection == Settings.ProjectionMode.FLAT:
		_sync_rot_latch()
		var rotating := _flat_rot_latched
		var raw_width := minf(maxf(source.x, source.y) if rotating else source.x, Settings.screen_size * PIXELS_PER_DEGREE)
		var width := ceilf(raw_width / float(SIZE_BUCKET)) * float(SIZE_BUCKET)
		var height := width if rotating else width / maxf(screen.flat_rotated_aspect(), 0.1)
		return _clamp_size(Vector2(width, height))
	var span := _span_degrees()
	var source_density := source.x / span
	match Settings.projection:
		Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP:
			source_density = source.x / 3.0 / 90.0
		Settings.ProjectionMode.EQUIRECT_360:
			source_density = source.x / 360.0
	var density := minf(PIXELS_PER_DEGREE, source_density)
	return _clamp_size(Vector2(span * density, 180.0 * density))


func _clamp_size(size: Vector2) -> Vector2i:
	var scale := minf(1.0, float(MAX_SIZE) / maxf(size.x, size.y))
	return Vector2i(maxi(int(size.x * scale) & ~1, MIN_SIZE), maxi(int(size.y * scale) & ~1, MIN_SIZE))


func _build(eyes: int, size: Vector2i) -> bool:
	var kind := _kind()
	var alpha := Settings.background == Settings.Background.PASSTHROUGH
	var span := clampf(deg_to_rad(_span_degrees()), 0.001, MAX_CENTRAL_ANGLE)
	var angles := Vector4(span, EQUIRECT_MAX_VERTICAL, EQUIRECT_MAX_VERTICAL, 0.0)
	for eye in eyes:
		var viewport := SubViewport.new()
		viewport.size = size
		viewport.disable_3d = true
		viewport.gui_disable_input = true
		viewport.use_hdr_2d = false
		viewport.transparent_bg = alpha
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		viewport.msaa_2d = Viewport.MSAA_DISABLED
		if _layer_shader == null:
			_layer_shader = load("res://shaders/video_layer_2d.gdshader")
		var mat := ShaderMaterial.new()
		mat.shader = _layer_shader
		mat.set_shader_parameter("layer_output", OUTPUT_FLAT if kind != "equirect" else OUTPUT_EQUIRECT)
		mat.set_shader_parameter("layer_eye", (eye + 1) if eyes == 2 else 1)
		mat.set_shader_parameter("layer_angles", angles)
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.material = mat
		viewport.add_child(rect)
		add_child(viewport)
		viewports.append(viewport)
		materials.append(mat)
		if not xr_active:
			continue
		var layer: OpenXRCompositionLayer
		match kind:
			"quad":
				layer = OpenXRCompositionLayerQuad.new()
			"cylinder":
				layer = OpenXRCompositionLayerCylinder.new()
			_:
				layer = OpenXRCompositionLayerEquirect.new()
		layer.layer_viewport = viewport
		layer.sort_order = -1
		layer.enable_hole_punch = true
		layer.alpha_blend = alpha
		layer.eye_visibility = (OpenXRCompositionLayer.EYE_VISIBILITY_LEFT if eye == 0 else OpenXRCompositionLayer.EYE_VISIBILITY_RIGHT) if eyes == 2 else OpenXRCompositionLayer.EYE_VISIBILITY_BOTH
		layer.swapchain_state_min_filter = OpenXRCompositionLayer.FILTER_LINEAR
		layer.swapchain_state_mag_filter = OpenXRCompositionLayer.FILTER_LINEAR
		origin.add_child(layer)
		layers.append(layer)
	var native := xr_active and not layers.is_empty() and layers[0].is_natively_supported()
	if xr_active and not native:
		Log.warn("runtime has no native %s layer, keeping the screen mesh" % kind)
		unsupported_kinds[kind] = true
		_teardown()
		return false
	screen.hidden_by_layer = native
	_sync_screen_visibility()
	_sync_materials(true)
	Log.info("compositor layer %s, %d eye image(s) %dx%d%s" % [kind, eyes, size.x, size.y, "" if native else " (offscreen)"])
	return true


func _teardown(restore_screen := true) -> void:
	if _scaled_main_vp:
		_scaled_main_vp = false
		var vp := get_viewport()
		if vp != null:
			vp.scaling_3d_scale = 1.0
	for layer in layers:
		if not is_instance_valid(layer):
			continue
		layer.visible = false
		if layer.get_parent() != null:
			layer.get_parent().remove_child(layer)
		layer.queue_free()
	for viewport in viewports:
		if not is_instance_valid(viewport):
			continue
		if viewport.get_parent() != null:
			viewport.get_parent().remove_child(viewport)
		viewport.queue_free()
	layers.clear()
	viewports.clear()
	materials.clear()
	config_key = ""
	active = false
	if is_instance_valid(screen):
		screen.hidden_by_layer = false
		if restore_screen:
			_sync_screen_visibility()


func _sync_screen_visibility() -> void:
	if not is_instance_valid(screen) or not screen.is_inside_tree() or not screen.has_method("sync_layer_visibility"):
		return
	var scr_player: Variant = screen.get("player")
	if is_instance_valid(scr_player) and not scr_player.is_image():
		screen.sync_layer_visibility()


func _place() -> void:
	var span := clampf(deg_to_rad(_span_degrees()), 0.001, MAX_CENTRAL_ANGLE)
	if _kind() == "equirect" and not is_equal_approx(span, last_span):
		last_span = span
		var angles := Vector4(span, EQUIRECT_MAX_VERTICAL, EQUIRECT_MAX_VERTICAL, 0.0)
		for mat in materials:
			mat.set_shader_parameter("layer_angles", angles)
		dirty = true
	if layers.is_empty():
		return
	var to_origin := origin.global_transform.affine_inverse()
	var target := Transform3D(screen.global_basis.orthonormalized(), screen.global_position)
	for layer in layers:
		if layer is OpenXRCompositionLayerQuad:
			var quad_mesh := screen.mesh as QuadMesh
			if quad_mesh != null:
				(layer as OpenXRCompositionLayerQuad).quad_size = quad_mesh.size
			layer.transform = to_origin * target
		elif layer is OpenXRCompositionLayerCylinder:
			var cylinder := layer as OpenXRCompositionLayerCylinder
			var bend: float = screen.curve_inverse_radius()
			var radius := 1.0 / maxf(bend, 0.0001)
			var quad_mesh := screen.mesh as QuadMesh
			var width := quad_mesh.size.x if quad_mesh != null else Settings.flat_screen_width()
			var height := quad_mesh.size.y if quad_mesh != null else width * 9.0 / 16.0
			var angle := clampf(width * bend, 0.001, MAX_CENTRAL_ANGLE)
			cylinder.radius = radius
			cylinder.central_angle = angle
			cylinder.aspect_ratio = (radius * angle) / maxf(height, 0.01)
			layer.transform = to_origin * target * Transform3D(Basis.IDENTITY, Vector3(0, 0, radius))
		elif layer is OpenXRCompositionLayerEquirect:
			var equirect := layer as OpenXRCompositionLayerEquirect
			equirect.radius = EQUIRECT_RADIUS
			equirect.central_horizontal_angle = span
			equirect.upper_vertical_angle = EQUIRECT_MAX_VERTICAL
			equirect.lower_vertical_angle = EQUIRECT_MAX_VERTICAL
			layer.transform = to_origin * target


func eye_image(eye: int) -> Image:
	if eye >= viewports.size():
		return null
	return viewports[eye].get_texture().get_image()
