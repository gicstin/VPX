class_name PanoramaCache
extends RefCounted

const PanoramaFiles := preload("res://scripts/panorama_files.gd")
const FormatDetector := preload("res://scripts/format_detector.gd")

const PREVIEW_CUBE_EXTENT := 2048
const PREVIEW_TILED_EXTENT := 4096
const WARM_VRAM_BUDGET := 1280 * 1024 * 1024
const WARM_MAX_ENTRIES := 12
const SOURCE_CACHE_MAX := 256
const UPGRADE_SETTLE_SECONDS := 0.04
const MAX_PREVIEW_IN_FLIGHT := 2
const MAX_PREVIEW_IN_FLIGHT_BUSY := 1
const MAX_FULL_IN_FLIGHT := 2

var warm := {}
var failed_prefetch := {}
var failed_upgrade := {}
var inspecting := {}
var source_cache := {}
var source_order: Array[String] = []
var touch_seq := 0
var upgrade_loader: VPXPanorama
var upgrade_path := ""
var upgrade_file_info := {}
var upgrade_delay := 0.0
var rapid_browse := false
var needs_poll := false
var pending_prefetch_paths := PackedStringArray()
var pending_prefetch_preview := false


func fast_source_info(player: Node, path: String) -> Dictionary:
	if warm.has(path):
		return warm[path].get("file_info", {"exists": true})
	if player.prefetched.has(path) and source_cache.has(path):
		return source_cache[path]
	if source_cache.has(path) and PanoramaFiles.is_image(path):
		if FileAccess.file_exists(path):
			return source_cache[path]
		source_cache.erase(path)
		source_order.erase(path)
	return {}


func remember_source_info(path: String, info: Dictionary) -> void:
	if path.is_empty() or info.is_empty():
		return
	if not source_cache.has(path):
		source_order.append(path)
	source_cache[path] = info
	while source_order.size() > SOURCE_CACHE_MAX:
		var oldest: String = source_order.pop_front()
		source_cache.erase(oldest)


func set_rapid_browse(player: Node, active: bool) -> void:
	if rapid_browse == active:
		return
	rapid_browse = active
	if active:
		_abort_upgrade(player)
		upgrade_delay = UPGRADE_SETTLE_SECONDS
	else:
		upgrade_delay = 0.0
	_sync_needs_poll(player)


func open_image(player: Node, path: String, keep_music: bool, source_info: Dictionary) -> void:
	player.loading_file_info = source_info
	if keep_music:
		if player.music_path.is_empty():
			player.music_path = player.current_path
		Log.info("picture over music %s" % player.music_path.get_file())
	else:
		player.music_path = ""
		stop_stream(player, false)
	player.probe_wanted = false
	player.detected_content_format = {}
	for meta_key in ["content_fp", "content_binary_meta"]:
		if player.has_meta(meta_key):
			player.remove_meta(meta_key)
	_abort_upgrade(player)
	if player.image != null and not player.image_path.is_empty() and player.image_path != path:
		_stash_current(player)
	player.current_path = path
	player.file_bytes = int(source_info.get("bytes", 0))
	discard_loader(player)
	player.loading_path = path
	player.loading_started_msec = Time.get_ticks_msec()
	failed_prefetch.erase(path)
	failed_upgrade.erase(path)
	if warm.has(path):
		var entry: Dictionary = warm[path]
		warm.erase(path)
		var use_warm := true
		if bool(entry.get("preview", false)) and player.prefetched.has(path):
			var pf_loader: VPXPanorama = player.prefetched[path]
			var pf_state := pf_loader.poll()
			if pf_state == VPXPanorama.STATUS_READY:
				discard(player, entry["loader"])
				use_warm = false
			elif pf_state == VPXPanorama.STATUS_LOADING:
				player.prefetched.erase(path)
				upgrade_loader = pf_loader
				upgrade_path = path
				upgrade_file_info = entry.get("file_info", source_info)
			else:
				player.prefetched.erase(path)
				discard(player, pf_loader)
				failed_upgrade[path] = true
		if use_warm:
			Log.info("open image %s from cache" % path)
			_finish_image(player, entry["loader"], path, entry.get("file_info", source_info), entry.get("info", {}))
			return
	if player.prefetched.has(path):
		player.image_loader = player.prefetched[path]
		player.prefetched.erase(path)
		Log.info("open image %s from prefetch" % path)
	else:
		player.image_loader = start_loader(player, path, source_info, rapid_browse)
	if player.image_loader != null:
		poll_image(player)
	else:
		player.load_error = "The image loader could not start for this source."


