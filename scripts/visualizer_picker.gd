extends Dropdown

signal scene_selected

const TILE_SIZE := Vector2(160, 90)
const _GALLERY_PATH := "res://scripts/visualizer_gallery.gd"
const _THUMBS_PATH := "res://assets/visualizer_previews.png"
static var _gallery_builder_script: GDScript
static var _thumbnails_tex: Texture2D
static var _prewarm_started := false
static var _thumbs_req := false

static func prewarm() -> void:
	if _prewarm_started:
		return
	_prewarm_started = true
	if _thumbnails_tex == null:
		_thumbs_req = ResourceLoader.load_threaded_request(_THUMBS_PATH) == OK

static func _drain_thumbs(block := true) -> Texture2D:
	if _thumbs_req:
		var status := ResourceLoader.load_threaded_get_status(_THUMBS_PATH)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not block:
			return null
		_thumbs_req = false
		if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var res := ResourceLoader.load_threaded_get(_THUMBS_PATH)
			if res is Texture2D:
				return res
	return null

static func _gb() -> GDScript:
	if _gallery_builder_script == null:
		_gallery_builder_script = load(_GALLERY_PATH) as GDScript
	return _gallery_builder_script

static func _thumbs() -> Texture2D:
	if _thumbnails_tex == null:
		var loaded := _drain_thumbs()
		_thumbnails_tex = loaded if loaded != null else load(_THUMBS_PATH) as Texture2D
	return _thumbnails_tex

var external_button: Button
var selected: Button
var menu: VBoxContainer
var disabled_button: Button
var controls_button: Button
var starred_filter: Button
var random_button: Button
var overlay_toggle: CheckButton
var gallery_built := false
var pulled_state: Array = []
var pulled_favorites := PackedStringArray()
var tuning: VBoxContainer:
	get:
		_ensure_gallery()
		return _tuning
var adjustments: Dictionary:
	get:
		_ensure_gallery()
		var gb := _gb()
		gb.ensure_tuning(self)
		gb.ensure_mix(self)
		if _controls_dirty:
			_controls_dirty = false
			gb.pull_controls(self)
		return _adjustments
var gallery: ScrollContainer:
	get:
		_ensure_gallery()
		return _gallery
var tiles: Array[Button]:
	get:
		_ensure_gallery()
		_flush_tiles()
		return _tiles
var favorite_buttons: Array[Button]:
	get:
		_ensure_gallery()
		_flush_tiles()
		return _favorite_buttons
var empty_favorites: Label:
	get:
		_ensure_gallery()
		return _empty_favorites
var mix_controls: VBoxContainer:
	get:
		_ensure_gallery()
		var gb := _gb()
		gb.ensure_mix(self)
		if _controls_dirty:
			_controls_dirty = false
			gb.pull_controls(self)
		return _mix_controls
var column: VBoxContainer
var actions: HBoxContainer
var _scene_list: VBoxContainer
var _grid: GridContainer
var _mix_body: VBoxContainer
var _mixes: HBoxContainer
var _tuning_body: VBoxContainer
var _tuning: VBoxContainer
var _adjustments: Dictionary = {}
var _adjustment_rows: Array[Dictionary] = []
var _option_rows: Array[Dictionary] = []
var _toggle_rows: Array[Dictionary] = []
var _tile_parts: Array[Dictionary] = []
var _tile_starred := PackedInt32Array()
var _last_tile_pw := -1.0
var _last_tile_h := -1.0
var _tile_ph := 0.0
var _tile_w := 160
var _tuning_built := false
var _mix_built := false
var _controls_dirty := true
var _gallery: ScrollContainer
var _tiles: Array[Button] = []
var _favorite_buttons: Array[Button] = []
var _empty_favorites: Label
var _mix_controls: VBoxContainer
var _preview_material: ShaderMaterial
var _caption_box: StyleBoxFlat
var _styled_accent := Color(-1.0, -1.0, -1.0, -1.0)
var _toggle_gen := 0
static var _thumb_cache: Dictionary = {}


func _ready() -> void:
	set_process(false)
	super._ready()
	if not _prewarm_started:
		call_deferred(&"_prewarm_if_inside")
	if external_button != null:
		custom_minimum_size.y = 0
		hide()


func _prewarm_if_inside() -> void:
	if is_inside_tree():
		prewarm()


