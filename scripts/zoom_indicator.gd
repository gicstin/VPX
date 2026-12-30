extends FloatPanel

const SHOW_SECONDS := 1.4
const OPEN_QUIET_MSEC := 900
const WIDTH := 380.0
const HEIGHT := 96.0

var player: VPXPlayer
var camera: Camera3D
var screen: Node3D
var menu: Node3D
var value_label: Label
var bar: ProgressBar
var unity_mark: ColorRect
var remaining := 0.0
var opened_at := -OPEN_QUIET_MSEC
var _last_zoom_text := ""
var _last_bar_val := -999.0
var _last_bar_size := Vector2.ZERO


func _init() -> void:
	panel_size = Vector2(WIDTH, HEIGHT) / TEXTURE_DENSITY
	distance = 1.2
	drop = 0.2
	tilt = -10.0
	accepts_input = false


func _ready() -> void:
	super._ready()
	Settings.zoom_changed.connect(_on_zoom_changed)
	player.opened.connect(func(_path: String) -> void: opened_at = Time.get_ticks_msec())


func _build() -> Control:
	var root := PanelContainer.new()
	root.add_theme_stylebox_override("panel", VpxTheme.outlined(Color(VpxTheme.SURFACE_1, 0.94), VpxTheme.RIM_BORDER, 1, 20, 22, 12))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	root.add_child(rows)
	var header := HBoxContainer.new()
	rows.add_child(header)
	var title := Label.new()
	title.text = "Zoom"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", VpxTheme.MUTED)
	header.add_child(title)
	value_label = Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	VpxTheme.apply_tabular_numerals(value_label)
	header.add_child(value_label)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.min_value = log(Settings.ZOOM_MIN)
	bar.max_value = log(Settings.ZOOM_MAX)
	bar.step = 0.0
	bar.add_theme_stylebox_override("background", VpxTheme.flat(Color(1.0, 1.0, 1.0, 0.14), 4, 0, 0))
	bar.add_theme_stylebox_override("fill", VpxTheme.accent_flat(4, 0, 0))
	rows.add_child(bar)
	unity_mark = ColorRect.new()
	unity_mark.color = Color(VpxTheme.TEXT, 0.85)
	unity_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(unity_mark)
	return root


func _on_zoom_changed(_snap: bool) -> void:
	if Time.get_ticks_msec() - opened_at < OPEN_QUIET_MSEC or not player.has_picture() or (menu != null and menu.visible):
		return
	remaining = SHOW_SECONDS
	_refresh()
	present(camera)


func _process(delta: float) -> void:
	super._process(delta)
	if not visible:
		return
	remaining -= delta
	if remaining <= 0.0 and target_opacity > 0.0:
		dismiss()
	if target_opacity <= 0.0:
		return
	_refresh()


func _refresh() -> void:
	var zoom: float = screen.displayed_zoom if screen != null else Settings.picture_zoom
	var text := "%.0f%%" % (Settings.picture_zoom * 100.0)
	var bval := log(maxf(zoom, Settings.ZOOM_MIN))
	var changed := false
	if text != _last_zoom_text:
		_last_zoom_text = text
		value_label.text = text
		changed = true
	if absf(bval - _last_bar_val) > 0.0005:
		_last_bar_val = bval
		bar.value = bval
		changed = true
	if bar.size != _last_bar_size:
		_last_bar_size = bar.size
		var unity := (0.0 - bar.min_value) / (bar.max_value - bar.min_value)
		unity_mark.position = Vector2(bar.size.x * unity - 1.0, -4.0)
		unity_mark.size = Vector2(2.0, bar.size.y + 8.0)
		changed = true
	if changed:
		mark_dirty()
