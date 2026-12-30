extends Node

const MIN_SIZE := Vector2i(640, 360)
const POLL_INTERVAL := 0.2

var state := {}
var elapsed := 0.0
var active := false
var last_mode := DisplayServer.WINDOW_MODE_WINDOWED
var _mode_cache := DisplayServer.WINDOW_MODE_WINDOWED
var _mode_cache_msec := -1000
var borderless_maximized := false
var mini_active := false
var mini_transition := false
var mini_restore := {}


static func restored_mode(value: Variant) -> int:
	if value is int and value in [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_MAXIMIZED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		return value
	return DisplayServer.WINDOW_MODE_WINDOWED


static func fit_bounds(bounds: Rect2i, usable: Rect2i) -> Rect2i:
	var minimum := MIN_SIZE.min(usable.size)
	var size := bounds.size.clamp(minimum, usable.size)
	return Rect2i(bounds.position.clamp(usable.position, usable.end - size), size)


static func select_screen(saved_screen: Rect2i, bounds: Rect2i, screens: Array[Rect2i], fallback: int) -> int:
	for index in screens.size():
		if screens[index] == saved_screen:
			return index
	var selected := clampi(fallback, 0, screens.size() - 1)
	var overlap := 0
	for index in screens.size():
		var area := screens[index].intersection(bounds).get_area()
		if area > overlap:
			overlap = area
			selected = index
	return selected


func uses_usable_maximize() -> bool:
	return OS.get_name() == "Windows" and DisplayServer.get_name() != "headless" and get_window().borderless


func _window_mode() -> int:
	if DisplayServer.get_name() == "headless":
		return DisplayServer.WINDOW_MODE_WINDOWED
	var now := Time.get_ticks_msec()
	if now - _mode_cache_msec >= 100:
		_mode_cache = DisplayServer.window_get_mode()
		_mode_cache_msec = now
	return _mode_cache


func invalidate_mode_cache() -> void:
	_mode_cache_msec = -1000


func is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var mode := _window_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func is_maximized() -> bool:
	if DisplayServer.get_name() == "headless":
		return borderless_maximized
	var mode := _window_mode()
	if uses_usable_maximize():
		return borderless_maximized and mode == DisplayServer.WINDOW_MODE_WINDOWED
	return mode == DisplayServer.WINDOW_MODE_MAXIMIZED


func logical_mode() -> int:
	if DisplayServer.get_name() == "headless":
		return DisplayServer.WINDOW_MODE_MAXIMIZED if borderless_maximized else DisplayServer.WINDOW_MODE_WINDOWED
	var mode := _window_mode()
	if uses_usable_maximize() and borderless_maximized and mode == DisplayServer.WINDOW_MODE_WINDOWED:
		return DisplayServer.WINDOW_MODE_MAXIMIZED
	return mode


func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	state = Settings.window_session.duplicate(true)
	var screens: Array[Rect2i] = []
	for index in DisplayServer.get_screen_count():
		screens.append(DisplayServer.screen_get_usable_rect(index))
	if screens.is_empty():
		return
	var bounds := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var saved_bounds: Variant = state.get("bounds")
	if saved_bounds is Rect2i and saved_bounds.size.x > 0 and saved_bounds.size.y > 0:
		bounds = saved_bounds
	var saved_screen: Variant = state.get("screen")
	var screen := select_screen(saved_screen if saved_screen is Rect2i else Rect2i(), bounds, screens, DisplayServer.window_get_current_screen())
	var mode := restored_mode(state.get("mode")) if state.has("mode") else DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_current_screen(screen)
	var decorations := (DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()).max(Vector2i.ZERO)
	var inset := (DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()).max(Vector2i.ZERO)
	var usable := Rect2i(screens[screen].position + inset, (screens[screen].size - decorations).max(Vector2i.ONE))
	bounds = fit_bounds(bounds, usable)
	get_window().min_size = MIN_SIZE.min(usable.size)
	DisplayServer.window_set_size(bounds.size)
	DisplayServer.window_set_position(bounds.position)
	state.merge({"bounds": bounds, "screen": screens[screen], "mode": mode}, true)
	if mode == DisplayServer.WINDOW_MODE_MAXIMIZED and uses_usable_maximize():
		_apply_usable_maximize(screen)
	elif mode != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(mode)
	last_mode = mode
	active = true
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	capture(false)
	set_process(true)


func _usable_maximize_rect(screen: int) -> Rect2i:
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var full := Rect2i(DisplayServer.screen_get_position(screen), DisplayServer.screen_get_size(screen))
	if usable == full:
		usable.size.y = maxi(usable.size.y - 1, 1)
	return usable


func _apply_usable_maximize(screen: int) -> void:
	var target := _usable_maximize_rect(screen)
	borderless_maximized = true
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_position(target.position)
	DisplayServer.window_set_size(target.size)
	get_window().size = target.size


func _normal_bounds_for_screen(usable: Rect2i) -> Rect2i:
	var saved_bounds: Variant = state.get("bounds")
	if saved_bounds is Rect2i and saved_bounds.size.x > 0 and saved_bounds.size.y > 0:
		return fit_bounds(saved_bounds, usable)
	var default_size := Vector2i(1280, 720).min(usable.size)
	return fit_bounds(Rect2i(usable.position + (usable.size - default_size) / 2, default_size), usable)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < POLL_INTERVAL:
		return
	elapsed = 0.0
	capture()


func capture(include_bounds := true) -> void:
	if not active or mini_transition:
		return
	if mini_active:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			state["mini_screen"] = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			state["mini_bounds"] = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
			_save_state()
		return
	var raw_mode := DisplayServer.window_get_mode()
	_mode_cache = raw_mode
	_mode_cache_msec = Time.get_ticks_msec()
	if raw_mode == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	if uses_usable_maximize() and borderless_maximized:
		if raw_mode != DisplayServer.WINDOW_MODE_WINDOWED:
			borderless_maximized = false
		else:
			var current_usable := _usable_maximize_rect(DisplayServer.window_get_current_screen())
			var current_rect := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
			if abs(current_rect.position.x - current_usable.position.x) > 4 or abs(current_rect.position.y - current_usable.position.y) > 4 or abs(current_rect.size.x - current_usable.size.x) > 4 or abs(current_rect.size.y - current_usable.size.y) > 4:
				borderless_maximized = false
	var mode := logical_mode()
	var mode_changed := mode != last_mode
	last_mode = mode
	state["mode"] = restored_mode(mode)
	state["screen"] = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	if include_bounds and not mode_changed and mode == DisplayServer.WINDOW_MODE_WINDOWED:
		state["bounds"] = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	_save_state(mode_changed)


func _save_state(flush := false) -> void:
	if Settings.window_session != state:
		Settings.window_session = state.duplicate(true)
		Settings.save_config()
		if flush:
			Settings.flush()


func minimize() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


func set_maximized(maximized: bool) -> void:
	if mini_active or mini_transition or Engine.is_embedded_in_editor():
		return
	if DisplayServer.get_name() == "headless":
		borderless_maximized = maximized
		return
	if uses_usable_maximize():
		if maximized:
			if not borderless_maximized and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
				state["bounds"] = Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
			var screen := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen)
			_apply_usable_maximize(screen)
			last_mode = DisplayServer.WINDOW_MODE_MAXIMIZED
			state["mode"] = DisplayServer.WINDOW_MODE_MAXIMIZED
			state["screen"] = usable
			_save_state(true)
		else:
			borderless_maximized = false
			var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var target := _normal_bounds_for_screen(usable)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_position(target.position)
			DisplayServer.window_set_size(target.size)
			get_window().size = target.size
			last_mode = DisplayServer.WINDOW_MODE_WINDOWED
			state["mode"] = DisplayServer.WINDOW_MODE_WINDOWED
			state["screen"] = usable
			state["bounds"] = target
			_save_state(true)
		return
	capture()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if maximized else DisplayServer.WINDOW_MODE_WINDOWED)
	invalidate_mode_cache()
	capture(false)


