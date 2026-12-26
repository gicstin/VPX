extends Control

const OVERSCAN_ROWS := 1
const BUILD_BUDGET_USEC := 3000
const MediaCard := preload("res://scripts/media_card.gd")

var columns := 1
var layout := 0
var h_separation := 0
var v_separation := 0
var items := PackedStringArray()
var scroll: ScrollContainer
var build: Callable
var release: Callable
var cell_height: Callable
var built := {}
var _complete_window := Vector2i(-1, -1)
var _retained_focus: Control
var _hidden_empty := false
var _pool: Array[Control] = []
var _live_pool: Array[Control] = []
var _sized := {}
var _pool_text_size := 1.0


func pop_recycled() -> Control:
	while not _live_pool.is_empty():
		var ctrl: Control = _live_pool.pop_back()
		if is_instance_valid(ctrl):
			return ctrl
	while not _pool.is_empty():
		var ctrl: Control = _pool.pop_back()
		if is_instance_valid(ctrl):
			ctrl.visible = true
			return ctrl
	return null


func _flush_live_pool() -> void:
	while not _live_pool.is_empty():
		var ctrl: Control = _live_pool.pop_back()
		if is_instance_valid(ctrl):
			ctrl.visible = false
			_pool.append(ctrl)


func _clear_pool() -> void:
	for ctrl in _live_pool:
		if is_instance_valid(ctrl):
			remove_child(ctrl)
			ctrl.queue_free()
	_live_pool.clear()
	for ctrl in _pool:
		if is_instance_valid(ctrl):
			remove_child(ctrl)
			ctrl.queue_free()
	_pool.clear()
	_sized.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		_hidden_empty = false
		if not items.is_empty():
			set_process(true)


func _wake(_unused: Variant = null) -> void:
	if not items.is_empty():
		set_process(true)


func setup(p_scroll: ScrollContainer, p_columns: int, p_h_separation: int, p_v_separation: int, p_cell_height: Callable, p_build: Callable, p_release: Callable) -> void:
	scroll = p_scroll
	columns = maxi(p_columns, 1)
	h_separation = p_h_separation
	v_separation = p_v_separation
	cell_height = p_cell_height
	build = p_build
	release = p_release
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_EXPAND_FILL
	resized.connect(_relayout)
	if scroll != null:
		var vbar := scroll.get_v_scroll_bar()
		if vbar != null and not vbar.value_changed.is_connected(_wake):
			vbar.value_changed.connect(_wake)
		if not scroll.resized.is_connected(_wake):
			scroll.resized.connect(_wake)
	set_process(false)


func set_items(p_items: PackedStringArray) -> void:
	_complete_window = Vector2i(-1, -1)
	if not built.is_empty():
		var to_drop: Array[int] = []
		for index: int in built:
			if index >= p_items.size() or p_items[index] != items[index]:
				to_drop.append(index)
		for index in to_drop:
			_drop(index)
	items = p_items
	_update_height()
	set_process(not items.is_empty())


func clear() -> void:
	if not built.is_empty():
		for index: int in built.keys():
			_drop(index, false)
	_clear_pool()
	items = PackedStringArray()
	_update_height()
	set_process(false)


func rebuild(key: String) -> void:
	if built.is_empty():
		return
	var to_drop: Array[int] = []
	for index: int in built:
		if items[index] == key:
			to_drop.append(index)
	for index in to_drop:
		_drop(index)
	if not to_drop.is_empty():
		set_process(true)


func is_empty() -> bool:
	return items.is_empty()


func pending() -> bool:
	var cell_w := _cell_width()
	var row_h := float(cell_height.call(cell_w))
	var window := _window_for(row_h)
	for index in range(window.x, window.y):
		if not built.has(index):
			return true
	return false


func _process(_delta: float) -> void:
	sync()


func sync() -> void:
	if items.is_empty() or not is_visible_in_tree() or PerfHelpers.viewport_disabled(self):
		return
	var cell_w := _cell_width()
	var row_h := float(cell_height.call(cell_w))
	var rows := _view_rows_for(row_h)
	var row_total := _row_count()
	var window := Vector2i(maxi(rows.x - OVERSCAN_ROWS, 0) * columns, mini(mini(rows.y + OVERSCAN_ROWS, row_total) * columns, items.size()))
	if window == _complete_window and (_retained_focus == null or _retained_focus.has_focus()):
		return
	_complete_window = Vector2i(-1, -1)
	_retained_focus = null
	var to_drop: Array[int] = []
	for index: int in built:
		if index < window.x or index >= window.y:
			if built[index].has_focus():
				_retained_focus = built[index]
			else:
				to_drop.append(index)
	for index in to_drop:
		_drop(index, true, true)
	var complete := true
	for index in range(window.x, window.y):
		if not built.has(index):
			complete = false
			break
	if complete:
		_flush_live_pool()
		_complete_window = window
		if _retained_focus == null:
			set_process(false)
		return
	var started := Time.get_ticks_usec()
	var step_x := cell_w + h_separation
	var step_y := row_h + v_separation
	var cell_sz := Vector2(cell_w, row_h)
	var vis_start := maxi(rows.x * columns, window.x)
	var vis_end := mini(rows.y * columns, window.y)
	for index in range(vis_start, vis_end):
		if built.has(index):
			continue
		var control: Control = build.call(items[index], self)
		built[index] = control
		var pos := Vector2((index % columns) * step_x, (index / columns) * step_y)
		if control.position != pos:
			control.position = pos
		if _sized.get(control) != cell_sz:
			_sized[control] = cell_sz
			control.size = cell_sz
		if Time.get_ticks_usec() - started > BUILD_BUDGET_USEC:
			_flush_live_pool()
			return
	for index in range(window.x, window.y):
		if (index >= vis_start and index < vis_end) or built.has(index):
			continue
		var control: Control = build.call(items[index], self)
		built[index] = control
		var pos := Vector2((index % columns) * step_x, (index / columns) * step_y)
		if control.position != pos:
			control.position = pos
		if _sized.get(control) != cell_sz:
			_sized[control] = cell_sz
			control.size = cell_sz
		if Time.get_ticks_usec() - started > BUILD_BUDGET_USEC:
			_flush_live_pool()
			return
	_flush_live_pool()
	_complete_window = window
	if _retained_focus == null:
		set_process(false)


