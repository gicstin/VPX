extends MeshInstance3D

const SCREEN_ALPHA_SHADER := preload("res://shaders/screen.gdshader")
const SCREEN_OPAQUE_SHADER := preload("res://shaders/screen_opaque.gdshader")
const ScreenMeshes := preload("res://scripts/screen_meshes.gd")
const ScreenFrameBinder := preload("res://scripts/screen_frame_binder.gd")
const VRFlatGrab := preload("res://scripts/vr_flat_grab.gd")
const SPHERE_RADIUS := 50.0
const SPHERE_SEGMENTS := 32
const SPHERE_RINGS := 16
const CURVE_SEGMENTS := 96
const PICTURE_TILE_PARAMS := [&"tile_y", &"tile_cb", &"tile_cr"]
const PICTURE_CUBE_PARAMS := [&"cube_y", &"cube_cb", &"cube_cr"]
const TRANSFER_SCENE_LINEAR := 3
const EAC_FACES := [
	[Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, Vector2(2, 0)],
	[Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, Vector2(0, 0)],
	[Vector3.UP, Vector3.FORWARD, Vector3.LEFT, Vector2(2, 1)],
	[Vector3.DOWN, Vector3.BACK, Vector3.LEFT, Vector2(0, 1)],
	[Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN, Vector2(1, 0)],
	[Vector3.BACK, Vector3.UP, Vector3.LEFT, Vector2(1, 1)],
]
const CUBE_FACES := [
	[Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, Vector2(0, 0)],
	[Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, Vector2(1, 0)],
	[Vector3.UP, Vector3.RIGHT, Vector3.BACK, Vector2(2, 0)],
	[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, Vector2(0, 1)],
	[Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN, Vector2(1, 1)],
	[Vector3.BACK, Vector3.LEFT, Vector3.DOWN, Vector2(2, 1)],
]

const AUTO_SWAP_PROJECTIONS := [Settings.ProjectionMode.EQUIRECT_180, Settings.ProjectionMode.FISHEYE]
const AUTO_SWAP_HYSTERESIS := 0.26

signal alpha_need_changed

@export var player: VPXPlayer

var refreshes_since_frame := 0
var view_yaw := 0.0
var zoom_forward := Vector3.FORWARD
var displayed_zoom := 1.0
var zoom_snap := true
var view_origin: Node3D
var video_layer: Node
var material := ShaderMaterial.new()
var pick_viewport: SubViewport
var pick_material := ShaderMaterial.new()
var _probe: Node
var probe: Node:
	get:
		if _probe == null:
			_probe = load("res://scripts/content_format_probe.gd").attach(self, player)
		return _probe
var bound_playback: FFmpegVideoStreamPlayback
var bound_serial := -1
var last_frame_time := -1.0
var last_seek_serial := 0
var bound_image: VPXPanorama
var geometry_key := ""
var glow_materials: Array[ShaderMaterial] = []
var _glow_owners := {}
var _binder := ScreenFrameBinder.new()
var _last_needs_alpha := true
var hidden_by_layer := false
var auto_swapped := false
var flat_desktop := false
var flat_rotating := false
var menu_dim_value := 1.0
var media_dim_value := -1.0


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.shader = SCREEN_OPAQUE_SHADER
	displayed_zoom = Settings.picture_zoom
	Settings.changed.connect(refresh)
	Settings.zoom_changed.connect(_on_zoom_changed)
	Settings.screen_size_changed.connect(apply_angles)
	player.opened.connect(func(_path: String) -> void:
		displayed_zoom = Settings.picture_zoom
		zoom_snap = true
		_unbind_image()
		_unbind_video()
		last_frame_time = -1.0
		player.shown_period_msec = 0.0
		player.shown_last_msec = 0
		refresh())
	RenderingServer.frame_pre_draw.connect(_on_frame_pre_draw)
	refresh()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_on_frame_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_frame_pre_draw)


