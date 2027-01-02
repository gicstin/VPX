class_name ContentFormatProbe
extends Node

signal detected(mode: int)
signal content_detected(serial: int, path: String, verdict: Dictionary)

const FileFormatScanner := preload("res://scripts/file_format_scanner.gd")
const FormatDetector := preload("res://scripts/format_detector.gd")
const MediaProbeNative := preload("res://scripts/media_probe_native.gd")
const ContentFormatStereo := preload("res://scripts/content_format_stereo.gd")
const ContentFormatProjection := preload("res://scripts/content_format_projection.gd")
const ContentFormatFusion := preload("res://scripts/content_format_fusion.gd")

const MAX_DIM := 192
const KEYFRAME_FRACS := [0.12, 0.35, 0.62, 0.82]
const SHORT_TIMES := [0.0, 0.5, 1.5]
const FIRST_DELAY := 0.05
const RETRY_DELAYS := [0.35, 1.0, 2.5, 4.0, 6.0]
const MAX_LIVE_FRAMES := 6
const SDR_IMAGE_EXTS := {"jpg": true, "jpeg": true, "png": true, "webp": true, "jxl": true}

var player: VPXPlayer
var material := ShaderMaterial.new()
var viewport: SubViewport
var _worker_task := -1
var _retired_tasks: Array[int] = []
var _cancel_ref := [false]
var _worker_started := false
var _worker_done := false
var _live_enabled := false
var _live_busy := false
var _live_done := false
var _live_elapsed := 0.0
var _live_next := FIRST_DELAY
var _live_attempts := 0
var _live_results: Array = []
var _last_verdict := {}
var _active_serial := -1
var _active_path := ""
var _active_fp := ""
var _active_meta := {}


func _ready() -> void:
	if player != null:
		player.opened.connect(func(_path: String) -> void: restart())


func _exit_tree() -> void:
	_cancel_ref[0] = true
	if _worker_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_worker_task)
		_worker_task = -1
	for tid in _retired_tasks:
		WorkerThreadPool.wait_for_task_completion(tid)
	_retired_tasks.clear()
	_clear_live_textures()
	if viewport != null:
		AlphaProbe._rd_cache.erase(viewport.get_texture().get_rid().get_id())


static func attach(owner: Node, target_player: VPXPlayer) -> Node:
	var inst: Node = load("res://scripts/content_format_probe.gd").new()
	inst.player = target_player
	inst.detected.connect(target_player.apply_probe)
	inst.content_detected.connect(target_player.apply_content_probe)
	owner.add_child(inst)
	return inst


static func probe_size(aspect: float) -> Vector2i:
	var a := clampf(aspect if is_finite(aspect) and aspect > 0.0 else 16.0 / 9.0, 0.25, 6.0)
	var w := MAX_DIM
	var h := maxi(32, roundi(float(MAX_DIM) / a))
	if a < 1.0:
		h = MAX_DIM
		w = maxi(32, roundi(float(MAX_DIM) * a))
	w = maxi(32, w - (w & 1))
	h = maxi(32, h - (h & 1))
	return Vector2i(w, h)


static func merge_binary_meta(stream_meta: Dictionary, file_meta: Dictionary) -> Dictionary:
	var merged := stream_meta.duplicate(true)
	for key in ["spherical", "stereo3d", "source_hint"]:
		if not merged.has(key) and file_meta.has(key):
			merged[key] = file_meta[key]
	return merged


static func _has_explicit_filename_tags(path: String, title := "") -> bool:
	var tags := FormatDetector.tags_from_name(path)
	if not title.is_empty():
		var title_tags := FormatDetector.tags_from_name(title)
		if (int(title_tags["projection"]) > 0 and not bool(title_tags["projection_conflict"])) or bool(title_tags["alpha"]):
			return true
	return (int(tags["projection"]) > 0 and not bool(tags["projection_conflict"])) or bool(tags["alpha"])


