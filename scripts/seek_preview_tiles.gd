extends RefCounted

const MediaProbeNative := preload("res://scripts/media_probe_native.gd")
const PROBE_SCRIPT := "exec nice -n 15 ffprobe -v error -select_streams v:0 -skip_frame nokey -show_entries frame=pts_time -of csv=p=0 \"$1\" > \"$2\" 2> \"$3\""
const TILE_SCRIPT := "exec nice -n 15 ffmpeg -v error -nostdin -y -threads 1 -skip_frame nokey -i \"$1\" -map 0:v:0 -an -sn -dn -fps_mode passthrough -vf \"$2\" -q:v 3 \"$3\" 2> \"$4\""
const TARGET_TILES := 64
const TILE_MAX := 160
const TILE_PROBE_MSEC := 60000
const TILE_JOB_MSEC := 600000
const MAX_TEXTURES := 96
const FRAME_SIZE := Vector2i(448, 252)

var tile_dir := ""
var tile_ready := false
var tile_failed := false
var tile_stage := 0
var tile_pid := -1
var tile_started := 0
var tile_times: Array[float] = []
var tile_files := PackedStringArray()
var tile_textures := {}
var tile_order: Array[int] = []
var tile_probe_times: Array[float] = []
var tile_step := 1
var _mutex := Mutex.new()
var _pending := {}
var _failed_indices := {}
var _pending_ensure := {}
var _decoded: Array[Dictionary] = []
var _decode_tasks: Array[int] = []
var _build_task := -1
var _build_cancelled := false
var _build_finished := false
var _build_ok := false
var _build_gen := 0
var _on_demand_busy := false
var _busy_until_msec := 0
var _stream_times: Array[float] = []
var _stream_files := PackedStringArray()
var _stream_textures := {}


func set_on_demand_busy(busy: bool) -> void:
	_mutex.lock()
	_on_demand_busy = busy
	_mutex.unlock()


func note_scrub_activity(cooldown_msec := 400) -> void:
	_mutex.lock()
	_busy_until_msec = maxi(_busy_until_msec, Time.get_ticks_msec() + cooldown_msec)
	_mutex.unlock()


func _is_cancelled() -> bool:
	_mutex.lock()
	var c := _build_cancelled
	_mutex.unlock()
	return c


func _is_busy() -> bool:
	_mutex.lock()
	var b := _on_demand_busy or Time.get_ticks_msec() < _busy_until_msec
	_mutex.unlock()
	return b


func clear() -> void:
	cancel()
	tile_dir = ""
	tile_ready = false
	tile_failed = false
	tile_times.clear()
	tile_files = PackedStringArray()
	tile_textures.clear()
	tile_order.clear()
	tile_probe_times.clear()
	_stream_times.clear()
	_stream_files = PackedStringArray()
	_stream_textures.clear()
	_failed_indices.clear()
	_mutex.lock()
	_pending.clear()
	_decoded.clear()
	_build_finished = false
	_build_ok = false
	_busy_until_msec = 0
	_mutex.unlock()


func shutdown() -> void:
	cancel()
	if _build_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1
	for task_id in _decode_tasks:
		WorkerThreadPool.wait_for_task_completion(task_id)
	_decode_tasks.clear()


func cancel() -> void:
	_pending_ensure.clear()
	_mutex.lock()
	_build_cancelled = true
	_mutex.unlock()
	if _build_task >= 0 and WorkerThreadPool.is_task_completed(_build_task):
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1
	if tile_pid > 0:
		if OS.is_process_running(tile_pid):
			OS.kill(tile_pid)
		tile_pid = -1
	tile_stage = 0


func has_work() -> bool:
	_mutex.lock()
	var pending_non_empty := not _pending.is_empty() or not _decoded.is_empty() or _build_finished
	_mutex.unlock()
	return tile_stage > 0 or tile_pid > 0 or _build_task >= 0 or not _decode_tasks.is_empty() or not _pending_ensure.is_empty() or pending_non_empty