func _on_frame_pre_draw() -> void:
	if player == null:
		return
	if player.is_image():
		visible = true
		if bound_image != player.image:
			_bind_image(player.image, player.image_info)
		return
	var playback := player.playback
	if playback == null:
		return
	var serial: int = playback.get_frame_serial()
	if playback == bound_playback and serial == bound_serial:
		return
	var texture := player.get_video_texture()
	if texture == null or texture.get_height() <= 0:
		return
	_sync_video_frame(playback, serial, false)


func _sync_video_frame(playback: FFmpegVideoStreamPlayback, serial: int, track_cadence: bool) -> void:
	if track_cadence and playback == bound_playback and not player.paused:
		Log.note_cadence(refreshes_since_frame)
	refreshes_since_frame = 0
	var current_set: int = playback.get_current_set()
	_bind_frame(playback, current_set)
	_track_video_frame(playback, playback.get_frame_time_msec(_binder.bound_set))
	bound_playback = playback
	bound_serial = serial
	material.set_shader_parameter("frame_seed", float(bound_serial % 997) * 0.618)
	if _geometry_key() != geometry_key:
		refresh()


func _process(delta: float) -> void:
	var media_dim := 1.0 - Settings.visualizer_background_dim if player.is_visualizer_overlay_active() else 1.0
	if media_dim != media_dim_value:
		media_dim_value = media_dim
		material.set_shader_parameter("visualizer_media_dim", media_dim)
		_mark_layer_dirty()
	_update_zoom(delta)
	if Settings.projection != Settings.ProjectionMode.FLAT and is_instance_valid(view_origin):
		global_position = view_origin.global_position
	if player.is_image():
		visible = true
		if bound_image != player.image:
			_bind_image(player.image, player.image_info)
		if player.probe_wanted or _probe != null:
			probe.tick(delta, bound_image != null)
		return
	if bound_image != null and _unbind_image():
		refresh()
	var has_video := sync_layer_visibility()
	if not has_video:
		if bound_playback != null:
			_unbind_video()
		return
	var playback := player.playback
	var serial: int = playback.get_frame_serial()
	refreshes_since_frame += 1
	if playback != bound_playback or serial != bound_serial:
		_sync_video_frame(playback, serial, true)
	probe.tick(delta, bound_serial >= 0)


func _unbind_image() -> bool:
	if bound_image == null:
		return false
	bound_image = null
	material.set_shader_parameter("picture_source", 0)
	for param in PICTURE_TILE_PARAMS + PICTURE_CUBE_PARAMS:
		material.set_shader_parameter(param, null)
	if _probe != null and _probe.has_method("_clear_live_textures"):
		_probe._clear_live_textures()
	return true


func sync_layer_visibility() -> bool:
	var playback := player.playback
	var texture := player.get_video_texture()
	var has_video := playback != null and texture != null and texture.get_height() > 0
	var immersive_music := player.is_immersive_visualizer_active() and not player.is_visualizer_overlay_active()
	var next_visible := has_video and not hidden_by_layer and not immersive_music and not player.is_music_mode()
	if next_visible != visible:
		visible = next_visible
		alpha_need_changed.emit()
	return has_video


func register_glow_material(target: ShaderMaterial, owner: Node = null) -> void:
	if target == null:
		return
	if target not in glow_materials:
		glow_materials.append(target)
	if owner != null:
		var prev_owner: Variant = _glow_owners.get(target)
		_glow_owners[target] = owner
		if prev_owner != owner and owner.has_signal("visibility_changed"):
			owner.visibility_changed.connect(func() -> void:
				if is_instance_valid(owner) and _glow_owners.get(target) == owner and bool(owner.get("visible")):
					bind_material_now(target))


func _mark_layer_dirty() -> void:
	if video_layer != null:
		video_layer.set("dirty", true)


func needs_alpha() -> bool:
	if Settings.background in [Settings.Background.CINEMA, Settings.Background.PANORAMA]:
		return Settings.projection == Settings.ProjectionMode.FLAT
	if Settings.background != Settings.Background.PASSTHROUGH:
		return false
	if Settings.projection in [Settings.ProjectionMode.EQUIRECT_360, Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP]:
		return (not player.is_image() and Settings.alpha_mask != Settings.AlphaMask.NONE) or _binder.has_alpha
	return true


