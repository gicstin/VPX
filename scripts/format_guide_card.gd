extends PanelContainer

const GUIDE_FORMATS := [
	{"label": "2D", "proj": 0, "stereo": 0, "aspect": "16:9", "tag": "_FLAT_MONO", "desc": "Single flat rectangle in front of you."},
	{"label": "3D SBS", "proj": 0, "stereo": 1, "aspect": "32:9 / 16:9", "tag": "_FLAT_SBS", "desc": "Left and right eyes side-by-side on a flat screen."},
	{"label": "3D OU", "proj": 0, "stereo": 2, "aspect": "16:9 / 8:9", "tag": "_FLAT_OU", "desc": "Left eye stacked above right eye on a flat screen."},
	{"label": "180° Mono", "proj": 2, "stereo": 0, "aspect": "1:1", "tag": "_180_MONO", "desc": "Single half-sphere dome wrapping across your front view."},
	{"label": "180° SBS", "proj": 2, "stereo": 1, "aspect": "2:1", "tag": "_180_SBS", "desc": "Side-by-side 3D views mapped onto a 180° front dome."},
	{"label": "180° OU", "proj": 2, "stereo": 2, "aspect": "1:2", "tag": "_180_OU", "desc": "Top-and-bottom 3D views mapped onto a 180° front dome."},
	{"label": "360° Mono", "proj": 1, "stereo": 0, "aspect": "2:1", "tag": "_360_MONO", "desc": "Full equirectangular sphere surrounding you."},
	{"label": "360° SBS", "proj": 1, "stereo": 1, "aspect": "4:1", "tag": "_360_SBS", "desc": "Two full 360° spheres packed side-by-side."},
	{"label": "360° OU", "proj": 1, "stereo": 2, "aspect": "1:1", "tag": "_360_OU", "desc": "Left 360° sphere stacked above right 360° sphere."},
	{"label": "Fisheye SBS", "proj": 3, "stereo": 1, "aspect": "2:1", "tag": "_FISHEYE_SBS", "desc": "Dual circular lens discs inside dark corners."},
	{"label": "360° EAC", "proj": 4, "stereo": 0, "aspect": "3:2", "tag": "_EAC_MONO", "desc": "Equi-angular cubemap packing 6 faces in a 3×2 grid."},
	{"label": "360° Cube", "proj": 5, "stereo": 0, "aspect": "3:2", "tag": "_CUBEMAP_MONO", "desc": "Standard cubemap storing 6 square faces in a 3×2 grid."},
]

var title_label: Label
var mode_badge: Label
var desc_label: Label
var meta_label: Label
var diagram: Control
var gallery_toggle: Button
var gallery_grid: GridContainer
var gallery_cards: Array[Button] = []
var gallery_diagrams: Array[Control] = []
var gallery_labels: Array[Label] = []

var _preview_active := false
var _preview_proj := 0
var _preview_stereo := 0
var _gallery_dirty := true
var _gallery_proj := -1
var _gallery_stereo := -1
var _gallery_accent := Color(0, 0, 0, 0)
var current_proj := 0
var current_stereo := 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		clear_preview()


