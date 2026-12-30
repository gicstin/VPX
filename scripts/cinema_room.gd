extends MeshInstance3D

const ROOM_HALF_X := 8.5
const ROOM_HEIGHT := 7.2
const ROOM_FRONT_Z := -9.5
const ROOM_BACK_Z := 7.5
const EYE_HEIGHT := 1.2
const GLOW_COLS := 4
const GLOW_ROWS := 2
const GLOW_CELLS := 4.0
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
var resonance: Node3D
var room_material := ShaderMaterial.new()
var glow_material := ShaderMaterial.new()
var glow_viewport: SubViewport
var house_lights := HOUSE_LIGHT_PAUSE
var _last_glow_serial := -1
var _last_glow_stereo := -1
var _last_glow_lod := -1.0
var _last_glow_mips := false
var _was_visible := false
var _last_geom_center := Vector3(INF, INF, INF)
var _last_geom_right := Vector3.ZERO
var _last_geom_up := Vector3.ZERO
var _last_geom_half := Vector2.ZERO
var _last_geom_curve := -1.0
var _last_house := -1.0
var _last_bright := -1.0
var _last_glowing := false
var _last_glowing_set := false
var _last_fallback := Color(-1, -1, -1, -1)
var _glow_pos := PackedVector3Array()
var _last_anchor_pos := Vector3(INF, INF, INF)
var _last_anchor_fwd := Vector3.ZERO
var _glow_norm := PackedVector3Array()


func _ready() -> void:
	mesh = _build_room_mesh()
	room_material.render_priority = -8
	material_override = room_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_viewport = SubViewport.new()
	glow_viewport.size = Vector2i(GLOW_COLS, GLOW_ROWS)
	glow_viewport.disable_3d = true
	glow_viewport.gui_disable_input = true
	glow_viewport.use_hdr_2d = true
	glow_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var glow_rect := ColorRect.new()
	glow_rect.size = Vector2(GLOW_COLS, GLOW_ROWS)
	glow_rect.material = glow_material
	glow_viewport.add_child(glow_rect)
	add_child(glow_viewport)
	room_material.set_shader_parameter("glow_map", glow_viewport.get_texture())
	room_material.set_shader_parameter("use_glow_map", true)
	_glow_pos.resize(GLOW_COLS * GLOW_ROWS)
	_glow_norm.resize(GLOW_COLS * GLOW_ROWS)
	if screen != null:
		screen.register_glow_material(glow_material, self)
	visible = false


func _update_glow_cells(center: Vector3, right: Vector3, up: Vector3, half: Vector2, curve: float) -> void:
	var normal := right.cross(up).normalized()
	var curved := curve > 0.0001
	var radius := 1.0 / curve if curved else 0.0
	for col in GLOW_COLS:
		var u := (float(col) + 0.5) / float(GLOW_COLS)
		var x := (u * 2.0 - 1.0) * half.x
		var base: Vector3
		var sn: Vector3
		if curved:
			var theta := x * curve
			var s := sin(theta)
			var c := cos(theta)
			base = center + right * (radius * s) + normal * (radius * (1.0 - c))
			sn = (-right * s + normal * c).normalized()
		else:
			base = center + right * x
			sn = normal
		for row in GLOW_ROWS:
			var v := (float(row) + 0.5) / float(GLOW_ROWS)
			var y := (1.0 - v * 2.0) * half.y
			var idx := row * GLOW_COLS + col
			_glow_pos[idx] = base + up * y
			_glow_norm[idx] = sn
	room_material.set_shader_parameter("glow_pos", _glow_pos)
	room_material.set_shader_parameter("glow_norm", _glow_norm)
	room_material.set_shader_parameter("use_glow_cells", true)