static func resolve_initial(path: String, aspect: float, stream_metadata: Dictionary, is_image: bool, title := "") -> Dictionary:
	if _has_explicit_filename_tags(path, title):
		var tagged_meta := FileFormatScanner.scan_file(path)
		var base_meta := {} if is_image else stream_metadata
		var merged_t := merge_binary_meta(base_meta, tagged_meta)
		var file_fmt := FormatDetector.format_from_metadata(tagged_meta) if not tagged_meta.is_empty() else {"projection": -1, "stereo": -1}
		var base_fmt := FormatDetector.format_from_metadata(base_meta) if not base_meta.is_empty() else {"projection": -1, "stereo": -1}
		var bin_override := (int(file_fmt["projection"]) >= 0 and int(base_fmt["projection"]) < 0) or (int(file_fmt["stereo"]) >= 0 and int(base_fmt["stereo"]) < 0)
		var guess := FormatDetector.guess_format(path, aspect, merged_t, title)
		return {"cached": false, "filename_tagged": true, "guess": guess, "binary_meta": merged_t, "binary_override": bin_override, "fingerprint": "", "aspect": aspect}
	var fp := FileFormatScanner.fingerprint(path)
	if not fp.is_empty():
		var cached := FileFormatScanner.get_cached(fp)
		if not cached.is_empty():
			return {"cached": true, "verdict": cached, "fingerprint": fp, "binary_meta": {}, "aspect": aspect}
	var file_meta := FileFormatScanner.scan_file(path)
	var merged := merge_binary_meta({} if is_image else stream_metadata, file_meta)
	var initial := FormatDetector.format_from_metadata(merged) if not merged.is_empty() else {"projection": -1, "stereo": -1, "fov": 0.0, "equirect_fov": 0.0, "swap": false, "unsupported_stereo": false}
	return {"cached": false, "binary_meta": merged, "fingerprint": fp, "initial": initial, "aspect": aspect}


static func _apply_format_dict(fmt: Dictionary, emit_if_changed := false) -> void:
	var proj := int(fmt.get("projection", 0))
	var stereo := int(fmt.get("stereo", 0))
	var swap := bool(fmt.get("swap_eyes", false)) if stereo != 0 else false
	var fov := float(fmt.get("fisheye_fov", 180.0))
	if fov <= 0.0:
		fov = 180.0
	var eq_fov := float(fmt.get("equirect_fov", 180.0))
	if eq_fov <= 0.0:
		eq_fov = 180.0
	var alpha := int(fmt.get("alpha_mask", Settings.AlphaMask.NONE))
	var changed := Settings.projection != proj or Settings.stereo != stereo or Settings.swap_eyes != swap or not is_equal_approx(Settings.fisheye_fov, fov) or not is_equal_approx(Settings.equirect_fov, eq_fov) or Settings.alpha_mask != alpha
	var was_detecting := Settings.detecting
	Settings.detecting = true
	Settings.apply("projection", proj)
	Settings.apply("stereo", stereo)
	Settings.apply("swap_eyes", swap)
	Settings.apply("fisheye_fov", fov)
	Settings.apply("equirect_fov", eq_fov)
	Settings.apply("alpha_mask", alpha)
	Settings.detecting = was_detecting
	if emit_if_changed and changed:
		Settings.changed.emit()


