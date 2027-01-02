extends VBoxContainer

signal rename_requested(path: String)

const Rows := preload("res://scripts/rows.gd")
const ProfileControls := preload("res://scripts/profile_controls.gd")

const DEFAULT_SLOTS := ["filename", "lying_down", "passthrough", "flat_rotation", "playback_speed"]
const FALLBACK_CFG := "user://quick-slots.cfg"
const CATALOG := [
	{"id": "filename", "label": "Current filename", "vr_only": false},
	{"id": "lying_down", "label": "Lying down mode", "vr_only": false},
	{"id": "lock_horizon", "label": "Lock horizon", "vr_only": true},
	{"id": "passthrough", "label": "Environment", "vr_only": false},
	{"id": "video_follow", "label": "Video follows gaze", "vr_only": true},
	{"id": "flat_move_mode", "label": "2D screen drag", "vr_only": true},
	{"id": "flat_video_pan", "label": "Pan zoomed 2D videos with grip", "vr_only": true, "video_only": true},
	{"id": "flat_rotation", "label": "Rotate / spin", "vr_only": false},
	{"id": "screen_size", "label": "Screen size", "vr_only": false},
	{"id": "screen_curve", "label": "Screen curve", "vr_only": false},
	{"id": "picture_zoom", "label": "Picture zoom", "vr_only": false},
	{"id": "brightness", "label": "Brightness", "vr_only": false},
	{"id": "swap_eyes", "label": "Swap eyes", "vr_only": false},
	{"id": "playback_speed", "label": "Playback speed", "vr_only": false},
	{"id": "audio_filter", "label": "Loudness filter", "vr_only": false},
	{"id": "spatial_audio", "label": "Spatial audio", "vr_only": false},
	{"id": "speaker_display", "label": "Speaker display", "vr_only": false},
	{"id": "subtitle_delay", "label": "Subtitle delay", "vr_only": false},
	{"id": "sleep_timer", "label": "Sleep timer", "vr_only": false},
	{"id": "favorite_rating", "label": "Favourite & rating", "vr_only": false},
	{"id": "view_profile", "label": "Viewing profile", "vr_only": false},
]

const ENV_OPTIONS := [
	["Black", Settings.Background.BLACK],
	["Passthrough", Settings.Background.PASSTHROUGH],
	["Cinema", Settings.Background.CINEMA],
	["Panorama", Settings.Background.PANORAMA],
]

static var slot_getter: Callable
static var slot_setter: Callable
static var _fallback_loaded := false
static var _fallback_slots := PackedStringArray()

var qp: Control
var count_label: Label
var customize_button: Button
var drawer: PanelContainer
var drawer_list: VBoxContainer
var slots_container: VBoxContainer
var _slot_nodes := {}
var _filename_label: Label
var _filename_meta: Label
var _copy_btn: Button
var _rename_btn: Button
var _reset_btn: Button
var _copy_reset_left := 0.0
var _env_buttons: Array[Button] = []
var _fav_button: Button
var _star_buttons: Array[Button] = []
var _action_buttons: Array[Button] = []
var _drawer_accent := Color(0, 0, 0, 0)


static func valid_ids() -> Dictionary:
	var out := {}
	for item in CATALOG:
		out[str(item["id"])] = true
	return out


static func sanitize_slots(raw: Variant) -> PackedStringArray:
	var allowed := valid_ids()
	var result := PackedStringArray()
	var seen := {}
	if raw is PackedStringArray or raw is Array:
		for entry in raw:
			var id := str(entry).strip_edges()
			if allowed.has(id) and not seen.has(id):
				seen[id] = true
				result.append(id)
	return result


static func load_slots() -> PackedStringArray:
	if slot_getter.is_valid():
		var raw: Variant = slot_getter.call()
		return PackedStringArray(DEFAULT_SLOTS) if raw == null else sanitize_slots(raw)
	if Settings != null and "quick_custom_slots" in Settings:
		return sanitize_slots(Settings.get("quick_custom_slots"))
	if not _fallback_loaded:
		_fallback_loaded = true
		var cfg := ConfigFile.new()
		if cfg.load(FALLBACK_CFG) == OK and cfg.has_section_key("quick", "slots"):
			_fallback_slots = sanitize_slots(cfg.get_value("quick", "slots", []))
		else:
			_fallback_slots = PackedStringArray(DEFAULT_SLOTS)
	return _fallback_slots.duplicate()


