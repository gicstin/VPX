extends Node

signal ready_for(path: String)
signal state_changed
signal cleared

const BackgroundTask := preload("res://scripts/background_task.gd")
const MediaProbeNative := preload("res://scripts/media_probe_native.gd")
const SeekPreviewTiles := preload("res://scripts/seek_preview_tiles.gd")
const PREVIEW_DIR := "user://cache/previews"
const TILE_DIR := "user://cache/tiles"
const FRAME_SIZE := Vector2i(448, 252)
const MAX_TEXTURES := 96
const SETTLE_MSEC := 40
const REFINE_MSEC := 340
const CANCEL_STALE_MSEC := 750
const JOB_TIMEOUT_MSEC := 30000
const RETRY_MSEC := 1000
const MAX_ATTEMPTS := 3
const TILE_KEEP := 60
const QUICK_SCRIPT := "exec nice -n 15 ffmpeg -v error -nostdin -y -threads 1 -skip_loop_filter all -noaccurate_seek -skip_frame nokey -ss \"$3\" -i \"$1\" -map 0:v:0 -an -sn -dn -copyts -fps_mode passthrough -frames:v 1 -filter_threads 1 -vf \"$4\" -pix_fmt yuvj420p -q:v 3 \"$2\" 2> \"$5\""
const EXACT_SCRIPT := "exec nice -n 15 ffmpeg -v error -nostdin -y -threads 2 -skip_loop_filter all -ss \"$3\" -i \"$1\" -map 0:v:0 -an -sn -dn -frames:v 1 -filter_threads 1 -vf \"$4\" -pix_fmt yuvj420p -q:v 3 \"$2\" 2> \"$5\""

var path := ""
var duration := 0.0
var format_id := ""
var output_dir := ""
var filter := ""
var interval := 1.0
var desired := -1
var wanted_at := 0
var active := -1
var active_quick := false
var pid := -1
var started := 0
var frame_job: Node
var exact_textures := {}
var quick_textures := {}
var texture_order: Array[int] = []
var exact_absent := {}
var quick_absent := {}
var failed_exact := {}
var failed_quick := {}
var attempts := {}
var request_owner: Object
var unavailable_reason := ""
var tile_dir := ""
var generation := 0
var _exiting := false
var _prune_task := -1
var _tiles := SeekPreviewTiles.new()

var tile_ready: bool:
	get: return _tiles.tile_ready
	set(v): _tiles.tile_ready = v

var tile_failed: bool:
	get: return _tiles.tile_failed
	set(v): _tiles.tile_failed = v

var tile_stage: int:
	get: return _tiles.tile_stage
	set(v): _tiles.tile_stage = v

var tile_times: Array[float]:
	get: return _tiles.tile_times

var tile_files: PackedStringArray:
	get: return _tiles.tile_files

var tile_textures: Dictionary:
	get: return _tiles.tile_textures


func _ready() -> void:
	var preview_abs := ProjectSettings.globalize_path(PREVIEW_DIR)
	var tile_abs := ProjectSettings.globalize_path(TILE_DIR)
	DirAccess.make_dir_recursive_absolute(preview_abs)
	DirAccess.make_dir_recursive_absolute(tile_abs)
	_prune_task = WorkerThreadPool.add_task(func() -> void:
		PerfHelpers.prune_cache_dir(TILE_DIR, "tiles.json", TILE_KEEP)
		PerfHelpers.prune_cache_dir(PREVIEW_DIR, "", TILE_KEEP))
	set_process(false)


func _finish_prune() -> void:
	if _prune_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_prune_task)
		_prune_task = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		_exiting = true
		_finish_prune()
		_tiles.shutdown()
		clear()


func clear() -> void:
	stop()
	_tiles.clear()
	tile_dir = ""
	set_process(false)
	path = ""
	duration = 0.0
	format_id = ""
	exact_textures.clear()
	quick_textures.clear()
	texture_order.clear()
	exact_absent.clear()
	quick_absent.clear()
	failed_exact.clear()
	failed_quick.clear()
	attempts.clear()
	unavailable_reason = ""
	generation += 1
	if not _exiting:
		cleared.emit()


func stop(requester: Object = null) -> void:
	if requester != null and request_owner != requester:
		return
	_cancel()
	desired = -1
	request_owner = null


