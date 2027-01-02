extends RefCounted

const FormatDetector := preload("res://scripts/format_detector.gd")
const IMAGE_EXTENSIONS := ["jpg", "jpeg", "png", "webp", "jxl", "exr", "hdr"]


static func format_name(projection: int, stereo: int, fov := 180.0, alpha := 0) -> String:
	var stereo_name := "" if stereo == Settings.Stereo.MONO else (" SBS" if stereo == Settings.Stereo.SIDE_BY_SIDE else " OU")
	var base := ""
	match projection:
		Settings.ProjectionMode.EQUIRECT_360:
			base = "360°" + stereo_name
		Settings.ProjectionMode.EAC:
			base = "360° EAC" + stereo_name
		Settings.ProjectionMode.CUBEMAP:
			base = "360° cube" + stereo_name
		Settings.ProjectionMode.EQUIRECT_180:
			base = "180°" + stereo_name
		Settings.ProjectionMode.FISHEYE:
			if is_finite(fov) and fov > 0.0 and not is_equal_approx(fov, 180.0):
				base = ("Fisheye %d°" % int(round(fov))) + stereo_name
			else:
				base = "Fisheye" + stereo_name
		_:
			base = "3D" + stereo_name if stereo != Settings.Stereo.MONO else "2D"
	if alpha != Settings.AlphaMask.NONE:
		base += " α"
	return base


static func _projection_only_name(projection: int, fov := 180.0) -> String:
	match projection:
		Settings.ProjectionMode.EQUIRECT_360:
			return "360°"
		Settings.ProjectionMode.EAC:
			return "360° EAC"
		Settings.ProjectionMode.CUBEMAP:
			return "360° cube"
		Settings.ProjectionMode.EQUIRECT_180:
			return "180°"
		Settings.ProjectionMode.FISHEYE:
			if is_finite(fov) and fov > 0.0 and not is_equal_approx(fov, 180.0):
				return "Fisheye %d°" % int(round(fov))
			return "Fisheye"
		_:
			return "2D"


static func _merged_tags(path: String, title: String) -> Dictionary:
	var tags := FormatDetector.tags_from_name(path)
	if not title.is_empty():
		tags = tags.duplicate()
		var title_tags := FormatDetector.tags_from_name(title)
		for field in ["projection", "stereo"]:
			if title_tags[field] >= 0:
				tags[field] = title_tags[field]
				tags[field + "_conflict"] = false
		if title_tags["fov"] > 0.0:
			tags["fov"] = title_tags["fov"]
		if title_tags["stereo"] >= 0:
			tags["swap"] = title_tags["swap"]
			tags["half"] = title_tags["half"]
		tags["alpha"] = tags["alpha"] or title_tags["alpha"]
		tags["wants_3d"] = tags["wants_3d"] or title_tags["wants_3d"]
	return tags