static func save_slots(slots: PackedStringArray) -> void:
	var clean := sanitize_slots(slots)
	if slot_setter.is_valid():
		slot_setter.call(clean)
		return
	if Settings != null and "quick_custom_slots" in Settings:
		Settings.apply("quick_custom_slots", clean)
		return
	_fallback_loaded = true
	_fallback_slots = clean.duplicate()
	var cfg := ConfigFile.new()
	cfg.set_value("quick", "slots", clean)
	cfg.save(FALLBACK_CFG)


static func reset_slots() -> void:
	save_slots(PackedStringArray(DEFAULT_SLOTS))


func setup(quick_panel: Control) -> void:
	qp = quick_panel


func _ready() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", VpxTheme.gap_inner())

	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8)
	bar.add_theme_constant_override("v_separation", 6)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(bar)

	count_label = Label.new()
	count_label.theme_type_variation = &"SectionTitle"
	count_label.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(count_label)

	customize_button = Button.new()
	customize_button.text = "Customize slots"
	customize_button.icon = VpxTheme.icon("tune", 20)
	customize_button.toggle_mode = true
	customize_button.focus_mode = FOCUS_NONE
	customize_button.theme_type_variation = &"Chip"
	customize_button.custom_minimum_size.y = 42 if VpxTheme.is_vr() else 34
	customize_button.toggled.connect(func(on: bool) -> void:
		drawer.visible = on
		if on:
			_rebuild_drawer())
	bar.add_child(customize_button)

	drawer = PanelContainer.new()
	drawer.theme_type_variation = &"SectionCard"
	drawer.visible = false
	drawer.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(drawer)

	var drawer_body := VBoxContainer.new()
	drawer_body.add_theme_constant_override("separation", 6)
	drawer.add_child(drawer_body)

	var drawer_head := HFlowContainer.new()
	drawer_head.add_theme_constant_override("h_separation", 8)
	drawer_head.add_theme_constant_override("v_separation", 6)
	drawer_body.add_child(drawer_head)

	var drawer_hint := Label.new()
	drawer_hint.text = "Pick and reorder your pinned controls."
	drawer_hint.theme_type_variation = &"Hint"
	drawer_hint.size_flags_horizontal = SIZE_EXPAND_FILL
	drawer_head.add_child(drawer_hint)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset defaults"
	_reset_btn.icon = VpxTheme.icon("reset", 18)
	_reset_btn.focus_mode = FOCUS_NONE
	_reset_btn.theme_type_variation = &"Chip"
	_reset_btn.custom_minimum_size.y = 38 if VpxTheme.is_vr() else 30
	_reset_btn.pressed.connect(func() -> void:
		reset_slots()
		rebuild())
	drawer_head.add_child(_reset_btn)

	drawer_list = VBoxContainer.new()
	drawer_list.add_theme_constant_override("separation", 4)
	drawer_body.add_child(drawer_list)

	slots_container = VBoxContainer.new()
	slots_container.size_flags_horizontal = SIZE_EXPAND_FILL
	slots_container.add_theme_constant_override("separation", VpxTheme.gap_inner())
	add_child(slots_container)

	if qp != null and qp.player != null:
		qp.player.opened.connect(_on_player_opened)
	Settings.changed.connect(_sync_dynamic)
	Library.rating_changed.connect(_on_rating_changed)
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)
	rebuild()


func _exit_tree() -> void:
	if qp != null and qp.player != null and qp.player.opened.is_connected(_on_player_opened):
		qp.player.opened.disconnect(_on_player_opened)
	if Settings.changed.is_connected(_sync_dynamic):
		Settings.changed.disconnect(_sync_dynamic)
	if Library.rating_changed.is_connected(_on_rating_changed):
		Library.rating_changed.disconnect(_on_rating_changed)
	if visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.disconnect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_sync_dynamic()


