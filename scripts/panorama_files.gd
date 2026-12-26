extends RefCounted

const IMAGE_EXTENSIONS := ["jpg", "jpeg", "png", "webp", "exr", "hdr"]
const _IMAGE_EXT_MAP := {"jpg": true, "jpeg": true, "png": true, "webp": true, "exr": true, "hdr": true}
const HDR_EXTENSIONS := ["exr", "hdr"]
const CUBE_ORDER := ["right", "left", "up", "down", "front", "back"]
const FACE_NAMES := {
	"front": "front", "back": "back", "left": "left", "right": "right", "up": "up", "down": "down",
	"top": "up", "bottom": "down", "f": "front", "b": "back", "l": "left", "r": "right", "u": "up", "d": "down",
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
	var base := path.get_file().get_basename()
	var found := face_regex.search(base)
	var letter := found == null
	if letter:
		found = letter_regex.search(base)
	if found != null:
		return {
			"prefix": found.get_string(1),
			"face": FACE_NAMES[found.get_string(2).to_lower()],
			"suffix": "" if letter else found.get_string(3),
			"extension": path.get_extension().to_lower(),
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
