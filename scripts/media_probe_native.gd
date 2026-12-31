extends RefCounted


static func available() -> bool:
	return ClassDB.class_exists(&"VPXMediaTools")


static func _has(method: StringName) -> bool:
	return ClassDB.class_exists(&"VPXMediaTools") and ClassDB.class_has_method(&"VPXMediaTools", method)


static func probe(path: String) -> Dictionary:
	if not _has(&"probe"):
		return {}
	var data: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"probe", path)
	return data if data is Dictionary else {}


static func parse_crop(filter: String) -> Rect2i:
	var idx := filter.find("crop=")
	if idx < 0:
		return Rect2i()
	var end := filter.find(",", idx)
	var body := filter.substr(idx + 5, end - idx - 5) if end >= 0 else filter.substr(idx + 5)
	var parts := body.split(":")
	if parts.size() < 4:
		return Rect2i()
	var w := parts[0].to_int()
	var h := parts[1].to_int()
	if w <= 0 or h <= 0:
		return Rect2i()
	return Rect2i(parts[2].to_int(), parts[3].to_int(), w, h)


static func parse_scale(filter: String, fallback: Vector2i) -> Vector2i:
	var idx := filter.find("scale=")
	if idx < 0:
		return fallback
	var end := filter.find(",", idx)
	var body := filter.substr(idx + 6, end - idx - 6) if end >= 0 else filter.substr(idx + 6)
	var parts := body.split(":")
	if parts.size() < 2:
		return fallback
	var w := parts[0].to_int()
	var h := parts[1].to_int()
	return Vector2i(w, h) if w > 0 and h > 0 else fallback


static func extract_frame(path: String, output: String, seek_sec: float, filter: String, fallback_dst: Vector2i, preserve_aspect: bool, pad_black: bool, audio_cover: bool, exact: bool, quality := 0.85) -> Image:
	if not _has(&"extract_frame"):
		return null
	var crop := parse_crop(filter)
	var dst := parse_scale(filter, fallback_dst)
	var img: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"extract_frame", path, output, seek_sec, crop, dst, preserve_aspect, pad_black, audio_cover, exact, quality)
	return img as Image if img is Image and not (img as Image).is_empty() else null


static func decode_image_buffer(bytes: PackedByteArray, max_dim := 0) -> Image:
	if not _has(&"decode_image_buffer"):
		return null
	var img: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"decode_image_buffer", bytes, max_dim)
	return img as Image if img is Image and not (img as Image).is_empty() else null


static func read_jxl_xmp(path: String) -> String:
	if not _has(&"read_jxl_xmp"):
		return ""
	var xml: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"read_jxl_xmp", path)
	return str(xml) if xml is String else ""


static func list_keyframes(path: String) -> PackedFloat64Array:
	if not _has(&"list_keyframes"):
		return PackedFloat64Array()
	var result: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"list_keyframes", path)
	return result if result is PackedFloat64Array else PackedFloat64Array()


static func scan_directory(path: String, recursive: bool, max_folders: int, max_depth: int, extensions: PackedStringArray) -> Dictionary:
	if not _has(&"scan_directory"):
		return {}
	var result: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"scan_directory", path, recursive, max_folders, max_depth, extensions)
	return result if result is Dictionary else {}


static func list_folder_flat(path: String, extensions: PackedStringArray, image_extensions: PackedStringArray) -> Dictionary:
	if not _has(&"list_folder_flat"):
		return {}
	var result: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"list_folder_flat", path, extensions, image_extensions)
	return result if result is Dictionary else {}


static func natural_sort(paths: PackedStringArray, keys: PackedFloat64Array, by_key: bool, by_file: bool) -> PackedStringArray:
	if not _has(&"natural_sort"):
		return PackedStringArray()
	var result: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"natural_sort", paths, keys, by_key, by_file)
	return result if result is PackedStringArray else PackedStringArray()


static func folder_cover_fast(path: String, extensions: PackedStringArray, image_extensions: PackedStringArray) -> Dictionary:
	if not _has(&"folder_cover_fast"):
		return {}
	var result: Variant = ClassDB.class_call_static(&"VPXMediaTools", &"folder_cover_fast", path, extensions, image_extensions)
	return result if result is Dictionary else {}


static func run_thumb_job(job: Dictionary, thumb_size: Vector2i) -> Dictionary:
	if not available():
		return {}
	var args: Array = job["args"]
	var output: String = job["output"]
	var is_audio := bool(job.get("audio_cover", false))
	var img := extract_frame(str(args[0]), output, float(args[2]), str(args[3]), thumb_size, is_audio, false, is_audio, false, 0.85)
	if job.has("hdr_source"):
		DirAccess.remove_absolute(str(args[0]))
	if img != null:
		return {"image": img}
	DirAccess.remove_absolute(output)
	return {"failed": true}
