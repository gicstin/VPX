class_name PanoramaStepper
extends RefCounted

const PanoramaFiles := preload("res://scripts/panorama_files.gd")

const IMAGE_REPEAT_DELAY := 0.22
const IMAGE_START_INTERVAL := 0.18
const IMAGE_CRUISE_INTERVAL := 0.125
const IMAGE_RAMP_SECONDS := 0.55
const IMAGE_TURBO_INTERVAL := 0.075
const MIN_SHOWN_NORMAL := 0.075
const MIN_SHOWN_TURBO := 0.045
const MAX_LOAD_WAIT_MSEC := 850
const TAP_BURST_MSEC := 380
const SETTLE_SECONDS := 0.20
const SEEK_REPEAT_DELAY := 0.45
const SEEK_REPEAT_INTERVAL := 0.20
const KEY_FAST_FACTOR := 2.0
const LOOKAHEAD_COUNT := 4
const COVER_LOOKAHEAD := 6

var held_key: Key = KEY_NONE
var held_direction := 0
var repeat_timer := 0.0
var hold_elapsed := 0.0
var burst_steps := 0
var travel_direction := 1
var step_started_msec := 0
var last_step_msec := 0
var image_shown_msec := 0
var settle_timer := 0.0
var pending_settle := false
var external_hold := false


func start_hold(main: Node, keycode: Key, direction: int, fast: bool) -> void:
	held_key = keycode
	held_direction = direction
	hold_elapsed = 0.0
	var image_mode: bool = main._image_navigation_active()
	repeat_timer = IMAGE_REPEAT_DELAY if image_mode else SEEK_REPEAT_DELAY
	if image_mode:
		var now := Time.get_ticks_msec()
		if now - last_step_msec <= TAP_BURST_MSEC:
			burst_steps += 1
		else:
			burst_steps = 1
		travel_direction = direction
		if burst_steps >= 2:
			_enter_rapid(main)
		step_started_msec = now
		last_step_msec = now
		main.step_file(direction)
	else:
		main.seek_relative((main.DESKTOP_SEEK_STEP_LARGE if fast else main.DESKTOP_SEEK_STEP) * direction)


func stop_hold(main: Node = null) -> void:
	held_key = KEY_NONE
	hold_elapsed = 0.0
	if main != null and pending_settle:
		settle_timer = SETTLE_SECONDS


func on_key_released(main: Node, keycode: Key) -> void:
	if keycode == held_key:
		stop_hold(main)


func note_external_step(main: Node, direction: int, repeated: bool) -> void:
	if not main._image_navigation_active():
		return
	var now := Time.get_ticks_msec()
	travel_direction = signi(direction) if direction != 0 else 1
	if repeated or now - last_step_msec <= TAP_BURST_MSEC:
		burst_steps += 1
		_enter_rapid(main)
	else:
		burst_steps = 1
	step_started_msec = now
	last_step_msec = now


func set_external_hold(main: Node, active: bool) -> void:
	external_hold = active
	if active:
		_enter_rapid(main)
	elif pending_settle:
		settle_timer = SETTLE_SECONDS


func can_advance(player: Node, fast: bool) -> bool:
	var now := Time.get_ticks_msec()
	if player.is_loading() and now - step_started_msec < MAX_LOAD_WAIT_MSEC:
		return false
	var floor_msec := int((MIN_SHOWN_TURBO if fast else MIN_SHOWN_NORMAL) * 1000.0)
	return now - image_shown_msec >= floor_msec or now - step_started_msec >= MAX_LOAD_WAIT_MSEC


func step_interval(hold_sec: float, fast: bool) -> float:
	if fast:
		return IMAGE_TURBO_INTERVAL
	var t := clampf((hold_sec - IMAGE_REPEAT_DELAY) / IMAGE_RAMP_SECONDS, 0.0, 1.0)
	var s := t * t * (3.0 - 2.0 * t)
	return lerpf(IMAGE_START_INTERVAL, IMAGE_CRUISE_INTERVAL, s)


