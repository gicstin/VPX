extends RefCounted

const MixStrip := preload("res://scripts/visualizer_mix.gd")
const RoundedArtworkShader := preload("res://shaders/rounded_artwork.gdshader")
const INITIAL_TILES := 10


static func build_gallery(picker: Control, tile_class: Script) -> void:
	var tuning := VBoxContainer.new()
	tuning.visible = false
	picker._tuning = tuning

	var gallery := ScrollContainer.new()
	gallery.custom_minimum_size.y = 560 if VpxTheme.is_vr() else 420
	gallery.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gallery.visible = false
	picker._gallery = gallery

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", VpxTheme.gap_inner())
	grid.add_theme_constant_override("v_separation", VpxTheme.gap_inner())
	picker._grid = grid

	var scene_pad := MarginContainer.new()
	scene_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		scene_pad.add_theme_constant_override("margin_" + side, VpxTheme.FOCUS_ROOM)
	gallery.add_child(scene_pad)

	var scene_list := VBoxContainer.new()
	scene_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_list.add_theme_constant_override("separation", VpxTheme.gap_group())
	scene_pad.add_child(scene_list)
	picker._scene_list = scene_list

	var mix_controls := VBoxContainer.new()
	mix_controls.visible = Settings.visualizer_overlay
	scene_list.add_child(mix_controls)
	picker._mix_controls = mix_controls
	if Settings.visualizer_overlay:
		ensure_mix(picker)

	scene_list.add_child(tuning)

	var empty_favorites := Label.new()
	empty_favorites.text = "No starred presets.\nTurn off Starred only, then star your favorites."
	empty_favorites.theme_type_variation = &"Hint"
	empty_favorites.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_favorites.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_favorites.visible = Settings.visualizer_starred_only and Settings.visualizer_favorites.is_empty()
	scene_list.add_child(empty_favorites)
	picker._empty_favorites = empty_favorites
	picker.pulled_state.clear()
	scene_list.add_child(grid)

	_init_tile_metrics(picker)
	var count: int = picker.options.size()
	picker._tile_starred.resize(count)
	picker._tile_starred.fill(-1)
	var done := build_tile_chunk(picker, tile_class, INITIAL_TILES, 0)
	picker.set_process(not done)
	grid.resized.connect(picker._sync_tile_sizes)
	picker.menu.add_child(gallery)


static func ensure_tuning(picker: Control) -> void:
	if picker._tuning_built or picker._tuning == null:
		return
	picker._tuning_built = true
	var tuning_card := PanelContainer.new()
	tuning_card.theme_type_variation = &"SectionCard"
	picker._tuning.add_child(tuning_card)
	var tuning_body := VBoxContainer.new()
	tuning_body.add_theme_constant_override("separation", VpxTheme.gap_tight())
	tuning_card.add_child(tuning_body)
	var tuning_title := Label.new()
	tuning_title.text = "VISUALIZER CONTROLS"
	tuning_title.theme_type_variation = &"SectionTitle"
	tuning_body.add_child(tuning_title)
	picker._tuning_body = tuning_body
	_add_adjustment(picker, tuning_body, "Intensity", &"visualizer_intensity", 0.0, 1.5, 0.05, 100.0, "%")
	_add_adjustment(picker, tuning_body, "Sensitivity", &"visualizer_sensitivity", 0.5, 4.0, 0.05, 100.0, "%")
	_add_adjustment(picker, tuning_body, "Motion", &"visualizer_motion", 0.0, 1.0, 0.05, 100.0, "%")
	_add_adjustment(picker, tuning_body, "Zoom", &"visualizer_zoom", Settings.VISUALIZER_ZOOM_MIN, Settings.VISUALIZER_ZOOM_MAX, 0.05, 100.0, "%")
	_add_option(picker, tuning_body, "Quality", &"visualizer_quality", PackedStringArray(["Automatic", "Performance", "Balanced", "High"]))
	_add_adjustment(picker, tuning_body, "Timing", &"visualizer_sync", -0.25, Settings.visualizer_advance_limit(), 0.005, 1000.0, " ms")
	_add_option(picker, tuning_body, "Grab moves", &"visualizer_grab_mode", PackedStringArray(["Default", "Scene + audio", "Audio only"]), PackedInt32Array(), true)
	_add_toggle(picker, tuning_body, "Auto scene change", &"visualizer_auto_change")
	_add_option(picker, tuning_body, "Compact display", &"music_visualizer_mode", PackedStringArray(["Off", "Spectrum", "Oscilloscope"]), PackedInt32Array([-1, 0, 2]), true)
	picker._controls_dirty = true


