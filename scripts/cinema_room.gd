extends MeshInstance3D

const ROOM_HALF_X := 8.5
const ROOM_HEIGHT := 7.2
const ROOM_FRONT_Z := -9.5
const ROOM_BACK_Z := 7.5
const EYE_HEIGHT := 1.2
const GLOW_CELLS := 7.0
const HOUSE_LIGHT_PLAY := 0.18
const HOUSE_LIGHT_PAUSE := 1.0
const HOUSE_LIGHT_SPEED := 3.5

const MAT_CARPET := 0.0
const MAT_WALL := 0.1
const MAT_CEILING := 0.2
const MAT_WALNUT := 0.3
const MAT_VELVET := 0.4
const MAT_TRIM := 0.5
const MAT_SCONCE := 0.6
const MAT_BOOTH := 0.7

var screen: MeshInstance3D
var player: VPXPlayer
var anchor: Node3D
var resonance: ResonanceField
var room_material := ShaderMaterial.new()
var house_lights := HOUSE_LIGHT_PAUSE


func _ready() -> void:
	mesh = _build_room_mesh()
	room_material.shader = preload("res://shaders/cinema_room.gdshader")
	room_material.render_priority = -32
	material_override = room_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.glow_materials.append(room_material)
	visible = false


func _process(delta: float) -> void:
	var screen_active: bool = screen != null and (screen.visible or bool(screen.get("hidden_by_layer")))
	visible = (resonance == null or not resonance.active) and Settings.background == Settings.Background.CINEMA and (Settings.projection == Settings.ProjectionMode.FLAT or not screen_active)
	if not visible:
		return
	var forward := -anchor.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var floor_y := anchor.global_position.y - EYE_HEIGHT
	global_basis = Basis.looking_at(forward, Vector3.UP)
	global_position = Vector3(anchor.global_position.x, floor_y, anchor.global_position.z)
	var quad := screen.mesh as QuadMesh
	var half := quad.size * 0.5 if quad != null else Vector2(1.7, 1.0)
	var texture := player.get_video_texture() if not player.is_image() else null
	var glowing := screen_active and texture != null and texture.get_width() > 0
	var target_lights := HOUSE_LIGHT_PLAY if (screen_active and not player.paused and not player.current_path.is_empty()) else HOUSE_LIGHT_PAUSE
	house_lights = lerpf(house_lights, target_lights, 1.0 - exp(-delta * HOUSE_LIGHT_SPEED))
	room_material.set_shader_parameter("screen_center", screen.global_position)
	room_material.set_shader_parameter("screen_right", screen.global_basis.x.normalized())
	room_material.set_shader_parameter("screen_up", screen.global_basis.y.normalized())
	room_material.set_shader_parameter("screen_half", half)
	room_material.set_shader_parameter("screen_curve", screen.curve_inverse_radius())
	room_material.set_shader_parameter("stereo_layout", Settings.stereo)
	room_material.set_shader_parameter("room_floor", floor_y)
	room_material.set_shader_parameter("house_lights", house_lights)
	room_material.set_shader_parameter("brightness", float(Settings.brightness) * (0.45 if player.paused else 1.0))
	room_material.set_shader_parameter("video_glow", glowing)
	room_material.set_shader_parameter("fallback_glow", Color(0.28, 0.29, 0.34) if screen_active else Color(0.04, 0.04, 0.05))
	if glowing:
		var eye_width := texture.get_width() * (0.5 if Settings.stereo == Settings.Stereo.SIDE_BY_SIDE else 1.0)
		room_material.set_shader_parameter("glow_lod", maxf(log(eye_width / GLOW_CELLS) / log(2.0), 0.0))