func ensure(video_path: String, duration: float, filter: String, dir_path: String, gen: int) -> bool:
	if tile_ready or tile_failed or tile_stage > 0 or video_path.is_empty() or dir_path.is_empty():
		return false
	tile_dir = dir_path
	DirAccess.make_dir_recursive_absolute(tile_dir)
	var manifest := tile_dir.path_join("tiles.json")
	if FileAccess.file_exists(manifest):
		if _read_manifest(manifest):
			return true
	if _build_task >= 0:
		if WorkerThreadPool.is_task_completed(_build_task):
			WorkerThreadPool.wait_for_task_completion(_build_task)
			_build_task = -1
		else:
			_pending_ensure = {"path": video_path, "duration": duration, "filter": filter, "dir": dir_path, "gen": gen}
			return false
	_pending_ensure.clear()
	PerfHelpers.clear_dir(tile_dir)
	tile_started = Time.get_ticks_msec()
	if MediaProbeNative.available():
		tile_stage = 2
		_stream_times.clear()
		_stream_files = PackedStringArray()
		_stream_textures.clear()
		_mutex.lock()
		_build_cancelled = false
		_build_finished = false
		_build_ok = false
		_build_gen = gen
		_mutex.unlock()
		var req_path := video_path
		var req_dur := duration
		var req_filter := filter
		var req_dir := tile_dir
		_build_task = WorkerThreadPool.add_task(func() -> void:
			_run_native_strip(req_path, req_dur, req_filter, req_dir, gen))
		return false
	tile_stage = 1
	tile_pid = Shell.spawn(PROBE_SCRIPT, [video_path, tile_dir.path_join("keyframes.txt"), tile_dir.path_join("probe.log")])
	if tile_pid <= 0:
		_fail("probe could not start", video_path)
	return false


func _run_native_strip(video_path: String, duration: float, filter: String, dir_path: String, gen: int) -> void:
	if _is_cancelled():
		return
	var kf := MediaProbeNative.list_keyframes(video_path)
	if _is_cancelled():
		return
	var use_exact := kf.size() < 2
	var samples := _pick_samples(kf, duration)
	if samples.is_empty():
		_finish_native_build(gen, false)
		return
	var order := _coarse_to_fine_order(samples.size())
	var produced := 0
	for slot in order:
		if _is_cancelled():
			return
		while _is_busy() and not _is_cancelled():
			OS.delay_msec(25)
		if _is_cancelled():
			return
		var sec := samples[slot]
		var fname := "%05d.jpg" % slot
		var out_path := dir_path.path_join(fname)
		var img := MediaProbeNative.extract_frame(video_path, out_path, sec, filter, FRAME_SIZE, false, true, false, use_exact, 0.88)
		if _is_cancelled():
			return
		if img != null and not img.is_empty():
			produced += 1
			_mutex.lock()
			_decoded.append({"gen": gen, "stream": true, "time": sec, "file": fname, "image": img})
			_mutex.unlock()
	_finish_native_build(gen, produced > 0)


func _finish_native_build(gen: int, ok: bool) -> void:
	_mutex.lock()
	if not _build_cancelled and _build_gen == gen:
		_build_finished = true
		_build_ok = ok
	_mutex.unlock()


static func _pick_samples(kf: PackedFloat64Array, duration: float) -> Array[float]:
	var out: Array[float] = []
	var safe_end := maxf(duration - 0.1, 0.0)
	if kf.size() >= 2:
		var count := mini(kf.size(), TARGET_TILES)
		var last_idx := -1
		for i in count:
			var idx := roundi(float(i) * float(kf.size() - 1) / float(maxi(count - 1, 1)))
			if idx == last_idx:
				continue
			last_idx = idx
			out.append(clampf(float(kf[idx]), 0.0, safe_end))
		return out
	var count := clampi(int(ceilf(duration / 2.5)), 6, TARGET_TILES)
	for i in count:
		var frac := float(i) / float(maxi(count - 1, 1))
		out.append(clampf(frac * safe_end, 0.0, safe_end))
	return out


