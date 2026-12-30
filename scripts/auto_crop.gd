extends Node

signal detected(path: String, stereo: int, rect: Vector4)

const MediaProbeNative := preload("res://scripts/media_probe_native.gd")

const PREF_KEY := "auto_crop"
const SAMPLE_POINTS := [0.12, 0.3, 0.5, 0.7, 0.88]
const FRAMES_PER_POINT := 8
const JOB_TIMEOUT_MSEC := 60000
const MIN_CROP := 0.004
const NICE := "15"
const SCAN_SIZE := Vector2i(320, 180)
const LUMA_LIMIT := 24
const SCRIPT := "for t in $3; do nice -n %s ffmpeg -hide_banner -nostats -threads 2 -noaccurate_seek -ss \"$t\" -i \"$1\" -an -sn -dn -frames:v %d -vf \"$4cropdetect=limit=24:round=2:reset=0\" -f null - 2>&1 | grep -o 'crop=[0-9:]*' | tail -n 1; done > \"$2\"; ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 \"$1\" >> \"$2\""

var pid := -1
var job := {}
var job_serial := 0
var _task_id := -1
var _cancel_flag := [false]


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	cancel()


func request(path: String, stereo: int, length: float) -> void:
	cancel()
	var cached: Variant = Library.get_pref(path, PREF_KEY)
	if cached is Dictionary and int(cached.get("stereo", -1)) == stereo:
		var raw_rect: Variant = cached.get("rect", [])
		if raw_rect is Array and raw_rect.size() == 4:
			var values: Array = raw_rect
			var all_finite := true
			for item: Variant in values:
				if not (item is int or item is float) or not is_finite(float(item)):
					all_finite = false
					break
			if all_finite:
				detected.emit(path, stereo, Vector4(float(values[0]), float(values[1]), float(values[2]), float(values[3])))
				return
	if length <= 1.0:
		return
	job_serial += 1
	if MediaProbeNative.available():
		var serial := job_serial
		var cancel_ref := [false]
		_cancel_flag = cancel_ref
		var times := PackedFloat64Array()
		for point: float in SAMPLE_POINTS:
			times.append(length * point)
		Log.info("auto crop: scanning %s" % path.get_file())
		_task_id = WorkerThreadPool.add_task(func() -> void:
			var rect := _scan_native(path, stereo, times, cancel_ref)
			_on_native_done.call_deferred(serial, path, stereo, rect))
		return
	var time_strings := PackedStringArray()
	for point: float in SAMPLE_POINTS:
		time_strings.append("%.2f" % (length * point))
	var pre := ""
	match stereo:
		Settings.Stereo.SIDE_BY_SIDE:
			pre = "crop=iw/2:ih:0:0,"
		Settings.Stereo.OVER_UNDER:
			pre = "crop=iw:ih/2:0:0,"
	var cache_dir := ProjectSettings.globalize_path("user://cache")
	DirAccess.make_dir_recursive_absolute(cache_dir)
	var output := cache_dir.path_join("crop_%s_%d.txt" % [path.md5_text(), job_serial])
	pid = Shell.spawn(SCRIPT % [NICE, FRAMES_PER_POINT], [path, output, " ".join(time_strings), pre])
	if pid <= 0:
		pid = -1
		set_process(false)
		return
	job = {"path": path, "stereo": stereo, "output": output, "started": Time.get_ticks_msec()}
	set_process(true)
	Log.info("auto crop: scanning %s" % path.get_file())


func cancel() -> void:
	job_serial += 1
	_cancel_flag[0] = true
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	var output := str(job.get("output", ""))
	if not output.is_empty():
		DirAccess.remove_absolute(output)
	pid = -1
	job = {}
	set_process(false)


func _on_native_done(serial: int, path: String, stereo: int, rect: Vector4) -> void:
	if _task_id >= 0 and serial == job_serial:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	if serial != job_serial or rect.x < 0.0:
		return
	Library.set_pref(path, PREF_KEY, {"stereo": stereo, "rect": [rect.x, rect.y, rect.z, rect.w]})
	detected.emit(path, stereo, rect)


