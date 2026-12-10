extends Node3D

const MENU_DISTANCE := 1.85
const IMAGE_LOADING_STATUS := "Loading image…"
const DESKTOP_VIEW := preload("res://scripts/desktop_view.gd")
const MediaCard := preload("res://scripts/media_card.gd")
const DisplayMode := preload("res://scripts/display_mode.gd")
const VRSeekBar := preload("res://scripts/vr_seek_bar.gd")
const RadialMenu := preload("res://scripts/vr_radial_menu.gd")
const MusicPanel := preload("res://scripts/music_panel.gd")
const ZoomIndicator := preload("res://scripts/zoom_indicator.gd")
const LevelGauge := preload("res://scripts/level_gauge.gd")
const DESKTOP_REFRESH_RATE := 90.0
const REFRESH_MATCH_TOLERANCE := 0.02
const ROLL_DEADZONE := 4.0
const DRAG_DEADZONE := 1.0
const SPHERE_GRAB_RADIUS := 50.0
const LEVEL_RATE := 6.0
const LEVEL_SNAP := 5.0
const RELEASE_ROLL_SNAP := 3.0
const RELEASE_PITCH_SNAP := 2.0
const LEVEL_PITCH_MAX := 70.0
const LEVEL_PAN_PITCH_LIMIT := 89.0
const TURN_MIN_HORIZONTAL := 0.08
const RECLINE_LOOK_UP := 30.0
const RECLINE_LOOK_DOWN := 60.0
const RECLINE_HEAD_TILT := 35.0
const RECLINE_HYSTERESIS := 10.0
const GAIN_FADE_START := 120.0
const GAIN_POLE_FADE := Vector2(0.2, 0.5)
const MENU_FOLLOW_ANGLE := 55.0
const OPEN_RECENTER_ANGLE := 8.0
const MENU_FOLLOW_DELAY := 0.6
const MENU_FOLLOW_RATE := 7.0
const MENU_DIM := 0.25
const DIM_RATE := 14.0
const VOLUME_STEP := 10
const HMD_POLL_SECONDS := 3.0
const XR_FALLBACK_ENV := "VPX_XR_FALLBACK"
const WANT_XR_ENV := "VPX_WANT_XR"
const NUMERIC_ACTIONS := {
	Settings.StickAction.SCREEN_SIZE: ["screen_size", 5.0, 20.0, 140.0, "Screen size", "%.0f°", 1.0],
	Settings.StickAction.BRIGHTNESS: ["brightness", 0.05, 0.2, 2.0, "Brightness", "%.0f%%", 100.0],
	Settings.StickAction.GAMMA: ["gamma", 0.1, 0.4, 2.2, "Gamma", "%.1f", 1.0],
	Settings.StickAction.SATURATION: ["saturation", 0.05, 0.0, 2.0, "Saturation", "%.0f%%", 100.0],
	Settings.StickAction.SHARPNESS: ["sharpness_level", 1.0, 0.0, 5.0, "Sharpness", "", 1.0],
	Settings.StickAction.VOLUME: ["volume", 10.0, 0.0, 100.0, "Volume", "%.0f%%", 1.0],
	Settings.StickAction.SCREEN_CURVE: ["screen_curve", 0.1, 0.0, 1.0, "Screen curve", "%.0f%%", 100.0],
	Settings.StickAction.STEREO_DEPTH: ["stereo_depth", 0.1, -3.0, 3.0, "3D depth", "%+.1f°", 1.0],
	Settings.StickAction.PICTURE_ZOOM: ["picture_zoom", 0.05, Settings.ZOOM_MIN, Settings.ZOOM_MAX, "Zoom", "%.0f%%", 100.0],
	Settings.StickAction.PLAYBACK_SPEED: ["playback_speed", 0.25, 0.5, 2.0, "Speed", "%.2f×", 1.0],
}
const MARK_ACTION_NAME := "Chapter / bookmark"
const TRACK_ACTION_NAMES := {
	Settings.StickAction.SUBTITLE_TRACK: "Subtitles",
	Settings.StickAction.AUDIO_TRACK: "Audio track",
}
const FORMAT_ACTION_NAMES := {
	Settings.StickAction.FORMAT_2D: "2D format",
	Settings.StickAction.FORMAT_3D: "3D format",
	Settings.StickAction.FORMAT_ALL: "Format",
}
const FORMAT_ICONS := ["fmt_2d_flat", "fmt_3d_sbs", "fmt_3d_ou", "fmt_180_sbs", "fmt_180_ou", "fmt_180_mono", "fmt_360_mono", "fmt_360_sbs", "fmt_360_ou", "fmt_fisheye_sbs"]
const PANEL_RESIZE_SNAP_MARGIN := 0.025
const VR_PANEL_MAX_BACKING := Vector2(4096.0, 2560.0)
const VR_PANEL_BACKING_BUCKET := 192
const OneEuroFilter := preload("res://scripts/one_euro.gd")
const SubtitleView := preload("res://scripts/subtitle_view.gd")
const CinemaRoom := preload("res://scripts/cinema_room.gd")
const PanoramaScene := preload("res://scripts/panorama_scene.gd")
const VideoLayer := preload("res://scripts/video_layer.gd")
const DESKTOP_SEEK_STEP := 10.0
const DESKTOP_SEEK_STEP_LARGE := 60.0
const KEY_TURN_DEGREES := 90.0
const KEY_REPEAT_DELAY := 0.45
const IMAGE_STEP_INTERVAL := 0.5
const SEEK_REPEAT_INTERVAL := 0.2
const KEY_FAST_FACTOR := 2.0
const KEY_NUMERIC_ACTIONS := {
	KEY_BRACKETLEFT: [Settings.StickAction.PLAYBACK_SPEED, -1],
	KEY_BRACKETRIGHT: [Settings.StickAction.PLAYBACK_SPEED, 1],
	KEY_MINUS: [Settings.StickAction.PICTURE_ZOOM, -1],
	KEY_KP_SUBTRACT: [Settings.StickAction.PICTURE_ZOOM, -1],
	KEY_EQUAL: [Settings.StickAction.PICTURE_ZOOM, 1],
	KEY_PLUS: [Settings.StickAction.PICTURE_ZOOM, 1],
	KEY_KP_ADD: [Settings.StickAction.PICTURE_ZOOM, 1],
	KEY_COMMA: [Settings.StickAction.STEREO_DEPTH, -1],
	KEY_PERIOD: [Settings.StickAction.STEREO_DEPTH, 1],
	KEY_SEMICOLON: [Settings.StickAction.BRIGHTNESS, -1],
	KEY_APOSTROPHE: [Settings.StickAction.BRIGHTNESS, 1],
}

@onready var camera: XRCamera3D = $Origin/Camera
@onready var screen_anchor: Node3D = $ScreenAnchor
@onready var screen: MeshInstance3D = $ScreenAnchor/Screen
@onready var panel: Node3D = $Panel
@onready var ui_viewport: SubViewport = $UIViewport
@onready var ui: Control = $UIViewport/UI
@onready var player: VPXPlayer = $Player
@onready var environment: WorldEnvironment = $WorldEnvironment
@onready var osd: FloatPanel = $Osd
@onready var photo_bar = $PhotoBar
@onready var help_card: FloatPanel = $HelpCard

var music_visualizer: FloatPanel
var resonance_field: ResonanceField
var music_panel: MusicPanel
var zoom_indicator: ZoomIndicator
var level_gauge: LevelGauge
var xr_interface: XRInterface
var desktop_mode := false
var hmd_state := -1
var user_present_state := -1
var hmd_probe_busy := false
var hmd_probe_task := -1
var mode_switching := false
var mirror_mode_button: Button
var mirror_mode: SubViewport
var screenshot_path := ""
var frames := 0
var picking := false
var pick_busy := false
var grab_controller: XRController3D
var grab_point := Vector3.FORWARD
var grab_basis := Basis.IDENTITY
var grab_angles := Vector3.ZERO
var grab_pan := Vector2.ZERO
var grab_flat_rotation := 0.0
var roll_active := false
var drag_active := false
var grab_picture := Basis.IDENTITY
var grab_free := false
var grab_view := Basis.IDENTITY
var grab_content := Vector3.FORWARD
var level_yaw := 0.0
var level_roll := 0.0
var level_heading := 0.0
var reclined := false
var roll_filter := OneEuroFilter.new(1.5, 0.05)
var panel_grab_offset := Transform3D.IDENTITY
var panel_grabbed := false
var panel_resize_controller: XRController3D
var panel_resize_corner := 0
var panel_resize_grab_offset := Vector2.ZERO
var panel_resize_snapped_x := false
var panel_resize_snapped_y := false
var panel_two_hand_controller: XRController3D
var panel_two_hand_start_dist := 0.0
var panel_two_hand_start_size := Vector2.ONE
var panel_stick_resizing := false
var trigger_help_controller: XRController3D
var menu_dim := 1.0
var menu_away_time := 0.0
var menu_gliding := false
var video_glide_away_time := 0.0
var video_gliding := false
var video_glide_basis := Basis.IDENTITY
var video_glide_position := Vector3.ZERO
var video_glide_initializing := false
var haptic_note := ""
var last_blend_request := -1
var blend_fallback := false
var posture_blending := false
var auto_paused := false
var active_hand: XRController3D
var subtitle_view: SubtitleView
var video_layer: VideoLayer
var desktop_view: CanvasLayer
var seek_bar: VRSeekBar
var radial_menu: RadialMenu
var seek_bar_suppressed := false
var held_step_key := KEY_NONE
var held_step_direction := 0
var held_step_timer := 0.0
var window_session: Node
var synced_profile := -1
var accent_media_path := ""
var accent_media_tex: Texture2D


func _ready() -> void:
	if not _init_xr():
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	_sync_ui_profile()
	if desktop_mode:
		window_session = preload("res://scripts/window_session.gd").new()
		add_child(window_session)
	ui.previews.reparent(self)
	Log.bind_player(player, null if desktop_mode else xr_interface)
	subtitle_view = SubtitleView.new()
	subtitle_view.player = player
	subtitle_view.screen = screen
	subtitle_view.camera = camera
	add_child(subtitle_view)
	var room := CinemaRoom.new()
	room.screen = screen
	room.player = player
	room.anchor = screen_anchor
	add_child(room)
	if panel.quad.material_override is ShaderMaterial:
		screen.glow_materials.append(panel.quad.material_override as ShaderMaterial)
	var panorama_scene := PanoramaScene.new()
	panorama_scene.screen = screen
	panorama_scene.anchor = screen_anchor
	panorama_scene.view_origin = camera
	add_child(panorama_scene)
	ui.bind_panorama_scene(panorama_scene)
	video_layer = VideoLayer.new()
	video_layer.player = player
	video_layer.screen = screen
	video_layer.menu_panel = panel
	video_layer.subtitle_view = subtitle_view
	video_layer.origin = $Origin
	video_layer.xr_active = not desktop_mode
	video_layer.force_offscreen = OS.has_environment("VPX_LAYER_DEBUG")
	add_child(video_layer)
	subtitle_view.origin = $Origin
	subtitle_view.video_layer = video_layer
	photo_bar.main = self
	photo_bar.player = player
	photo_bar.ui = ui
	photo_bar.camera = camera
	for indicator: SpiritLevel in [ui.spirit_level, ui.quick.spirit_level]:
		indicator.screen = screen
		indicator.camera = camera
	if not desktop_mode:
		level_gauge = LevelGauge.new()
		add_child(level_gauge)
		level_gauge.strip.screen = screen
		level_gauge.strip.camera = camera
		music_panel = MusicPanel.new()
		music_panel.player = player
		music_panel.ui = ui
		music_panel.menu = panel
		music_panel.camera = camera
		music_panel.anchor = screen_anchor
		add_child(music_panel)
		zoom_indicator = ZoomIndicator.new()
		zoom_indicator.player = player
		zoom_indicator.camera = camera
		zoom_indicator.screen = screen
		zoom_indicator.menu = panel
		add_child(zoom_indicator)
	resonance_field = ResonanceField.new()
	resonance_field.vr_zoom = not desktop_mode
	resonance_field.camera = camera
	resonance_field.anchor = screen_anchor
	resonance_field.audio_anchor = screen
	resonance_field.menu = panel
	resonance_field.player = player
	add_child(resonance_field)
	resonance_field.activity_changed.connect(_apply_settings)
	room.resonance = resonance_field
	panorama_scene.resonance = resonance_field
	var visualizer := preload("res://scripts/music_visualizer.gd").new()
	visualizer.field = resonance_field
	visualizer.player = player
	visualizer.camera = camera
	visualizer.menu = panel
	visualizer.desktop_rect = photo_bar.root.spectrum_view if desktop_mode else music_panel.view.spectrum_view
	music_visualizer = visualizer
	add_child(visualizer)
	Log.bind_render_state(screen, video_layer)
	panel.handles_enabled = not desktop_mode
	Settings.changed.connect(_apply_settings)
	Settings.vr_panel_size_changed.connect(_apply_vr_panel_scale)
	_apply_settings()
	ui.quit_requested.connect(get_tree().quit)
	ui.close_requested.connect(panel.close)
	ui.recovery_requested.connect(func() -> void:
		panel.open()
		panel.place_in_front(camera, MENU_DISTANCE, desktop_mode or reclined))
	ui.menu_open_check = panel.is_open
	ui.image_loading.connect(func(active: bool) -> void:
		if active:
			osd.show_status(IMAGE_LOADING_STATUS, camera)
			osd.sticky = true
		elif osd.title_label.text == IMAGE_LOADING_STATUS:
			osd.release())
	ui.recovery_finished.connect(func() -> void:
		if Settings.hide_menu_on_play and not player.paused:
			panel.close())
	ui.status_requested.connect(func(message: String, busy: bool) -> void:
		osd.show_status(message, camera, busy)
		if not busy:
			osd.remaining = 8.0)
	if not desktop_mode:
		seek_bar = VRSeekBar.new()
		seek_bar.player = player
		seek_bar.previews = ui.previews
		add_child(seek_bar)
	radial_menu = RadialMenu.new()
	radial_menu.desktop_mode = desktop_mode
	radial_menu.menu_provider = _build_radial_menu
	radial_menu.action_triggered.connect(_run_radial_action)
	radial_menu.slice_changed.connect(func(_idx: int) -> void:
		if not desktop_mode:
			var h := _radial_haptic_hand()
			if h != null:
				h.pulse(h.PULSE_HOVER))
	radial_menu.hub_hover_changed.connect(func(_hov: bool) -> void:
		if not desktop_mode:
			var h := _radial_haptic_hand()
			if h != null:
				h.pulse(h.PULSE_HOVER))
	add_child(radial_menu)
	Settings.changed.connect(_refresh_radial_menu)
	player.tracks.changed.connect(_refresh_radial_menu)
	panel.visibility_changed.connect(func() -> void:
		if not panel.visible:
			ui.close_pickers()
			_cancel_panel_resize())
	ui.pick_requested.connect(_start_pick)
	ui.recenter_requested.connect(center_screen)
	ui.reset_position_requested.connect(reset_picture_position)
	ui.level_requested.connect(reset_to_level)
	ui.spatial_calibrate_requested.connect(calibrate_spatial_center)
	ui.spatial_reset_requested.connect(reset_spatial_center)
	screen.view_origin = camera
	player.opened.connect(_on_opened)
	for controller in [$Origin/Left, $Origin/Right]:
		controller.visualizer = resonance_field
		controller.seek_bar = seek_bar
		controller.radial_menu = radial_menu
		if music_panel != null:
			controller.extra_panels.append(music_panel)
		controller.menu_toggled.connect(toggle_menu)
		controller.radial_opened.connect(func() -> void:
			_set_active_hand(controller)
			_cancel_panel_resize()
			if seek_bar != null and seek_bar.active:
				seek_bar.close_bar()
			if grab_controller != null:
				_cancel_picture_motion()
				_clear_panel_grab()
				_refresh_help()
			if panel.is_open():
				panel.close()
			radial_menu.open_wheel(camera, Settings.radial_sticky, controller))
		controller.radial_aimed.connect(func(stick: Vector2) -> void:
			if radial_menu.owner_controller != null and radial_menu.owner_controller != controller:
				return
			radial_menu.clear_pointer()
			radial_menu.select_vector(stick))
		controller.radial_triggered.connect(_on_radial_trigger)
		controller.radial_gripped.connect(_on_radial_grip)
		controller.radial_back_requested.connect(_on_radial_back)
		controller.radial_confirmed.connect(_confirm_radial)
		controller.radial_cancelled.connect(_cancel_radial)
		controller.panel_resize_started.connect(_on_panel_resize_started.bind(controller))
		controller.panel_resize_ended.connect(_on_panel_resize_ended.bind(controller))
		controller.play_pause.connect(toggle_pause)
		controller.seek.connect(seek_relative)
		controller.file_step.connect(step_file)
		controller.volume_step.connect(step_volume)
		controller.grip_adjust.connect(_adjust.bind("grip_action"))
		controller.trigger_adjust.connect(_adjust.bind("trigger_action"))
		controller.chord_adjust.connect(_adjust.bind("chord_action"))
		controller.trigger_held_changed.connect(_on_trigger_held.bind(controller))
		controller.stick_tapped.connect(_cycle_visualizer_preset)
		controller.recenter_requested.connect(recenter)
		controller.recenter_progress.connect(_on_recenter_progress)
		controller.level_requested.connect(_level_view.bind(controller))
		controller.favorite_requested.connect(_toggle_favorite)
		controller.pick_triggered.connect(_on_pick.bind(controller))
		controller.pick_cancelled.connect(_stop_pick)
		controller.grab_started.connect(_on_grab_started.bind(controller))
		controller.grab_ended.connect(_on_grab_ended.bind(controller))
		controller.activated.connect(_set_active_hand.bind(controller))
	_set_active_hand($Origin/Right)
	if desktop_mode:
		_create_desktop_view()
	_create_mode_controls()
	player.ended.connect(_on_ended)
	player.opened.connect(func(_path: String) -> void:
		_update_title()
		_refresh_media_accent(true))
	player.music_changed.connect(func() -> void:
		_update_title()
		_refresh_media_accent(true))
	player.music_metadata_changed.connect(func() -> void: _refresh_media_accent(true))
	MediaInfo.updated.connect(func(path: String) -> void:
		if path == _active_accent_media_path():
			_refresh_media_accent(false))
	player.sleep_finished.connect(func() -> void: _show_status("Sleep timer — paused"))
	if not OS.has_environment(DisplayMode.SESSION_ENV):
		_parse_arguments()
	await get_tree().process_frame
	recenter(false)
	var restored := await _restore_mode_session()
	if not restored and player.current_path.is_empty() and not Settings.last_file.is_empty():
		ui.open_media(Settings.last_file, {"paused": true})
	if desktop_mode and window_session.active and bool(window_session.state.get("mini_active", false)):
		await desktop_view.mini_player.enter()


