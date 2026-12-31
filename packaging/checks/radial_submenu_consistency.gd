extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 3) -> void:
	for i in n:
		await process_frame


func _aim_and_press(ctrl: XRController3D, radial: Node3D, local_pt: Vector3, button: String) -> void:
	var target: Vector3 = radial.quad.to_global(local_pt)
	ctrl.global_position = radial.get_parent().get_node("Camera").global_position if radial.get_parent().has_node("Camera") else ctrl.global_position
	ctrl.look_at(target, Vector3.UP)
	ctrl.aim_primed = false
	ctrl.aim_frame = -1
	ctrl._on_button_pressed(button)


func _check_menu_flags(main: Node, radial_script: GDScript) -> void:
	for item: Dictionary in radial_script.ITEMS:
		if not str(item.get("submenu", "")).is_empty():
			check(bool(item.get("trigger_opens_submenu", false)), "ITEMS '%s' opens submenu on Trigger" % str(item.get("id", "")))
	var menu_ids := ["root", "format", "scene", "view", "picture", "playback", "speed", "subtitles", "audio", "stereo", "audio_tracks", "visuals", "vis_tune", "marks", "rate"]
	for menu_id: String in menu_ids:
		var menu: Dictionary = main._build_radial_menu(menu_id)
		for item: Dictionary in menu.get("items", []):
			if not str(item.get("submenu", "")).is_empty():
				check(bool(item.get("trigger_opens_submenu", true)), "menu '%s' item '%s' defaults to trigger_opens_submenu" % [menu_id, str(item.get("id", ""))])
				check(bool(item.get("trigger_opens_submenu", false)), "menu '%s' item '%s' explicitly sets trigger_opens_submenu" % [menu_id, str(item.get("id", ""))])


func _check_default_and_override(cam: Camera3D, radial_script: GDScript) -> void:
	var rm: Node3D = radial_script.new()
	rm.menu_provider = func(menu_id: String) -> Dictionary:
		if menu_id == "root":
			return {
				"id": "root",
				"title": "Root",
				"items": [
					{"id": "implicit_sub", "label": "Implicit", "submenu": "child"},
					{"id": "explicit_false", "label": "Explicit", "submenu": "child", "trigger_opens_submenu": false},
				],
			}
		return {"id": "child", "title": "Child", "items": [{"id": "leaf", "label": "Leaf"}]}
	root.add_child(rm)
	await frames(2)
	rm.open_wheel(cam, false)
	rm.select_vector(Vector2(0.0, 1.0))
	var implicit_res: Dictionary = rm.trigger_selected()
	check(str(implicit_res.get("kind", "")) == "submenu" and rm.current_menu_id() == "child", "omitted trigger_opens_submenu opens submenu on Trigger")
	rm.go_back()
	rm.select_vector(Vector2(0.0, -1.0))
	var false_res: Dictionary = rm.trigger_selected()
	check(str(false_res.get("kind", "")) == "action" and str(false_res.get("id", "")) == "explicit_false" and rm.current_menu_id() == "root", "explicit trigger_opens_submenu false runs action on Trigger")
	rm.cancel_wheel()
	rm.queue_free()
	await frames(2)


func _check_slice_flows(main: Node, settings: Node, library: Node, test_path: String) -> void:
	var right: XRController3D = main.get_node("Origin/Right")
	var radial: Node3D = main.radial_menu
	var cam: Camera3D = main.camera
	var orig_sticky: bool = settings.radial_sticky
	for sticky in [false, true]:
		var mode := "pinned" if sticky else "unpinned"
		settings.apply("radial_sticky", sticky)
		library.set_favorite(test_path, false)
		right.by_held = true
		right.by_radial_active = true
		right.radial_opened.emit()
		right.global_position = cam.global_position
		_aim_and_press(right, radial, Vector3(-0.22, 0.0, 0.0), "trigger_click")
		check(radial.active and radial.current_menu_id() == "marks" and not library.is_favorite(test_path), "%s Trigger on Favourite opens marks submenu without toggling" % mode)
		_aim_and_press(right, radial, Vector3(0.0, 0.22, 0.0), "trigger_click")
		check(radial.active and radial.current_menu_id() == "marks" and library.is_favorite(test_path), "%s Trigger on marks Favourite toggles favourite live" % mode)
		radial.cancel_wheel()
		right.clear_radial_hold()

		right.by_held = true
		right.by_radial_active = true
		right.radial_opened.emit()
		right.global_position = cam.global_position
		_aim_and_press(right, radial, Vector3(0.0, 0.22, 0.0), "trigger_click")
		check(radial.active and radial.current_menu_id() == "view", "%s Trigger on Recenter opens view submenu" % mode)
		check(str(radial.current_items[0].get("id", "")) == "recenter", "%s view submenu slice 0 is recenter" % mode)
		_aim_and_press(right, radial, Vector3(0.0, 0.22, 0.0), "trigger_click")
		check(radial.active and radial.current_menu_id() == "view", "%s Trigger on view Recenter executes while keeping wheel open" % mode)
		radial.cancel_wheel()
		right.clear_radial_hold()

	settings.apply("radial_sticky", false)
	library.set_favorite(test_path, false)
	radial.open_wheel(cam, false, right)
	radial.select_vector(Vector2(-1.0, 0.0))
	var fav_action: String = radial.confirm_wheel()
	check(fav_action == "favorite" and library.is_favorite(test_path), "hold-and-release on Favourite runs favourite directly")

	radial.open_wheel(cam, false, right)
	radial.select_vector(Vector2(0.0, 1.0))
	var rec_action: String = radial.confirm_wheel()
	check(rec_action == "recenter", "hold-and-release on Recenter returns recenter directly")

	radial.open_wheel(cam, false, right)
	radial.select_vector(Vector2(-1.0, 0.0))
	var grip_res: Dictionary = radial.grip_selected()
	check(str(grip_res.get("kind", "")) == "submenu" and radial.current_menu_id() == "marks", "Grip on Favourite still opens marks submenu")
	check(bool(radial.used_explicit_input) and bool(radial.wheel.used_explicit_input), "enter_submenu mirrors used_explicit_input onto WheelCanvas")
	radial.go_back()
	check(radial.current_menu_id() == "root" and bool(radial.wheel.used_explicit_input), "go_back keeps used_explicit_input mirrored on WheelCanvas for Release Close hint")
	radial.cancel_wheel()
	settings.apply("radial_sticky", orig_sticky)


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	var settings := root.get_node("Settings")
	var library := root.get_node("Library")
	var radial_script: GDScript = load("res://scripts/vr_radial_menu.gd")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	var test_path := "/tmp/vpx_radial_fav_test.mp4"
	var orig_path: String = main.player.current_path
	var orig_fav: bool = library.is_favorite(test_path)
	main.player.current_path = test_path
	_check_menu_flags(main, radial_script)
	await _check_default_and_override(main.camera, radial_script)
	_check_slice_flows(main, settings, library, test_path)
	library.set_favorite(test_path, orig_fav)
	main.player.current_path = orig_path
	print("radial_submenu_consistency: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)
