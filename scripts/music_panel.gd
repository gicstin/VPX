extends FloatPanel

const MusicControls := preload("res://scripts/music_controls.gd")
const DENSITY := 1150.0

var player: VPXPlayer
var ui: Control
var menu: Node3D
var camera: Camera3D
var anchor: Node3D
var view: MusicControls
var shown := false
var placement := Transform3D.IDENTITY
var placed_by_user := false
var grab_offset := Transform3D.IDENTITY
var grab_controller: XRController3D
var _last_ver := -1
var _last_menu := false
var _last_collapsed := false
var _last_alpha := -1.0


func _init() -> void:
	texture_density = DENSITY
	panel_size = Vector2(MusicControls.WIDTH, 300.0) / DENSITY
	distance = 1.3
	drop = 0.5
	tilt = -20.0
	always_update = true
	accepts_input = true


func _build() -> Control:
	view = MusicControls.new()
	view.player = player
	view.ui = ui
	view.minimum_size_changed.connect(func() -> void: _last_ver = -1)
	return view


func interactive() -> bool:
	return visible and target_opacity > 0.0


func _process(delta: float) -> void:
	var wanted: bool = player.playback != null and (player.is_image() or player.is_music_mode()) and not menu.visible
	if wanted != shown:
		shown = wanted
		view.seeking = false
		if shown:
			_last_ver = -1
			present(camera)
		else:
			dismiss()
			grab_controller = null
	view.grabbed = grab_controller != null
	super._process(delta)
	if not visible or target_opacity <= 0.0:
		return
	var prev_ver := view._layout_ver
	var prev_time := view._last_time_sec
	view.refresh()
	var menu_open: bool = view.scene_picker != null and view.scene_picker.menu.visible
	if menu_open or view._layout_ver != _last_ver or menu_open != _last_menu or view.collapsed != _last_collapsed:
		_last_ver = view._layout_ver
		_last_menu = menu_open
		_last_collapsed = view.collapsed
		var wanted_size := view.wanted_size() / texture_density
		if not wanted_size.is_equal_approx(panel_size):
			resize(wanted_size)
	var cur_alpha := view.fade_group.self_modulate.a
	var alpha_moving := not is_equal_approx(cur_alpha, _last_alpha)
	_last_alpha = cur_alpha
	var live_spectrum := Settings.music_visualizer and not player.paused and player.is_playing()
	var needs_continuous := live_spectrum or menu_open or view.seeking or view.adjusting_volume or grab_controller != null or alpha_moving or (viewport != null and viewport.gui_get_hovered_control() != null)
	if viewport != null:
		if needs_continuous:
			if viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
				viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		elif view._layout_ver != prev_ver or view._last_time_sec != prev_time:
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		elif viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if grab_controller != null:
		_follow_grab()


func place(target: Camera3D) -> void:
	if placed_by_user and anchor != null:
		var world := anchor.global_transform * placement
		global_transform = Transform3D(world.basis.orthonormalized().scaled(Vector3.ONE * Settings.ui_size), world.origin)
		return
	super.place(target)


func begin_grab(controller: XRController3D) -> void:
	grab_controller = controller
	var unscaled := Transform3D(global_basis.orthonormalized(), global_position)
	grab_offset = (controller.aim_transform() as Transform3D).affine_inverse() * unscaled


func end_grab() -> void:
	if grab_controller == null:
		return
	grab_controller = null
	if anchor != null:
		var unscaled := Transform3D(global_basis.orthonormalized(), global_position)
		placement = anchor.global_transform.affine_inverse() * unscaled
		placed_by_user = true


func reset_placement() -> void:
	placed_by_user = false
	if visible:
		place(camera)


func _follow_grab() -> void:
	var saved_scale := scale
	var target: Transform3D = grab_controller.aim_transform() * grab_offset
	global_position = target.origin
	var away := global_position - camera.global_position
	if away.length_squared() > 0.0001:
		var up := frame.z if absf(away.normalized().dot(frame.y)) > 0.99 else frame.y
		look_at(global_position + away, up)
	scale = saved_scale