func _ready() -> void:
	theme_type_variation = &"SectionCard"
	size_flags_horizontal = SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", VpxTheme.gap_tight())
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(body)

	var header := HFlowContainer.new()
	header.add_theme_constant_override("h_separation", 8)
	header.add_theme_constant_override("v_separation", 6)
	header.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(header)

	title_label = Label.new()
	title_label.text = "2D"
	title_label.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title_label)

	mode_badge = Label.new()
	mode_badge.theme_type_variation = &"Hint"
	header.add_child(mode_badge)

	gallery_toggle = Button.new()
	gallery_toggle.text = "All formats"
	gallery_toggle.toggle_mode = true
	gallery_toggle.focus_mode = FOCUS_NONE
	gallery_toggle.theme_type_variation = &"Chip"
	gallery_toggle.custom_minimum_size.y = 40 if VpxTheme.is_vr() else 32
	gallery_toggle.toggled.connect(func(on: bool) -> void:
		gallery_grid.visible = on
		gallery_toggle.text = "Hide formats" if on else "All formats"
		if on:
			if _gallery_dirty:
				_sync_gallery()
		else:
			clear_preview())
	header.add_child(gallery_toggle)

	diagram = Control.new()
	diagram.custom_minimum_size = Vector2(0, 148 if VpxTheme.is_vr() else 128)
	diagram.size_flags_horizontal = SIZE_EXPAND_FILL
	diagram.draw.connect(_draw_main_diagram)
	body.add_child(diagram)

	desc_label = Label.new()
	desc_label.theme_type_variation = &"Hint"
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(desc_label)

	meta_label = Label.new()
	meta_label.theme_type_variation = &"Hint"
	meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(meta_label)

	gallery_grid = GridContainer.new()
	gallery_grid.visible = false
	gallery_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	gallery_grid.add_theme_constant_override("h_separation", 8)
	gallery_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(gallery_grid)
	_build_gallery()
	refresh()