func prefetch_images(player: Node, paths: PackedStringArray, prefer_preview := false) -> void:
	player.prefetch_serial += 1
	pending_prefetch_paths = paths
	pending_prefetch_preview = prefer_preview
	if paths.is_empty():
		clear_cache(player)
		return
	for path: String in player.prefetched.keys():
		if path not in paths:
			var loader: VPXPanorama = player.prefetched[path]
			player.prefetched.erase(path)
			if loader.poll() == VPXPanorama.STATUS_READY:
				_stash_ready(path, loader, source_cache.get(path, {}))
			else:
				discard(player, loader)
	_evict_warm(paths)
	_fill_prefetch(player)


func _fill_prefetch(player: Node) -> void:
	if pending_prefetch_paths.is_empty():
		return
	var use_preview := pending_prefetch_preview or rapid_browse
	if not use_preview:
		if upgrade_loader != null or player.image_loader != null:
			return
		if player.image != null and bool(player.image_info.get("preview", false)):
			return
	var limit := (MAX_PREVIEW_IN_FLIGHT_BUSY if player.image_loader != null else MAX_PREVIEW_IN_FLIGHT) if use_preview else MAX_FULL_IN_FLIGHT
	var in_flight := 0
	for path: String in player.prefetched.keys():
		if player.prefetched[path].poll() == VPXPanorama.STATUS_LOADING:
			in_flight += 1
	for path in pending_prefetch_paths:
		if path == player.current_path or player.prefetched.has(path) or failed_prefetch.has(path) or inspecting.has(path) or not PanoramaFiles.is_image(path):
			continue
		if warm.has(path):
			touch_seq += 1
			warm[path]["touched"] = touch_seq
			if use_preview or not bool(warm[path].get("preview", false)):
				continue
		if in_flight >= limit:
			break
		in_flight += 1
		if source_cache.has(path):
			var info: Dictionary = source_cache[path]
			if info.get("exists", false):
				var loader := start_loader(player, path, info, use_preview)
				if loader != null:
					player.prefetched[path] = loader
				continue
		_prefetch_image(player, path, player.prefetch_serial, use_preview)


func _prefetch_image(player: Node, path: String, serial: int, use_preview: bool) -> void:
	inspecting[path] = serial
	var info: Dictionary = await player._inspect_source(path)
	if int(inspecting.get(path, -1)) == serial:
		inspecting.erase(path)
	if serial != player.prefetch_serial:
		if path in pending_prefetch_paths:
			_fill_prefetch(player)
		return
	if path == player.current_path or player.prefetched.has(path) or failed_prefetch.has(path) or not info.get("exists", false):
		return
	if PanoramaFiles.is_image(path):
		remember_source_info(path, info)
	if warm.has(path) and (use_preview or not bool(warm[path].get("preview", false))):
		return
	var loader := start_loader(player, path, info, use_preview)
	if loader != null:
		player.prefetched[path] = loader


func start_loader(player: Node, path: String, info: Dictionary, prefer_preview: bool) -> VPXPanorama:
	var faces: PackedStringArray = info.get("faces", PackedStringArray())
	var equirect: String = info.get("equirect", "")
	var use_cube := faces.size() == PanoramaFiles.CUBE_ORDER.size()
	var sources := faces if use_cube else PackedStringArray([equirect if not equirect.is_empty() else path])
	var wraps := use_cube
	if not use_cube:
		var saved: Variant = Library.get_pref(path, "format")
		if saved is Dictionary:
			wraps = int(saved.get("projection", -1)) == Settings.ProjectionMode.EQUIRECT_360 and int(saved.get("stereo", 0)) == Settings.Stereo.MONO
		else:
			var size: Vector2i = info.get("size", Vector2i.ZERO)
			var format := FormatDetector.guess_format(path, float(size.x) / float(size.y) if size.y > 0 else 0.0)
			wraps = format["projection"] == Settings.ProjectionMode.EQUIRECT_360 and format["stereo"] == Settings.Stereo.MONO
	var ext := path.get_extension().to_lower()
	var is_hdr := ext in PanoramaFiles.HDR_EXTENSIONS or (ext == "jxl" and bool(MediaInfo.cached(path).get("hdr", false)))
	var max_extent := 0
	if prefer_preview and not is_hdr:
		max_extent = PREVIEW_CUBE_EXTENT if use_cube else PREVIEW_TILED_EXTENT
	var loader := VPXPanorama.new()
	Log.info("load image %s as %s%s from %s" % [path, "cube" if use_cube else "single image", " preview" if max_extent > 0 else "", ", ".join(PackedStringArray(Array(sources).map(func(p: String) -> String: return p.get_file())))])
	if loader.start(sources, VPXPanorama.LAYOUT_CUBE if use_cube else VPXPanorama.LAYOUT_TILED, wraps, max_extent) != OK:
		Log.warn("cannot load %s" % path)
		return null
	return loader


