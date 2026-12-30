extends Control

signal mark_hovered(time: float)
signal mark_selected(time: float)

const BOOKMARK_COLOR := VpxTheme.FAVORITE
const SESSION_COLOR := VpxTheme.MUTED
const TICK_WIDTH := 4.0
const TICK_HEIGHT := 14.0
const BOOKMARK_GRAB := 13.0
const CHAPTER_GRAB := 11.0
const AUTO_GRAB := 10.0
const SCENE_GRAB := 5.0
const STICKY_PAD := 8.0
const PIN_HALF := 8.0
const PIN_HOVER_HALF := 10.0

var length := 0.0
var inset := 0.0
var chapters: Array = []
var bookmarks: Array = []
var loop := Vector2(-1.0, -1.0)
var session_start := -1.0
var last_jump := -1.0
var jump_marks: Array = []
var filter_segments: Array = []
var scenes: Array = []
var hovered := -1.0
var hovered_bookmark := false
var interactive := true
var _tri_pts := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if interactive else CURSOR_ARROW
	if interactive:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_exited.connect(func() -> void:
		if hovered >= 0.0 or hovered_bookmark:
			hovered = -1.0
			hovered_bookmark = false
			queue_redraw())


func _grab_scale() -> float:
	return 1.5 if VpxTheme.is_vr() else 1.0


func set_hover(time: float, is_bookmark := false) -> bool:
	var next_time := time if time >= 0.0 else -1.0
	var next_bm := is_bookmark and next_time >= 0.0
	if is_equal_approx(hovered, next_time) and hovered_bookmark == next_bm:
		return false
	hovered = next_time
	hovered_bookmark = next_bm
	queue_redraw()
	return true


func _row_height() -> float:
	if not interactive:
		return maxf(size.y, TICK_HEIGHT + 4.0)
	var parent := get_parent() as Control
	var height := maxf(size.y, parent.size.y) if parent != null else size.y
	return maxf(height, TICK_HEIGHT + 4.0)


func _in_band(point: Vector2) -> bool:
	return length > 0.0 and point.y >= 0.0 and point.y <= _row_height()


func _on_handle(point: Vector2) -> bool:
	var slider := get_parent() as Range
	if slider == null or not slider.editable:
		return false
	var grabber: Texture2D = slider.get_theme_icon("grabber")
	var half := (grabber.get_width() * 0.5 if grabber != null else 8.0) + 1.0
	return absf(point.x - _x(float(slider.value))) <= half


func bookmark_at(point: Vector2) -> float:
	if not _in_band(point) or _on_handle(point):
		return -1.0
	var nearest := -1.0
	var distance := BOOKMARK_GRAB * _grab_scale()
	for time: float in bookmarks:
		var delta := absf(point.x - _x(time))
		if delta < distance:
			nearest = time
			distance = delta
	return nearest


func chapter_at(point: Vector2) -> float:
	if not _in_band(point) or _on_handle(point):
		return -1.0
	var nearest := -1.0
	var distance := CHAPTER_GRAB * _grab_scale()
	for chapter: Dictionary in chapters:
		var start := float(chapter["start"])
		if start <= 0.5:
			continue
		var delta := absf(point.x - _x(start))
		if delta < distance:
			nearest = start
			distance = delta
	return nearest


func _all_jumps() -> Array:
	if not jump_marks.is_empty():
		return jump_marks
	if last_jump >= 0.0:
		return [last_jump]
	return []


func auto_at(point: Vector2) -> float:
	if not _in_band(point) or _on_handle(point):
		return -1.0
	var nearest := -1.0
	var distance := AUTO_GRAB * _grab_scale()
	var candidates: Array = []
	if session_start >= 0.0:
		candidates.append(session_start)
	for jump: float in _all_jumps():
		if jump >= 0.0:
			candidates.append(jump)
	for time: float in candidates:
		var delta := absf(point.x - _x(time))
		if delta < distance:
			nearest = time
			distance = delta
	return nearest