func _on_player_opened(_path: String) -> void:
	_sync_dynamic()


func _on_rating_changed(path: String, _rating: int) -> void:
	if qp != null and qp.player != null and path == qp.player.current_path:
		_sync_dynamic()


func toggle_customize(on: bool) -> void:
	customize_button.button_pressed = on


func add_slot(id: String) -> void:
	var slots := load_slots()
	if not valid_ids().has(id) or id in slots:
		return
	slots.append(id)
	save_slots(slots)
	rebuild()


func remove_slot(id: String) -> void:
	var next := PackedStringArray()
	for entry in load_slots():
		if entry != id:
			next.append(entry)
	save_slots(next)
	rebuild()


func move_slot(id: String, delta: int) -> void:
	var slots := load_slots()
	var idx := slots.find(id)
	if idx < 0:
		return
	var target := clampi(idx + delta, 0, slots.size() - 1)
	if target == idx:
		return
	slots.remove_at(idx)
	slots.insert(target, id)
	save_slots(slots)
	rebuild()


func _catalog_item(id: String) -> Dictionary:
	for item in CATALOG:
		if str(item["id"]) == id:
			return item
	return {}


func rebuild() -> void:
	if slots_container == null:
		return
	for child in slots_container.get_children():
		slots_container.remove_child(child)
		child.queue_free()
	_slot_nodes.clear()
	_filename_label = null
	_filename_meta = null
	_copy_btn = null
	_rename_btn = null
	_env_buttons.clear()
	_fav_button = null
	_star_buttons.clear()
	_action_buttons.clear()
	var slots := load_slots()
	count_label.text = "CUSTOM (%d)" % slots.size()
	if slots.is_empty():
		var card := _slot_card("Empty")
		Rows.hint(card, "No controls pinned. Open Customize slots above to add controls.")
		slots_container.add_child(card.get_meta("_card_panel"))
	else:
		for id in slots:
			var item := _catalog_item(id)
			if item.is_empty():
				continue
			var node := _build_slot(id)
			_slot_nodes[id] = node
			slots_container.add_child(node)
	refresh_visibility()
	if drawer != null and drawer.visible:
		_rebuild_drawer()
	_sync_dynamic()


func _rebuild_drawer() -> void:
	if drawer_list == null:
		return
	_drawer_accent = VpxTheme.ACCENT
	for child in drawer_list.get_children():
		drawer_list.remove_child(child)
		child.queue_free()
	var pinned := load_slots()
	var ordered: Array[Dictionary] = []
	for id in pinned:
		var item := _catalog_item(id)
		if not item.is_empty():
			ordered.append(item)
	for item in CATALOG:
		if not (str(item["id"]) in pinned):
			ordered.append(item)
	var btn_h := 38 if VpxTheme.is_vr() else 30
	for item in ordered:
		var id := str(item["id"])
		var idx := pinned.find(id)
		var is_pinned := idx >= 0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		var check := CheckBox.new()
		check.text = str(item["label"]) + (" (VR)" if bool(item["vr_only"]) else "")
		check.button_pressed = is_pinned
		check.focus_mode = FOCUS_NONE
		check.clip_text = true
		check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		check.size_flags_horizontal = SIZE_EXPAND_FILL
		check.custom_minimum_size.y = btn_h
		check.toggled.connect(func(on: bool) -> void:
			if on:
				add_slot(id)
			else:
				remove_slot(id))
		_style_drawer_check(check)
		row.add_child(check)
		var up := Button.new()
		up.text = "▲"
		up.focus_mode = FOCUS_NONE
		up.theme_type_variation = &"Chip"
		up.custom_minimum_size = Vector2(btn_h, btn_h)
		up.disabled = not is_pinned or idx == 0
		up.pressed.connect(func() -> void: move_slot(id, -1))
		row.add_child(up)
		var down := Button.new()
		down.text = "▼"
		down.focus_mode = FOCUS_NONE
		down.theme_type_variation = &"Chip"
		down.custom_minimum_size = Vector2(btn_h, btn_h)
		down.disabled = not is_pinned or idx >= pinned.size() - 1
		down.pressed.connect(func() -> void: move_slot(id, 1))
		row.add_child(down)
		drawer_list.add_child(row)


