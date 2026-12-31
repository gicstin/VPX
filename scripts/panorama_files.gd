extends RefCounted

const IMAGE_EXTENSIONS := ["jpg", "jpeg", "png", "webp", "jxl", "exr", "hdr"]
const _IMAGE_EXT_MAP := {"jpg": true, "jpeg": true, "png": true, "webp": true, "jxl": true, "exr": true, "hdr": true}
const HDR_EXTENSIONS := ["exr", "hdr"]
const CUBE_ORDER := ["right", "left", "up", "down", "front", "back"]
const FACE_NAMES := {
	"front": "front", "back": "back", "left": "left", "right": "right", "up": "up", "down": "down",
	"top": "up", "bottom": "down", "f": "front", "b": "back", "l": "left", "r": "right", "u": "up", "d": "down",
}
const _WORD_FACES := {
	"front": "front", "back": "back", "left": "left", "right": "right",
	"up": "up", "down": "down", "top": "up", "bottom": "down",
}
const _LETTER_FACES := {
	102: "front", 98: "back", 108: "left", 114: "right", 117: "up", 100: "down",
}
const _ALNUM := {
	48: true, 49: true, 50: true, 51: true, 52: true, 53: true, 54: true, 55: true, 56: true, 57: true,
	65: true, 66: true, 67: true, 68: true, 69: true, 70: true, 71: true, 72: true, 73: true, 74: true,
	75: true, 76: true, 77: true, 78: true, 79: true, 80: true, 81: true, 82: true, 83: true, 84: true,
	85: true, 86: true, 87: true, 88: true, 89: true, 90: true,
	97: true, 98: true, 99: true, 100: true, 101: true, 102: true, 103: true, 104: true, 105: true, 106: true,
	107: true, 108: true, 109: true, 110: true, 111: true, 112: true, 113: true, 114: true, 115: true, 116: true,
	117: true, 118: true, 119: true, 120: true, 121: true, 122: true,
}
const FACE_PATTERN := "(?i)^(?<prefix>.+?)[_\\-. ](?<face>front|back|left|right|up|down|top|bottom)(?<suffix>[_\\-. ][a-z0-9]{1,4})?$"
const LETTER_PATTERN := "(?i)^(?<prefix>.+)[_\\-](?<face>[fblrud])$"
const SEPARATORS := "_-. "
const EQUIRECT_ASPECT := 2.0
const ASPECT_TOLERANCE := 0.05

static var face_regex := RegEx.create_from_string(FACE_PATTERN)
static var letter_regex := RegEx.create_from_string(LETTER_PATTERN)


static func is_image(path: String) -> bool:
	return _IMAGE_EXT_MAP.has(path.get_extension().to_lower())


static func face_of(path: String) -> Dictionary:
	var slash := maxi(path.rfind("/"), path.rfind("\\"))
	var fname := path.substr(slash + 1) if slash >= 0 else path
	var dot := fname.rfind(".")
	var base := fname.substr(0, dot) if dot >= 0 else fname
	var n := base.length()
	if n < 3:
		return {}
	var last_sep := maxi(maxi(base.rfind("_"), base.rfind("-")), maxi(base.rfind("."), base.rfind(" ")))
	if last_sep < 1:
		return {}
	var tail_len := n - last_sep - 1
	if tail_len >= 1 and tail_len <= 4:
		var ok := _ALNUM.has(base.unicode_at(last_sep + 1))
		if ok and tail_len > 1:
			ok = _ALNUM.has(base.unicode_at(last_sep + 2))
		if ok and tail_len > 2:
			ok = _ALNUM.has(base.unicode_at(last_sep + 3))
		if ok and tail_len > 3:
			ok = _ALNUM.has(base.unicode_at(last_sep + 4))
		if ok:
			var from := last_sep - 1
			var prev_sep := maxi(maxi(base.rfind("_", from), base.rfind("-", from)), maxi(base.rfind(".", from), base.rfind(" ", from)))
			if prev_sep >= 1:
				var word_len := last_sep - prev_sep - 1
				if word_len >= 2 and word_len <= 6:
					var mapped: Variant = _WORD_FACES.get(base.substr(prev_sep + 1, word_len).to_lower())
					if mapped != null:
						return {
							"prefix": base.substr(0, prev_sep),
							"face": mapped,
							"suffix": base.substr(last_sep),
							"extension": fname.substr(dot + 1).to_lower() if dot >= 0 else "",
						}
	if tail_len >= 2 and tail_len <= 6:
		var mapped: Variant = _WORD_FACES.get(base.substr(last_sep + 1, tail_len).to_lower())
		if mapped != null:
			return {
				"prefix": base.substr(0, last_sep),
				"face": mapped,
				"suffix": "",
				"extension": fname.substr(dot + 1).to_lower() if dot >= 0 else "",
			}
	if tail_len == 1:
		var sep_code := base.unicode_at(last_sep)
		if sep_code == 95 or sep_code == 45:
			var ch := base.unicode_at(last_sep + 1)
			if ch >= 65 and ch <= 90:
				ch += 32
			var mapped: Variant = _LETTER_FACES.get(ch)
			if mapped != null:
				return {
					"prefix": base.substr(0, last_sep),
					"face": mapped,
					"suffix": "",
					"extension": fname.substr(dot + 1).to_lower() if dot >= 0 else "",
				}
	return {}


