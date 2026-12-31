extends Node3D

const FONT_OF_WIDTH := 0.027
const FONT_OF_HEIGHT := 0.075
const BASE_MARGIN := 0.05
const SIDE_MARGIN := 0.06
const EXTRA_BELOW := 0.45
const CANVAS_WIDTH := 1920
const CANVAS_MAX_HEIGHT := 2400
const SUPERSAMPLE := 1.0
const CURVE_SEGMENTS := 48
const IMMERSIVE_FOV := 60.0
const IMMERSIVE_ASPECT := 16.0 / 9.0
const FOLLOW_ANGLE := 30.0
const FOLLOW_SETTLE := 3.0
const FOLLOW_RATE := 3.0
const SURFACE_LIFT := 0.004
const BOX_COLOR := Color(0.0, 0.0, 0.0, 0.62)
const ITALIC_SKEW := 0.2
const BOLD_EMBOLDEN := 0.7
const OUTLINE_RATIO := 0.14
const RENDER_PASSES := 2
const EYE_DISTANCE := 0.063
const MAX_LIFT := 0.65
const LIFT_APPROACH := 4.5
const LIFT_RECEDE := 2.5

var player: VPXPlayer
var screen: MeshInstance3D
var camera: Node3D
var origin: XROrigin3D
var video_layer: Node
var viewport: SubViewport
var bottom_label: RichTextLabel
var top_label: RichTextLabel
var bitmap_layer: Control
var quad: MeshInstance3D
var mesh: QuadMesh
var material: ShaderMaterial
var xr_layer: OpenXRCompositionLayer
var xr_layer_kind := ""
var xr_layer_native := false
var xr_layer_unsupported := false
var xr_unsupported_kinds := {}
var shown_key := ""
var picture := Vector2.ONE
var canvas_size := Vector2i.ZERO
var follow := Vector3.ZERO
var gliding := false
var textures := {}
var render_passes := 0
var size_format_key := ""
var suppressed := false
var lift := 0.0
var _last_flat_curve := -1.0
var _last_flat_rot := 0.0
var _last_quad_y_offset := 0.0
var _last_geom_key := Vector4.ZERO
var _last_cue_ids := PackedInt32Array()
var _last_fmt_proj := -1
var _last_fmt_stereo := -1
var _last_fmt_sub_size := -1.0
var _last_label_style: Array = []
var osd_clearance := 0.0
var _shown_clearance := 0.0
var _applied_clearance := -1.0


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.set_meta("vpx_text_size_exempt", true)
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.transparent_bg = true
	viewport.size_2d_override_stretch = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var canvas := Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(canvas)
	bitmap_layer = Control.new()
	bitmap_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bitmap_layer)
	bottom_label = _make_label(Control.GROW_DIRECTION_BEGIN)
	top_label = _make_label(Control.GROW_DIRECTION_END)
	canvas.add_child(bottom_label)
	canvas.add_child(top_label)
	mesh = QuadMesh.new()
	mesh.subdivide_width = CURVE_SEGMENTS
	quad = MeshInstance3D.new()
	quad.mesh = mesh
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/subtitle.gdshader")
	material.set_shader_parameter("subtitle_texture", viewport.get_texture())
	material.render_priority = 8
	quad.material_override = material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.extra_cull_margin = 2.0
	add_child(quad)
	visible = false
	Settings.changed.connect(_invalidate_subtitles)
	player.tracks.changed.connect(_invalidate_subtitles)


func _make_label(grow: Control.GrowDirection) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 0.0
	label.anchor_bottom = 0.0
	label.grow_vertical = grow
	var base: Font = ThemeDB.fallback_font
	var italic := FontVariation.new()
	italic.base_font = base
	italic.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(ITALIC_SKEW, 1.0), Vector2.ZERO)
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = BOLD_EMBOLDEN
	var bold_italic := FontVariation.new()
	bold_italic.base_font = base
	bold_italic.variation_embolden = BOLD_EMBOLDEN
	bold_italic.variation_transform = italic.variation_transform
	label.add_theme_font_override("italics_font", italic)
	label.add_theme_font_override("bold_font", bold)
	label.add_theme_font_override("bold_italics_font", bold_italic)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	return label