static func apply_initial(target_player: VPXPlayer, path: String, apply_settings := true) -> void:
	var is_img := target_player.is_image()
	var info := resolve_initial(path, target_player.aspect_ratio(), target_player.stream_metadata, is_img, target_player.source_title)
	target_player.set_meta("content_fp", str(info["fingerprint"]))
	target_player.set_meta("content_binary_meta", info["binary_meta"])
	if bool(info.get("filename_tagged", false)):
		var guess: Dictionary = info["guess"]
		var alpha := Settings.AlphaMask.NONE if is_img else (Settings.AlphaMask.PACKED_CORNERS if bool(guess.get("alpha", false)) else int(Library.get_pref(path, VPXPlayer.ALPHA_PROBE_KEY, Settings.AlphaMask.NONE)))
		if alpha == Settings.AlphaMask.STACKED_BELOW:
			guess = FormatDetector.guess_format(path, target_player.aspect_ratio() * 2.0, info["binary_meta"], target_player.source_title)
		var applied_fmt := {
			"projection": int(guess["projection"]),
			"stereo": int(guess["stereo"]),
			"swap_eyes": bool(guess["swap"]),
			"fisheye_fov": float(guess["fov"]) if float(guess["fov"]) > 0.0 else 180.0,
			"equirect_fov": float(guess["equirect_fov"]) if float(guess["equirect_fov"]) > 0.0 else 180.0,
			"alpha_mask": alpha,
		}
		if apply_settings:
			_apply_format_dict(applied_fmt, false)
		if bool(info.get("binary_override", false)):
			applied_fmt["confidence"] = 1.0
			applied_fmt["reason"] = "Embedded metadata"
			target_player.detected_content_format = applied_fmt
		else:
			target_player.detected_content_format = {}
		target_player.probe_wanted = false
		if not apply_settings:
			MediaInfo.updated.emit(path)
		return
	if bool(info["cached"]):
		var verdict: Dictionary = info["verdict"]
		if apply_settings:
			_apply_format_dict(verdict, false)
		target_player.detected_content_format = verdict.duplicate(true)
		target_player.probe_wanted = false
		if apply_settings:
			Log.info("cached format: projection %d stereo %d fov %.0f alpha %d swap %s (%s)" % [Settings.projection, Settings.stereo, Settings.fisheye_fov, Settings.alpha_mask, str(Settings.swap_eyes), str(verdict.get("reason", "cache"))])
		else:
			MediaInfo.updated.emit(path)
		return
	var init: Dictionary = info["initial"]
	var has_meta := int(init["projection"]) >= 0 or int(init["stereo"]) >= 0
	var proj := maxi(int(init["projection"]), 0)
	var stereo := maxi(int(init["stereo"]), 0)
	var fov := float(init["fov"]) if float(init["fov"]) > 0.0 else 180.0
	var eq_fov := float(init["equirect_fov"]) if float(init["equirect_fov"]) > 0.0 else 180.0
	var swap := bool(init["swap"]) if stereo != 0 else false
	var reason := str(info["binary_meta"].get("source_hint", "Embedded metadata")) if has_meta else "Analyzing picture…"
	var verdict := {"projection": proj, "stereo": stereo, "swap_eyes": swap, "fisheye_fov": fov, "equirect_fov": eq_fov, "alpha_mask": Settings.AlphaMask.NONE, "confidence": 0.85 if has_meta else 0.0, "reason": reason}
	if not apply_settings:
		target_player.probe_wanted = false
		target_player.detected_content_format = verdict if has_meta else {}
		MediaInfo.updated.emit(path)
		return
	_apply_format_dict(verdict, false)
	target_player.detected_content_format = verdict
	target_player.probe_wanted = true
	if bool(init.get("unsupported_stereo", false)):
		Log.warn("unsupported stereo packing in %s" % path.get_file())


static func apply_verdict(target_player: VPXPlayer, serial: int, path: String, verdict: Dictionary, is_final := true) -> void:
	if serial != target_player.open_serial or path != target_player.current_path or path.is_empty():
		return
	var clean := verdict.duplicate(true)
	if target_player.is_image():
		clean["alpha_mask"] = Settings.AlphaMask.NONE
	target_player.probe_wanted = false
	target_player.detected_content_format = clean
	if not Settings.auto_detect or Library.get_pref(path, "format") is Dictionary:
		MediaInfo.updated.emit(path)
		return
	var alpha := int(clean.get("alpha_mask", Settings.AlphaMask.NONE))
	if is_final:
		if alpha != Settings.AlphaMask.NONE and not target_player.is_image():
			Library.set_pref(path, VPXPlayer.ALPHA_PROBE_KEY, alpha)
		elif alpha == Settings.AlphaMask.NONE and Library.get_pref(path, VPXPlayer.ALPHA_PROBE_KEY) != null:
			Library.erase_pref(path, VPXPlayer.ALPHA_PROBE_KEY)
	_apply_format_dict(clean, true)
	target_player._update_auto_crop_state()
	Log.info("content format: projection %d stereo %d fov %.0f alpha %d swap %s conf %.2f (%s)" % [
		Settings.projection, Settings.stereo, Settings.fisheye_fov, Settings.alpha_mask,
		str(Settings.swap_eyes), float(clean.get("confidence", 0.0)), str(clean.get("reason", "Picture geometry"))])


static func _eye_region(region: Rect2i, stereo: int) -> Rect2i:
	if stereo == 1:
		return Rect2i(region.position.x, region.position.y, maxi(region.size.x / 2, 1), region.size.y)
	if stereo == 2:
		return Rect2i(region.position.x, region.position.y, region.size.x, maxi(region.size.y / 2, 1))
	return region