func is_direction_identity() -> bool:
	return is_equal_approx(displayed_zoom, 1.0) and absf(Settings.eye_roll) <= 0.0001 and absf(Settings.stereo_depth) <= 0.0001 and absf(Settings.stereo_vertical) <= 0.0001 and player.content_rotation.is_equal_approx(Basis.IDENTITY)


func _geometry_key() -> String:
	if Settings.projection != Settings.ProjectionMode.FLAT:
		return "sphere"
	return "flat %d %.5f %s %d" % [Settings.stereo, player.content_aspect(), Settings.screen_curve > 0.001, _flat_tiles()]


func flat_source_aspect() -> float:
	var aspect := player.content_aspect()
	if Settings.stereo == Settings.Stereo.SIDE_BY_SIDE:
		aspect *= 0.5
	elif Settings.stereo == Settings.Stereo.OVER_UNDER:
		aspect *= 2.0
	return maxf(aspect, 0.05)


func flat_rotated_aspect() -> float:
	var src := flat_source_aspect()
	if absf(Settings.flat_rotation) <= 0.001:
		return src
	var theta := deg_to_rad(Settings.flat_rotation)
	var c := absf(cos(theta))
	var s := absf(sin(theta))
	return (src * c + s) / maxf(src * s + c, 0.05)


func _flat_tiles() -> int:
	return Settings.flat_image_tiles() if player.is_image() else 1


func _sync_shader() -> bool:
	var want_alpha := needs_alpha()
	var target_shader := SCREEN_ALPHA_SHADER if want_alpha else SCREEN_OPAQUE_SHADER
	var swapped := material.shader != target_shader
	if swapped:
		material.shader = target_shader
		_binder.invalidate(material)
	if want_alpha != _last_needs_alpha:
		_last_needs_alpha = want_alpha
		alpha_need_changed.emit()
	return swapped