func _process(delta: float) -> void:
	var screen_shown: bool = screen.visible or bool(screen.get("hidden_by_layer"))
	var has_sub: bool = screen_shown and not suppressed and not player.current_path.is_empty() and player.tracks.subtitle_choice >= 0
	var cues: Array = player.tracks.active_cues() if has_sub else []
	if cues.is_empty():
		if visible:
			visible = false
			shown_key = ""
			textures.clear()
			_teardown_xr_layer()
		elif xr_layer != null:
			_teardown_xr_layer()
		lift = 0.0
		return
	_update_geometry()
	if Settings.projection != _last_fmt_proj or Settings.stereo != _last_fmt_stereo or not is_equal_approx(Settings.subtitle_size, _last_fmt_sub_size):
		_last_fmt_proj = Settings.projection
		_last_fmt_stereo = Settings.stereo
		_last_fmt_sub_size = Settings.subtitle_size
		size_format_key = _format_key()
		shown_key = ""
		lift = 0.0
	var key := _cue_key(cues)
	if key != shown_key:
		shown_key = key
		_applied_clearance = -1.0
		_render(cues)
	_update_osd_clearance(delta)
	visible = true
	_place(delta)
	_sync_xr_layer()
	if render_passes > 0:
		render_passes -= 1
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _invalidate_subtitles() -> void:
	shown_key = ""


func _exit_tree() -> void:
	if Settings.changed.is_connected(_invalidate_subtitles):
		Settings.changed.disconnect(_invalidate_subtitles)
	if is_instance_valid(player) and is_instance_valid(player.tracks) and player.tracks.changed.is_connected(_invalidate_subtitles):
		player.tracks.changed.disconnect(_invalidate_subtitles)
	_teardown_xr_layer()


func needs_3d_overlay() -> bool:
	var bend: float = float(screen.curve_inverse_radius()) if screen != null and _flat() else 0.0
	var kind := "cylinder" if bend > 0.0001 else "quad"
	var unsupported := xr_layer_unsupported or bool(xr_unsupported_kinds.get(kind, false)) or _uses_shader_rotation()
	if not unsupported:
		return false
	if visible:
		return true
	return player != null and player.tracks != null and player.tracks.subtitle_choice >= 0 and not suppressed and not player.current_path.is_empty()


func _sync_xr_layer() -> void:
	var layer_active := video_layer != null and video_layer.has_method("is_active") and bool(video_layer.call("is_active"))
	if not visible or not layer_active or origin == null or not get_viewport().use_xr or _uses_shader_rotation():
		_teardown_xr_layer()
		quad.visible = true
		return
	var bend: float = float(screen.curve_inverse_radius()) if _flat() else 0.0
	var kind := "cylinder" if bend > 0.0001 else "quad"
	if xr_unsupported_kinds.get(kind, false):
		_teardown_xr_layer()
		quad.visible = true
		return
	if xr_layer == null or xr_layer_kind != kind:
		_teardown_xr_layer()
		if kind == "cylinder":
			xr_layer = OpenXRCompositionLayerCylinder.new()
		else:
			xr_layer = OpenXRCompositionLayerQuad.new()
		xr_layer_kind = kind
		xr_layer.layer_viewport = viewport
		xr_layer.sort_order = 1
		xr_layer.enable_hole_punch = false
		xr_layer.alpha_blend = true
		xr_layer.eye_visibility = OpenXRCompositionLayer.EYE_VISIBILITY_BOTH
		xr_layer.swapchain_state_min_filter = OpenXRCompositionLayer.FILTER_LINEAR
		xr_layer.swapchain_state_mag_filter = OpenXRCompositionLayer.FILTER_LINEAR
		origin.add_child(xr_layer)
		xr_layer_native = xr_layer.is_natively_supported()
		if not xr_layer_native:
			_teardown_xr_layer()
			xr_unsupported_kinds[kind] = true
			quad.visible = true
			return
		xr_unsupported_kinds.erase(kind)
		render_passes = maxi(render_passes, RENDER_PASSES)
	quad.visible = false
	var to_origin := origin.global_transform.affine_inverse()
	var layer_scale := maxf(quad.global_basis.get_scale().x, 0.01)
	var quad_pose := Transform3D(quad.global_basis.orthonormalized(), quad.global_position)
	if xr_layer is OpenXRCompositionLayerCylinder:
		var cylinder := xr_layer as OpenXRCompositionLayerCylinder
		var radius := (1.0 / maxf(bend, 0.0001)) * layer_scale
		var width := mesh.size.x * layer_scale
		var height := maxf(mesh.size.y * layer_scale, 0.01)
		var angle := clampf(width / maxf(radius, 0.001), 0.001, 6.2830)
		cylinder.radius = radius
		cylinder.central_angle = angle
		cylinder.aspect_ratio = (radius * angle) / height
		cylinder.transform = to_origin * quad_pose * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, radius))
	elif xr_layer is OpenXRCompositionLayerQuad:
		var q := xr_layer as OpenXRCompositionLayerQuad
		q.quad_size = mesh.size * layer_scale
		q.transform = to_origin * quad_pose