static func analyze_single_image(img: Image, raw_aspect := 0.0, is_img := false) -> Dictionary:
	var frame := ContentFormatStereo.prepare_frame(img)
	if frame.is_empty() or not bool(frame["informative"]):
		return {"informative": false, "weight": 0.0}
	var eff_aspect := raw_aspect if raw_aspect > 0.0 else float(frame["w"]) / maxf(float(frame["h"]), 1.0)
	var alpha := {"mode": 0, "confidence": 0.0} if is_img else ContentFormatStereo.detect_alpha(frame, eff_aspect)
	var alpha_mode := int(alpha["mode"])
	var region: Rect2i = Rect2i(0, 0, int(frame["w"]), int(frame["h"]) / 2) if alpha_mode == 2 else frame["active_rect"]
	var stereo := ContentFormatStereo.detect_stereo(frame, region)
	var eye_region := _eye_region(region, int(stereo["stereo"]))
	var proj := ContentFormatProjection.analyze_projection(frame, eye_region, stereo, alpha_mode)
	var weight := clampf(float(frame["std_y"]) * float(frame["edge_ratio"]) * 12.0, 0.05, 1.0)
	return {"informative": true, "weight": weight, "alpha": alpha, "stereo": stereo, "proj": proj}


static func analyze_images(images: Array, binary_meta: Dictionary, raw_aspect := 0.0) -> Dictionary:
	var results: Array = []
	for img: Variant in images:
		if img is Image:
			results.append(analyze_single_image(img, raw_aspect))
	return ContentFormatFusion.fuse_frames(results, binary_meta)


func restart() -> void:
	_cancel_worker()
	_reap_retired_tasks()
	_clear_live_textures()
	_worker_started = false
	_worker_done = false
	_live_enabled = false
	_live_busy = false
	_live_done = false
	_live_elapsed = 0.0
	_live_next = FIRST_DELAY
	_live_attempts = 0
	_live_results.clear()
	_last_verdict = {}
	_active_serial = player.open_serial if player != null else -1
	_active_path = player.current_path if player != null else ""
	_active_fp = str(player.get_meta("content_fp", "")) if player != null else ""
	var raw_meta: Variant = player.get_meta("content_binary_meta", {}) if player != null else {}
	_active_meta = raw_meta.duplicate(true) if raw_meta is Dictionary else {}


func _clear_live_textures() -> void:
	for param in ["tile_y", "tile_cb", "tile_cr", "plane_y", "plane_cb", "plane_cr", "plane_a"]:
		material.set_shader_parameter(param, null)


func _reap_retired_tasks() -> void:
	var keep: Array[int] = []
	for tid in _retired_tasks:
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
		else:
			keep.append(tid)
	_retired_tasks = keep


func _cancel_worker() -> void:
	_cancel_ref[0] = true
	if _worker_task >= 0:
		_retired_tasks.append(_worker_task)
		_worker_task = -1


func tick(delta: float, frame_bound: bool) -> void:
	_reap_retired_tasks()
	if player == null or not player.probe_wanted or _live_done:
		return
	if str(player.load_state.get("status", "")) == "loading" or (player.is_image() and player.image_loader != null):
		return
	if _active_serial != player.open_serial or _active_path != player.current_path:
		restart()
	if _active_path.is_empty() or not Settings.auto_detect or Library.get_pref(_active_path, "format") is Dictionary:
		player.probe_wanted = false
		if str(player.detected_content_format.get("reason", "")) == "Analyzing picture…":
			player.detected_content_format = {}
			if not _active_path.is_empty():
				MediaInfo.updated.emit(_active_path)
		return
	if not _worker_started:
		_worker_started = true
		if _can_use_local_worker(_active_path, player.is_image(), player.image_info, player.frame_info):
			_start_local_worker()
			return
		_worker_done = true
		_live_enabled = true
	if not _worker_done or not _live_enabled or _live_busy or not frame_bound:
		return
	if not player.is_image() and player.paused and _live_attempts > 0:
		return
	_live_elapsed += delta
	if _live_elapsed < _live_next:
		return
	var delay_idx := mini(_live_attempts, RETRY_DELAYS.size() - 1)
	_live_next = _live_elapsed + float(RETRY_DELAYS[delay_idx])
	_run_live_grab()


static func _can_use_local_worker(path: String, is_img: bool, img_info: Dictionary, frame_info := {}) -> bool:
	if path.is_empty() or path.contains("://") or not FileAccess.file_exists(path):
		return false
	if is_img:
		if bool(img_info.get("hdr", false)):
			return false
		return SDR_IMAGE_EXTS.has(path.get_extension().to_lower())
	if int(frame_info.get("color_transfer", 0)) in [16, 18]:
		return false
	return MediaProbeNative.available()