func update(main: Node, delta: float) -> void:
	if held_key != KEY_NONE:
		if not Input.is_key_pressed(held_key) or Input.is_key_pressed(KEY_CTRL):
			stop_hold(main)
		else:
			var fast := Input.is_key_pressed(KEY_SHIFT)
			if main._image_navigation_active():
				hold_elapsed += delta
				repeat_timer -= delta
				if repeat_timer <= 0.0 and can_advance(main.player, fast):
					repeat_timer = step_interval(hold_elapsed, fast)
					burst_steps += 1
					travel_direction = held_direction
					_enter_rapid(main)
					step_started_msec = Time.get_ticks_msec()
					last_step_msec = step_started_msec
					main.step_file(held_direction)
			else:
				repeat_timer -= delta * (KEY_FAST_FACTOR if fast else 1.0)
				if repeat_timer <= 0.0:
					repeat_timer = SEEK_REPEAT_INTERVAL
					main.seek_relative((main.DESKTOP_SEEK_STEP_LARGE if fast else main.DESKTOP_SEEK_STEP) * held_direction)
	if held_key == KEY_NONE and not external_hold and pending_settle:
		settle_timer -= delta
		if settle_timer <= 0.0:
			flush_settle(main)


func on_image_opened(main: Node, path: String) -> void:
	image_shown_msec = Time.get_ticks_msec()
	if main.player.is_rapid_browse():
		var label := position_label(main.ui, path)
		if not label.is_empty():
			main._show_status(label)


func flush_settle(main: Node) -> void:
	pending_settle = false
	burst_steps = 0
	if main.player.is_rapid_browse():
		main.player.set_rapid_browse(false)
	if main.player.is_image() and not main.player.current_path.is_empty():
		main.ui.flush_rapid_open(main.player.current_path)
		main._refresh_media_accent(true)


func handle_vr_stick_hold(pointer: Node, main: Node, axis: Vector2, delta: float) -> bool:
	if main == null or not main._image_navigation_active() or axis.x == 0.0 or (pointer.grip_held and pointer.trigger_held):
		if main != null:
			release_vr_stick_hold(main)
		return false
	pointer.hold_time += delta
	if pointer.hold_time < IMAGE_REPEAT_DELAY:
		return true
	set_external_hold(main, true)
	pointer.repeat_time += delta
	var fast: bool = pointer.trigger_held
	if pointer.repeat_time < step_interval(pointer.hold_time, fast) or not can_advance(main.player, fast):
		return true
	pointer.repeat_time = 0.0
	note_external_step(main, int(axis.x), true)
	pointer._flick(axis, pointer._hold_scale(), true)
	return true


func release_vr_stick_hold(main: Node) -> void:
	if external_hold:
		set_external_hold(main, false)


func handle_image_key(main: Node, event: InputEventKey, ctrl: bool) -> bool:
	if ctrl:
		return false
	match event.keycode:
		KEY_HOME:
			if not event.echo:
				jump_index(main.ui, 0)
			return true
		KEY_END:
			if not event.echo:
				jump_index(main.ui, main.ui.playlist.size() - 1)
			return true
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			if not event.echo:
				jump_fraction(main.ui, float(event.keycode - KEY_0) / 10.0)
			return true
		KEY_N, KEY_PAGEDOWN:
			if not event.echo:
				start_hold(main, event.keycode, 1, event.shift_pressed)
			return true
		KEY_P, KEY_PAGEUP:
			if not event.echo:
				start_hold(main, event.keycode, -1, event.shift_pressed)
			return true
	return false


func _enter_rapid(main: Node) -> void:
	pending_settle = true
	settle_timer = SETTLE_SECONDS
	if not main.player.is_rapid_browse():
		main.player.set_rapid_browse(true)


static func is_rapid_key(keycode: Key) -> bool:
	return keycode in [KEY_LEFT, KEY_RIGHT, KEY_N, KEY_P, KEY_PAGEDOWN, KEY_PAGEUP]


