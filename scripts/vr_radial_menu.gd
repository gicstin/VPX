class_name RadialMenu
extends FloatPanel

signal slice_changed(index: int)
signal action_triggered(action_id: String)

const CANVAS_SIZE := 620.0
const DEADZONE := 0.28
const ITEMS := [
	{"id": "recenter", "label": "Recenter", "icon": "recenter", "hint": "Center screen in front of you"},
	{"id": "passthrough", "label": "Passthrough", "icon": "passthrough", "hint": "Toggle passthrough background"},
	{"id": "format", "label": "Format", "icon": "projection", "hint": "Cycle 2D / 3D / 180° / 360°"},
	{"id": "subtitles", "label": "Subtitles", "icon": "subtitles", "hint": "Cycle subtitle track"},
	{"id": "visualizer", "label": "Visuals", "icon": "sparkle", "hint": "Toggle or cycle music visuals"},
	{"id": "bookmark", "label": "Bookmark", "icon": "bookmark", "hint": "Drop bookmark at current time"},
	{"id": "favorite", "label": "Favourite", "icon": "star", "hint": "Toggle favourite"},
	{"id": "cinema", "label": "Cinema", "icon": "theater", "hint": "Toggle cinema room / void"},
]


class WheelCanvas extends Control:
	var selected := -1
	var hover_weights := PackedFloat32Array()
	var icons: Array[Texture2D] = []

	func _init() -> void:
		custom_minimum_size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
		mouse_filter = MOUSE_FILTER_IGNORE
		hover_weights.resize(ITEMS.size())
		_rebuild_icons()

	func _rebuild_icons() -> void:
		icons.clear()
		for item in ITEMS:
			icons.append(VpxTheme.icon(str(item["icon"]), 32))

	func step_animation(delta: float) -> bool:
		var dirty := false
		var rate := 1.0 - exp(-delta * 18.0)
		for i in ITEMS.size():
			var target := 1.0 if i == selected else 0.0
			if not is_equal_approx(hover_weights[i], target):
				hover_weights[i] = lerpf(hover_weights[i], target, rate)
				if absf(hover_weights[i] - target) < 0.005:
					hover_weights[i] = target
				dirty = true
		if dirty:
			queue_redraw()
		return dirty

	func _draw() -> void:
		var center := size * 0.5
		var outer_r := minf(size.x, size.y) * 0.44
		var inner_r := outer_r * 0.40
		var count := ITEMS.size()
		var step := TAU / float(count)
		var gap := 0.036
		var font := get_theme_font("font")

		# Soft ambient outer backdrop halo
		draw_circle(center, outer_r + 14.0, Color(0.03, 0.05, 0.08, 0.42))

		for i in count:
			var w := hover_weights[i]
			var mid := -PI * 0.5 + float(i) * step
			var a0 := mid - step * 0.5 + gap
			var a1 := mid + step * 0.5 - gap
			var r_out := outer_r + w * 10.0
			var r_in := inner_r + w * 2.0

			var pts := PackedVector2Array()
			var segs := 14
			for s in segs + 1:
				var a := lerpf(a0, a1, float(s) / float(segs))
				pts.append(center + Vector2(cos(a), sin(a)) * r_out)
			for s in range(segs, -1, -1):
				var a := lerpf(a0, a1, float(s) / float(segs))
				pts.append(center + Vector2(cos(a), sin(a)) * r_in)

			var base_fill := Color(VpxTheme.SURFACE_1, 0.88)
			var active_fill := Color(VpxTheme.ACCENT_SOFT, 0.94)
			var fill := base_fill.lerp(active_fill, w)
			draw_colored_polygon(pts, fill)

			var border_col := VpxTheme.RIM_BORDER.lerp(VpxTheme.ACCENT_HOVER, w)
			draw_arc(center, r_out, a0, a1, segs, border_col, 1.5 + w * 2.0, true)
			draw_arc(center, r_in, a0, a1, segs, Color(border_col, 0.7), 1.2 + w * 0.6, true)
			if w > 0.05:
				draw_line(center + Vector2(cos(a0), sin(a0)) * r_in, center + Vector2(cos(a0), sin(a0)) * r_out, Color(border_col, w * 0.85), 1.6, true)
				draw_line(center + Vector2(cos(a1), sin(a1)) * r_in, center + Vector2(cos(a1), sin(a1)) * r_out, Color(border_col, w * 0.85), 1.6, true)

			var label_r := (r_in + r_out) * 0.52
			var pos := center + Vector2(cos(mid), sin(mid)) * label_r
			if i < icons.size() and icons[i] != null:
				var isz := 28.0 + w * 4.0
				var icon_rect := Rect2(pos + Vector2(-isz * 0.5, -isz * 0.96), Vector2(isz, isz))
				var icon_tint := VpxTheme.MUTED.lerp(VpxTheme.ACCENT_HOVER, w)
				draw_texture_rect(icons[i], icon_rect, false, icon_tint)
			if font != null:
				var text := str(ITEMS[i]["label"])
				var fsize := 17
				var tsize := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				var tcol := VpxTheme.MUTED.lerp(VpxTheme.TEXT, 0.45 + w * 0.55)
				draw_string(font, pos + Vector2(-tsize.x * 0.5, 24.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tcol)

		# Center hub
		var hub_r := inner_r - 12.0
		draw_circle(center, hub_r, Color(VpxTheme.SURFACE_0, 0.94))
		var hub_border := VpxTheme.ACCENT if selected >= 0 else VpxTheme.RIM_BORDER
		draw_arc(center, hub_r, 0.0, TAU, 48, hub_border, 2.0, true)

		if font != null:
			var title := str(ITEMS[selected]["label"]) if selected >= 0 else "Quick Wheel"
			var sub := "Release to run" if selected >= 0 else "Aim or flick"
			var t_sz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 22)
			draw_string(font, center + Vector2(-t_sz.x * 0.5, 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, VpxTheme.TEXT)
			var s_sz := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
			draw_string(font, center + Vector2(-s_sz.x * 0.5, 24.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, VpxTheme.ACCENT_HOVER if selected >= 0 else VpxTheme.MUTED)


var wheel: WheelCanvas
var active := false
var selected := -1


func _init() -> void:
	texture_density = 1000.0
	panel_size = Vector2(0.62, 0.62)
	distance = 1.25
	drop = 0.08
	tilt = -4.0
	fade_in_rate = 28.0
	fade_out_rate = 18.0


func _build() -> Control:
	wheel = WheelCanvas.new()
	return wheel


func open_wheel(camera: Camera3D) -> void:
	active = true
	selected = -1
	if wheel != null:
		wheel.selected = -1
		wheel._rebuild_icons()
		wheel.queue_redraw()
	present(camera)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func cancel_wheel() -> void:
	if not active:
		return
	active = false
	selected = -1
	if wheel != null:
		wheel.selected = -1
	dismiss()


func confirm_wheel() -> String:
	if not active:
		return ""
	var action_id := str(ITEMS[selected]["id"]) if selected >= 0 and selected < ITEMS.size() else ""
	active = false
	selected = -1
	if wheel != null:
		wheel.selected = -1
	dismiss()
	if not action_id.is_empty():
		action_triggered.emit(action_id)
	return action_id


func select_vector(vec: Vector2) -> void:
	if not active:
		return
	var next := -1
	if vec.length() >= DEADZONE:
		# vec.x = right, vec.y = up (for thumbstick) or down (passed flipped by caller)
		var angle := atan2(vec.x, vec.y)
		var count := ITEMS.size()
		var normalized := wrapf(angle + PI / float(count), 0.0, TAU)
		next = clampi(int(floor(normalized / (TAU / float(count)))), 0, count - 1)
	if next != selected:
		selected = next
		if wheel != null:
			wheel.selected = selected
			wheel.queue_redraw()
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		slice_changed.emit(selected)


func _process(delta: float) -> void:
	super._process(delta)
	if visible and wheel != null and wheel.step_animation(delta):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