func _style_drawer_check(check: CheckBox) -> void:
	var r := VpxTheme.radius_sm()
	var mh := 12 if VpxTheme.is_vr() else 10
	var mv := 6 if VpxTheme.is_vr() else 4
	var sz := 22 if VpxTheme.is_vr() else 18
	check.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.8), VpxTheme.RIM_BORDER, 1, r, mh, mv))
	check.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.5), VpxTheme.RIM_BORDER, 1, r, mh, mv))
	check.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.ACCENT_HOVER, 1, r, mh, mv))
	check.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.14), Color(VpxTheme.ACCENT, 0.55), 1, r, mh, mv))
	check.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.22), VpxTheme.ACCENT_HOVER, 1, r, mh, mv))
	for role in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		check.add_theme_color_override(role, VpxTheme.TEXT)
	check.add_theme_constant_override("h_separation", 10 if VpxTheme.is_vr() else 8)
	var on_tex := VpxTheme.Icons.texture("checkbox_on", sz * 2, {"box": VpxTheme.ACCENT.to_html(false), "border": VpxTheme.ACCENT.to_html(false), "check": VpxTheme.ON_ACCENT.to_html(false)})
	var off_tex := VpxTheme.Icons.texture("checkbox_off", sz * 2, {"box": VpxTheme.FIELD.to_html(false), "border": VpxTheme.BORDER.to_html(false)})
	check.add_theme_icon_override("checked", on_tex)
	check.add_theme_icon_override("unchecked", off_tex)
	check.add_theme_constant_override("icon_max_width", sz)