func _create_desktop_view() -> void:
	for controller: XRController3D in [$Origin/Left, $Origin/Right]:
		controller.set_process(false)
	desktop_view = DESKTOP_VIEW.new()
	desktop_view.main = self
	desktop_view.camera = camera
	desktop_view.screen = screen
	desktop_view.panel = panel
	desktop_view.ui_viewport = ui_viewport
	desktop_view.osd = osd
	desktop_view.player = player
	add_child(desktop_view)


func _exit_tree() -> void:
	if hmd_probe_task >= 0:
		WorkerThreadPool.wait_for_task_completion(hmd_probe_task)


func _sync_ui_profile(force := false) -> void:
	var is_vr := not desktop_mode
	var state := 1 if is_vr else 0
	if not force and synced_profile == state:
		return
	synced_profile = state
	VpxTheme.set_profile(is_vr, self)
	if ui != null and ui.has_method("refresh_adaptive_layout"):
		ui.call("refresh_adaptive_layout")


func _create_mode_controls() -> void:
	_sync_ui_profile(true)
	ui.set_display_mode(desktop_mode)
	ui.get_node("%ModeButton").pressed.connect(func() -> void: _switch_mode.call_deferred())
	if desktop_mode:
		return
	mirror_mode = preload("res://scripts/mirror_mode.gd").new()
	add_child(mirror_mode)
	mirror_mode_button = mirror_mode.button
	mirror_mode_button.pressed.connect(func() -> void: _switch_mode.call_deferred())


func _mode_session() -> Dictionary:
	return {
		"path": player.current_path,
		"music": player.music_path,
		"position": player.stream_position,
		"paused": player.paused and not auto_paused,
		"menu_open": panel.is_open(),
		"vr": desktop_mode,
	}


func _switch_mode() -> void:
	if mode_switching:
		return
	mode_switching = true
	ui.set_display_mode(desktop_mode, true)
	if mirror_mode_button != null:
		mirror_mode_button.disabled = true
	var previous_preference := Settings.prefer_desktop
	var previous_environment := {}
	for key in [XR_FALLBACK_ENV, WANT_XR_ENV, DisplayMode.SESSION_ENV]:
		previous_environment[key] = OS.get_environment(key) if OS.has_environment(key) else null
	OS.set_environment(DisplayMode.SESSION_ENV, JSON.stringify(_mode_session()))
	Settings.prefer_desktop = not desktop_mode
	Settings.save_config()
	Settings.flush()
	player.remember_position()
	if desktop_mode:
		OS.unset_environment(XR_FALLBACK_ENV)
		OS.set_environment(WANT_XR_ENV, "1")
	else:
		OS.unset_environment(WANT_XR_ENV)
	var mode := "on" if desktop_mode else "off"
	if _relaunch(PackedStringArray(["--xr-mode", mode]), "switching to %s" % ("VR" if desktop_mode else "desktop")):
		return
	for key: String in previous_environment:
		if previous_environment[key] == null:
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous_environment[key])
	Settings.prefer_desktop = previous_preference
	Settings.save_config()
	mode_switching = false
	ui.set_display_mode(desktop_mode)
	if mirror_mode_button != null:
		mirror_mode_button.disabled = false
	_mode_error("Could not restart VPX. Try switching again.")


func _restore_mode_session() -> bool:
	if not OS.has_environment(DisplayMode.SESSION_ENV):
		return false
	var session: Variant = JSON.parse_string(OS.get_environment(DisplayMode.SESSION_ENV))
	OS.unset_environment(DisplayMode.SESSION_ENV)
	if not session is Dictionary:
		return false
	var path := str(session.get("path", ""))
	var music := str(session.get("music", ""))
	var options := {"paused": bool(session.get("paused", true)), "start_time": float(session.get("position", 0.0))}
	if not path.is_empty():
		await ui.open_media(path, {} if not music.is_empty() and music != path else options)
	if not music.is_empty() and music != path:
		await ui.open_media(music, options)
	if bool(session.get("menu_open", true)) or ui.recovery.visible:
		panel.open()
	else:
		panel.close()
	if bool(session.get("vr", false)) and desktop_mode:
		_mode_error("VR unavailable. Connect the headset and start\nits OpenXR runtime, then try Enter VR again.")
	return true


func _mode_error(message: String) -> void:
	if not desktop_mode:
		panel.close()
		osd.show_status(message, camera)
		osd.remaining = 8.0
		return
	var dialog := AcceptDialog.new()
	dialog.title = "Display mode"
	dialog.dialog_text = message
	dialog.theme = VpxTheme.build()
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(520, 140))


func _init_xr() -> bool:
	xr_interface = XRServer.find_interface("OpenXR")
	hmd_state = _wivrn_headset_connected()
	var xr_mode := _xr_mode_arg()
	var want_xr := OS.has_environment(WANT_XR_ENV) or xr_mode == "on"
	var desktop_requested := "--desktop" in OS.get_cmdline_user_args() or xr_mode == "off" or (Settings.prefer_desktop and not want_xr)
	if not desktop_requested and not want_xr and (xr_interface == null or not xr_interface.is_initialized()) and _headset_present():
		OS.set_environment(WANT_XR_ENV, "1")
		if _relaunch(PackedStringArray(["--xr-mode", "on"]), "headset connected, relaunching in VR"):
			return false
	var try_xr := not desktop_requested and xr_mode != "off" and xr_interface != null
	if try_xr and not want_xr and hmd_state == 0 and _active_openxr_runtime().containsn("wivrn"):
		try_xr = false
		Log.info("WiVRn has no headset connected, running in desktop mode")
	if try_xr and xr_interface.initialize():
		if DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor():
			get_window().borderless = false
		get_viewport().use_xr = true
		get_viewport().transparent_bg = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_log_blend_modes()
		_connect_session_signals()
		_watch_headset()
		Settings.set_spatial_default(true)
		_update_title.call_deferred()
		return true
	desktop_mode = true
	if DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor():
		get_window().borderless = true
	Settings.set_spatial_default(false)
	get_viewport().use_xr = false
	if xr_interface != null and xr_interface.is_initialized():
		xr_interface.uninitialize()
	if not desktop_requested and RenderingServer.get_current_rendering_driver_name() == "opengl3" and not OS.has_environment(XR_FALLBACK_ENV):
		OS.set_environment(XR_FALLBACK_ENV, "1")
		OS.unset_environment(WANT_XR_ENV)
		if _relaunch(PackedStringArray(["--xr-mode", "off"]), "OpenXR failed and rendering fell back to OpenGL, relaunching without XR"):
			return false
	Engine.max_fps = 90
	if not desktop_requested:
		push_warning("OpenXR unavailable, running in desktop mode")
	camera.position = Vector3(0, 1.6, 0)
	camera.current = true
	_watch_headset()
	_update_title.call_deferred()
	return true


func _update_title() -> void:
	var title := _window_title()
	DisplayServer.window_set_title(title)
	if desktop_view != null and desktop_view.title_bar != null:
		desktop_view.title_bar.set_title(title)


func _window_title() -> String:
	var connected := hmd_state == 1 or (hmd_state == -1 and not desktop_mode)
	var media := player.music_path if not player.music_path.is_empty() else player.current_path
	var playing := "" if media.is_empty() else MediaCard.pretty_name(media) + " — "
	return "%sVPX %s — %s%s" % [playing, Log.version_label(), "Desktop" if desktop_mode else "VR", " (HMD Connected)" if connected else ""]


func _wivrn_headset_connected() -> int:
	if OS.get_name() != "Linux":
		return -1
	var output := []
	if OS.execute("busctl", ["--user", "--timeout=2", "get-property", "io.github.wivrn.Server", "/io/github/wivrn/Server", "io.github.wivrn.Server", "HeadsetConnected"], output) != 0 or output.is_empty():
		return -1
	match str(output[0]).strip_edges():
		"b true":
			return 1
		"b false":
			return 0
	return -1


func _active_openxr_runtime() -> String:
	var candidates := [OS.get_environment("XR_RUNTIME_JSON")]
	var config_home := OS.get_environment("XDG_CONFIG_HOME")
	if config_home.is_empty():
		config_home = OS.get_environment("HOME").path_join(".config")
	var config_dirs := OS.get_environment("XDG_CONFIG_DIRS")
	candidates.append(config_home.path_join("openxr/1/active_runtime.json"))
	for folder in (config_dirs if not config_dirs.is_empty() else "/etc/xdg").split(":"):
		candidates.append(folder.path_join("openxr/1/active_runtime.json"))
	for path: String in candidates:
		if not path.is_empty() and FileAccess.file_exists(path):
			return FileAccess.get_file_as_string(path)
	return ""


func _watch_headset() -> void:
	var timer := Timer.new()
	timer.wait_time = HMD_POLL_SECONDS
	add_child(timer)
	timer.timeout.connect(_probe_presence)
	timer.start()
	if not desktop_mode and xr_interface != null and xr_interface.has_signal("user_presence_changed"):
		xr_interface.user_presence_changed.connect(_on_presence_changed)


func _probe_headset() -> void:
	if hmd_probe_busy:
		return
	hmd_probe_busy = true
	hmd_probe_task = WorkerThreadPool.add_task(func() -> void: _on_headset_probed.call_deferred(_wivrn_headset_connected()))


func _probe_presence() -> void:
	if desktop_mode or xr_interface == null or not Settings.pause_when_removed:
		return
	if xr_interface.has_signal("user_presence_changed"):
		return
	if xr_interface.has_method("is_user_present"):
		_on_presence_changed(bool(xr_interface.call("is_user_present")))
	elif xr_interface.has_method("get_user_presence"):
		var presence: Variant = xr_interface.call("get_user_presence")
		if presence is bool:
			_on_presence_changed(presence)
	else:
		_probe_headset()


func _on_headset_probed(state: int) -> void:
	if hmd_probe_task >= 0:
		WorkerThreadPool.wait_for_task_completion(hmd_probe_task)
		hmd_probe_task = -1
	hmd_probe_busy = false
	if state == hmd_state:
		return
	hmd_state = state
	Log.info("WiVRn headset %s" % ("connected" if state == 1 else "disconnected" if state == 0 else "state unknown"))
	_update_title()


func _xr_mode_arg() -> String:
	var args := OS.get_cmdline_args()
	var index := args.find("--xr-mode")
	if index >= 0 and index + 1 < args.size():
		return args[index + 1]
	for arg in args:
		if arg.begins_with("--xr-mode="):
			return arg.trim_prefix("--xr-mode=")
	return ""


func _headset_present() -> bool:
	if hmd_state == 1:
		return true
	if hmd_state == 0:
		return false
	return _steamvr_hmd_present()


func _steamvr_hmd_present() -> bool:
	if OS.get_name() != "Linux" or not _active_openxr_runtime().containsn("steamvr"):
		return false
	var output := []
	if OS.execute("ps", ["-C", "vrserver", "-o", "args="], output) != 0 or output.is_empty():
		return false
	return not "\n".join(output).contains("-waitformonitor")


func _relaunch(engine_args: PackedStringArray, reason: String) -> bool:
	var executable := OS.get_environment("VPX_LAUNCHER" if OS.get_name() == "Windows" else "APPIMAGE")
	var args := DisplayMode.engine_arguments(OS.get_cmdline_args())
	if executable.is_empty():
		executable = OS.get_executable_path()
		if not OS.has_feature("template") and not "--path" in args and not "--path=" in " ".join(args):
			args = PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + args
	if not FileAccess.file_exists(executable):
		Log.warn("Cannot restart: executable is missing")
		return false
	args.append_array(engine_args)
	var user_args := DisplayMode.user_arguments(OS.get_cmdline_user_args())
	if not user_args.is_empty():
		args.append("--")
		args.append_array(user_args)
	Log.info("%s: %s %s" % [reason, executable, " ".join(args)])
	var pid: int
	if OS.get_name() == "Windows":
		pid = OS.create_process(executable, args)
	else:
		pid = OS.create_process("sh", PackedStringArray(["-c", "sleep 1; exec \"$0\" \"$@\"", executable]) + args)
	if pid < 0:
		Log.warn("Could not restart VPX")
		return false
	get_tree().quit()
	return true


func _connect_session_signals() -> void:
	for pair in [["session_visible", _on_session_hidden], ["session_stopping", _on_session_hidden], ["session_focussed", _on_session_focussed], ["pose_recentered", recenter]]:
		if xr_interface.has_signal(pair[0]):
			xr_interface.connect(pair[0], pair[1])


func _on_session_hidden() -> void:
	Log.info("XR session not focused")
	if Settings.pause_when_removed and not player.paused and player.is_playing() and not player.is_image():
		player.paused = true
		auto_paused = true
		Log.info("headset not in use, paused")


func _on_presence_changed(present: bool) -> void:
	if user_present_state == int(present):
		return
	user_present_state = int(present)
	Log.info("headset presence %s" % ("detected" if present else "lost"))
	if present:
		_on_session_focussed()
	else:
		_on_session_hidden()


func _on_session_focussed() -> void:
	Log.info("XR session focused")
	last_blend_request = -1
	_apply_settings()
	if auto_paused and player.paused:
		player.paused = false
		Log.info("headset back, resumed")
	auto_paused = false


func _set_active_hand(controller: XRController3D) -> void:
	active_hand = controller
	for hand in [$Origin/Left, $Origin/Right]:
		hand.active = hand == controller


func _refresh_haptic_note() -> void:
	var active := false
	var vibrates := false
	for hand in [$Origin/Left, $Origin/Right]:
		if not hand.get_is_active():
			continue
		active = true
		vibrates = vibrates or hand.haptics_available()
	var key := "%s:%s" % [active, vibrates]
	if key == haptic_note:
		return
	haptic_note = key
	ui.set_haptic_note(active, vibrates)


func _update_menu_follow(delta: float) -> void:
	_update_video_glide(delta)
	if not panel.is_open() or not Settings.menu_follow or panel_grabbed or panel_resize_controller != null or desktop_mode:
		menu_away_time = 0.0
		menu_gliding = false
		return
	var to_panel := panel.global_position - camera.global_position
	var angle := rad_to_deg(FloatPanel.level(to_panel).angle_to(FloatPanel.level_forward(camera)))
	var away := angle > MENU_FOLLOW_ANGLE
	if not menu_gliding:
		menu_away_time = menu_away_time + delta if away else 0.0
		menu_gliding = menu_away_time > MENU_FOLLOW_DELAY
		return
	var saved_scale := panel.scale
	var target := Transform3D(panel.global_transform)
	panel.place_in_front(camera, MENU_DISTANCE)
	var goal := panel.global_transform
	var weight := 1.0 - exp(-delta * MENU_FOLLOW_RATE)
	var blended := target.basis.orthonormalized().slerp(goal.basis.orthonormalized(), weight).scaled(saved_scale)
	panel.global_transform = Transform3D(blended, target.origin.lerp(goal.origin, weight))
	if angle < 5.0:
		menu_gliding = false
		menu_away_time = 0.0


