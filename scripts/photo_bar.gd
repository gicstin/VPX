extends CanvasLayer

const MARGIN := 20.0

var main: Node3D
var player: VPXPlayer:
	set(value):
		player = value
		if _root != null:
			_root.player = value
var ui: Control:
	set(value):
		ui = value
		if _root != null:
			_root.ui = value
var camera: Camera3D
var _root: Control
var root: Control:
	get:
		return _get_root()
var _last_window := Vector2.ZERO
var _last_top := -1.0
var _last_ver := -1
var _last_menu := false
var _last_collapsed := false


func _get_root() -> Control:
	if _root == null:
		_root = load("res://scripts/music_controls.gd").new()
		_root.visible = false
		_root.player = player
		_root.ui = ui
		_root.collapsed_changed.connect(_force_layout)
		_root.minimum_size_changed.connect(_force_layout)
		if is_inside_tree():
			add_child(_root)
	return _root


func _force_layout() -> void:
	_last_ver = -1
	_layout()


func _ready() -> void:
	layer = 12
	if _root != null and _root.get_parent() == null:
		add_child(_root)


func _process(_delta: float) -> void:
	if main == null or not main.desktop_mode:
		if _root != null:
			_root.visible = false
			_root.seeking = false
		return
	var rm: Node3D = main.get("_radial_menu")
	var radial_open: bool = rm != null and rm.active
	var show_bar: bool = player != null and player.playback != null and (player.is_image() or player.is_music_mode()) and not main.panel.visible and not radial_open and (main.desktop_view == null or not main.desktop_view.is_mini_active())
	if not show_bar:
		if _root != null:
			_root.visible = false
			_root.seeking = false
		return
	var r := _get_root()
	r.visible = true
	r.refresh()
	_layout()
	if r.seeking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		r.seeking = false


func _layout() -> void:
	if main == null or main.desktop_view == null or _root == null:
		return
	var window := get_viewport().get_visible_rect().size
	var top: float = main.desktop_view.title_bar_overlay_inset()
	var menu_open: bool = _root.scene_picker != null and _root.scene_picker.menu.visible
	var ver: int = _root._layout_ver
	if not menu_open and ver == _last_ver and menu_open == _last_menu and _root.collapsed == _last_collapsed and window.is_equal_approx(_last_window) and is_equal_approx(top, _last_top):
		return
	_last_window = window
	_last_top = top
	_last_ver = ver
	_last_menu = menu_open
	_last_collapsed = _root.collapsed
	var scale: float = main.desktop_view.ui_scale(window)
	var margin := MARGIN * scale
	_root.size = _root.wanted_size()
	var available_height := maxf(window.y - top - margin * 2.0, 1.0)
	_root.scale = Vector2.ONE * maxf(0.001, minf(scale, minf((window.x - margin * 2.0) / maxf(_root.size.x, 1.0), available_height / maxf(_root.size.y, 1.0))))
	_root.position = Vector2(margin, top + margin).round()
