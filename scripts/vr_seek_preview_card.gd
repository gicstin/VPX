extends RefCounted

const SeekPreviews := preload("res://scripts/seek_previews.gd")
const RoundedArtworkShader := preload("res://shaders/rounded_artwork.gdshader")
const CANVAS_W := 1100.0
const PREVIEW_WIDTH := 472.0
const PREVIEW_HEIGHT := 300.0
const COMPACT_PREVIEW_HEIGHT := 54.0

var preview_panel: Panel
var image_back: Panel
var preview_image: TextureRect
var loading_icon: TextureRect
var delta_badge: PanelContainer
var delta_label: Label
var preview_label: Label
var compact := false
var caret_top_y := PREVIEW_HEIGHT
var preview_status := ""


func build(root: Control, tabular_font: FontVariation, surface_style: StyleBoxFlat) -> void:
	preview_panel = Panel.new()
	preview_panel.size = Vector2(PREVIEW_WIDTH, PREVIEW_HEIGHT)
	preview_panel.add_theme_stylebox_override("panel", surface_style)
	preview_panel.visible = false
	root.add_child(preview_panel)

	image_back = Panel.new()
	image_back.position = Vector2(12, 10)
	image_back.size = Vector2(SeekPreviews.FRAME_SIZE)
	image_back.add_theme_stylebox_override("panel", VpxTheme.outlined(VpxTheme.RAISED, Color(1.0, 1.0, 1.0, 0.08), 1, 10, 0, 0))
	preview_panel.add_child(image_back)

	var preview_mat := ShaderMaterial.new()
	preview_mat.shader = RoundedArtworkShader
	preview_mat.set_shader_parameter("bounds", image_back.size)
	preview_mat.set_shader_parameter("corner_radius", 10.0)
	preview_image = TextureRect.new()
	preview_image.position = image_back.position
	preview_image.size = image_back.size
	preview_image.material = preview_mat
	preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_panel.add_child(preview_image)

	loading_icon = TextureRect.new()
	loading_icon.size = Vector2(36, 36)
	loading_icon.position = image_back.position + (image_back.size - Vector2(36, 36)) * 0.5
	loading_icon.pivot_offset = Vector2(18, 18)
	loading_icon.texture = VpxTheme.icon("loading", 36)
	loading_icon.modulate = VpxTheme.ACCENT_HOVER
	loading_icon.visible = false
	preview_panel.add_child(loading_icon)

	delta_badge = PanelContainer.new()
	delta_badge.add_theme_stylebox_override("panel", VpxTheme.flat(Color(VpxTheme.SURFACE_0, 0.86), 8, 9, 2))
	delta_badge.visible = false
	delta_label = Label.new()
	delta_label.add_theme_font_override("font", tabular_font)
	delta_label.add_theme_font_size_override("font_size", 17)
	delta_label.add_theme_color_override("font_color", VpxTheme.ACCENT_HOVER)
	delta_badge.add_child(delta_label)
	preview_panel.add_child(delta_badge)

	preview_label = Label.new()
	preview_label.position = Vector2(14, 268)
	preview_label.size = Vector2(444, 26)
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_label.clip_text = true
	preview_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preview_label.add_theme_font_override("font", tabular_font)
	preview_label.add_theme_font_size_override("font_size", 20)
	preview_label.add_theme_color_override("font_color", VpxTheme.TEXT)
	preview_panel.add_child(preview_label)


func set_compact(value: bool, center_x: float) -> void:
	if compact == value:
		return
	compact = value
	image_back.visible = not compact
	preview_image.visible = not compact
	if compact:
		loading_icon.visible = false
		delta_badge.visible = false
	preview_panel.size = Vector2(PREVIEW_WIDTH, COMPACT_PREVIEW_HEIGHT if compact else PREVIEW_HEIGHT)
	preview_label.position = Vector2(14, 15 if compact else 268)
	if center_x >= 0.0:
		position_group(center_x)