static func ensure_mix(picker: Control) -> void:
	if picker._mix_built or picker._mix_controls == null:
		return
	picker._mix_built = true
	var mix_card := PanelContainer.new()
	mix_card.theme_type_variation = &"SectionCard"
	picker._mix_controls.add_child(mix_card)
	var mix_body := VBoxContainer.new()
	mix_body.add_theme_constant_override("separation", VpxTheme.gap_tight())
	mix_card.add_child(mix_body)
	picker._mix_body = mix_body
	var mix_title := Label.new()
	mix_title.text = "MEDIA MIX"
	mix_title.theme_type_variation = &"SectionTitle"
	mix_body.add_child(mix_title)
	var mixes := MixStrip.new()
	mix_body.add_child(mixes)
	picker._mixes = mixes
	_add_adjustment(picker, mix_body, "Visual opacity", &"visualizer_overlay_opacity", 0.0, 1.0, 0.01, 100.0, "%")
	_add_adjustment(picker, mix_body, "Backdrop dim", &"visualizer_background_dim", 0.0, 1.0, 0.01, 100.0, "%")
	_add_adjustment(picker, mix_body, "Atmosphere", &"visualizer_atmosphere", 0.0, 1.0, 0.01, 100.0, "%")
	Tooltips.set_text(picker._adjustments[&"visualizer_overlay_opacity"], "0% hides the visual layer; 100% gives full-strength visuals")
	Tooltips.set_text(picker._adjustments[&"visualizer_background_dim"], "Darken media behind the visuals without changing picture settings")
	Tooltips.set_text(picker._adjustments[&"visualizer_atmosphere"], "Blend the scene's sky into the backdrop; 0% keeps the media clear")
	picker._controls_dirty = true


static func _init_tile_metrics(picker: Control) -> void:
	var pad := VpxTheme.segment_padding()
	var inner_r := VpxTheme.radius_sm()
	var tile_w := 200 if VpxTheme.is_vr() else 160
	var gap := VpxTheme.gap_inner()
	var menu_w: float = picker._menu_width()
	var est_cell_w := maxf((menu_w - 16.0 - float(gap)) * 0.5, float(tile_w))
	var mat := ShaderMaterial.new()
	mat.shader = RoundedArtworkShader
	mat.set_shader_parameter("corner_radius", float(inner_r))
	var tile_size: Vector2 = picker.TILE_SIZE
	var pw := maxf(est_cell_w - float(pad * 2), 64.0)
	var ph := pw * tile_size.y / tile_size.x
	mat.set_shader_parameter("bounds", Vector2(pw, ph))
	picker._preview_material = mat
	picker._caption_box = VpxTheme.flat(Color(VpxTheme.SURFACE_0, 0.92), inner_r, 10, 5)
	var sep_y := maxi(2, VpxTheme.gap_tight() / 2)
	var tile_h := ph + float(pad * 2 + sep_y) + maxf(38.0, float(VpxTheme.font_caption() * 2 + 12))
	picker._tile_w = tile_w
	picker._tile_ph = ph
	picker._last_tile_pw = pw
	picker._last_tile_h = tile_h


