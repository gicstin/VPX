class_name FileFormatScanner
extends RefCounted

const CACHE_PATH := "user://cache/content_formats.json"
const CACHE_VERSION := 1
const MAX_CACHE_ENTRIES := 4096
const FINGERPRINT_CHUNK := 65536
const SCAN_CHUNK := 131072
const MediaProbeNative := preload("res://scripts/media_probe_native.gd")
const INSTA360_MAGIC := "8db42d694ccc418790edff439fe026bf"
const STEREO_MODE_MAP := {
	"mono": [0, false],
	"left-right": [1, false],
	"left_right": [1, false],
	"right-left": [1, true],
	"right_left": [1, true],
	"top-bottom": [2, false],
	"top_bottom": [2, false],
	"bottom-top": [2, true],
	"bottom_top": [2, true],
}
const PROJECTION_MAP := {
	"equirectangular": 0,
	"cylindrical": 0,
	"cubemap": 1,
	"half_equirectangular": 3,
	"half-equirectangular": 3,
	"fisheye": 5,
}

static var _cache_mutex := Mutex.new()
static var _write_mutex := Mutex.new()
static var _loaded := false
static var _cache := {}


static func fingerprint(path: String) -> String:
	if path.is_empty() or path.contains("://"):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var file_size := file.get_length()
	if file_size <= 0:
		file.close()
		return ""
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		file.close()
		return ""
	var size_bytes := PackedByteArray()
	size_bytes.resize(8)
	size_bytes.encode_s64(0, file_size)
	ctx.update(size_bytes)
	var first_len := mini(FINGERPRINT_CHUNK, file_size)
	file.seek(0)
	ctx.update(file.get_buffer(first_len))
	var mid_off := maxi(0, (file_size / 2) - (FINGERPRINT_CHUNK / 2))
	var mid_len := mini(FINGERPRINT_CHUNK, file_size - mid_off)
	if mid_len > 0:
		file.seek(mid_off)
		ctx.update(file.get_buffer(mid_len))
	var tail_off := maxi(0, file_size - FINGERPRINT_CHUNK)
	var tail_len := mini(FINGERPRINT_CHUNK, file_size - tail_off)
	if tail_len > 0:
		file.seek(tail_off)
		ctx.update(file.get_buffer(tail_len))
	file.close()
	return ctx.finish().hex_encode()


static func _ensure_loaded_locked() -> void:
	if _loaded:
		return
	_loaded = true
	_cache = {}
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var text := FileAccess.get_file_as_string(CACHE_PATH)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and int(parsed.get("v", 0)) == CACHE_VERSION:
		var entries: Variant = parsed.get("entries", {})
		if entries is Dictionary:
			for k in entries:
				if entries[k] is Dictionary:
					_cache[k] = entries[k].duplicate(true)


static func get_cached(fp: String) -> Dictionary:
	if fp.is_empty():
		return {}
	_cache_mutex.lock()
	_ensure_loaded_locked()
	var raw: Variant = _cache.get(fp)
	var out := {}
	if raw is Dictionary and int(raw.get("v", 0)) == CACHE_VERSION:
		raw["t"] = Time.get_unix_time_from_system()
		out = {
			"projection": int(raw.get("projection", 0)),
			"stereo": int(raw.get("stereo", 0)),
			"swap_eyes": bool(raw.get("swap_eyes", false)),
			"fisheye_fov": float(raw.get("fisheye_fov", 180.0)),
			"equirect_fov": float(raw.get("equirect_fov", 180.0)),
			"alpha_mask": int(raw.get("alpha_mask", 0)),
			"confidence": float(raw.get("confidence", 0.0)),
			"reason": str(raw.get("reason", "Cached content analysis")),
		}
	_cache_mutex.unlock()
	return out


static func put_cached(fp: String, verdict: Dictionary) -> void:
	if fp.is_empty() or verdict.is_empty():
		return
	_cache_mutex.lock()
	_ensure_loaded_locked()
	_cache[fp] = {
		"v": CACHE_VERSION,
		"t": Time.get_unix_time_from_system(),
		"projection": int(verdict.get("projection", 0)),
		"stereo": int(verdict.get("stereo", 0)),
		"swap_eyes": bool(verdict.get("swap_eyes", false)),
		"fisheye_fov": float(verdict.get("fisheye_fov", 180.0)),
		"equirect_fov": float(verdict.get("equirect_fov", 180.0)),
		"alpha_mask": int(verdict.get("alpha_mask", 0)),
		"confidence": float(verdict.get("confidence", 0.0)),
		"reason": str(verdict.get("reason", "Picture geometry")),
	}
	_prune_locked()
	var snapshot := JSON.stringify({"v": CACHE_VERSION, "entries": _cache})
	_cache_mutex.unlock()
	_write_cache_atomic(snapshot)


static func erase_cached(fp: String) -> void:
	if fp.is_empty():
		return
	_cache_mutex.lock()
	_ensure_loaded_locked()
	var changed := _cache.erase(fp)
	var snapshot := JSON.stringify({"v": CACHE_VERSION, "entries": _cache}) if changed else ""
	_cache_mutex.unlock()
	if changed:
		_write_cache_atomic(snapshot)