func scene_at(point: Vector2) -> float:
	if not _in_band(point) or _on_handle(point):
		return -1.0
	var nearest := -1.0
	var distance := SCENE_GRAB * _grab_scale()
	for time: float in scenes:
		var delta := absf(point.x - _x(time))
		if delta < distance:
			nearest = time
			distance = delta
	return nearest


func mark_at(point: Vector2) -> float:
	var bookmark := bookmark_at(point)
	if bookmark >= 0.0:
		return bookmark
	var chapter := chapter_at(point)
	if chapter >= 0.0:
		return chapter
	var auto := auto_at(point)
	return auto if auto >= 0.0 else scene_at(point)


func _grab(bookmark: bool) -> float:
	return (BOOKMARK_GRAB if bookmark else CHAPTER_GRAB) * _grab_scale()


func _has_point(point: Vector2) -> bool:
	if not interactive or not _in_band(point) or _on_handle(point):
		return false
	if hovered >= 0.0 and absf(point.x - _x(hovered)) <= _grab(hovered_bookmark) + STICKY_PAD * _grab_scale():
		return true
	return mark_at(point) >= 0.0


func near_pointer(pointer: Vector2, pad_y := 10.0) -> bool:
	return pointer.x >= 0.0 and get_global_rect().grow_individual(0.0, pad_y, 0.0, pad_y).has_point(pointer)


func snap_at(point: Vector2) -> Dictionary:
	var bookmark := bookmark_at(point)
	var time := bookmark
	if time < 0.0:
		time = chapter_at(point)
	if time < 0.0:
		time = auto_at(point)
	if time < 0.0:
		time = scene_at(point)
	if time < 0.0 and hovered >= 0.0 and _in_band(point) and not _on_handle(point) and absf(point.x - _x(hovered)) <= _grab(hovered_bookmark) + STICKY_PAD * _grab_scale():
		time = hovered
		bookmark = hovered if hovered_bookmark else -1.0
	return {"time": time, "bookmark": bookmark >= 0.0}


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	var mouse := event as InputEventMouse
	if mouse == null:
		return
	var snap := snap_at(mouse.position)
	var time: float = float(snap.time)
	var is_bookmark: bool = bool(snap.bookmark)
	if time < 0.0:
		if hovered >= 0.0 or hovered_bookmark:
			hovered = -1.0
			hovered_bookmark = false
			queue_redraw()
		return
	if event is InputEventMouseMotion:
		hovered = time
		hovered_bookmark = is_bookmark
		queue_redraw()
		mark_hovered.emit(time)
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if button.pressed:
			mark_selected.emit(time)


func show_marks(p_length: float, p_inset: float, p_chapters: Array, p_bookmarks: Array, p_loop: Vector2, p_session_start := -1.0, p_jumps: Variant = -1.0, p_scenes: Array = [], p_filter_segments: Array = []) -> void:
	var next_jumps: Array
	var next_last := -1.0
	if p_jumps is Array:
		next_jumps = p_jumps
		next_last = float(next_jumps[-1]) if not next_jumps.is_empty() else -1.0
	else:
		next_last = float(p_jumps)
		next_jumps = [next_last] if next_last >= 0.0 else []
	if is_equal_approx(length, p_length) and is_equal_approx(inset, p_inset) and loop.is_equal_approx(p_loop) and is_equal_approx(session_start, p_session_start) and is_equal_approx(last_jump, next_last) and chapters == p_chapters and bookmarks == p_bookmarks and jump_marks == next_jumps and scenes == p_scenes and filter_segments == p_filter_segments:
		return
	length = p_length
	inset = p_inset
	chapters = p_chapters.duplicate()
	bookmarks = p_bookmarks.duplicate()
	loop = p_loop
	session_start = p_session_start
	last_jump = next_last
	jump_marks = next_jumps.duplicate()
	scenes = p_scenes.duplicate()
	filter_segments = p_filter_segments.duplicate()
	if hovered >= 0.0 and not _has_mark(hovered, hovered_bookmark):
		hovered = -1.0
		hovered_bookmark = false
	queue_redraw()