func _exit_tree() -> void:
	if _thumbs_req:
		var loaded := _drain_thumbs(false)
		if _thumbnails_tex == null and loaded != null:
			_thumbnails_tex = loaded


func _process(_delta: float) -> void:
	if not gallery_built or _tiles.size() >= options.size():
		set_process(false)
		return
	if _gb().build_tile_chunk(self, SceneTile, 24, 2200):
		set_process(false)


func _flush_tiles() -> void:
	if not gallery_built or _tiles.size() >= options.size():
		return
	_gb().build_tile_chunk(self, SceneTile, 0, 0)
	set_process(false)


func _build() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	column = VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.custom_minimum_size.x = 0 if external_button != null else _menu_width()
	column.add_theme_constant_override("separation", VpxTheme.gap_inner())
	add_child(column)
	selected = external_button
	if selected == null:
		selected = make_button("", _menu_width())
		selected.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(selected)
	selected.toggle_mode = true
	selected.pressed.connect(_toggle_gallery)
	menu = VBoxContainer.new()
	menu.visible = false
	menu.add_theme_constant_override("separation", VpxTheme.gap_inner())
	column.add_child(menu)
	actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", VpxTheme.gap_tight())
	menu.add_child(actions)
	disabled_button = make_button("Disable visuals", 0)
	Tooltips.set_text(disabled_button, "Turn off immersive visualization")
	disabled_button.size_flags_horizontal = SIZE_EXPAND_FILL
	disabled_button.toggle_mode = true
	disabled_button.pressed.connect(func() -> void:
		Settings.apply("immersive_music_visualizer", false)
		close())
	actions.add_child(disabled_button)
	starred_filter = _icon_action_button("star_outline")
	starred_filter.toggle_mode = true
	starred_filter.toggled.connect(func(on: bool) -> void:
		Settings.apply("visualizer_starred_only", on)
		_scroll_gallery_top())
	actions.add_child(starred_filter)
	random_button = _icon_action_button("dice")
	random_button.toggle_mode = true
	random_button.toggled.connect(func(on: bool) -> void:
		Settings.apply("visualizer_shuffle", on))
	actions.add_child(random_button)
	controls_button = make_button("Controls ▾", 0)
	controls_button.toggle_mode = true
	Tooltips.set_text(controls_button, "Adjust visualizer response and display")
	controls_button.toggled.connect(func(on: bool) -> void:
		if on:
			_ensure_gallery()
			_gb().ensure_tuning(self)
		tuning.visible = on
		if on and _controls_dirty:
			_controls_dirty = false
			_gb().pull_controls(self)
		controls_button.text = "Controls ▴" if on else "Controls ▾"
		_scroll_gallery_top())
	actions.add_child(controls_button)
	overlay_toggle = CheckButton.new()
	overlay_toggle.text = "Overlay on media"
	overlay_toggle.custom_minimum_size.y = _hit_size()
	overlay_toggle.focus_mode = FOCUS_NONE
	Tooltips.set_text(overlay_toggle, "Keep media visible. Visuals follow video sound or music playing over a photo or panorama.")
	overlay_toggle.toggled.connect(func(on: bool) -> void:
		Settings.apply("visualizer_overlay", on)
		if on:
			Settings.apply("immersive_music_visualizer", true)
		_scroll_gallery_top())
	menu.add_child(overlay_toggle)
	_apply_clean_action_styles()


