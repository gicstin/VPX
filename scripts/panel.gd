extends Node3D

const REST_BELOW_GAZE := 11.0
const PITCH_LIMIT := 40.0
const REVEAL_RATE := 20.0
const REVEAL_SCALE := 0.97
const CURVE_SEGMENTS := 32
const PEEK_OPACITY := 0.24
const PEEK_RATE := 16.0
const POINTER_GLOW_RATE := 12.0

@export var panel_size := Vector2(1.8, 1.112)
@export var curve_radius := 1.9
@export var viewport: SubViewport

var base_opacity := 1.0
var peek_factor := 1.0
var peeking := false
var reveal := 1.0
var closing := false
var pointer_uv := Vector2(-1.0, -1.0)
var pointer_glow := 0.0
var pointer_target := 0.0
var ambient_tint := Color.BLACK
var target_ambient_tint := Color.BLACK

@onready var quad: MeshInstance3D = $Quad
@onready var shape: CollisionShape3D = $Area/Shape


func _ready() -> void:
	quad.mesh = _build_mesh()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/ui_panel.gdshader")
	material.set_shader_parameter("panel_texture", viewport.get_texture())
	material.set_shader_parameter("glass_strength", 1.0)
	material.set_shader_parameter("panel_aspect", Vector2(panel_size.x / maxf(panel_size.y, 0.001), 1.0))
	material.set_shader_parameter("accent_color", VpxTheme.ACCENT)
	quad.material_override = material
	material.render_priority = 16
	_update_collision()
	Settings.changed.connect(_sync_accent)


func _build_mesh() -> Mesh:
	if curve_radius <= 0.0:
		var flat := QuadMesh.new()
		flat.size = panel_size
		return flat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h := panel_size.y * 0.5
	var arc := panel_size.x / curve_radius
	var tops: Array[Vector3] = []
	var bottoms: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var us: Array[float] = []
	for i in CURVE_SEGMENTS + 1:
		var u := float(i) / float(CURVE_SEGMENTS)
		var angle := (u - 0.5) * arc
		var x := curve_radius * sin(angle)
		var z := curve_radius * (1.0 - cos(angle))
		tops.append(Vector3(x, half_h, z))
		bottoms.append(Vector3(x, -half_h, z))
		normals.append(Vector3(-sin(angle), 0.0, cos(angle)))
		us.append(u)
	for i in CURVE_SEGMENTS:
		st.set_normal(normals[i])
		st.set_uv(Vector2(us[i], 0.0))
		st.add_vertex(tops[i])
		st.set_normal(normals[i + 1])
		st.set_uv(Vector2(us[i + 1], 0.0))
		st.add_vertex(tops[i + 1])
		st.set_normal(normals[i + 1])
		st.set_uv(Vector2(us[i + 1], 1.0))
		st.add_vertex(bottoms[i + 1])
		st.set_normal(normals[i])
		st.set_uv(Vector2(us[i], 0.0))
		st.add_vertex(tops[i])
		st.set_normal(normals[i + 1])
		st.set_uv(Vector2(us[i + 1], 1.0))
		st.add_vertex(bottoms[i + 1])
		st.set_normal(normals[i])
		st.set_uv(Vector2(us[i], 1.0))
		st.add_vertex(bottoms[i])
	return st.commit()


func _update_collision() -> void:
	var box := BoxShape3D.new()
	if curve_radius > 0.0:
		var half_arc := minf(panel_size.x * 0.5 / curve_radius, PI * 0.49)
		var chord := 2.0 * curve_radius * sin(half_arc)
		var sagitta := curve_radius * (1.0 - cos(half_arc))
		box.size = Vector3(chord + 0.02, panel_size.y + 0.02, sagitta + 0.04)
		shape.position = Vector3(0.0, 0.0, sagitta * 0.5)
	else:
		box.size = Vector3(panel_size.x, panel_size.y, 0.002)
		shape.position = Vector3.ZERO
	shape.shape = box


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		if visible and is_node_ready():
			reveal = 0.0
			_apply_reveal()