func _process(delta: float) -> void:
	var screen_active: bool = screen != null and (screen.visible or bool(screen.get("hidden_by_layer")))
	visible = (resonance == null or not resonance.active) and Settings.background == Settings.Background.CINEMA and (Settings.projection == Settings.ProjectionMode.FLAT or not screen_active)
	if not visible:
		_was_visible = false
		return
	if not _was_visible:
		_was_visible = true
		_last_glow_serial = -1
	if room_material.shader == null:
		room_material.shader = load("res://shaders/cinema_room.gdshader")
		glow_material.shader = load("res://shaders/cinema_glow.gdshader")
	var forward := -anchor.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var floor_y := anchor.global_position.y - EYE_HEIGHT
	var target_pos := Vector3(anchor.global_position.x, floor_y, anchor.global_position.z)
	if not target_pos.is_equal_approx(_last_anchor_pos) or not forward.is_equal_approx(_last_anchor_fwd):
		_last_anchor_pos = target_pos
		_last_anchor_fwd = forward
		global_basis = Basis.looking_at(forward, Vector3.UP)
		global_position = target_pos
	var quad := screen.mesh as QuadMesh
	var half := quad.size * 0.5 if quad != null else Vector2(1.7, 1.0)
	var texture := player.get_video_texture() if not player.is_image() else null
	var glowing := screen_active and texture != null and texture.get_width() > 0
	var target_lights := HOUSE_LIGHT_PLAY if (screen_active and not player.paused and not player.current_path.is_empty()) else HOUSE_LIGHT_PAUSE
	if absf(house_lights - target_lights) < 0.0005:
		house_lights = target_lights
	else:
		house_lights = lerpf(house_lights, target_lights, 1.0 - exp(-delta * HOUSE_LIGHT_SPEED))
	var center := screen.global_position
	var right := screen.global_basis.x.normalized()
	var up := screen.global_basis.y.normalized()
	var curve: float = screen.curve_inverse_radius()
	if not center.is_equal_approx(_last_geom_center) or not right.is_equal_approx(_last_geom_right) or not up.is_equal_approx(_last_geom_up) or not half.is_equal_approx(_last_geom_half) or not is_equal_approx(curve, _last_geom_curve):
		_last_geom_center = center
		_last_geom_right = right
		_last_geom_up = up
		_last_geom_half = half
		_last_geom_curve = curve
		room_material.set_shader_parameter("screen_center", center)
		room_material.set_shader_parameter("screen_right", right)
		room_material.set_shader_parameter("screen_up", up)
		room_material.set_shader_parameter("screen_half", half)
		room_material.set_shader_parameter("screen_curve", curve)
		_update_glow_cells(center, right, up, half, curve)
	if absf(house_lights - _last_house) > 0.0005:
		_last_house = house_lights
		room_material.set_shader_parameter("house_lights", house_lights)
	var bright := float(Settings.brightness) * (0.45 if player.paused else 1.0)
	if not is_equal_approx(bright, _last_bright):
		_last_bright = bright
		room_material.set_shader_parameter("brightness", bright)
	if not _last_glowing_set or glowing != _last_glowing:
		_last_glowing = glowing
		_last_glowing_set = true
		room_material.set_shader_parameter("video_glow", glowing)
	var fallback := Color(0.28, 0.29, 0.34) if screen_active else Color(0.04, 0.04, 0.05)
	if fallback != _last_fallback:
		_last_fallback = fallback
		room_material.set_shader_parameter("fallback_glow", fallback)
	if glowing:
		var eye_width := texture.get_width() * (0.5 if Settings.stereo == Settings.Stereo.SIDE_BY_SIDE else 1.0)
		var lod := maxf(log(eye_width / GLOW_CELLS) / log(2.0), 0.0)
		var serial: int = screen.bound_serial
		if Settings.stereo != _last_glow_stereo:
			_last_glow_stereo = Settings.stereo
			room_material.set_shader_parameter("stereo_layout", Settings.stereo)
			glow_material.set_shader_parameter("stereo_layout", Settings.stereo)
			_last_glow_serial = -1
		if not is_equal_approx(lod, _last_glow_lod):
			_last_glow_lod = lod
			room_material.set_shader_parameter("glow_lod", lod)
			glow_material.set_shader_parameter("glow_lod", lod)
			_last_glow_serial = -1
		var mips := bool(screen.material.get_shader_parameter("has_mipmaps")) if screen.material != null else false
		if serial != _last_glow_serial or mips != _last_glow_mips:
			_last_glow_serial = serial
			_last_glow_mips = mips
			glow_material.set_shader_parameter("has_mipmaps", mips)
			screen.bind_material_now(glow_material)
			glow_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build_room_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := ROOM_HALF_X
	var h := ROOM_HEIGHT
	var fz := ROOM_FRONT_Z
	var bz := ROOM_BACK_Z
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
	_add_quad(st, Vector3(-hx, 0.0, fz), Vector3(hx, 0.0, fz), Vector3(hx, 0.0, bz), Vector3(-hx, 0.0, bz), Vector3.UP, _mat_color(MAT_CARPET, 1.0))
	_add_quad(st, Vector3(-hx, h, bz), Vector3(hx, h, bz), Vector3(hx, h, fz), Vector3(-hx, h, fz), Vector3.DOWN, _mat_color(MAT_CEILING, 0.85))
	_add_quad(st, Vector3(-hx, 0.0, fz), Vector3(-hx, h, fz), Vector3(hx, h, fz), Vector3(hx, 0.0, fz), Vector3.BACK, _mat_color(MAT_WALL, 0.85))
	_add_quad(st, Vector3(hx, 0.0, bz), Vector3(hx, h, bz), Vector3(-hx, h, bz), Vector3(-hx, 0.0, bz), Vector3.FORWARD, _mat_color(MAT_WALL, 0.85))
	_add_quad(st, Vector3(-hx, 0.0, bz), Vector3(-hx, h, bz), Vector3(-hx, h, fz), Vector3(-hx, 0.0, fz), Vector3.RIGHT, _mat_color(MAT_WALL, 0.92))
	_add_quad(st, Vector3(hx, 0.0, fz), Vector3(hx, h, fz), Vector3(hx, h, bz), Vector3(hx, 0.0, bz), Vector3.LEFT, _mat_color(MAT_WALL, 0.92))
	st.index()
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