func _teardown_xr_layer() -> void:
	if xr_layer != null:
		xr_layer.queue_free()
		xr_layer = null
	xr_layer_kind = ""
	xr_layer_native = false


func _effective_clearance() -> float:
	return _shown_clearance * maxf(cos(deg_to_rad(Settings.flat_rotation)), 0.0) if _flat() else _shown_clearance


func _update_osd_clearance(delta: float) -> void:
	var target := clampf(osd_clearance, 0.0, 0.32)
	var rate := 14.0 if target > _shown_clearance else 8.0
	if not is_equal_approx(_shown_clearance, target):
		_shown_clearance = lerpf(_shown_clearance, target, 1.0 - exp(-delta * rate))
		if absf(_shown_clearance - target) < 0.001:
			_shown_clearance = target
	var eff := _effective_clearance()
	if absf(eff - _applied_clearance) < 0.001:
		return
	_applied_clearance = eff
	var picture_px := float(canvas_size.x) * picture.y / maxf(picture.x, 0.001)
	var bottom_y := picture_px * (1.0 - BASE_MARGIN - Settings.subtitle_offset - eff)
	var height := maxf(bottom_label.offset_bottom - bottom_label.offset_top, bottom_label.get_combined_minimum_size().y)
	bottom_label.offset_bottom = bottom_y
	bottom_label.offset_top = bottom_y - height
	bitmap_layer.position.y = -eff * picture_px
	render_passes = maxi(render_passes, RENDER_PASSES)


func _cue_key(cues: Array) -> String:
	var n := cues.size()
	if n == _last_cue_ids.size() and not shown_key.is_empty():
		var same := true
		for i in n:
			if int(cues[i]["id"]) != _last_cue_ids[i]:
				same = false
				break
		if same:
			return shown_key
	_last_cue_ids.resize(n)
	var ids := PackedStringArray()
	ids.resize(n)
	for i in n:
		var cid := int(cues[i]["id"])
		_last_cue_ids[i] = cid
		ids[i] = str(cid)
	return "%s|%v|%v|%.3f|%s" % [",".join(ids), picture.snappedf(0.001), canvas_size, _active_size(), size_format_key]


func _format_key() -> String:
	return "%d:%d:%.3f" % [Settings.projection, Settings.stereo, Settings.subtitle_size]


func _active_size() -> float:
	return Settings.subtitle_size


func _flat() -> bool:
	return Settings.projection == Settings.ProjectionMode.FLAT and screen.mesh is QuadMesh


func _flat_picture_size() -> Vector2:
	var base_w := Settings.flat_screen_width()
	if screen != null and screen.has_method("flat_source_aspect"):
		return Vector2(base_w, base_w / maxf(float(screen.call("flat_source_aspect")), 0.05))
	return (screen.mesh as QuadMesh).size


func _uses_shader_rotation() -> bool:
	return _flat() and screen != null and float(screen.curve_inverse_radius()) > 0.0001 and absf(Settings.flat_rotation) > 0.001