static func _coarse_to_fine_order(count: int) -> Array[int]:
	var order: Array[int] = []
	if count <= 0:
		return order
	var seen := {}
	var add_idx := func(i: int) -> void:
		if i >= 0 and i < count and not seen.has(i):
			seen[i] = true
			order.append(i)
	add_idx.call(0)
	add_idx.call(count - 1)
	if count > 2:
		add_idx.call(count / 2)
	var segments := 2
	while order.size() < count:
		var added := false
		var step := float(count - 1) / float(segments * 2)
		for k in range(1, segments * 2, 2):
			var idx := roundi(step * float(k))
			if idx >= 0 and idx < count and not seen.has(idx):
				seen[idx] = true
				order.append(idx)
				added = true
		segments *= 2
		if not added:
			for i in count:
				add_idx.call(i)
			break
	return order


func poll(video_path: String, filter: String, gen: int) -> bool:
	var updated := false
	for i in range(_decode_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_decode_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_decode_tasks[i])
			_decode_tasks.remove_at(i)
	if _build_task >= 0 and WorkerThreadPool.is_task_completed(_build_task):
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1
	_mutex.lock()
	var batch := _decoded.duplicate()
	_decoded.clear()
	var done_flag := _build_finished
	var done_ok := _build_ok
	var done_gen := _build_gen
	if done_flag:
		_build_finished = false
	_mutex.unlock()
	for item in batch:
		if int(item["gen"]) != gen:
			continue
		if bool(item.get("stream", false)):
			var img: Image = item["image"]
			if img != null and not img.is_empty():
				_insert_stream_tile(float(item["time"]), str(item["file"]), ImageTexture.create_from_image(img))
				updated = true
			continue
		if not tile_ready:
			continue
		var idx: int = item["index"]
		_pending.erase(idx)
		var img: Image = item["image"]
		if img == null or img.is_empty():
			_failed_indices[idx] = true
			if bool(item["primary"]):
				tile_ready = false
				tile_failed = true
				PerfHelpers.clear_dir(tile_dir)
			continue
		tile_textures[idx] = ImageTexture.create_from_image(img)
		tile_order.erase(idx)
		tile_order.append(idx)
		while tile_order.size() > MAX_TEXTURES:
			tile_textures.erase(tile_order.pop_front())
		updated = true
	if done_flag and done_gen == gen:
		if done_ok and not _stream_times.is_empty():
			tile_times = _stream_times.duplicate()
			tile_files = _stream_files.duplicate()
			tile_textures.clear()
			tile_order.clear()
			for i in tile_files.size():
				var fname := tile_files[i]
				if _stream_textures.has(fname):
					tile_textures[i] = _stream_textures[fname]
					tile_order.append(i)
			while tile_order.size() > MAX_TEXTURES:
				tile_textures.erase(tile_order.pop_front())
			_stream_times.clear()
			_stream_files = PackedStringArray()
			_stream_textures.clear()
			_write_manifest()
			tile_stage = 0
			tile_ready = true
			updated = true
		elif not tile_ready:
			_fail("native extraction produced no frames", video_path)
	if tile_stage > 0 and tile_pid > 0:
		if _poll_shell(video_path, filter):
			updated = true
	if _build_task < 0 and not _pending_ensure.is_empty():
		var req := _pending_ensure
		_pending_ensure = {}
		if int(req["gen"]) == gen:
			if ensure(str(req["path"]), float(req["duration"]), str(req["filter"]), str(req["dir"]), gen):
				updated = true
	return updated


func _insert_stream_tile(sec: float, fname: String, tex: Texture2D) -> void:
	var pos := 0
	while pos < _stream_times.size() and _stream_times[pos] < sec:
		pos += 1
	_stream_times.insert(pos, sec)
	_stream_files.insert(pos, fname)
	_stream_textures[fname] = tex