static func direction_for_key(keycode: Key) -> int:
	return 1 if keycode in [KEY_RIGHT, KEY_N, KEY_PAGEDOWN] else -1


static func jump_fraction(ui: Control, fraction: float) -> bool:
	if ui.playlist.is_empty():
		return false
	var idx := clampi(roundi(clampf(fraction, 0.0, 1.0) * float(ui.playlist.size() - 1)), 0, ui.playlist.size() - 1)
	return jump_index(ui, idx)


static func jump_index(ui: Control, index: int) -> bool:
	if ui.playlist.is_empty():
		return false
	var idx := clampi(index, 0, ui.playlist.size() - 1)
	ui.pending_direction = 1
	ui._open_entry(ui.playlist[idx])
	return true


static func position_label(ui: Control, path: String) -> String:
	var name := path.get_file()
	var entry: String = ui._entry_for(path)
	var idx: int = ui.playlist_index.get(entry, -1)
	if idx >= 0 and ui.playlist.size() > 1:
		return "%d / %d  ·  %s" % [idx + 1, ui.playlist.size(), name]
	return name


static func neighbor_images(ui: Control, path: String, direction: int, rapid: bool, shuffle_on: bool) -> PackedStringArray:
	var entry: String = ui._entry_for(path)
	var index: int = ui.playlist_index.get(entry, -1)
	var neighbors := PackedStringArray()
	ui.prefetch_sets.clear()
	if index < 0 or ui.playlist.size() < 2:
		return neighbors
	var dir := 1 if direction >= 0 else -1
	var candidates: Array[String] = []
	var cover_probes: Array[String] = []
	var lookahead := LOOKAHEAD_COUNT if rapid else 1
	var cover_depth := COVER_LOOKAHEAD if rapid else 2
	if shuffle_on:
		var ahead: Array[String] = ui.shuffle.peek_ahead(cover_depth) if dir > 0 else ui.shuffle.peek_behind(cover_depth)
		for i in ahead.size():
			if i < lookahead:
				candidates.append(ahead[i])
			else:
				cover_probes.append(ahead[i])
		if not rapid:
			var opp: String = ui.shuffle.peek_previous() if dir > 0 else ui.shuffle.peek_next()
			if not opp.is_empty():
				candidates.append(opp)
	else:
		var n: int = ui.playlist.size()
		for step in range(1, mini(cover_depth + 1, n)):
			var item: String = ui.playlist[wrapi(index + dir * step, 0, n)]
			if step <= lookahead:
				candidates.append(item)
			else:
				cover_probes.append(item)
		if not rapid:
			var back_item: String = ui.playlist[wrapi(index - dir, 0, n)]
			if back_item not in candidates:
				candidates.append(back_item)
	var cover_queue: Array[String] = []
	for candidate in candidates:
		var neighbor := candidate
		if candidate.ends_with("/"):
			var folder := candidate.trim_suffix("/")
			if not ui.folder_covers.has(folder):
				ui.prefetch_sets[folder] = true
				cover_queue.append(folder)
				continue
			neighbor = ui.folder_covers[folder].get("cover", "")
		if not neighbor.is_empty() and neighbor != path and PanoramaFiles.is_image(neighbor) and neighbor.get_extension().to_lower() not in PanoramaFiles.HDR_EXTENSIONS and not (neighbor.get_extension().to_lower() == "jxl" and bool(MediaInfo.cached(neighbor).get("hdr", false))) and neighbor not in neighbors:
			neighbors.append(neighbor)
	for probe_entry in cover_probes:
		if probe_entry.ends_with("/"):
			var folder := probe_entry.trim_suffix("/")
			if not ui.folder_covers.has(folder) and folder not in cover_queue:
				cover_queue.append(folder)
	for i in range(cover_queue.size() - 1, -1, -1):
		ui.scanner.cover(cover_queue[i])
	return neighbors