func prepare(player: VPXPlayer) -> void:
	var video_path := player.current_path
	if video_path.is_empty() or player.is_image() or bool(player.stream_metadata.get("audio_only", false)):
		if not path.is_empty():
			clear()
		return
	if video_path.begins_with("vpxzip://"):
		if not path.is_empty():
			clear()
		unavailable_reason = "Preview unavailable for archive streams"
		return
	if video_path.contains("://"):
		if not path.is_empty():
			clear()
		unavailable_reason = "Preview unavailable for network streams"
		return
	var length := player.get_stream_length()
	var current_format := _format_id()
	if video_path == path and is_equal_approx(length, duration) and current_format == format_id:
		return
	var picture := _picture_size(player, video_path)
	if picture.x > 0 and picture.y > 0:
		request(video_path, length, picture)
	elif video_path != path and not path.is_empty():
		clear()


func warm(player: VPXPlayer) -> void:
	prepare(player)
	if not path.is_empty():
		_ensure_tiles()


func _picture_size(player: VPXPlayer, video_path: String) -> Vector2i:
	var texture := player.get_video_texture()
	if texture != null and texture.get_width() > 0 and texture.get_height() > 0:
		return Vector2i(texture.get_width(), texture.get_height())
	var fw := int(player.frame_info.get("width", 0))
	var fh := int(player.frame_info.get("height", 0))
	if fw > 0 and fh > 0:
		return Vector2i(fw, fh)
	var info := MediaInfo.info(video_path)
	var iw := int(info.get("width", 0))
	var ih := int(info.get("height", 0))
	if iw > 0 and ih > 0:
		return Vector2i(iw, ih)
	if MediaProbeNative.available() and not video_path.contains("://"):
		var probed := MediaProbeNative.probe(video_path)
		var streams: Variant = probed.get("streams", [])
		if streams is Array and not streams.is_empty() and streams[0] is Dictionary:
			var pw := int(streams[0].get("width", 0))
			var ph := int(streams[0].get("height", 0))
			if pw > 0 and ph > 0:
				return Vector2i(pw, ph)
	return Vector2i.ZERO


func request(video_path: String, length: float, picture: Vector2i) -> void:
	var current_format := _format_id()
	if video_path == path and is_equal_approx(length, duration) and current_format == format_id:
		return
	clear()
	if length <= 1.0 or not MediaInfo.available or video_path.contains("://") or picture.x <= 0 or picture.y <= 0:
		unavailable_reason = "Install ffmpeg / ffprobe for previews" if not MediaInfo.available else "Preview unavailable for this source"
		return
	path = video_path
	duration = length
	format_id = current_format
	interval = maxf(1.0, length / 720.0)
	filter = _preview_filter(video_path, picture)
	var key := "%s-%s-v9-%s" % [video_path.md5_text(), MediaInfo._stat_signature(video_path).md5_text().substr(0, 8), format_id]
	_finish_prune()
	output_dir = ProjectSettings.globalize_path(PREVIEW_DIR.path_join(key))
	DirAccess.make_dir_recursive_absolute(output_dir)
	tile_dir = ProjectSettings.globalize_path(TILE_DIR.path_join(key))


func _format_id() -> String:
	return "%d-%d-%d-%d" % [Settings.projection, Settings.stereo, int(Settings.swap_eyes), int(Settings.alpha_mask == Settings.AlphaMask.STACKED_BELOW)]