static func build_tile_chunk(picker: Control, tile_class: Script, limit: int, budget_usec: int) -> bool:
	var options: PackedStringArray = picker.options
	var count := options.size()
	var start: int = picker._tiles.size()
	if start >= count:
		return true
	var end := count if limit <= 0 else mini(count, start + limit)
	var grid: GridContainer = picker._grid
	var pad := VpxTheme.segment_padding()
	var sep_y := maxi(2, VpxTheme.gap_tight() / 2)
	var star_sz: int = picker._star_size()
	var star_icon: int = picker._star_icon_size()
	var star_inset := pad + 4
	var tile_w: int = picker._tile_w
	var ph: float = picker._tile_ph
	var tile_h: float = picker._last_tile_h
	var mat: ShaderMaterial = picker._preview_material
	var caption_box: StyleBoxFlat = picker._caption_box
	var star_on := VpxTheme.icon("star", star_icon)
	var star_off := VpxTheme.icon("star_outline", star_icon)
	var studio_start := Settings.VISUALIZER_STUDIO_START
	var studio_guides := Settings.VISUALIZER_STUDIO_GUIDES
	var active_index := clampi(int(picker.read()), 0, count - 1)
	var enabled := Settings.immersive_music_visualizer
	var starred_only := Settings.visualizer_starred_only
	var fav_set := {}
	for fav in Settings.visualizer_favorites:
		fav_set[fav] = true
	var started := Time.get_ticks_usec() if budget_usec > 0 else 0
	for index in range(start, end):
		var opt := options[index]
		var starred := fav_set.has(opt)
		var tile: Button = tile_class.new()
		tile.theme_type_variation = &"Card"
		tile.custom_minimum_size = Vector2(tile_w, tile_h)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.visible = not starred_only or starred
		Tooltips.set_text(tile, opt + ("\n" + studio_guides[index - studio_start] if index >= studio_start else ""))
		var contents := VBoxContainer.new()
		contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		contents.offset_left = pad; contents.offset_right = -pad; contents.offset_top = pad; contents.offset_bottom = -pad
		contents.add_theme_constant_override("separation", sep_y)
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(contents)
		var preview := TextureRect.new()
		preview.texture = picker.thumbnail(index)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.custom_minimum_size.y = ph
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		preview.clip_contents = true
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.material = mat
		contents.add_child(preview)
		var caption := PanelContainer.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_stylebox_override("panel", caption_box)
		contents.add_child(caption)
		var label := Label.new()
		label.text = opt
		label.theme_type_variation = &"CardTitle"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_child(label)
		tile.focus_mode = Control.FOCUS_NONE
		tile.toggle_mode = true
		tile.set_pressed_no_signal(enabled and index == active_index)
		tile.pressed.connect(picker._on_tile_pressed.bind(index))
		var favorite := Button.new()
		favorite.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		favorite.offset_left = -(star_sz + star_inset); favorite.offset_right = -star_inset; favorite.offset_top = star_inset; favorite.offset_bottom = star_sz + star_inset
		favorite.custom_minimum_size = Vector2(star_sz, star_sz)
		favorite.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		favorite.focus_mode = Control.FOCUS_NONE
		favorite.mouse_filter = Control.MOUSE_FILTER_STOP
		favorite.toggle_mode = true
		favorite.set_pressed_no_signal(starred)
		favorite.theme_type_variation = &"TileStar"
		favorite.icon = star_on if starred else star_off
		favorite.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		favorite.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		favorite.add_theme_constant_override("h_separation", 0)
		favorite.add_theme_constant_override("icon_max_width", star_icon)
		favorite.expand_icon = false
		Tooltips.set_text(favorite, ("Unstar " if starred else "Star ") + opt)
		favorite.pressed.connect(picker._on_favorite_pressed.bind(index))
		tile.add_child(favorite)
		grid.add_child(tile)
		picker._tiles.append(tile)
		picker._favorite_buttons.append(favorite)
		picker._tile_parts.append({"contents": contents, "preview": preview, "caption": caption})
		picker._tile_starred[index] = 1 if starred else 0
		if budget_usec > 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	return picker._tiles.size() >= count


static func _add_adjustment(picker: Control, parent: VBoxContainer, title: String, key: StringName, low: float, high: float, increment: float, display_scale: float, suffix: String) -> void:
	var hit: int = picker._hit_size()
	var icon_sz := VpxTheme.icon_size()
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = hit
	row.add_theme_constant_override("separation", VpxTheme.gap_inner())
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = picker._field_label_width()
	picker._apply_label_font(label, VpxTheme.font_small())
	label.add_theme_color_override("font_color", VpxTheme.TEXT)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = increment
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 100
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Tooltips.set_text(slider, "Positive timing advances visuals up to the available audio output latency" if key == &"visualizer_sync" else title)
	row.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = picker._value_label_width()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	picker._apply_label_font(value, VpxTheme.font_small())
	value.add_theme_color_override("font_color", VpxTheme.MUTED)
	VpxTheme.apply_tabular_numerals(value)
	row.add_child(value)
	var reset := Button.new()
	reset.custom_minimum_size = Vector2(hit, hit)
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.theme_type_variation = &"FlatIcon"
	reset.icon = VpxTheme.icon("reset", icon_sz)
	reset.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reset.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	reset.add_theme_constant_override("h_separation", 0)
	reset.add_theme_constant_override("icon_max_width", icon_sz)
	reset.focus_mode = Control.FOCUS_NONE
	Tooltips.set_text(reset, "Reset " + title.to_lower() + " to default")
	reset.pressed.connect(func() -> void: Settings.reset(PackedStringArray([key])))
	row.add_child(reset)
	slider.value_changed.connect(func(amount: float) -> void: Settings.apply(key, amount))
	picker._adjustments[key] = slider
	picker._adjustment_rows.append({"row": row, "label": label, "value": value, "reset": reset, "slider": slider, "key": key, "scale": display_scale, "suffix": suffix})