static func inspect_image(path: String) -> Dictionary:
	var directory := path.get_base_dir()
	var names := DirAccess.get_files_at(directory)
	var faces := _cube_faces_from(path, directory, names)
	if faces.size() == CUBE_ORDER.size():
		return {"faces": faces, "equirect": "", "size": Vector2i.ZERO}
	var equirect := _equirect_from(path, directory, names)
	var probe_target := equirect if not equirect.is_empty() else path
	return {"faces": faces, "equirect": equirect, "size": probe_size(probe_target)}


static func cube_faces(path: String) -> PackedStringArray:
	var directory := path.get_base_dir()
	return _cube_faces_from(path, directory, DirAccess.get_files_at(directory))


static func _cube_faces_from(path: String, directory: String, names: PackedStringArray) -> PackedStringArray:
	var own := face_of(path)
	var sets := _face_sets_from(Array(names))
	var key := ""
	if not own.is_empty():
		key = _set_key(own)
	else:
		var base := path.get_file().get_basename()
		var best := -1
		for candidate: String in sets:
			var prefix: String = sets[candidate]["prefix"]
			if _extends_prefix(base, prefix) and prefix.length() > best:
				best = prefix.length()
				key = candidate
	if not sets.has(key):
		return PackedStringArray()
	var faces: Dictionary = sets[key]["faces"]
	var ordered := PackedStringArray()
	for face in CUBE_ORDER:
		if not faces.has(face):
			return PackedStringArray()
		ordered.append(directory.path_join(faces[face]))
	return ordered


static func equirect_for(path: String) -> String:
	var directory := path.get_base_dir()
	return _equirect_from(path, directory, DirAccess.get_files_at(directory))


static func _equirect_from(path: String, directory: String, names: PackedStringArray) -> String:
	var own := face_of(path)
	if own.is_empty():
		return path
	var best := ""
	var best_size := -1
	for name in names:
		if not is_image(name) or not face_of(name).is_empty():
			continue
		if not _extends_prefix(name.get_basename(), own["prefix"]):
			continue
		var size := FileAccess.get_size(directory.path_join(name))
		if size > best_size:
			best_size = size
			best = directory.path_join(name)
	return best


static func visible_images(_directory: String, names: Array[String]) -> Array[String]:
	var sets := {}
	var plain_prefixes := {}
	var plain_names: Array[String] = []
	var faces := {}
	for name in names:
		if not is_image(name):
			plain_names.append(name)
			continue
		var face := face_of(name)
		if face.is_empty():
			plain_names.append(name)
		else:
			faces[name] = face["face"]
			var key := _set_key(face)
			if not sets.has(key):
				sets[key] = {"prefix": face["prefix"], "faces": {}, "names": []}
			sets[key]["faces"][face["face"]] = name
			sets[key]["names"].append(name)
	if sets.is_empty():
		return names.duplicate()
	for name in plain_names:
		if is_image(name) or face_of(name).is_empty():
			_add_prefixes(name.get_basename(), plain_prefixes)
	var hidden := {}
	for entry: Dictionary in sets.values():
		if entry["faces"].size() < CUBE_ORDER.size():
			continue
		var hide_front := plain_prefixes.has(entry["prefix"])
		for name: String in entry["names"]:
			if hide_front or faces[name] != "front":
				hidden[name] = true
	var shown: Array[String] = []
	for name in names:
		if not hidden.has(name):
			shown.append(name)
	return shown


static func _add_prefixes(base: String, prefixes: Dictionary) -> void:
	prefixes[base] = true
	for i in base.length():
		if SEPARATORS.contains(base[i]):
			prefixes[base.substr(0, i)] = true


static func is_equirect_size(size: Vector2i) -> bool:
	return size.y > 0 and absf(float(size.x) / float(size.y) - EQUIRECT_ASPECT) < ASPECT_TOLERANCE


static func probe_size(path: String) -> Vector2i:
	var info: Dictionary = VPXPanorama.probe(path)
	return Vector2i(int(info.get("width", 0)), int(info.get("height", 0)))


static func _face_sets(directory: String) -> Dictionary:
	return _face_sets_from(Array(DirAccess.get_files_at(directory)))


static func _face_sets_from(names: Array) -> Dictionary:
	var sets := {}
	for name: String in names:
		if not is_image(name):
			continue
		var face := face_of(name)
		if face.is_empty():
			continue
		var key := _set_key(face)
		if not sets.has(key):
			sets[key] = {"prefix": face["prefix"], "faces": {}}
		sets[key]["faces"][face["face"]] = name
	return sets


static func _set_key(face: Dictionary) -> String:
	return "%s|%s|%s" % [face["prefix"], face["suffix"].to_lower(), face["extension"]]


static func _extends_prefix(base: String, prefix: String) -> bool:
	if not base.begins_with(prefix):
		return false
	return base.length() == prefix.length() or SEPARATORS.contains(base[prefix.length()])