static func clear_memory_cache() -> void:
	_cache_mutex.lock()
	_cache.clear()
	_loaded = true
	_cache_mutex.unlock()


static func _prune_locked() -> void:
	if _cache.size() <= MAX_CACHE_ENTRIES:
		return
	var keys: Array = _cache.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float(_cache[a].get("t", 0.0)) < float(_cache[b].get("t", 0.0)))
	var drop := _cache.size() - MAX_CACHE_ENTRIES
	for i in drop:
		_cache.erase(keys[i])


static func _write_cache_atomic(payload: String) -> void:
	_write_mutex.lock()
	var global_path := ProjectSettings.globalize_path(CACHE_PATH)
	DirAccess.make_dir_recursive_absolute(global_path.get_base_dir())
	var tmp_path := global_path + ".tmp.%d" % OS.get_thread_caller_id()
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file != null:
		file.store_string(payload)
		file.flush()
		file.close()
		if DirAccess.rename_absolute(tmp_path, global_path) != OK:
			DirAccess.remove_absolute(tmp_path)
	_write_mutex.unlock()


static func scan_file(path: String) -> Dictionary:
	if path.is_empty() or path.contains("://"):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var file_size := file.get_length()
	if file_size <= 0:
		file.close()
		return {}
	var head_buf: PackedByteArray
	var tail_buf: PackedByteArray
	if file_size <= SCAN_CHUNK * 2:
		file.seek(0)
		head_buf = file.get_buffer(file_size)
		tail_buf = PackedByteArray()
	else:
		file.seek(0)
		head_buf = file.get_buffer(SCAN_CHUNK)
		file.seek(file_size - SCAN_CHUNK)
		tail_buf = file.get_buffer(SCAN_CHUNK)
	file.close()
	var head_ascii := _bytes_to_ascii(head_buf)
	var tail_ascii := _bytes_to_ascii(tail_buf) if not tail_buf.is_empty() else ""
	var result := {}
	if path.get_extension().to_lower() == "jxl":
		var jxl_xml := MediaProbeNative.read_jxl_xmp(path)
		if not jxl_xml.is_empty():
			result = _parse_xmp_packets(jxl_xml)
	if result.is_empty():
		result = _parse_xmp_packets(head_ascii)
	if result.is_empty() and not tail_ascii.is_empty():
		result = _parse_xmp_packets(tail_ascii)
	if not result.has("spherical"):
		var vendor := _scan_vendor_signatures(head_ascii, tail_ascii, tail_buf if not tail_buf.is_empty() else head_buf)
		if not vendor.is_empty():
			result = vendor
	return result


static func _bytes_to_ascii(buf: PackedByteArray) -> String:
	var n := buf.size()
	if n == 0:
		return ""
	var out := PackedByteArray()
	out.resize(n)
	for i in n:
		var b := buf[i]
		out[i] = b if (b >= 32 and b <= 126) or b == 9 or b == 10 or b == 13 else 32
	return out.get_string_from_ascii()


static func _parse_xmp_packets(text: String) -> Dictionary:
	var lower := text.to_lower()
	for markers in [["<x:xmpmeta", "</x:xmpmeta>", 12], ["<rdf:rdf", "</rdf:rdf>", 10]]:
		var open_m: String = markers[0]
		var close_m: String = markers[1]
		var close_len: int = markers[2]
		var cursor := 0
		while cursor < lower.length():
			var start := lower.find(open_m, cursor)
			if start < 0:
				break
			var finish := lower.find(close_m, start)
			var end_pos := finish + close_len if finish >= 0 else mini(text.length(), start + 16384)
			var parsed := _parse_xmp_metadata(text.substr(start, end_pos - start))
			if not parsed.is_empty():
				return parsed
			cursor = end_pos if end_pos > start else start + open_m.length()
	return {}


static func _xmp_value(xmp: String, xmp_lower: String, tag: String) -> String:
	var tag_lower := tag.to_lower()
	var attr_key := tag_lower + "=\""
	var pos := xmp_lower.find(attr_key)
	if pos >= 0:
		var val_start := pos + attr_key.length()
		var val_end := xmp.find("\"", val_start)
		if val_end > val_start:
			return xmp.substr(val_start, val_end - val_start).strip_edges()
	var attr_sq := tag_lower + "='"
	pos = xmp_lower.find(attr_sq)
	if pos >= 0:
		var val_start := pos + attr_sq.length()
		var val_end := xmp.find("'", val_start)
		if val_end > val_start:
			return xmp.substr(val_start, val_end - val_start).strip_edges()
	var open_prefix := "<" + tag_lower
	var search_pos := 0
	while search_pos < xmp_lower.length():
		pos = xmp_lower.find(open_prefix, search_pos)
		if pos < 0:
			break
		var next_idx := pos + open_prefix.length()
		if next_idx < xmp_lower.length():
			var ch := xmp_lower[next_idx]
			if ch == ">" or ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
				var gt := xmp_lower.find(">", next_idx)
				if gt >= 0 and (gt == next_idx or xmp_lower[gt - 1] != "/"):
					var val_start := gt + 1
					var val_end := xmp_lower.find("</" + tag_lower + ">", val_start)
					if val_end > val_start:
						var inner := xmp.substr(val_start, val_end - val_start).strip_edges()
						if not inner.contains("<"):
							return inner
		search_pos = next_idx
	return ""