static func _add_option(picker: Control, parent: VBoxContainer, title: String, key: StringName, labels: PackedStringArray, values := PackedInt32Array(), inline_choices := false) -> void:
	var hit: int = picker._hit_size()
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = hit
	row.add_theme_constant_override("separation", VpxTheme.gap_inner())
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = picker._field_label_width()
	picker._apply_label_font(label, VpxTheme.font_small())
	label.add_theme_color_override("font_color", VpxTheme.TEXT)
	row.add_child(label)
	if inline_choices:
		var segment := PanelContainer.new()
		segment.theme_type_variation = &"Segment"
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(segment)
		var segment_row := HBoxContainer.new()
		segment_row.add_theme_constant_override("separation", VpxTheme.gap_tight())
		segment.add_child(segment_row)
		var group := ButtonGroup.new()
		var choice_buttons: Array[Button] = []
		var choice_values := PackedInt32Array()
		var seg_h: int = picker._segment_button_height()
		for index in labels.size():
			var choice := Button.new()
			choice.text = labels[index]
			choice.theme_type_variation = &"Chip"
			Tooltips.set_text(choice, title + ": " + labels[index])
			if key == &"visualizer_grab_mode" and index == Settings.VisualizerGrab.DEFAULT:
				Tooltips.set_text(choice, "Scene + audio on desktop; audio only in VR")
			choice.custom_minimum_size.y = seg_h
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice.focus_mode = Control.FOCUS_NONE
			choice.toggle_mode = true
			choice.button_group = group
			segment_row.add_child(choice)
			choice_buttons.append(choice)
			var val := values[index] if not values.is_empty() else index
			choice_values.append(val)
			choice.pressed.connect(func() -> void:
				if key == &"music_visualizer_mode":
					if val < 0:
						Settings.apply("music_visualizer", false)
					else:
						Settings.apply("music_visualizer", true)
						Settings.apply(key, val)
				else:
					Settings.apply(key, val))
		picker._option_rows.append({"row": row, "label": label, "segment_row": segment_row, "choices": choice_buttons, "values": choice_values, "key": key})
		return
	var choice := OptionButton.new()
	Tooltips.set_text(choice, "Choose " + title.to_lower())
	choice.custom_minimum_size.y = hit
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	choice.focus_mode = Control.FOCUS_NONE
	for text in labels:
		choice.add_item(text)
	row.add_child(choice)
	choice.item_selected.connect(func(index: int) -> void: Settings.apply(key, values[index] if not values.is_empty() else index))
	picker._option_rows.append({"row": row, "label": label, "option": choice, "values": values, "count": labels.size(), "key": key})


static func _add_toggle(picker: Control, parent: VBoxContainer, title: String, key: StringName) -> void:
	var toggle := CheckButton.new()
	toggle.text = title
	Tooltips.set_text(toggle, {&"visualizer_auto_change": "Change immersive scene automatically during music playback"}.get(key, title))
	toggle.custom_minimum_size.y = picker._hit_size()
	toggle.focus_mode = Control.FOCUS_NONE
	parent.add_child(toggle)
	toggle.toggled.connect(func(on: bool) -> void: Settings.apply(key, on))
	picker._toggle_rows.append({"toggle": toggle, "key": key})


static func pull_controls(picker: Control) -> void:
	for entry in picker._adjustment_rows:
		var key: StringName = entry["key"]
		var slider: HSlider = entry["slider"]
		var val := float(Settings.get(key))
		slider.set_block_signals(true)
		if key == &"visualizer_sync":
			slider.max_value = Settings.visualizer_advance_limit()
		if not is_equal_approx(slider.value, val):
			slider.set_value_no_signal(val)
		slider.set_block_signals(false)
		var txt := "%d%s" % [roundi(slider.value * float(entry["scale"])), str(entry["suffix"])]
		var value_label: Label = entry["value"]
		if value_label.text != txt:
			value_label.text = txt
	for entry in picker._option_rows:
		var key: StringName = entry["key"]
		var cur := (-1 if not Settings.music_visualizer else Settings.music_visualizer_mode) if key == &"music_visualizer_mode" else int(Settings.get(key))
		if entry.has("choices"):
			var choices: Array = entry["choices"]
			var vals: PackedInt32Array = entry["values"]
			for i in choices.size():
				(choices[i] as Button).set_pressed_no_signal(cur == vals[i])
		elif entry.has("option"):
			var vals: PackedInt32Array = entry["values"]
			var idx := vals.find(cur) if not vals.is_empty() else cur
			var opt: OptionButton = entry["option"]
			var clamped := clampi(idx, 0, int(entry["count"]) - 1)
			if opt.selected != clamped:
				opt.select(clamped)
	for entry in picker._toggle_rows:
		var toggle: CheckButton = entry["toggle"]
		toggle.set_pressed_no_signal(bool(Settings.get(entry["key"])))
