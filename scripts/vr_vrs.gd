class_name VrVrs
extends RefCounted

const TEX_SIZE := 64
const INNER_RADIUS := 0.46
const MID_RADIUS := 0.72

static var _cached_texture: ImageTexture


static func radial_texture() -> ImageTexture:
	if _cached_texture != null:
		return _cached_texture
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SIZE * TEX_SIZE * 3)
	var off := 0
	for y in TEX_SIZE:
		var ny := ((float(y) + 0.5) / float(TEX_SIZE)) * 2.0 - 1.0
		for x in TEX_SIZE:
			var nx := ((float(x) + 0.5) / float(TEX_SIZE)) * 2.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var rate := 0 if r <= INNER_RADIUS else (85 if r <= MID_RADIUS else 170)
			bytes[off] = rate
			bytes[off + 1] = rate
			bytes[off + 2] = 0
			off += 3
	img.set_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, bytes)
	_cached_texture = ImageTexture.create_from_image(img)
	return _cached_texture


static func apply(vp: Viewport, xr_interface: XRInterface = null) -> void:
	if vp == null:
		return
	if vp.use_xr and xr_interface != null and xr_interface.has_method("is_foveation_supported") and bool(xr_interface.call("is_foveation_supported")):
		xr_interface.set("foveation_level", 2)
		xr_interface.set("foveation_dynamic", true)
		vp.vrs_mode = Viewport.VRS_XR
		return
	if vp.use_xr and not OS.has_environment("VPX_VRS_TEXTURE"):
		disable(vp)
		return
	vp.vrs_texture = radial_texture()
	vp.vrs_mode = Viewport.VRS_TEXTURE


static func disable(vp: Viewport) -> void:
	if vp == null:
		return
	vp.vrs_mode = Viewport.VRS_DISABLED
	vp.vrs_texture = null


static func preferred_refresh_rate(xr_interface: XRInterface, player: VPXPlayer, video_fps: float, tolerance: float) -> float:
	if not Settings.match_refresh_rate or not is_finite(video_fps) or video_fps < 1.0 or xr_interface == null or not xr_interface.has_method("get_available_display_refresh_rates"):
		return 0.0
	var current: float = xr_interface.get_display_refresh_rate()
	var tex := player.get_video_texture() if player != null else null
	var high_res := tex != null and tex.get_width() > 4096
	var rates: Array = Array(xr_interface.get_available_display_refresh_rates())
	var best := 0.0
	for rate in rates:
		var r := float(rate)
		if high_res and r > 95.0 and current > 0.0 and current <= 95.0:
			continue
		var ratio: float = r / video_fps
		if not is_finite(ratio) or absf(ratio - roundf(ratio)) > tolerance * ratio or ratio < 0.98:
			continue
		if best <= 0.0 or r < best:
			best = r
	if best <= 0.0:
		Log.info("no refresh rate in %s is a multiple of %.2f fps, keeping %.0f Hz" % [str(rates), video_fps, current])
	return best