static func _collect_tag_chips(text: String, out: Array[String], seen: Dictionary) -> void:
	var clean := text.replace("\\", "/")
	if clean.contains("://"):
		clean = clean.get_slice("?", 0).get_slice("#", 0)
	var file_name := clean.get_file()
	if "%" in file_name:
		file_name = file_name.uri_decode()
	var upper := file_name.to_upper()
	var dot := upper.rfind(".")
	if dot > 0 and FormatDetector.MEDIA_EXTENSIONS_UPPER.has(upper.substr(dot + 1)):
		upper = upper.substr(0, dot)
	if upper.contains("SIDE") or upper.contains("OVER") or upper.contains("TOP") or upper.contains("HALF") or upper.contains("FULL"):
		for found in FormatDetector.phrase_regex.search_all(upper):
			var phrase := found.get_string()
			var repl := "OVERUNDER"
			if phrase.begins_with("SIDE"):
				repl = "SIDEBYSIDE"
			elif phrase.ends_with("SBS"):
				repl = "HSBS" if phrase.begins_with("HALF") else "FSBS"
			elif phrase.begins_with("HALF"):
				repl = "HOU"
			upper = upper.replace(phrase, repl)
	var matches := FormatDetector.token_regex.search_all(upper)
	for m in matches:
		var token := m.get_string()
		var matched := not FormatDetector._compound_cube_projection(token).is_empty()
		if not matched and token.length() >= 3:
			var body := token.substr(2) if token.begins_with("VR") else token
			if body.begins_with("180") or body.begins_with("360"):
				var suf := body.substr(3)
				if FormatDetector.COMPOUND_SUFFIXES.has(suf):
					matched = true
		if not matched:
			if FormatDetector.STEREO_TAGS.has(token) or FormatDetector.CUBE_TAGS.has(token) or FormatDetector.LENS_TAGS.has(token):
				matched = true
			elif token in ["FLAT", "RECTILINEAR", "EQUIRECT", "EQUIRECTANGULAR", "ALPHA", "3D"]:
				matched = true
			elif token.length() == 10 and token.begins_with("FISHEYE") and token.substr(7).is_valid_int():
				var deg := token.substr(7).to_int()
				matched = deg >= 90 and deg <= 270
		if matched and not seen.has(token):
			seen[token] = true
			out.append(token)


static func _filename_summary(tags: Dictionary) -> String:
	if tags["projection_conflict"] or tags["stereo_conflict"]:
		return "Conflicting tags"
	var proj := int(tags["projection"])
	var stereo := int(tags["stereo"])
	var fov := float(tags["fov"])
	if proj < 0 and stereo < 0:
		if tags["wants_3d"]:
			return "3D tag only"
		return "No format tags"
	if proj < 0:
		if stereo == Settings.Stereo.SIDE_BY_SIDE:
			return "SBS tag only"
		if stereo == Settings.Stereo.OVER_UNDER:
			return "OU tag only"
		return "Mono tag only"
	if stereo < 0:
		return "%s (stereo untagged)" % _projection_only_name(proj, fov)
	return format_name(proj, stereo, fov, Settings.AlphaMask.PACKED_CORNERS if tags["alpha"] else Settings.AlphaMask.NONE)


