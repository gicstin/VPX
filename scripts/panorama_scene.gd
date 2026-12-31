class_name PanoramaScene
extends MeshInstance3D

signal status_changed

const SPHERE_RADIUS := 45.0
const SPHERE_SEGMENTS := 24
const SPHERE_RINGS := 12
const TRANSFER_SCENE_LINEAR := 3
const PICTURE_TILE_PARAMS := [&"tile_y", &"tile_cb", &"tile_cr"]
const PICTURE_CUBE_PARAMS := [&"cube_y", &"cube_cb", &"cube_cr"]
const PanoramaFiles := preload("res://scripts/panorama_files.gd")

var screen: MeshInstance3D
var anchor: Node3D
var view_origin: Node3D
var resonance: Node3D
var scene_material := ShaderMaterial.new()

var loaded_path := ""
var loading_path := ""
var _failed_path := ""
var status_text := ""
var is_hdr := false
var image: VPXPanorama
var loader: VPXPanorama
var discarded_loaders: Array[VPXPanorama] = []
var image_info := {}
var _anchor_yaw := 0.0
var _anchor_synced := false
var _last_yaw := NAN
var _visual_ready := false


func _ensure_visual() -> void:
	if _visual_ready:
		return
	_visual_ready = true
	var sphere := SphereMesh.new()
	sphere.radius = SPHERE_RADIUS
	sphere.height = SPHERE_RADIUS * 2.0
	sphere.radial_segments = SPHERE_SEGMENTS
	sphere.rings = SPHERE_RINGS
	mesh = sphere
	scene_material.shader = load("res://shaders/panorama_scene.gdshader")
	scene_material.render_priority = -8
	material_override = scene_material
	scene_material.set_shader_parameter("scene_brightness", float(Settings.scene_panorama_brightness))
	scene_material.set_shader_parameter("hdr_exposure", pow(2.0, float(Settings.scene_panorama_exposure)))


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_process(false)
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed()


func _exit_tree() -> void:
	_clear_loaded()
	for old in discarded_loaders:
		old.abort()
	discarded_loaders.clear()


func sync_anchor(basis: Variant = null) -> void:
	var source: Basis
	if basis is Basis:
		source = basis
	elif is_instance_valid(anchor):
		source = anchor.global_basis
	else:
		return
	var forward := -source.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		_anchor_yaw = atan2(forward.x, -forward.z)
	_anchor_synced = true


func _process(_delta: float) -> void:
	_prune_discarded()
	_poll_loader()
	var screen_active: bool = screen != null and (screen.visible or bool(screen.get("hidden_by_layer")))
	visible = (resonance == null or not resonance.active) and Settings.background == Settings.Background.PANORAMA and (Settings.projection == Settings.ProjectionMode.FLAT or not screen_active)
	if not visible:
		if Settings.background != Settings.Background.PANORAMA and loader == null and discarded_loaders.is_empty():
			set_process(false)
		return
	_ensure_visual()
	if is_instance_valid(view_origin):
		global_position = view_origin.global_position
	if not _anchor_synced and is_instance_valid(anchor):
		sync_anchor()
	var yaw := deg_to_rad(Settings.scene_panorama_yaw) + _anchor_yaw
	if is_nan(_last_yaw) or absf(yaw - _last_yaw) > 0.0001:
		_last_yaw = yaw
		scene_material.set_shader_parameter("scene_yaw", yaw)


func _on_settings_changed() -> void:
	if _visual_ready:
		scene_material.set_shader_parameter("scene_brightness", float(Settings.scene_panorama_brightness))
		scene_material.set_shader_parameter("hdr_exposure", pow(2.0, float(Settings.scene_panorama_exposure)))
	var path := Settings.scene_panorama_path.strip_edges()
	if path != _failed_path:
		_failed_path = ""
	if Settings.background != Settings.Background.PANORAMA:
		_failed_path = ""
		_discard_loader()
		if path != loaded_path:
			_clear_loaded()
		visible = false
		if discarded_loaders.is_empty():
			set_process(false)
		return
	_ensure_visual()
	set_process(true)
	if path.is_empty():
		_clear_loaded()
		_set_status("")
		return
	if path == loaded_path or path == loading_path or path == _failed_path:
		return
	_start_load(path)


