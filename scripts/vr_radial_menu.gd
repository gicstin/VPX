class_name RadialMenu
extends FloatPanel

signal slice_changed(index: int)
signal hub_hover_changed(hovered: bool)
signal action_triggered(action_id: String)
signal menu_navigated(menu_id: String, depth: int)

const CANVAS_SIZE := 700.0
const DEADZONE := 0.28
const RAY_DEADZONE := 0.38
const RAY_DEADZONE_PAD := 0.03
const SLICE_HYSTERESIS_RAD := 0.04
const RAY_OUTER_LIMIT := 2.4
const PITCH_LIMIT := 45.0
const ITEMS := [
	{"id": "recenter", "label": "Recenter", "icon": "recenter", "hint": "Center screen in front of you", "submenu": "view", "trigger_opens_submenu": true},
	{"id": "play_pause", "label": "Playback", "icon": "play", "hint": "Play / pause or playback controls", "submenu": "playback", "trigger_opens_submenu": true},
	{"id": "format", "label": "Format", "icon": "projection", "hint": "Choose 2D / 3D / 180° / 360°", "submenu": "format", "trigger_opens_submenu": true},
	{"id": "subtitles", "label": "Subtitles", "icon": "subtitles", "hint": "Choose subtitle track", "submenu": "subtitles", "trigger_opens_submenu": true},
	{"id": "audio_mute", "label": "Audio", "icon": "audio", "hint": "Spatial, stereo, tracks & volume", "submenu": "audio", "trigger_opens_submenu": true},
	{"id": "visualizer", "label": "Visuals", "icon": "sparkle", "hint": "Music visuals & scenes", "submenu": "visuals", "trigger_opens_submenu": true},
	{"id": "favorite", "label": "Favourite", "icon": "star", "hint": "Toggle favourite or marks", "submenu": "marks", "trigger_opens_submenu": true},
	{"id": "cinema", "label": "Scene", "icon": "theater", "hint": "Passthrough, cinema, panorama", "submenu": "scene", "trigger_opens_submenu": true},
]


static func format_speed(spd: float) -> String:
	var v: float = 1.0 if not is_finite(spd) else (0.0 if absf(spd) < 0.005 else spd)
	return ("%.2f" % v).rstrip("0").rstrip(".") + "×"