static func inspect(
	path: String,
	aspect: float,
	metadata := {},
	title := "",
	alpha_probe := 0,
	saved_format: Variant = null,
	active_proj := -1,
	active_stereo := -1,
	active_alpha := -1,
	active_fov := 180.0,
	image_mode := false,
	cube_image := false,
	audio_only := false,
	active_swap := -1,
	active_equirect_fov := -1.0,
	content_probe: Dictionary = {}
) -> Dictionary:
	var tags := _merged_tags(path, title)
	var tag_chips: Array[String] = []
	var seen := {}
	_collect_tag_chips(path, tag_chips, seen)
	if not title.is_empty():
		_collect_tag_chips(title, tag_chips, seen)
	var filename_label := _filename_summary(tags)
	var effective_meta := {} if image_mode else metadata
	var safe_probe := alpha_probe if alpha_probe in [Settings.AlphaMask.NONE, Settings.AlphaMask.PACKED_CORNERS, Settings.AlphaMask.STACKED_BELOW] else Settings.AlphaMask.NONE
	var det_proj := Settings.ProjectionMode.FLAT
	var det_stereo := Settings.Stereo.MONO
	var det_alpha := Settings.AlphaMask.NONE
	var det_fov := 180.0
	var det_eq_fov := 180.0
	var det_swap := false
	var det_reason := "Default (2D)"
	if audio_only and not image_mode:
		det_reason = "Audio only"
	elif cube_image:
		det_proj = Settings.ProjectionMode.EQUIRECT_360
		det_reason = "Cubemap image"
	elif not content_probe.is_empty():
		det_proj = int(content_probe.get("projection", Settings.ProjectionMode.FLAT))
		det_stereo = int(content_probe.get("stereo", Settings.Stereo.MONO))
		det_alpha = Settings.AlphaMask.NONE if image_mode else int(content_probe.get("alpha_mask", Settings.AlphaMask.NONE))
		if det_alpha not in [Settings.AlphaMask.NONE, Settings.AlphaMask.PACKED_CORNERS, Settings.AlphaMask.STACKED_BELOW]:
			det_alpha = Settings.AlphaMask.NONE
		var cp_fov := float(content_probe.get("fisheye_fov", 180.0))
		det_fov = cp_fov if cp_fov > 0.0 else 180.0
		var cp_eq := float(content_probe.get("equirect_fov", 180.0))
		det_eq_fov = cp_eq if cp_eq > 0.0 else 180.0
		det_swap = bool(content_probe.get("swap_eyes", false)) if det_stereo != Settings.Stereo.MONO else false
		det_reason = str(content_probe.get("reason", "Picture geometry"))
	else:
		var guess := FormatDetector.guess_format(path, aspect, effective_meta, title)
		det_alpha = Settings.AlphaMask.NONE if image_mode else (Settings.AlphaMask.PACKED_CORNERS if guess["alpha"] else safe_probe)
		var reguessed := false
		var packed_fallback := false
		if det_alpha == Settings.AlphaMask.STACKED_BELOW:
			guess = FormatDetector.guess_format(path, aspect * 2.0, effective_meta, title)
			reguessed = true
		elif det_alpha == Settings.AlphaMask.PACKED_CORNERS and not guess["tagged"]:
			guess["projection"] = Settings.ProjectionMode.FISHEYE
			guess["stereo"] = Settings.Stereo.SIDE_BY_SIDE
			packed_fallback = true
		det_proj = int(guess["projection"])
		det_stereo = int(guess["stereo"])
		det_fov = float(guess["fov"]) if float(guess["fov"]) > 0.0 else 180.0
		det_eq_fov = float(guess["equirect_fov"]) if float(guess["equirect_fov"]) > 0.0 else 180.0
		det_swap = bool(guess["swap"])
		det_reason = _detect_reason(path, aspect, effective_meta, tags, guess, det_proj, det_stereo, det_alpha, reguessed, packed_fallback)
	var det_label := format_name(det_proj, det_stereo, det_fov, det_alpha)
	var saved_dict: Dictionary = saved_format if saved_format is Dictionary else {}
	var has_saved := not saved_dict.is_empty()
	var saved_alpha := int(saved_dict.get("alpha_mask", Settings.AlphaMask.NONE)) if has_saved else -1
	var cur_proj := active_proj if active_proj >= 0 else (int(saved_dict.get("projection", det_proj)) if has_saved else det_proj)
	var cur_stereo := active_stereo if active_stereo >= 0 else (int(saved_dict.get("stereo", det_stereo)) if has_saved else det_stereo)
	var cur_alpha := active_alpha if active_alpha >= 0 else (saved_alpha if has_saved else det_alpha)
	var cur_fov := active_fov if active_fov > 0.0 else (float(saved_dict.get("fisheye_fov", det_fov)) if has_saved else det_fov)
	var cur_swap := (active_swap != 0) if active_swap >= 0 else (bool(saved_dict.get("swap_eyes", det_swap)) if has_saved else det_swap)
	var cur_eq_fov := active_equirect_fov if active_equirect_fov > 0.0 else (float(saved_dict.get("equirect_fov", det_eq_fov)) if has_saved else det_eq_fov)
	var active_label := format_name(cur_proj, cur_stereo, cur_fov, cur_alpha)
	var swap_ok := cur_stereo == Settings.Stereo.MONO or cur_swap == det_swap
	var eq_ok := cur_proj != Settings.ProjectionMode.EQUIRECT_180 or is_equal_approx(cur_eq_fov, det_eq_fov)
	var matches := cur_proj == det_proj and cur_stereo == det_stereo and cur_alpha == det_alpha and (cur_proj != Settings.ProjectionMode.FISHEYE or is_equal_approx(cur_fov, det_fov)) and swap_ok and eq_ok
	var matches_saved := false
	if has_saved:
		var saved_proj := int(saved_dict.get("projection", det_proj))
		var saved_stereo := int(saved_dict.get("stereo", det_stereo))
		var saved_fov := float(saved_dict.get("fisheye_fov", det_fov))
		var saved_swap := bool(saved_dict.get("swap_eyes", det_swap))
		var saved_eq_fov := float(saved_dict.get("equirect_fov", det_eq_fov))
		matches_saved = cur_proj == saved_proj and cur_stereo == saved_stereo and cur_alpha == saved_alpha and (cur_proj != Settings.ProjectionMode.FISHEYE or is_equal_approx(cur_fov, saved_fov)) and (cur_stereo == Settings.Stereo.MONO or cur_swap == saved_swap) and (cur_proj != Settings.ProjectionMode.EQUIRECT_180 or is_equal_approx(cur_eq_fov, saved_eq_fov))
	var status_kind := "match"
	var status_text := "Matches detected"
	if not matches:
		if matches_saved:
			status_kind = "saved_override"
			status_text = "Saved override"
		else:
			status_kind = "manual_override"
			status_text = "Manual override"
	return {
		"filename_label": filename_label,
		"filename_tags": tag_chips,
		"filename_conflict": bool(tags["projection_conflict"] or tags["stereo_conflict"]),
		"detected_proj": det_proj,
		"detected_stereo": det_stereo,
		"detected_alpha": det_alpha,
		"detected_fov": det_fov,
		"detected_equirect_fov": det_eq_fov,
		"detected_swap": det_swap,
		"detected_label": det_label,
		"detected_reason": det_reason,
		"active_proj": cur_proj,
		"active_stereo": cur_stereo,
		"active_alpha": cur_alpha,
		"active_fov": cur_fov,
		"active_swap": cur_swap,
		"active_equirect_fov": cur_eq_fov,
		"active_label": active_label,
		"status_kind": status_kind,
		"status_text": status_text,
		"differs": not matches,
		"has_saved_override": has_saved,
		"saved_alpha": saved_alpha,
	}


