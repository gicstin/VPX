class_name ScreenFrameBinder
extends RefCounted

const PLANE_COUNT := 4
const PLANE_PARAMS := [&"plane_y", &"plane_c", &"plane_c2", &"plane_a"]
const FMT_RGBA8 := 0
const FMT_YUV420P := 1
const FMT_YUVA420P := 2
const FMT_NV12 := 3
const FMT_P016 := 4
const FMT_YUV420P16 := 5
const SPC_BT709 := 1
const SPC_BT470BG := 5
const SPC_SMPTE170M := 6
const SPC_SMPTE240M := 7
const SPC_BT2020_NCL := 9
const SPC_BT2020_CL := 10
const RANGE_JPEG := 2
const TRC_PQ := 16
const TRC_HLG := 18
const PRI_BT2020 := 9
const CHROMA_CENTER := 2
const CHROMA_TOPLEFT := 3
const CHROMA_TOP := 4
const CHROMA_BOTTOMLEFT := 5
const CHROMA_BOTTOM := 6

var bound_set := 0
var has_alpha := false
var _fmt_gen := 0
var _target_fmt_gen := {}
var _rgb := false
var _semi := false
var _chroma_alpha := false
var _scale := 1.0
var _spc := -1
var _trc := -1
var _pri := -1
var _rng := -1
var _cloc := -1
var _w := -1
var _h := -1
var _fmt := -1
var _info := {}
var _info_serial := -1
var _has_mips := false


func reset(targets: Array) -> void:
	bound_set = 0
	has_alpha = false
	_w = -1
	_fmt = -1
	_info_serial = -1
	_fmt_gen += 1
	_target_fmt_gen.clear()
	for target: ShaderMaterial in targets:
		if target != null:
			for plane in PLANE_COUNT:
				target.set_shader_parameter(PLANE_PARAMS[plane], null)


func invalidate(target: ShaderMaterial) -> void:
	if target != null:
		_target_fmt_gen.erase(target.get_instance_id())


func bind_target(target: ShaderMaterial, playback: FFmpegVideoStreamPlayback, current: int, rgb: bool, picture: Texture2D) -> void:
	var target_id := target.get_instance_id()
	var need_fmt: bool = int(_target_fmt_gen.get(target_id, -1)) != _fmt_gen
	if rgb:
		target.set_shader_parameter("plane_y", picture)
		if need_fmt:
			target.set_shader_parameter("plane_c", null)
			target.set_shader_parameter("plane_c2", null)
			target.set_shader_parameter("plane_a", null)
			target.set_shader_parameter("packed_rgb", true)
			target.set_shader_parameter("has_alpha", has_alpha)
			target.set_shader_parameter("has_mipmaps", false)
			target.set_shader_parameter("chroma_offset", Vector2.ZERO)
			target.set_shader_parameter("sample_scale", 1.0)
			target.set_shader_parameter("full_range", true)
			target.set_shader_parameter("transfer_function", 0)
			target.set_shader_parameter("wide_gamut", false)
			_target_fmt_gen[target_id] = _fmt_gen
		return
	target.set_shader_parameter("plane_y", playback.get_plane_texture(0, current))
	target.set_shader_parameter("plane_c", picture)
	if need_fmt:
		target.set_shader_parameter("plane_c2", null if _semi else playback.get_plane_texture(2, current))
		target.set_shader_parameter("plane_a", playback.get_plane_texture(3, current))
		target.set_shader_parameter("packed_rgb", false)
		target.set_shader_parameter("has_mipmaps", _has_mips)
		apply_format(target, _info, _chroma_alpha)
		_target_fmt_gen[target_id] = _fmt_gen
	else:
		if not _semi:
			target.set_shader_parameter("plane_c2", playback.get_plane_texture(2, current))
		if has_alpha:
			target.set_shader_parameter("plane_a", playback.get_plane_texture(3, current))


func bind_material_now(target: ShaderMaterial, player: VPXPlayer, playback: FFmpegVideoStreamPlayback) -> bool:
	if target == null or playback == null:
		return false
	var picture: Texture2D = player.get_video_texture() if _rgb else playback.get_plane_texture(1, bound_set)
	if picture == null:
		return false
	bind_target(target, playback, bound_set, _rgb, picture)
	return true