func _slot_card(title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"SectionCard"
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", VpxTheme.gap_tight())
	inner.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.add_child(inner)
	if not title.is_empty():
		var head := Label.new()
		head.text = title.to_upper()
		head.theme_type_variation = &"SectionTitle"
		inner.add_child(head)
	inner.set_meta("_card_panel", panel)
	return inner


func _build_slot(id: String) -> Control:
	var card := _slot_card("")
	var panel: PanelContainer = card.get_meta("_card_panel")
	var hit := VpxTheme.min_hit()
	match id:
		"filename": _build_filename_slot(card, hit)
		"lying_down":
			Rows.toggle(card, "Lying down mode", &"follow_posture")
			var recenter := _chip("Center to gaze", "recenter", hit)
			recenter.size_flags_horizontal = SIZE_SHRINK_BEGIN
			recenter.pressed.connect(func() -> void:
				if qp != null:
					qp.recenter_requested.emit())
			card.add_child(recenter)
			Rows.hint(card, "Recenters the screen toward where you look in VR.")
		"lock_horizon": Rows.toggle(card, "Lock horizon", &"lock_horizon")
		"passthrough": _build_env_slot(card, hit)
		"video_follow": Rows.toggle(card, "Video follows gaze", &"video_follow")
		"flat_move_mode": Rows.flat_move_choice(card)
		"flat_video_pan": Rows.flat_pan_toggle(card)
		"flat_rotation": _build_rotation_slot(card, hit)
		"screen_size": Rows.stepper(card, "Size", &"screen_size", 20.0, 140.0, 5.0, {"suffix": "°"})
		"screen_curve": Rows.stepper(card, "Curve", &"screen_curve", 0.0, 1.0, 0.05, {"fast_step": 0.25, "scale": 100.0, "suffix": "%"})
		"picture_zoom": Rows.stepper(card, "Zoom", &"picture_zoom", Settings.ZOOM_MIN, Settings.ZOOM_MAX, 0.05, {"fast_step": 0.25, "scale": 100.0, "suffix": "%", "resettable": true})
		"brightness": Rows.stepper(card, "Brightness", &"brightness", 0.2, 2.0, 0.05, {"scale": 100.0, "suffix": "%"})
		"swap_eyes": Rows.toggle(card, "Swap eyes", &"swap_eyes")
		"playback_speed": Rows.stepper(card, "Speed", &"playback_speed", 0.5, 2.0, 0.25, {"decimals": 2, "suffix": "×", "resettable": true})
		"audio_filter": Rows.choice(card, "Loudness", &"audio_filter", PackedStringArray(["Off", "Even out", "Night mode"]))
		"spatial_audio": Rows.toggle(card, "Spatial audio", &"spatial_audio")
		"speaker_display": Rows.choice(card, "Speakers", &"speaker_display", PackedStringArray(["Off", "Stage", "Waves"]))
		"subtitle_delay": Rows.stepper(card, "Subtitle delay", &"subtitle_delay", -30.0, 30.0, 0.1, {"fast_step": 1.0, "decimals": 1, "suffix": " s", "resettable": true})
		"sleep_timer": Rows.choice(card, "Sleep timer", &"sleep_timer", PackedStringArray(["Off", "15 m", "30 m", "45 m", "60 m", "90 m", "End"]))
		"favorite_rating": _build_favorite_slot(card, hit)
		"view_profile": card.add_child(ProfileControls.new())
	return panel


func _build_filename_slot(card: VBoxContainer, hit: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_child(row)
	_filename_label = Label.new()
	_filename_label.size_flags_horizontal = SIZE_EXPAND_FILL
	_filename_label.clip_text = true
	_filename_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_filename_label.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(_filename_label)
	_copy_btn = _chip("Copy", "copy", hit)
	_copy_btn.pressed.connect(_copy_filename)
	row.add_child(_copy_btn)
	_rename_btn = _chip("Rename", "keyboard", hit)
	_rename_btn.pressed.connect(func() -> void:
		var p: String = qp.player.current_path if qp != null and qp.player != null else ""
		if not p.is_empty():
			rename_requested.emit(p))
	row.add_child(_rename_btn)
	_filename_meta = Rows.hint(card, "")


func _copy_filename() -> void:
	var p: String = qp.player.current_path if qp != null and qp.player != null else ""
	if p.is_empty():
		return
	DisplayServer.clipboard_set(p.get_file())
	if _copy_btn == null:
		return
	_copy_reset_left = 1.2
	_copy_btn.text = "Copied"
	Tooltips.set_text(_copy_btn, "Copied filename to clipboard")
	set_process(true)


func _process(delta: float) -> void:
	if _copy_reset_left <= 0.0:
		set_process(false)
		return
	_copy_reset_left -= delta
	if _copy_reset_left <= 0.0:
		set_process(false)
		if is_instance_valid(_copy_btn):
			_copy_btn.text = "Copy"
			Tooltips.set_text(_copy_btn, "Copy filename to clipboard")


func _build_env_slot(card: VBoxContainer, hit: int) -> void:
	var label := Label.new()
	label.text = "Environment"
	card.add_child(label)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	card.add_child(row)
	var group := ButtonGroup.new()
	for spec in ENV_OPTIONS:
		var btn := _chip(str(spec[0]), "", hit)
		btn.toggle_mode = true
		btn.button_group = group
		var bg_val := int(spec[1])
		btn.pressed.connect(func() -> void: Settings.apply("background", bg_val))
		row.add_child(btn)
		_env_buttons.append(btn)


func _build_rotation_slot(card: VBoxContainer, hit: int) -> void:
	Rows.stepper(card, "Rotate / spin", &"flat_rotation", -180.0, 180.0, 1.0, {"fast_step": 15.0, "suffix": "°", "resettable": true})
	var rot_row := HBoxContainer.new()
	rot_row.add_theme_constant_override("separation", 6)
	for spec in [["-90°", -90.0], ["+90°", 90.0], ["180°", 180.0], ["0°", 0.0]]:
		var b := _chip(str(spec[0]), "", hit)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		var d := float(spec[1])
		b.pressed.connect(func() -> void:
			if d == 0.0:
				Settings.apply("flat_rotation", 0.0)
			else:
				Settings.rotate_flat(d))
		rot_row.add_child(b)
	card.add_child(rot_row)


func _build_favorite_slot(card: VBoxContainer, hit: int) -> void:
	var frow := HFlowContainer.new()
	frow.add_theme_constant_override("h_separation", 6)
	frow.add_theme_constant_override("v_separation", 6)
	card.add_child(frow)
	_fav_button = _chip("Favourite", "star_outline", hit)
	_fav_button.toggle_mode = true
	_fav_button.pressed.connect(func() -> void:
		var p: String = qp.player.current_path if qp != null and qp.player != null else ""
		if not p.is_empty():
			Library.set_favorite(p, _fav_button.button_pressed)
			_sync_dynamic())
	frow.add_child(_fav_button)
	for star in range(1, 6):
		var sb := _chip("%d★" % star, "", hit)
		sb.toggle_mode = true
		var rating_val := star
		sb.pressed.connect(func() -> void:
			var p: String = qp.player.current_path if qp != null and qp.player != null else ""
			if not p.is_empty():
				Library.set_rating(p, 0 if Library.rating(p) == rating_val else rating_val)
				_sync_dynamic())
		frow.add_child(sb)
		_star_buttons.append(sb)


func _chip(text: String, icon_name: String, min_h: int) -> Button:
	var btn := Button.new()
	btn.text = text
	if not icon_name.is_empty():
		var icon := VpxTheme.icon(icon_name, 18)
		if icon != null:
			btn.icon = icon
	btn.focus_mode = FOCUS_NONE
	btn.theme_type_variation = &"Chip"
	btn.custom_minimum_size.y = min_h
	_action_buttons.append(btn)
	return btn


func refresh_visibility() -> void:
	var vr := VpxTheme.is_vr()
	for id in _slot_nodes:
		var item := _catalog_item(str(id))
		var node := _slot_nodes[id] as Control
		if node != null:
			node.visible = (vr or not bool(item.get("vr_only", false))) and (not bool(item.get("video_only", false)) or qp == null or qp.player == null or not qp.player.is_image())


func refresh_profile() -> void:
	if customize_button != null:
		customize_button.custom_minimum_size.y = 42 if VpxTheme.is_vr() else 34
	if _reset_btn != null:
		_reset_btn.custom_minimum_size.y = 38 if VpxTheme.is_vr() else 30
	add_theme_constant_override("separation", VpxTheme.gap_inner())
	if slots_container != null:
		slots_container.add_theme_constant_override("separation", VpxTheme.gap_inner())
	rebuild()


func _sync_dynamic() -> void:
	var path: String = qp.player.current_path if qp != null and qp.player != null else ""
	if _filename_label != null:
		if _copy_btn != null:
			_copy_btn.disabled = path.is_empty()
		if _rename_btn != null:
			_rename_btn.disabled = path.is_empty()
		if path.is_empty():
			_filename_label.text = "No media open"
			_filename_label.tooltip_text = ""
			_filename_meta.text = ""
		else:
			_filename_label.text = path.get_file()
			_filename_label.tooltip_text = path
			var fmt := VPXPlayer.format_label(Settings.projection, Settings.stereo)
			var meta := PackedStringArray([fmt])
			var tex: Texture2D = qp.player.get_video_texture()
			if tex != null and tex.get_height() > 0:
				var res := VPXPlayer.resolution_label(tex.get_width(), tex.get_height())
				if not res.is_empty():
					meta.append(res)
			elif qp.player.is_image():
				var res := VPXPlayer.resolution_label(int(qp.player.image_info.get("width", 0)), int(qp.player.image_info.get("height", 0)))
				if not res.is_empty():
					meta.append(res)
			_filename_meta.text = " · ".join(meta)
	if not _env_buttons.is_empty():
		for i in _env_buttons.size():
			_env_buttons[i].set_pressed_no_signal(Settings.background == int(ENV_OPTIONS[i][1]))
	if _fav_button != null:
		var has_path: bool = not path.is_empty()
		var fav := Library.is_favorite(path) if has_path else false
		_fav_button.disabled = not has_path
		_fav_button.set_pressed_no_signal(fav)
		_fav_button.icon = VpxTheme.icon("star" if fav else "star_outline", 18)
		var r := Library.rating(path) if has_path else 0
		for i in _star_buttons.size():
			_star_buttons[i].disabled = not has_path
			_star_buttons[i].set_pressed_no_signal(r == i + 1)
	if drawer != null and drawer.visible and _drawer_accent != VpxTheme.ACCENT:
		_rebuild_drawer()