func _process(delta: float) -> void:
	if not visible:
		return
	var target := 0.0 if closing else 1.0
	var dirty := false
	if not is_equal_approx(reveal, target):
		reveal = lerpf(reveal, target, 1.0 - exp(-delta * REVEAL_RATE))
		if absf(reveal - target) < 0.01:
			reveal = target
		dirty = true
	var target_peek := PEEK_OPACITY if peeking else 1.0
	if not is_equal_approx(peek_factor, target_peek):
		peek_factor = lerpf(peek_factor, target_peek, 1.0 - exp(-delta * PEEK_RATE))
		if absf(peek_factor - target_peek) < 0.005:
			peek_factor = target_peek
		dirty = true
	if dirty:
		_apply_reveal()
	var mat := quad.material_override as ShaderMaterial
	if mat != null:
		if not is_equal_approx(pointer_glow, pointer_target):
			pointer_glow = lerpf(pointer_glow, pointer_target, 1.0 - exp(-delta * POINTER_GLOW_RATE))
			if absf(pointer_glow - pointer_target) < 0.004:
				pointer_glow = pointer_target
			mat.set_shader_parameter("pointer_glow", pointer_glow)
		if not ambient_tint.is_equal_approx(target_ambient_tint):
			ambient_tint = ambient_tint.lerp(target_ambient_tint, 1.0 - exp(-delta * 6.0))
			mat.set_shader_parameter("ambient_tint", ambient_tint)
	if closing and reveal <= 0.0:
		closing = false
		peeking = false
		peek_factor = 1.0
		visible = false


func open() -> void:
	closing = false
	visible = true


func close() -> void:
	if visible:
		closing = true
		peeking = false


func is_open() -> bool:
	return visible and not closing


func effective_opacity() -> float:
	return base_opacity * peek_factor * reveal


func set_peek(active: bool) -> void:
	peeking = active


func set_pointer_uv(uv: Vector2) -> void:
	var mat := quad.material_override as ShaderMaterial
	if uv.x >= 0.0 and uv.y >= 0.0:
		pointer_uv = uv
		pointer_target = 1.0
		if mat != null:
			mat.set_shader_parameter("pointer_uv", pointer_uv)
	else:
		pointer_target = 0.0


func set_video_glow(enabled: bool, stereo_layout := 0, glow_lod := 6.5) -> void:
	var mat := quad.material_override as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("video_glow", enabled)
	mat.set_shader_parameter("stereo_layout", stereo_layout)
	mat.set_shader_parameter("glow_lod", glow_lod)


func set_ambient_tint(color: Color) -> void:
	target_ambient_tint = color


func _sync_accent() -> void:
	var mat := quad.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("accent_color", VpxTheme.ACCENT)


func _apply_reveal() -> void:
	(quad.material_override as ShaderMaterial).set_shader_parameter("opacity", effective_opacity())
	quad.scale = Vector3.ONE * lerpf(REVEAL_SCALE, 1.0, reveal)


func place_in_front(camera: Camera3D, distance: float, follow_view := false) -> void:
	var gaze := (-camera.global_basis.z).normalized()
	var forward := gaze
	if not follow_view:
		var level := FloatPanel.level_forward(camera)
		var gaze_pitch := rad_to_deg(asin(clampf(gaze.y, -1.0, 1.0)))
		var pitch := clampf(gaze_pitch - REST_BELOW_GAZE, -PITCH_LIMIT, PITCH_LIMIT)
		var right := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z)
		if right.length_squared() < 0.001:
			right = Vector3.RIGHT
		forward = level.rotated(right.normalized(), deg_to_rad(pitch))
	global_position = camera.global_position + forward * distance
	# QuadMesh front is +Z. Point that at the camera so the panel cannot face away.
	var up := camera.global_basis.y if follow_view else FloatPanel.frame.y
	look_at(camera.global_position, up, true)


func set_opacity(opacity: float) -> void:
	base_opacity = opacity
	_apply_reveal()