func _preview_filter(video_path: String, picture: Vector2i) -> String:
	var effective := picture
	if Settings.alpha_mask == Settings.AlphaMask.STACKED_BELOW:
		effective.y = maxi((picture.y / 2) & ~1, 2)
	if Settings.projection != Settings.ProjectionMode.FLAT:
		var crop: String = MediaInfo._thumb_filter(video_path, effective, false, {}, {"projection": Settings.projection, "stereo": Settings.stereo, "swap_eyes": Settings.swap_eyes})
		return crop.replace("scale=%d:%d:flags=bicubic" % [MediaInfo.THUMB_WIDTH, MediaInfo.THUMB_HEIGHT], "scale=%d:%d:flags=bilinear" % [FRAME_SIZE.x, FRAME_SIZE.y])
	var size := effective
	var offset := Vector2i.ZERO
	if Settings.stereo == Settings.Stereo.SIDE_BY_SIDE:
		size.x = maxi((effective.x / 2) & ~1, 2)
		if Settings.swap_eyes:
			offset.x = effective.x - size.x
	elif Settings.stereo == Settings.Stereo.OVER_UNDER:
		size.y = maxi((effective.y / 2) & ~1, 2)
		if Settings.swap_eyes:
			offset.y = effective.y - size.y
	return "crop=%d:%d:%d:%d,scale=%d:%d:flags=bilinear:force_original_aspect_ratio=decrease:force_divisible_by=2,pad=%d:%d:(ow-iw)/2:(oh-ih)/2" % [size.x, size.y, offset.x, offset.y, FRAME_SIZE.x, FRAME_SIZE.y, FRAME_SIZE.x, FRAME_SIZE.y]


func _index_for(time: float) -> int:
	return clampi(int(roundf(time / maxf(interval, 0.001))), 0, int(ceilf(duration / maxf(interval, 0.001))))


func _tile_covers(time: float) -> bool:
	if not tile_ready:
		return false
	if tile_times.is_empty():
		return true
	var thresh := maxf(interval * 1.6, 3.0)
	return _tiles.nearest_time_gap(time) <= thresh


func frame(time: float, requester: Object = null) -> Texture2D:
	if requester != null and request_owner != requester:
		stop()
		request_owner = requester
	if path.is_empty():
		return null
	var index := _index_for(time)
	if exact_textures.has(index):
		_touch(index)
		return exact_textures[index]
	if _tile_covers(time):
		if _tiles.nearest_time_gap(time) > 0.75:
			if desired != index:
				desired = index
				wanted_at = Time.get_ticks_msec()
			set_process(true)
		return _tiles.tile_frame(time, generation, _enable_process)
	_ensure_tiles()
	_tiles.note_scrub_activity()
	if desired != index:
		desired = index
		wanted_at = Time.get_ticks_msec()
	set_process(true)
	var use_native := MediaProbeNative.available()
	if not use_native and not exact_absent.has(index):
		exact_absent[index] = true
		if not ((pid > 0 or is_instance_valid(frame_job)) and active == index and not active_quick) and FileAccess.file_exists(_file(index, false)):
			var loaded := _load_frame(index, false)
			if loaded != null:
				return loaded
	if quick_textures.has(index):
		_touch(index)
		return quick_textures[index]
	if not use_native and not quick_absent.has(index):
		quick_absent[index] = true
		if not ((pid > 0 or is_instance_valid(frame_job)) and active == index and active_quick) and FileAccess.file_exists(_file(index, true)):
			var loaded_q := _load_frame(index, true)
			if loaded_q != null:
				return loaded_q
	if tile_ready:
		var tf := _tiles.tile_frame(time, generation, _enable_process)
		if tf != null:
			return tf
	return _nearest_cached(time, maxf(interval * 6.0, 8.0))


func frame_is_precise(time: float) -> bool:
	if path.is_empty():
		return false
	if _tile_covers(time):
		return not _tiles.peek_nearest(time, maxf(interval * 1.6, 3.0)).is_empty()
	var index := _index_for(time)
	return exact_textures.has(index) or quick_textures.has(index)


func _nearest_cached(time: float, max_gap: float) -> Texture2D:
	var best_tex: Texture2D
	var best_dist := max_gap
	var tile_hit := _tiles.peek_nearest(time, best_dist)
	if not tile_hit.is_empty():
		best_tex = tile_hit["texture"]
		best_dist = float(tile_hit["distance"])
	for idx: int in exact_textures.keys():
		var d := absf(float(idx) * interval - time)
		if d < best_dist:
			best_dist = d
			best_tex = exact_textures[idx]
	for idx: int in quick_textures.keys():
		var d := absf(float(idx) * interval - time)
		if d < best_dist:
			best_dist = d
			best_tex = quick_textures[idx]
	return best_tex


func _enable_process() -> void:
	set_process(true)