func _update_video_glide(delta: float) -> void:
	if not _tracking_usable():
		return
	if desktop_mode or not Settings.video_follow or not player.has_picture() or panel_grabbed or panel_resize_controller != null or grab_controller != null:
		video_glide_away_time = 0.0
		video_gliding = false
		video_glide_initializing = false
		return
	if not video_gliding:
		var angle := _screen_off_axis()
		video_glide_away_time = video_glide_away_time + delta if angle > MENU_FOLLOW_ANGLE else 0.0
		if video_glide_away_time > MENU_FOLLOW_DELAY:
			video_gliding = true
			video_glide_initializing = true
			Log.info("screen recenter started after looking away %.1f°" % angle)
		return
	if video_glide_initializing:
		_bake_screen_pose()
		video_glide_basis = screen.global_basis
		video_glide_position = screen.global_position
		video_glide_initializing = false
	var head := _screen_follow_frame()
	var goal_position := camera.global_position
	if Settings.projection == Settings.ProjectionMode.FLAT:
		goal_position += head * Vector3(0.0, 0.0, -Settings.SCREEN_DISTANCE)
	var weight := 1.0 - exp(-delta * 1.8)
	video_glide_basis = video_glide_basis.slerp(head, weight).orthonormalized()
	video_glide_position = video_glide_position.lerp(goal_position, weight)
	var screen_goal := Transform3D(video_glide_basis, video_glide_position)
	screen_anchor.global_transform = screen_goal * screen.transform.affine_inverse()
	FloatPanel.frame = screen_anchor.global_basis
	if video_glide_basis.get_rotation_quaternion().angle_to(head.get_rotation_quaternion()) < deg_to_rad(0.5) and video_glide_position.distance_to(goal_position) < 0.01:
		Settings.angle_yaw = 0.0
		Settings.angle_pitch = 0.0
		Settings.angle_roll = 0.0
		screen.apply_angles()
		_align_anchor()
		if subtitle_view != null:
			subtitle_view.recenter()
		Settings.commit()
		video_gliding = false
		video_glide_away_time = 0.0


func _screen_off_axis() -> float:
	var gaze := -camera.global_basis.z
	var direction := screen.global_position - camera.global_position if Settings.projection == Settings.ProjectionMode.FLAT else -screen.global_basis.z
	return rad_to_deg(FloatPanel.level(direction).angle_to(FloatPanel.level(gaze)))


func _level_head(head: Basis) -> Basis:
	var forward := Vector3(-head.z.x, 0.0, -head.z.z)
	if forward.length_squared() < 0.001:
		forward = Vector3(-screen_anchor.global_basis.z.x, 0.0, -screen_anchor.global_basis.z.z)
		if forward.length_squared() < 0.001:
			forward = Vector3.FORWARD
	return Basis.looking_at(forward.normalized(), Vector3.UP)


func apply_recline_pose(head: Basis) -> bool:
	var gaze_pitch := rad_to_deg(asin(clampf(-head.z.y, -1.0, 1.0)))
	var head_tilt := rad_to_deg(asin(clampf(head.x.y, -1.0, 1.0)))
	var margin := RECLINE_HYSTERESIS if reclined else 0.0
	return Settings.follow_posture and (gaze_pitch > RECLINE_LOOK_UP - margin or gaze_pitch < -RECLINE_LOOK_DOWN + margin or absf(head_tilt) > RECLINE_HEAD_TILT - margin or head.y.y < 0.0)


func _log_blend_modes() -> void:
	if xr_interface == null or not xr_interface.has_method("get_supported_environment_blend_modes"):
		return
	var modes: Array = xr_interface.get_supported_environment_blend_modes()
	Log.info("XR blend modes %s (0=opaque 1=additive 2=alpha passthrough)" % str(modes))
	if XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND not in modes:
		Log.warn("runtime has no alpha-blend passthrough; use chroma key if WiVRn server key is enabled")


func _parse_arguments() -> void:
	var args := OS.get_cmdline_user_args()
	var open_path := ""
	for i in args.size():
		match args[i]:
			"--screenshot":
				if i + 1 < args.size():
					screenshot_path = args[i + 1]
			"--projection":
				if i + 1 < args.size():
					Settings.apply("projection", int(args[i + 1]))
			"--stereo":
				if i + 1 < args.size():
					Settings.apply("stereo", int(args[i + 1]))
			"--no-menu":
				panel.visible = false
			"--decode":
				if i + 1 < args.size():
					OS.unset_environment("VPX_DECODE_SETTING")
					match args[i + 1]:
						"hw", "hardware":
							OS.set_environment("VPX_DECODE", "hw")
						"sw", "software":
							OS.set_environment("VPX_DECODE", "sw")
						_:
							OS.set_environment("VPX_DECODE", "auto")
			"--open":
				if i + 1 < args.size():
					open_path = args[i + 1]
	if not open_path.is_empty():
		ui.open_media(open_path)


func _process(delta: float) -> void:
	_update_posture_frame(delta)
	_update_grab(delta)
	_update_held_step(delta)
	_update_vr_seek()
	_update_radial_aim()
	screen.update_zoom_direction(camera.global_basis, delta, not desktop_mode)
	screen.update_auto_swap(camera.global_basis)
	_update_listener()
	_update_look_gain()
	if panel.is_open() and osd.visible and not osd.holding:
		osd.dismiss()
	_update_subtitle_clearance()
	_update_menu_dim(delta)
	_update_panel_glass()
	_update_menu_follow(delta)
	_refresh_haptic_note()
	_update_spirit_level()
	if screenshot_path.is_empty():
		return
	frames += 1
	if frames == 240:
		get_viewport().get_texture().get_image().save_png(screenshot_path)
		for eye in video_layer.viewports.size():
			video_layer.eye_image(eye).save_png(screenshot_path.get_basename() + "_layer%d.png" % eye)
		get_tree().quit()


func music_grab_moves_scene() -> bool:
	return desktop_mode if Settings.visualizer_grab_mode == Settings.VisualizerGrab.DEFAULT else Settings.visualizer_grab_mode == Settings.VisualizerGrab.SCENE_AND_AUDIO


func _raw_listener_basis() -> Basis:
	return (screen.global_basis.orthonormalized().inverse() * camera.global_basis.orthonormalized()).orthonormalized()


func _update_listener() -> void:
	var raw := _raw_listener_basis()
	var calibrated := (Basis(Vector3.UP, deg_to_rad(Settings.spatial_yaw_offset)) * raw).orthonormalized()
	var preview_rad := 0.0
	if ui != null and ui.spatial_controls != null and ui.spatial_controls.stage != null:
		var fwd := -calibrated.z
		ui.spatial_controls.stage.set_head_yaw(atan2(fwd.x, -fwd.z))
		if panel.is_open() and ui.spatial_controls.stage.is_visible_in_tree():
			preview_rad = ui.spatial_controls.stage.radar.preview_yaw
	if player.playback == null:
		return
	var listener := (Basis(Vector3.UP, -preview_rad) * calibrated).orthonormalized() if absf(preview_rad) > 0.0001 else calibrated
	player.playback.set_listener_orientation(listener)


func calibrate_spatial_center() -> void:
	var raw := _raw_listener_basis()
	var fwd := -raw.z
	var yaw_deg := wrapf(rad_to_deg(atan2(fwd.x, -fwd.z)), -180.0, 180.0)
	if ui != null and ui.spatial_controls != null and ui.spatial_controls.stage != null:
		ui.spatial_controls.stage.clear_preview()
		ui.spatial_controls.stage.snap_head_yaw(0.0)
	Settings.apply("spatial_yaw_offset", yaw_deg)
	_update_listener()
	if not panel.visible:
		_show_status("Spatial audio centered")


func reset_spatial_center() -> void:
	if ui != null and ui.spatial_controls != null and ui.spatial_controls.stage != null:
		ui.spatial_controls.stage.clear_preview()
	Settings.apply("spatial_yaw_offset", 0.0)
	_update_listener()
	if ui != null and ui.spatial_controls != null and ui.spatial_controls.stage != null:
		ui.spatial_controls.stage.snap_head_yaw(ui.spatial_controls.stage.live_yaw)
	if not panel.visible:
		_show_status("Spatial center reset")


func _update_subtitle_clearance() -> void:
	if subtitle_view == null:
		return
	var clearance := 0.0
	if osd != null and osd.visible and osd.progress != null and osd.progress.visible:
		clearance = maxf(clearance, 0.13 * osd.opacity)
	if seek_bar != null and seek_bar.active:
		clearance = maxf(clearance, 0.16 * seek_bar.opacity)
	subtitle_view.osd_clearance = clearance


func _update_menu_dim(delta: float) -> void:
	var peeking := panel.visible and Stepper.is_peeking()
	panel.set_peek(peeking)
	var target := MENU_DIM if panel.visible and Settings.dim_behind_menu and not peeking else 1.0
	if is_equal_approx(menu_dim, target):
		return
	menu_dim = lerpf(menu_dim, target, 1.0 - exp(-delta * DIM_RATE))
	if absf(menu_dim - target) < 0.005:
		menu_dim = target
	screen.set_menu_dim(menu_dim)


func _update_panel_glass() -> void:
	if desktop_mode or not panel.visible:
		return
	var texture := player.get_video_texture() if not player.is_image() else null
	var glowing := screen.visible and texture != null and texture.get_width() > 0
	var lod := 6.5
	if glowing:
		var eye_width := texture.get_width() * (0.5 if Settings.stereo == Settings.Stereo.SIDE_BY_SIDE else 1.0)
		lod = maxf(log(maxf(eye_width / 10.0, 1.0)) / log(2.0), 2.0)
	panel.set_video_glow(glowing, Settings.stereo, lod)


func _active_accent_media_path() -> String:
	if player._audio_only_playing() and not player.music_path.is_empty():
		return player.music_path
	return player.current_path


func _refresh_media_accent(force := false) -> void:
	var path := _active_accent_media_path()
	if path.is_empty():
		accent_media_path = ""
		accent_media_tex = null
		Settings.set_media_accent(Color(0, 0, 0, 0))
		panel.set_ambient_tint(Color.BLACK)
		if desktop_view != null:
			desktop_view.set_ambient_tint(Color.BLACK)
		return
	var tex: Texture2D = player.radio.artwork if player.radio.path == path and player.radio.artwork != null else MediaInfo.thumbnail(path)
	if not force and path == accent_media_path and tex == accent_media_tex:
		return
	accent_media_path = path
	accent_media_tex = tex
	if tex == null:
		Settings.set_media_accent(Color(0, 0, 0, 0))
		panel.set_ambient_tint(Color.BLACK)
		if desktop_view != null:
			desktop_view.set_ambient_tint(Color.BLACK)
		return
	var img := tex.get_image()
	var extracted := VpxTheme.extract_accent(img)
	Settings.set_media_accent(extracted)
	var tint := extracted * 0.55 if extracted.a > 0.5 else Color.BLACK
	tint.a = 1.0
	panel.set_ambient_tint(tint)
	if desktop_view != null:
		desktop_view.set_ambient_tint(tint)


func _on_opened(_path: String) -> void:
	if seek_bar != null:
		seek_bar.close_bar()
	var has_visual := player.is_image() or (player.has_picture() and not bool(player.stream_metadata.get("audio_only", false)))
	if has_visual and grab_controller == null:
		var off_axis := _screen_off_axis()
		if Settings.face_on_open:
			center_screen()
		elif _tracking_usable() and off_axis > OPEN_RECENTER_ANGLE:
			Log.info("picture opened %.0f° off gaze, recentering" % off_axis)
			center_screen()
	if Settings.hide_menu_on_play and not player.paused:
		panel.close()
	_match_refresh_rate()


func _on_ended() -> void:
	if ui.opening_media():
		return
	if Settings.sleep_timer == Settings.SleepTimer.END_OF_VIDEO:
		Settings.apply("sleep_timer", Settings.SleepTimer.OFF)
		Log.info("sleep timer: stopped at end of video")
		return
	match Settings.end_action:
		Settings.EndAction.REPEAT:
			player.restart()
		Settings.EndAction.NEXT_FILE:
			if not ui.play_neighbor(1):
				panel.open()
		_:
			panel.open()


func _show_status(title: String) -> void:
	if panel.visible or (radial_menu != null and radial_menu.active) or player.current_path.is_empty() or osd.sticky or help_card.target_opacity > 0.0:
		return
	osd.show_status(title, camera)


func toggle_pause() -> void:
	if player._audio_only_playing():
		return
	_suppress_vr_seek()
	player.toggle_pause()
	if player.playback != null:
		_show_status("Paused" if player.paused else "Playing")


func seek_relative(seconds: float) -> void:
	_suppress_vr_seek()
	if _image_navigation_active():
		step_file(signi(int(seconds)))
		return
	if player._audio_only_playing():
		return
	player.seek_relative(seconds)


func _image_navigation_active() -> bool:
	return player.is_image()


func step_file(direction: int) -> void:
	if player.is_image():
		ui._play_media_neighbor(direction)
	elif not player._audio_only_playing():
		ui.play_neighbor(direction)


func step_volume(direction: int) -> void:
	if player.is_image():
		_key_action(Settings.StickAction.PICTURE_ZOOM, direction)
		return
	if player._audio_only_playing():
		return
	Settings.apply("volume", clampi(Settings.volume + VOLUME_STEP * direction, 0, 100))
	if Settings.muted and direction > 0:
		Settings.apply("muted", false)
	_show_status("Volume %d%%" % Settings.volume)


func _adjust(direction: int, slot: String) -> void:
	if slot == "trigger_action":
		_suppress_vr_seek()
	_step_action(_presented_action(Settings.get(slot)), direction)
	_refresh_help()


func adjust_visualizer_zoom(amount: float) -> void:
	Settings.apply("visualizer_zoom", Settings.visualizer_zoom * exp(amount))


func _step_action(action: Settings.StickAction, direction: int) -> void:
	if action == Settings.StickAction.PLAYBACK_SPEED and player.is_live():
		return
	if player._audio_only_playing() and action in FORMAT_ACTION_NAMES:
		Settings.cycle_visualizer_preset(direction)
		return
	if player._audio_only_playing() and action in [Settings.StickAction.VOLUME, Settings.StickAction.PLAYBACK_SPEED, Settings.StickAction.AUDIO_TRACK, Settings.StickAction.SUBTITLE_TRACK, Settings.StickAction.CHAPTER]:
		return
	if action == Settings.StickAction.PICTURE_ZOOM:
		if resonance_field != null and resonance_field.active:
			adjust_visualizer_zoom(direction * 0.05)
		else:
			Settings.apply("picture_zoom", Settings.picture_zoom * exp(direction * 0.05))
		return
	if action in NUMERIC_ACTIONS:
		var entry: Array = NUMERIC_ACTIONS[action]
		var property: String = entry[0]
		var value := clampf(float(Settings.get(property)) + entry[1] * direction, entry[2], entry[3])
		if typeof(Settings.get(property)) == TYPE_INT:
			Settings.apply(property, int(round(value)))
		else:
			Settings.apply(property, snappedf(value, absf(entry[1])))
	elif action == Settings.StickAction.SUBTITLE_TRACK:
		player.tracks.cycle_subtitle(direction)
	elif action == Settings.StickAction.AUDIO_TRACK:
		player.tracks.cycle_audio(direction)
	elif action == Settings.StickAction.CHAPTER:
		if not player.step_mark(direction):
			_show_status("No chapters or bookmarks")
	else:
		Settings.cycle_preset(action, direction)


func _presented_action(action: Settings.StickAction) -> Settings.StickAction:
	if action == Settings.StickAction.SCREEN_SIZE and ((resonance_field != null and resonance_field.active) or Settings.projection != Settings.ProjectionMode.FLAT):
		return Settings.StickAction.PICTURE_ZOOM
	return action


func action_name(action: Settings.StickAction) -> String:
	action = _presented_action(action)
	if action == Settings.StickAction.PICTURE_ZOOM and resonance_field != null and resonance_field.active:
		return "Visualizer zoom"
	if action in FORMAT_ACTION_NAMES:
		return "Music scene" if player._audio_only_playing() else FORMAT_ACTION_NAMES[action]
	if action in TRACK_ACTION_NAMES:
		return TRACK_ACTION_NAMES[action]
	if action == Settings.StickAction.CHAPTER:
		return MARK_ACTION_NAME
	var entry: Array = NUMERIC_ACTIONS[action]
	if Settings.projection != Settings.ProjectionMode.FLAT and action in [Settings.StickAction.SCREEN_SIZE, Settings.StickAction.SCREEN_CURVE]:
		return "%s (flat screen only)" % entry[4]
	return entry[4]