func _start_local_worker() -> void:
	var serial := _active_serial
	var path := _active_path
	var fp := _active_fp
	var meta := _active_meta.duplicate(true)
	var is_img := player.is_image()
	var duration := 0.0 if is_img else player.get_stream_length()
	var aspect := player.aspect_ratio()
	var cancel_ref := [false]
	_cancel_ref = cancel_ref
	_worker_task = WorkerThreadPool.add_task(func() -> void:
		var verdict := _run_local_job(path, is_img, duration, aspect, meta, cancel_ref)
		_finish_local_worker.call_deferred(serial, path, fp, verdict))


static func _frame_sig(img: Image) -> int:
	var raw := img.get_data()
	var n := raw.size()
	if n == 0:
		return 0
	var h := 2166136261
	var step := maxi(1, n / 256)
	for i in range(0, n, step):
		h = ((h ^ int(raw[i])) * 16777619) & 0x7fffffff
	return h ^ n


static func _run_local_job(path: String, is_img: bool, duration: float, aspect: float, meta: Dictionary, cancel_ref: Array) -> Dictionary:
	var dst := probe_size(aspect)
	var results: Array = []
	if is_img:
		var img: Image = null
		if MediaProbeNative.available():
			img = MediaProbeNative.extract_frame(path, "", 0.0, "", dst, false, false, false, false, 0.0)
		if (img == null or img.is_empty()) and path.get_extension().to_lower() != "jxl":
			img = Image.load_from_file(path)
		if cancel_ref[0] or img == null or img.is_empty():
			return {}
		if img.get_size() != dst:
			img.resize(dst.x, dst.y, Image.INTERPOLATE_BILINEAR)
		results.append(analyze_single_image(img, aspect, true))
	else:
		var times: Array = []
		if duration > 3.0:
			for f: float in KEYFRAME_FRACS:
				times.append(duration * f)
		else:
			for t: float in SHORT_TIMES:
				if duration <= 0.2 or t < duration:
					times.append(t)
		var seen_sigs := {}
		for t: float in times:
			if cancel_ref[0]:
				return {}
			var img := MediaProbeNative.extract_frame(path, "", t, "", dst, false, false, false, false, 0.0)
			if img != null and not img.is_empty():
				var sig := _frame_sig(img)
				if seen_sigs.has(sig):
					if cancel_ref[0]:
						return {}
					var exact_img := MediaProbeNative.extract_frame(path, "", t, "", dst, false, true, false, false, 0.0)
					if exact_img != null and not exact_img.is_empty():
						img = exact_img
						sig = _frame_sig(img)
				seen_sigs[sig] = true
				results.append(analyze_single_image(img, aspect, false))
	if cancel_ref[0]:
		return {}
	return ContentFormatFusion.fuse_frames(results, meta)


func _finish_local_worker(serial: int, path: String, fp: String, verdict: Dictionary) -> void:
	if not is_instance_valid(self) or serial != _active_serial or path != _active_path:
		return
	if _worker_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_worker_task)
		_worker_task = -1
	_worker_done = true
	if int(verdict.get("informative_frames", 0)) >= 1:
		_commit_verdict(serial, path, fp, verdict)
		return
	_live_enabled = true


func _ensure_viewport(sz: Vector2i) -> void:
	if viewport == null:
		material.shader = load("res://shaders/format_probe_grab.gdshader")
		viewport = SubViewport.new()
		viewport.disable_3d = true
		viewport.gui_disable_input = true
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.material = material
		viewport.add_child(rect)
		add_child(viewport)
	if viewport.size != sz:
		AlphaProbe._rd_cache.erase(viewport.get_texture().get_rid().get_id())
		viewport.size = sz


func _bind_live_material(parent: Node) -> bool:
	if player.is_image() and player.image != null:
		var info := player.image_info
		if int(info.get("layout", -1)) == VPXPanorama.LAYOUT_CUBE:
			return false
		var luma: Dictionary = info["planes"][0]
		material.set_shader_parameter("picture_source", 1)
		material.set_shader_parameter("tile_y", player.image.get_plane(0))
		material.set_shader_parameter("tile_cb", player.image.get_plane(1))
		material.set_shader_parameter("tile_cr", player.image.get_plane(2))
		material.set_shader_parameter("tile_geometry", Vector4(luma["width"], luma["core"], luma["gutter"], luma["tile_width"]))
		material.set_shader_parameter("tile_count", int(info["tiles"]))
		material.set_shader_parameter("rgb_planes", bool(info["rgb"]))
		material.set_shader_parameter("color_matrix", 0)
		material.set_shader_parameter("full_range", true)
		material.set_shader_parameter("transfer_function", int(info.get("transfer_function", 3 if info.get("hdr", false) else 0)))
		material.set_shader_parameter("wide_gamut", bool(info.get("wide_gamut", false)))
		return true
	if parent != null and parent.has_method("bind_material_now"):
		material.set_shader_parameter("picture_source", 0)
		material.set_shader_parameter("has_mipmaps", Settings.playback_priority == Settings.PlaybackPriority.SHARP)
		return bool(parent.call("bind_material_now", material))
	return false


