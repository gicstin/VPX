extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func _collect_shaders(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if not dir.current_is_dir() and name.ends_with(".gdshader"):
			out.append(dir_path.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


func _check_inverted_smoothstep(path: String) -> bool:
	var src := FileAccess.get_file_as_string(path)
	var re := RegEx.create_from_string("smoothstep\\(\\s*(-?[0-9]+(?:\\.[0-9]+)?)\\s*,\\s*(-?[0-9]+(?:\\.[0-9]+)?)\\s*,")
	for m in re.search_all(src):
		if float(m.get_string(1)) >= float(m.get_string(2)):
			printerr("FAIL: inverted smoothstep in %s: %s" % [path, m.get_string(0)])
			return false
	return true


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void:
		printerr("FAIL: timeout")
		quit(2))
	var shaders := _collect_shaders("res://shaders")
	check(shaders.size() == 41, "found all 41 .gdshader files (got %d)" % shaders.size())
	var stage := Node3D.new()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	stage.add_child(cam)
	var canvas := CanvasLayer.new()
	stage.add_child(canvas)
	root.add_child(stage)
	var loaded := 0
	var smooth_ok := true
	var col := 0
	for path in shaders:
		var shader: Shader = load(path)
		if shader == null:
			check(false, "load " + path)
			continue
		loaded += 1
		if not _check_inverted_smoothstep(path):
			smooth_ok = false
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if shader.get_mode() == Shader.MODE_CANVAS_ITEM:
			var rect := ColorRect.new()
			rect.size = Vector2(16, 16)
			rect.position = Vector2((col % 16) * 18, int(col / 16.0) * 18)
			rect.material = mat
			canvas.add_child(rect)
		elif shader.get_mode() == Shader.MODE_SPATIAL:
			var mesh := MeshInstance3D.new()
			mesh.mesh = QuadMesh.new()
			mesh.position = Vector3((col % 8) * 0.25 - 1.0, int(col / 8.0) * 0.25 - 0.5, 0.0)
			mesh.scale = Vector3.ONE * 0.15
			mesh.material_override = mat
			stage.add_child(mesh)
		col += 1
	check(loaded == shaders.size(), "all shaders loaded (%d/%d)" % [loaded, shaders.size()])
	check(smooth_ok, "no literal smoothstep(a >= b) in any .gdshader")
	var pick_src := FileAccess.get_file_as_string("res://shaders/pick.gdshader")
	check(pick_src.contains("linear_to_srgb") and pick_src.contains("blend_disabled"), "pick.gdshader encodes sRGB with blend_disabled")
	var sub_src := FileAccess.get_file_as_string("res://shaders/subtitle.gdshader")
	var ui_src := FileAccess.get_file_as_string("res://shaders/ui_panel.gdshader")
	check(sub_src.contains("repeat_disable") and ui_src.contains("repeat_disable"), "subtitle and ui_panel disable texture repeat")
	var cinema_src := FileAccess.get_file_as_string("res://shaders/cinema_room.gdshader")
	check(cinema_src.contains("packed_rgb"), "cinema_room.gdshader keeps packed_rgb uniform")
	var sky_src := FileAccess.get_file_as_string("res://shaders/resonance_immersive_sky.gdshader")
	check(sky_src.contains("q.x * 0.5 + q.y * 0.8660254"), "resonance_immersive_sky.gdshader uses corrected hex SDF")
	check(FileAccess.file_exists("res://addons/ffmpeg/audit-hardening.patch"), "audit-hardening.patch exists")
	check(FileAccess.get_file_as_string("res://packaging/linux/build-appimage.sh").contains("audit-hardening.patch"), "build-appimage.sh applies audit-hardening.patch")
	check(FileAccess.get_file_as_string("res://packaging/windows/build-windows.sh").contains("audit-hardening.patch"), "build-windows.sh applies audit-hardening.patch")
	for _i in 6:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	stage.queue_free()
	await process_frame
	print("micro_fixes_w6: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
