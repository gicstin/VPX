extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func frames() -> void:
	for i in 3:
		await process_frame


func _motion(position: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	return event


func _run() -> void:
	create_timer(45).timeout.connect(func() -> void: quit(2))
	var settings := root.get_node("Settings")
	settings.last_file = ""
	var library := root.get_node("Library")
	library.entries = {}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames()
	var ui = main.ui
	var player: Node = main.player
	player.current_path = "hover-test.mp4"
	library.set_pref(player.current_path, "bookmarks", [30.0])
	player.rename_bookmark(30.0, "Opening")
	await frames()
	ui.set_process(false)
	ui.seek_slider.editable = true
	ui.seek_slider.max_value = 100.0
	ui.marks.show_marks(100.0, 0.0, [], [30.0], Vector2(-1.0, -1.0))
	var marks = ui.marks
	var x: float = marks._x(30.0)
	var origin: Vector2 = ui.seek_slider.get_global_rect().position
	var y: float = origin.y + ui.seek_slider.size.y * 0.5
	check(marks.size.x > 100.0 and x > 50.0, "seek marks laid out to full slider width")
	ui._on_seek_hover(_motion(Vector2(5.0, y - origin.y)))
	await frames()
	check(ui.seek_bubble.visible, "bubble shows on plain slider hover")
	ui._on_seek_hover(_motion(Vector2(x - 20.0, y - origin.y)))
	await frames()
	marks._gui_input(_motion(Vector2(x - 8.0, y - origin.y)))
	await frames()
	print("bubble: ", ui.bubble_label.text, " visible ", ui.seek_bubble.visible)
	check(ui.seek_bubble.visible and "Opening" in ui.bubble_label.text, "bookmark name shows on hover without click")
	marks._gui_input(_motion(Vector2(x, y - origin.y)))
	await frames()
	check(ui.seek_bubble.visible and "Opening" in ui.bubble_label.text, "name stays on marker")
	ui._on_seek_hover(_motion(Vector2(x + 4.0, y - origin.y)))
	check(ui.seek_bubble.visible and "Opening" in ui.bubble_label.text, "slider hover near marker snaps to its name")
	ui._on_seek_hover(_motion(Vector2(maxf(x - 60.0, 4.0), y - origin.y)))
	check(ui.seek_bubble.visible and not "Opening" in ui.bubble_label.text, "before marker shows plain time")
	# Verify VR pointer SubViewport hover path (push_motion into UIViewport)
	var controller = main.get_node("Origin/Right")
	controller.target_viewport = main.ui_viewport
	var vp_size := Vector2(main.ui_viewport.size_2d_override if main.ui_viewport.size_2d_override != Vector2i.ZERO else main.ui_viewport.size)
	var mark_uv := Vector2((origin.x + x) / vp_size.x, y / vp_size.y)
	ui.seek_bubble.visible = false
	controller._push_motion(mark_uv)
	await frames()
	check(controller.hovered_viewport == main.ui_viewport, "VR pointer notifies SubViewport mouse_entered")
	check(ui.seek_bubble.visible and "Opening" in ui.bubble_label.text, "VR pointer hover shows bookmark name without click")
	controller._push_motion(Vector2(-1, -1))
	await frames()
	check(controller.hovered_viewport == null, "VR pointer notifies SubViewport mouse_exited on leave")
	# Verify VRSeekBar SeekMarks geometry and hit-testing (non-interactive marks must keep BAR_RECT bounds)
	var vr_bar = load("res://scripts/vr_seek_bar.gd").new()
	vr_bar.player = player
	vr_bar.previews = ui.previews
	main.add_child(vr_bar)
	await frames()
	check(is_equal_approx(vr_bar.marks.position.x, vr_bar.BAR_RECT.position.x) and is_equal_approx(vr_bar.marks.size.x, vr_bar.BAR_RECT.size.x), "VRSeekBar marks keep BAR_RECT position and width")
	vr_bar.marks.show_marks(100.0, 0.0, [], [70.0], Vector2(-1.0, -1.0))
	var bar_x70: float = 0.7 * vr_bar.BAR_RECT.size.x
	check(is_equal_approx(vr_bar.marks.bookmark_at(Vector2(bar_x70, vr_bar.marks.size.y * 0.5)), 70.0), "VRSeekBar snaps accurately to late-timeline markers")
	vr_bar.queue_free()
	ui.set_process(true)
	main.queue_free()
	await frames()
	print("marker hover: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
