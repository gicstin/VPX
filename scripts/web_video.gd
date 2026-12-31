extends Node

signal install_finished(ok: bool, message: String)
signal probed

const TOOL_DIR := "user://tools"
const TOOL_NAME := "yt-dlp"
const DOWNLOAD_URL := "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux"
const WINDOWS_TOOL_NAME := "yt-dlp.exe"
const WINDOWS_DOWNLOAD_URL := "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe"
const DENO_DOWNLOAD_URL := "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-unknown-linux-gnu.zip"
const WINDOWS_DENO_DOWNLOAD_URL := "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip"
const FORMAT := "bv*+ba/b"
const JOB_TIMEOUT_MSEC := 45000
const DIRECT_EXTENSIONS := ["mp4", "mkv", "webm", "mov", "m4v", "ts", "m3u8", "mpd", "avi", "wmv", "flv", "mpg", "mpeg", "jpg", "jpeg", "png", "webp", "jxl"] + VPXPlayer.AUDIO_EXTENSIONS
const RESOLVE_SCRIPT := "if [ -n \"$6\" ]; then exec nice -n 5 \"$1\" -J --ignore-config --no-playlist --socket-timeout 15 --retries 1 --js-runtimes \"$6\" -f \"$2\" \"$3\" > \"$4\" 2> \"$5\"; else exec nice -n 5 \"$1\" -J --ignore-config --no-playlist --socket-timeout 15 --retries 1 -f \"$2\" \"$3\" > \"$4\" 2> \"$5\"; fi"

var tool_path := ""
var runtime_path := ""
var download_stage := "tool"
var jobs := {}
var download: HTTPRequest
var install_message := ""
var link_probe: HTTPRequest
var probe_serial := 0
var job_serial := 0
var _runtime_probe_task := -1
var _tool_probe_result := ""
var _runtime_probe_result := ""
var _probe_done := false


func _ready() -> void:
	set_process(false)
	_runtime_probe_task = WorkerThreadPool.add_task(func() -> void:
		_tool_probe_result = find_tool()
		_runtime_probe_result = find_runtime()
		_finish_probe.call_deferred())


func _finish_probe() -> void:
	if _probe_done:
		return
	if _runtime_probe_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_runtime_probe_task)
		_runtime_probe_task = -1
	if tool_path.is_empty():
		tool_path = _tool_probe_result
		if not tool_path.is_empty():
			Log.info("web video: %s" % tool_path)
	if runtime_path.is_empty():
		runtime_path = _runtime_probe_result
	_probe_done = true
	probed.emit()


func _ensure_runtime_probed() -> void:
	if _runtime_probe_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_runtime_probe_task)
		_runtime_probe_task = -1
		if tool_path.is_empty():
			tool_path = _tool_probe_result
			if not tool_path.is_empty():
				Log.info("web video: %s" % tool_path)
		if runtime_path.is_empty():
			runtime_path = _runtime_probe_result
		_probe_done = true


func is_probed() -> bool:
	return _probe_done


func status_summary() -> String:
	var has_tool := _probe_done and not tool_path.is_empty()
	var state := ("found" if has_tool else ("downloading…" if is_busy() else "not installed")) if _probe_done else "checking…"
	var text := "Web video links (YouTube, Vimeo …): yt-dlp %s%s" % [state, "\n" + install_message if not install_message.is_empty() else ""]
	if has_tool and runtime_path.is_empty():
		text += "\nYouTube also needs a JavaScript runtime. Install / update web tools to add it."
	return text


static func _which(program: String) -> String:
	var sep := ";" if Shell.is_windows() else ":"
	var names := PackedStringArray([program])
	if Shell.is_windows() and not program.to_lower().ends_with(".exe"):
		names = PackedStringArray([program + ".exe", program])
	for folder: String in OS.get_environment("PATH").split(sep, false):
		for candidate_name: String in names:
			var full := folder.path_join(candidate_name)
			if FileAccess.file_exists(full):
				return full
	return ""


func available() -> bool:
	_ensure_runtime_probed()
	return not tool_path.is_empty()


