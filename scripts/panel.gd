extends Node3D

const REST_BELOW_GAZE := 11.0
const PITCH_LIMIT := 40.0
const REVEAL_RATE := 20.0
const REVEAL_SCALE := 0.97
const CURVE_SEGMENTS := 32
const PEEK_OPACITY := 0.24
const PEEK_RATE := 16.0
const POINTER_GLOW_RATE := 12.0
const HANDLE_OFFSET := 0.024
const HANDLE_ARM := 0.072
const HANDLE_CORNER_RADIUS := 0.036
const HANDLE_WIDTH := 0.0065
const HANDLE_HIT_MARGIN := 0.075
const HANDLE_RATE := 18.0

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
var handles_enabled := false:
	set(value):
		handles_enabled = value
		_sync_handles_visibility()
var handle_meshes: Array[MeshInstance3D] = []
var handle_materials: Array[StandardMaterial3D] = []
var handle_weights := PackedFloat32Array([0.0, 0.0])
var handle_hover := 0
var handle_active := 0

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
	_build_handles()
	Settings.changed.connect(_sync_accent)


func set_panel_size(next_size: Vector2) -> void:
	if panel_size.is_equal_approx(next_size):
		return
	panel_size = next_size
	if not is_node_ready():
		return
	quad.mesh = _build_mesh()
	var mat := quad.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("panel_aspect", Vector2(panel_size.x / maxf(panel_size.y, 0.001), 1.0))
	_update_collision()
	if handle_meshes.size() == 2:
		handle_meshes[0].mesh = _build_handle_mesh(-1.0)
		handle_meshes[1].mesh = _build_handle_mesh(1.0)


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
	_update_handles(delta)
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
		handle_hover = 0
		handle_active = 0
		_apply_handle_visuals()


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
	_apply_handle_visuals()


func _apply_reveal() -> void:
	(quad.material_override as ShaderMaterial).set_shader_parameter("opacity", effective_opacity())
	quad.scale = Vector3.ONE * lerpf(REVEAL_SCALE, 1.0, reveal)
	_apply_handle_visuals()


func place_in_front(camera: Camera3D, distance: float, follow_view := false) -> void:
	var saved_scale := scale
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
	var up := camera.global_basis.y if follow_view else FloatPanel.frame.y
	look_at(camera.global_position, up, true)
	scale = saved_scale


func set_opacity(opacity: float) -> void:
	base_opacity = opacity
	_apply_reveal()


func set_handle_hover(corner: int) -> void:
	if handle_hover == corner:
		return
	handle_hover = corner


func set_handle_active(corner: int) -> void:
	if handle_active == corner:
		return
	handle_active = corner
	_apply_handle_visuals()


func _surface_point(arc_x: float, y: float, lift := 0.003) -> Vector3:
	if curve_radius <= 0.0:
		return Vector3(arc_x, y, lift)
	var angle := arc_x / curve_radius
	var x := curve_radius * sin(angle)
	var z := curve_radius * (1.0 - cos(angle))
	var normal := Vector3(-sin(angle), 0.0, cos(angle))
	return Vector3(x, y, z) + normal * lift


