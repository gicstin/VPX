extends RefCounted

const PanoramaFiles := preload("res://scripts/panorama_files.gd")
const FormatDetector := preload("res://scripts/format_detector.gd")

static var _audio_ext_map := {}
static var _image_ext_map := {}
static var _ext_kind_map := {}
static var _hdr_ext_map := {"exr": true, "hdr": true}
static var _ext_icons := ["film", "photo", "audio"]
static var _sheen_tex: GradientTexture2D
static var _rating_styles: Dictionary = {}
static var _scrub_bar_style: StyleBoxFlat
static var _scrub_fill_style: StyleBoxFlat
static var _scrub_fill_accent := Color(0, 0, 0, 0)
static var _lib: Node
static var _mi: Node
static var _tips: Node
static var _empty_dict := {}


static func _ensure_als() -> void:
	if is_instance_valid(_lib) and is_instance_valid(_mi) and is_instance_valid(_tips):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_lib = tree.root.get_node_or_null(^"Library")
	_mi = tree.root.get_node_or_null(^"MediaInfo")
	_tips = tree.root.get_node_or_null(^"Tooltips")


static func _ext_lower(media: String) -> String:
	var end := media.length()
	var q := media.find("?")
	if q >= 0 and q < end:
		end = q
	var h := media.find("#")
	if h >= 0 and h < end:
		end = h
	if end <= 0:
		return ""
	var dot := media.rfind(".", end - 1)
	var slash := media.rfind("/", end - 1)
	if dot <= slash:
		return ""
	return media.substr(dot + 1, end - dot - 1).to_lower()


static func _ensure_ext_maps() -> void:
	if not _ext_kind_map.is_empty():
		return
	for ext: String in PanoramaFiles.IMAGE_EXTENSIONS:
		_image_ext_map[ext] = true
		_ext_kind_map[ext] = 1
	for ext: String in VPXPlayer.AUDIO_EXTENSIONS:
		_audio_ext_map[ext] = true
		_ext_kind_map[ext] = 2


static func is_audio_ext(media: String) -> bool:
	_ensure_ext_maps()
	var ext := _ext_lower(media)
	return not ext.is_empty() and _audio_ext_map.has(ext)


static func _format_text(media: String, info: Dictionary, image: bool, prefs: Variant) -> String:
	if image and info.get("cube", false):
		return "360°"
	var has_prefs := prefs is Dictionary
	var saved: Variant = (prefs as Dictionary).get("format") if has_prefs else null
	var label := ""
	var alpha := false
	var has_saved_alpha := false
	if saved is Dictionary:
		label = VPXPlayer.format_label(int(saved.get("projection", 0)), int(saved.get("stereo", 0)))
		has_saved_alpha = saved.has("alpha_mask")
		alpha = int(saved["alpha_mask"]) != 0 if has_saved_alpha else VPXPlayer.tags_from_name(media)["alpha"]
	else:
		var height := float(info.get("height", 0))
		var aspect := float(info.get("width", 0)) / height if height > 0.0 else 0.0
		var guess := VPXPlayer.guess_format(media, aspect, info.get("meta", {}))
		if guess["tagged"] or (image and guess["projection"] != Settings.ProjectionMode.FLAT):
			label = VPXPlayer.format_label(guess["projection"], guess["stereo"])
		alpha = int(guess.get("alpha", 0)) != 0
	if not has_saved_alpha and has_prefs:
		alpha = alpha or int((prefs as Dictionary).get(VPXPlayer.ALPHA_PROBE_KEY, 0)) != 0
	return ("Passthrough" if label.is_empty() else label + "  α") if alpha else label


