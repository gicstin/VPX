extends Stepper

var pending := false
var settle := 0.0
var dragging := false


func _has_slider() -> bool:
	return not compact


func _build_slider() -> HSlider:
	var bar := HSlider.new()
	bar.min_value = _slider_value(min_value)
	bar.max_value = _slider_value(max_value)
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(140, _hit_size())
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.value = _slider_value(float(read()))
	bar.value_changed.connect(func(next: float) -> void:
		pending = true
		settle = 0.0
		set_process(true)
		_preview(exp(next) if setting == &"picture_zoom" else next))
	bar.drag_started.connect(func() -> void: dragging = true)
	bar.drag_ended.connect(func(_changed: bool) -> void:
		dragging = false
		_commit())
	bar.focus_exited.connect(func() -> void:
		if pending:
			_commit())
	return bar


func _build() -> void:
	super._build()
	if setting == &"picture_zoom":
		Settings.zoom_changed.connect(func(_snap: bool) -> void:
			if not _on_shown_page():
				stale = true
				return
			_pull())
	else:
		Settings.screen_size_changed.connect(func() -> void:
			if not _on_shown_page():
				stale = true
				return
			_pull())
	set_process(false)


func _bind_hold(button: Button, dir: int) -> void:
	button.button_down.connect(func() -> void:
		direction = dir
		hold_time = 0.0
		nudge(dir * step))
	button.button_up.connect(_release)
	button.mouse_exited.connect(_release)


func _process(delta: float) -> void:
	var viewport := get_viewport() as SubViewport
	if not is_visible_in_tree() or (viewport != null and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED):
		if direction != 0 or pending:
			dragging = false
			_release()
		set_process(false)
		return
	if direction == 0:
		if pending:
			settle += delta
			if settle > 0.25 and not dragging:
				pending = false
				_commit()
				set_process(false)
		else:
			set_process(false)
		return
	hold_time += delta
	if hold_time < REPEAT_DELAY:
		return
	if setting == &"picture_zoom":
		_preview(Settings.picture_zoom * exp(direction * Settings.ZOOM_RATE * delta))
	else:
		_preview(Settings.screen_size + direction * Settings.SCREEN_SIZE_RATE * delta)


func nudge(amount: float) -> void:
	pending = true
	settle = 0.0
	set_process(true)
	_preview(Settings.picture_zoom * exp(amount) if setting == &"picture_zoom" else Settings.screen_size + amount)


func _release() -> void:
	var active := direction != 0 or pending
	super._release()
	if active:
		_commit()


func _pull() -> void:
	show_value(float(read()))


func _sync_slider() -> void:
	if slider != null:
		slider.set_value_no_signal(_slider_value(value))


func _slider_value(next: float) -> float:
	return log(next) if setting == &"picture_zoom" else next


func _preview(next: float) -> void:
	if setting == &"picture_zoom":
		Settings.preview_zoom(next)
	else:
		Settings.preview_screen_size(next)


func _commit() -> void:
	pending = false
	if setting == &"picture_zoom":
		Settings.commit_zoom()
	else:
		Settings.commit()