func poll_all(player: Node, delta: float) -> void:
	if player.image_loader != null:
		poll_image(player)
	if not player.prefetched.is_empty():
		poll_prefetch(player)
	_poll_upgrade(player, delta)


func poll_prefetch(player: Node) -> void:
	var progressed := false
	for path: String in player.prefetched.keys():
		var status: int = player.prefetched[path].poll()
		if status == VPXPanorama.STATUS_FAILED:
			Log.warn("prefetch %s failed: %s" % [path, player.prefetched[path].get_error()])
			failed_prefetch[path] = true
			player.prefetched.erase(path)
			progressed = true
		elif status == VPXPanorama.STATUS_READY:
			progressed = true
	if progressed and not pending_prefetch_paths.is_empty():
		_fill_prefetch(player)


func poll_image(player: Node) -> void:
	var status: int = player.image_loader.poll()
	if status == VPXPanorama.STATUS_LOADING:
		return
	var loader: VPXPanorama = player.image_loader
	var path: String = player.loading_path
	player.image_loader = null
	if status == VPXPanorama.STATUS_FAILED:
		player.load_error = loader.get_error()
		if str(player.load_state.get("path", "")).begins_with("http") and path.begins_with(ProjectSettings.globalize_path("user://cache/photos")):
			DirAccess.remove_absolute(path)
		Log.warn("image %s failed: %s" % [path, player.load_error])
		push_warning("Cannot open %s" % path)
		return
	if path != player.current_path:
		return
	_finish_image(player, loader, path, player.loading_file_info, loader.get_info())


func _finish_image(player: Node, loader: VPXPanorama, path: String, file_info: Dictionary, info: Dictionary) -> void:
	var resolved := info.duplicate() if not info.is_empty() else loader.get_info()
	resolved["total_msec"] = Time.get_ticks_msec() - player.loading_started_msec
	player.image = loader
	player.image_file_info = file_info
	player.image_path = path
	player.image_info = resolved
	upgrade_delay = UPGRADE_SETTLE_SECONDS
	_sync_needs_poll(player)
	Log.info("image %dx%d %s%s, %d layer(s), read %.0f ms, pinned alloc %.0f ms, decode %.0f ms, decoded after %.0f ms, %s %.0f ms, mips %.0f ms in %d frames, shown after %d ms, %.0f MB VRAM" % [
		resolved["width"], resolved["height"], "cube" if resolved["layout"] == VPXPanorama.LAYOUT_CUBE else "tiled",
		" preview" if resolved.get("preview", false) else "",
		resolved["layers"], resolved["read_msec"], resolved["alloc_msec"], resolved["decode_msec"], resolved["decoded_msec"],
		"dma" if resolved["dma"] else "staged upload", resolved["transfer_msec"] if resolved["dma"] else resolved["upload_msec"],
		resolved["mip_msec"], resolved["mip_frames"], resolved["total_msec"], resolved["vram_bytes"] / 1048576.0])
	player._apply_image_format(path)
	player.opened.emit(path)
	if not rapid_browse and not bool(resolved.get("preview", false)) and not path.contains("://"):
		MediaInfo.request(path, true)
	if not pending_prefetch_paths.is_empty():
		_fill_prefetch(player)


func _poll_upgrade(player: Node, delta: float) -> void:
	if rapid_browse or player.image == null or player.image_loader != null:
		if upgrade_loader != null:
			_abort_upgrade(player)
		_sync_needs_poll(player)
		return
	if upgrade_loader != null:
		var status := upgrade_loader.poll()
		if status == VPXPanorama.STATUS_LOADING:
			return
		var finished := upgrade_loader
		var path := upgrade_path
		upgrade_loader = null
		upgrade_path = ""
		upgrade_file_info = {}
		if status != VPXPanorama.STATUS_READY:
			if not path.is_empty():
				failed_upgrade[path] = true
			_sync_needs_poll(player)
			return
		if path == player.image_path and player.image_loader == null:
			var info := finished.get_info()
			info["total_msec"] = int(player.image_info.get("total_msec", 0))
			player.image = finished
			player.image_info = info
			Log.info("upgraded image %s to %dx%d (%.0f ms, %.0f MB VRAM)" % [
				path.get_file(), info["width"], info["height"], info.get("ready_msec", 0.0), info["vram_bytes"] / 1048576.0])
			if not path.contains("://"):
				MediaInfo.request(path, true)
		_sync_needs_poll(player)
		if not pending_prefetch_paths.is_empty():
			_fill_prefetch(player)
		return
	if not bool(player.image_info.get("preview", false)) or failed_upgrade.has(player.image_path):
		needs_poll = false
		return
	upgrade_delay -= delta
	if upgrade_delay > 0.0:
		return
	var info: Dictionary = player.image_file_info
	if info.is_empty():
		info = source_cache.get(player.image_path, {})
	if info.is_empty():
		needs_poll = false
		return
	upgrade_loader = start_loader(player, player.image_path, info, false)
	if upgrade_loader != null:
		upgrade_path = player.image_path
		upgrade_file_info = info
	else:
		failed_upgrade[player.image_path] = true
	_sync_needs_poll(player)