func _apply_clean_action_styles() -> void:
	_styled_accent = VpxTheme.ACCENT
	var r := VpxTheme.radius_sm()
	var text_pad := 14 if VpxTheme.is_vr() else 12
	for button: Button in [disabled_button, controls_button]:
		if button == null:
			continue
		button.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.92), VpxTheme.RIM_BORDER, 1, r, text_pad, 0))
		button.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, r, text_pad, 0))
		button.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.16), Color(VpxTheme.ACCENT, 0.48), 1, r, text_pad, 0))
		button.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(VpxTheme.ACCENT, 0.24), Color(VpxTheme.ACCENT_HOVER, 0.68), 1, r, text_pad, 0))
		button.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.60), Color(1.0, 1.0, 1.0, 0.06), 1, r, text_pad, 0))
		button.add_theme_color_override("font_color", VpxTheme.TEXT)
		button.add_theme_color_override("font_hover_color", VpxTheme.TEXT)
		button.add_theme_color_override("font_pressed_color", VpxTheme.ACCENT_HOVER)
		button.add_theme_color_override("font_hover_pressed_color", VpxTheme.ACCENT_HOVER)
	for pair in [[starred_filter, true], [random_button, false]]:
		var btn: Button = pair[0]
		if btn == null:
			continue
		var fav_tint: bool = pair[1]
		var on_col := VpxTheme.FAVORITE if fav_tint else VpxTheme.ACCENT
		var on_fg := VpxTheme.FAVORITE if fav_tint else VpxTheme.ACCENT_HOVER
		btn.add_theme_stylebox_override("normal", VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.92), VpxTheme.RIM_BORDER, 1, r, 0, 0))
		btn.add_theme_stylebox_override("hover", VpxTheme.outlined(VpxTheme.SURFACE_3, VpxTheme.BORDER_STRONG, 1, r, 0, 0))
		btn.add_theme_stylebox_override("pressed", VpxTheme.outlined(Color(on_col, 0.16), Color(on_col, 0.48), 1, r, 0, 0))
		btn.add_theme_stylebox_override("hover_pressed", VpxTheme.outlined(Color(on_col, 0.24), Color(on_fg, 0.70), 1, r, 0, 0))
		btn.add_theme_stylebox_override("disabled", VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.60), Color(1.0, 1.0, 1.0, 0.06), 1, r, 0, 0))
		btn.add_theme_color_override("icon_normal_color", VpxTheme.MUTED)
		btn.add_theme_color_override("icon_hover_color", on_fg if fav_tint else VpxTheme.TEXT)
		btn.add_theme_color_override("icon_pressed_color", on_fg)
		btn.add_theme_color_override("icon_hover_pressed_color", on_fg)
		btn.add_theme_color_override("icon_disabled_color", VpxTheme.FAINT)
	if overlay_toggle != null:
		var row_bg := VpxTheme.outlined(Color(VpxTheme.SURFACE_0, 0.72), Color(1.0, 1.0, 1.0, 0.08), 1, r, 12, 4)
		var row_hover := VpxTheme.outlined(Color(VpxTheme.SURFACE_2, 0.85), VpxTheme.RIM_BORDER, 1, r, 12, 4)
		overlay_toggle.add_theme_stylebox_override("normal", row_bg)
		overlay_toggle.add_theme_stylebox_override("pressed", row_bg)
		overlay_toggle.add_theme_stylebox_override("disabled", row_bg)
		overlay_toggle.add_theme_stylebox_override("hover", row_hover)
		overlay_toggle.add_theme_stylebox_override("hover_pressed", row_hover)


func _icon_action_button(icon_name: String) -> Button:
	var hit := _hit_size()
	var icon_sz := VpxTheme.icon_size()
	var button := Button.new()
	button.custom_minimum_size = Vector2(hit, hit)
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.focus_mode = FOCUS_NONE
	button.icon = VpxTheme.icon(icon_name, icon_sz)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", icon_sz)
	return button


func _field_label_width() -> int:
	return 136 if VpxTheme.is_vr() else 112


func _value_label_width() -> int:
	return 76 if VpxTheme.is_vr() else 64


func _star_size() -> int:
	return 44 if VpxTheme.is_vr() else 34


func _star_icon_size() -> int:
	return 24 if VpxTheme.is_vr() else 18


func _segment_button_height() -> int:
	return maxi(32, _hit_size() - VpxTheme.segment_padding() * 2)


func _apply_label_font(label: Label, font_size: int) -> void:
	label.set_meta("vpx_font_font_size", font_size)
	label.add_theme_font_size_override("font_size", roundi(float(font_size) * VpxTheme.text_size))