func _poll_shell(video_path: String, filter: String) -> bool:
	if OS.is_process_running(tile_pid):
		var limit := TILE_PROBE_MSEC if tile_stage == 1 else TILE_JOB_MSEC
		if Time.get_ticks_msec() - tile_started > limit:
			cancel()
			_fail("timed out", video_path)
		return false
	tile_pid = -1
	if tile_stage == 1:
		_start_shell_extract(video_path, filter)
		return false
	return _finish_shell_tiles(video_path)


func _start_shell_extract(video_path: String, filter: String) -> void:
	var probe_file := tile_dir.path_join("keyframes.txt")
	tile_probe_times.clear()
	if FileAccess.file_exists(probe_file):
		for line in FileAccess.get_file_as_string(probe_file).split("\n"):
			var stripped := line.strip_edges()
			if not stripped.is_empty():
				var tok := stripped.get_slice(",", 0)
				if tok.is_valid_float():
					var val := tok.to_float()
					if is_finite(val):
						tile_probe_times.append(val)
		DirAccess.remove_absolute(probe_file)
	DirAccess.remove_absolute(tile_dir.path_join("probe.log"))
	if tile_probe_times.size() < 2:
		_fail("no keyframes found", video_path)
		return
	tile_stage = 2
	tile_started = Time.get_ticks_msec()
	tile_step = maxi(int(ceilf(tile_probe_times.size() / float(TILE_MAX))), 1)
	var tile_filter := filter if tile_step == 1 else "select=not(mod(n\\,%d)),%s" % [tile_step, filter]
	tile_pid = Shell.spawn(TILE_SCRIPT, [video_path, tile_filter, tile_dir.path_join("%05d.jpg"), tile_dir.path_join("extract.log")])
	if tile_pid <= 0:
		_fail("extract could not start", video_path)


func _finish_shell_tiles(video_path: String) -> bool:
	DirAccess.remove_absolute(tile_dir.path_join("extract.log"))
	var files := PackedStringArray()
	var dir := DirAccess.open(tile_dir)
	if dir != null:
		for fname in dir.get_files():
			if fname.ends_with(".jpg"):
				files.append(fname)
	files.sort()
	if files.is_empty() or tile_probe_times.is_empty():
		_fail("no tiles kept", video_path)
		return false
	var expected := ceili(tile_probe_times.size() / float(tile_step))
	tile_times.clear()
	tile_files = PackedStringArray()
	if files.size() == expected:
		for index in files.size():
			tile_times.append(tile_probe_times[mini(index * tile_step, tile_probe_times.size() - 1)])
			tile_files.append(files[index])
	else:
		var span_end := tile_probe_times[tile_probe_times.size() - 1]
		var span_start := tile_probe_times[0]
		for index in files.size():
			var frac := float(index) / float(maxi(files.size() - 1, 1))
			tile_times.append(lerpf(span_start, span_end, frac))
			tile_files.append(files[index])
	tile_probe_times.clear()
	_write_manifest()
	tile_stage = 0
	tile_ready = true
	return true


func _fail(reason: String, video_path: String) -> void:
	tile_stage = 0
	tile_failed = true
	Log.warn("preview tiles %s: %s" % [reason, video_path])


func _write_manifest() -> void:
	if tile_dir.is_empty() or tile_times.is_empty():
		return
	var file := FileAccess.open(tile_dir.path_join("tiles.json"), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"times": tile_times, "files": tile_files}))
	file.close()


func _read_manifest(manifest: String) -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
	if not parsed is Dictionary:
		return false
	var times: Variant = parsed.get("times", [])
	var files: Variant = parsed.get("files", [])
	if not times is Array or not files is Array or times.is_empty() or times.size() != files.size():
		return false
	var next_times: Array[float] = []
	var next_files := PackedStringArray()
	var prev := -INF
	for index in times.size():
		var raw_t: Variant = times[index]
		var raw_f: Variant = files[index]
		if not (raw_t is float or raw_t is int) or not (raw_f is String):
			return false
		var t := float(raw_t)
		var f: String = raw_f
		if not is_finite(t) or t < prev or f.is_empty() or f.get_file() != f or f in [".", ".."] or "\\" in f or "/" in f:
			return false
		prev = t
		next_times.append(t)
		next_files.append(f)
	tile_times = next_times
	tile_files = next_files
	tile_ready = true
	return true