func _sync_needs_poll(player: Node) -> void:
	needs_poll = upgrade_loader != null or (not rapid_browse and player != null and player.image != null and bool(player.image_info.get("preview", false)) and not failed_upgrade.has(player.image_path))


func _stash_current(player: Node) -> void:
	_stash_ready(player.image_path, player.image, player.image_file_info, player.image_info)


func _stash_ready(path: String, loader: VPXPanorama, file_info: Dictionary, known_info := {}) -> void:
	if path.is_empty() or loader == null:
		return
	var info := known_info if not known_info.is_empty() else loader.get_info()
	if bool(info.get("hdr", false)):
		return
	var vram := int(info.get("vram_bytes", 0))
	if vram <= 0 or vram > WARM_VRAM_BUDGET:
		return
	touch_seq += 1
	warm[path] = {
		"loader": loader,
		"info": info,
		"file_info": file_info,
		"preview": bool(info.get("preview", false)),
		"vram": vram,
		"touched": touch_seq,
	}
	_evict_warm(pending_prefetch_paths)


func _evict_warm(protected: PackedStringArray) -> void:
	var total := 0
	for entry: Dictionary in warm.values():
		total += int(entry.get("vram", 0))
	while warm.size() > WARM_MAX_ENTRIES or total > WARM_VRAM_BUDGET:
		var victim := ""
		var oldest := 1 << 60
		for path: String in warm.keys():
			var score: int = int(warm[path].get("touched", 0))
			if path in protected:
				score += 1 << 30
			if score < oldest:
				oldest = score
				victim = path
		if victim.is_empty():
			break
		total -= int(warm[victim].get("vram", 0))
		warm.erase(victim)


func _abort_upgrade(player: Node) -> void:
	if upgrade_loader != null:
		discard(player, upgrade_loader)
	upgrade_loader = null
	upgrade_path = ""
	upgrade_file_info = {}


func discard_loader(player: Node) -> void:
	if player.image_loader != null:
		discard(player, player.image_loader)
	player.image_loader = null


func discard(player: Node, loader: VPXPanorama) -> void:
	loader.abort()
	if not loader.is_decoded():
		player.discarded_loaders.append(loader)


func clear_cache(player: Node) -> void:
	_abort_upgrade(player)
	for path: String in player.prefetched.keys():
		discard(player, player.prefetched[path])
	player.prefetched.clear()
	pending_prefetch_paths = PackedStringArray()
	failed_prefetch.clear()
	failed_upgrade.clear()
	inspecting.clear()
	warm.clear()
	source_cache.clear()
	source_order.clear()
	needs_poll = false


func close_image(player: Node) -> void:
	discard_loader(player)
	player.prefetch_serial += 1
	clear_cache(player)
	player.image = null
	player.image_path = ""
	player.image_info = {}
	player.detected_content_format = {}
	player.probe_wanted = false
	for meta_key in ["content_fp", "content_binary_meta"]:
		if player.has_meta(meta_key):
			player.remove_meta(meta_key)


func is_ready_cached(player: Node, path: String) -> bool:
	if warm.has(path):
		return true
	if player.prefetched.has(path):
		return player.prefetched[path].poll() == VPXPanorama.STATUS_READY
	return false


static func reset_stream_state(player: Node) -> void:
	player.tracks.reset()
	player.chapters = []
	player.clear_loop()
	player.frame_info = {}
	player.stream_metadata = {}
	player.detected_content_format = {}
	player.video_fps = 0.0
	player.hardware_decoding = false
	player.probe_wanted = false
	for meta_key in ["content_fp", "content_binary_meta"]:
		if player.has_meta(meta_key):
			player.remove_meta(meta_key)


static func stop_stream(player: Node, clear_title := true) -> void:
	player._retire_stream()
	player.stop()
	player.stream = null
	player.playback = null
	player.playback_state.clear()
	reset_stream_state(player)
	if clear_title:
		player.source_title = ""


static func cancel_image_request(player: Node) -> void:
	if is_instance_valid(player.image_request):
		player.image_request.cancel_request()
		player.image_request.queue_free()
		player.image_request = null


func abort_all(player: Node) -> void:
	cancel_image_request(player)
	if upgrade_loader != null:
		upgrade_loader.abort()
	for loader in player.prefetched.values():
		if loader != null:
			loader.abort()
	for loader in ([player.image_loader] if player.image_loader != null else []) + player.discarded_loaders:
		if loader != null:
			loader.abort()