static func _scan_native(path: String, stereo: int, times: PackedFloat64Array, cancel_ref: Array) -> Vector4:
	var min_x := 1000000
	var min_y := 1000000
	var max_x := -1
	var max_y := -1
	var eye_w := 0
	var eye_h := 0
	var valid_frames := 0
	for t: float in times:
		if cancel_ref[0]:
			return Vector4(-1, -1, -1, -1)
		var img := MediaProbeNative.extract_frame(path, "", t, "", SCAN_SIZE, false, false, false, false, 0.0)
		if img == null or img.is_empty():
			continue
		if img.get_format() != Image.FORMAT_RGB8:
			img.convert(Image.FORMAT_RGB8)
		var w := img.get_width()
		var h := img.get_height()
		var rw := w / 2 if stereo == Settings.Stereo.SIDE_BY_SIDE else w
		var rh := h / 2 if stereo == Settings.Stereo.OVER_UNDER else h
		if rw <= 4 or rh <= 4:
			continue
		eye_w = rw
		eye_h = rh
		var data := img.get_data()
		var stride := w * 3
		var row_thresh := maxi(1, rw / 50)
		var col_thresh := maxi(1, rh / 50)
		var top := 0
		while top < rh:
			var lit := 0
			var row_off := top * stride
			for x in rw:
				var off := row_off + x * 3
				if ((77 * data[off] + 150 * data[off + 1] + 29 * data[off + 2]) >> 8) > LUMA_LIMIT:
					lit += 1
					if lit >= row_thresh:
						break
			if lit >= row_thresh:
				break
			top += 1
		if top >= rh:
			continue
		var bottom := rh - 1
		while bottom > top:
			var lit := 0
			var row_off := bottom * stride
			for x in rw:
				var off := row_off + x * 3
				if ((77 * data[off] + 150 * data[off + 1] + 29 * data[off + 2]) >> 8) > LUMA_LIMIT:
					lit += 1
					if lit >= row_thresh:
						break
			if lit >= row_thresh:
				break
			bottom -= 1
		var left := 0
		while left < rw:
			var lit := 0
			var col_off := left * 3
			for y in range(top, bottom + 1):
				var off := y * stride + col_off
				if ((77 * data[off] + 150 * data[off + 1] + 29 * data[off + 2]) >> 8) > LUMA_LIMIT:
					lit += 1
					if lit >= col_thresh:
						break
			if lit >= col_thresh:
				break
			left += 1
		var right := rw - 1
		while right > left:
			var lit := 0
			var col_off := right * 3
			for y in range(top, bottom + 1):
				var off := y * stride + col_off
				if ((77 * data[off] + 150 * data[off + 1] + 29 * data[off + 2]) >> 8) > LUMA_LIMIT:
					lit += 1
					if lit >= col_thresh:
						break
			if lit >= col_thresh:
				break
			right -= 1
		min_x = mini(min_x, left)
		min_y = mini(min_y, top)
		max_x = maxi(max_x, right)
		max_y = maxi(max_y, bottom)
		valid_frames += 1
	if valid_frames == 0 or eye_w <= 0 or eye_h <= 0 or max_x <= min_x or max_y <= min_y:
		return Vector4(-1, -1, -1, -1)
	var result := Vector4(
		float(min_x) / float(eye_w),
		float(min_y) / float(eye_h),
		float(eye_w - 1 - max_x) / float(eye_w),
		float(eye_h - 1 - max_y) / float(eye_h)
	)
	for axis in 4:
		result[axis] = clampf(result[axis], 0.0, 0.45)
		if result[axis] < MIN_CROP:
			result[axis] = 0.0
	return result


func _process(_delta: float) -> void:
	if pid <= 0:
		set_process(false)
		return
	if OS.is_process_running(pid):
		if Time.get_ticks_msec() - int(job["started"]) > JOB_TIMEOUT_MSEC:
			cancel()
		return
	pid = -1
	set_process(false)
	var finished := job
	job = {}
	var text := FileAccess.get_file_as_string(finished["output"])
	DirAccess.remove_absolute(finished["output"])
	var rect := parse(text, int(finished["stereo"]))
	if rect.x < 0.0:
		return
	Library.set_pref(finished["path"], PREF_KEY, {"stereo": finished["stereo"], "rect": [rect.x, rect.y, rect.z, rect.w]})
	detected.emit(finished["path"], finished["stereo"], rect)


static func parse(text: String, stereo: int) -> Vector4:
	var lines := text.strip_edges().split("\n", false)
	if lines.is_empty():
		return Vector4(-1, -1, -1, -1)
	var size_parts := lines[lines.size() - 1].split(",")
	if size_parts.size() < 2:
		return Vector4(-1, -1, -1, -1)
	var frame := Vector2(float(size_parts[0]), float(size_parts[1]))
	if stereo == Settings.Stereo.SIDE_BY_SIDE:
		frame.x = floorf(frame.x / 2.0)
	elif stereo == Settings.Stereo.OVER_UNDER:
		frame.y = floorf(frame.y / 2.0)
	if frame.x <= 0.0 or frame.y <= 0.0:
		return Vector4(-1, -1, -1, -1)
	var union := Rect2()
	var found := false
	for line in lines:
		if not line.begins_with("crop="):
			continue
		var values := line.trim_prefix("crop=").split(":")
		if values.size() != 4:
			continue
		var rect := Rect2(float(values[2]), float(values[3]), float(values[0]), float(values[1]))
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		union = rect if not found else union.merge(rect)
		found = true
	if not found:
		return Vector4(-1, -1, -1, -1)
	var result := Vector4(union.position.x / frame.x, union.position.y / frame.y, 1.0 - union.end.x / frame.x, 1.0 - union.end.y / frame.y)
	for axis in 4:
		result[axis] = clampf(result[axis], 0.0, 0.45)
		if result[axis] < MIN_CROP:
			result[axis] = 0.0
	return result