func find_tool() -> String:
	var local := ProjectSettings.globalize_path(TOOL_DIR.path_join(_tool_name()))
	var candidates := [local, OS.get_environment("HOME").path_join(".local/bin/yt-dlp"), "/usr/bin/yt-dlp", "/usr/local/bin/yt-dlp"]
	for candidate: String in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return _which(_tool_name())


static func _is_private_ipv4(host: String) -> bool:
	var octets := _ipv4_octets(host)
	if octets.size() != 4:
		return false
	if octets[0] == 10 or octets[0] == 127:
		return true
	if octets[0] == 0 and octets[1] == 0 and octets[2] == 0 and octets[3] == 0:
		return true
	if octets[0] == 192 and octets[1] == 168:
		return true
	if octets[0] == 169 and octets[1] == 254:
		return true
	if octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31:
		return true
	return octets[0] == 100 and octets[1] >= 64 and octets[1] <= 127


static func _is_private_ipv6(host: String) -> bool:
	var ip := host.get_slice("%", 0).to_lower()
	if ip.begins_with("::ffff:"):
		return _is_private_ipv4(ip.substr(7))
	if ip == "::1" or ip == "::":
		return true
	var groups := ip.split(":")
	if groups.size() == 8:
		var all_zero := true
		for idx in 7:
			if groups[idx].is_empty() or not groups[idx].is_valid_hex_number(false) or groups[idx].hex_to_int() != 0:
				all_zero = false
				break
		if all_zero and not groups[7].is_empty() and groups[7].is_valid_hex_number(false) and groups[7].hex_to_int() <= 1:
			return true
	var first := ip.get_slice(":", 0)
	if first.is_empty() or not first.is_valid_hex_number(false):
		return false
	var group := first.hex_to_int()
	return (group & 0xfe00) == 0xfc00 or (group & 0xffc0) == 0xfe80


static func _ipv4_octets(host: String) -> PackedInt32Array:
	var parts := host.split(".")
	if parts.size() != 4:
		return PackedInt32Array()
	var octets := PackedInt32Array()
	for part: String in parts:
		if part.is_empty() or part.begins_with("+") or not part.is_valid_int():
			return PackedInt32Array()
		var value := part.to_int()
		if value < 0 or value > 255:
			return PackedInt32Array()
		octets.append(value)
	return octets


static func needs_resolve(url: String) -> bool:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		return false
	var authority := url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	var user_host := authority.get_slice("@", authority.count("@"))
	var host := ""
	if user_host.begins_with("["):
		var close := user_host.find("]")
		if close > 1:
			host = user_host.substr(1, close - 1).to_lower()
			if _is_private_ipv6(host):
				return false
	else:
		host = user_host.get_slice(":", 0).to_lower()
	if host == "localhost" or host.ends_with(".local") or host == "0.0.0.0" or host.begins_with("10.") or host.begins_with("192.168.") or host.begins_with("127."):
		return false
	if _is_private_ipv4(host):
		return false
	var name := url.get_slice("?", 0).get_slice("#", 0).get_file()
	return name.get_extension().to_lower() not in DIRECT_EXTENSIONS


static func canonical_url(url: String) -> String:
	if not is_youtube(url):
		return url
	var parts := url.split("#", true, 1)
	var query := parts[0].split("?", true, 1)
	if query.size() < 2:
		return url
	var path := query[0].substr(query[0].find("://") + 3)
	path = path.substr(path.find("/")) if path.contains("/") else "/"
	if path != "/watch" and not path.begins_with("/shorts/") and not path.begins_with("/live/") and not query[0].contains("youtu.be/"):
		return url
	var kept := PackedStringArray()
	for param: String in query[1].split("&"):
		if param.get_slice("=", 0) not in ["list", "index", "start_radio", "pp"]:
			kept.append(param)
	return query[0] + ("?" + "&".join(kept) if not kept.is_empty() else "") + ("#" + parts[1] if parts.size() > 1 else "")