func _update_geometry() -> void:
	var is_flat := _flat()
	var flat_size := _flat_picture_size() if is_flat else Vector2.ZERO
	var shader_rot := _uses_shader_rotation()
	var gkey := Vector4(1.0 if is_flat else 0.0, flat_size.x if is_flat else Settings.subtitle_distance, flat_size.y if is_flat else 0.0, 1.0 if shader_rot else 0.0)
	if gkey == _last_geom_key:
		return
	_last_geom_key = gkey
	if is_flat:
		picture = flat_size
	else:
		var width := 2.0 * Settings.subtitle_distance * tan(deg_to_rad(IMMERSIVE_FOV) * 0.5)
		picture = Vector2(width, width / IMMERSIVE_ASPECT)
	var ratio := picture.y / maxf(picture.x, 0.001)
	var width_px := maxi(1, mini(CANVAS_WIDTH, int(CANVAS_MAX_HEIGHT / maxf(ratio * (1.0 + EXTRA_BELOW), 0.001))))
	var size := Vector2i(width_px, int(round(width_px * ratio * (1.0 + EXTRA_BELOW))))
	var world := Vector2(picture.x, picture.y * (1.0 + EXTRA_BELOW))
	if mesh.size != world:
		mesh.size = world
	mesh.subdivide_depth = CURVE_SEGMENTS if shader_rot else 0
	quad.position.y = 0.0 if shader_rot else -picture.y * EXTRA_BELOW * 0.5
	quad.extra_cull_margin = maxf(2.0, world.length())
	if size != canvas_size:
		canvas_size = size
		viewport.size_2d_override = size
		viewport.size = Vector2i(Vector2(size) * SUPERSAMPLE)
		shown_key = ""


func _render(cues: Array) -> void:
	var width := float(canvas_size.x)
	var picture_px := width * picture.y / maxf(picture.x, 0.001)
	var scale := _active_size()
	var font_size := int(round(minf(width * FONT_OF_WIDTH, picture_px * FONT_OF_HEIGHT) * scale))
	var bottom := PackedStringArray()
	var top := PackedStringArray()
	var live := {}
	for child in bitmap_layer.get_children():
		bitmap_layer.remove_child(child)
		child.queue_free()
	for cue in cues:
		if cue.has("image"):
			live[cue["id"]] = true
			_add_bitmap(cue, width, picture_px)
			continue
		var converted := ass_to_bbcode(cue["text"], cue["ass"])
		if converted["text"].strip_edges().is_empty():
			continue
		(top if converted["top"] else bottom).append(converted["text"])
	for id in textures.keys():
		if not live.has(id):
			textures.erase(id)
	var color: Color = Settings.SUBTITLE_COLORS[clampi(Settings.subtitle_color, 0, Settings.SUBTITLE_COLORS.size() - 1)]
	var style_key := [font_size, color, Settings.subtitle_box, width]
	if style_key != _last_label_style:
		_last_label_style = style_key
		for label in [bottom_label, top_label]:
			label.add_theme_font_size_override("normal_font_size", font_size)
			label.add_theme_font_size_override("italics_font_size", font_size)
			label.add_theme_font_size_override("bold_font_size", font_size)
			label.add_theme_font_size_override("bold_italics_font_size", font_size)
			label.add_theme_color_override("default_color", color)
			label.add_theme_constant_override("outline_size", 0 if Settings.subtitle_box else maxi(2, int(font_size * OUTLINE_RATIO)))
			label.add_theme_constant_override("shadow_offset_x", 0 if Settings.subtitle_box else maxi(1, font_size / 20))
			label.add_theme_constant_override("shadow_offset_y", 0 if Settings.subtitle_box else maxi(1, font_size / 16))
			label.add_theme_constant_override("text_highlight_h_padding", font_size / 3)
			label.add_theme_constant_override("text_highlight_v_padding", font_size / 10)
			label.add_theme_constant_override("line_separation", font_size / 5 if Settings.subtitle_box else 0)
			label.offset_left = width * SIDE_MARGIN
			label.offset_right = -width * SIDE_MARGIN
	var eff_clearance := _effective_clearance()
	var bottom_y := picture_px * (1.0 - BASE_MARGIN - Settings.subtitle_offset - eff_clearance)
	bottom_label.offset_bottom = bottom_y
	bottom_label.offset_top = bottom_y
	bitmap_layer.position.y = -eff_clearance * picture_px
	_applied_clearance = eff_clearance
	top_label.offset_top = picture_px * BASE_MARGIN
	top_label.offset_bottom = top_label.offset_top
	bottom_label.text = _boxed("\n".join(bottom))
	top_label.text = _boxed("\n".join(top))
	bottom_label.visible = not bottom.is_empty()
	top_label.visible = not top.is_empty()
	render_passes = RENDER_PASSES