func _on_profile_changed() -> void:
	if column == null:
		return
	var hit := _hit_size()
	var icon_sz := VpxTheme.icon_size()
	var gap_t := VpxTheme.gap_tight()
	var gap_i := VpxTheme.gap_inner()
	column.custom_minimum_size.x = 0 if external_button != null else _menu_width()
	column.add_theme_constant_override("separation", gap_i)
	if selected != null and external_button == null:
		selected.custom_minimum_size = Vector2(_menu_width(), hit)
	if menu != null:
		menu.add_theme_constant_override("separation", gap_i)
	if actions != null:
		actions.add_theme_constant_override("separation", gap_t)
	if disabled_button != null:
		disabled_button.custom_minimum_size.y = hit
	if controls_button != null:
		controls_button.custom_minimum_size.y = hit
	if starred_filter != null:
		starred_filter.custom_minimum_size = Vector2(hit, hit)
		starred_filter.add_theme_constant_override("icon_max_width", icon_sz)
		starred_filter.icon = VpxTheme.icon("star" if Settings.visualizer_starred_only else "star_outline", icon_sz)
	if random_button != null:
		random_button.custom_minimum_size = Vector2(hit, hit)
		random_button.add_theme_constant_override("icon_max_width", icon_sz)
		random_button.icon = VpxTheme.icon("dice", icon_sz)
	if overlay_toggle != null:
		overlay_toggle.custom_minimum_size.y = hit
	_apply_clean_action_styles()
	if external_button != null:
		custom_minimum_size.y = 0
	if not gallery_built:
		return
	_gallery.custom_minimum_size.y = 560 if VpxTheme.is_vr() else 420
	_scene_list.add_theme_constant_override("separation", VpxTheme.gap_group())
	if _mix_body != null:
		_mix_body.add_theme_constant_override("separation", gap_t)
	if _tuning_body != null:
		_tuning_body.add_theme_constant_override("separation", gap_t)
	if _mixes != null and _mixes.has_method("refresh_profile"):
		_mixes.call("refresh_profile")
	_grid.add_theme_constant_override("h_separation", gap_i)
	_grid.add_theme_constant_override("v_separation", gap_i)
	var label_w := _field_label_width()
	var value_w := _value_label_width()
	var small_font := VpxTheme.font_small()
	for entry in _adjustment_rows:
		var row: HBoxContainer = entry["row"]
		var label: Label = entry["label"]
		var value: Label = entry["value"]
		var reset: Button = entry["reset"]
		row.custom_minimum_size.y = hit
		row.add_theme_constant_override("separation", gap_i)
		label.custom_minimum_size.x = label_w
		_apply_label_font(label, small_font)
		value.custom_minimum_size.x = value_w
		_apply_label_font(value, small_font)
		VpxTheme.apply_tabular_numerals(value)
		reset.custom_minimum_size = Vector2(hit, hit)
		reset.add_theme_constant_override("icon_max_width", icon_sz)
		reset.icon = VpxTheme.icon("reset", icon_sz)
	var seg_h := _segment_button_height()
	for entry in _option_rows:
		var row: HBoxContainer = entry["row"]
		var label: Label = entry["label"]
		row.custom_minimum_size.y = hit
		row.add_theme_constant_override("separation", gap_i)
		label.custom_minimum_size.x = label_w
		_apply_label_font(label, small_font)
		if entry.has("segment_row"):
			(entry["segment_row"] as HBoxContainer).add_theme_constant_override("separation", gap_t)
			for choice: Button in entry["choices"]:
				choice.custom_minimum_size.y = seg_h
		elif entry.has("option"):
			(entry["option"] as OptionButton).custom_minimum_size.y = hit
	for entry in _toggle_rows:
		(entry["toggle"] as CheckButton).custom_minimum_size.y = hit
	var inner_r := VpxTheme.radius_sm()
	var pad := VpxTheme.segment_padding()
	var sep_y := maxi(2, gap_t / 2)
	var star_sz := _star_size()
	var star_icon := _star_icon_size()
	var star_inset := pad + 4
	var tile_w := 200 if VpxTheme.is_vr() else 160
	_tile_w = tile_w
	var caption_box := VpxTheme.flat(Color(VpxTheme.SURFACE_0, 0.92), inner_r, 10, 5)
	_caption_box = caption_box
	if _preview_material != null:
		_preview_material.set_shader_parameter("corner_radius", float(inner_r))
	var fav_set := {}
	for fav in Settings.visualizer_favorites:
		fav_set[fav] = true
	var star_on := VpxTheme.icon("star", star_icon)
	var star_off := VpxTheme.icon("star_outline", star_icon)
	for i in _tile_parts.size():
		var part: Dictionary = _tile_parts[i]
		var tile: Button = _tiles[i]
		var contents: VBoxContainer = part["contents"]
		var caption: PanelContainer = part["caption"]
		var favorite: Button = _favorite_buttons[i]
		tile.custom_minimum_size.x = tile_w
		contents.offset_left = pad; contents.offset_right = -pad; contents.offset_top = pad; contents.offset_bottom = -pad
		contents.add_theme_constant_override("separation", sep_y)
		caption.add_theme_stylebox_override("panel", caption_box)
		favorite.offset_left = -(star_sz + star_inset); favorite.offset_right = -star_inset; favorite.offset_top = star_inset; favorite.offset_bottom = star_sz + star_inset
		favorite.custom_minimum_size = Vector2(star_sz, star_sz)
		favorite.add_theme_constant_override("icon_max_width", star_icon)
		var starred := fav_set.has(options[i])
		favorite.icon = star_on if starred else star_off
		_tile_starred[i] = 1 if starred else 0
	_last_tile_pw = -1.0
	_sync_tile_sizes()


