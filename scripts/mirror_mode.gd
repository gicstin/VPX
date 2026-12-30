extends SubViewport

var button: Button
var screen_rect := Rect2()
var held := false
var hovered := false


func _ready() -> void:
	disable_3d = true
	gui_disable_input = false
	size = Vector2i(200, 56)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	button = Button.new()
	button.text = "Exit VR"
	button.icon = VpxTheme.icon("screen")
	button.theme = VpxTheme.build()
	add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.viewport_set_parent_viewport(get_viewport_rid(), RID())
	var window := get_window()
	if window != null:
		window.size_changed.connect(_update_layout)
	set_process(false)
	_update_layout()


func _process(_delta: float) -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and (hovered or held):
		if held:
			var move_out := InputEventMouseMotion.new()
			move_out.position = Vector2(-1, -1)
			move_out.global_position = move_out.position
			push_input(move_out, true)
			var cancel_press := InputEventMouseButton.new()
			cancel_press.button_index = MOUSE_BUTTON_LEFT
			cancel_press.pressed = false
			cancel_press.position = Vector2(-1, -1)
			cancel_press.global_position = cancel_press.position
			push_input(cancel_press, true)
			held = false
		render_target_update_mode = SubViewport.UPDATE_ONCE
		_set_hovered(false)


func _set_hovered(inside: bool) -> void:
	if inside == hovered:
		return
	hovered = inside
	if hovered:
		notify_mouse_entered()
	else:
		notify_mouse_exited()
		render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_layout() -> void:
	size = Vector2i(Vector2(200, 56).max(button.get_combined_minimum_size()).ceil())
	var window := DisplayServer.window_get_size()
	var rect := Rect2(Vector2(maxi(window.x - size.x - 16, 0), 16), Vector2(size))
	if rect == screen_rect:
		return
	screen_rect = rect
	render_target_update_mode = SubViewport.UPDATE_ONCE
	if DisplayServer.get_name() != "headless":
		var window_node := get_window()
		if window_node != null:
			RenderingServer.viewport_attach_to_screen(get_viewport_rid(), screen_rect, window_node.get_window_id())


func handle_input(event: InputEvent) -> bool:
	var mouse := event as InputEventMouse
	if mouse == null:
		return false
	var inside := screen_rect.has_point(mouse.position)
	var consumed := inside or held
	if mouse is InputEventMouseMotion:
		if not consumed:
			_set_hovered(false)
			return false
		if inside:
			_set_hovered(true)
	if mouse is InputEventMouseButton:
		if mouse.button_index != MOUSE_BUTTON_LEFT or not consumed:
			return false
		if inside:
			_set_hovered(true)
		held = mouse.pressed
	var forwarded := mouse.duplicate() as InputEventMouse
	forwarded.position -= screen_rect.position
	forwarded.global_position = forwarded.position
	push_input(forwarded, true)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	return consumed