func refresh() -> void:
	var key := _geometry_key()
	if key != geometry_key or mesh == null:
		geometry_key = key
		if key == "sphere":
			mesh = ScreenMeshes.sphere_mesh(SPHERE_RADIUS, SPHERE_SEGMENTS, SPHERE_RINGS)
		else:
			mesh = ScreenMeshes.flat_mesh(Settings.flat_screen_width(), flat_rotated_aspect(), _flat_tiles(), Settings.screen_curve > 0.001, CURVE_SEGMENTS)
	apply_angles()
	var shader_swapped := _sync_shader()
	mesh.surface_set_material(0, material)
	material.render_priority = -16
	material.set_shader_parameter("projection", Settings.projection)
	material.set_shader_parameter("stereo_layout", Settings.stereo)
	if Settings.stereo == Settings.Stereo.MONO or Settings.projection not in AUTO_SWAP_PROJECTIONS:
		auto_swapped = false
	material.set_shader_parameter("swap_eyes", eyes_swapped())
	material.set_shader_parameter("single_eye", Settings.single_eye)
	material.set_shader_parameter("fisheye_fov", Settings.fisheye_fov)
	material.set_shader_parameter("brightness", Settings.brightness)
	material.set_shader_parameter("hdr_exposure", pow(2.0, Settings.hdr_exposure))
	material.set_shader_parameter("sharpness", Settings.SHARPNESS_GAINS[clampi(Settings.sharpness_level, 0, Settings.SHARPNESS_GAINS.size() - 1)])
	material.set_shader_parameter("gamma", float(Settings.gamma))
	material.set_shader_parameter("saturation", float(Settings.saturation))
	material.set_shader_parameter("background_mode", Settings.background)
	material.set_shader_parameter("cut_color", Settings.chroma_key_color)
	material.set_shader_parameter("cut_enabled", Settings.cut_enabled and Settings.background == Settings.Background.CHROMA_KEY)
	material.set_shader_parameter("cut_invert", Settings.cut_invert)
	material.set_shader_parameter("cut_similarity", float(Settings.cut_similarity))
	material.set_shader_parameter("cut_feather", float(Settings.cut_feather))
	material.set_shader_parameter("edge_fade", 0.0 if flat_desktop or _flat_tiles() > 1 else float(Settings.edge_fade))
	material.set_shader_parameter("stereo_depth", float(Settings.stereo_depth))
	material.set_shader_parameter("stereo_vertical", float(Settings.stereo_vertical))
	material.set_shader_parameter("picture_zoom", displayed_zoom)
	var tiles := _flat_tiles()
	Settings.pan_tiled = tiles > 1
	Settings.clamp_photo_pan(Settings.pan_tiled)
	material.set_shader_parameter("flat_repeat", tiles)
	material.set_shader_parameter("flat_rotation", float(Settings.flat_rotation))
	material.set_shader_parameter("flat_source_aspect", flat_source_aspect())
	material.set_shader_parameter("flat_flip_h", Settings.flat_flip_h)
	material.set_shader_parameter("flat_flip_v", Settings.flat_flip_v)
	material.set_shader_parameter("photo_pan", Vector2(Settings.photo_pan_x, Settings.photo_pan_y))
	material.set_shader_parameter("alpha_mask", Settings.AlphaMask.NONE if player.is_image() else Settings.alpha_mask)
	material.set_shader_parameter("mask_threshold", float(Settings.mask_threshold))
	material.set_shader_parameter("mask_trim", float(Settings.mask_trim))
	material.set_shader_parameter("mask_darken", float(Settings.mask_darken))
	material.set_shader_parameter("equirect_fov", float(Settings.equirect_fov))
	material.set_shader_parameter("eye_roll", float(Settings.eye_roll))
	material.set_shader_parameter("lens_k", Vector2(Settings.lens_k1, Settings.lens_k2))
	material.set_shader_parameter("crop", Settings.crop_rect())
	material.set_shader_parameter("content_rotation", player.content_rotation)
	material.set_shader_parameter("cube_padding", player.cube_padding)
	material.set_shader_parameter("deband", Settings.DEBAND_PARAMS[clampi(Settings.deband, 0, Settings.DEBAND_PARAMS.size() - 1)])
	material.set_shader_parameter("menu_dim", menu_dim_value)
	material.set_shader_parameter("has_mipmaps", player.is_image() or Settings.playback_priority == Settings.PlaybackPriority.SHARP)
	material.set_shader_parameter("direction_identity", is_direction_identity())
	if shader_swapped and bound_playback != null:
		bind_material_now(material)
	_mark_layer_dirty()


func set_menu_dim(amount: float) -> void:
	if is_equal_approx(menu_dim_value, amount):
		return
	menu_dim_value = amount
	material.set_shader_parameter("menu_dim", amount)
	_mark_layer_dirty()


func eyes_swapped() -> bool:
	return Settings.swap_eyes != auto_swapped


func update_auto_swap(head: Basis) -> void:
	var swapped := auto_swapped
	if Settings.stereo == Settings.Stereo.MONO or Settings.projection not in AUTO_SWAP_PROJECTIONS:
		swapped = false
	else:
		var alignment := global_basis.orthonormalized().x.dot(head.orthonormalized().x)
		if alignment < -AUTO_SWAP_HYSTERESIS:
			swapped = true
		elif alignment > AUTO_SWAP_HYSTERESIS:
			swapped = false
	if swapped == auto_swapped:
		return
	auto_swapped = swapped
	Log.info("auto eye swap %s" % ("on" if swapped else "off"))
	material.set_shader_parameter("swap_eyes", eyes_swapped())
	_mark_layer_dirty()


func set_view_yaw(yaw: float) -> void:
	if is_equal_approx(yaw, view_yaw):
		return
	view_yaw = yaw
	_place()