class WheelCanvas extends Control:
	var items: Array = []
	var title := "Quick Wheel"
	var subtitle := ""
	var breadcrumb := ""
	var parent_title := "Quick Wheel"
	var depth := 0
	var pinned := false
	var desktop_mode := false
	var used_explicit_input := false
	var selected := -1
	var hub_hovered := false
	var hub_weight := 0.0
	var transition_scale := 1.0
	var hover_weights := PackedFloat32Array()
	var icons: Array[Texture2D] = []
	var back_icon: Texture2D
	var pin_icon: Texture2D
	var close_icon: Texture2D
	var pointer_norm := Vector2.ZERO
	var pointer_visible := false
	var _pill_box: StyleBoxFlat

	func _init() -> void:
		custom_minimum_size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
		mouse_filter = MOUSE_FILTER_IGNORE
		set_menu(ITEMS, "Quick Wheel", "", "Quick Wheel", 0)

	func set_menu(next_items: Array, next_title: String, next_breadcrumb: String, next_parent_title: String, next_depth: int, animate_from := 1.0, next_subtitle := "") -> void:
		var count_changed := items.size() != next_items.size()
		items = next_items
		title = next_title
		subtitle = next_subtitle
		breadcrumb = next_breadcrumb
		parent_title = next_parent_title
		depth = next_depth
		if count_changed:
			hover_weights.resize(items.size())
			hover_weights.fill(0.0)
		if not is_equal_approx(animate_from, 1.0):
			transition_scale = animate_from
			hover_weights.fill(0.0)
		_rebuild_icons()
		queue_redraw()

	func _rebuild_icons() -> void:
		var isz := 26 if items.size() >= 9 else 30
		icons.clear()
		for item in items:
			icons.append(VpxTheme.icon(str(item.get("icon", "info")), isz))
		back_icon = VpxTheme.icon("chevron_left", 24)
		pin_icon = VpxTheme.icon("pin", 22)
		close_icon = VpxTheme.icon("close", 22)

	func step_animation(delta: float) -> bool:
		var dirty := false
		var rate := 1.0 - exp(-delta * 18.0)
		for i in items.size():
			var target := 1.0 if i == selected else 0.0
			if not is_equal_approx(hover_weights[i], target):
				hover_weights[i] = lerpf(hover_weights[i], target, rate)
				if absf(hover_weights[i] - target) < 0.005:
					hover_weights[i] = target
				dirty = true
		var hub_target := 1.0 if hub_hovered else 0.0
		if not is_equal_approx(hub_weight, hub_target):
			hub_weight = lerpf(hub_weight, hub_target, rate)
			if absf(hub_weight - hub_target) < 0.005:
				hub_weight = hub_target
			dirty = true
		if not is_equal_approx(transition_scale, 1.0):
			transition_scale = lerpf(transition_scale, 1.0, 1.0 - exp(-delta * 22.0))
			if absf(transition_scale - 1.0) < 0.004:
				transition_scale = 1.0
			dirty = true
		if dirty:
			queue_redraw()
		return dirty

	var _arc_count := 0
	var _arc_dirs: Array[PackedVector2Array] = []
	var _pts_buf := PackedVector2Array()

	func _draw() -> void:
		var count := items.size()
		if count <= 0:
			return
		var center := size * 0.5
		var base_outer := minf(size.x, size.y) * 0.405
		var outer_r := base_outer * transition_scale
		var inner_r := outer_r * 0.39
		var step := TAU / float(count)
		var gap := clampf(0.24 / float(maxi(count, 4)), 0.015, 0.034)
		var segs := 14
		if _arc_count != count:
			_arc_count = count
			_arc_dirs.clear()
			_pts_buf.resize((segs + 1) * 2)
			for ci in count:
				var cmid := -PI * 0.5 + float(ci) * step
				var dirs := PackedVector2Array()
				dirs.resize(segs + 1)
				for s in segs + 1:
					var a := lerpf(cmid - step * 0.5 + gap, cmid + step * 0.5 - gap, float(s) / float(segs))
					dirs[s] = Vector2(cos(a), sin(a))
				_arc_dirs.append(dirs)
		var font := get_theme_font("font")
		var dense := count >= 9

		draw_circle(center, outer_r + 16.0, Color(0.04, 0.04, 0.04, 0.50))

		for i in count:
			var item: Dictionary = items[i]
			var w := hover_weights[i] if i < hover_weights.size() else 0.0
			var is_active := bool(item.get("active", false))
			var has_sub := not str(item.get("submenu", "")).is_empty()
			var mid := -PI * 0.5 + float(i) * step
			var a0 := mid - step * 0.5 + gap
			var a1 := mid + step * 0.5 - gap
			var r_out := outer_r + w * 10.0
			var r_in := inner_r + w * 2.0

			var dirs := _arc_dirs[i]
			for s in segs + 1:
				var d := dirs[s]
				_pts_buf[s] = center + d * r_out
				_pts_buf[2 * segs + 1 - s] = center + d * r_in

			var base_fill := Color(VpxTheme.SURFACE_1, 0.90)
			if is_active:
				base_fill = base_fill.lerp(Color(VpxTheme.ACCENT_SOFT, 0.92), 0.38)
			var active_fill := Color(VpxTheme.ACCENT_SOFT, 0.96)
			var fill := base_fill.lerp(active_fill, w)
			draw_colored_polygon(_pts_buf, fill)

			var idle_border := VpxTheme.ACCENT if is_active else VpxTheme.RIM_BORDER
			var border_col := idle_border.lerp(VpxTheme.ACCENT_HOVER, w)
			draw_arc(center, r_out, a0, a1, segs, border_col, (2.6 if is_active else 1.5) + w * 1.8, true)
			draw_arc(center, r_in, a0, a1, segs, Color(border_col, 0.72), 1.2 + w * 0.6, true)
			if w > 0.05:
				draw_line(center + dirs[0] * r_in, center + dirs[0] * r_out, Color(border_col, w * 0.85), 1.6, true)
				draw_line(center + dirs[segs] * r_in, center + dirs[segs] * r_out, Color(border_col, w * 0.85), 1.6, true)

			if is_active:
				var dot_pos := center + Vector2(cos(mid), sin(mid)) * (r_out - 11.0)
				draw_circle(dot_pos, 4.2, VpxTheme.ACCENT_HOVER)

			if has_sub:
				var sub_r := r_out - 13.0
				var sub_a := mid + (step * 0.28 if is_active else 0.0)
				var tip := center + Vector2(cos(sub_a), sin(sub_a)) * (sub_r + 4.5)
				var tang := Vector2(-sin(sub_a), cos(sub_a))
				var rad_v := Vector2(cos(sub_a), sin(sub_a))
				var chev := PackedVector2Array([
					tip,
					tip - rad_v * 6.5 + tang * 4.2,
					tip - rad_v * 6.5 - tang * 4.2,
				])
				draw_colored_polygon(chev, Color(VpxTheme.ACCENT_HOVER if w > 0.25 else VpxTheme.MUTED, 0.55 + w * 0.45))

			var badge := str(item.get("badge", ""))
			var show_badge := not badge.is_empty()
			var label_r := (r_in + r_out) * (0.50 if show_badge else 0.52)
			var pos := center + Vector2(cos(mid), sin(mid)) * label_r
			if i < icons.size() and icons[i] != null:
				var isz := (21.0 if dense and show_badge else (23.0 if dense else 27.0)) + w * 4.0
				var icon_y := -isz * (1.02 if show_badge else 0.92)
				var icon_rect := Rect2(pos + Vector2(-isz * 0.5, icon_y), Vector2(isz, isz))
				var icon_idle := VpxTheme.ACCENT_HOVER if is_active else VpxTheme.MUTED
				var icon_tint := icon_idle.lerp(VpxTheme.TEXT if is_active else VpxTheme.ACCENT_HOVER, w)
				draw_texture_rect(icons[i], icon_rect, false, icon_tint)
			if font != null:
				var text := str(item.get("label", ""))
				var fsize := 14 if dense else 17
				var tsize := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				var tcol := (VpxTheme.TEXT if is_active else VpxTheme.MUTED).lerp(VpxTheme.TEXT, 0.5 + w * 0.5)
				var text_y := (13.0 if show_badge else 16.0) if dense else (18.0 if show_badge else 22.0)
				draw_string(font, pos + Vector2(-tsize.x * 0.5, text_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tcol)
				if show_badge:
					var bsize := 10 if count >= 10 else (11 if count == 9 else 12)
					var b_sz := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_CENTER, -1, bsize)
					var bcol := VpxTheme.ACCENT_HOVER if (is_active or w > 0.3) else VpxTheme.MUTED
					draw_string(font, pos + Vector2(-b_sz.x * 0.5, text_y + (13.0 if dense else 16.0)), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, bsize, bcol)

		var hub_r := inner_r - 12.0 + hub_weight * 4.0
		var hub_bg := Color(VpxTheme.SURFACE_0, 0.95).lerp(Color(VpxTheme.ACCENT_SOFT, 0.96), hub_weight * 0.72)
		draw_circle(center, hub_r, hub_bg)
		var hub_border := VpxTheme.ACCENT_HOVER if hub_hovered else (VpxTheme.ACCENT if selected >= 0 or depth > 0 else VpxTheme.RIM_BORDER)
		draw_arc(center, hub_r, 0.0, TAU, 48, hub_border, 2.0 + hub_weight * 1.4, true)

		if font != null:
			_draw_hub_content(font, center)
			_draw_top_pill(font, center, base_outer)

		if pointer_visible:
			var pt := center + Vector2(pointer_norm.x, -pointer_norm.y).limit_length(1.0) * outer_r
			draw_circle(pt, 9.0, VpxTheme.SCRIM)
			draw_circle(pt, 6.0, VpxTheme.TEXT)
			draw_circle(pt, 2.8, VpxTheme.ACCENT)

	func _draw_hub_content(font: Font, center: Vector2) -> void:
		if depth > 0 and (hub_hovered or selected < 0):
			if back_icon != null:
				var icon_col := VpxTheme.TEXT if hub_hovered else VpxTheme.ACCENT_HOVER
				draw_texture_rect(back_icon, Rect2(center + Vector2(-13.0, -40.0), Vector2(26.0, 26.0)), false, icon_col)
			var back_title := "Back"
			var bt_sz := font.get_string_size(back_title, HORIZONTAL_ALIGNMENT_CENTER, -1, 21)
			draw_string(font, center + Vector2(-bt_sz.x * 0.5, 8.0), back_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, VpxTheme.TEXT)
			var back_verb := ("Click" if hub_hovered else "Right-click") if desktop_mode else ("Trigger" if hub_hovered else "Grip")
			var sub := back_verb + " · " + parent_title
			var bs_sz := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			draw_string(font, center + Vector2(-bs_sz.x * 0.5, 29.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, VpxTheme.ACCENT_HOVER if hub_hovered else VpxTheme.MUTED)
			return

		if selected >= 0 and selected < items.size():
			var item: Dictionary = items[selected]
			var label := str(item.get("label", ""))
			var has_sub := not str(item.get("submenu", "")).is_empty()
			var trigger_opens := bool(item.get("trigger_opens_submenu", true))
			var line1 := ""
			var line2 := ""
			if desktop_mode:
				if has_sub and trigger_opens:
					line1 = "Click · Open"
					line2 = "Right-click · Back" if depth > 0 else ("Right-click · Close" if pinned else ("Release Q · Close" if used_explicit_input else "Release Q · Quick"))
				elif has_sub:
					line1 = "Click · Run"
					line2 = "Middle · More"
				elif depth > 0:
					line1 = "Click · Apply"
					line2 = "Right-click · Back"
				else:
					line1 = "Click · Run"
					line2 = "Right-click · Close" if pinned else ("Release Q · Close" if used_explicit_input else "Release Q · Run")
			else:
				if has_sub and trigger_opens:
					line1 = "Trigger / Grip · Open"
					line2 = ("B/Y · Back" if depth > 0 else "B/Y · Close") if pinned else ("Release · Close" if (depth > 0 or used_explicit_input) else "Release · Quick")
				elif has_sub:
					line1 = "Trigger · Run"
					line2 = "Grip · More"
				elif depth > 0:
					line1 = "Trigger · Apply"
					line2 = "B/Y · Back" if pinned else "Grip · Back"
				else:
					line1 = "Trigger · Run"
					line2 = "B/Y · Close" if pinned else ("Release · Close" if used_explicit_input else "Release · Run")
			var t_sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 20)
			draw_string(font, center + Vector2(-t_sz.x * 0.5, -6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, VpxTheme.TEXT)
			var s1_sz := font.get_string_size(line1, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			draw_string(font, center + Vector2(-s1_sz.x * 0.5, 16.0), line1, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, VpxTheme.ACCENT_HOVER)
			var s2_sz := font.get_string_size(line2, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			draw_string(font, center + Vector2(-s2_sz.x * 0.5, 34.0), line2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VpxTheme.MUTED)
			return

		if hub_hovered:
			var icon_tex := close_icon if pinned else pin_icon
			if icon_tex != null:
				draw_texture_rect(icon_tex, Rect2(center + Vector2(-11.0, -40.0), Vector2(22.0, 22.0)), false, VpxTheme.ACCENT_HOVER)
			var htitle := "Close" if pinned else "Pin Open"
			var ht_sz := font.get_string_size(htitle, HORIZONTAL_ALIGNMENT_CENTER, -1, 20)
			draw_string(font, center + Vector2(-ht_sz.x * 0.5, 6.0), htitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, VpxTheme.TEXT)
			var hsub := (("Click · Exit wheel" if desktop_mode else "Trigger · Exit wheel") if pinned else ("Keep wheel open" if desktop_mode else "B/Y back mode"))
			var hs_sz := font.get_string_size(hsub, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			draw_string(font, center + Vector2(-hs_sz.x * 0.5, 28.0), hsub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, VpxTheme.ACCENT_HOVER)
			return

		var r_sz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 20)
		draw_string(font, center + Vector2(-r_sz.x * 0.5, -2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, VpxTheme.TEXT)
		var rsub := subtitle
		if rsub.is_empty():
			if desktop_mode:
				rsub = "Click · Right-click back" if pinned else "Click · Right-click close"
			else:
				rsub = "B/Y back · Trigger click" if pinned else "Point · Trigger · Grip"
		var rs_sz := font.get_string_size(rsub, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		draw_string(font, center + Vector2(-rs_sz.x * 0.5, 20.0), rsub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, VpxTheme.ACCENT_HOVER if pinned else VpxTheme.MUTED)

	func _draw_top_pill(font: Font, center: Vector2, outer_r: float) -> void:
		var text := breadcrumb
		if not subtitle.is_empty():
			var short_sub := subtitle if subtitle.length() <= 56 else subtitle.substr(0, 55) + "…"
			text = (text + " · " + short_sub) if not text.is_empty() else short_sub
		if pinned:
			var pin_tag := "Pinned" if not text.is_empty() else ("Pinned · Right-click Back" if desktop_mode else "Pinned · B/Y Back")
			text = (text + " · " + pin_tag) if not text.is_empty() else pin_tag
		if text.is_empty():
			return
		var fsize := 14
		var t_sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var pad_x := 16.0
		var pill_h := 28.0
		var pill_w := minf(t_sz.x + pad_x * 2.0, size.x - 24.0)
		var py := maxf(center.y - outer_r - 48.0, 10.0)
		var rect := Rect2(center.x - pill_w * 0.5, py, pill_w, pill_h)
		if _pill_box == null:
			_pill_box = StyleBoxFlat.new()
			_pill_box.set_border_width_all(1)
			_pill_box.set_corner_radius_all(14)
		_pill_box.bg_color = Color(VpxTheme.SURFACE_0, 0.92)
		_pill_box.border_color = VpxTheme.ACCENT if pinned or depth > 0 else VpxTheme.RIM_BORDER
		draw_style_box(_pill_box, rect)
		var draw_w := pill_w - pad_x * 2.0
		var text_x := center.x - minf(t_sz.x, draw_w) * 0.5
		draw_string(font, Vector2(text_x, py + 19.0), text, HORIZONTAL_ALIGNMENT_LEFT, draw_w, fsize, VpxTheme.TEXT)


var wheel: WheelCanvas
var menu_provider: Callable
var owner_controller: XRController3D
var desktop_mode := false
var active := false
var pinned := false
var selected := -1
var hub_hovered := false
var pointer_in_bounds := false
var applied_on_hover := false
var used_explicit_input := false
var menu_stack: Array[String] = ["root"]
var title_stack: Array[String] = ["Quick Wheel"]
var current_items: Array = []


func _init() -> void:
	texture_density = 1000.0
	panel_size = Vector2(0.70, 0.70)
	distance = 1.25
	drop = 0.08
	tilt = -4.0
	fade_in_rate = 28.0
	fade_out_rate = 18.0


func _ready() -> void:
	super._ready()
	if material != null:
		material.render_priority = 18


func _build() -> Control:
	wheel = WheelCanvas.new()
	return wheel


func place(camera: Camera3D) -> void:
	var saved_scale := scale
	var gaze := (-camera.global_basis.z).normalized()
	var level := FloatPanel.level_forward(camera)
	var gaze_pitch := rad_to_deg(asin(clampf(gaze.y, -1.0, 1.0)))
	var pitch := clampf(gaze_pitch - 4.0, -PITCH_LIMIT, PITCH_LIMIT)
	var right := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z)
	var forward := gaze
	var up := camera.global_basis.y
	if right.length_squared() >= 0.001 and absf(gaze_pitch) < 55.0:
		forward = level.rotated(right.normalized(), deg_to_rad(pitch))
		up = FloatPanel.frame.y
	global_position = camera.global_position + forward * distance
	look_at(camera.global_position, up, true)
	scale = saved_scale


func current_menu_id() -> String:
	return menu_stack[menu_stack.size() - 1] if not menu_stack.is_empty() else "root"


func can_go_back() -> bool:
	return menu_stack.size() > 1


func open_wheel(camera: Camera3D, start_pinned := false, controller: XRController3D = null) -> void:
	active = true
	pinned = start_pinned
	owner_controller = controller
	selected = -1
	hub_hovered = false
	pointer_in_bounds = false
	applied_on_hover = false
	used_explicit_input = false
	menu_stack = ["root"]
	title_stack = ["Quick Wheel"]
	_load_current_menu(1.0)
	if wheel != null:
		wheel.selected = -1
		wheel.hub_hovered = false
		wheel.hub_weight = 0.0
		wheel.transition_scale = 1.0
		wheel.pinned = pinned
		wheel.desktop_mode = desktop_mode
		wheel.used_explicit_input = used_explicit_input
		wheel.hover_weights.fill(0.0)
		wheel.pointer_visible = false
		wheel.pointer_norm = Vector2.ZERO
		wheel.queue_redraw()
	place(camera)
	present(camera)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func refresh_menu() -> void:
	if not active:
		return
	_load_current_menu(1.0)
	if selected >= current_items.size():
		selected = -1
	if wheel != null:
		wheel.selected = selected
		wheel.pinned = pinned
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func enter_submenu(menu_id: String) -> bool:
	if not active or menu_id.is_empty():
		return false
	var data := _fetch_menu(menu_id)
	var next_items: Array = data.get("items", [])
	if next_items.is_empty():
		return false
	menu_stack.append(menu_id)
	title_stack.append(str(data.get("title", menu_id.capitalize())))
	selected = -1
	hub_hovered = false
	applied_on_hover = false
	used_explicit_input = true
	_load_current_menu(0.88)
	if wheel != null:
		wheel.selected = -1
		wheel.hub_hovered = false
		wheel.used_explicit_input = used_explicit_input
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	menu_navigated.emit(menu_id, menu_stack.size() - 1)
	return true


func go_back() -> bool:
	if not active or menu_stack.size() <= 1:
		return false
	menu_stack.pop_back()
	title_stack.pop_back()
	selected = -1
	hub_hovered = false
	applied_on_hover = false
	used_explicit_input = true
	_load_current_menu(1.08)
	if wheel != null:
		wheel.selected = -1
		wheel.hub_hovered = false
		wheel.used_explicit_input = used_explicit_input
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	menu_navigated.emit(current_menu_id(), menu_stack.size() - 1)
	return true


func toggle_pinned() -> bool:
	if not active:
		return false
	pinned = not pinned
	used_explicit_input = true
	if wheel != null:
		wheel.pinned = pinned
		wheel.used_explicit_input = used_explicit_input
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return pinned


func selected_item() -> Dictionary:
	if selected >= 0 and selected < current_items.size():
		return current_items[selected]
	return {}


func trigger_selected() -> Dictionary:
	if not active:
		return {"kind": "none"}
	if hub_hovered:
		if can_go_back():
			go_back()
			return {"kind": "back"}
		if pinned:
			cancel_wheel()
			return {"kind": "closed"}
		toggle_pinned()
		return {"kind": "pinned", "pinned": pinned}
	var item := selected_item()
	if item.is_empty():
		if not pointer_in_bounds and pinned:
			cancel_wheel()
			return {"kind": "closed"}
		return {"kind": "none"}
	var submenu_id := str(item.get("submenu", ""))
	if not submenu_id.is_empty() and bool(item.get("trigger_opens_submenu", true)):
		if enter_submenu(submenu_id):
			return {"kind": "submenu", "menu": submenu_id}
	var action_id := str(item.get("id", ""))
	if action_id.is_empty():
		return {"kind": "none"}
	applied_on_hover = true
	used_explicit_input = true
	if wheel != null:
		wheel.used_explicit_input = used_explicit_input
		wheel.queue_redraw()
	var closes := bool(item.get("closes", false))
	if closes:
		_close_state()
		action_triggered.emit(action_id)
		return {"kind": "action", "id": action_id, "closed": true}
	action_triggered.emit(action_id)
	refresh_menu()
	return {"kind": "action", "id": action_id, "closed": false}


func grip_selected() -> Dictionary:
	if not active:
		return {"kind": "none"}
	var item := selected_item()
	var submenu_id := str(item.get("submenu", ""))
	if not submenu_id.is_empty():
		if enter_submenu(submenu_id):
			return {"kind": "submenu", "menu": submenu_id}
	if can_go_back():
		go_back()
		return {"kind": "back"}
	if hub_hovered:
		toggle_pinned()
		return {"kind": "pinned", "pinned": pinned}
	return {"kind": "none"}


func cancel_wheel() -> void:
	if not active:
		return
	_close_state()


func confirm_wheel() -> String:
	if not active:
		return ""
	var item := selected_item()
	var action_id := ""
	if not item.is_empty() and not applied_on_hover and not used_explicit_input:
		action_id = str(item.get("id", ""))
	_close_state()
	if not action_id.is_empty():
		action_triggered.emit(action_id)
	return action_id


func _close_state() -> void:
	active = false
	pinned = false
	owner_controller = null
	selected = -1
	hub_hovered = false
	pointer_in_bounds = false
	applied_on_hover = false
	used_explicit_input = false
	menu_stack = ["root"]
	title_stack = ["Quick Wheel"]
	if wheel != null:
		wheel.selected = -1
		wheel.hub_hovered = false
		wheel.pinned = false
		wheel.used_explicit_input = false
		wheel.pointer_visible = false
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	dismiss()


func _fetch_menu(menu_id: String) -> Dictionary:
	if menu_provider.is_valid():
		var data: Variant = menu_provider.call(menu_id)
		if data is Dictionary and not (data.get("items", []) as Array).is_empty():
			return data
	return {"id": "root", "title": "Quick Wheel", "items": ITEMS}


func _load_current_menu(animate_from: float) -> void:
	var menu_id := current_menu_id()
	var data := _fetch_menu(menu_id)
	current_items = data.get("items", ITEMS)
	var title := str(data.get("title", "Quick Wheel"))
	var subtitle := str(data.get("subtitle", ""))
	if not title_stack.is_empty():
		title_stack[title_stack.size() - 1] = title
	var depth := maxi(menu_stack.size() - 1, 0)
	var parent_title := title_stack[title_stack.size() - 2] if title_stack.size() >= 2 else "Quick Wheel"
	var breadcrumb := " › ".join(title_stack) if depth > 0 else ""
	if wheel != null:
		wheel.pinned = pinned
		wheel.desktop_mode = desktop_mode
		wheel.used_explicit_input = used_explicit_input
		wheel.set_menu(current_items, title, breadcrumb, parent_title, depth, animate_from, subtitle)


func clear_pointer() -> void:
	pointer_in_bounds = false
	_set_hub_hovered(false)
	if wheel != null and wheel.pointer_visible:
		wheel.pointer_visible = false
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func hit_from_ray(origin: Vector3, direction: Vector3) -> Dictionary:
	if not active or quad == null:
		return {"ok": false}
	var ray_dir := direction.normalized()
	var local_origin := quad.to_local(origin)
	if local_origin.z <= 0.0:
		return {"ok": false}
	var local_dir := quad.to_local(origin + ray_dir) - local_origin
	if absf(local_dir.z) < 0.0001:
		return {"ok": false}
	var t := -local_origin.z / local_dir.z
	if t <= 0.0 or t > 10.0:
		return {"ok": false}
	var local := local_origin + local_dir * t
	var outer := minf(panel_size.x, panel_size.y) * 0.405
	var norm := Vector2(local.x, local.y) / maxf(outer, 0.001)
	if norm.length() > RAY_OUTER_LIMIT:
		return {"ok": false}
	var point := quad.to_global(local)
	return {"ok": true, "point": point, "vector": norm, "distance": origin.distance_to(point)}


func _in_hub(dist: float) -> bool:
	var limit := RAY_DEADZONE + RAY_DEADZONE_PAD if hub_hovered else (RAY_DEADZONE - RAY_DEADZONE_PAD if selected >= 0 else RAY_DEADZONE)
	return dist < limit


func aim_from_ray(origin: Vector3, direction: Vector3) -> Dictionary:
	var hit := hit_from_ray(origin, direction)
	if not hit.get("ok", false):
		clear_pointer()
		select_vector(Vector2.ZERO)
		return hit
	pointer_in_bounds = true
	var norm: Vector2 = hit.vector
	if wheel != null and (not wheel.pointer_visible or wheel.pointer_norm.distance_to(norm) > 0.005):
		wheel.pointer_visible = true
		wheel.pointer_norm = norm
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var in_hub := _in_hub(norm.length())
	_set_hub_hovered(in_hub)
	select_vector(Vector2.ZERO if in_hub else norm)
	return hit


func aim_from_2d(norm: Vector2) -> void:
	if not active:
		return
	var in_bounds := norm.length() <= 1.15
	pointer_in_bounds = in_bounds
	var in_hub := in_bounds and _in_hub(norm.length())
	_set_hub_hovered(in_hub)
	if wheel != null:
		var moved := wheel.pointer_visible != in_bounds or (in_bounds and wheel.pointer_norm.distance_squared_to(norm) > 0.000025)
		if moved:
			wheel.pointer_visible = in_bounds
			wheel.pointer_norm = norm
			wheel.queue_redraw()
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	select_vector(Vector2.ZERO if (in_hub or not in_bounds) else norm)


func _set_hub_hovered(value: bool) -> void:
	if hub_hovered == value:
		return
	hub_hovered = value
	if wheel != null:
		wheel.hub_hovered = hub_hovered
		wheel.queue_redraw()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	hub_hover_changed.emit(hub_hovered)


func select_vector(vec: Vector2) -> void:
	if not active:
		return
	var next := -1
	var count := current_items.size()
	if count > 0 and vec.length() >= DEADZONE:
		var slice_span := TAU / float(count)
		var angle := atan2(vec.x, vec.y)
		var normalized := wrapf(angle + slice_span * 0.5, 0.0, TAU)
		next = clampi(int(floor(normalized / slice_span)), 0, count - 1)
		if selected >= 0 and selected < count and next != selected:
			var diff := absf(wrapf(angle - float(selected) * slice_span, -PI, PI))
			if diff < slice_span * 0.5 + minf(SLICE_HYSTERESIS_RAD, slice_span * 0.25):
				next = selected
	if next != selected:
		selected = next
		applied_on_hover = false
		if wheel != null:
			wheel.selected = selected
			wheel.queue_redraw()
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		slice_changed.emit(selected)


func _process(delta: float) -> void:
	super._process(delta)
	if visible and wheel != null and wheel.step_animation(delta):
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