func _build_room_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := ROOM_HALF_X
	var h := ROOM_HEIGHT
	var fz := ROOM_FRONT_Z
	var bz := ROOM_BACK_Z
	_add_quad(st, Vector3(-hx, 0.0, fz), Vector3(hx, 0.0, fz), Vector3(hx, 0.0, bz), Vector3(-hx, 0.0, bz), Vector3.UP, _mat_color(MAT_CARPET, 1.0))
	_add_quad(st, Vector3(-hx, h, bz), Vector3(hx, h, bz), Vector3(hx, h, fz), Vector3(-hx, h, fz), Vector3.DOWN, _mat_color(MAT_CEILING, 0.85))
	_add_quad(st, Vector3(-hx, 0.0, fz), Vector3(-hx, h, fz), Vector3(hx, h, fz), Vector3(hx, 0.0, fz), Vector3.BACK, _mat_color(MAT_WALL, 0.85))
	_add_quad(st, Vector3(hx, 0.0, bz), Vector3(hx, h, bz), Vector3(-hx, h, bz), Vector3(-hx, 0.0, bz), Vector3.FORWARD, _mat_color(MAT_WALL, 0.85))
	_add_quad(st, Vector3(-hx, 0.0, bz), Vector3(-hx, h, bz), Vector3(-hx, h, fz), Vector3(-hx, 0.0, fz), Vector3.RIGHT, _mat_color(MAT_WALL, 0.92))
	_add_quad(st, Vector3(hx, 0.0, fz), Vector3(hx, h, fz), Vector3(hx, h, bz), Vector3(hx, 0.0, bz), Vector3.LEFT, _mat_color(MAT_WALL, 0.92))
	_add_box(st, Vector3(0.0, 0.09, -7.0), Vector3(16.6, 0.18, 5.0), _mat_color(MAT_TRIM, 0.95))
	_add_box(st, Vector3(0.0, 0.17, -4.52), Vector3(16.2, 0.024, 0.04), _mat_color(MAT_SCONCE, 1.0))
	_add_box(st, Vector3(-hx + 0.06, 0.12, -1.0), Vector3(0.12, 0.24, 17.0), _mat_color(MAT_TRIM, 0.8))
	_add_box(st, Vector3(hx - 0.06, 0.12, -1.0), Vector3(0.12, 0.24, 17.0), _mat_color(MAT_TRIM, 0.8))
	for z_pos in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		for side in [-1.0, 1.0]:
			var px: float = side * (hx - 0.14)
			_add_box(st, Vector3(px, h * 0.5, z_pos), Vector3(0.28, h, 0.44), _mat_color(MAT_WALNUT, 0.92))
			var sx: float = side * (hx - 0.29)
			_add_box(st, Vector3(sx, 2.95, z_pos), Vector3(0.04, 0.52, 0.08), _mat_color(MAT_SCONCE, 1.0))
	for z_pos in [-7.0, -4.5, -2.0, 0.5, 3.0, 5.5]:
		_add_box(st, Vector3(0.0, h - 0.22, z_pos), Vector3(hx * 2.0, 0.44, 0.34), _mat_color(MAT_CEILING, 0.78))
		_add_box(st, Vector3(0.0, h - 0.45, z_pos), Vector3(hx * 2.0, 0.03, 0.30), _mat_color(MAT_WALNUT, 0.85))
	_add_box(st, Vector3(0.0, 4.05, bz - 0.08), Vector3(3.4, 1.25, 0.16), _mat_color(MAT_TRIM, 0.9))
	_add_box(st, Vector3(0.0, 4.05, bz - 0.17), Vector3(3.1, 0.95, 0.04), _mat_color(MAT_BOOTH, 1.0))
	for x_pos in [-5.8, -4.85, -2.4, -1.45, 1.45, 2.4, 4.85, 5.8]:
		_add_seat(st, Vector3(x_pos, 0.0, 0.15))
	var riser_rows := [[1.65, 0.24], [3.25, 0.48], [4.85, 0.72]]
	for entry in riser_rows:
		var rz: float = entry[0]
		var ry: float = entry[1]
		_add_box(st, Vector3(0.0, ry * 0.5, rz + 0.1), Vector3(hx * 2.0 - 0.4, ry, 1.55), _mat_color(MAT_CARPET, 0.85))
		_add_box(st, Vector3(0.0, ry - 0.02, rz - 0.67), Vector3(6.8, 0.022, 0.03), _mat_color(MAT_SCONCE, 0.9))
		for x_pos in [-5.8, -4.85, -2.4, -1.45, -0.5, 0.5, 1.45, 2.4, 4.85, 5.8]:
			_add_seat(st, Vector3(x_pos, ry, rz + 0.15))
	return st.commit()


func _add_seat(st: SurfaceTool, base: Vector3) -> void:
	_add_box(st, base + Vector3(0.0, 0.16, 0.02), Vector3(0.54, 0.32, 0.48), _mat_color(MAT_TRIM, 0.75))
	_add_box(st, base + Vector3(0.0, 0.36, -0.02), Vector3(0.66, 0.14, 0.54), _mat_color(MAT_VELVET, 0.92))
	_add_box(st, base + Vector3(0.0, 0.72, 0.22), Vector3(0.66, 0.66, 0.16), _mat_color(MAT_VELVET, 0.96))
	_add_box(st, base + Vector3(0.0, 1.06, 0.23), Vector3(0.56, 0.12, 0.14), _mat_color(MAT_VELVET, 1.0))
	for side in [-1.0, 1.0]:
		_add_box(st, base + Vector3(side * 0.37, 0.46, 0.0), Vector3(0.10, 0.32, 0.54), _mat_color(MAT_TRIM, 0.85))
		_add_box(st, base + Vector3(side * 0.37, 0.63, -0.02), Vector3(0.11, 0.04, 0.50), _mat_color(MAT_WALNUT, 0.95))


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var p000 := center + Vector3(-h.x, -h.y, -h.z)
	var p100 := center + Vector3(h.x, -h.y, -h.z)
	var p110 := center + Vector3(h.x, h.y, -h.z)
	var p010 := center + Vector3(-h.x, h.y, -h.z)
	var p001 := center + Vector3(-h.x, -h.y, h.z)
	var p101 := center + Vector3(h.x, -h.y, h.z)
	var p111 := center + Vector3(h.x, h.y, h.z)
	var p011 := center + Vector3(-h.x, h.y, h.z)
	_add_quad(st, p010, p110, p111, p011, Vector3.UP, color)
	_add_quad(st, p001, p101, p100, p000, Vector3.DOWN, color)
	_add_quad(st, p000, p100, p110, p010, Vector3.FORWARD, color)
	_add_quad(st, p101, p001, p011, p111, Vector3.BACK, color)
	_add_quad(st, p001, p000, p010, p011, Vector3.LEFT, color)
	_add_quad(st, p100, p101, p111, p110, Vector3.RIGHT, color)


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	var v1 := b
	var v3 := d
	if (c - a).cross(b - a).dot(normal) < 0.0:
		v1 = d
		v3 = b
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(v1)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(v3)


func _mat_color(mat_id: float, ao: float) -> Color:
	return Color(mat_id, ao, 0.0, 1.0)