func _ensure_tiles() -> void:
	if tile_ready or tile_failed or tile_stage > 0 or path.is_empty() or tile_dir.is_empty():
		return
	_finish_prune()
	var immediate := _tiles.ensure(path, duration, filter, tile_dir, generation)
	if immediate:
		ready_for.emit(path)
	else:
		set_process(true)


func _process(_delta: float) -> void:
	var was_tile_ready := tile_ready
	var tile_updated := _tiles.poll(path, filter, generation)
	var desired_sec := float(desired) * interval if desired >= 0 else -1.0
	if tile_updated and not path.is_empty():
		var relevant := (not was_tile_ready and tile_ready) or (tile_ready and desired >= 0) or (desired >= 0 and not exact_textures.has(desired) and not quick_textures.has(desired) and _tiles.nearest_any_gap(desired_sec) <= maxf(interval * 6.0, 8.0))
		if relevant:
			ready_for.emit(path)
	var tile_exact := tile_ready and (desired < 0 or (_tile_covers(desired_sec) and _tiles.nearest_time_gap(desired_sec) <= 0.75))
	if tile_exact:
		if pid > 0 or is_instance_valid(frame_job):
			_cancel()
		desired = -1
		if not _tiles.has_work():
			set_process(false)
		return
	if path.is_empty() and pid <= 0 and not is_instance_valid(frame_job) and not _tiles.has_work():
		set_process(false)
		return
	if pid > 0:
		if not OS.is_process_running(pid):
			var finished := active
			var was_quick := active_quick
			pid = -1
			active = -1
			_tiles.set_on_demand_busy(false)
			var file := _file(finished, was_quick)
			if FileAccess.file_exists(file) and FileAccess.get_size(file) > 0:
				if _load_frame(finished, was_quick) == null:
					_mark_failed(finished, was_quick)
				else:
					ready_for.emit(path)
			else:
				DirAccess.remove_absolute(file)
				_mark_failed(finished, was_quick)
			_report_error(finished, was_quick)
		elif Time.get_ticks_msec() - started > JOB_TIMEOUT_MSEC:
			_mark_failed(active, active_quick)
			Log.warn("seek preview timed out at %.2f s: %s" % [active * interval, path])
			_cancel()
		elif desired != active and Time.get_ticks_msec() - wanted_at >= SETTLE_MSEC and (not active_quick or Time.get_ticks_msec() - started >= CANCEL_STALE_MSEC):
			_cancel()
	elif is_instance_valid(frame_job) and desired != active and Time.get_ticks_msec() - wanted_at >= SETTLE_MSEC and (not active_quick or Time.get_ticks_msec() - started >= CANCEL_STALE_MSEC):
		_cancel()
	var exact_exhausted := desired >= 0 and failed_exact.has(desired) and int(attempts.get("%d:false" % desired, 0)) >= MAX_ATTEMPTS
	if pid > 0 or is_instance_valid(frame_job) or desired < 0 or exact_textures.has(desired) or _waiting_on_failure(desired, false):
		if pid <= 0 and not is_instance_valid(frame_job) and not _tiles.has_work() and (desired < 0 or exact_exhausted):
			set_process(false)
		return
	var elapsed := Time.get_ticks_msec() - wanted_at
	var quick_ready := quick_textures.has(desired) or _tile_covers(desired_sec)
	if not quick_ready and not _waiting_on_failure(desired, true):
		_start(desired, true)
	elif elapsed >= REFINE_MSEC or (not _tile_covers(desired_sec) and failed_quick.has(desired)):
		_start(desired, false)