func index_of(control: Control) -> int:
	for index: int in built:
		if built[index] == control:
			return index
	return -1


func control_at(index: int) -> Control:
	if index < 0 or index >= items.size():
		return null
	if not built.has(index):
		_complete_window = Vector2i(-1, -1)
		var control: Control = build.call(items[index], self)
		built[index] = control
		_place(index, control)
	return built[index]


func first_built() -> Control:
	var indexes := built.keys()
	if indexes.is_empty():
		return null
	indexes.sort()
	return built[indexes[0]]


func page_rows() -> int:
	if scroll == null:
		return 1
	return maxi(floori(scroll.size.y / maxf(_row_height() + v_separation, 1.0)), 1)


func _build_order(window: Vector2i) -> Array[int]:
	var view := _view_rows()
	var order: Array[int] = []
	for index in range(maxi(view.x * columns, window.x), mini(view.y * columns, window.y)):
		order.append(index)
	for index in range(window.x, window.y):
		if index < view.x * columns or index >= view.y * columns:
			order.append(index)
	return order


func _sync_columns() -> void:
	if layout == MediaCard.Layout.ROW:
		columns = 1
		return
	if size.x <= 0.0:
		return
	var min_card := MediaCard.card_width() * VpxTheme.text_size
	var span := maxf(min_card + h_separation, 160.0)
	var max_cols := 10
	var min_cols := 1 if size.x < min_card * 2.0 + h_separation else 2
	columns = clampi(floori((size.x + h_separation) / span), min_cols, max_cols)


func _cell_width() -> float:
	if size.x <= 0.0:
		return MediaCard.card_width() if layout != MediaCard.Layout.ROW else 1.0
	return maxf((size.x - h_separation * (columns - 1)) / columns, 1.0)


func _row_height() -> float:
	return float(cell_height.call(_cell_width()))


func _row_count() -> int:
	return ceili(items.size() / float(columns))


func _update_height() -> void:
	var rows := _row_count()
	custom_minimum_size.y = maxf(rows * _row_height() + maxi(rows - 1, 0) * v_separation, 0.0)


func _view_rows_for(row_h: float) -> Vector2i:
	var row_total := _row_count()
	if scroll == null:
		return Vector2i(0, row_total)
	var pitch := row_h + v_separation
	if pitch <= 0.0:
		return Vector2i(0, row_total)
	var top := -position.y if get_parent() == scroll else (scroll.get_global_rect().position.y - get_global_rect().position.y)
	var first := floori(top / pitch)
	var last := floori((top + scroll.size.y) / pitch) + 1
	return Vector2i(clampi(first, 0, row_total), clampi(last, 0, row_total))


func _view_rows() -> Vector2i:
	return _view_rows_for(_row_height())


func _window_for(row_h: float) -> Vector2i:
	var rows := _view_rows_for(row_h)
	var first := maxi(rows.x - OVERSCAN_ROWS, 0)
	var last := mini(rows.y + OVERSCAN_ROWS, _row_count())
	return Vector2i(first * columns, mini(last * columns, items.size()))


func _window() -> Vector2i:
	return _window_for(_row_height())


func _place(index: int, control: Control) -> void:
	var width := _cell_width()
	var height := _row_height()
	var cell_sz := Vector2(width, height)
	control.position = Vector2((index % columns) * (width + h_separation), (index / columns) * (height + v_separation))
	_sized[control] = cell_sz
	control.size = cell_sz


func _relayout() -> void:
	if not is_equal_approx(_pool_text_size, VpxTheme.text_size):
		_pool_text_size = VpxTheme.text_size
		_clear_pool()
	_sized.clear()
	_sync_columns()
	_complete_window = Vector2i(-1, -1)
	var width := _cell_width()
	var height := float(cell_height.call(width))
	var cell_sz := Vector2(width, height)
	var rows := _row_count()
	custom_minimum_size.y = maxf(rows * height + maxi(rows - 1, 0) * v_separation, 0.0)
	var step_x := width + h_separation
	var step_y := height + v_separation
	for index: int in built:
		var control: Control = built[index]
		control.position = Vector2((index % columns) * step_x, (index / columns) * step_y)
		_sized[control] = cell_sz
		control.size = cell_sz
	if not items.is_empty():
		set_process(true)


func refresh_profile() -> void:
	_clear_pool()
	if layout == MediaCard.Layout.ROW:
		v_separation = VpxTheme.gap_inner()
	_relayout()


func _drop(index: int, allow_pool := false, keep_visible := false) -> void:
	var control: Control = built[index]
	_complete_window = Vector2i(-1, -1)
	if control == _retained_focus:
		_retained_focus = null
	built.erase(index)
	release.call(items[index], control)
	if allow_pool and _pool.size() + _live_pool.size() < 48 and control.has_method(&"rebind_card") and not control.has_meta("station"):
		if keep_visible:
			_live_pool.append(control)
		else:
			control.visible = false
			_pool.append(control)
		return
	_sized.erase(control)
	remove_child(control)
	control.queue_free()