func _has_mark(time: float, is_bookmark: bool) -> bool:
	if length <= 0.0 or time < 0.0:
		return false
	if is_bookmark:
		for bm: float in bookmarks:
			if is_equal_approx(bm, time):
				return true
		return false
	for ch: Dictionary in chapters:
		if is_equal_approx(float(ch["start"]), time):
			return true
	if session_start >= 0.0 and is_equal_approx(session_start, time):
		return true
	for jt: float in _all_jumps():
		if is_equal_approx(jt, time):
			return true
	for sc: float in scenes:
		if is_equal_approx(sc, time):
			return true
	return false


func _x(time: float) -> float:
	return inset + clampf(time / maxf(length, 0.001), 0.0, 1.0) * maxf(size.x - inset * 2.0, 0.0)


func _hovering(time: float, bookmark: bool) -> bool:
	return hovered_bookmark == bookmark and is_equal_approx(hovered, time)


func _draw() -> void:
	if not is_finite(length) or length <= 0.0:
		return
	var middle := _row_height() * 0.5
	if not filter_segments.is_empty():
		for seg: Dictionary in filter_segments:
			var x0 := _x(float(seg["start"]))
			var x1 := _x(float(seg["end"]))
			draw_rect(Rect2(x0, middle - TICK_HEIGHT * 0.5, maxf(x1 - x0, TICK_WIDTH), TICK_HEIGHT), Color(BOOKMARK_COLOR, 0.32))
	if loop.x >= 0.0:
		var end := loop.y if loop.y >= 0.0 else loop.x
		draw_rect(Rect2(_x(loop.x), middle - TICK_HEIGHT * 0.5, maxf(_x(end) - _x(loop.x), TICK_WIDTH), TICK_HEIGHT), Color(VpxTheme.ACCENT, 0.35))
		for time: float in [loop.x, end]:
			_tick(time, VpxTheme.ACCENT_HOVER, TICK_WIDTH)
	for chapter: Dictionary in chapters:
		var start := float(chapter["start"])
		if start <= 0.5:
			continue
		var active := _hovering(start, false)
		_tick(start, VpxTheme.ACCENT_HOVER if active else VpxTheme.TEXT, 7.0 if active else TICK_WIDTH)
	for time: float in bookmarks:
		if not is_finite(time) or time < 0.0:
			continue
		var x := _x(time)
		var half := PIN_HOVER_HALF if _hovering(time, true) else PIN_HALF
		_tri_pts[0] = Vector2(x - half, middle - TICK_HEIGHT)
		_tri_pts[1] = Vector2(x + half, middle - TICK_HEIGHT)
		_tri_pts[2] = Vector2(x, middle - 2.0)
		draw_colored_polygon(_tri_pts, BOOKMARK_COLOR)
	var lane := middle + TICK_HEIGHT * 0.5 + 2.0
	if session_start >= 0.0:
		var sx := _x(session_start)
		draw_rect(Rect2(sx - 1.0, lane, 2.0, 5.0), SESSION_COLOR)
	var jumps := _all_jumps()
	for i in jumps.size():
		var jt := float(jumps[i])
		if jt < 0.0:
			continue
		var latest := i == jumps.size() - 1
		var jx := _x(jt)
		var half := 5.0 if latest else 4.0
		var color := VpxTheme.ACCENT if latest else Color(VpxTheme.ACCENT, 0.55)
		_tri_pts[0] = Vector2(jx - half, lane)
		_tri_pts[1] = Vector2(jx + half, lane)
		_tri_pts[2] = Vector2(jx, lane + 5.0)
		draw_colored_polygon(_tri_pts, color)
	var dot_y := minf(lane + 9.0, _row_height() - 2.0)
	for time: float in scenes:
		if not is_finite(time) or time < 0.0:
			continue
		draw_circle(Vector2(_x(time), dot_y), 1.5, VpxTheme.FAINT)


func _tick(time: float, outline: Color, width: float) -> void:
	var rect := Rect2(_x(time) - width * 0.5, (_row_height() - TICK_HEIGHT) * 0.5, width, TICK_HEIGHT)
	draw_rect(rect.grow(1.0), outline)
	draw_rect(rect, VpxTheme.ON_ACCENT)