func action_value(action: Settings.StickAction) -> String:
	action = _presented_action(action)
	if action == Settings.StickAction.PICTURE_ZOOM and resonance_field != null and resonance_field.active:
		return "%.0f%%" % (Settings.visualizer_zoom * 100.0)
	if action in FORMAT_ACTION_NAMES:
		if player._audio_only_playing():
			return "%d / %d · %s" % [Settings.visualizer_preset + 1, Settings.VISUALIZER_PRESETS.size(), Settings.VISUALIZER_PRESETS[Settings.visualizer_preset]]
		var preset := Settings.matching_preset()
		var name: String = Settings.FORMAT_PRESETS[preset][0] if preset >= 0 else "Custom"
		return name + " + alpha" if Settings.alpha_mask != Settings.AlphaMask.NONE else name
	if action == Settings.StickAction.SUBTITLE_TRACK:
		return player.tracks.subtitle_label(player.tracks.subtitle_choice)
	if action == Settings.StickAction.AUDIO_TRACK:
		return player.tracks.audio_label(player.tracks.audio_choice)
	if action == Settings.StickAction.CHAPTER:
		return player.chapter_title(player.chapter_at(player.stream_position))
	if action == Settings.StickAction.SHARPNESS:
		return Settings.SHARPNESS_LEVELS[clampi(Settings.sharpness_level, 0, Settings.SHARPNESS_LEVELS.size() - 1)]
	var entry: Array = NUMERIC_ACTIONS[action]
	return entry[5] % (float(Settings.get(entry[0])) * entry[6])


func _refresh_help() -> void:
	if seek_bar != null:
		if _vr_seek_available():
			seek_bar.show_bar(camera)
			help_card.dismiss()
			osd.release()
			osd.dismiss()
			return
		seek_bar.close_bar()
	var gripping := grab_controller != null and not panel_grabbed
	if not gripping and trigger_help_controller == null:
		help_card.dismiss()
		osd.release()
		return
	var status: String = ui.playlist_label(player.current_path) if not player.current_path.is_empty() else ""
	var action: Settings.StickAction = Settings.chord_action if gripping and grab_controller.trigger_held else Settings.grip_action if gripping else Settings.trigger_action
	var format_entries := [] if player._audio_only_playing() and action in FORMAT_ACTION_NAMES else [[action_name(Settings.StickAction.FORMAT_ALL), "", action_value(Settings.StickAction.FORMAT_ALL)]]
	if gripping:
		if grab_controller.trigger_held:
			help_card.show_help("Grip + Trigger", [
				["Move", "Free drag", ""],
				["Twist", "2D tilt" if Settings.projection == Settings.ProjectionMode.FLAT else "Roll", ""],
				["A / X", "Level", ""],
				["◀ ▶", "Prev / next video", ""],
				["▲ ▼", action_name(Settings.chord_action), action_value(Settings.chord_action)],
			] + format_entries, camera, status)
		else:
			help_card.show_help("Grip", [
				["Move", "Turn, stays level" if Settings.projection != Settings.ProjectionMode.FLAT else "Move screen, level", ""],
				["A / X", "Favourite", "★ on" if Library.is_favorite(player.current_path) else "off"],
				["◀ ▶", "±5 min", ""],
				["▲ ▼", action_name(Settings.grip_action), action_value(Settings.grip_action)],
			] + format_entries + [
				["+ Trigger", "Free rotate, prev / next", ""],
			], camera, status)
	else:
		help_card.show_help("Trigger", [
			["◀ ▶", "±1 min", ""],
			["▲ ▼", action_name(Settings.trigger_action), action_value(Settings.trigger_action)],
		] + format_entries + [
			["+ Grip", "Free rotate, prev / next", ""],
		], camera, status)
	osd.release()
	osd.dismiss()


func _toggle_favorite() -> void:
	if player.current_path.is_empty():
		return
	var on := not Library.is_favorite(player.current_path)
	ui.set_favorite(player.current_path, on)
	Log.info("favourite %s: %s" % ["on" if on else "off", player.current_path])
	_refresh_help()
	_show_status("Added to favourites" if on else "Removed from favourites")


func _on_trigger_held(held: bool, controller: XRController3D) -> void:
	if held:
		seek_bar_suppressed = false
		if controller.pointing_at_panel() and grab_controller == null:
			return
		trigger_help_controller = controller
	elif trigger_help_controller == controller:
		if seek_bar != null and seek_bar.active and seek_bar.ready_to_seek():
			var target_time: float = seek_bar.seek_time()
			if target_time >= 0.0:
				player.seek_to(target_time)
			else:
				var hit := seek_bar.hit_from_ray(controller.global_position, controller.aim_direction())
				if hit.get("ok", false):
					player.seek_to(float(hit.fraction) * player.get_stream_length())
		trigger_help_controller = null
	_refresh_help()


func _vr_seek_available() -> bool:
	return trigger_help_controller != null and trigger_help_controller.trigger_held and not seek_bar_suppressed and not panel.visible and (radial_menu == null or not radial_menu.active) and not picking and grab_controller == null and player.playback != null and not player.is_image() and not player._audio_only_playing() and player.get_stream_length() > 1.0


func _suppress_vr_seek() -> void:
	if seek_bar != null and seek_bar.active:
		seek_bar_suppressed = true
		seek_bar.close_bar()


func _update_vr_seek() -> void:
	if seek_bar == null:
		return
	if not seek_bar.active:
		if _vr_seek_available():
			_refresh_help()
		return
	if not _vr_seek_available():
		seek_bar.close_bar()
		return
	seek_bar.update_hover(trigger_help_controller.global_position, trigger_help_controller.aim_direction())


func _match_refresh_rate() -> void:
	var rate := DESKTOP_REFRESH_RATE
	if not desktop_mode and xr_interface != null and xr_interface.has_method("get_display_refresh_rate"):
		rate = xr_interface.get_display_refresh_rate()
		var target := _preferred_refresh_rate(player.playback_fps())
		if target > 0.0 and not is_equal_approx(target, rate):
			xr_interface.set_display_refresh_rate(target)
			rate = target
			Log.info("display refresh %.0f Hz for %.2f fps video" % [target, player.playback_fps()])
	if player.playback != null and rate > 0.0:
		player.playback.set_display_rate(rate)


func _preferred_refresh_rate(video_fps: float) -> float:
	if not Settings.match_refresh_rate or video_fps < 1.0 or not xr_interface.has_method("get_available_display_refresh_rates"):
		return 0.0
	var current: float = xr_interface.get_display_refresh_rate()
	var rates: Array = Array(xr_interface.get_available_display_refresh_rates())
	var best := 0.0
	for rate in rates:
		var ratio: float = float(rate) / video_fps
		if absf(ratio - roundf(ratio)) > REFRESH_MATCH_TOLERANCE * ratio or ratio < 0.98:
			continue
		if best <= 0.0 or float(rate) < best:
			best = float(rate)
	if best <= 0.0:
		Log.info("no refresh rate in %s is a multiple of %.2f fps, keeping %.0f Hz" % [str(rates), video_fps, current])
	return best


func _vr_panel_scale() -> float:
	return 1.0 if desktop_mode else Settings.ui_size


func _apply_vr_panel_scale(commit_backing := false) -> void:
	panel.scale = Vector3.ONE * _vr_panel_scale()
	if desktop_mode:
		return
	var target_size := Vector2(Settings.VR_PANEL_BASE_SIZE.x * Settings.vr_panel_width, Settings.VR_PANEL_BASE_SIZE.y * Settings.vr_panel_height)
	panel.set_panel_size(target_size)
	var logical := Vector2i(
		maxi(roundi(Settings.VR_PANEL_BASE_CANVAS.x * Settings.vr_panel_width) & ~1, 2),
		maxi(roundi(Settings.VR_PANEL_BASE_CANVAS.y * Settings.vr_panel_height) & ~1, 2)
	)
	if ui_viewport.size_2d_override != logical:
		ui_viewport.size_2d_override = logical
		if ui != null and ui.has_method("refresh_adaptive_layout"):
			ui.call("refresh_adaptive_layout")
	var raw := Vector2(logical) * 2.0
	var cap := minf(1.0, minf(VR_PANEL_MAX_BACKING.x / maxf(raw.x, 1.0), VR_PANEL_MAX_BACKING.y / maxf(raw.y, 1.0)))
	var backing := Vector2i(maxi(roundi(raw.x * cap) & ~1, 2), maxi(roundi(raw.y * cap) & ~1, 2))
	var dragging := panel_resize_controller != null or panel_two_hand_controller != null or panel_stick_resizing
	var diff := (backing - ui_viewport.size).abs()
	if commit_backing or not dragging or diff.x >= VR_PANEL_BACKING_BUCKET or diff.y >= VR_PANEL_BACKING_BUCKET:
		if ui_viewport.size != backing:
			ui_viewport.size = backing


func _apply_settings() -> void:
	_sync_ui_profile()
	_apply_vr_panel_scale(true)
	if Settings.lock_horizon and not is_zero_approx(Settings.angle_roll) and grab_controller == null:
		Settings.angle_roll = 0.0
		screen.apply_angles()
	panel.set_opacity(0.8 if Settings.menu_translucent else 1.0)
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	var env := environment.environment
	if resonance_field != null and resonance_field.active:
		resonance_field.apply_render_quality()
		_set_blend_mode(XRInterface.XR_ENV_BLEND_MODE_OPAQUE)
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		return
	match Settings.background:
		Settings.Background.CHROMA_KEY:
			_set_blend_mode(XRInterface.XR_ENV_BLEND_MODE_OPAQUE)
			env.background_mode = Environment.BG_COLOR
			env.background_color = Settings.chroma_key_color
		Settings.Background.PASSTHROUGH:
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0, 0, 0, 0)
			_set_blend_mode(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND)
		Settings.Background.BLACK, Settings.Background.CINEMA, Settings.Background.PANORAMA:
			_set_blend_mode(XRInterface.XR_ENV_BLEND_MODE_OPAQUE)
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color.BLACK


func _set_blend_mode(mode: XRInterface.EnvironmentBlendMode) -> void:
	var requested_passthrough := mode == XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
	if xr_interface == null or desktop_mode:
		get_viewport().transparent_bg = requested_passthrough
		return
	if last_blend_request == int(mode):
		if blend_fallback:
			environment.environment.background_color = Color.BLACK
		return
	last_blend_request = int(mode)
	var effective_mode := mode
	if requested_passthrough and xr_interface.has_method("get_supported_environment_blend_modes"):
		var supported: Array = xr_interface.get_supported_environment_blend_modes()
		if mode not in supported:
			effective_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE
	var accepted := xr_interface.set_environment_blend_mode(effective_mode)
	if not accepted and requested_passthrough and effective_mode != XRInterface.XR_ENV_BLEND_MODE_OPAQUE:
		effective_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE
		accepted = xr_interface.set_environment_blend_mode(effective_mode)
	var passthrough := accepted and effective_mode == XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
	blend_fallback = requested_passthrough and not passthrough
	get_viewport().transparent_bg = passthrough
	if blend_fallback:
		environment.environment.background_color = Color.BLACK
		Log.warn("runtime rejected alpha blend; using opaque black background")
	if passthrough:
		if xr_interface.has_method("is_passthrough_supported") and xr_interface.is_passthrough_supported():
			if xr_interface.start_passthrough():
				Log.info("XR_FB passthrough started")
			else:
				passthrough = false
				blend_fallback = true
				get_viewport().transparent_bg = false
				environment.environment.background_color = Color.BLACK
				xr_interface.set_environment_blend_mode(XRInterface.XR_ENV_BLEND_MODE_OPAQUE)
				Log.warn("XR_FB passthrough failed to start; using opaque black background")
		if passthrough:
			Log.info("OpenXR alpha-blend passthrough on")
	elif xr_interface.has_method("stop_passthrough"):
		xr_interface.stop_passthrough()
	if not accepted:
		Log.warn("blend mode %d rejected by runtime" % effective_mode)


func _cycle_visualizer_preset() -> void:
	if not player._audio_only_playing() or panel.visible:
		return
	_key_action(Settings.StickAction.FORMAT_ALL, 1)


func _on_recenter_progress(fraction: float) -> void:
	if fraction < 0.0:
		osd.end_hold()
		return
	osd.show_hold("Hold to recenter", fraction, camera)


func recenter(reset_spatial := true) -> void:
	if not _tracking_usable():
		_show_status("Tracking unavailable. Recenter when tracking returns")
		return
	_cancel_picture_motion()
	osd.end_hold()
	_align_anchor()
	subtitle_view.recenter()
	panel.place_in_front(camera, MENU_DISTANCE, desktop_mode or reclined)
	if reset_spatial and absf(Settings.spatial_yaw_offset) > 0.05:
		reset_spatial_center()


func center_screen() -> void:
	if not _tracking_usable():
		_show_status("Tracking unavailable. Recenter when tracking returns")
		return
	_cancel_picture_motion()
	Settings.angle_yaw = 0.0
	Settings.angle_pitch = 0.0
	screen.apply_angles()
	_align_anchor()
	subtitle_view.recenter()
	if absf(Settings.spatial_yaw_offset) > 0.05:
		if ui != null and ui.spatial_controls != null and ui.spatial_controls.stage != null:
			ui.spatial_controls.stage.clear_preview()
		Settings.spatial_yaw_offset = 0.0
	Settings.commit()


func _tracking_usable() -> bool:
	if desktop_mode or xr_interface == null:
		return true
	return xr_interface.get_tracking_status() not in [XRInterface.XR_NOT_TRACKING, XRInterface.XR_INSUFFICIENT_FEATURES, XRInterface.XR_EXCESSIVE_MOTION]


func _cancel_picture_motion() -> void:
	_clear_panel_grab()
	grab_controller = null
	drag_active = false
	roll_active = false
	grab_free = false
	video_gliding = false
	video_glide_initializing = false
	video_glide_away_time = 0.0
	posture_blending = false


func _bake_screen_pose() -> void:
	var pose := screen.global_transform
	Settings.angle_yaw = 0.0
	Settings.angle_pitch = 0.0
	Settings.angle_roll = 0.0
	screen.set_view_yaw(0.0)
	screen.apply_angles()
	screen_anchor.global_transform = pose * screen.transform.affine_inverse()
	FloatPanel.frame = screen_anchor.global_basis.orthonormalized()


func reset_picture_position() -> void:
	if not _tracking_usable():
		_show_status("Tracking unavailable. Reset when tracking returns")
		return
	_cancel_picture_motion()
	Settings.angle_yaw = 0.0
	Settings.angle_pitch = 0.0
	Settings.angle_roll = 0.0
	Settings.photo_pan_x = 0.0
	Settings.photo_pan_y = 0.0
	Settings.flat_rotation = 0.0
	screen.set_view_yaw(0.0)
	screen.apply_angles()
	_align_anchor()
	Settings.commit_photo_pan()
	Settings.changed.emit()
	subtitle_view.recenter()
	_show_status("Picture position reset")


func _align_anchor() -> void:
	if desktop_mode:
		camera.basis = Basis.IDENTITY
	video_glide_away_time = 0.0
	video_gliding = false
	video_glide_initializing = false
	posture_blending = false
	var head := camera.global_basis.orthonormalized()
	var gaze_pitch := rad_to_deg(asin(clampf(-head.z.y, -1.0, 1.0)))
	var head_tilt := rad_to_deg(asin(clampf(head.x.y, -1.0, 1.0)))
	reclined = apply_recline_pose(head)
	screen_anchor.global_position = camera.global_position
	if reclined:
		screen_anchor.global_basis = head
	else:
		screen_anchor.global_basis = _level_head(head)
	FloatPanel.frame = screen_anchor.global_basis
	screen.set_view_yaw(0.0)
	Log.info("recenter %s (gaze pitch %.0f°, head tilt %.0f°)" % ["reclined, head frame" if reclined else "upright, level frame", gaze_pitch, head_tilt])
	if resonance_field != null and resonance_field.active:
		resonance_field.place()
	if music_visualizer != null and music_visualizer.visible:
		music_visualizer.place(camera)
	if music_panel != null and music_panel.visible:
		music_panel.place(camera)
	screen.zoom_snap = true


func _update_posture_frame(delta: float) -> void:
	if desktop_mode or not _tracking_usable() or video_gliding or not Settings.follow_posture or Settings.projection in [Settings.ProjectionMode.EQUIRECT_360, Settings.ProjectionMode.EAC, Settings.ProjectionMode.CUBEMAP]:
		return
	var head := camera.global_basis.orthonormalized()
	var should_recline := apply_recline_pose(head)
	if should_recline != reclined:
		reclined = should_recline
		posture_blending = true
		Log.info("posture %s (gaze pitch %.0f°, head tilt %.0f°)" % ["reclined" if reclined else "upright", rad_to_deg(asin(clampf(-head.z.y, -1.0, 1.0))), rad_to_deg(asin(clampf(head.x.y, -1.0, 1.0)))])
	if reclined:
		var follow_weight := 1.0 - exp(-delta * 12.0)
		screen_anchor.global_basis = screen_anchor.global_basis.slerp(head, follow_weight).orthonormalized()
		FloatPanel.frame = screen_anchor.global_basis
		return
	if not posture_blending:
		return
	var target := _level_head(head)
	screen_anchor.global_basis = screen_anchor.global_basis.slerp(target, 1.0 - exp(-delta * 5.0)).orthonormalized()
	FloatPanel.frame = screen_anchor.global_basis
	if rad_to_deg(screen_anchor.global_basis.get_rotation_quaternion().angle_to(target.get_rotation_quaternion())) < 1.0:
		screen_anchor.global_basis = target
		FloatPanel.frame = target
		posture_blending = false


func _screen_follow_frame() -> Basis:
	var head := camera.global_basis.orthonormalized()
	return head if reclined else _level_head(head)