func _on_shown_page() -> bool:
	return true


func _scroll_gallery_top() -> void:
	if gallery_built and is_instance_valid(_gallery):
		_gallery.scroll_vertical = 0


func _ensure_gallery() -> void:
	if gallery_built:
		return
	gallery_built = true
	_gb().build_gallery(self, SceneTile)
	pulled_state.clear()
	_pull()


func _on_tile_pressed(index: int) -> void:
	scene_selected.emit()
	write(index)
	Settings.apply("immersive_music_visualizer", true)
	_pull()


func _on_favorite_pressed(index: int) -> void:
	Settings.toggle_visualizer_favorite(index)


func _sync_tile_sizes() -> void:
	if _grid == null or _tile_parts.is_empty():
		return
	var pad := VpxTheme.segment_padding()
	var cols := maxi(_grid.columns, 1)
	var gap := _grid.get_theme_constant("h_separation")
	var cell_w := (_grid.size.x - float(gap * (cols - 1))) / float(cols) if _grid.size.x > 0.0 else float(200 if VpxTheme.is_vr() else 160)
	var pw := maxf(cell_w - float(pad * 2), 64.0)
	var ph := pw * TILE_SIZE.y / TILE_SIZE.x
	var tile_h := ph + float(pad * 2 + maxi(2, VpxTheme.gap_tight() / 2)) + maxf(38.0, float(VpxTheme.font_caption() * 2 + 12))
	if absf(pw - _last_tile_pw) < 0.5 and absf(tile_h - _last_tile_h) < 0.5:
		return
	_last_tile_pw = pw
	_tile_ph = ph
	_last_tile_h = tile_h
	if _preview_material != null:
		_preview_material.set_shader_parameter("bounds", Vector2(pw, ph))
	for i in _tile_parts.size():
		var part: Dictionary = _tile_parts[i]
		(part["preview"] as TextureRect).custom_minimum_size.y = ph
		_tiles[i].custom_minimum_size.y = tile_h


func _pull() -> void:
	if gallery_built:
		if menu.visible and (_tuning_built or _mix_built):
			_gb().pull_controls(self)
			_controls_dirty = false
		else:
			_controls_dirty = true
	var index := clampi(int(read()), 0, options.size() - 1)
	var enabled := Settings.immersive_music_visualizer
	var state := [index, enabled, Settings.visualizer_overlay, Settings.visualizer_starred_only, Settings.visualizer_shuffle, VpxTheme.ACCENT]
	var label := options[index] if enabled else "Disabled"
	selected.set_pressed_no_signal(menu.visible)
	if external_button == null:
		selected.text = label + (" ▴" if menu.visible else " ▾")
	Tooltips.set_text(selected, ("Hide" if menu.visible else "Show") + " immersive visualizer list · " + label + (" · Overlay on media" if Settings.visualizer_overlay else ""))
	if state == pulled_state and pulled_favorites == Settings.visualizer_favorites:
		if gallery_built and index < _tiles.size():
			_tiles[index].set_pressed_no_signal(enabled)
		return
	pulled_state = state
	if not _styled_accent.is_equal_approx(VpxTheme.ACCENT):
		_apply_clean_action_styles()
	pulled_favorites = Settings.visualizer_favorites.duplicate()
	overlay_toggle.set_pressed_no_signal(Settings.visualizer_overlay)
	disabled_button.set_pressed_no_signal(not enabled)
	starred_filter.set_pressed_no_signal(Settings.visualizer_starred_only)
	starred_filter.icon = VpxTheme.icon("star" if Settings.visualizer_starred_only else "star_outline", VpxTheme.icon_size())
	Tooltips.set_text(starred_filter, "Starred only: " + ("On" if Settings.visualizer_starred_only else "Off"))
	random_button.set_pressed_no_signal(Settings.visualizer_shuffle)
	Tooltips.set_text(random_button, "Random " + ("favourites" if Settings.visualizer_starred_only else "visualizers") + ": " + ("On" if Settings.visualizer_shuffle else "Off") + " · Next and previous pick without repeats until the list is exhausted")
	random_button.disabled = Settings.visualizer_starred_only and Settings.visualizer_favorites.size() < 2
	if not gallery_built:
		return
	if Settings.visualizer_overlay and not _mix_built:
		_gb().ensure_mix(self)
		_gb().pull_controls(self)
		_controls_dirty = false
	_mix_controls.visible = Settings.visualizer_overlay
	_empty_favorites.visible = Settings.visualizer_starred_only and Settings.visualizer_favorites.is_empty()
	var fav_set := {}
	for fav in Settings.visualizer_favorites:
		fav_set[fav] = true
	var star_icon := _star_icon_size()
	var star_on := VpxTheme.icon("star", star_icon)
	var star_off := VpxTheme.icon("star_outline", star_icon)
	var starred_only := Settings.visualizer_starred_only
	for i in _tiles.size():
		var starred := fav_set.has(options[i])
		var want_vis := not starred_only or starred
		if _tiles[i].visible != want_vis:
			_tiles[i].visible = want_vis
		_tiles[i].set_pressed_no_signal(enabled and i == index)
		var star_flag := 1 if starred else 0
		if _tile_starred[i] != star_flag:
			_tile_starred[i] = star_flag
			_favorite_buttons[i].icon = star_on if starred else star_off
			_favorite_buttons[i].set_pressed_no_signal(starred)
			Tooltips.set_text(_favorite_buttons[i], ("Unstar " if starred else "Star ") + options[i])