func probe_stream(url: String) -> Dictionary:
	if is_youtube(url):
		return {}
	probe_serial += 1
	if is_instance_valid(link_probe):
		link_probe.cancel_request()
		link_probe.queue_free()
		link_probe = null
	var serial := probe_serial
	for method in [HTTPClient.METHOD_HEAD, HTTPClient.METHOD_GET]:
		var request := HTTPRequest.new()
		request.timeout = 8.0
		request.max_redirects = 5
		request.body_size_limit = 1
		add_child(request)
		link_probe = request
		var response := {}
		request.request_completed.connect(func(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
			response.merge({"result": result, "code": code, "headers": headers}))
		if request.request(url, [], method) != OK:
			request.queue_free()
			link_probe = null
			return {}
		while response.is_empty() and serial == probe_serial:
			await get_tree().process_frame
		if serial != probe_serial:
			return {}
		link_probe = null
		request.queue_free()
		var code := int(response["code"])
		if method == HTTPClient.METHOD_HEAD and code in [405, 501]:
			continue
		if code < 200 or code >= 300:
			return {}
		return stream_headers(response["headers"])
	return {}


static func stream_headers(headers: PackedStringArray) -> Dictionary:
	var content_type := ""
	var title := ""
	for header: String in headers:
		var key := header.get_slice(":", 0).strip_edges().to_lower()
		var value := header.substr(header.find(":") + 1).strip_edges()
		if key == "content-type":
			content_type = value.get_slice(";", 0).strip_edges().to_lower()
		elif key == "icy-name":
			title = value
	var playlist := content_type in ["audio/mpegurl", "audio/x-mpegurl", "application/vnd.apple.mpegurl", "application/x-mpegurl", "application/dash+xml"]
	var audio := (content_type.begins_with("audio/") and not playlist) or content_type in ["application/ogg", "application/flac", "application/x-flac"]
	if audio or playlist or content_type.begins_with("video/"):
		return {"direct": true, "audio_only": audio, "title": title}
	return {}


static func playlist_only(url: String) -> bool:
	return is_youtube(url) and url.get_slice("?", 0).trim_suffix("/").ends_with("/playlist")


func resolve(url: String, done: Callable) -> void:
	if playlist_only(url):
		done.call({"ok": false, "error": "Open a video from the playlist, then paste its video link"})
		return
	url = canonical_url(url)
	_ensure_runtime_probed()
	if tool_path.is_empty():
		done.call({"ok": false, "error": "yt-dlp is not installed"})
		return
	if is_youtube(url):
		if runtime_path.is_empty():
			done.call({"ok": false, "error": "YouTube needs a JavaScript runtime. Install / update web tools in System → Apps & web."})
			return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://cache"))
	job_serial += 1
	var base := ProjectSettings.globalize_path("user://cache/web_%s_%d" % [url.md5_text(), job_serial])
	var pid := Shell.spawn(RESOLVE_SCRIPT, [tool_path, FORMAT, url, base + ".json", base + ".err", runtime_path])
	if pid <= 0:
		done.call({"ok": false, "error": "cannot start yt-dlp"})
		return
	jobs[pid] = {"url": url, "base": base, "done": done, "started": Time.get_ticks_msec()}
	set_process(true)
	Log.info("web video: resolving %s" % url)


func is_busy() -> bool:
	return not jobs.is_empty() or download != null


func _process(_delta: float) -> void:
	for pid: int in jobs.keys():
		var job: Dictionary = jobs[pid]
		if OS.is_process_running(pid):
			if Time.get_ticks_msec() - int(job["started"]) > JOB_TIMEOUT_MSEC:
				OS.kill(pid)
				jobs.erase(pid)
				DirAccess.remove_absolute(job["base"] + ".json")
				DirAccess.remove_absolute(job["base"] + ".err")
				job["done"].call({"ok": false, "error": "yt-dlp timed out"})
			continue
		jobs.erase(pid)
		var text := FileAccess.get_file_as_string(job["base"] + ".json")
		var error_text := FileAccess.get_file_as_string(job["base"] + ".err").strip_edges()
		DirAccess.remove_absolute(job["base"] + ".json")
		DirAccess.remove_absolute(job["base"] + ".err")
		var result := parse(text)
		if not result["ok"]:
			var lines := error_text.split("\n", false)
			result["error"] = lines[lines.size() - 1].trim_prefix("ERROR: ") if not lines.is_empty() else "no playable video found"
			Log.warn("web video: %s" % result["error"])
		else:
			Log.info("web video: %s (%s)" % [result["title"], "separate audio" if not str(result["audio"]).is_empty() else "single stream"])
		job["done"].call(result)
	if jobs.is_empty():
		set_process(false)


static func parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return {"ok": false}
	var info := data as Dictionary
	var stream := ""
	var audio := ""
	var raw_headers: Variant = info.get("http_headers")
	var headers: Dictionary = raw_headers if raw_headers is Dictionary else {}
	var raw_requested: Variant = info.get("requested_formats")
	var requested: Array = raw_requested if raw_requested is Array else []
	if requested.size() >= 2:
		for format: Variant in requested:
			if not format is Dictionary:
				continue
			if str(format.get("vcodec", "none")) != "none" and stream.is_empty():
				stream = str(format.get("url", ""))
				var format_headers: Variant = format.get("http_headers")
				if format_headers is Dictionary:
					headers = format_headers
			elif str(format.get("acodec", "none")) != "none" and audio.is_empty():
				audio = str(format.get("url", ""))
	if stream.is_empty():
		stream = str(info.get("url", ""))
		audio = ""
	if stream.is_empty():
		return {"ok": false}
	var header_text := ""
	for key: String in headers:
		header_text += "%s: %s\r\n" % [key, headers[key]]
	return {
		"ok": true,
		"stream": stream,
		"audio": audio,
		"headers": header_text,
		"title": str(info.get("title", "")),
		"duration": float(info.get("duration", 0.0)) if info.get("duration") != null else 0.0,
		"thumbnail": str(info.get("thumbnail", "")),
		"start_time": maxf(0.0, float(info.get("start_time", 0.0))) if info.get("start_time") != null else 0.0,
		"width": int(info.get("width", 0)) if info.get("width") != null else 0,
		"height": int(info.get("height", 0)) if info.get("height") != null else 0,
	}


func install() -> void:
	if download != null:
		return
	install_message = ""
	download_stage = "tool"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TOOL_DIR))
	download = HTTPRequest.new()
	download.download_file = ProjectSettings.globalize_path(TOOL_DIR.path_join(_tool_name() + ".part"))
	download.max_redirects = 10
	download.timeout = 60.0
	add_child(download)
	download.request_completed.connect(_on_download_completed)
	var result := download.request(_download_url())
	Log.info("web video: downloading yt-dlp from %s" % _download_url())
	if result != OK:
		_finish_install(false, "download failed to start (%s)" % error_string(result))