func _place() -> void:
	var view_basis := Basis(Vector3.UP, view_yaw)
	var rotation_basis := view_basis * Basis.from_euler(Vector3(deg_to_rad(Settings.angle_pitch), deg_to_rad(Settings.angle_yaw), deg_to_rad(Settings.angle_roll)))
	basis = rotation_basis
	position = (rotation_basis * Vector3(0, 0, -Settings.SCREEN_DISTANCE) + (Vector3.ZERO if flat_desktop else view_basis * Vector3(Settings.flat_offset_x, Settings.flat_offset_y, Settings.flat_offset_z))) if Settings.projection == Settings.ProjectionMode.FLAT else (get_parent().to_local(view_origin.global_position) if is_instance_valid(view_origin) else Vector3.ZERO)


func _update_flat_quad() -> void:
	var quad := mesh as QuadMesh
	if quad == null:
		return
	var base_w := Settings.flat_screen_width() * float(_flat_tiles())
	var target := VRFlatGrab.flat_quad_size(base_w, flat_source_aspect(), Settings.flat_rotation)
	if not quad.size.is_equal_approx(target):
		quad.size = target
	var bend := curve_inverse_radius()
	material.set_shader_parameter("flat_curve", bend)
	if base_w > 0.0:
		material.set_shader_parameter("flat_angles", VRFlatGrab.flat_angles(target, base_w))
	var depth := (1.0 - cos(minf(target.x * 0.5 * bend, PI))) / bend if bend > 0.0 else 0.0
	quad.custom_aabb = AABB(Vector3(-target.x * 0.5, -target.y * 0.5, 0.0), Vector3(target.x, target.y, maxf(depth, 0.01)))


func apply_flat_rotation() -> void:
	if Settings.projection != Settings.ProjectionMode.FLAT:
		return
	_update_flat_quad()
	material.set_shader_parameter("flat_rotation", float(Settings.flat_rotation))
	if _sync_shader() and bound_playback != null:
		bind_material_now(material)
	_mark_layer_dirty()


func apply_angles() -> void:
	_place()
	if Settings.projection == Settings.ProjectionMode.FLAT:
		_update_flat_quad()
	else:
		material.set_shader_parameter("flat_curve", 0.0)


func curve_inverse_radius() -> float:
	return Settings.screen_curve / Settings.SCREEN_DISTANCE if Settings.projection == Settings.ProjectionMode.FLAT and not flat_desktop and _flat_tiles() == 1 else 0.0


func _unbind_video() -> void:
	bound_playback = null
	bound_serial = -1
	var mats: Array[ShaderMaterial] = [material, pick_material]
	if _probe != null: mats.append(_probe.material)
	_binder.reset(mats + glow_materials)


func bind_material_now(target: ShaderMaterial) -> bool:
	return _binder.bind_material_now(target, player, bound_playback)


func _bind_frame(playback: FFmpegVideoStreamPlayback, current: int) -> void:
	if _binder.bind_frame(playback, bound_playback, current, player, material, _probe.material if _probe != null else null, glow_materials, _glow_owners):
		if _sync_shader():
			_binder.bind_material_now(material, player, playback)


func _bind_image(image: VPXPanorama, info: Dictionary) -> void:
	bound_image = image
	_unbind_video()
	var cube: bool = info["layout"] == VPXPanorama.LAYOUT_CUBE
	var luma: Dictionary = info["planes"][0]
	material.set_shader_parameter("picture_source", 2 if cube else 1)
	for plane in 3:
		material.set_shader_parameter((PICTURE_CUBE_PARAMS if cube else PICTURE_TILE_PARAMS)[plane], image.get_plane(plane))
		material.set_shader_parameter((PICTURE_TILE_PARAMS if cube else PICTURE_CUBE_PARAMS)[plane], null)
	material.set_shader_parameter("tile_geometry", Vector4(luma["width"], luma["core"], luma["gutter"], luma["tile_width"]))
	material.set_shader_parameter("tile_count", int(info["tiles"]))
	material.set_shader_parameter("picture_size", Vector2(luma["width"], luma["height"]))
	material.set_shader_parameter("rgb_planes", bool(info["rgb"]))
	material.set_shader_parameter("color_matrix", 0)
	material.set_shader_parameter("full_range", true)
	material.set_shader_parameter("transfer_function", int(info.get("transfer_function", TRANSFER_SCENE_LINEAR if info.get("hdr", false) else 0)))
	material.set_shader_parameter("wide_gamut", bool(info.get("wide_gamut", false)))
	refresh()