static func _detect_reason(
	path: String,
	aspect: float,
	metadata: Dictionary,
	tags: Dictionary,
	guess: Dictionary,
	det_proj: int,
	det_stereo: int,
	det_alpha: int,
	reguessed: bool,
	packed_fallback: bool
) -> String:
	if packed_fallback:
		return "Alpha mask detected"
	if not metadata.is_empty():
		var meta_fmt := FormatDetector.format_from_metadata(metadata)
		if meta_fmt["projection"] >= 0 or meta_fmt["stereo"] >= 0:
			return "Embedded metadata"
	var has_name_proj := int(tags["projection"]) >= 0
	var has_name_stereo := int(tags["stereo"]) >= 0
	var eff_aspect := aspect * 2.0 if reguessed else aspect
	if has_name_proj and has_name_stereo:
		return "Filename tags"
	if has_name_proj or has_name_stereo:
		var aspect_used := reguessed or (not has_name_proj and det_proj != Settings.ProjectionMode.FLAT) or (not has_name_stereo and det_stereo != Settings.Stereo.MONO)
		return "Filename + aspect ratio" if aspect_used and not (tags["projection_conflict"] or tags["stereo_conflict"]) else "Filename tags"
	var is_img := path.get_extension().to_lower() in IMAGE_EXTENSIONS
	if is_img and is_finite(eff_aspect) and absf(eff_aspect - 2.0) < 0.05 and det_proj == Settings.ProjectionMode.EQUIRECT_360:
		return "2:1 panorama aspect"
	if det_alpha != Settings.AlphaMask.NONE and not guess["tagged"]:
		return "Alpha mask detected"
	return "Default (2D)"