func position_group(center_x: float) -> void:
	var px := clampf(center_x - PREVIEW_WIDTH * 0.5, 8.0, CANVAS_W - PREVIEW_WIDTH - 8.0)
	var py := (PREVIEW_HEIGHT - COMPACT_PREVIEW_HEIGHT) if compact else 0.0
	preview_panel.position = Vector2(px, py)
	caret_top_y = py + (COMPACT_PREVIEW_HEIGHT if compact else PREVIEW_HEIGHT)


func format_label(player: VPXPlayer, seconds: float, extra := "") -> String:
	var total := int(seconds)
	var text := "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
	var mark_name := player.active_mark_name(seconds)
	if not mark_name.is_empty():
		text += " · " + mark_name.left(28)
	if not extra.is_empty():
		text += " · " + extra
	return text


func sync_label(player: VPXPlayer, label_time: float) -> bool:
	if label_time < 0.0:
		if not preview_label.text.is_empty():
			preview_label.text = ""
			return true
		return false
	var wanted := format_label(player, label_time, preview_status)
	if preview_label.text != wanted:
		preview_label.text = wanted
		return true
	return false


func refresh(previews: SeekPreviews, player: VPXPlayer, query_time: float, label_time: float, center_x: float, requester: Object) -> bool:
	if previews.path != player.current_path and previews.unavailable_reason.is_empty():
		previews.prepare(player)
	var changed := false
	if not previews.unavailable_reason.is_empty() and previews.path != player.current_path:
		if not compact:
			changed = true
		set_compact(true, center_x)
		var next_status := previews.status(query_time)
		if preview_status != next_status:
			preview_status = next_status
			changed = true
		if sync_label(player, label_time):
			changed = true
		return changed
	if compact:
		changed = true
	set_compact(false, center_x)
	var frame: Texture2D = previews.frame(query_time, requester) if previews.path == player.current_path else null
	if frame == null:
		var st := previews.status(query_time)
		var next_status := st if preview_image.texture == null or st != "Loading preview…" else ""
		if preview_status != next_status:
			preview_status = next_status
			changed = true
		var next_loading := preview_image.texture == null and st == "Loading preview…"
		if loading_icon.visible != next_loading:
			loading_icon.visible = next_loading
			changed = true
		if sync_label(player, label_time):
			changed = true
		if sync_delta(label_time, player.stream_position):
			changed = true
		return changed
	if preview_status != "":
		preview_status = ""
		changed = true
	if loading_icon.visible:
		changed = true
	if apply_frame(frame):
		changed = true
	if sync_label(player, label_time):
		changed = true
	if sync_delta(label_time, player.stream_position):
		changed = true
	return changed


func apply_frame(frame: Texture2D) -> bool:
	loading_icon.visible = false
	if frame == preview_image.texture:
		return false
	preview_image.texture = frame
	return true


func sync_delta(target_time: float, current_time: float) -> bool:
	if target_time < 0.0 or compact or preview_image.texture == null:
		var was_visible := delta_badge.visible
		delta_badge.visible = false
		return was_visible
	var diff := target_time - current_time
	if absf(diff) < 1.0:
		var was_visible := delta_badge.visible
		delta_badge.visible = false
		return was_visible
	var sign_ch := "+" if diff >= 0.0 else "−"
	var abs_sec := int(roundf(absf(diff)))
	var text := "%s%d:%02d:%02d" % [sign_ch, abs_sec / 3600, (abs_sec / 60) % 60, abs_sec % 60] if abs_sec >= 3600 else "%s%d:%02d" % [sign_ch, abs_sec / 60, abs_sec % 60]
	if delta_label.text != text or not delta_badge.visible:
		delta_label.text = text
		delta_badge.visible = true
		delta_badge.reset_size()
		delta_badge.position = Vector2(image_back.position.x + image_back.size.x - delta_badge.size.x - 10.0, image_back.position.y + 10.0)
		return true
	return false


func step(delta: float) -> bool:
	if loading_icon.visible:
		loading_icon.rotation = fmod(loading_icon.rotation + delta * TAU * 1.15, TAU)
		return true
	return false


func clear_images() -> void:
	preview_image.texture = null
	loading_icon.visible = false
	delta_badge.visible = false


func hide_all() -> void:
	preview_status = ""
	preview_panel.visible = false
	clear_images()
	preview_label.text = ""