func _run_live_grab() -> void:
	var aspect := player.aspect_ratio()
	var sz := probe_size(aspect)
	_ensure_viewport(sz)
	if not _bind_live_material(get_parent()):
		if player.is_image() and int(player.image_info.get("layout", -1)) == VPXPanorama.LAYOUT_CUBE:
			_live_done = true
			player.probe_wanted = false
			if str(player.detected_content_format.get("reason", "")) == "Analyzing picture…":
				player.detected_content_format = {}
				MediaInfo.updated.emit(_active_path)
		elif _live_attempts + 1 >= MAX_LIVE_FRAMES:
			_commit_verdict(_active_serial, _active_path, _active_fp, ContentFormatFusion.fuse_frames(_live_results, _active_meta))
		else:
			_live_attempts += 1
		return
	_live_busy = true
	_live_attempts += 1
	var serial := _active_serial
	var path := _active_path
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or serial != _active_serial or path != _active_path:
		if is_instance_valid(self):
			_clear_live_textures()
		return
	if not is_instance_valid(viewport):
		_clear_live_textures()
		_live_busy = false
		return
	AlphaProbe.read_pixels(viewport, func(bytes: PackedByteArray, swapped: bool) -> void:
		if is_instance_valid(self):
			_on_live_bytes(bytes, swapped, sz, aspect, serial, path))
	_clear_live_textures()


func _on_live_bytes(bytes: PackedByteArray, swapped: bool, sz: Vector2i, aspect: float, serial: int, path: String) -> void:
	if serial != _active_serial or path != _active_path:
		return
	if bytes.size() != sz.x * sz.y * 4:
		_live_busy = false
		return
	var rgb := PackedByteArray()
	var pixels := sz.x * sz.y
	rgb.resize(pixels * 3)
	var r_off := 2 if swapped else 0
	var b_off := 0 if swapped else 2
	for i in pixels:
		var s := i * 4
		var d := i * 3
		rgb[d] = bytes[s + r_off]
		rgb[d + 1] = bytes[s + 1]
		rgb[d + 2] = bytes[s + b_off]
	var img := Image.create_from_data(sz.x, sz.y, false, Image.FORMAT_RGB8, rgb)
	var meta := _active_meta.duplicate(true)
	var prev_results := _live_results.duplicate()
	var is_img := player.is_image()
	_worker_task = WorkerThreadPool.add_task(func() -> void:
		var res := analyze_single_image(img, aspect, is_img)
		prev_results.append(res)
		var verdict := ContentFormatFusion.fuse_frames(prev_results, meta)
		_finish_live_analysis.call_deferred(serial, path, res, verdict))


func _finish_live_analysis(serial: int, path: String, res: Dictionary, verdict: Dictionary) -> void:
	if not is_instance_valid(self) or serial != _active_serial or path != _active_path:
		return
	if _worker_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_worker_task)
		_worker_task = -1
	_live_busy = false
	_live_results.append(res)
	var inf_frames := int(verdict.get("informative_frames", 0))
	var conf := float(verdict.get("confidence", 0.0))
	var done := (inf_frames >= 2 and conf >= 0.90) or _live_attempts >= MAX_LIVE_FRAMES or (player.is_image() and inf_frames >= 1)
	if done:
		_commit_verdict(serial, path, _active_fp, verdict)
	elif inf_frames >= 1 and conf >= 0.85 and _last_verdict.is_empty():
		_last_verdict = verdict
		apply_verdict(player, serial, path, verdict, false)
		player.probe_wanted = true


func _commit_verdict(serial: int, path: String, fp: String, verdict: Dictionary) -> void:
	_live_done = true
	if int(verdict.get("informative_frames", 0)) >= 1 and float(verdict.get("confidence", 0.0)) >= 0.75 and not fp.is_empty():
		var cached_copy := verdict.duplicate(true)
		_retired_tasks.append(WorkerThreadPool.add_task(func() -> void:
			FileFormatScanner.put_cached(fp, cached_copy)))
	if content_detected.get_connections().is_empty():
		apply_verdict(player, serial, path, verdict)
	content_detected.emit(serial, path, verdict)