static func _sync_watched_badge(card: Variant, prefs: Variant, has_prefs: bool, image: bool, is_audio: bool) -> void:
	var show_watched := false
	var count := 0
	var audio := is_audio
	if has_prefs and not image:
		var listens := int((prefs as Dictionary).get("listen_count", 0))
		audio = listens > 0 or is_audio
		count = listens if audio else int((prefs as Dictionary).get("view_count", 0))
		show_watched = count > 0
	if show_watched:
		var wb := ensure_watched_badge(card)
		if wb != null:
			if wb.get_child_count() > 0 and wb.get_child(0).get_child_count() > 0:
				var check_icon := wb.get_child(0).get_child(0) as TextureRect
				if check_icon != null and not check_icon.modulate.is_equal_approx(VpxTheme.ACCENT_HOVER):
					check_icon.modulate = VpxTheme.ACCENT_HOVER
			if not wb.visible:
				wb.visible = true
			var wtxt := "%d %s%s" % [count, "listen" if audio else "view", "" if count == 1 else "s"]
			if card.watched_label.text != wtxt:
				card.watched_label.text = wtxt
			var wtip := "%s — playback reached 90%% of the duration" % ("Listened" if audio else "Watched")
			if wb.tooltip_text != wtip:
				wb.tooltip_text = wtip
			card._position_playing_badge()
	elif card._watched_badge != null and card._watched_badge.visible:
		card._watched_badge.visible = false
		card._position_playing_badge()


static func ensure_sheen(card: Variant) -> TextureRect:
	if card._hover_sheen != null or card.thumb_bg == null:
		return card._hover_sheen
	if _sheen_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
		g.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.48), Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.0)])
		_sheen_tex = GradientTexture2D.new()
		_sheen_tex.gradient = g
		_sheen_tex.fill_from = Vector2(0.0, 0.0)
		_sheen_tex.fill_to = Vector2(0.0, 1.0)
		_sheen_tex.width = 4
		_sheen_tex.height = 96
	var sheen := TextureRect.new()
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheen.texture = _sheen_tex
	sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	sheen.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheen.modulate.a = 0.0
	sheen.visible = false
	card.thumb_bg.add_child(sheen)
	card._hover_sheen = sheen
	card._sync_thumb_material()
	return sheen


static func ensure_scrub(card: Variant) -> void:
	if card._scrub_bar != null or card.thumb_bg == null or card.frame == null:
		return
	var sb := Panel.new()
	sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sb.offset_left = 8
	sb.offset_right = -8
	sb.offset_top = -10
	sb.offset_bottom = -5
	if _scrub_bar_style == null:
		_scrub_bar_style = VpxTheme.flat(Color(0.0, 0.0, 0.0, 0.6), 3, 0, 0)
	sb.add_theme_stylebox_override("panel", _scrub_bar_style)
	sb.visible = false
	card.thumb_bg.add_child(sb)
	var sf := Panel.new()
	sf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sf.anchor_left = 0.0; sf.anchor_top = 0.0; sf.anchor_bottom = 1.0; sf.anchor_right = 0.0
	if _scrub_fill_style == null or not _scrub_fill_accent.is_equal_approx(VpxTheme.ACCENT_HOVER):
		_scrub_fill_accent = VpxTheme.ACCENT_HOVER
		_scrub_fill_style = VpxTheme.accent_flat(3, 0, 0, &"hover")
	sf.add_theme_stylebox_override("panel", _scrub_fill_style)
	sb.add_child(sf)
	var sbadge := PanelContainer.new()
	sbadge.theme_type_variation = &"Badge"
	sbadge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var slabel: Label = card._label(&"BadgeLabel")
	VpxTheme.apply_tabular_numerals(slabel)
	sbadge.add_child(slabel)
	sbadge.visible = false
	card.frame.add_child(sbadge)
	card._pin(sbadge, Vector2(card.BADGE_MARGIN, -card.BADGE_BOTTOM), false, true)
	card._scrub_bar = sb
	card.scrub_fill = sf
	card.scrub_badge = sbadge
	card.scrub_label = slabel


static func ensure_progress(card: Variant) -> ProgressBar:
	if card._progress != null or card.thumb_bg == null:
		return card._progress
	var bar := ProgressBar.new()
	bar.theme_type_variation = &"ResumeBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -9
	bar.offset_left = 8
	bar.offset_right = -8
	bar.offset_bottom = -5
	bar.visible = false
	card.thumb_bg.add_child(bar)
	card._progress = bar
	return bar