func _build_gallery() -> void:
	for i in GUIDE_FORMATS.size():
		var spec: Dictionary = GUIDE_FORMATS[i]
		var card := Button.new()
		card.toggle_mode = true
		card.focus_mode = FOCUS_NONE
		card.theme_type_variation = &"Chip"
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 104 if VpxTheme.is_vr() else 88
		card.clip_contents = true
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.add_theme_constant_override("separation", 2)
		inner.mouse_filter = MOUSE_FILTER_IGNORE
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = MOUSE_FILTER_IGNORE
		for side in ["left", "top", "right", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 6)
		card.add_child(margin)
		margin.add_child(inner)
		var mini := Control.new()
		mini.size_flags_vertical = SIZE_EXPAND_FILL
		mini.size_flags_horizontal = SIZE_EXPAND_FILL
		mini.mouse_filter = MOUSE_FILTER_IGNORE
		var mini_proj := int(spec["proj"])
		var mini_stereo := int(spec["stereo"])
		mini.draw.connect(func() -> void:
			if mini.size.x >= 16.0 and mini.size.y >= 16.0:
				draw_frame(mini, Rect2(Vector2.ZERO, mini.size), mini_proj, mini_stereo, true))
		inner.add_child(mini)
		gallery_diagrams.append(mini)
		var lbl := Label.new()
		lbl.text = str(spec["label"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.add_theme_font_size_override("font_size", VpxTheme.font_caption())
		lbl.mouse_filter = MOUSE_FILTER_IGNORE
		inner.add_child(lbl)
		gallery_labels.append(lbl)
		var proj := int(spec["proj"])
		var stereo := int(spec["stereo"])
		Tooltips.set_text(card, "%s · %s · %s" % [spec["label"], spec["aspect"], spec["tag"]])
		card.pressed.connect(func() -> void:
			_preview_active = false
			Settings.select_format(proj, stereo)
			refresh())
		card.mouse_entered.connect(func() -> void: preview_format(proj, stereo))
		card.mouse_exited.connect(clear_preview)
		gallery_grid.add_child(card)
		gallery_cards.append(card)
	_update_columns()


func _update_columns() -> void:
	if gallery_grid == null:
		return
	gallery_grid.columns = 3 if (Settings.text_size > 1.1 or not VpxTheme.is_vr()) else 4


func preview_format(proj: int, stereo: int) -> void:
	_preview_active = true
	_preview_proj = proj
	_preview_stereo = stereo
	refresh(true)


func clear_preview() -> void:
	if not _preview_active:
		return
	_preview_active = false
	refresh(true)


func is_previewing() -> bool:
	return _preview_active


func refresh_profile() -> void:
	if diagram != null:
		diagram.custom_minimum_size.y = 148 if VpxTheme.is_vr() else 128
	if gallery_toggle != null:
		gallery_toggle.custom_minimum_size.y = 40 if VpxTheme.is_vr() else 32
	for card in gallery_cards:
		card.custom_minimum_size.y = 104 if VpxTheme.is_vr() else 88
	var caption_font := VpxTheme.font_caption()
	for lbl in gallery_labels:
		lbl.add_theme_font_size_override("font_size", caption_font)
	_update_columns()
	refresh()


func _sync_gallery() -> void:
	if gallery_grid == null or not gallery_grid.visible:
		_gallery_dirty = true
		return
	_gallery_dirty = false
	_gallery_proj = Settings.projection
	_gallery_stereo = Settings.stereo
	_gallery_accent = VpxTheme.ACCENT
	for i in gallery_cards.size():
		var item: Dictionary = GUIDE_FORMATS[i]
		gallery_cards[i].set_pressed_no_signal(int(item["proj"]) == Settings.projection and int(item["stereo"]) == Settings.stereo)
		gallery_diagrams[i].queue_redraw()


func refresh(hover_only := false) -> void:
	if diagram == null:
		return
	_update_columns()
	current_proj = _preview_proj if _preview_active else Settings.projection
	current_stereo = _preview_stereo if _preview_active else Settings.stereo
	var spec := _spec_for(current_proj, current_stereo)
	title_label.text = str(spec["label"])
	mode_badge.text = "PREVIEW" if _preview_active else "ACTIVE"
	mode_badge.add_theme_color_override("font_color", VpxTheme.FAVORITE if _preview_active else VpxTheme.ACCENT)
	desc_label.text = str(spec["desc"])
	meta_label.text = "Aspect %s  ·  Tag %s" % [spec["aspect"], spec["tag"]]
	diagram.queue_redraw()
	var state_changed := Settings.projection != _gallery_proj or Settings.stereo != _gallery_stereo or not _gallery_accent.is_equal_approx(VpxTheme.ACCENT)
	if hover_only and not state_changed:
		return
	if gallery_grid.visible:
		_sync_gallery()
	else:
		_gallery_dirty = true
		for i in gallery_cards.size():
			var item: Dictionary = GUIDE_FORMATS[i]
			gallery_cards[i].set_pressed_no_signal(int(item["proj"]) == Settings.projection and int(item["stereo"]) == Settings.stereo)


func _draw_main_diagram() -> void:
	if diagram == null or diagram.size.x < 40.0 or diagram.size.y < 40.0:
		return
	var font := diagram.get_theme_default_font()
	var header_h := 18.0
	var gap := 12.0
	var avail_h := diagram.size.y - header_h - 4.0
	var right_w := clampf(diagram.size.x * 0.38, 110.0, 210.0)
	var left_w := maxf(diagram.size.x - right_w - gap, 80.0)
	var avail_w := maxf(diagram.size.x - gap, 0.0)
	var total_w := left_w + right_w
	if total_w > avail_w and total_w > 0.0:
		var scale := avail_w / total_w
		left_w *= scale
		right_w *= scale
	diagram.draw_string(font, Vector2(0.0, 12.0), "RAW VIDEO FRAME", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VpxTheme.MUTED)
	diagram.draw_string(font, Vector2(left_w + gap, 12.0), "IN YOUR HEADSET", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VpxTheme.MUTED)
	var frame_rect := Rect2(Vector2(0.0, header_h), Vector2(left_w, avail_h))
	var head_rect := Rect2(Vector2(left_w + gap, header_h), Vector2(right_w, avail_h))
	draw_frame(diagram, frame_rect, current_proj, current_stereo, false)
	draw_headset(diagram, head_rect, current_proj, current_stereo)


static func _spec_for(proj: int, stereo: int) -> Dictionary:
	for item in GUIDE_FORMATS:
		if int(item["proj"]) == proj and int(item["stereo"]) == stereo:
			return item
	var stereo_str := "" if stereo == 0 else (" SBS" if stereo == 1 else " OU")
	var tag_stereo := "_MONO" if stereo == 0 else ("_SBS" if stereo == 1 else "_OU")
	match proj:
		Settings.ProjectionMode.FISHEYE:
			return {"label": "Fisheye" + stereo_str, "proj": proj, "stereo": stereo, "aspect": "1:1 / 2:1", "tag": "_FISHEYE" + tag_stereo, "desc": "Circular fisheye projection inside dark lens margins."}
		Settings.ProjectionMode.EAC:
			return {"label": "360° EAC" + stereo_str, "proj": proj, "stereo": stereo, "aspect": "3:2", "tag": "_EAC" + tag_stereo, "desc": "Equi-angular cubemap packing 6 sphere faces in a 3×2 grid."}
		Settings.ProjectionMode.CUBEMAP:
			return {"label": "360° Cube" + stereo_str, "proj": proj, "stereo": stereo, "aspect": "3:2", "tag": "_CUBEMAP" + tag_stereo, "desc": "Standard cubemap storing 6 square faces in a 3×2 grid."}
	return {"label": "2D", "proj": proj, "stereo": stereo, "aspect": "16:9", "tag": "_FLAT_MONO", "desc": "Single flat rectangle in front of you."}


static func draw_frame(canvas: Control, rect: Rect2, proj: int, stereo: int, compact: bool) -> void:
	var c_left := VpxTheme.ACCENT
	var c_right := VpxTheme.FAVORITE
	var c_bg := Color(VpxTheme.SURFACE_0, 0.92)
	var c_line := Color(VpxTheme.TEXT, 0.35)
	var c_dim := Color(VpxTheme.MUTED, 0.45)
	var font := canvas.get_theme_default_font()
	var font_sz := 10 if compact else 12
	canvas.draw_rect(rect, c_bg, true)
	canvas.draw_rect(rect, VpxTheme.BORDER_STRONG, false, 1.5)
	var panes: Array[Rect2] = []
	if stereo == Settings.Stereo.SIDE_BY_SIDE:
		var half_w := rect.size.x * 0.5
		panes = [Rect2(rect.position, Vector2(half_w, rect.size.y)), Rect2(rect.position + Vector2(half_w, 0.0), Vector2(half_w, rect.size.y))]
	elif stereo == Settings.Stereo.OVER_UNDER:
		var half_h := rect.size.y * 0.5
		panes = [Rect2(rect.position, Vector2(rect.size.x, half_h)), Rect2(rect.position + Vector2(0.0, half_h), Vector2(rect.size.x, half_h))]
	else:
		panes = [rect]
	for i in panes.size():
		var pane := panes[i]
		var tint := c_left if i == 0 else c_right
		var shift := (-1.0 if i == 0 else 1.0) * (3.0 if not compact else 1.5) if panes.size() > 1 else 0.0
		if proj == Settings.ProjectionMode.EAC or proj == Settings.ProjectionMode.CUBEMAP:
			var is_eac := proj == Settings.ProjectionMode.EAC
			var labels := ["L", "F", "R", "D", "B", "U"] if is_eac else ["R", "L", "U", "D", "F", "B"]
			var cw := pane.size.x / 3.0
			var ch := pane.size.y / 2.0
			for row in 2:
				for col in 3:
					var cell := Rect2(pane.position + Vector2(col * cw, row * ch), Vector2(cw, ch)).grow(-1.0)
					var face_tint := tint if panes.size() > 1 else (c_left if (row + col) % 2 == 0 else c_right)
					canvas.draw_rect(cell, Color(face_tint, 0.16 if is_eac else 0.12), true)
					canvas.draw_rect(cell, Color(face_tint, 0.55) if is_eac else c_line, false, 1.1)
					var cx := cell.position.x + cell.size.x * 0.5
					var cy := cell.position.y + cell.size.y * 0.5
					if is_eac:
						var rx := cell.size.x * 0.34
						var ry := cell.size.y * 0.36
						for side in [-1.0, 1.0]:
							var pts_v := PackedVector2Array([
								Vector2(cx + side * rx * 0.55, cell.position.y + 1.5),
								Vector2(cx + side * rx, cy),
								Vector2(cx + side * rx * 0.55, cell.end.y - 1.5),
							])
							var pts_h := PackedVector2Array([
								Vector2(cell.position.x + 1.5, cy + side * ry * 0.55),
								Vector2(cx, cy + side * ry),
								Vector2(cell.end.x - 1.5, cy + side * ry * 0.55),
							])
							canvas.draw_polyline(pts_v, Color(face_tint, 0.62), 1.0)
							canvas.draw_polyline(pts_h, Color(face_tint, 0.62), 1.0)
					else:
						var gcol := Color(VpxTheme.TEXT, 0.36)
						canvas.draw_line(Vector2(cx, cell.position.y + 1.0), Vector2(cx, cell.end.y - 1.0), gcol, 1.0)
						canvas.draw_line(Vector2(cell.position.x + 1.0, cy), Vector2(cell.end.x - 1.0, cy), gcol, 1.0)
					if not compact:
						var lbl: String = labels[row * 3 + col]
						canvas.draw_string(font, cell.position + Vector2(cw * 0.5 - 4.0, ch * 0.5 + 4.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, VpxTheme.TEXT)
		elif proj == Settings.ProjectionMode.FISHEYE:
			var r := minf(pane.size.x, pane.size.y) * 0.43
			var center := pane.get_center()
			canvas.draw_circle(center, r, Color(tint, 0.18))
			canvas.draw_arc(center, r, 0.0, TAU, 32, tint, 1.5)
			canvas.draw_arc(center, r * 0.55, 0.0, TAU, 24, Color(tint, 0.45), 1.0)
			canvas.draw_line(center + Vector2(-r, 0), center + Vector2(r, 0), Color(tint, 0.35), 1.0)
			canvas.draw_line(center + Vector2(0, -r), center + Vector2(0, r), Color(tint, 0.35), 1.0)
		elif proj == Settings.ProjectionMode.EQUIRECT_180 or proj == Settings.ProjectionMode.EQUIRECT_360:
			canvas.draw_rect(pane.grow(-1.0), Color(tint, 0.13), true)
			var cols := 6 if proj == Settings.ProjectionMode.EQUIRECT_360 else 4
			for ci in range(1, cols):
				var t := float(ci) / float(cols)
				var bend := (t - 0.5) * (pane.size.x * (0.14 if proj == Settings.ProjectionMode.EQUIRECT_180 else 0.04))
				var x0 := pane.position.x + pane.size.x * t
				var pts := PackedVector2Array([
					Vector2(x0 - bend, pane.position.y + 2.0),
					Vector2(x0 + shift * 0.4, pane.position.y + pane.size.y * 0.5),
					Vector2(x0 - bend, pane.end.y - 2.0),
				])
				canvas.draw_polyline(pts, Color(tint, 0.5), 1.0)
			for ri in [0.28, 0.5, 0.72]:
				var y: float = pane.position.y + pane.size.y * float(ri)
				canvas.draw_line(Vector2(pane.position.x + 2.0, y), Vector2(pane.end.x - 2.0, y), Color(tint, 0.42 if ri == 0.5 else 0.25), 1.0)
		else:
			canvas.draw_rect(pane.grow(-1.0), Color(tint, 0.13), true)
			var hor := pane.position.y + pane.size.y * 0.68
			var pts := PackedVector2Array([
				Vector2(pane.position.x + 3.0, hor),
				Vector2(pane.position.x + pane.size.x * 0.3 + shift, pane.position.y + pane.size.y * 0.42),
				Vector2(pane.position.x + pane.size.x * 0.58 + shift, hor),
				Vector2(pane.position.x + pane.size.x * 0.76 + shift, pane.position.y + pane.size.y * 0.5),
				Vector2(pane.end.x - 3.0, hor),
			])
			canvas.draw_polyline(pts, Color(tint, 0.65), 1.2)
		if panes.size() > 1 and not compact:
			var eye := "L" if i == 0 else "R"
			var badge_rect := Rect2(pane.position + Vector2(5, 4), Vector2(18, 16))
			canvas.draw_rect(badge_rect, Color(tint, 0.85), true)
			canvas.draw_string(font, badge_rect.position + Vector2(5, 13), eye, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VpxTheme.ON_ACCENT)
	if stereo == Settings.Stereo.SIDE_BY_SIDE:
		var sx := rect.position.x + rect.size.x * 0.5
		canvas.draw_line(Vector2(sx, rect.position.y), Vector2(sx, rect.end.y), c_dim, 1.5)
	elif stereo == Settings.Stereo.OVER_UNDER:
		var sy := rect.position.y + rect.size.y * 0.5
		canvas.draw_line(Vector2(rect.position.x, sy), Vector2(rect.end.x, sy), c_dim, 1.5)


static func draw_headset(canvas: Control, rect: Rect2, proj: int, stereo: int) -> void:
	var c_bg := Color(VpxTheme.SURFACE_0, 0.92)
	var font := canvas.get_theme_default_font()
	canvas.draw_rect(rect, c_bg, true)
	canvas.draw_rect(rect, VpxTheme.BORDER_STRONG, false, 1.5)
	var center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * (0.54 if proj in [1, 4, 5] else 0.68))
	var radius := minf(rect.size.x * 0.34, rect.size.y * 0.36)
	var fov_half := deg_to_rad(38.0)
	canvas.draw_colored_polygon(PackedVector2Array([
		center,
		center + Vector2(sin(-fov_half), -cos(-fov_half)) * radius * 0.95,
		center + Vector2(sin(fov_half), -cos(fov_half)) * radius * 0.95,
	]), Color(VpxTheme.ACCENT, 0.14))
	if proj == Settings.ProjectionMode.FLAT:
		var half_w := radius * 1.15
		var y := center.y - radius * 0.95
		canvas.draw_line(Vector2(center.x - half_w, y), Vector2(center.x + half_w, y), VpxTheme.ACCENT, 4.0)
		if stereo != Settings.Stereo.MONO:
			canvas.draw_line(Vector2(center.x - half_w, y - 5.0), Vector2(center.x + half_w, y - 5.0), VpxTheme.FAVORITE, 2.0)
	elif proj == Settings.ProjectionMode.EQUIRECT_180 or proj == Settings.ProjectionMode.FISHEYE:
		canvas.draw_arc(center, radius, PI, TAU, 32, VpxTheme.ACCENT, 4.0)
		if stereo != Settings.Stereo.MONO:
			canvas.draw_arc(center, radius + 5.0, PI, TAU, 32, VpxTheme.FAVORITE, 2.0)
	else:
		canvas.draw_arc(center, radius, PI, TAU, 32, VpxTheme.ACCENT, 4.0)
		canvas.draw_arc(center, radius, 0.0, PI, 32, Color(VpxTheme.ACCENT, 0.45), 3.0)
		if stereo != Settings.Stereo.MONO:
			canvas.draw_arc(center, radius + 5.0, 0.0, TAU, 40, Color(VpxTheme.FAVORITE, 0.72), 1.8)
	canvas.draw_circle(center, 7.0, VpxTheme.SURFACE_3)
	canvas.draw_arc(center, 7.0, 0.0, TAU, 16, VpxTheme.TEXT, 1.5)
	canvas.draw_rect(Rect2(center + Vector2(-6.5, -8.5), Vector2(13.0, 5.0)), VpxTheme.ACCENT if stereo == Settings.Stereo.MONO else VpxTheme.FAVORITE, true)
	var badge := "2D MONO" if stereo == Settings.Stereo.MONO else ("3D SBS" if stereo == Settings.Stereo.SIDE_BY_SIDE else "3D OU")
	canvas.draw_string(font, Vector2(rect.position.x + 8.0, rect.end.y - 7.0), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, VpxTheme.FAVORITE if stereo != Settings.Stereo.MONO else VpxTheme.MUTED)