func close() -> void:
	_toggle_gen += 1
	controls_button.set_pressed(false)
	menu.hide()
	if gallery_built:
		_gallery.hide()
	if external_button != null:
		hide()
	_pull()


func _toggle_gallery() -> void:
	if menu.visible:
		close()
		return
	var gen := _toggle_gen + 1
	_toggle_gen = gen
	show()
	menu.show()
	var was_built := gallery_built
	gallery.show()
	if was_built:
		_pull()
	await get_tree().process_frame
	if gen != _toggle_gen or not is_inside_tree():
		return
	await get_tree().process_frame
	if gen != _toggle_gen or not is_inside_tree():
		return
	if is_instance_valid(_gallery) and _gallery.visible and not options.is_empty():
		var idx := clampi(int(read()), 0, options.size() - 1)
		if Settings.immersive_music_visualizer and not Settings.visualizer_overlay:
			if idx >= _tiles.size():
				_gb().build_tile_chunk(self, SceneTile, idx - _tiles.size() + 2, 0)
				if _tiles.size() < options.size():
					set_process(true)
			if idx < _tiles.size():
				var tile := _tiles[idx]
				if tile.visible:
					_gallery.ensure_control_visible(tile)
				else:
					_gallery.scroll_vertical = 0
		else:
			_gallery.scroll_vertical = 0


static func thumbnail(index: int) -> AtlasTexture:
	if _thumb_cache.has(index):
		return _thumb_cache[index]
	var texture := AtlasTexture.new()
	texture.atlas = _thumbs()
	texture.filter_clip = true
	texture.region = Rect2(Vector2(index % 8, index / 8) * TILE_SIZE, TILE_SIZE)
	_thumb_cache[index] = texture
	return texture


class SceneTile extends Button:
	func _make_custom_tooltip(for_text: String) -> Object:
		var render_scale := maxf(0.001, absf(get_global_transform_with_canvas().get_scale().x))
		var width := minf(520.0 * VpxTheme.text_size, maxf(1.0, get_viewport_rect().size.x / render_scale - 56.0))
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = width
		box.add_theme_constant_override("separation", roundi(float(VpxTheme.gap_inner()) * VpxTheme.text_size))
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var parts := for_text.split("\n", true, 1)
		var title := Label.new()
		title.text = parts[0]
		title.custom_minimum_size.x = width
		title.add_theme_color_override("font_color", VpxTheme.TEXT)
		title.theme_type_variation = &"Title"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(title)
		if parts.size() > 1:
			var guide := Label.new()
			guide.text = parts[1].replace(" · ", "\n")
			guide.custom_minimum_size.x = width
			guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			guide.add_theme_color_override("font_color", VpxTheme.MUTED)
			guide.theme_type_variation = &"TooltipLabel"
			guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(guide)
		return box