static func ensure_rating_badge(card: Variant) -> Button:
	if card._rating_badge != null:
		return card._rating_badge
	if card.layout == 0 and card.frame == null:
		return null
	if card.layout != 0 and card.star == null:
		return null
	var rb := Button.new()
	rb.focus_mode = Control.FOCUS_NONE
	rb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rb.add_theme_font_size_override("font_size", VpxTheme.font_caption())
	rb.add_theme_color_override("font_color", VpxTheme.FAVORITE)
	rb.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
	rb.add_theme_color_override("font_pressed_color", VpxTheme.TEXT)
	if _rating_styles.is_empty():
		_rating_styles = {
			"n": VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.88), Color(VpxTheme.FAVORITE, 0.55), 1, 999, 9, 3),
			"h": VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.28), VpxTheme.FAVORITE, 1, 999, 9, 3),
			"p": VpxTheme.outlined(Color(VpxTheme.FAVORITE, 0.36), VpxTheme.FAVORITE, 1, 999, 9, 3),
		}
	rb.add_theme_stylebox_override("normal", _rating_styles["n"])
	rb.add_theme_stylebox_override("hover", _rating_styles["h"])
	rb.add_theme_stylebox_override("pressed", _rating_styles["p"])
	VpxTheme.apply_tabular_numerals(rb)
	rb.pressed.connect(card._on_rating_pressed)
	if card.layout == 0:
		card.frame.add_child(rb)
		card._pin(rb, Vector2(-card.BADGE_MARGIN, card.BADGE_MARGIN), true, false)
	else:
		var parent: Node = card.star.get_parent()
		parent.add_child(rb)
		parent.move_child(rb, card.star.get_index())
		rb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rb.visible = false
	card._rating_badge = rb
	return rb


static func ensure_watched_badge(card: Variant) -> PanelContainer:
	if card._watched_badge != null or card.is_dir:
		return card._watched_badge
	if card.layout == 0 and card.frame == null:
		return null
	if card.layout != 0 and card.star == null:
		return null
	var wb := PanelContainer.new()
	wb.theme_type_variation = &"Badge"
	wb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var check_icon: TextureRect = card._icon_rect("check", 18, VpxTheme.ACCENT_HOVER)
	check_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(check_icon)
	var wl: Label = card._label(&"Caption")
	wl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(wl)
	wb.add_child(row)
	if card.layout == 0:
		card.frame.add_child(wb)
		card._pin(wb, Vector2(card.BADGE_MARGIN, -card.BADGE_BOTTOM), false, true)
	else:
		var parent: Node = card.star.get_parent()
		parent.add_child(wb)
		parent.move_child(wb, card.star.get_index())
		wb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wb.visible = false
	card._watched_badge = wb
	card.watched_label = wl
	return wb


static func ensure_format_badge(card: Variant) -> PanelContainer:
	if card._format_badge != null or card.frame == null:
		return card._format_badge
	var fb: PanelContainer = card._badge(&"AccentBadge")
	card._format_badge = fb
	card.format_label = fb.get_child(0)
	card._pin(fb, Vector2(card.BADGE_MARGIN, card.BADGE_MARGIN), false, false)
	return fb


static func ensure_duration_badge(card: Variant) -> PanelContainer:
	if card._duration_badge != null or card.frame == null:
		return card._duration_badge
	var db: PanelContainer = card._badge(&"Badge")
	card._duration_badge = db
	card.duration_label = db.get_child(0)
	VpxTheme.apply_tabular_numerals(card.duration_label)
	card._pin(db, Vector2(-card.BADGE_MARGIN, -card.BADGE_BOTTOM), true, true)
	return db