func tile_frame(time: float, gen: int, start_process: Callable) -> Texture2D:
	var index := _nearest_index(tile_times, time)
	if index < 0:
		tile_ready = false
		tile_failed = true
		PerfHelpers.clear_dir(tile_dir)
		return null
	if tile_textures.has(index):
		tile_order.erase(index)
		tile_order.append(index)
		_queue_decode(index + 1, false, gen, start_process)
		_queue_decode(index - 1, false, gen, start_process)
		_queue_decode(index + 2, false, gen, start_process)
		_queue_decode(index - 2, false, gen, start_process)
		return tile_textures[index]
	_queue_decode(index, true, gen, start_process)
	_queue_decode(index + 1, false, gen, start_process)
	_queue_decode(index - 1, false, gen, start_process)
	for offset in [1, -1, 2, -2, 3, -3]:
		if tile_textures.has(index + offset):
			return tile_textures[index + offset]
	return null


func peek_nearest(time: float, max_gap := INF) -> Dictionary:
	if tile_ready and not tile_times.is_empty():
		var idx := _nearest_index(tile_times, time)
		if idx >= 0:
			var dist := absf(tile_times[idx] - time)
			if dist <= max_gap and tile_textures.has(idx):
				return {"texture": tile_textures[idx], "time": tile_times[idx], "distance": dist}
			for offset: int in [1, -1, 2, -2, 3, -3]:
				var j: int = idx + offset
				if j >= 0 and j < tile_times.size() and tile_textures.has(j):
					var d := absf(tile_times[j] - time)
					if d <= max_gap:
						return {"texture": tile_textures[j], "time": tile_times[j], "distance": d}
	if not _stream_times.is_empty():
		var sidx := _nearest_index(_stream_times, time)
		if sidx >= 0:
			var sd := absf(_stream_times[sidx] - time)
			var fname := _stream_files[sidx]
			if sd <= max_gap and _stream_textures.has(fname):
				return {"texture": _stream_textures[fname], "time": _stream_times[sidx], "distance": sd}
	return {}


func nearest_time_gap(time: float) -> float:
	if tile_ready and not tile_times.is_empty():
		var idx := _nearest_index(tile_times, time)
		if idx >= 0:
			return absf(tile_times[idx] - time)
	return INF


func nearest_any_gap(time: float) -> float:
	var gap := nearest_time_gap(time)
	if not _stream_times.is_empty():
		var sidx := _nearest_index(_stream_times, time)
		if sidx >= 0:
			gap = minf(gap, absf(_stream_times[sidx] - time))
	return gap


func _queue_decode(index: int, primary: bool, gen: int, start_process: Callable) -> void:
	if index < 0 or index >= tile_files.size() or tile_textures.has(index) or _pending.has(index) or _failed_indices.has(index):
		return
	var file_path := tile_dir.path_join(tile_files[index])
	_pending[index] = true
	if start_process.is_valid():
		start_process.call()
	var m := _mutex
	var out := _decoded
	var task_id := WorkerThreadPool.add_task(func() -> void:
		var img := Image.load_from_file(file_path)
		m.lock()
		out.append({"gen": gen, "stream": false, "index": index, "image": img, "primary": primary})
		m.unlock())
	_decode_tasks.append(task_id)


static func _nearest_index(times: Array[float], time: float) -> int:
	if times.is_empty():
		return -1
	var low := 0
	var high := times.size() - 1
	while low < high:
		var middle := (low + high) / 2
		if times[middle] < time:
			low = middle + 1
		else:
			high = middle
	if low > 0 and absf(times[low - 1] - time) <= absf(times[low] - time):
		return low - 1
	return low
