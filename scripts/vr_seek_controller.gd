extends RefCounted

const WARM_DELAY_SECONDS := 0.45

var pinned_press_controller: XRController3D
var _warm_serial := 0
var _last_available := false


func bind(main: Node3D) -> void:
	var bar: FloatPanel = main.seek_bar
	if bar == null:
		return
	bar.scenes_source = main.ui.get("_scenes")
	bar.haptic_requested.connect(func(strength: float) -> void:
		if not Settings.hover_haptics and strength < 0.15:
			return
		var ctrl := _active_controller(main)
		if ctrl != null:
			ctrl.pulse(strength))
	bar.transport_action.connect(func(action: String) -> void:
		_run_transport(main, action))
	bar.live_seek_requested.connect(func(target: float) -> void:
		main.player.seek_to(target, false))


func _run_transport(main: Node3D, action: String) -> void:
	var player: VPXPlayer = main.player
	var bar: FloatPanel = main.seek_bar
	if bar != null:
		bar.idle_timer = 0.0
	match action:
		"play_pause":
			player.toggle_pause()
		"back_10":
			player.seek_relative(-10.0)
		"fwd_10":
			player.seek_relative(10.0)
		"prev_mark":
			if not player.step_mark(-1) and bar != null:
				bar.show_feedback("No earlier pin or chapter")
		"next_mark":
			if not player.step_mark(1) and bar != null:
				bar.show_feedback("No later pin or chapter")
		"pin", "bookmark":
			_toggle_pin(main, player.stream_position, -1.0)
		"loop":
			if player.loop_a >= 0.0 and player.loop_b >= 0.0:
				player.clear_loop()
				if bar != null:
					bar.show_feedback("Loop cleared")
			else:
				player.set_loop_point()
				if bar != null:
					if player.loop_b >= 0.0:
						bar.show_feedback("Loop B · %s" % _fmt(player.loop_b))
					elif player.loop_a >= 0.0:
						bar.show_feedback("Loop A · %s" % _fmt(player.loop_a))
		"menu":
			if bar != null:
				bar.close_bar()
			main.toggle_menu()
			return
		"close":
			if bar != null:
				bar.close_bar()
			return
	if bar != null and bar.active:
		bar._progress_sig.clear()
		bar._refresh_progress()


func _toggle_pin(main: Node3D, target_time: float, exact_remove: float) -> void:
	var player: VPXPlayer = main.player
	var bar: FloatPanel = main.seek_bar
	if exact_remove >= 0.0:
		player.remove_bookmark(exact_remove)
		if bar != null:
			bar.show_feedback("Pin removed · %s" % _fmt(exact_remove))
		_pulse(main, 0.24)
		return
	for bm: float in player.bookmarks():
		if absf(bm - target_time) < 1.5:
			player.remove_bookmark(bm)
			if bar != null:
				bar.show_feedback("Pin removed · %s" % _fmt(bm))
			_pulse(main, 0.24)
			return
	var added := player.add_bookmark(target_time)
	if added >= 0.0:
		if bar != null:
			bar.show_feedback("Pin set · %s" % _fmt(added))
		_pulse(main, 0.30)


func handle_ax(main: Node3D) -> bool:
	var bar: FloatPanel = main.seek_bar
	if bar == null or not bar.active or bar.hover_time < 0.0:
		return false
	var remove_time: float = float(bar.snapped_time) if bool(bar.snapped_is_bookmark) and float(bar.snapped_time) >= 0.0 else -1.0
	_toggle_pin(main, float(bar.hover_time), remove_time)
	bar._progress_sig.clear()
	bar._refresh_progress()
	return true


func _pulse(main: Node3D, strength: float) -> void:
	var ctrl := _active_controller(main)
	if ctrl != null:
		ctrl.pulse(strength)


func _can_show_video(main: Node3D) -> bool:
	return not main.panel.visible and (main._radial_menu == null or not main._radial_menu.active) and not main.picking and main.grab_controller == null and main.player.playback != null and not main.player.is_image() and not main.player._audio_only_playing() and main.player.get_stream_length() > 1.0


func available(main: Node3D) -> bool:
	if not _can_show_video(main):
		return false
	if main.seek_bar != null and main.seek_bar.active and main.seek_bar.pinned:
		return true
	return main.trigger_help_controller != null and main.trigger_help_controller.trigger_held and not main.seek_bar_suppressed


func _active_controller(main: Node3D) -> XRController3D:
	if main.seek_bar != null and main.seek_bar.pinned:
		if is_instance_valid(pinned_press_controller) and pinned_press_controller.get_is_active():
			return pinned_press_controller
		if is_instance_valid(main.active_hand) and main.active_hand.get_is_active():
			return main.active_hand
		for c in [main.get_node_or_null("Origin/Right"), main.get_node_or_null("Origin/Left")]:
			if c != null and c.get_is_active():
				return c
		return main.active_hand
	if is_instance_valid(main.trigger_help_controller) and main.trigger_help_controller.get_is_active():
		return main.trigger_help_controller
	return null