func _refresh_radial_menu() -> void:
	if radial_menu != null and radial_menu.active:
		radial_menu.refresh_menu()


func _radial_haptic_hand() -> XRController3D:
	if radial_menu != null and radial_menu.owner_controller != null and is_instance_valid(radial_menu.owner_controller):
		return radial_menu.owner_controller
	return active_hand


func _short_track_label(track: Dictionary, index: int) -> String:
	var lang := Settings.Languages.display_name(str(track.get("language", "")))
	var label := lang if not lang.is_empty() else "Track %d" % (index + 1)
	if bool(track.get("forced", false)):
		label += " (F)"
	elif bool(track.get("hearing_impaired", false)):
		label += " (CC)"
	if label.length() > 11:
		label = label.substr(0, 10) + "…"
	return label


func _radial_visuals_active() -> bool:
	if player.is_music_mode():
		return Settings.immersive_music_visualizer
	if player.playback != null:
		return player.is_immersive_visualizer_active() or player.is_visualizer_overlay_active()
	return Settings.immersive_music_visualizer


func _radial_media_path() -> String:
	if player._audio_only_playing() and not player.music_path.is_empty():
		return player.music_path
	return player.current_path


func _ensure_radial_visuals_on() -> void:
	if not Settings.immersive_music_visualizer:
		Settings.apply("immersive_music_visualizer", true)
	if player.playback != null and not player.is_music_mode() and not Settings.visualizer_overlay:
		Settings.apply("visualizer_overlay", true)


func _build_radial_menu(menu_id: String) -> Dictionary:
	match menu_id:
		"root":
			var preset := Settings.matching_preset()
			var fmt_icon: String = FORMAT_ICONS[preset] if preset >= 0 and preset < FORMAT_ICONS.size() else "projection"
			var fmt_badge: String = str(Settings.FORMAT_PRESETS[preset][0]) if preset >= 0 else "Custom"
			var bg_icons := ["pick", "passthrough", "stop_end", "theater", "photo"]
			var bg_names := ["Key", "Pass", "Void", "Cinema", "Pano"]
			var bg_idx := clampi(Settings.background, 0, bg_names.size() - 1)
			var media_path := _radial_media_path()
			var is_fav := not media_path.is_empty() and Library.is_favorite(media_path)
			var vis_active := _radial_visuals_active()
			var vis_badge := "Overlay" if player.is_visualizer_overlay_active() else ("On" if vis_active else "Off")
			var sub_badge := "Off"
			if player.tracks.subtitle_choice >= 0 and player.tracks.subtitle_choice < player.tracks.subtitle_tracks.size():
				sub_badge = _short_track_label(player.tracks.subtitle_tracks[player.tracks.subtitle_choice], player.tracks.subtitle_choice)
			var audio_badge := "Muted" if Settings.muted else ("Spatial" if Settings.spatial_audio else "%d%%" % Settings.volume)
			var play_badge := "Paused" if player.paused else ("%.2g×" % Settings.playback_speed if not is_equal_approx(Settings.playback_speed, 1.0) else "Playing")
			return {
				"id": "root",
				"title": "Quick Wheel",
				"items": [
					{"id": "recenter", "label": "Recenter", "icon": "recenter", "submenu": "view", "badge": "View"},
					{"id": "play_pause", "label": "Playback", "icon": "pause" if not player.paused else "play", "submenu": "playback", "trigger_opens_submenu": true, "badge": play_badge, "active": not player.paused and player.playback != null},
					{"id": "format", "label": "Format", "icon": fmt_icon, "submenu": "format", "trigger_opens_submenu": true, "badge": fmt_badge},
					{"id": "subtitles", "label": "Subtitles", "icon": "subtitles", "submenu": "subtitles", "trigger_opens_submenu": true, "badge": sub_badge, "active": player.tracks.subtitle_choice >= 0},
					{"id": "audio_mute", "label": "Audio", "icon": "volume_off" if Settings.muted else "audio", "submenu": "audio", "trigger_opens_submenu": true, "badge": audio_badge, "active": Settings.spatial_audio and not Settings.muted},
					{"id": "visualizer", "label": "Visuals", "icon": "sparkle", "submenu": "visuals", "trigger_opens_submenu": true, "badge": vis_badge, "active": vis_active},
					{"id": "favorite", "label": "Favourite", "icon": "star" if is_fav else "star_outline", "submenu": "marks", "active": is_fav, "badge": "On" if is_fav else "Marks"},
					{"id": "cinema", "label": "Scene", "icon": bg_icons[bg_idx], "submenu": "scene", "trigger_opens_submenu": true, "badge": bg_names[bg_idx], "active": Settings.background != Settings.Background.BLACK},
				],
			}
		"format":
			var current := Settings.matching_preset()
			var items: Array = []
			for i in Settings.FORMAT_PRESETS.size():
				var label := str(Settings.FORMAT_PRESETS[i][0])
				if label == "Fisheye SBS":
					label = "Fisheye"
				items.append({
					"id": "fmt:%d" % i,
					"label": label,
					"icon": FORMAT_ICONS[i] if i < FORMAT_ICONS.size() else "projection",
					"active": current == i,
				})
			items.append({
				"id": "swap_eyes",
				"label": "Swap Eyes",
				"icon": "repeat",
				"active": Settings.swap_eyes,
			})
			var fmt_sub := str(Settings.FORMAT_PRESETS[current][0]) if current >= 0 else "Custom"
			return {"id": "format", "title": "Format", "subtitle": fmt_sub, "items": items}
		"scene":
			return {
				"id": "scene",
				"title": "Scene",
				"items": [
					{"id": "bg:%d" % Settings.Background.PASSTHROUGH, "label": "Passthrough", "icon": "passthrough", "active": Settings.background == Settings.Background.PASSTHROUGH},
					{"id": "bg:%d" % Settings.Background.CINEMA, "label": "Cinema", "icon": "theater", "active": Settings.background == Settings.Background.CINEMA},
					{"id": "bg:%d" % Settings.Background.BLACK, "label": "Dark Void", "icon": "stop_end", "active": Settings.background == Settings.Background.BLACK},
					{"id": "bg:%d" % Settings.Background.PANORAMA, "label": "Panorama", "icon": "photo", "active": Settings.background == Settings.Background.PANORAMA},
					{"id": "picture_menu", "label": "Picture", "icon": "picture", "submenu": "picture", "trigger_opens_submenu": true, "badge": "%.0f%%" % (Settings.brightness * 100.0)},
					{"id": "bg:%d" % Settings.Background.CHROMA_KEY, "label": "Chroma Key", "icon": "pick", "active": Settings.background == Settings.Background.CHROMA_KEY},
					{"id": "toggle:lock_horizon", "label": "Horizon", "icon": "angles", "active": Settings.lock_horizon},
					{"id": "toggle:follow_posture", "label": "Posture", "icon": "headset", "active": Settings.follow_posture},
				],
			}
		"view":
			var flat_mode := Settings.projection == Settings.ProjectionMode.FLAT and not (resonance_field != null and resonance_field.active)
			var zoom_val := Settings.visualizer_zoom if (resonance_field != null and resonance_field.active) else Settings.picture_zoom
			var size_badge := "%.0f°" % Settings.screen_size if flat_mode else "%.0f%%" % (zoom_val * 100.0)
			return {
				"id": "view",
				"title": "View & Screen",
				"subtitle": "Screen %.0f° · Curve %.0f%%" % [Settings.screen_size, Settings.screen_curve * 100.0] if flat_mode else "Zoom %.0f%%" % (zoom_val * 100.0),
				"items": [
					{"id": "recenter", "label": "Recenter", "icon": "recenter"},
					{"id": "picture_menu", "label": "Picture", "icon": "picture", "submenu": "picture", "trigger_opens_submenu": true, "badge": "%.0f%%" % (Settings.brightness * 100.0)},
					{"id": "size_or_zoom_up", "label": "Size +" if flat_mode else "Zoom +", "icon": "plus", "badge": size_badge},
					{"id": "cycle_curve", "label": "Curve", "icon": "screen", "badge": "%.0f%%" % (Settings.screen_curve * 100.0), "active": Settings.screen_curve > 0.01},
					{"id": "level", "label": "Level", "icon": "angles"},
					{"id": "reset_position", "label": "Reset Pos", "icon": "reset"},
					{"id": "size_or_zoom_down", "label": "Size −" if flat_mode else "Zoom −", "icon": "minus"},
					{"id": "open_menu", "label": "Full Menu", "icon": "library", "closes": true},
				],
			}
		"picture":
			var zoom_val := Settings.visualizer_zoom if (resonance_field != null and resonance_field.active) else Settings.picture_zoom
			var sharp_idx := clampi(Settings.sharpness_level, 0, Settings.SHARPNESS_LEVELS.size() - 1)
			return {
				"id": "picture",
				"title": "Picture",
				"subtitle": "Bright %.0f%% · Depth %+.1f° · Zoom %.0f%%" % [Settings.brightness * 100.0, Settings.stereo_depth, zoom_val * 100.0],
				"items": [
					{"id": "bright_up", "label": "Bright +", "icon": "picture", "badge": "%.0f%%" % (Settings.brightness * 100.0)},
					{"id": "zoom_in", "label": "Zoom +", "icon": "expand", "badge": "%.0f%%" % (zoom_val * 100.0)},
					{"id": "depth_up", "label": "Depth +", "icon": "format", "badge": "%+.1f°" % Settings.stereo_depth, "active": absf(Settings.stereo_depth) > 0.05},
					{"id": "cycle_sharpness", "label": "Sharp", "icon": "tune", "badge": Settings.SHARPNESS_LEVELS[sharp_idx], "active": sharp_idx > 0},
					{"id": "bright_down", "label": "Bright −", "icon": "minus"},
					{"id": "zoom_out", "label": "Zoom −", "icon": "minus"},
					{"id": "depth_down", "label": "Depth −", "icon": "format"},
					{"id": "reset_picture", "label": "Reset Pic", "icon": "reset"},
				],
			}
		"playback":
			var end_names := ["Stop", "Repeat", "Next"]
			var end_idx := clampi(Settings.end_action, 0, 2)
			return {
				"id": "playback",
				"title": "Playback",
				"items": [
					{"id": "play_pause", "label": "Pause" if not player.paused else "Play", "icon": "pause" if not player.paused else "play", "active": not player.paused and player.playback != null},
					{"id": "next_file", "label": "Next", "icon": "next"},
					{"id": "seek_fwd", "label": "+10 s", "icon": "forward"},
					{"id": "speed", "label": "Speed", "icon": "speed", "submenu": "speed", "trigger_opens_submenu": true, "badge": "%.2g×" % Settings.playback_speed, "active": not is_equal_approx(Settings.playback_speed, 1.0)},
					{"id": "cycle_end_action", "label": "On End", "icon": "repeat", "badge": end_names[end_idx], "active": end_idx != Settings.EndAction.STOP},
					{"id": "toggle:shuffle", "label": "Shuffle", "icon": "shuffle", "active": Settings.shuffle, "badge": "On" if Settings.shuffle else "Off"},
					{"id": "seek_back", "label": "−10 s", "icon": "back"},
					{"id": "prev_file", "label": "Prev", "icon": "prev"},
				],
			}
		"speed":
			var items: Array = []
			for spd: float in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]:
				items.append({
					"id": "speed:%.2f" % spd,
					"label": "%.2g×" % spd,
					"icon": "speed",
					"active": is_equal_approx(Settings.playback_speed, spd),
				})
			return {"id": "speed", "title": "Speed", "subtitle": "%.2g×" % Settings.playback_speed, "items": items}
		"subtitles":
			var items: Array = [
				{"id": "sub:-1", "label": "Off", "icon": "close", "active": player.tracks.subtitle_choice < 0},
			]
			var track_count := player.tracks.subtitle_tracks.size()
			var max_tracks := mini(track_count, 4 if track_count > 4 else 3)
			for i in max_tracks:
				items.append({
					"id": "sub:%d" % i,
					"label": _short_track_label(player.tracks.subtitle_tracks[i], i),
					"icon": "subtitles",
					"active": player.tracks.subtitle_choice == i,
				})
			if track_count > max_tracks:
				items.append({"id": "subtitles", "label": "Next +1", "icon": "next"})
			items.append({"id": "sub_size_down", "label": "Size −", "icon": "minus", "badge": "%.0f%%" % (Settings.subtitle_size * 100.0)})
			items.append({"id": "sub_size_up", "label": "Size +", "icon": "plus"})
			if track_count <= 3:
				items.append({"id": "sub_delay_down", "label": "Delay −", "icon": "back", "badge": "%+.1fs" % Settings.subtitle_delay if absf(Settings.subtitle_delay) > 0.05 else ""})
				items.append({"id": "sub_delay_up", "label": "Delay +", "icon": "forward"})
			items.append({"id": "toggle:subtitle_box", "label": "Box", "icon": "subtitles", "active": Settings.subtitle_box})
			var sub_info := "Size %.0f%% · Delay %+.1fs" % [Settings.subtitle_size * 100.0, Settings.subtitle_delay] if absf(Settings.subtitle_delay) > 0.05 else "Size %.0f%%" % (Settings.subtitle_size * 100.0)
			return {"id": "subtitles", "title": "Subtitles", "subtitle": sub_info, "items": items}
		"audio":
			var stereo_names := ["Off", "Speakers", "Crossfeed", "Upmix"]
			var cal_badge := "%+.0f°" % Settings.spatial_yaw_offset if absf(Settings.spatial_yaw_offset) > 0.05 else ""
			var audio_sub := "Muted" if Settings.muted else "%d%% · %s" % [Settings.volume, "Spatial" if Settings.spatial_audio else "Standard"]
			return {
				"id": "audio",
				"title": "Audio",
				"subtitle": audio_sub,
				"items": [
					{"id": "toggle:spatial_audio", "label": "Spatial", "icon": "headset", "active": Settings.spatial_audio, "badge": "On" if Settings.spatial_audio else "Off"},
					{"id": "spatial_center", "label": "Set Center", "icon": "recenter", "badge": cal_badge, "active": absf(Settings.spatial_yaw_offset) > 0.05},
					{"id": "stereo_mode", "label": "Stereo", "icon": "audio", "submenu": "stereo", "trigger_opens_submenu": true, "badge": stereo_names[clampi(Settings.stereo_mode, 0, 3)], "active": Settings.stereo_mode > 0},
					{"id": "audio_tracks", "label": "Tracks", "icon": "playlist", "submenu": "audio_tracks", "trigger_opens_submenu": true, "badge": "%d" % player.tracks.audio_tracks.size()},
					{"id": "toggle:dialogue_boost", "label": "Dialogue", "icon": "tune", "active": Settings.dialogue_boost, "badge": "On" if Settings.dialogue_boost else "Off"},
					{"id": "audio_mute", "label": "Mute", "icon": "volume_off" if Settings.muted else "volume", "active": Settings.muted, "badge": "Muted" if Settings.muted else "%d%%" % Settings.volume},
					{"id": "vol_down", "label": "Vol −", "icon": "minus"},
					{"id": "vol_up", "label": "Vol +", "icon": "plus", "badge": "%d%%" % Settings.volume},
				],
			}
		"stereo":
			var modes := [["Off", "close"], ["Speakers", "audio"], ["Crossfeed", "tune"], ["Upmix", "sparkle"]]
			var items: Array = []
			for i in modes.size():
				items.append({
					"id": "stereo:%d" % i,
					"label": modes[i][0],
					"icon": modes[i][1],
					"active": Settings.stereo_mode == i,
				})
			return {"id": "stereo", "title": "Stereo Sound", "items": items}
		"audio_tracks":
			var items: Array = []
			var count := mini(player.tracks.audio_tracks.size(), 7)
			for i in count:
				var tr: Dictionary = player.tracks.audio_tracks[i]
				var idx := int(tr.get("index", i))
				items.append({
					"id": "atrack:%d" % idx,
					"label": _short_track_label(tr, i),
					"icon": "audio",
					"active": player.tracks.audio_choice == idx,
				})
			items.append({"id": "atrack:-1", "label": "Off", "icon": "volume_off", "active": player.tracks.audio_choice == -1})
			return {"id": "audio_tracks", "title": "Audio Tracks", "items": items}
		"visuals":
			var vis_active := _radial_visuals_active()
			var preset_idx := clampi(Settings.visualizer_preset, 0, Settings.VISUALIZER_PRESETS.size() - 1)
			var preset_name: String = Settings.VISUALIZER_PRESETS[preset_idx]
			var starred := preset_name in Settings.visualizer_favorites
			var vis_sub := "%s (%d/%d)" % [preset_name, preset_idx + 1, Settings.VISUALIZER_PRESETS.size()] if vis_active else "Off"
			var compact_badge := ("Scope" if Settings.music_visualizer_mode == 2 else "Spec") if Settings.music_visualizer else "Off"
			return {
				"id": "visuals",
				"title": "Visuals",
				"subtitle": vis_sub,
				"items": [
					{"id": "vis_toggle", "label": "Turn Off" if vis_active else "Turn On", "icon": "power", "active": vis_active, "badge": "On" if vis_active else "Off"},
					{"id": "vis_random", "label": "Random", "icon": "dice"},
					{"id": "vis_next", "label": "Next", "icon": "next"},
					{"id": "toggle:visualizer_overlay", "label": "Overlay", "icon": "opacity", "active": Settings.visualizer_overlay, "badge": "On" if Settings.visualizer_overlay else "Off"},
					{"id": "vis_tune", "label": "Tune", "icon": "tune", "submenu": "vis_tune", "trigger_opens_submenu": true, "badge": "%.0f%%" % (Settings.visualizer_intensity * 100.0)},
					{"id": "vis_star", "label": "Star", "icon": "star" if starred else "star_outline", "active": starred, "badge": "Saved" if starred else ""},
					{"id": "vis_prev", "label": "Prev", "icon": "prev"},
					{"id": "toggle:music_visualizer", "label": "Compact", "icon": "audio", "active": Settings.music_visualizer, "badge": compact_badge},
				],
			}
		"vis_tune":
			var q_names := ["Auto", "Perf", "Bal", "High"]
			var q_idx := clampi(Settings.visualizer_quality, 0, 3)
			return {
				"id": "vis_tune",
				"title": "Visuals Tune",
				"subtitle": "Intensity %.0f%% · %s" % [Settings.visualizer_intensity * 100.0, q_names[q_idx]],
				"items": [
					{"id": "vis_intensity_up", "label": "Power +", "icon": "plus", "badge": "%.0f%%" % (Settings.visualizer_intensity * 100.0)},
					{"id": "toggle:visualizer_auto_change", "label": "Auto", "icon": "repeat", "active": Settings.visualizer_auto_change, "badge": "On" if Settings.visualizer_auto_change else "Off"},
					{"id": "toggle:visualizer_shuffle", "label": "Shuffle", "icon": "shuffle", "active": Settings.visualizer_shuffle, "badge": "On" if Settings.visualizer_shuffle else "Off"},
					{"id": "toggle:visualizer_starred_only", "label": "Starred", "icon": "star", "active": Settings.visualizer_starred_only, "badge": "On" if Settings.visualizer_starred_only else "Off"},
					{"id": "vis_intensity_down", "label": "Power −", "icon": "minus"},
					{"id": "vis_quality_cycle", "label": "Quality", "icon": "display", "badge": q_names[q_idx]},
					{"id": "vis_compact_mode", "label": "Bar Mode", "icon": "audio", "badge": "Scope" if Settings.music_visualizer_mode == 2 else "Spec"},
					{"id": "vis_overlay_opacity_cycle", "label": "Mix", "icon": "opacity", "badge": "%.0f%%" % (Settings.visualizer_overlay_opacity * 100.0)},
				],
			}
		"marks":
			var media_path := _radial_media_path()
			var is_fav := not media_path.is_empty() and Library.is_favorite(media_path)
			var cur_rating := Library.rating(media_path) if not media_path.is_empty() else 0
			var loop_badge := "A–B" if player.loop_b >= 0.0 else ("A…" if player.loop_a >= 0.0 else "")
			return {
				"id": "marks",
				"title": "Bookmarks & Rating",
				"items": [
					{"id": "favorite", "label": "Favourite", "icon": "star" if is_fav else "star_outline", "active": is_fav, "badge": "On" if is_fav else ""},
					{"id": "bookmark", "label": "Bookmark", "icon": "bookmark"},
					{"id": "mark_next", "label": "Next Mark", "icon": "next"},
					{"id": "rate_menu", "label": "Rate ★", "icon": "star", "submenu": "rate", "trigger_opens_submenu": true, "badge": "%d ★" % cur_rating if cur_rating > 0 else "None", "active": cur_rating > 0},
					{"id": "loop_ab", "label": "A–B Loop", "icon": "loop", "active": player.loop_a >= 0.0, "badge": loop_badge},
					{"id": "open_menu", "label": "Full Menu", "icon": "library", "closes": true},
					{"id": "mark_prev", "label": "Prev Mark", "icon": "prev"},
					{"id": "open_quick", "label": "Quick Bar", "icon": "tune", "closes": true},
				],
			}
		"rate":
			var media_path := _radial_media_path()
			var cur_rating := Library.rating(media_path) if not media_path.is_empty() else 0
			return {
				"id": "rate",
				"title": "Rate Media",
				"subtitle": "%d / 5 ★" % cur_rating if cur_rating > 0 else "Unrated",
				"items": [
					{"id": "rate:5", "label": "5 ★", "icon": "star", "active": cur_rating == 5},
					{"id": "rate:4", "label": "4 ★", "icon": "star", "active": cur_rating == 4},
					{"id": "rate:3", "label": "3 ★", "icon": "star", "active": cur_rating == 3},
					{"id": "rate:2", "label": "2 ★", "icon": "star", "active": cur_rating == 2},
					{"id": "rate:1", "label": "1 ★", "icon": "star", "active": cur_rating == 1},
					{"id": "rate:0", "label": "Clear ★", "icon": "close", "active": cur_rating == 0},
				],
			}
	return {"id": "root", "title": "Quick Wheel", "items": RadialMenu.ITEMS}