func _track_video_frame(playback: FFmpegVideoStreamPlayback, frame_time: float) -> void:
	if last_seek_serial != Log.seek_serial:
		last_seek_serial = Log.seek_serial
		last_frame_time = -1.0
	if bound_playback == playback and bound_serial >= 0:
		Log.note_video_frame()
		player.note_shown_frame()
		var period := 1000.0 / maxf(player.playback_fps(), 1.0)
		if last_frame_time >= 0.0 and frame_time > last_frame_time + period * 1.5 and frame_time - last_frame_time < 1000.0:
			Log.video_drops += int(round((frame_time - last_frame_time) / period)) - 1
	last_frame_time = frame_time


func _make_picker() -> void:
	pick_material.shader = load("res://shaders/pick.gdshader")
	pick_viewport = SubViewport.new()
	pick_viewport.size = Vector2i(2, 2)
	pick_viewport.disable_3d = true
	pick_viewport.gui_disable_input = true
	pick_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = pick_material
	pick_viewport.add_child(rect)
	add_child(pick_viewport)


func hit_from_ray(world_origin: Vector3, world_dir: Vector3) -> Dictionary:
	if mesh == null:
		return {"ok": false}
	var origin := to_local(world_origin)
	var tip := to_local(world_origin + world_dir.normalized() * 200.0)
	var direction := tip - origin
	var local := Vector3.ZERO
	var view_uv := Vector2.ZERO
	if Settings.projection == Settings.ProjectionMode.FLAT:
		var size := Vector2(Settings.flat_screen_width(), Settings.flat_screen_width() * 9.0 / 16.0)
		if mesh is QuadMesh:
			size = (mesh as QuadMesh).size
		var bend := curve_inverse_radius()
		if bend > 0.0:
			var radius := 1.0 / bend
			var flat_origin := Vector2(origin.x, origin.z - radius)
			var flat_direction := Vector2(direction.x, direction.z)
			var a := flat_direction.length_squared()
			if a < 1e-8:
				return {"ok": false}
			var b := flat_origin.dot(flat_direction)
			var disc := b * b - a * (flat_origin.length_squared() - radius * radius)
			if disc < 0.0:
				return {"ok": false}
			var t := (-b + sqrt(disc)) / a
			if t < 0.0 or t > 1.0:
				return {"ok": false}
			local = origin + direction * t
			var arc := atan2(local.x, radius - local.z) * radius
			view_uv = Vector2(arc / size.x + 0.5, (size.y * 0.5 - local.y) / size.y)
		else:
			if absf(direction.z) < 0.0001:
				return {"ok": false}
			var t := -origin.z / direction.z
			if t < 0.0 or t > 1.0:
				return {"ok": false}
			local = origin + direction * t
			view_uv = Vector2((local.x + size.x * 0.5) / size.x, (size.y * 0.5 - local.y) / size.y)
		view_uv = Vector2(0.5, 0.5) + (view_uv - Vector2(0.5, 0.5)) * float(_flat_tiles()) / maxf(displayed_zoom, 0.01) + Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
		if Settings.flat_flip_h:
			view_uv.x = 1.0 - view_uv.x
		if Settings.flat_flip_v:
			view_uv.y = 1.0 - view_uv.y
		if absf(Settings.flat_rotation) > 0.001:
			var theta := deg_to_rad(Settings.flat_rotation)
			var c := cos(theta)
			var s := sin(theta)
			var src_a := flat_source_aspect()
			var w_rot := src_a * absf(c) + absf(s)
			var h_rot := src_a * absf(s) + absf(c)
			var q := (view_uv - Vector2(0.5, 0.5)) * Vector2(w_rot, h_rot)
			var src := Vector2(q.x * c + q.y * s, -q.x * s + q.y * c)
			view_uv = Vector2(0.5 + src.x / src_a, 0.5 + src.y)
		if _flat_tiles() > 1:
			view_uv = Vector2(fposmod(view_uv.x, 1.0), fposmod(view_uv.y, 1.0))
	else:
		var d := direction.normalized()
		var b := origin.dot(d)
		var disc := b * b - origin.dot(origin) + SPHERE_RADIUS * SPHERE_RADIUS
		if disc < 0.0:
			return {"ok": false}
		var t := -b + sqrt(disc)
		if t < 0.0:
			return {"ok": false}
		local = origin + d * t
		view_uv = _project_direction(player.content_rotation * zoom_direction(d))
	if view_uv.x < 0.0 or view_uv.x > 1.0 or view_uv.y < 0.0 or view_uv.y > 1.0:
		return {"ok": false}
	return {"ok": true, "point": to_global(local), "uv": _packed_uv(view_uv)}