func _boxed(text: String) -> String:
	if text.is_empty() or not Settings.subtitle_box:
		return text
	return "[bgcolor=#%s]%s[/bgcolor]" % [BOX_COLOR.to_html(true), text]


func _add_bitmap(cue: Dictionary, width: float, picture_px: float) -> void:
	var id: int = cue["id"]
	if not textures.has(id):
		textures[id] = ImageTexture.create_from_image(cue["image"])
	var rect: Rect2 = cue["rect"]
	var scale := _active_size()
	var size := rect.size * Vector2(width, picture_px) * scale
	var bottom_center := Vector2((rect.position.x + rect.size.x * 0.5) * width, (rect.position.y + rect.size.y) * picture_px - Settings.subtitle_offset * picture_px)
	var view := TextureRect.new()
	view.texture = textures[id]
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.position = bottom_center - Vector2(size.x * 0.5, size.y)
	view.size = size
	bitmap_layer.add_child(view)


func _place(delta: float) -> void:
	if _flat():
		var curve: float = screen.curve_inverse_radius()
		var rot_deg := float(Settings.flat_rotation) if absf(Settings.flat_rotation) > 0.001 else 0.0
		var effective_rot := -rot_deg if (Settings.flat_flip_h != Settings.flat_flip_v) else rot_deg
		var shader_rot := curve > 0.0001 and effective_rot != 0.0
		var rot_basis := Basis(Vector3.BACK, -deg_to_rad(effective_rot)) if (not shader_rot and effective_rot != 0.0) else Basis.IDENTITY
		var base := screen.global_transform * Transform3D(rot_basis, Vector3(0.0, 0.0, SURFACE_LIFT))
		var target := _target_lift()
		if not _depth_enabled():
			lift = 0.0
		else:
			lift = lerpf(lift, target, 1.0 - exp(-delta * (LIFT_APPROACH if target > lift else LIFT_RECEDE)))
		var head := camera.global_position
		var shrink := maxf(0.1, 1.0 - lift / maxf(head.distance_to(base.origin), 0.5))
		global_transform = Transform3D(base.basis.scaled(Vector3.ONE * shrink), head + (base.origin - head) * shrink)
		var target_rot := effective_rot if shader_rot else 0.0
		var target_off := -picture.y * EXTRA_BELOW * 0.5 if shader_rot else 0.0
		if not is_equal_approx(curve, _last_flat_curve):
			_last_flat_curve = curve
			material.set_shader_parameter("flat_curve", curve)
		if not is_equal_approx(target_rot, _last_flat_rot):
			_last_flat_rot = target_rot
			material.set_shader_parameter("flat_rotation", target_rot)
		if not is_equal_approx(target_off, _last_quad_y_offset):
			_last_quad_y_offset = target_off
			material.set_shader_parameter("quad_y_offset", target_off)
		return
	if not is_equal_approx(_last_flat_curve, 0.0):
		_last_flat_curve = 0.0
		material.set_shader_parameter("flat_curve", 0.0)
	if not is_equal_approx(_last_flat_rot, 0.0):
		_last_flat_rot = 0.0
		material.set_shader_parameter("flat_rotation", 0.0)
	if not is_equal_approx(_last_quad_y_offset, 0.0):
		_last_quad_y_offset = 0.0
		material.set_shader_parameter("quad_y_offset", 0.0)
	scale = Vector3.ONE
	var forward := FloatPanel.level_forward(camera)
	if follow == Vector3.ZERO:
		follow = forward
	var angle := rad_to_deg(follow.angle_to(forward))
	if angle > FOLLOW_ANGLE:
		gliding = true
	if gliding:
		follow = follow.slerp(forward, 1.0 - exp(-delta * FOLLOW_RATE)).normalized()
		gliding = angle > FOLLOW_SETTLE
	global_position = camera.global_position + follow * Settings.subtitle_distance
	look_at(camera.global_position, FloatPanel.frame.y, true)


func _depth_enabled() -> bool:
	return get_viewport().use_xr and _flat() and Settings.stereo != Settings.Stereo.MONO and not Settings.single_eye