func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if download_stage == "runtime":
		_finish_runtime_download(result, code)
		return
	var part := ProjectSettings.globalize_path(TOOL_DIR.path_join(_tool_name() + ".part"))
	var target := ProjectSettings.globalize_path(TOOL_DIR.path_join(_tool_name()))
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(part)
		var reason := "no internet connection" if code == 0 else "HTTP %d" % code
		_finish_install(false, "Could not download yt-dlp: %s" % reason)
		return
	if DirAccess.rename_absolute(part, target) != OK:
		DirAccess.remove_absolute(part)
		_finish_install(false, "Could not install yt-dlp")
		return
	if not Shell.is_windows():
		OS.execute("chmod", ["+x", target])
	var output := []
	if OS.execute(target, ["--version"], output) != 0:
		DirAccess.remove_absolute(target)
		_finish_install(false, "downloaded yt-dlp does not run")
		return
	tool_path = target
	if runtime_path.is_empty():
		_download_runtime()
	else:
		_finish_install(true, "Web video tools ready")


func _finish_install(ok: bool, message: String) -> void:
	if download != null:
		download.queue_free()
		download = null
	Log.info("web video: %s" % message)
	install_message = message
	install_finished.emit(ok, message)


func _tool_name() -> String:
	return WINDOWS_TOOL_NAME if Shell.is_windows() else TOOL_NAME


func _download_url() -> String:
	return WINDOWS_DOWNLOAD_URL if Shell.is_windows() else DOWNLOAD_URL