func on_trigger_held(main: Node3D, held: bool, controller: XRController3D) -> void:
	var bar: FloatPanel = main.seek_bar
	if held:
		if main.grab_controller != null:
			main.seek_bar_suppressed = true
			return
		main.seek_bar_suppressed = false
		if controller.pointing_at_panel() and main.grab_controller == null:
			return
		if bar != null and bar.active and bar.pinned:
			var kind: String = bar.press_pinned(controller.global_position, controller.aim_direction())
			if kind == "outside":
				pinned_press_controller = null
				bar.close_bar()
				return
			pinned_press_controller = controller
			return
		main.trigger_help_controller = controller
		main._refresh_help()
		return
	if pinned_press_controller == controller:
		pinned_press_controller = null
		if bar != null and bar.active and bar.pinned:
			var res: Dictionary = bar.release_pinned(controller.global_position, controller.aim_direction())
			if res.get("action") == "seek":
				main.player.seek_to(float(res["time"]))
				bar.idle_timer = 0.0
		return
	if main.trigger_help_controller == controller:
		var scrubbed: bool = bar != null and bar.active and not bar.pinned and bool(bar.scrub_moved) and bar.ready_to_seek()
		if scrubbed:
			var target_time: float = bar.seek_time()
			if target_time >= 0.0:
				main.player.seek_to(target_time)
				controller.pulse(0.22)
			main.trigger_help_controller = null
			main._refresh_help()
			return
		if bar != null and bar.active and not bar.pinned and not main.seek_bar_suppressed:
			main.trigger_help_controller = null
			bar.clear_hover()
			bar.set_pinned(true)
			controller.pulse(0.14)
			return
		main.trigger_help_controller = null
	main._refresh_help()


func suppress(main: Node3D) -> void:
	if main.seek_bar != null and main.seek_bar.active and not main.seek_bar.pinned:
		main.seek_bar_suppressed = true
		main.seek_bar.close_bar()


func handle_seek_step(main: Node3D, seconds: float) -> bool:
	var bar: FloatPanel = main.seek_bar
	if bar == null or not bar.active or bar.hover_time < 0.0:
		return false
	if bar.nudge_hover(signf(seconds) * 5.0):
		_pulse(main, 0.08)
		return true
	return false


func update(main: Node3D) -> void:
	var bar: FloatPanel = main.seek_bar
	if bar == null:
		return
	if bar.scenes_source == null and main.ui != null:
		bar.scenes_source = main.ui.get("_scenes")
	if not bar.active:
		var is_avail := available(main)
		if is_avail and not _last_available:
			main._refresh_help()
		_last_available = is_avail
		return
	if not available(main):
		_last_available = false
		pinned_press_controller = null
		bar.close_bar()
		return
	_last_available = true
	var ctrl := _active_controller(main)
	if ctrl != null:
		bar.update_hover(ctrl.global_position, ctrl.aim_direction())


func schedule_warm(main: Node3D) -> void:
	if main.player.is_image() or main.player._audio_only_playing():
		return
	var path: String = main.player.current_path
	if path.is_empty() or path.contains("://"):
		return
	_warm_serial += 1
	var main_ref: WeakRef = weakref(main)
	main.get_tree().create_timer(WARM_DELAY_SECONDS).timeout.connect(_on_warm_timeout.bind(_warm_serial, main.player.open_serial, path, main_ref))


func _on_warm_timeout(serial: int, open_serial: int, path: String, main_ref: WeakRef) -> void:
	var target: Node3D = main_ref.get_ref() as Node3D
	if serial != _warm_serial or target == null or not is_instance_valid(target.player):
		return
	if target.player.open_serial != open_serial or target.player.current_path != path:
		return
	if target.ui != null and target.ui.previews != null:
		target.ui.previews.warm(target.player)


static func _fmt(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0)) if is_finite(seconds) else 0
	return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


static func style_preview_rect(rect: TextureRect) -> void:
	if rect == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rounded_artwork.gdshader")
	mat.set_shader_parameter("bounds", rect.custom_minimum_size)
	mat.set_shader_parameter("corner_radius", 10.0)
	rect.material = mat


static func attach_player_bar_pin(ui: Control) -> void:
	var seek_slider: Control = ui.get("seek_slider")
	var player: VPXPlayer = ui.get("player")
	if seek_slider == null or player == null:
		return
	var seek_row := seek_slider.get_parent()
	if seek_row == null or seek_row.get_node_or_null("PinButton") != null:
		return
	var btn := Button.new()
	btn.name = "PinButton"
	btn.theme_type_variation = &"FlatIcon"
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(40, 40)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.icon = VpxTheme.icon("pin", 20)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Tooltips.set_text(btn, "Set / remove pin at current time (B)")
	var sync_btn := func() -> void:
		if not is_instance_valid(btn) or not is_instance_valid(player):
			return
		var pos := player.stream_position
		var near := player.bookmarks().any(func(bm: float) -> bool: return absf(bm - pos) < 1.5)
		btn.modulate = VpxTheme.FAVORITE if near else Color.WHITE
		btn.visible = player.can_seek() and not player.is_live()
	btn.pressed.connect(func() -> void:
		if not player.can_seek():
			return
		var pos := player.stream_position
		for bm: float in player.bookmarks():
			if absf(bm - pos) < 1.5:
				player.remove_bookmark(bm)
				sync_btn.call()
				return
		player.add_bookmark(pos)
		sync_btn.call())
	player.marks_changed.connect(sync_btn)
	player.opened.connect(func(_p: String) -> void: sync_btn.call())
	seek_row.add_child(btn)
	sync_btn.call()