func _run_radial_action(action_id: String) -> void:
	if action_id.begins_with("fmt:"):
		var idx := int(action_id.trim_prefix("fmt:"))
		if idx >= 0 and idx < Settings.FORMAT_PRESETS.size():
			Settings.select_format(Settings.FORMAT_PRESETS[idx][1], Settings.FORMAT_PRESETS[idx][2])
			_show_status("Format  " + str(Settings.FORMAT_PRESETS[idx][0]))
		return
	if action_id.begins_with("bg:"):
		var bg := clampi(int(action_id.trim_prefix("bg:")), Settings.Background.CHROMA_KEY, Settings.Background.PANORAMA)
		Settings.apply("background", bg)
		var names := ["Chroma key", "Passthrough", "Dark void", "Cinema room", "Panorama"]
		_show_status(names[bg])
		return
	if action_id.begins_with("toggle:"):
		var prop := action_id.trim_prefix("toggle:")
		var next_val := not bool(Settings.get(prop))
		Settings.apply(prop, next_val)
		if prop == "visualizer_overlay" and next_val:
			Settings.apply("immersive_music_visualizer", true)
		return
	if action_id.begins_with("speed:"):
		if not player.is_live():
			var spd := float(action_id.trim_prefix("speed:"))
			Settings.apply("playback_speed", spd)
			_show_status("Speed %.2g×" % spd)
		return
	if action_id.begins_with("sub:"):
		var choice := int(action_id.trim_prefix("sub:"))
		player.tracks.select_subtitle(choice)
		_show_status("Subtitles  " + player.tracks.subtitle_label(player.tracks.subtitle_choice))
		return
	if action_id.begins_with("stereo:"):
		var mode := clampi(int(action_id.trim_prefix("stereo:")), 0, 3)
		Settings.apply("stereo_mode", mode)
		var labels := ["Off", "Speakers", "Crossfeed", "Upmix"]
		_show_status("Stereo  " + labels[mode])
		return
	if action_id.begins_with("atrack:"):
		var idx := int(action_id.trim_prefix("atrack:"))
		player.tracks.select_audio(idx)
		_show_status("Audio  " + player.tracks.audio_label(player.tracks.audio_choice))
		return
	if action_id.begins_with("rate:"):
		var target_path := _radial_media_path()
		if not target_path.is_empty():
			var stars := clampi(int(action_id.trim_prefix("rate:")), 0, 5)
			ui.set_rating(target_path, stars)
			_show_status(("Rated %s (%d/5)" % [Library.rating_stars(stars), stars]) if stars > 0 else "Rating cleared")
		return
	match action_id:
		"recenter":
			recenter()
		"level":
			reset_to_level()
		"reset_position":
			reset_picture_position()
		"open_menu":
			ui.show_main()
			_open_menu()
		"open_quick":
			_open_menu()
			ui.open_quick()
		"play_pause":
			if player._audio_only_playing():
				player.toggle_pause()
				if player.playback != null:
					_show_status("Paused" if player.paused else "Playing")
			else:
				toggle_pause()
		"seek_back":
			if player._audio_only_playing():
				if player.can_seek():
					player.seek_relative(-10.0)
			else:
				seek_relative(-10.0)
		"seek_fwd":
			if player._audio_only_playing():
				if player.can_seek():
					player.seek_relative(10.0)
			else:
				seek_relative(10.0)
		"prev_file":
			if player.is_music_mode():
				ui.play_music_neighbor(-1)
			else:
				step_file(-1)
		"next_file":
			if player.is_music_mode():
				ui.play_music_neighbor(1)
			else:
				step_file(1)
		"cycle_end_action":
			var next_end := (Settings.end_action + 1) % 3
			Settings.apply("end_action", next_end)
			var end_labels := ["Stop at end", "Repeat file", "Play next file"]
			_show_status(end_labels[next_end])
		"loop_ab":
			if not player.is_image() and player.can_seek():
				if player.loop_b >= 0.0:
					player.clear_loop()
					_show_status("Loop cleared")
				else:
					player.set_loop_point()
					_show_status("Loop A–B set" if player.loop_b >= 0.0 else "Loop start set")
		"swap_eyes":
			Settings.apply("swap_eyes", not Settings.swap_eyes)
			_show_status("Swap eyes " + ("on" if Settings.swap_eyes else "off"))
		"size_or_zoom_up":
			if Settings.projection == Settings.ProjectionMode.FLAT and not (resonance_field != null and resonance_field.active):
				Settings.apply("screen_size", clampf(Settings.screen_size + 5.0, 20.0, 140.0))
				_show_status("Screen size %.0f°" % Settings.screen_size)
			else:
				_step_action(Settings.StickAction.PICTURE_ZOOM, 2)
		"size_or_zoom_down":
			if Settings.projection == Settings.ProjectionMode.FLAT and not (resonance_field != null and resonance_field.active):
				Settings.apply("screen_size", clampf(Settings.screen_size - 5.0, 20.0, 140.0))
				_show_status("Screen size %.0f°" % Settings.screen_size)
			else:
				_step_action(Settings.StickAction.PICTURE_ZOOM, -2)
		"bright_up":
			Settings.apply("brightness", snappedf(clampf(Settings.brightness + 0.1, 0.2, 2.0), 0.05))
			_show_status("Brightness %.0f%%" % (Settings.brightness * 100.0))
		"bright_down":
			Settings.apply("brightness", snappedf(clampf(Settings.brightness - 0.1, 0.2, 2.0), 0.05))
			_show_status("Brightness %.0f%%" % (Settings.brightness * 100.0))
		"depth_up":
			Settings.apply("stereo_depth", snappedf(clampf(Settings.stereo_depth + 0.2, -3.0, 3.0), 0.1))
			_show_status("3D depth %+.1f°" % Settings.stereo_depth)
		"depth_down":
			Settings.apply("stereo_depth", snappedf(clampf(Settings.stereo_depth - 0.2, -3.0, 3.0), 0.1))
			_show_status("3D depth %+.1f°" % Settings.stereo_depth)
		"cycle_sharpness":
			var next_sharp := (Settings.sharpness_level + 1) % Settings.SHARPNESS_LEVELS.size()
			Settings.apply("sharpness_level", next_sharp)
			_show_status("Sharpness " + Settings.SHARPNESS_LEVELS[next_sharp])
		"reset_picture":
			Settings.reset(PackedStringArray(["brightness", "hdr_exposure", "gamma", "saturation", "sharpness_level", "stereo_depth", "picture_zoom", "visualizer_zoom"]))
			_show_status("Picture reset")
		"zoom_out":
			_step_action(Settings.StickAction.PICTURE_ZOOM, -2)
		"zoom_in":
			_step_action(Settings.StickAction.PICTURE_ZOOM, 2)
		"zoom_reset":
			if resonance_field != null and resonance_field.active:
				Settings.apply("visualizer_zoom", 1.0)
			else:
				Settings.apply("picture_zoom", 1.0)
			_show_status("Zoom 100%")
		"cycle_curve":
			var next_curve := 0.5 if Settings.screen_curve < 0.25 else (1.0 if Settings.screen_curve < 0.75 else 0.0)
			Settings.apply("screen_curve", next_curve)
			_show_status("Screen curve %.0f%%" % (next_curve * 100.0))
		"sub_size_down":
			Settings.apply("subtitle_size", clampf(snappedf(Settings.subtitle_size - 0.1, 0.1), 0.5, 2.5))
		"sub_size_up":
			Settings.apply("subtitle_size", clampf(snappedf(Settings.subtitle_size + 0.1, 0.1), 0.5, 2.5))
		"sub_delay_down":
			Settings.apply("subtitle_delay", snappedf(clampf(Settings.subtitle_delay - 0.2, -30.0, 30.0), 0.1))
			_show_status("Subtitle delay %+.1f s" % Settings.subtitle_delay)
		"sub_delay_up":
			Settings.apply("subtitle_delay", snappedf(clampf(Settings.subtitle_delay + 0.2, -30.0, 30.0), 0.1))
			_show_status("Subtitle delay %+.1f s" % Settings.subtitle_delay)
		"spatial_center":
			calibrate_spatial_center()
		"stereo_mode":
			var next_stereo := (Settings.stereo_mode + 1) % 4
			Settings.apply("stereo_mode", next_stereo)
			var labels := ["Off", "Speakers", "Crossfeed", "Upmix"]
			_show_status("Stereo  " + labels[next_stereo])
		"audio_tracks":
			_key_action(Settings.StickAction.AUDIO_TRACK, 1)
		"speed":
			if not player.is_live():
				var speeds := [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
				var next_i := 2
				for i in speeds.size():
					if is_equal_approx(Settings.playback_speed, speeds[i]):
						next_i = (i + 1) % speeds.size()
						break
				Settings.apply("playback_speed", speeds[next_i])
				_show_status("Speed %.2g×" % speeds[next_i])
		"audio_mute":
			Settings.apply("muted", not Settings.muted)
			_show_status("Muted" if Settings.muted else "Unmuted")
		"vol_down":
			Settings.apply("volume", clampi(Settings.volume - VOLUME_STEP, 0, 100))
			_show_status("Volume %d%%" % Settings.volume)
		"vol_up":
			Settings.apply("volume", clampi(Settings.volume + VOLUME_STEP, 0, 100))
			if Settings.muted:
				Settings.apply("muted", false)
			_show_status("Volume %d%%" % Settings.volume)
		"vis_toggle", "visualizer":
			if _radial_visuals_active():
				Settings.apply("immersive_music_visualizer", false)
				if Settings.visualizer_overlay and not player.is_music_mode():
					Settings.apply("visualizer_overlay", false)
				_show_status("Visualiser off")
			else:
				_ensure_radial_visuals_on()
				var name: String = Settings.VISUALIZER_PRESETS[clampi(Settings.visualizer_preset, 0, Settings.VISUALIZER_PRESETS.size() - 1)]
				_show_status("Visualiser · " + name)
		"vis_prev":
			_ensure_radial_visuals_on()
			Settings.cycle_visualizer_preset(-1)
		"vis_next":
			_ensure_radial_visuals_on()
			Settings.cycle_visualizer_preset(1)
		"vis_random":
			_ensure_radial_visuals_on()
			Settings.random_visualizer_preset()
		"vis_star":
			Settings.toggle_visualizer_favorite(Settings.visualizer_preset)
		"vis_intensity_up":
			Settings.apply("visualizer_intensity", snappedf(clampf(Settings.visualizer_intensity + 0.15, 0.0, 1.5), 0.05))
		"vis_intensity_down":
			Settings.apply("visualizer_intensity", snappedf(clampf(Settings.visualizer_intensity - 0.15, 0.0, 1.5), 0.05))
		"vis_quality_cycle":
			Settings.apply("visualizer_quality", (Settings.visualizer_quality + 1) % 4)
		"vis_compact_mode":
			Settings.apply("music_visualizer_mode", 0 if Settings.music_visualizer_mode == 2 else 2)
			if not Settings.music_visualizer:
				Settings.apply("music_visualizer", true)
		"vis_overlay_opacity_cycle":
			var stops: Array[float] = [0.35, 0.65, 0.90, 1.0]
			var next_op: float = stops[0]
			for s: float in stops:
				if s > Settings.visualizer_overlay_opacity + 0.05:
					next_op = s
					break
			Settings.apply("visualizer_overlay_opacity", next_op)
		"mark_prev":
			if not player._audio_only_playing():
				player.step_mark(-1)
		"mark_next":
			if not player._audio_only_playing():
				player.step_mark(1)
		"passthrough":
			var target := Settings.Background.CINEMA if Settings.background == Settings.Background.PASSTHROUGH else Settings.Background.PASSTHROUGH
			Settings.apply("background", target)
			_show_status("Passthrough" if target == Settings.Background.PASSTHROUGH else "Cinema room")
		"format":
			_key_action(Settings.StickAction.FORMAT_ALL, 1)
		"subtitles":
			_key_action(Settings.StickAction.SUBTITLE_TRACK, 1)
		"bookmark":
			if not player.is_image() and not player._audio_only_playing() and not player.current_path.is_empty():
				player.add_bookmark()
				_show_status("Bookmark added")
		"favorite":
			var target_path := _radial_media_path()
			if not target_path.is_empty():
				var on := not Library.is_favorite(target_path)
				ui.set_favorite(target_path, on)
				_refresh_help()
				_show_status("Added to favourites" if on else "Removed from favourites")
		"cinema":
			var next_bg := Settings.Background.BLACK if Settings.background == Settings.Background.CINEMA else Settings.Background.CINEMA
			Settings.apply("background", next_bg)
			_show_status("Cinema room" if next_bg == Settings.Background.CINEMA else "Dark void")


func _on_radial_trigger() -> void:
	if radial_menu == null or not radial_menu.active:
		return
	var res := radial_menu.trigger_selected()
	if bool(res.get("closed", false)) or str(res.get("kind", "")) == "closed":
		for hand in [$Origin/Left, $Origin/Right]:
			hand.clear_radial_hold()


func _on_radial_grip() -> void:
	if radial_menu == null or not radial_menu.active:
		return
	radial_menu.grip_selected()


func _on_radial_back() -> void:
	if radial_menu == null or not radial_menu.active:
		return
	if radial_menu.can_go_back():
		radial_menu.go_back()
	else:
		_cancel_radial()


func _confirm_radial() -> void:
	for hand in [$Origin/Left, $Origin/Right]:
		hand.clear_radial_hold()
	if radial_menu != null:
		radial_menu.confirm_wheel()


func _cancel_radial() -> void:
	for hand in [$Origin/Left, $Origin/Right]:
		hand.clear_radial_hold()
	if radial_menu != null:
		radial_menu.cancel_wheel()


func _radial_aim_hand() -> XRController3D:
	if radial_menu == null or not radial_menu.active:
		return null
	var owner: XRController3D = radial_menu.owner_controller
	if owner != null and is_instance_valid(owner):
		if owner.get_is_active():
			return owner
		if owner.by_radial_active:
			return null
	if active_hand != null and active_hand.get_is_active():
		return active_hand
	for hand: XRController3D in [$Origin/Left, $Origin/Right]:
		if hand.get_is_active():
			return hand
	return null


func _update_radial_aim() -> void:
	if desktop_mode or radial_menu == null or not radial_menu.active:
		return
	var hand := _radial_aim_hand()
	if hand == null:
		return
	var stick := hand.get_vector2("primary")
	if stick.length() >= RadialMenu.DEADZONE:
		radial_menu.clear_pointer()
		radial_menu.select_vector(stick)
		return
	radial_menu.aim_from_ray(hand.global_position, hand.aim_direction())


func toggle_menu() -> void:
	if radial_menu != null and radial_menu.active:
		_cancel_radial()
		return
	if picking:
		_stop_pick()
		return
	if panel.is_open():
		panel.close()
		return
	var was_visible: bool = panel.visible
	panel.open()
	if not was_visible:
		panel.place_in_front(camera, MENU_DISTANCE, desktop_mode or reclined)
		ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _start_pick() -> void:
	if player.get_video_texture() == null:
		Log.warn("pick: no video")
		return
	picking = true
	panel.close()
	for controller in [$Origin/Left, $Origin/Right]:
		controller.picking = true
	Log.info("pick from video: point at picture, trigger. B cancels")


func _stop_pick() -> void:
	picking = false
	pick_busy = false
	for controller in [$Origin/Left, $Origin/Right]:
		controller.picking = false
	panel.open()
	panel.place_in_front(camera, MENU_DISTANCE, desktop_mode or reclined)
	ui_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _on_pick(controller: XRController3D) -> void:
	if not picking or pick_busy:
		return
	var hit: Dictionary = screen.hit_from_ray(controller.global_position, controller.aim_direction())
	if not hit.get("ok", false):
		Log.warn("pick: no video hit")
		return
	pick_busy = true
	var color: Color = await screen.sample_color(hit.uv)
	pick_busy = false
	if not picking:
		return
	Log.info("picked video color %s" % color)
	ui.apply_video_color(color)
	_stop_pick()


func _apply_panel_resize_dimensions(raw_w: float, raw_h: float, controller: XRController3D) -> void:
	var target_w := clampf(raw_w, Settings.VR_PANEL_SIZE_MIN, Settings.VR_PANEL_SIZE_MAX)
	var target_h := clampf(raw_h, Settings.VR_PANEL_SIZE_MIN, Settings.VR_PANEL_SIZE_MAX)
	var pulse_snap := false
	if absf(target_w - 1.0) <= PANEL_RESIZE_SNAP_MARGIN:
		target_w = 1.0
		if not panel_resize_snapped_x:
			panel_resize_snapped_x = true
			pulse_snap = true
	else:
		panel_resize_snapped_x = false
	if absf(target_h - 1.0) <= PANEL_RESIZE_SNAP_MARGIN:
		target_h = 1.0
		if not panel_resize_snapped_y:
			panel_resize_snapped_y = true
			pulse_snap = true
	else:
		panel_resize_snapped_y = false
	if pulse_snap and controller != null:
		controller.pulse(0.18)
	Settings.preview_vr_panel_dimensions(target_w, target_h)


func _on_panel_resize_started(corner: int, point: Vector3, controller: XRController3D) -> void:
	if not panel.is_open() or (radial_menu != null and radial_menu.active):
		return
	if panel_resize_controller != null and panel_resize_controller != controller:
		return
	if panel_grabbed:
		_clear_panel_grab()
		grab_controller = null
	panel_resize_controller = controller
	panel_resize_corner = corner
	var hit: Dictionary = panel.ray_surface_coords(controller.global_position, controller.aim_direction(), true)
	var start_arc_x: float
	var start_y: float
	if hit.get("ok", false):
		start_arc_x = float(hit.arc_x)
		start_y = float(hit.y)
	else:
		var local_pt: Vector3 = panel.to_local(point)
		start_arc_x = atan2(local_pt.x, panel.curve_radius - local_pt.z) * panel.curve_radius if panel.curve_radius > 0.0 else local_pt.x
		start_y = local_pt.y
	panel_resize_grab_offset = Vector2(start_arc_x - float(corner) * panel.panel_size.x * 0.5, start_y + panel.panel_size.y * 0.5)
	panel_resize_snapped_x = is_equal_approx(Settings.vr_panel_width, 1.0)
	panel_resize_snapped_y = is_equal_approx(Settings.vr_panel_height, 1.0)
	panel.set_handle_active(corner)


func _on_panel_resize_ended(controller: XRController3D) -> void:
	if panel_resize_controller != controller:
		return
	panel_resize_controller = null
	panel_resize_corner = 0
	panel.set_handle_active(0)
	_apply_vr_panel_scale(true)
	controller.pulse(0.15)
	Settings.commit()


func _cancel_panel_resize() -> void:
	if panel_resize_controller == null:
		return
	panel_resize_controller.cancel_resize()
	panel_resize_controller = null
	panel_resize_corner = 0
	panel.set_handle_active(0)
	_apply_vr_panel_scale(true)
	Settings.commit()


func _unscaled_panel_offset(controller: XRController3D) -> Transform3D:
	var unscaled := Transform3D(panel.global_basis.orthonormalized(), panel.global_position)
	return controller.aim_transform().affine_inverse() * unscaled


func _clear_panel_grab() -> void:
	if grab_controller != null:
		grab_controller.panel_grabbing = false
	if panel_two_hand_controller != null:
		panel_two_hand_controller.panel_grabbing = false
		panel_two_hand_controller = null
	panel_grabbed = false
	if panel_stick_resizing:
		panel_stick_resizing = false
		Settings.commit()


func _on_grab_started(controller: XRController3D) -> void:
	if (radial_menu != null and radial_menu.active) or panel_resize_controller != null:
		return
	if panel_grabbed and grab_controller != null and grab_controller != controller and panel_two_hand_controller == null:
		panel_two_hand_controller = controller
		controller.panel_grabbing = true
		panel_two_hand_start_dist = maxf(grab_controller.global_position.distance_to(controller.global_position), 0.06)
		panel_two_hand_start_size = Vector2(Settings.vr_panel_width, Settings.vr_panel_height)
		panel_resize_snapped_x = is_equal_approx(Settings.vr_panel_width, 1.0)
		panel_resize_snapped_y = is_equal_approx(Settings.vr_panel_height, 1.0)
		controller.pulse(0.15)
		return
	if grab_controller != null:
		return
	if music_panel != null and controller.hit_panel == music_panel and music_panel.interactive():
		music_panel.begin_grab(controller)
		controller.pulse(0.15)
		return
	grab_controller = controller
	panel_grabbed = panel.is_open() and controller.pointing_at_panel()
	if panel_grabbed:
		controller.panel_grabbing = true
		panel_grab_offset = _unscaled_panel_offset(controller)
		return
	_begin_drag(controller)
	roll_active = false
	drag_active = false
	roll_filter.reset()
	_refresh_help()


func _begin_drag(controller: XRController3D) -> void:
	grab_point = _grab_point(controller)
	grab_basis = _controller_basis(controller)
	grab_angles = Vector3(Settings.angle_yaw, Settings.angle_pitch, Settings.angle_roll)
	grab_pan = Vector2(Settings.photo_pan_x, Settings.photo_pan_y)
	grab_flat_rotation = Settings.flat_rotation
	grab_view = Basis(Vector3.UP, screen.view_yaw)
	grab_picture = grab_view * Basis.from_euler(Vector3(deg_to_rad(grab_angles.y), deg_to_rad(grab_angles.x), deg_to_rad(grab_angles.z)))
	grab_free = controller.trigger_held and not Settings.lock_horizon
	grab_content = grab_picture.inverse() * grab_point
	level_yaw = grab_angles.x
	level_roll = grab_angles.z
	level_heading = _heading(grab_view.inverse() * grab_point, 0.0)
	roll_filter.reset()


func _on_grab_ended(controller: XRController3D) -> void:
	if music_panel != null and music_panel.grab_controller == controller:
		music_panel.end_grab()
		return
	if panel_two_hand_controller == controller:
		controller.panel_grabbing = false
		panel_two_hand_controller = null
		if grab_controller != null and panel_grabbed:
			panel_grab_offset = _unscaled_panel_offset(grab_controller)
		_apply_vr_panel_scale(true)
		controller.pulse(0.15)
		Settings.commit()
		return
	if grab_controller != controller:
		return
	if panel_grabbed and panel_two_hand_controller != null:
		controller.panel_grabbing = false
		grab_controller = panel_two_hand_controller
		panel_two_hand_controller = null
		panel_grab_offset = _unscaled_panel_offset(grab_controller)
		_apply_vr_panel_scale(true)
		controller.pulse(0.15)
		Settings.commit()
		return
	grab_controller = null
	_refresh_help()
	if panel_grabbed:
		controller.panel_grabbing = false
		panel_grabbed = false
		if panel_stick_resizing:
			panel_stick_resizing = false
			_apply_vr_panel_scale(true)
			Settings.commit()
		return
	if _flat_pan_active():
		if absf(Settings.flat_rotation) < RELEASE_ROLL_SNAP and not is_zero_approx(Settings.flat_rotation):
			Settings.flat_rotation = 0.0
			Settings.changed.emit()
		controller.pulse(0.15)
		Settings.commit_photo_pan()
		return
	var flat_video := Settings.projection == Settings.ProjectionMode.FLAT and not (resonance_field != null and resonance_field.active)
	if flat_video and absf(Settings.flat_rotation) < RELEASE_ROLL_SNAP and not is_zero_approx(Settings.flat_rotation):
		Settings.flat_rotation = 0.0
	if absf(Settings.angle_roll) < RELEASE_ROLL_SNAP:
		Settings.angle_roll = 0.0
	if absf(Settings.angle_pitch) < RELEASE_PITCH_SNAP:
		Settings.angle_pitch = 0.0
	_apply_grab_angles()
	if flat_video and not Settings.format_path.is_empty():
		Settings.remember_format()
	controller.pulse(0.15)
	Settings.commit()


func _aim_direction(controller: XRController3D) -> Vector3:
	return screen_anchor.global_basis.inverse() * controller.aim_direction()


func _grab_point(controller: XRController3D) -> Vector3:
	var origin := screen_anchor.to_local(controller.global_position)
	var direction := _aim_direction(controller).normalized()
	var radius := Settings.SCREEN_DISTANCE if Settings.projection == Settings.ProjectionMode.FLAT else SPHERE_GRAB_RADIUS
	var b := origin.dot(direction)
	var c := origin.length_squared() - radius * radius
	var t := -b + sqrt(maxf(b * b - c, 0.0))
	return (origin + direction * t).normalized()


func _dragged_picture(point: Vector3, speed: float) -> Basis:
	var axis := grab_point.cross(point)
	if axis.length_squared() < 1e-10:
		return grab_picture
	return Basis(axis.normalized(), grab_point.angle_to(point) * speed) * grab_picture


func _turn_angles(point: Vector3, speed: float) -> Vector3:
	var heading := _heading(grab_view.inverse() * point, level_heading)
	level_yaw += rad_to_deg(wrapf(heading - level_heading, -PI, PI)) * speed
	level_heading = heading
	return Vector3(level_yaw, grab_angles.y, level_roll)


func _heading(direction: Vector3, fallback: float) -> float:
	if Vector2(direction.x, direction.z).length() < TURN_MIN_HORIZONTAL:
		return fallback
	return atan2(-direction.x, -direction.z)


func _level_angles(point: Vector3, speed: float) -> Vector3:
	var target := point
	var axis := grab_point.cross(point)
	if axis.length_squared() > 1e-10:
		target = Basis(axis.normalized(), grab_point.angle_to(point) * speed) * grab_point
	var view_target := grab_view.inverse() * target
	var content := Basis(Vector3.BACK, deg_to_rad(level_roll)) * grab_content
	var horizontal := Vector2(view_target.x, view_target.z).length()
	var phi := atan2(view_target.z, view_target.x)
	var spread := acos(clampf(content.x / maxf(horizontal, 1e-6), -1.0, 1.0))
	var previous := deg_to_rad(level_yaw)
	var yaw := previous
	var best := INF
	for candidate in [-phi + spread, -phi - spread]:
		var unwrapped := previous + wrapf(candidate - previous, -PI, PI)
		if absf(unwrapped - previous) < best:
			best = absf(unwrapped - previous)
			yaw = unwrapped
	var aligned := Basis(Vector3.UP, -yaw) * view_target
	var pitch := atan2(content.y * aligned.z - content.z * aligned.y, content.y * aligned.y + content.z * aligned.z)
	pitch = clampf(pitch, -deg_to_rad(LEVEL_PAN_PITCH_LIMIT), deg_to_rad(LEVEL_PAN_PITCH_LIMIT))
	level_yaw = rad_to_deg(yaw)
	return Vector3(level_yaw, rad_to_deg(pitch), level_roll)


func _picture_angles(picture: Basis) -> Vector3:
	var euler := (grab_view.inverse() * picture).orthonormalized().get_euler()
	return Vector3(rad_to_deg(euler.y), rad_to_deg(euler.x), rad_to_deg(euler.z))


func _controller_basis(controller: XRController3D) -> Basis:
	return (screen_anchor.global_basis.inverse() * controller.global_basis).orthonormalized()


func _controller_twist(controller: XRController3D) -> float:
	var current := _controller_basis(controller)
	var aim := -current.z
	var start_up := Quaternion(-grab_basis.z, aim) * grab_basis.y
	return -rad_to_deg(start_up.signed_angle_to(current.y, aim))


func _update_grab(delta: float) -> void:
	if not _tracking_usable():
		return
	if panel_resize_controller != null:
		var hit: Dictionary = panel.ray_surface_coords(panel_resize_controller.global_position, panel_resize_controller.aim_direction(), true)
		if hit.get("ok", false):
			var half_w := float(panel_resize_corner) * (float(hit.arc_x) - panel_resize_grab_offset.x)
			var half_h := -(float(hit.y) - panel_resize_grab_offset.y)
			var raw_w := (half_w * 2.0) / Settings.VR_PANEL_BASE_SIZE.x
			var raw_h := (half_h * 2.0) / Settings.VR_PANEL_BASE_SIZE.y
			_apply_panel_resize_dimensions(raw_w, raw_h, panel_resize_controller)
			panel_resize_controller._scale_laser(float(hit.distance))
		return
	if grab_controller == null:
		return
	if panel_grabbed:
		if panel_two_hand_controller != null:
			var dist := grab_controller.global_position.distance_to(panel_two_hand_controller.global_position)
			var ratio := dist / panel_two_hand_start_dist
			_apply_panel_resize_dimensions(panel_two_hand_start_size.x * ratio, panel_two_hand_start_size.y * ratio, panel_two_hand_controller)
			return
		var stick := grab_controller.get_vector2("primary")
		var deadzone: float = float(grab_controller.SCROLL_DEADZONE)
		if absf(stick.y) > deadzone and absf(stick.y) >= absf(stick.x):
			var amount: float = signf(stick.y) * (absf(stick.y) - deadzone) / (1.0 - deadzone)
			panel_stick_resizing = true
			var factor := exp(amount * Settings.VR_PANEL_SIZE_RATE * delta)
			Settings.preview_vr_panel_dimensions(Settings.vr_panel_width * factor, Settings.vr_panel_height * factor)
		elif panel_stick_resizing:
			panel_stick_resizing = false
			_apply_vr_panel_scale(true)
			Settings.commit()
		var world: Transform3D = (grab_controller.aim_transform() as Transform3D) * panel_grab_offset
		panel.global_transform = Transform3D(world.basis.orthonormalized().scaled(Vector3.ONE * _vr_panel_scale()), world.origin)
		return
	if not player.has_picture():
		return
	var speed: float = Settings.drag_speed
	var free_rotate: bool = grab_controller.trigger_held and not Settings.lock_horizon
	var point := _grab_point(grab_controller)
	var flat_video := Settings.projection == Settings.ProjectionMode.FLAT and not (resonance_field != null and resonance_field.active)
	if _flat_pan_active():
		if grab_controller.trigger_held:
			var pan_twist := wrapf(_controller_twist(grab_controller), -180.0, 180.0)
			if not roll_active and absf(pan_twist) > ROLL_DEADZONE:
				roll_active = true
			if roll_active:
				var next_rot := wrapf(grab_flat_rotation + roll_filter.filter(pan_twist, delta) * speed, -180.0, 180.0)
				Settings.flat_rotation = 0.0 if absf(next_rot) < 0.05 else snappedf(next_rot, 0.5)
				Settings.changed.emit()
				return
		var scale := speed / maxf(deg_to_rad(Settings.screen_size), 0.1) / maxf(Settings.picture_zoom, 0.01)
		var target := grab_pan + Vector2(-(point.x - grab_point.x), point.y - grab_point.y) * scale
		Settings.pan_photo(target - Vector2(Settings.photo_pan_x, Settings.photo_pan_y))
		return
	if not drag_active and rad_to_deg(grab_point.angle_to(point)) > DRAG_DEADZONE:
		drag_active = true
		_begin_drag(grab_controller)
		point = grab_point
	if free_rotate != grab_free:
		_begin_drag(grab_controller)
		point = grab_point
		roll_active = false
	var roll_delta := wrapf(_controller_twist(grab_controller), -180.0, 180.0)
	if free_rotate and not roll_active and absf(roll_delta) > ROLL_DEADZONE:
		roll_active = true
	var filtered := point if drag_active else grab_point
	var angles := grab_angles
	if free_rotate:
		var picture := _dragged_picture(filtered, speed) if drag_active else grab_picture
		if roll_active:
			if flat_video:
				var next_rot := wrapf(grab_flat_rotation + roll_filter.filter(roll_delta, delta) * speed, -180.0, 180.0)
				Settings.flat_rotation = 0.0 if absf(next_rot) < 0.05 else snappedf(next_rot, 0.5)
				Settings.changed.emit()
			else:
				picture = Basis(-filtered, deg_to_rad(roll_filter.filter(roll_delta, delta) * speed)) * picture
		angles = _picture_angles(picture)
		if flat_video and roll_active:
			angles.z = 0.0
	else:
		if Settings.lock_horizon or (absf(level_roll) < LEVEL_SNAP and absf(Settings.angle_pitch) < LEVEL_PITCH_MAX):
			level_roll *= exp(-delta * LEVEL_RATE)
		if not drag_active:
			angles = Vector3(grab_angles.x, grab_angles.y, level_roll)
		elif Settings.projection == Settings.ProjectionMode.FLAT:
			angles = _level_angles(filtered, speed)
		else:
			angles = _turn_angles(filtered, speed)
	Settings.angle_yaw = wrapf(angles.x, -180.0, 180.0)
	Settings.angle_pitch = angles.y
	Settings.angle_roll = wrapf(angles.z, -180.0, 180.0)
	_apply_grab_angles()


func _apply_grab_angles() -> void:
	var previous := screen.global_basis.orthonormalized()
	screen.apply_angles()
	if resonance_field != null and resonance_field.active and music_grab_moves_scene():
		resonance_field.rotate_scene(screen.global_basis.orthonormalized() * previous.inverse())


func _level_view(controller: XRController3D) -> void:
	reset_to_level()
	controller.pulse(0.3)


func reset_to_level() -> void:
	if not _tracking_usable():
		_show_status("Tracking unavailable. Level when tracking returns")
		return
	_level_picture(0.0)
	_show_status("Picture leveled")


func _update_spirit_level() -> void:
	if level_gauge == null:
		return
	var show_pan_tilt: bool = _flat_pan_active() and grab_controller != null and bool(grab_controller.trigger_held)
	if not Settings.show_level or grab_controller == null or panel_grabbed or (_flat_pan_active() and not show_pan_tilt) or picking or not SpiritLevel.applicable(player, Settings.projection == Settings.ProjectionMode.FLAT):
		level_gauge.dismiss()
		return
	level_gauge.present(camera)
	if help_card.visible and help_card.target_opacity > 0.0:
		level_gauge.place_above(help_card)


func _level_picture(turn_degrees: float) -> void:
	var anchor := screen_anchor.global_basis.orthonormalized()
	var view := Basis(Vector3.UP, screen.view_yaw)
	var world := anchor * view * Basis.from_euler(Vector3(deg_to_rad(Settings.angle_pitch), deg_to_rad(Settings.angle_yaw), deg_to_rad(Settings.angle_roll)))
	var level := Basis(Vector3.UP, deg_to_rad(turn_degrees)) * Basis.looking_at(SpiritLevel.heading(world), Vector3.UP)
	var euler := (view.inverse() * anchor.inverse() * level).orthonormalized().get_euler()
	Settings.angle_yaw = wrapf(rad_to_deg(euler.y), -180.0, 180.0)
	Settings.angle_pitch = rad_to_deg(euler.x)
	Settings.angle_roll = rad_to_deg(euler.z)
	if is_zero_approx(turn_degrees) and Settings.projection == Settings.ProjectionMode.FLAT and not is_zero_approx(Settings.flat_rotation):
		Settings.flat_rotation = 0.0
		if not Settings.format_path.is_empty():
			Settings.remember_format()
	screen.apply_angles()
	if Settings.lock_horizon and not is_zero_approx(Settings.angle_roll):
		_bake_screen_pose()
	if grab_controller != null and not panel_grabbed:
		_begin_drag(grab_controller)
		roll_active = false
	Settings.commit()


func _update_look_gain() -> void:
	if grab_controller != null and not panel_grabbed:
		return
	if Settings.projection == Settings.ProjectionMode.FLAT or is_equal_approx(Settings.look_gain, 1.0):
		screen.set_view_yaw(0.0)
		return
	var gaze := screen_anchor.global_basis.inverse() * (-camera.global_basis.z)
	var head_yaw := atan2(-gaze.x, -gaze.z)
	var fade := (1.0 - smoothstep(deg_to_rad(GAIN_FADE_START), PI, absf(head_yaw))) * smoothstep(GAIN_POLE_FADE.x, GAIN_POLE_FADE.y, Vector2(gaze.x, gaze.z).length())
	screen.set_view_yaw((1.0 - Settings.look_gain) * head_yaw * fade)


func _unhandled_input(event: InputEvent) -> void:
	if mirror_mode != null and mirror_mode.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if desktop_view != null and desktop_view.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if (desktop_view != null and desktop_view.handle_key(event)) or _handle_key(event):
			get_viewport().set_input_as_handled()


func _handle_key(event: InputEventKey) -> bool:
	if not event.pressed:
		if event.keycode == KEY_Q and radial_menu != null and radial_menu.active:
			if not radial_menu.pinned:
				radial_menu.confirm_wheel()
			return true
		if event.keycode == held_step_key:
			held_step_key = KEY_NONE
		return ui.handle_key(event)
	if panel.is_open() and ui.handle_key(event):
		return true
	var ctrl := event.ctrl_pressed or event.meta_pressed
	match event.keycode:
		KEY_Q when not ctrl and not event.alt_pressed and not event.shift_pressed:
			if not event.echo and radial_menu != null:
				if radial_menu.active:
					_on_radial_back()
				else:
					if panel.is_open():
						panel.close()
					radial_menu.open_wheel(camera, Settings.radial_sticky)
			return true
		KEY_ESCAPE:
			if radial_menu != null and radial_menu.active:
				_on_radial_back()
			elif picking:
				_stop_pick()
			elif panel.is_open():
				panel.close()
			else:
				_open_menu()
				ui.show_library()
		KEY_TAB:
			if not panel.is_open():
				_open_menu()
			if ctrl:
				ui.step_page(-1 if event.shift_pressed else 1)
			else:
				ui.handle_key(event)
		KEY_F1, KEY_SLASH:
			_open_menu()
			ui.show_page(ui.pages.get_node("Controls"))
		KEY_F when ctrl:
			_open_menu()
			ui.handle_key(event)
		KEY_G when ctrl:
			if not event.echo:
				if ui.time_jump_available():
					_open_menu()
					ui.open_time_jump()
				else:
					_show_status("Nothing to jump in")
		KEY_R when ctrl:
			if not event.echo:
				_open_menu()
				ui.show_recent()
		KEY_O when ctrl:
			if not event.echo:
				_open_menu()
				ui.open_file_picker()
		KEY_SPACE, KEY_K:
			if not event.echo:
				toggle_pause()
		KEY_LEFT, KEY_RIGHT:
			var direction := 1 if event.keycode == KEY_RIGHT else -1
			if ctrl:
				if not event.echo:
					if _flat_pan_active() and Settings.flat_pan_limit(Settings.pan_tiled) > 0.0001 and not event.shift_pressed:
						Settings.pan_photo(Vector2(-0.1 * direction / maxf(Settings.picture_zoom, 1.0), 0.0))
						Settings.commit_photo_pan()
					elif desktop_mode and Settings.projection == Settings.ProjectionMode.FLAT and not player.current_path.is_empty() and not player._audio_only_playing():
						var step := 5.0 if event.shift_pressed else 1.0
						Settings.rotate_flat(step * direction)
						_show_status("2D tilt %+.1f°" % Settings.flat_rotation if not is_zero_approx(Settings.flat_rotation) else "2D tilt 0°")
					else:
						_level_picture(KEY_TURN_DEGREES * direction)
			elif not event.echo:
				_start_held_step(event.keycode, direction, event.shift_pressed)
		KEY_UP when ctrl:
			if not event.echo:
				_toggle_favorite()
		KEY_DOWN when ctrl:
			if not event.echo:
				var had_pan := _flat_pan_active() and (not is_zero_approx(Settings.photo_pan_x) or not is_zero_approx(Settings.photo_pan_y))
				var had_tilt := Settings.projection == Settings.ProjectionMode.FLAT and not is_zero_approx(Settings.flat_rotation)
				if had_pan:
					Settings.reset(PackedStringArray(["photo_pan_x", "photo_pan_y"]))
				if had_tilt or not had_pan:
					_level_picture(0.0)
				_show_status("Pan & tilt reset" if had_pan and had_tilt else ("Pan reset" if had_pan else "Level"))
		KEY_UP:
			if player.is_image():
				_key_action(Settings.StickAction.PICTURE_ZOOM, 1)
			else:
				step_volume(1)
		KEY_DOWN:
			if player.is_image():
				_key_action(Settings.StickAction.PICTURE_ZOOM, -1)
			else:
				step_volume(-1)
		KEY_HOME:
			if not player.is_image() and not player._audio_only_playing():
				player.seek_to(0.0)
		KEY_END:
			if not player.is_image() and not player._audio_only_playing():
				player.seek_to(maxf(player.get_stream_length() - DESKTOP_SEEK_STEP, 0.0))
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			if ctrl and event.keycode <= KEY_5:
				if not event.echo and not player.current_path.is_empty():
					var stars := event.keycode - KEY_0
					ui.set_rating(player.current_path, stars)
					_show_status(("Rated %s (%d/5)" % [Library.rating_stars(stars), stars]) if stars > 0 else "Rating cleared")
			elif not ctrl and not player.is_image() and not player._audio_only_playing() and not player.current_path.is_empty():
				player.seek_to(player.get_stream_length() * (event.keycode - KEY_0) / 10.0)
		KEY_N, KEY_PAGEDOWN:
			if not event.echo:
				step_file(1)
		KEY_P, KEY_PAGEUP:
			if not event.echo:
				step_file(-1)
		KEY_S:
			if not player.is_music_mode():
				Settings.apply("shuffle", not Settings.shuffle)
				_show_status("Shuffle on" if Settings.shuffle else "Shuffle off")
		KEY_M:
			if not player._audio_only_playing():
				Settings.apply("muted", not Settings.muted)
				_show_status("Muted" if Settings.muted else "Unmuted")
		KEY_R:
			if not event.echo:
				if (event.shift_pressed or event.alt_pressed) and Settings.projection == Settings.ProjectionMode.FLAT and not player.current_path.is_empty() and not player._audio_only_playing():
					Settings.rotate_flat(-90.0 if event.alt_pressed else 90.0)
					_show_status("Rotate %d°" % int(round(Settings.flat_rotation)))
				else:
					recenter()
		KEY_F:
			if event.echo:
				return true
			_key_action(Settings.StickAction.FORMAT_ALL, -1 if event.shift_pressed else 1)
		KEY_V:
			_key_action(Settings.StickAction.SUBTITLE_TRACK, -1 if event.shift_pressed else 1)
		KEY_A:
			_key_action(Settings.StickAction.AUDIO_TRACK, -1 if event.shift_pressed else 1)
		KEY_I:
			if not event.echo and not player.current_path.is_empty() and not player._audio_only_playing():
				_show_status(ui.stats_text())
		KEY_Z, KEY_X:
			if not player.is_image() and not player._audio_only_playing() and not player.current_path.is_empty():
				var amount := 0.5 if event.shift_pressed else 0.1
				var delay := snappedf(clampf(Settings.subtitle_delay + (amount if event.keycode == KEY_X else -amount), -30.0, 30.0), 0.1)
				Settings.apply("subtitle_delay", delay)
				_show_status("Subtitle delay %+.1f s" % delay)
		KEY_C:
			if not player._audio_only_playing() and not player.step_mark(-1 if event.shift_pressed else 1):
				_show_status("No chapters or bookmarks")
		KEY_B:
			if not event.echo and not player.is_image() and not player._audio_only_playing() and not player.current_path.is_empty():
				player.add_bookmark()
				_show_status("Bookmark added")
		KEY_L:
			if event.echo or player.is_image() or player._audio_only_playing():
				return true
			if event.shift_pressed:
				player.clear_loop()
				_show_status("Loop cleared")
			else:
				player.set_loop_point()
				_show_status("Loop A–B set" if player.loop_b >= 0.0 else "Loop start set")
		KEY_BACKSPACE:
			if not event.echo:
				if radial_menu != null and radial_menu.active:
					_on_radial_back()
					return true
				if not player._audio_only_playing():
					Settings.apply("playback_speed", 1.0)
				if resonance_field != null and resonance_field.active:
					Settings.apply("visualizer_zoom", 1.0)
				else:
					Settings.apply("picture_zoom", 1.0)
					if not is_zero_approx(Settings.photo_pan_x) or not is_zero_approx(Settings.photo_pan_y):
						Settings.reset(PackedStringArray(["photo_pan_x", "photo_pan_y"]))
				_show_status("Speed and zoom reset")
		_:
			if event.keycode not in KEY_NUMERIC_ACTIONS:
				return false
			var entry: Array = KEY_NUMERIC_ACTIONS[event.keycode]
			_key_action(entry[0], entry[1])
	return true


func _open_menu() -> void:
	if not panel.is_open():
		toggle_menu()


func _key_action(action: Settings.StickAction, direction: int) -> void:
	_step_action(action, direction)
	_show_status("%s  %s" % [action_name(action), action_value(action)])


func _start_held_step(keycode: Key, direction: int, fast: bool) -> void:
	held_step_key = keycode
	held_step_direction = direction
	held_step_timer = KEY_REPEAT_DELAY
	_held_step(fast)


func _held_step(fast: bool) -> void:
	if _image_navigation_active():
		step_file(held_step_direction)
	else:
		seek_relative((DESKTOP_SEEK_STEP_LARGE if fast else DESKTOP_SEEK_STEP) * held_step_direction)


func _update_held_step(delta: float) -> void:
	if held_step_key == KEY_NONE:
		return
	if not Input.is_key_pressed(held_step_key) or Input.is_key_pressed(KEY_CTRL):
		held_step_key = KEY_NONE
		return
	var fast := Input.is_key_pressed(KEY_SHIFT)
	held_step_timer -= delta * (KEY_FAST_FACTOR if fast else 1.0)
	if held_step_timer > 0.0:
		return
	held_step_timer += IMAGE_STEP_INTERVAL if _image_navigation_active() else SEEK_REPEAT_INTERVAL
	_held_step(fast)


func _flat_pan_active() -> bool:
	return Settings.projection == Settings.ProjectionMode.FLAT and (player.is_image() or Settings.flat_video_pan)