static func is_youtube(url: String) -> bool:
	var host := url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0).get_slice(":", 0).to_lower()
	return host == "youtu.be" or host == "youtube.com" or host.ends_with(".youtube.com")


func youtube_ready() -> bool:
	_ensure_runtime_probed()
	return available() and not runtime_path.is_empty()


func find_runtime() -> String:
	var local := ProjectSettings.globalize_path(TOOL_DIR.path_join("deno.exe" if Shell.is_windows() else "deno"))
	if FileAccess.file_exists(local) and _supported_runtime("deno", local):
		return "deno:" + local
	for runtime: String in ["deno", "node"]:
		var path := _which(runtime)
		if not path.is_empty() and _supported_runtime(runtime, path):
			return runtime + ":" + path
	return ""


func _download_runtime() -> void:
	if download != null:
		download.queue_free()
	download_stage = "runtime"
	download = HTTPRequest.new()
	download.download_file = ProjectSettings.globalize_path(TOOL_DIR.path_join("deno.zip.part"))
	download.max_redirects = 10
	download.timeout = 60.0
	add_child(download)
	download.request_completed.connect(_on_download_completed)
	var error := download.request(WINDOWS_DENO_DOWNLOAD_URL if Shell.is_windows() else DENO_DOWNLOAD_URL)
	if error != OK:
		_finish_install(false, "Could not start JavaScript runtime download")


func _finish_runtime_download(result: int, code: int) -> void:
	var part := ProjectSettings.globalize_path(TOOL_DIR.path_join("deno.zip.part"))
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(part)
		_finish_install(false, "yt-dlp installed; JavaScript runtime download failed (HTTP %d). Press Install / update to retry." % code)
		return
	var zip := ZIPReader.new()
	var filename := "deno.exe" if Shell.is_windows() else "deno"
	if zip.open(part) != OK or not zip.file_exists(filename):
		zip.close()
		DirAccess.remove_absolute(part)
		_finish_install(false, "JavaScript runtime archive is invalid")
		return
	var bytes := zip.read_file(filename)
	zip.close()
	DirAccess.remove_absolute(part)
	var target := ProjectSettings.globalize_path(TOOL_DIR.path_join(filename))
	if bytes.is_empty():
		_finish_install(false, "Could not save JavaScript runtime")
		return
	var file := FileAccess.open(target + ".part", FileAccess.WRITE)
	if file == null:
		_finish_install(false, "Could not save JavaScript runtime")
		return
	file.store_buffer(bytes)
	file.close()
	if DirAccess.rename_absolute(target + ".part", target) != OK:
		DirAccess.remove_absolute(target + ".part")
		_finish_install(false, "Could not install JavaScript runtime")
		return
	if not Shell.is_windows():
		OS.execute("chmod", ["+x", target])
	if OS.execute(target, ["--version"]) != 0:
		DirAccess.remove_absolute(target)
		_finish_install(false, "JavaScript runtime does not run")
		return
	runtime_path = "deno:" + target
	_finish_install(true, "Web video tools ready")


func _supported_runtime(runtime: String, path: String) -> bool:
	var output := []
	if OS.execute(path, ["--version"], output) != 0 or output.is_empty():
		return false
	var version := RegEx.create_from_string("(?:^|\\s)v?([0-9]+)\\.([0-9]+)").search(str(output[0]))
	if version == null:
		return false
	var major := version.get_string(1).to_int()
	var minor := version.get_string(2).to_int()
	return major >= 22 if runtime == "node" else (major > 2 or (major == 2 and minor >= 3))


func cancel() -> void:
	probe_serial += 1
	if is_instance_valid(link_probe):
		link_probe.cancel_request()
		link_probe.queue_free()
		link_probe = null
	if is_instance_valid(download):
		download.cancel_request()
		download.queue_free()
		download = null
	for pid: int in jobs:
		if OS.is_process_running(pid):
			OS.kill(pid)
		DirAccess.remove_absolute(jobs[pid]["base"] + ".json")
		DirAccess.remove_absolute(jobs[pid]["base"] + ".err")
	jobs.clear()


func _exit_tree() -> void:
	_ensure_runtime_probed()
	cancel()