func toggle_maximize() -> void:
	set_maximized(not is_maximized())


func restore_for_drag(anchor_ratio: float, grab_y: float) -> void:
	if not uses_usable_maximize() or not borderless_maximized:
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var target := _normal_bounds_for_screen(usable)
	var cursor := DisplayServer.mouse_get_position()
	var x := clampi(cursor.x - roundi(float(target.size.x) * clampf(anchor_ratio, 0.05, 0.95)), usable.position.x, maxi(usable.position.x, usable.end.x - target.size.x))
	var y := clampi(cursor.y - roundi(grab_y), usable.position.y, maxi(usable.position.y, usable.end.y - target.size.y))
	borderless_maximized = false
	last_mode = DisplayServer.WINDOW_MODE_WINDOWED
	state["mode"] = DisplayServer.WINDOW_MODE_WINDOWED
	state["screen"] = usable
	state["bounds"] = Rect2i(Vector2i(x, y), target.size)
	DisplayServer.window_set_size(target.size)
	DisplayServer.window_set_position(Vector2i(x, y))
	get_window().size = target.size
	_save_state(true)


func toggle_fullscreen() -> void:
	if mini_active or mini_transition:
		return
	capture()
	var fullscreen := is_fullscreen()
	borderless_maximized = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	invalidate_mode_cache()
	capture(false)
	if fullscreen and active:
		var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var bounds := fit_bounds(state["bounds"], usable)
		for frame in 3:
			if not is_inside_tree():
				return
			await get_tree().process_frame
			if not is_inside_tree() or mini_active or mini_transition or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				return
			DisplayServer.window_set_size(bounds.size)
			DisplayServer.window_set_position(bounds.position)
		get_window().size = bounds.size


func _notification(what: int) -> void:
	if active and what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]:
		capture()
		Settings.flush()