func _needs_frame_info(same_playback: bool, serial: int, has_mips: bool, cur_fmt: int, hw_flipped := false, scale_changed := false) -> bool:
	return not same_playback or _info.is_empty() or _info_serial < 0 or serial <= 2 or (serial >> 6) != (_info_serial >> 6) or has_mips != _has_mips or cur_fmt != _fmt or hw_flipped or scale_changed


func _sync_player_decode(player: VPXPlayer, info: Dictionary, same_playback: bool) -> bool:
	var next_hw := bool(info.get("hardware", false))
	var flipped := same_playback and next_hw != player.hardware_decoding
	player.frame_info = info
	player.hardware_decoding = next_hw
	if flipped:
		Log.info("decode switched to %s (%s)" % ["hw" if next_hw else "sw", player.pixel_format_name()])
	return flipped


func bind_frame(playback: FFmpegVideoStreamPlayback, prev_playback: FFmpegVideoStreamPlayback, current: int, player: VPXPlayer, material: ShaderMaterial, _probe_mat: ShaderMaterial, glow_materials: Array[ShaderMaterial], glow_owners: Dictionary) -> bool:
	var has_mips := Settings.playback_priority == Settings.PlaybackPriority.SHARP
	var fstate: Dictionary = playback.get_frame_state()
	var serial: int = int(fstate.get("serial", playback.get_frame_serial()))
	var cur_fmt: int = int(fstate.get("format", -1))
	var state_set: int = int(fstate.get("set", current))
	var same_playback := playback == prev_playback
	var hw_flipped := same_playback and fstate.has("hardware") and bool(fstate["hardware"]) != player.hardware_decoding
	var scale_changed := same_playback and fstate.has("sample_scale") and not is_equal_approx(float(fstate["sample_scale"]), _scale)
	var need_info := _needs_frame_info(same_playback, serial, has_mips, cur_fmt, hw_flipped, scale_changed)
	var info: Dictionary = playback.get_frame_info() if need_info else _info
	if need_info and fstate.has("format"):
		var sfmt := int(fstate["format"])
		info["format"] = sfmt
		info["semiplanar"] = bool(fstate["semiplanar"]) if fstate.has("semiplanar") else is_semiplanar_format(sfmt)
		info["has_alpha"] = bool(fstate["has_alpha"]) if fstate.has("has_alpha") else (sfmt == FMT_YUVA420P)
		if fstate.has("sample_scale"):
			info["sample_scale"] = float(fstate["sample_scale"])
		if fstate.has("bytes_per_sample"):
			info["bytes_per_sample"] = int(fstate["bytes_per_sample"])
		if fstate.has("hardware"):
			info["hardware"] = bool(fstate["hardware"])
	var rgb := int(info.get("format", -1)) == FMT_RGBA8
	var chroma := playback.get_plane_texture(1, state_set)
	var picture: Texture2D = player.get_video_texture() if rgb else chroma
	if picture == null:
		return false
	var alpha_changed := false
	if need_info:
		_info_serial = serial
		_fmt = int(info.get("format", cur_fmt))
		_sync_player_decode(player, info, same_playback)
		var semi := bool(info.get("semiplanar", false))
		var next_alpha := bool(info.get("has_alpha", false))
		var scale := float(info.get("sample_scale", 1.0))
		var spc := int(info.get("color_space", 2))
		var trc := int(info.get("color_transfer", 2))
		var pri := int(info.get("color_primaries", 2))
		var rng := int(info.get("color_range", 0))
		var cloc := int(info.get("chroma_location", 0))
		var w := int(info.get("width", 0))
		var h := int(info.get("height", 0))
		if not same_playback or rgb != _rgb or semi != _semi or next_alpha != has_alpha or scale != _scale or spc != _spc or trc != _trc or pri != _pri or rng != _rng or cloc != _cloc or w != _w or h != _h or has_mips != _has_mips:
			alpha_changed = next_alpha != has_alpha
			_rgb = rgb
			_semi = semi
			has_alpha = next_alpha
			_scale = scale
			_spc = spc
			_trc = trc
			_pri = pri
			_rng = rng
			_cloc = cloc
			_w = w
			_h = h
			_has_mips = has_mips
			_chroma_alpha = false if rgb else RenderingServer.texture_get_format(chroma.get_rid()) == Image.FORMAT_LA8
			_info = info
			_fmt_gen += 1
	bound_set = state_set
	bind_target(material, playback, state_set, rgb, picture)
	for gmat in glow_materials:
		var owner: Variant = glow_owners.get(gmat, null)
		if owner == null or (owner is Node and is_instance_valid(owner) and bool(owner.get("visible"))):
			bind_target(gmat, playback, state_set, rgb, picture)
	return alpha_changed