func _start(index: int, quick: bool) -> void:
	var use_native := MediaProbeNative.available()
	var file := "" if use_native else _file(index, quick)
	if not use_native and FileAccess.file_exists(file):
		if _load_frame(index, quick) != null:
			ready_for.emit(path)
			return
	active = index
	active_quick = quick
	var key := "%d:%s" % [index, quick]
	attempts[key] = int(attempts.get(key, 0)) + 1
	var seconds := minf(float(index) * interval, maxf(duration - 0.05, 0.0))
	if use_native:
		started = Time.get_ticks_msec()
		_tiles.set_on_demand_busy(true)
		_tiles.note_scrub_activity()
		var req_path := path
		var req_filter := filter
		var job := BackgroundTask.start(func(_token: RefCounted) -> Dictionary:
			var img := MediaProbeNative.extract_frame(req_path, "", seconds, req_filter, FRAME_SIZE, false, true, false, not quick, 0.9)
			return {"ok": img != null, "image": img}
		, JOB_TIMEOUT_MSEC / 1000.0)
		frame_job = job
		job.completed.connect(func(result: Dictionary) -> void:
			if frame_job != job or path != req_path:
				return
			frame_job = null
			active = -1
			_tiles.set_on_demand_busy(false)
			var img: Image = result.get("image")
			if img != null and not img.is_empty():
				_store_frame_image(index, quick, img)
				ready_for.emit(path)
			else:
				_mark_failed(index, quick))
		return
	_tiles.set_on_demand_busy(true)
	pid = Shell.spawn(QUICK_SCRIPT if quick else EXACT_SCRIPT, [path, file, "%.3f" % seconds, filter, file + ".log"])
	started = Time.get_ticks_msec()
	if pid <= 0:
		_tiles.set_on_demand_busy(false)
		_mark_failed(active, quick)
		Log.warn("seek preview could not start ffmpeg: %s" % path)
		active = -1


func _store_frame_image(index: int, quick: bool, image: Image) -> Texture2D:
	var texture := ImageTexture.create_from_image(image)
	attempts.erase("%d:%s" % [index, quick])
	if quick:
		failed_quick.erase(index)
		quick_textures[index] = texture
	else:
		failed_exact.erase(index)
		exact_textures[index] = texture
		quick_textures.erase(index)
	_touch(index)
	while texture_order.size() > MAX_TEXTURES:
		var oldest: int = texture_order.pop_front()
		exact_textures.erase(oldest)
		quick_textures.erase(oldest)
		exact_absent.erase(oldest)
		quick_absent.erase(oldest)
	return texture


func _report_error(index: int, quick: bool) -> void:
	var log_path := _file(index, quick) + ".log"
	if FileAccess.file_exists(log_path):
		var detail := FileAccess.get_file_as_string(log_path).strip_edges()
		if not detail.is_empty():
			Log.warn("seek preview ffmpeg at %.2f s: %s" % [index * interval, detail.substr(0, 500)])
		DirAccess.remove_absolute(log_path)


func _load_frame(index: int, quick: bool) -> Texture2D:
	var file := _file(index, quick)
	var image := Image.load_from_file(file)
	if image == null or image.is_empty():
		DirAccess.remove_absolute(file)
		return null
	return _store_frame_image(index, quick, image)


func _file(index: int, quick: bool) -> String:
	return output_dir.path_join("%d%s.jpg" % [index, "-fast" if quick else ""])


func _mark_failed(index: int, quick: bool) -> void:
	if quick:
		failed_quick[index] = Time.get_ticks_msec()
	else:
		failed_exact[index] = Time.get_ticks_msec()
	state_changed.emit()


func _touch(index: int) -> void:
	texture_order.erase(index)
	texture_order.append(index)


func _cancel() -> void:
	_tiles.set_on_demand_busy(false)
	if is_instance_valid(frame_job):
		frame_job.cancel()
	frame_job = null
	if pid > 0:
		if OS.is_process_running(pid):
			OS.kill(pid)
		if active >= 0:
			DirAccess.remove_absolute(_file(active, active_quick))
			DirAccess.remove_absolute(_file(active, active_quick) + ".log")
	pid = -1
	active = -1


func _waiting_on_failure(index: int, quick: bool) -> bool:
	var failures: Dictionary = failed_quick if quick else failed_exact
	if not failures.has(index):
		return false
	var key := "%d:%s" % [index, quick]
	if int(attempts.get(key, 0)) >= MAX_ATTEMPTS:
		return true
	return Time.get_ticks_msec() - int(failures[index]) < RETRY_MSEC


func status(time: float) -> String:
	if not unavailable_reason.is_empty():
		return unavailable_reason
	if path.is_empty():
		return "Loading preview…"
	if frame_is_precise(time):
		return ""
	var index := _index_for(time)
	if int(attempts.get("%d:false" % index, 0)) >= MAX_ATTEMPTS and failed_exact.has(index):
		return "Preview unavailable · reopen to retry"
	return "Loading preview…"