func mini_target_screen() -> int:
	var screens: Array[Rect2i] = []
	for index in DisplayServer.get_screen_count():
		screens.append(DisplayServer.screen_get_usable_rect(index))
	if screens.is_empty():
		return DisplayServer.window_get_current_screen()
	var saved_bounds: Variant = state.get("mini_bounds")
	var saved_screen: Variant = state.get("mini_screen")
	var valid_bounds: Rect2i = saved_bounds if saved_bounds is Rect2i and saved_bounds.size.x > 0 and saved_bounds.size.y > 0 else Rect2i()
	return select_screen(saved_screen if saved_screen is Rect2i else Rect2i(), valid_bounds, screens, DisplayServer.window_get_current_screen())


func enter_mini(ui_scale := 1.0, logical_size := Vector2(480, 344)) -> bool:
	if mini_active or mini_transition or not active:
		return false
	if DisplayServer.get_screen_count() <= 0:
		return false
	capture()
	mini_restore = {"mode": logical_mode(), "bounds": state["bounds"], "screen": DisplayServer.window_get_current_screen(), "minimum": get_window().min_size, "borderless": get_window().borderless, "top": get_window().always_on_top, "unresizable": get_window().unresizable, "maximum": get_window().max_size, "transparent": get_window().transparent, "transparent_bg": get_window().transparent_bg}
	borderless_maximized = false
	mini_transition = true
	mini_active = true
	state["mini_active"] = true
	_save_state(true)
	get_window().mode = Window.MODE_WINDOWED
	if not is_inside_tree():
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return false
	await get_tree().process_frame
	if not is_inside_tree():
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return false
	await get_tree().process_frame
	if not is_inside_tree():
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return false
	var screen_count := DisplayServer.get_screen_count()
	var screen := mini_target_screen() if screen_count > 0 else -1
	var usable := DisplayServer.screen_get_usable_rect(screen) if screen >= 0 else Rect2i()
	if screen < 0 or usable.size.x <= 0 or usable.size.y <= 0:
		var restore_mode := restored_mode(mini_restore["mode"])
		if screen_count > 0 and restore_mode == DisplayServer.WINDOW_MODE_MAXIMIZED and uses_usable_maximize():
			_apply_usable_maximize(clampi(int(mini_restore["screen"]), 0, screen_count - 1))
		else:
			get_window().mode = restore_mode as Window.Mode
		last_mode = restore_mode
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return false
	get_window().borderless = true
	get_window().always_on_top = bool(state.get("mini_pinned", true))
	DisplayServer.window_set_current_screen(screen)
	var target := Vector2i((logical_size * ui_scale).round()).min(usable.size)
	var saved: Variant = state.get("mini_bounds")
	var margin := Vector2i((Vector2(24, 24) * ui_scale).round())
	var position: Vector2i = saved.position if saved is Rect2i and saved.size.x > 0 and saved.size.y > 0 else usable.end - target - margin
	get_window().min_size = Vector2i.ZERO
	get_window().max_size = Vector2i.ZERO
	get_window().size = target
	get_window().min_size = target
	get_window().max_size = target
	get_window().unresizable = true
	get_window().position = position.clamp(usable.position, usable.end - target)
	await get_tree().process_frame
	mini_transition = false
	return true


func leave_mini() -> void:
	if not mini_active or mini_transition:
		return
	capture()
	mini_transition = true
	get_window().mode = Window.MODE_WINDOWED
	get_window().max_size = Vector2i.ZERO
	get_window().min_size = Vector2i.ZERO
	get_window().unresizable = mini_restore["unresizable"]
	get_window().always_on_top = mini_restore["top"]
	get_window().transparent = mini_restore["transparent"]
	get_window().transparent_bg = mini_restore["transparent_bg"]
	get_window().borderless = mini_restore["borderless"]
	var screen_count := DisplayServer.get_screen_count()
	if screen_count <= 0:
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return
	var screen := clampi(int(mini_restore["screen"]), 0, screen_count - 1)
	DisplayServer.window_set_current_screen(screen)
	var usable := DisplayServer.screen_get_usable_rect(screen)
	get_window().min_size = Vector2i(mini_restore["minimum"]).min(usable.size)
	var bounds := fit_bounds(mini_restore["bounds"], usable)
	get_window().size = bounds.size
	get_window().position = bounds.position
	if is_inside_tree():
		await get_tree().process_frame
	if is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		mini_active = false
		mini_transition = false
		state["mini_active"] = false
		_save_state(true)
		return
	get_window().max_size = mini_restore["maximum"]
	var target_mode := restored_mode(mini_restore["mode"])
	if target_mode == DisplayServer.WINDOW_MODE_MAXIMIZED and uses_usable_maximize():
		_apply_usable_maximize(screen)
	else:
		borderless_maximized = false
		get_window().mode = target_mode as Window.Mode
	last_mode = target_mode
	mini_active = false
	mini_transition = false
	state["mini_active"] = false
	_save_state(true)


func pin_mini(pinned: bool) -> void:
	if not mini_active:
		return
	get_window().always_on_top = pinned
	state["mini_pinned"] = pinned
	_save_state()