static func _parse_float(value: String, fallback := 0.0) -> float:
	if value.is_empty() or not value.is_valid_float():
		return fallback
	var v := value.to_float()
	return v if is_finite(v) else fallback


static func _parse_xmp_metadata(xmp: String) -> Dictionary:
	var lower := xmp.to_lower()
	var metadata := {}
	var gs_flag := _xmp_value(xmp, lower, "GSpherical:Spherical").to_lower()
	var gs_proj := _xmp_value(xmp, lower, "GSpherical:ProjectionType").to_lower()
	var gs_stereo := _xmp_value(xmp, lower, "GSpherical:StereoMode").to_lower()
	var gp_proj := _xmp_value(xmp, lower, "GPano:ProjectionType").to_lower()
	var gp_use := _xmp_value(xmp, lower, "GPano:UsePanoramaViewer").to_lower()
	if gs_flag == "false" or gp_use == "false":
		return {}
	var prefix := "GSpherical" if (gs_flag == "true" or not gs_proj.is_empty() or not gs_stereo.is_empty()) else "GPano"
	var proj_str := gs_proj if not gs_proj.is_empty() else gp_proj
	if prefix == "GPano" and proj_str.is_empty() and gp_use != "true":
		return {}
	var kind := int(PROJECTION_MAP.get(proj_str, -1))
	if kind < 0 and (gs_flag == "true" or gp_use == "true"):
		kind = 0
	if kind >= 0:
		var full_w := _parse_float(_xmp_value(xmp, lower, prefix + ":FullPanoWidthPixels"))
		var crop_w := _parse_float(_xmp_value(xmp, lower, prefix + ":CroppedAreaImageWidthPixels"))
		var full_h := _parse_float(_xmp_value(xmp, lower, prefix + ":FullPanoHeightPixels"))
		var crop_h := _parse_float(_xmp_value(xmp, lower, prefix + ":CroppedAreaImageHeightPixels"))
		var yaw := _parse_float(_xmp_value(xmp, lower, "GPano:PoseHeadingDegrees"))
		var pitch := _parse_float(_xmp_value(xmp, lower, "GPano:PosePitchDegrees"))
		var roll := _parse_float(_xmp_value(xmp, lower, "GPano:PoseRollDegrees"))
		var spherical := {"projection": kind, "yaw": yaw, "pitch": pitch, "roll": roll}
		if kind == 0 and full_w > 0.0 and crop_w > 0.0:
			var span := clampf(crop_w / full_w, 0.05, 1.0)
			if span < 0.92:
				var v_span := clampf(crop_h / full_h, 0.05, 1.0) if (full_h > 0.0 and crop_h > 0.0) else 1.0
				spherical["projection"] = 2
				spherical["bound_left"] = (1.0 - span) * 0.5
				spherical["bound_right"] = (1.0 - span) * 0.5
				spherical["bound_top"] = maxf(0.0, (1.0 - v_span) * 0.5)
				spherical["bound_bottom"] = maxf(0.0, (1.0 - v_span) * 0.5)
		metadata["spherical"] = spherical
		var has_gimage := not _xmp_value(xmp, lower, "GImage:Mime").is_empty() or lower.contains("gimage:data")
		if prefix == "GSpherical":
			metadata["source_hint"] = "GSpherical XMP"
		elif has_gimage:
			metadata["source_hint"] = "GPano XMP (VR180)"
		else:
			metadata["source_hint"] = "GPano XMP"
	if not gs_stereo.is_empty() and STEREO_MODE_MAP.has(gs_stereo):
		var st: Array = STEREO_MODE_MAP[gs_stereo]
		metadata["stereo3d"] = {"type": st[0], "inverted": st[1]}
		if not metadata.has("source_hint"):
			metadata["source_hint"] = "GSpherical XMP"
	return metadata


static func _scan_vendor_signatures(head_ascii: String, tail_ascii: String, tail_buf: PackedByteArray) -> Dictionary:
	var h_low := head_ascii.to_lower()
	var t_low := tail_ascii.to_lower()
	if h_low.contains("rf5.2mm") or h_low.contains("rf 5.2mm") or t_low.contains("rf5.2mm") or t_low.contains("rf 5.2mm"):
		return {
			"spherical": {"projection": 5},
			"stereo3d": {"type": 1, "inverted": false, "hfov": 190.0},
			"source_hint": "Canon RF5.2mm",
			"soft_fisheye": true,
		}
	var tail_size := tail_buf.size()
	if tail_size >= 16:
		var start := maxi(0, tail_size - 64)
		var magic_hex := tail_buf.slice(start, tail_size).hex_encode()
		if magic_hex.contains(INSTA360_MAGIC):
			return {
				"spherical": {"projection": 5},
				"source_hint": "Insta360",
			}
	return {}