static func refresh(card: Variant) -> void:
	_ensure_als()
	var lib := _lib
	var mi := _mi
	var tips := _tips
	if card.title_label.text != card.title:
		card.title_label.text = card.title
	var path: String = card.path
	var media: String = card.cover if card.is_dir else path
	var path_prefs: Variant = lib.entries.get(path)
	var fav := bool((path_prefs as Dictionary).get("favorite", false)) if path_prefs is Dictionary else false
	if card.star.button_pressed != fav:
		card.star.set_pressed_no_signal(fav)
	var show_star: bool = not card.plain
	if card.star.visible != show_star:
		card.star.visible = show_star
	card._show_star()
	var rating_target: String = path if card.is_dir and not card.single else media
	if rating_target.is_empty():
		rating_target = path
	var rating_prefs: Variant = path_prefs if rating_target == path else lib.entries.get(rating_target)
	var r := 0 if (card.plain or rating_target.is_empty() or not (rating_prefs is Dictionary)) else int((rating_prefs as Dictionary).get("rating", 0))
	if r > 0:
		var rb := ensure_rating_badge(card)
		if rb != null:
			var rfont := VpxTheme.font_caption()
			if rb.get_theme_font_size("font_size") != rfont:
				rb.add_theme_font_size_override("font_size", rfont)
			if not rb.visible:
				rb.visible = true
			var rtxt := "★ %d" % r
			if rb.text != rtxt:
				rb.text = rtxt
				tips.set_text(rb, "Rated %s (%d / 5) · Click to change rating" % [lib.rating_stars(r), r])
	elif card._rating_badge != null and card._rating_badge.visible:
		card._rating_badge.visible = false
	if card.is_dir and card.cover.is_empty():
		if card.meta_label != null:
			if card.meta_label.text != card.context:
				card.meta_label.text = card.context
			card._sync_meta()
		if card.side_label != null:
			if not card.side_label.text.is_empty():
				card.side_label.text = ""
			if card.side_label.visible:
				card.side_label.visible = false
		return
	var has_info: bool = mi.entries.has(media)
	var info: Dictionary = mi.info(media) if has_info else _empty_dict
	var texture: Texture2D = mi.textures.get(media) if mi.textures.has(media) else (mi.thumbnail(media) if has_info else null)
	if texture != null or card.base_thumbnail != null or card.scrubbing_preview or card.thumb == null or card.thumb.texture != null or card.thumb.visible or (card.placeholder != null and not card.placeholder.visible):
		card._apply_thumbnail(texture, media)
	_ensure_ext_maps()
	var ext := _ext_lower(media)
	var kind: int = int(_ext_kind_map.get(ext, 0))
	var image: bool = kind == 1
	var is_audio: bool = kind == 2
	var width := int(info.get("width", 0)) if not info.is_empty() else 0
	var height := int(info.get("height", 0)) if not info.is_empty() else 0
	var duration := float(info.get("duration", 0.0)) if not info.is_empty() else 0.0
	var prefs: Variant = path_prefs if media == path else lib.entries.get(media)
	var has_prefs := prefs is Dictionary
	var resume_at := float((prefs as Dictionary).get("position", 0.0)) if has_prefs else 0.0
	var dir_folder: bool = card.is_dir and not card.single
	var format := ""
	if dir_folder:
		format = "%d items" % card.cover_count
	elif not (has_prefs and (prefs as Dictionary).get("format") is Dictionary) and info.is_empty() and not image:
		var tags := FormatDetector.tags_from_name(media)
		var proj: int = tags["projection"]
		var st: int = tags["stereo"]
		if proj >= 0 and st >= 0:
			format = VPXPlayer.format_label(proj, st)
		elif proj >= 0:
			format = VPXPlayer.format_label(proj, 0)
		elif st >= 0 and (tags["projection_conflict"] or tags["half"]):
			format = VPXPlayer.format_label(0, st)
		if bool(tags["alpha"]) or (has_prefs and int((prefs as Dictionary).get(VPXPlayer.ALPHA_PROBE_KEY, 0)) != 0):
			format = "Passthrough" if format.is_empty() else format + "  α"
	else:
		format = _format_text(media, info, image, prefs)
	var resolution := VPXPlayer.resolution_label(width, height) if width > 0 and not dir_folder else ""
	var length := ""
	if not dir_folder:
		if duration > 0.0:
			length = mi.duration_text(duration)
		elif image and _hdr_ext_map.has(ext):
			length = ext.to_upper()
		elif image and bool(info.get("hdr", false)):
			length = "HDR"
	var status := "%s left" % mi.duration_text(maxf(duration - resume_at, 0.0)) if (not dir_folder and resume_at > 0.0 and duration > 0.0) else ""
	if not card.is_dir:
		_sync_watched_badge(card, prefs, has_prefs, image, is_audio)
	var quality: String = card._quality_text(media) if media.begins_with("http") else ""
	if int(card.layout) == 0:
		if not format.is_empty():
			var fb := ensure_format_badge(card)
			if fb != null:
				card._set_badge(fb, card.format_label, format)
		elif card._format_badge != null and card._format_badge.visible:
			card._format_badge.visible = false
		if not length.is_empty():
			var db := ensure_duration_badge(card)
			if db != null:
				card._set_badge(db, card.duration_label, length)
		elif card._duration_badge != null and card._duration_badge.visible:
			card._duration_badge.visible = false
		var detail: String = quality if not quality.is_empty() else resolution
		var second: String = status if not status.is_empty() else (card.context if not card.context.is_empty() else ("Folder" if dir_folder else str(card._size_text(media))))
		var meta_txt := (detail + " · " + second) if (not detail.is_empty() and not second.is_empty()) else (detail if not detail.is_empty() else second)
		if card.meta_label.text != meta_txt:
			card.meta_label.text = meta_txt
	else:
		if card.res_badge != null:
			card._set_badge(card.res_badge, card.res_label, quality)
		var parts := PackedStringArray()
		for part in [card.context, format, resolution, status if not status.is_empty() else ("" if dir_folder else card._size_text(media))]:
			if not part.is_empty():
				parts.append(part)
		if card.meta_label != null:
			var meta_txt := "  ·  ".join(parts)
			if card.meta_label.text != meta_txt:
				card.meta_label.text = meta_txt
			card._sync_meta()
		if card.side_label != null:
			if card.side_label.text != length:
				card.side_label.text = length
			var show_side := not length.is_empty()
			if card.side_label.visible != show_side:
				card.side_label.visible = show_side
	var show_prog := resume_at > 0.0 and duration > 0.0
	if show_prog:
		var bar := ensure_progress(card)
		if bar != null:
			if not bar.visible:
				bar.visible = true
			var prog_val := clampf(resume_at / maxf(duration, 1.0), 0.0, 1.0)
			if not is_equal_approx(bar.value, prog_val):
				bar.value = prog_val
	elif card._progress != null and card._progress.visible:
		card._progress.visible = false
	if card.placeholder != null:
		var target_mod := Color(VpxTheme.FAINT, 0.6) if (not info.is_empty() and info.has("failed")) else VpxTheme.FAINT
		if card.placeholder.modulate != target_mod:
			card.placeholder.modulate = target_mod


