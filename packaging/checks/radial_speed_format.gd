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


func _find_item(menu: Dictionary, item_id: String) -> Dictionary:
	for item: Dictionary in menu.get("items", []):
		if str(item.get("id", "")) == item_id:
			return item
	return {}


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return

	var radial_script: GDScript = load("res://scripts/vr_radial_menu.gd")
	var cases := [
		[0.25, "0.25×"],
		[0.5, "0.5×"],
		[0.75, "0.75×"],
		[1.0, "1×"],
		[1.25, "1.25×"],
		[1.5, "1.5×"],
		[1.75, "1.75×"],
		[2.0, "2×"],
		[0.0, "0×"],
		[-0.001, "0×"],
		[NAN, "1×"],
	]
	for pair in cases:
		var got: String = radial_script.format_speed(float(pair[0]))
		check(got == str(pair[1]), "format_speed(%s) == %s (got %s)" % [str(pair[0]), pair[1], got])

	var settings := root.get_node("Settings")
	settings.hide_menu_on_play = false
	settings.face_on_open = false

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(4)

	var expected_speed_labels := ["0.5×", "0.75×", "1×", "1.25×", "1.5×", "2×"]
	var menu_speeds := [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

	for spd: float in [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]:
		settings.apply("playback_speed", spd)
		var fmt: String = radial_script.format_speed(spd)

		var speed_menu: Dictionary = main._build_radial_menu("speed")
		var labels: Array = []
		var active_match := true
		for item: Dictionary in speed_menu["items"]:
			labels.append(str(item["label"]))
			var item_spd := float(str(item["id"]).trim_prefix("speed:"))
			var expect_active := is_equal_approx(spd, item_spd)
			if bool(item["active"]) != expect_active:
				active_match = false
		check(labels == expected_speed_labels, "speed submenu labels clean at %s (got %s)" % [fmt, str(labels)])
		check(str(speed_menu["subtitle"]) == fmt, "speed submenu subtitle is %s (got %s)" % [fmt, speed_menu["subtitle"]])
		check(active_match or not (spd in menu_speeds), "speed submenu active state matches %s" % fmt)

		var playback_menu: Dictionary = main._build_radial_menu("playback")
		var speed_item := _find_item(playback_menu, "speed")
		check(str(speed_item.get("badge", "")) == fmt, "playback speed badge is %s (got %s)" % [fmt, speed_item.get("badge", "")])
		check(bool(speed_item.get("active", false)) == (not is_equal_approx(spd, 1.0)), "playback speed active state at %s" % fmt)

		main.player.paused = false
		var root_playing: Dictionary = main._build_radial_menu("root")
		var play_item := _find_item(root_playing, "play_pause")
		var expect_root_badge := "Playing" if is_equal_approx(spd, 1.0) else fmt
		check(str(play_item.get("badge", "")) == expect_root_badge, "root play badge playing at %s is %s (got %s)" % [fmt, expect_root_badge, play_item.get("badge", "")])

		main.player.paused = true
		var root_paused: Dictionary = main._build_radial_menu("root")
		var paused_item := _find_item(root_paused, "play_pause")
		check(str(paused_item.get("badge", "")) == "Paused", "root play badge paused at %s is Paused (got %s)" % [fmt, paused_item.get("badge", "")])

	main.player.paused = false
	settings.apply("playback_speed", 1.25)

	var fmt_re := RegEx.create_from_string("%[-+0#]*\\d*(?:\\.\\d+)?[a-zA-Z]")
	var menu_ids := ["root", "format", "scene", "view", "picture", "playback", "speed", "subtitles", "audio", "stereo", "audio_tracks", "visuals", "vis_tune", "marks", "rate"]
	for menu_id: String in menu_ids:
		var menu: Dictionary = main._build_radial_menu(menu_id)
		var bad: Array = []
		for field in ["title", "subtitle"]:
			var text := str(menu.get(field, ""))
			if fmt_re.search(text) != null:
				bad.append("%s=%s" % [field, text])
		for item: Dictionary in menu.get("items", []):
			for field in ["label", "badge"]:
				var text := str(item.get(field, ""))
				if fmt_re.search(text) != null:
					bad.append("%s.%s=%s" % [str(item.get("id", "")), field, text])
		check(bad.is_empty(), "menu '%s' has no raw format specifiers (%s)" % [menu_id, ", ".join(bad)])

	var rm: Node3D = main.radial_menu
	rm.open_wheel(main.camera)
	await frames(2)
	check(rm.enter_submenu("playback"), "Quick Wheel enters playback submenu")
	check(rm.enter_submenu("speed"), "Quick Wheel enters speed submenu")
	await frames(2)
	var wheel_labels: Array = []
	for item: Dictionary in rm.wheel.items:
		wheel_labels.append(str(item["label"]))
	check(wheel_labels == expected_speed_labels, "WheelCanvas speed items match %s (got %s)" % [str(expected_speed_labels), str(wheel_labels)])
	check(rm.wheel.subtitle == "1.25×", "WheelCanvas speed subtitle is 1.25× (got %s)" % rm.wheel.subtitle)
	rm.cancel_wheel()

	main.panel.visible = false
	main.player.current_path = "test.mp4"
	main.osd.sticky = false
	main._run_radial_action("speed:1.25")
	check(is_equal_approx(settings.playback_speed, 1.25), "action speed:1.25 sets playback_speed to 1.25")
	check(main.osd.title_label.text == "Speed 1.25×", "action speed:1.25 shows 'Speed 1.25×' (got '%s')" % main.osd.title_label.text)

	main._run_radial_action("speed")
	check(is_equal_approx(settings.playback_speed, 1.5), "action speed cycles playback_speed to 1.5")
	check(main.osd.title_label.text == "Speed 1.5×", "action speed shows 'Speed 1.5×' (got '%s')" % main.osd.title_label.text)

	print("radial_speed_format: %d checks, %d failures" % [checks, failures])
	main.queue_free()
	await frames(2)
	quit(1 if failures else 0)
