extends CanvasLayer

const MusicControls := preload("res://scripts/music_controls.gd")
const MARGIN := 20.0

var main: Node3D
var player: VPXPlayer:
	set(value):
		player = value
		root.player = value
var ui: Control:
	set(value):
		ui = value
		root.ui = value
var camera: Camera3D
var root: MusicControls


func _init() -> void:
	root = MusicControls.new()
	root.visible = false
	root.collapsed_changed.connect(_layout)


func _ready() -> void:
	layer = 12
	add_child(root)


func _process(_delta: float) -> void:
	var radial_open: bool = main != null and main.radial_menu != null and main.radial_menu.active
	var show_bar: bool = player != null and player.playback != null and (player.is_image() or player.is_music_mode()) and main != null and main.desktop_mode and not main.panel.visible and not radial_open and (main.desktop_view == null or (not main.desktop_view.mini_player.active and not main.desktop_view.mini_player.busy))
	root.visible = show_bar
	if not show_bar:
		root.seeking = false
		return
	root.refresh()
	_layout()
	if root.seeking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		root.seeking = false


func _layout() -> void:
	if main == null or main.desktop_view == null:
		return
	var window := get_viewport().get_visible_rect().size
	var scale: float = main.desktop_view.ui_scale(window)
	var margin := MARGIN * scale
	root.size = root.wanted_size()
	var top: float = main.desktop_view.title_bar_overlay_inset()
	var available_height := maxf(window.y - top - margin * 2.0, 1.0)
	root.scale = Vector2.ONE * maxf(0.001, minf(scale, minf((window.x - margin * 2.0) / root.size.x, available_height / root.size.y)))
	root.position = Vector2(margin, top + margin).round()