func _start_load(path: String) -> void:
	_discard_loader()
	if not PanoramaFiles.is_image(path):
		_clear_loaded()
		_failed_path = path
		_set_status("Unsupported image format")
		return
	if not FileAccess.file_exists(path):
		_clear_loaded()
		_failed_path = path
		_set_status("File not found")
		return
	var faces := PanoramaFiles.cube_faces(path)
	var use_cube := faces.size() == PanoramaFiles.CUBE_ORDER.size()
	var sources: PackedStringArray
	if use_cube:
		sources = faces
	else:
		var equirect := PanoramaFiles.equirect_for(path)
		sources = PackedStringArray([equirect if not equirect.is_empty() else path])
	var next_loader := VPXPanorama.new()
	if next_loader.start(sources, VPXPanorama.LAYOUT_CUBE if use_cube else VPXPanorama.LAYOUT_TILED, true) != OK:
		_clear_loaded()
		_failed_path = path
		_set_status("Could not load scene image")
		return
	loader = next_loader
	loading_path = path
	var first_ext := sources[0].get_extension().to_lower()
	is_hdr = first_ext in PanoramaFiles.HDR_EXTENSIONS or (first_ext == "jxl" and bool(MediaInfo.cached(sources[0]).get("hdr", false)))
	_set_status("Loading…")


func _poll_loader() -> void:
	if loader == null:
		return
	var status := loader.poll()
	if status == VPXPanorama.STATUS_LOADING:
		return
	var finished := loader
	var path := loading_path
	loader = null
	loading_path = ""
	if status == VPXPanorama.STATUS_FAILED:
		var reason := finished.get_error()
		Log.warn("panorama scene %s failed: %s" % [path, reason])
		_clear_loaded()
		if Settings.background == Settings.Background.PANORAMA and path == Settings.scene_panorama_path.strip_edges():
			_failed_path = path
		_set_status("Failed to load" if reason.is_empty() else reason)
		return
	if Settings.background != Settings.Background.PANORAMA or path != Settings.scene_panorama_path.strip_edges():
		return
	image = finished
	loaded_path = path
	image_info = finished.get_info()
	is_hdr = bool(image_info.get("hdr", false)) or path.get_extension().to_lower() in PanoramaFiles.HDR_EXTENSIONS
	_bind_image(image, image_info)
	_set_status(path.get_file())


func _bind_image(panorama: VPXPanorama, info: Dictionary) -> void:
	_ensure_visual()
	var cube: bool = info["layout"] == VPXPanorama.LAYOUT_CUBE
	var luma: Dictionary = info["planes"][0]
	scene_material.set_shader_parameter("picture_source", 2 if cube else 1)
	for plane in 3:
		scene_material.set_shader_parameter((PICTURE_CUBE_PARAMS if cube else PICTURE_TILE_PARAMS)[plane], panorama.get_plane(plane))
		scene_material.set_shader_parameter((PICTURE_TILE_PARAMS if cube else PICTURE_CUBE_PARAMS)[plane], null)
	scene_material.set_shader_parameter("tile_geometry", Vector4(luma["width"], luma["core"], luma["gutter"], luma["tile_width"]))
	scene_material.set_shader_parameter("tile_count", int(info["tiles"]))
	scene_material.set_shader_parameter("picture_size", Vector2(luma["width"], luma["height"]))
	scene_material.set_shader_parameter("rgb_planes", bool(info["rgb"]))
	scene_material.set_shader_parameter("color_matrix", 0)
	scene_material.set_shader_parameter("full_range", true)
	scene_material.set_shader_parameter("transfer_function", int(info.get("transfer_function", TRANSFER_SCENE_LINEAR if info.get("hdr", false) else 0)))
	scene_material.set_shader_parameter("wide_gamut", bool(info.get("wide_gamut", false)))
	scene_material.set_shader_parameter("hdr_exposure", pow(2.0, float(Settings.scene_panorama_exposure)))


func _clear_loaded() -> void:
	_discard_loader()
	image = null
	loaded_path = ""
	loading_path = ""
	image_info = {}
	is_hdr = false
	scene_material.set_shader_parameter("picture_source", 0)
	for param in PICTURE_TILE_PARAMS + PICTURE_CUBE_PARAMS:
		scene_material.set_shader_parameter(param, null)


func _discard_loader() -> void:
	if loader != null:
		loader.abort()
		if not loader.is_decoded():
			discarded_loaders.append(loader)
	loader = null
	loading_path = ""


func _prune_discarded() -> void:
	if discarded_loaders.is_empty():
		return
	discarded_loaders = discarded_loaders.filter(func(item: VPXPanorama) -> bool: return not item.is_decoded())


func _set_status(text: String) -> void:
	if status_text == text:
		return
	status_text = text
	status_changed.emit()