static func rebind(card: Variant, p_path: String, p_title: String, p_context: String, p_icon: String) -> void:
	if card.scrubbing_preview or (card._scrub_bar != null and card._scrub_bar.visible):
		card._clear_hover_scrub()
	var had_hover: bool = card.is_hovered or card.hover_amount > 0.0
	card.is_hovered = false
	card.hover_amount = 0.0
	if card.is_processing():
		card.set_process(false)
	if card.playing_badge != null and card.playing_badge.visible:
		card.set_playing(false)
	card.base_thumbnail = null
	card.path = p_path
	card.cover = ""
	card.cover_count = 0
	card.single = false
	var is_dir: bool = card.is_dir
	var want_toggle := not is_dir
	if card.toggle_mode != want_toggle:
		card.toggle_mode = want_toggle
	var t: String = p_title if not p_title.is_empty() else (p_path.get_file() if is_dir else card.pretty_name(p_path))
	card.title = p_path if t.is_empty() else t
	card.context = p_context
	if not card.tooltip_text.is_empty():
		card.tooltip_text = ""
	if card.button_pressed:
		card.set_pressed_no_signal(false)
	if card.has_meta("vpx_tooltip_text"):
		card.remove_meta("vpx_tooltip_text")
	var icon_name := p_icon if not p_icon.is_empty() else "folder"
	card.icon_name = icon_name
	if had_hover and card.thumb != null:
		card.thumb.scale = Vector2.ONE
		card._sync_thumb_material(1.0)
	if card._hover_sheen != null and card._hover_sheen.visible:
		card._hover_sheen.visible = false
		card._hover_sheen.modulate.a = 0.0
	if card.placeholder != null:
		var is_card: bool = int(card.layout) == 0
		var icon_sz := (52 if VpxTheme.is_vr() else 40) if is_card else (30 if VpxTheme.is_vr() else 24)
		var ph_icon := icon_name
		if icon_name == "folder" and not is_dir:
			_ensure_ext_maps()
			ph_icon = _ext_icons[int(_ext_kind_map.get(_ext_lower(p_path), 0))]
		var ph_key := "%s:%d" % [ph_icon, icon_sz]
		if card._last_ph_key != ph_key:
			card._last_ph_key = ph_key
			card.placeholder.texture = VpxTheme.icon(ph_icon, icon_sz)
	refresh(card)
