class_name FloatPanel
extends Node3D

const TEXTURE_DENSITY := 1000.0
const FADE_IN_RATE := 25.0
const FADE_OUT_RATE := 12.0
const FADE_SNAP := 0.004
const SLIDE := 0.02
const SUPERSAMPLE := 1.5
const START_SCALE := 0.96
const PILL_SURFACE := Color(0.13, 0.13, 0.13, 0.90)
const RIM_BORDER := Color(1.0, 1.0, 1.0, 0.08)

static var frame := Basis.IDENTITY

var panel_size := Vector2(1.0, 0.15)
var texture_density := TEXTURE_DENSITY
var distance := 1.4
var drop := 0.32
var tilt := -15.0
var fade_in_rate := FADE_IN_RATE
var fade_out_rate := FADE_OUT_RATE
var viewport: SubViewport
var content: Control
var quad: MeshInstance3D
var material: ShaderMaterial
var opacity := 0.0
var target_opacity := 0.0
var always_update := false
var accepts_input := true


func _ready() -> void:
	viewport = SubViewport.new()
	_size_viewport()
	viewport.size_2d_override_stretch = true
	viewport.disable_3d = true
	viewport.gui_disable_input = not accepts_input
	viewport.transparent_bg = true
	viewport.msaa_2d = SubViewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	content = _build()
	content.theme = VpxTheme.build()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(content)
	quad = MeshInstance3D.new()
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = panel_size
	quad.mesh = mesh
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/ui_panel.gdshader")
	material.set_shader_parameter("panel_texture", viewport.get_texture())
	material.render_priority = 15
	quad.material_override = material
	add_child(quad)
	visible = false
	scale = Vector3.ONE * Settings.ui_size
	Settings.changed.connect(_sync_panel_scale)


func _sync_panel_scale() -> void:
	scale = Vector3.ONE * Settings.ui_size


func _exit_tree() -> void:
	if Settings.changed.is_connected(_sync_panel_scale):
		Settings.changed.disconnect(_sync_panel_scale)


func resize(size: Vector2) -> void:
	panel_size = size
	_size_viewport()
	(quad.mesh as QuadMesh).size = size


func _size_viewport() -> void:
	var override_size := (panel_size * texture_density).round()
	var target_size := (panel_size * texture_density * SUPERSAMPLE).round()
	viewport.size_2d_override = Vector2i(maxi(1, int(override_size.x)), maxi(1, int(override_size.y)))
	viewport.size = Vector2i(maxi(1, int(target_size.x)), maxi(1, int(target_size.y)))


func _build() -> Control:
	return Control.new()


func mark_dirty() -> void:
	if viewport != null and visible and not always_update:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func present(camera: Camera3D, continuous := false) -> void:
	if opacity <= 0.0:
		place(camera)
		_apply_opacity()
	target_opacity = 1.0
	visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (always_update or continuous) else SubViewport.UPDATE_ONCE


func dismiss() -> void:
	target_opacity = 0.0
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not visible:
		return
	if opacity != target_opacity:
		var rate := fade_in_rate if target_opacity > opacity else fade_out_rate
		opacity = lerpf(opacity, target_opacity, 1.0 - exp(-delta * rate))
		if absf(opacity - target_opacity) < FADE_SNAP:
			opacity = target_opacity
		_apply_opacity()
	if opacity <= 0.0 and target_opacity <= 0.0:
		visible = false
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _apply_opacity() -> void:
	material.set_shader_parameter("opacity", opacity)
	quad.position.y = -SLIDE * (1.0 - opacity)
	quad.scale = Vector3.ONE * lerpf(START_SCALE, 1.0, opacity)


func place_below(other: FloatPanel, gap := 0.02) -> void:
	global_transform = other.global_transform
	translate_object_local(Vector3(0, -(other.panel_size.y + panel_size.y) * 0.5 - gap, 0))


func place_above(other: FloatPanel, gap := 0.02) -> void:
	global_transform = other.global_transform
	translate_object_local(Vector3(0, (other.panel_size.y + panel_size.y) * 0.5 + gap, 0))


func place(camera: Camera3D) -> void:
	var saved_scale := scale
	var forward := level_forward(camera)
	global_position = camera.global_position + forward * distance - frame.y * drop
	look_at(global_position + forward, frame.y)
	rotate_object_local(Vector3.RIGHT, deg_to_rad(tilt))
	scale = saved_scale


static func level_forward(camera: Node3D) -> Vector3:
	return level(-camera.global_basis.z)


static func level(direction: Vector3) -> Vector3:
	var flat := direction - frame.y * direction.dot(frame.y)
	if flat.length_squared() < 0.001:
		return -frame.z
	return flat.normalized()


static func card(color: Color, radius := 24, margin_h := 32, margin_v := 18) -> StyleBoxFlat:
	return VpxTheme.flat(Color(color, VpxTheme.OVERLAY_ALPHA), radius, margin_h, margin_v)