func _build_handle_mesh(side: float) -> Mesh:
	var half_w := panel_size.x * 0.5
	var half_h := panel_size.y * 0.5
	var outer_x := side * (half_w + HANDLE_OFFSET)
	var outer_y := -half_h - HANDLE_OFFSET
	var r := HANDLE_CORNER_RADIUS
	var cx := outer_x - side * r
	var cy := outer_y + r
	var pts: Array[Vector2] = []
	pts.append(Vector2(outer_x, cy + HANDLE_ARM))
	var corner_segs := 10
	for i in corner_segs + 1:
		var t := float(i) / float(corner_segs)
		var a := lerpf(0.0, -PI * 0.5, t) if side > 0.0 else lerpf(PI, PI * 1.5, t)
		pts.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	pts.append(Vector2(cx - side * HANDLE_ARM, outer_y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_thick := HANDLE_WIDTH * 0.5
	var left_edge: Array[Vector3] = []
	var right_edge: Array[Vector3] = []
	for i in pts.size():
		var prev_p: Vector2 = pts[maxi(i - 1, 0)]
		var next_p: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var tangent := (next_p - prev_p).normalized()
		var perp := Vector2(-tangent.y, tangent.x) * half_thick
		var p_a := pts[i] + perp
		var p_b := pts[i] - perp
		left_edge.append(_surface_point(p_a.x, p_a.y))
		right_edge.append(_surface_point(p_b.x, p_b.y))
	for i in pts.size() - 1:
		st.add_vertex(left_edge[i])
		st.add_vertex(right_edge[i])
		st.add_vertex(right_edge[i + 1])
		st.add_vertex(left_edge[i])
		st.add_vertex(right_edge[i + 1])
		st.add_vertex(left_edge[i + 1])
	return st.commit()


func _build_handles() -> void:
	for node in handle_meshes:
		if is_instance_valid(node):
			node.queue_free()
	handle_meshes.clear()
	handle_materials.clear()
	for side in [-1.0, 1.0]:
		var mesh_node := MeshInstance3D.new()
		mesh_node.mesh = _build_handle_mesh(side)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 17
		mesh_node.material_override = mat
		quad.add_child(mesh_node)
		handle_meshes.append(mesh_node)
		handle_materials.append(mat)
	_sync_handles_visibility()
	_apply_handle_visuals()


func _sync_handles_visibility() -> void:
	for mesh_node in handle_meshes:
		if is_instance_valid(mesh_node):
			mesh_node.visible = handles_enabled


func _update_handles(delta: float) -> void:
	if not handles_enabled or handle_materials.is_empty():
		return
	var rate := 1.0 - exp(-delta * HANDLE_RATE)
	var dirty := false
	for i in 2:
		var corner := -1 if i == 0 else 1
		var target := 1.0 if (handle_active == corner or handle_hover == corner) else 0.0
		if not is_equal_approx(handle_weights[i], target):
			handle_weights[i] = lerpf(handle_weights[i], target, rate)
			if absf(handle_weights[i] - target) < 0.005:
				handle_weights[i] = target
			dirty = true
	if dirty:
		_apply_handle_visuals()


func _apply_handle_visuals() -> void:
	var op := effective_opacity()
	for i in handle_materials.size():
		var corner := -1 if i == 0 else 1
		var w := handle_weights[i]
		var is_active := handle_active == corner
		var idle := Color(0.58, 0.66, 0.76, 0.12)
		var hi := Color(VpxTheme.ACCENT_HOVER, 0.78) if is_active else Color(VpxTheme.ACCENT, 0.52)
		var col := idle.lerp(hi, 1.0 if is_active else w)
		col.a *= op
		handle_materials[i].albedo_color = col


func ray_surface_coords(ray_origin: Vector3, ray_dir: Vector3, allow_fallback := false) -> Dictionary:
	var origin := to_local(ray_origin)
	var tip := to_local(ray_origin + ray_dir.normalized() * 10.0)
	var direction := tip - origin
	if curve_radius > 0.0:
		var ox := origin.x
		var oz := origin.z - curve_radius
		var dx := direction.x
		var dz := direction.z
		var a := dx * dx + dz * dz
		if a >= 1e-8:
			var b := 2.0 * (ox * dx + oz * dz)
			var c := ox * ox + oz * oz - curve_radius * curve_radius
			var disc := b * b - 4.0 * a * c
			if disc >= 0.0:
				var sq := sqrt(disc)
				var ts := [(-b - sq) / (2.0 * a), (-b + sq) / (2.0 * a)]
				ts.sort()
				for t: float in ts:
					if t >= 0.0 and t <= 1.2:
						var local := origin + direction * t
						var arc_x := atan2(local.x, curve_radius - local.z) * curve_radius
						if absf(arc_x) <= curve_radius * PI * 0.72:
							var world_point := to_global(local)
							return {"ok": true, "arc_x": arc_x, "y": local.y, "local": local, "point": world_point, "distance": ray_origin.distance_to(world_point)}
	if allow_fallback or curve_radius <= 0.0:
		if absf(direction.z) >= 0.0001:
			var t := -origin.z / direction.z
			if t >= 0.0 and t <= 1.2:
				var local := origin + direction * t
				var world_point := to_global(local)
				return {"ok": true, "arc_x": local.x, "y": local.y, "local": local, "point": world_point, "distance": ray_origin.distance_to(world_point)}
	return {"ok": false}


func hit_resize_handle(ray_origin: Vector3, ray_dir: Vector3) -> Dictionary:
	if not handles_enabled or not is_open():
		return {"ok": false}
	var origin := to_local(ray_origin)
	var tip := to_local(ray_origin + ray_dir.normalized() * 10.0)
	var direction := tip - origin
	var half_w := panel_size.x * 0.5
	var half_h := panel_size.y * 0.5
	var candidates: Array[Vector3] = []
	if curve_radius > 0.0:
		var ox := origin.x
		var oz := origin.z - curve_radius
		var dx := direction.x
		var dz := direction.z
		var a := dx * dx + dz * dz
		if a >= 1e-8:
			var b := 2.0 * (ox * dx + oz * dz)
			var c := ox * ox + oz * oz - curve_radius * curve_radius
			var disc := b * b - 4.0 * a * c
			if disc >= 0.0:
				var sq := sqrt(disc)
				for t: float in [(-b - sq) / (2.0 * a), (-b + sq) / (2.0 * a)]:
					if t >= 0.0 and t <= 1.0:
						candidates.append(origin + direction * t)
	else:
		if absf(direction.z) >= 0.0001:
			var t := -origin.z / direction.z
			if t >= 0.0 and t <= 1.0:
				candidates.append(origin + direction * t)
	for local in candidates:
		var arc_x := atan2(local.x, curve_radius - local.z) * curve_radius if curve_radius > 0.0 else local.x
		var y := local.y
		if absf(arc_x) <= half_w - 0.004 and absf(y) <= half_h - 0.004:
			continue
		for side in [-1, 1]:
			var s_f := float(side)
			var outer_x := s_f * (half_w + HANDLE_OFFSET)
			var outer_y := -half_h - HANDLE_OFFSET
			var in_x := (arc_x >= outer_x - HANDLE_HIT_MARGIN and arc_x <= outer_x + HANDLE_ARM + HANDLE_CORNER_RADIUS + 0.04) if side < 0 else (arc_x >= outer_x - HANDLE_ARM - HANDLE_CORNER_RADIUS - 0.04 and arc_x <= outer_x + HANDLE_HIT_MARGIN)
			var in_y := y >= outer_y - HANDLE_HIT_MARGIN and y <= outer_y + HANDLE_ARM + HANDLE_CORNER_RADIUS + 0.04
			if not in_x or not in_y:
				continue
			var corner_ref := Vector2(outer_x, outer_y)
			var d_vertical := absf(arc_x - outer_x) if y >= outer_y and y <= outer_y + HANDLE_ARM + HANDLE_CORNER_RADIUS else INF
			var d_horizontal := absf(y - outer_y) if (arc_x >= outer_x and arc_x <= outer_x + HANDLE_ARM + HANDLE_CORNER_RADIUS if side < 0 else arc_x <= outer_x and arc_x >= outer_x - HANDLE_ARM - HANDLE_CORNER_RADIUS) else INF
			var d := minf(minf(d_vertical, d_horizontal), Vector2(arc_x, y).distance_to(corner_ref))
			if d <= HANDLE_HIT_MARGIN:
				var world_point := to_global(local)
				return {"ok": true, "corner": side, "point": world_point, "distance": ray_origin.distance_to(world_point)}
	return {"ok": false}