func sample_color(packed_uv: Vector2) -> Color:
	if player.playback == null or bound_serial < 0:
		return Color.BLACK
	if pick_viewport == null:
		_make_picker()
	bind_material_now(pick_material)
	pick_material.set_shader_parameter("sample_uv", packed_uv)
	pick_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(pick_viewport):
		return Color.BLACK
	var image := pick_viewport.get_texture().get_image()
	if image == null:
		return Color.BLACK
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image.get_pixel(0, 0)


func _project_direction(d: Vector3) -> Vector2:
	match Settings.projection:
		Settings.ProjectionMode.EQUIRECT_360:
			return _equirect(d)
		Settings.ProjectionMode.EQUIRECT_180:
			var e := _equirect(d)
			return Vector2(0.5 + (e.x - 0.5) * 360.0 / maxf(Settings.equirect_fov, 1.0), e.y)
		Settings.ProjectionMode.FISHEYE:
			var theta := acos(clampf(-d.z, -1.0, 1.0))
			var x := theta / maxf(deg_to_rad(Settings.fisheye_fov) * 0.5, 0.0001)
			var shaped := x * (1.0 + Settings.lens_k1 * x * x + Settings.lens_k2 * x * x * x * x)
			var r := 0.5 * shaped / maxf(1.0 + Settings.lens_k1 + Settings.lens_k2, 0.05)
			var phi := atan2(d.y, d.x)
			return Vector2(0.5 + r * cos(phi), 0.5 - r * sin(phi))
		Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP:
			return cube_uv(d, Settings.projection == Settings.ProjectionMode.EAC, player.cube_padding)
		_:
			return Vector2(0.5, 0.5)


static func cube_uv(d: Vector3, eac: bool, padding: float) -> Vector2:
	var a := d.abs()
	var face := 0
	if a.x >= a.y and a.x >= a.z:
		face = 0 if d.x > 0.0 else 1
	elif a.y >= a.z:
		face = 2 if d.y > 0.0 else 3
	else:
		face = 4 if d.z < 0.0 else 5
	var frames := EAC_FACES if eac else CUBE_FACES
	var entry: Array = frames[face]
	var n: Vector3 = entry[0]
	var depth := maxf(d.dot(n), 1e-5)
	var st := Vector2(d.dot(entry[1]), d.dot(entry[2])) / depth
	if eac:
		st = Vector2(atan(st.x), atan(st.y)) * (4.0 / PI)
	var local := (st * 0.5 + Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2.ONE)
	local = Vector2(padding, padding) + local * (1.0 - 2.0 * padding)
	return (entry[3] + local) / Vector2(3.0, 2.0)


func _equirect(d: Vector3) -> Vector2:
	return Vector2(0.5 + atan2(d.x, -d.z) / TAU, 0.5 - asin(clampf(d.y, -1.0, 1.0)) / PI)