func _target_lift() -> float:
	if not _depth_enabled():
		return 0.0
	return minf(Settings.subtitle_depth, MAX_LIFT)


static func scene_lift(parallax: float, distance: float) -> float:
	if parallax >= 0.0:
		return 0.0
	return distance * -parallax / (EYE_DISTANCE - parallax)


func recenter() -> void:
	follow = Vector3.ZERO
	gliding = false


static func ass_to_bbcode(text: String, is_ass: bool) -> Dictionary:
	if not is_ass and not text.contains("["):
		return {"text": text.strip_edges(), "top": false}
	var chunks := PackedStringArray()
	var top := false
	var drawing := false
	var open := {"i": false, "b": false, "u": false, "s": false, "color": false}
	var i := 0
	var run_start := 0
	var length := text.length()
	while i < length:
		var c := text[i]
		if is_ass and c == "{":
			if not drawing and i > run_start:
				chunks.append(text.substr(run_start, i - run_start))
			var close := text.find("}", i)
			if close < 0:
				close = length
			for tag in text.substr(i + 1, close - i - 1).split("\\", false):
				var result := _apply_tag(tag.strip_edges(), open)
				if not str(result["bbcode"]).is_empty():
					chunks.append(result["bbcode"])
				if result.has("top"):
					top = result["top"]
				if result.has("drawing"):
					drawing = result["drawing"]
			i = close + 1
			run_start = i
			continue
		if is_ass and c == "\\" and i + 1 < length:
			var next := text[i + 1]
			if next == "N" or next == "n" or next == "h":
				if not drawing and i > run_start:
					chunks.append(text.substr(run_start, i - run_start))
				if not drawing:
					chunks.append(" " if next == "h" else "\n")
				i += 2
				run_start = i
				continue
		if c == "[":
			if not drawing and i > run_start:
				chunks.append(text.substr(run_start, i - run_start))
			if not drawing:
				chunks.append("[lb]")
			i += 1
			run_start = i
			continue
		i += 1
	if not drawing and length > run_start:
		chunks.append(text.substr(run_start, length - run_start))
	for tag in ["color", "s", "u", "b", "i"]:
		if open[tag]:
			chunks.append("[/%s]" % tag)
	return {"text": "".join(chunks).strip_edges(), "top": top}


static func _apply_tag(tag: String, open: Dictionary) -> Dictionary:
	var result := {"bbcode": ""}
	if tag.is_empty():
		return result
	for style in ["i", "b", "u", "s"]:
		if tag == style + "1" or (style == "b" and tag.length() > 1 and tag[0] == "b" and tag.substr(1).is_valid_int() and int(tag.substr(1)) >= 600):
			if not open[style]:
				open[style] = true
				result["bbcode"] = "[%s]" % style
			return result
		if tag == style + "0" or (style == "b" and tag.length() > 1 and tag[0] == "b" and tag.substr(1).is_valid_int() and int(tag.substr(1)) < 600 and int(tag.substr(1)) > 1):
			if open[style]:
				open[style] = false
				result["bbcode"] = "[/%s]" % style
			return result
	if tag.begins_with("an") and tag.substr(2).is_valid_int():
		result["top"] = int(tag.substr(2)) >= 7
	elif tag.begins_with("a") and tag.substr(1).is_valid_int():
		result["top"] = int(tag.substr(1)) >= 5
	elif tag.begins_with("p") and tag.substr(1).is_valid_int():
		result["drawing"] = int(tag.substr(1)) > 0
	elif tag.to_lower().begins_with("c&h") or tag.to_lower().begins_with("1c&h"):
		var hex := tag.substr(tag.to_lower().find("&h") + 2).replace("&", "").lpad(6, "0")
		hex = hex.substr(hex.length() - 6)
		if hex.is_valid_hex_number(false):
			var bbcode := "[/color]" if open["color"] else ""
			open["color"] = true
			result["bbcode"] = bbcode + "[color=#%s%s%s]" % [hex.substr(4, 2), hex.substr(2, 2), hex.substr(0, 2)]
	elif tag == "r":
		var closing := ""
		for style in ["color", "s", "u", "b", "i"]:
			if open[style]:
				open[style] = false
				closing += "[/%s]" % style
		result["bbcode"] = closing
	return result