static func is_semiplanar_format(fmt: int) -> bool:
	return fmt == FMT_NV12 or fmt == FMT_P016


static func apply_format(target: ShaderMaterial, info: Dictionary, chroma_in_alpha: bool) -> void:
	var height := int(info.get("height", 0))
	var space := int(info.get("color_space", 2))
	var transfer := int(info.get("color_transfer", 2))
	var primaries := int(info.get("color_primaries", 2))
	var hdr := transfer == TRC_PQ or transfer == TRC_HLG
	var matrix := 1
	match space:
		SPC_BT470BG, SPC_SMPTE170M, SPC_SMPTE240M:
			matrix = 0
		SPC_BT2020_NCL, SPC_BT2020_CL:
			matrix = 2
		SPC_BT709:
			matrix = 1
		_:
			matrix = 2 if hdr else (1 if height >= 720 else 0)
	var transfer_function := 0
	if transfer == TRC_PQ:
		transfer_function = 1
	elif transfer == TRC_HLG:
		transfer_function = 2
	var scale := float(info.get("sample_scale", 1.0))
	var y_off := 16.0 / 255.0
	var c_off := 128.0 / 255.0
	var y_sc := 255.0 / 219.0
	var c_sc := 255.0 / 224.0
	if absf(scale - 16.00366) < 0.1 or (scale > 1.0001 and scale < 1.0005):
		y_off = 256.0 / 4095.0
		c_off = 2048.0 / 4095.0
		y_sc = 4095.0 / 3504.0
		c_sc = 4095.0 / 3584.0
	elif scale > 1.0005:
		y_off = 64.0 / 1023.0
		c_off = 512.0 / 1023.0
		y_sc = 1023.0 / 876.0
		c_sc = 1023.0 / 896.0
	target.set_shader_parameter("semiplanar", bool(info.get("semiplanar", false)))
	target.set_shader_parameter("chroma_in_alpha", chroma_in_alpha)
	target.set_shader_parameter("has_alpha", bool(info.get("has_alpha", false)))
	target.set_shader_parameter("sample_scale", scale)
	target.set_shader_parameter("y_offset", y_off)
	target.set_shader_parameter("c_offset", c_off)
	target.set_shader_parameter("yuv_scale", Vector2(y_sc, c_sc))
	target.set_shader_parameter("color_matrix", matrix)
	target.set_shader_parameter("full_range", int(info.get("color_range", 0)) == RANGE_JPEG)
	target.set_shader_parameter("transfer_function", transfer_function)
	target.set_shader_parameter("wide_gamut", primaries == PRI_BT2020 or hdr)
	target.set_shader_parameter("chroma_offset", chroma_offset(info))


static func chroma_offset(info: Dictionary) -> Vector2:
	var width := maxi(int(info.get("width", 2)), 2)
	var height := maxi(int(info.get("height", 2)), 2)
	var chroma := Vector2(0.25 / float((width + 1) / 2), 0.25 / float((height + 1) / 2))
	match int(info.get("chroma_location", 0)):
		CHROMA_CENTER:
			return Vector2.ZERO
		CHROMA_TOPLEFT:
			return chroma
		CHROMA_TOP:
			return Vector2(0.0, chroma.y)
		CHROMA_BOTTOMLEFT:
			return Vector2(chroma.x, -chroma.y)
		CHROMA_BOTTOM:
			return Vector2(0.0, -chroma.y)
		_:
			return Vector2(chroma.x, 0.0)