func _packed_uv(uv: Vector2) -> Vector2:
	var right := eyes_swapped()
	var crop := Settings.crop_rect()
	var packed := Vector2(crop.x, crop.y) + uv * (Vector2.ONE - Vector2(crop.x, crop.y) - Vector2(crop.z, crop.w))
	uv = packed
	match Settings.stereo:
		Settings.Stereo.SIDE_BY_SIDE:
			packed = Vector2(uv.x * 0.5 + (0.5 if right else 0.0), uv.y)
		Settings.Stereo.OVER_UNDER:
			packed = Vector2(uv.x, uv.y * 0.5 + (0.5 if right else 0.0))
	if Settings.alpha_mask == Settings.AlphaMask.STACKED_BELOW:
		packed.y *= 0.5
	return packed


func _on_zoom_changed(snap: bool) -> void:
	if snap:
		displayed_zoom = Settings.picture_zoom
		if zoom_snap and not is_equal_approx(displayed_zoom, 1.0) and is_instance_valid(view_origin):
			update_zoom_direction(view_origin.global_basis, 0.0, true)
		material.set_shader_parameter("picture_zoom", displayed_zoom)
		material.set_shader_parameter("direction_identity", is_direction_identity())
		if _geometry_key() != geometry_key:
			refresh()
		else:
			_mark_layer_dirty()


func _update_zoom(delta: float) -> void:
	if is_equal_approx(displayed_zoom, Settings.picture_zoom):
		return
	displayed_zoom = exp(lerpf(log(displayed_zoom), log(Settings.picture_zoom), 1.0 - exp(-delta * 24.0)))
	if absf(displayed_zoom - Settings.picture_zoom) < 0.0001:
		displayed_zoom = Settings.picture_zoom
	if zoom_snap and not is_equal_approx(displayed_zoom, 1.0) and is_instance_valid(view_origin):
		update_zoom_direction(view_origin.global_basis, 0.0, true)
	material.set_shader_parameter("picture_zoom", displayed_zoom)
	material.set_shader_parameter("direction_identity", is_direction_identity())
	if _geometry_key() != geometry_key:
		refresh()
	else:
		_mark_layer_dirty()


func update_zoom_direction(head: Basis, _delta := 0.0, stabilize := false) -> void:
	var proj := Settings.projection
	var spherical_360 := proj == Settings.ProjectionMode.EQUIRECT_360 or proj == Settings.ProjectionMode.EAC or proj == Settings.ProjectionMode.CUBEMAP
	if not spherical_360 or (is_equal_approx(displayed_zoom, 1.0) and is_equal_approx(Settings.picture_zoom, 1.0)):
		zoom_snap = true
		return
	if stabilize and not zoom_snap:
		return
	var direction := (global_basis.inverse() * -head.z).normalized()
	zoom_snap = false
	if zoom_forward.is_equal_approx(direction):
		return
	zoom_forward = direction
	material.set_shader_parameter("zoom_forward", zoom_forward)
	_mark_layer_dirty()


func preserve_world_zoom(previous_basis: Basis) -> void:
	if is_equal_approx(displayed_zoom, 1.0) and is_equal_approx(Settings.picture_zoom, 1.0):
		return
	if Settings.projection not in [Settings.ProjectionMode.EQUIRECT_360, Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP]:
		return
	var current := global_basis.orthonormalized()
	if previous_basis.is_equal_approx(current):
		return
	var next := (current.inverse() * (previous_basis * zoom_forward)).normalized()
	if zoom_forward.is_equal_approx(next):
		return
	zoom_forward = next
	material.set_shader_parameter("zoom_forward", zoom_forward)
	_mark_layer_dirty()


func zoom_direction(direction: Vector3) -> Vector3:
	var center := zoom_forward if Settings.projection in [Settings.ProjectionMode.EQUIRECT_360, Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP] else Vector3.FORWARD
	var cosine := clampf(direction.dot(center), -1.0, 1.0)
	var zoom := maxf(displayed_zoom, 0.01)
	var denominator := maxf(zoom * zoom * (1.0 + cosine) + 1.0 - cosine, 0.00001)
	return center * ((zoom * zoom * (1.0 + cosine) - 1.0 + cosine) / denominator) + (direction - center * cosine) * (2.0 * zoom / denominator)
