extends SceneTree

var checks := 0
var failures := 0
var main: Node
var player: Node
var screen: Node


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func _run() -> void:
	var heavy := OS.get_environment("VPX_TEST_HEAVY_VIDEO")
	var forced_hw_only := OS.get_environment("VPX_TEST_FORCED_HW_ONLY") == "1"
	var timeout_sec := 60 if (not heavy.is_empty() or forced_hw_only) else 30
	create_timer(timeout_sec).timeout.connect(func() -> void:
		printerr("FAIL: hw_fallback timeout")
		quit(2)
	)
	_check_wiring()
	var settings := root.get_node("Settings")
	settings.last_file = ""
	settings.last_directory = ""
	settings.prefer_desktop = true
	settings.auto_crop = false
	settings.resume_playback = false
	settings.hide_menu_on_play = false
	settings.music_visualizer = false
	settings.immersive_music_visualizer = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	player = main.player
	screen = main.screen
	_check_binder_sync()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].is_empty() and FileAccess.file_exists(args[0]):
		await _check_synthetic(args[0])
	if args.size() > 1 and not args[1].is_empty() and FileAccess.file_exists(args[1]):
		await _check_black_10bit(args[1])
	if not heavy.is_empty() and FileAccess.file_exists(heavy):
		if forced_hw_only:
			await _check_forced_hw(heavy)
		else:
			await _check_real_videos(heavy)
	await _retire_player()
	main.free()
	print("RESULT: hw_fallback checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check_wiring() -> void:
	check(FileAccess.file_exists("res://addons/ffmpeg/hw-fallback.patch"), "hw-fallback.patch exists")
	var linux_build := FileAccess.get_file_as_string("res://packaging/linux/build-appimage.sh")
	var win_build := FileAccess.get_file_as_string("res://packaging/windows/build-windows.sh")
	check(linux_build.contains("hw-fallback.patch"), "linux build script applies hw-fallback.patch")
	check(win_build.contains("hw-fallback.patch"), "windows build script applies hw-fallback.patch")
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var init_pos := main_src.find("func _init_xr()")
	var next_pos := main_src.find("\nfunc ", init_pos + 1)
	var init_body := main_src.substr(init_pos, next_pos - init_pos) if init_pos >= 0 and next_pos > init_pos else ""
	check(main_src.contains("VPX_XR_HW_ENCODE"), "main.gd defines VPX_XR_HW_ENCODE")
	check(init_body.contains("XR_HW_ENCODE_ENV"), "_init_xr sets XR_HW_ENCODE_ENV")
	check(init_body.contains("XRRuntimeName"), "_init_xr checks XRRuntimeName fallback")
	check(main_src.contains("VPX_XR_HW_ENCODE_AUTO"), "main.gd tracks VPX_XR_HW_ENCODE_AUTO")
	check(not init_body.contains("unset_environment(XR_HW_ENCODE_ENV)"), "_init_xr does not unset XR_HW_ENCODE_ENV")
	for rt in ["wivrn", "alvr", "virtualdesktop", "steamlink"]:
		check(init_body.contains("\"" + rt + "\""), "_init_xr checks runtime " + rt)


func _check_binder_sync() -> void:
	var binder_cls := load("res://scripts/screen_frame_binder.gd")
	var binder: RefCounted = binder_cls.new()
	check(not binder_cls.is_semiplanar_format(0), "rgba8 is not semiplanar")
	check(not binder_cls.is_semiplanar_format(1), "yuv420p is not semiplanar")
	check(not binder_cls.is_semiplanar_format(2), "yuva420p is not semiplanar")
	check(binder_cls.is_semiplanar_format(3), "nv12 is semiplanar")
	check(binder_cls.is_semiplanar_format(4), "p016 is semiplanar")
	check(not binder_cls.is_semiplanar_format(5), "yuv420p16 is not semiplanar")
	check(not binder_cls.is_semiplanar_format(6), "unknown format 6 is not semiplanar")
	var test_mat := ShaderMaterial.new()
	test_mat.shader = load("res://shaders/screen.gdshader")
	binder_cls.apply_format(test_mat, {"format": 4, "semiplanar": binder_cls.is_semiplanar_format(4), "sample_scale": 65535.0 / (1023.0 * 64.0)}, false)
	check(bool(test_mat.get_shader_parameter("semiplanar")), "apply_format sets semiplanar true for p016")
	check(binder._needs_frame_info(false, 10, false, 3), "new playback triggers info refresh")
	binder._info = {"format": 3, "hardware": true}
	binder._info_serial = 10
	binder._fmt = 3
	binder._has_mips = false
	check(not binder._needs_frame_info(true, 11, false, 3), "unchanged frame skips info refresh")
	check(binder._needs_frame_info(true, 11, false, 1), "format change triggers info refresh")
	check(binder._needs_frame_info(true, 11, false, 3, false, true), "sample_scale change triggers info refresh")
	check(binder._needs_frame_info(true, 64, false, 3), "periodic serial boundary triggers info refresh")
	check(binder._needs_frame_info(true, 65, false, 3), "crossed serial boundary triggers info refresh")
	check(not binder._sync_player_decode(player, {"format": 3, "hardware": true}, false), "new playback syncs hw without switch flag")
	check(player.hardware_decoding and player.pixel_format_name() == "nv12", "binder sets player hw and format nv12")
	check(binder._sync_player_decode(player, {"format": 1, "hardware": false}, true), "mid-stream hw to sw flips")
	check(not player.hardware_decoding and player.pixel_format_name() == "yuv420p" and int(player.frame_info.get("format", -1)) == 1, "binder updates player to sw yuv420p")
	check(not binder._sync_player_decode(player, {"format": 1, "hardware": false}, true), "repeated sw frame does not flip")
	check(binder._sync_player_decode(player, {"format": 3, "hardware": true}, true), "mid-stream sw to hw flips")
	check(player.hardware_decoding and player.pixel_format_name() == "nv12", "binder updates player back to hw nv12")
	check(not binder._sync_player_decode(player, {"format": 5, "hardware": false}, false), "replacement playback updates without switch flag")
	check(not player.hardware_decoding and player.pixel_format_name() == "yuv420p10", "binder updates player to sw yuv420p10")
	player.frame_info = {}
	player.hardware_decoding = false


func _open_with_env(path: String, env_mode: String, force_sw := false) -> bool:
	var settings := root.get_node("Settings")
	settings.decode_mode = settings.DecodeMode.HARDWARE if env_mode == "hw" else (settings.DecodeMode.SOFTWARE if env_mode == "sw" else settings.DecodeMode.AUTO)
	player.software_retry = false
	OS.set_environment("VPX_DECODE", env_mode)
	OS.unset_environment("VPX_DECODE_SETTING")
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	return await player.open(path, {"software": force_sw, "paused": false})


func _sync_once() -> void:
	if DisplayServer.get_name() == "headless":
		screen._on_frame_pre_draw()


func _check_synthetic(fixture: String) -> void:
	var headless := DisplayServer.get_name() == "headless"
	for mode in ["auto", "sw"]:
		var opened := await _open_with_env(fixture, mode, mode == "sw")
		check(opened, "synthetic fixture opens under VPX_DECODE=" + mode)
		if not opened:
			continue
		var initial_serial: int = player.playback.get_frame_serial()
		var deadline := Time.get_ticks_msec() + 1500
		while Time.get_ticks_msec() < deadline:
			_sync_once()
			await process_frame
			if not headless and player.playback.get_frame_serial() > initial_serial + 2:
				break
		var final_serial: int = player.playback.get_frame_serial()
		check(final_serial > initial_serial if not headless else final_serial >= 0, "synthetic serial advances under " + mode)
		var info: Dictionary = player.playback.get_frame_info()
		check(player.hardware_decoding == bool(info.get("hardware", false)), "player.hardware_decoding matches frame_info under " + mode)
		var expected_fmt: String = player.FORMAT_NAMES.get(int(player.frame_info.get("format", -1)), "—")
		check(player.pixel_format_name() == expected_fmt, "player.pixel_format_name matches frame_info under " + mode)
		if not headless and screen.material != null:
			var binder_cls := load("res://scripts/screen_frame_binder.gd")
			var fmt_id := int(info.get("format", -1))
			var want_semi: bool = binder_cls.is_semiplanar_format(fmt_id)
			check(bool(screen.material.get_shader_parameter("semiplanar")) == want_semi, "shader semiplanar matches format %d under %s" % [fmt_id, mode])
		if mode == "sw":
			check(not player.hardware_decoding and not bool(info.get("hardware", true)), "VPX_DECODE=sw decodes on software")


func _check_black_10bit(fixture: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var settings := root.get_node("Settings")
	settings.hide_menu_on_play = true
	main.process_mode = Node.PROCESS_MODE_ALWAYS
	settings.decode_mode = settings.DecodeMode.HARDWARE
	player.software_retry = false
	OS.set_environment("VPX_DECODE", "hw")
	OS.unset_environment("VPX_DECODE_SETTING")
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	var opened: bool = await player.open(fixture, {"software": false, "paused": true})
	check(opened, "black 10-bit fixture opens paused under VPX_DECODE=hw")
	if not opened:
		main.process_mode = Node.PROCESS_MODE_DISABLED
		return
	if main.get("panel") != null:
		main.panel.close()
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if player.playback != null and player.playback.get_frame_serial() >= 1:
			break
	for _i in range(4):
		await process_frame
	var fstate_before: Dictionary = player.playback.get_frame_state()
	var info: Dictionary = player.playback.get_frame_info()
	var fmt_id := int(info.get("format", -1))
	var binder_cls := load("res://scripts/screen_frame_binder.gd")
	var want_semi: bool = binder_cls.is_semiplanar_format(fmt_id)
	var hw_before := bool(fstate_before.get("hardware", false))
	if bool(info.get("hardware", false)):
		check(fmt_id == binder_cls.FMT_P016, "black 10-bit hw decodes to p016 (got %d)" % fmt_id)
	check(fstate_before.has("semiplanar") and bool(fstate_before["semiplanar"]) == want_semi, "frame_state exposes semiplanar=%s for format %d" % [str(want_semi), fmt_id])
	check(fstate_before.has("sample_scale") and float(fstate_before["sample_scale"]) > 1.0, "frame_state exposes 10-bit sample_scale")
	check(bool(screen.material.get_shader_parameter("semiplanar")) == want_semi, "black 10-bit shader semiplanar matches format %d" % fmt_id)
	var s0: int = player.playback.get_frame_serial()
	player.seek_to(0.02, false)
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if player.playback != null and player.playback.get_frame_serial() > s0:
			break
	for _i in range(6):
		await process_frame
	var fstate_after: Dictionary = player.playback.get_frame_state()
	check(int(fstate_after.get("format", -1)) == int(fstate_before.get("format", -1)), "cached seek preserves per-set format (%s -> %s)" % [str(fstate_before.get("format")), str(fstate_after.get("format"))])
	check(bool(fstate_after.get("semiplanar", false)) == want_semi, "cached seek preserves semiplanar=%s" % str(want_semi))
	check(bool(fstate_after.get("hardware", false)) == hw_before and player.hardware_decoding == hw_before, "cached seek preserves hardware state without spurious switch")
	check(is_equal_approx(float(fstate_after.get("sample_scale", 0.0)), float(fstate_before.get("sample_scale", -1.0))), "cached seek preserves per-set sample_scale")
	check(bool(screen.material.get_shader_parameter("semiplanar")) == want_semi, "cached seek keeps shader semiplanar=%s" % str(want_semi))
	var img: Image = root.get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var max_rgb := 0.0
	for y in range(int(h * 0.25), int(h * 0.75), 8):
		for x in range(int(w * 0.25), int(w * 0.75), 8):
			var c := img.get_pixel(x, y)
			max_rgb = maxf(max_rgb, maxf(c.r, maxf(c.g, c.b)))
	check(max_rgb < 0.05, "black 10-bit hw video renders black after cached seek (max_rgb=%.3f fmt=%d)" % [max_rgb, fmt_id])
	main.process_mode = Node.PROCESS_MODE_DISABLED
	settings.hide_menu_on_play = false


func _log_state(label: String, elapsed_s: float, fps: float) -> void:
	var info: Dictionary = player.playback.get_frame_info() if player.playback != null else {}
	print("%s t=%.2fs fps=%.1f tier=%d hw=%s fmt=%s player_hw=%s player_fmt=%s" % [
		label, elapsed_s, fps, int(info.get("adaptive_tier", 0)),
		str(bool(info.get("hardware", false))), str(info.get("format", -1)),
		str(player.hardware_decoding), player.pixel_format_name(),
	])


func _check_forced_hw(heavy: String) -> void:
	var opened := await _open_with_env(heavy, "hw", false)
	check(opened, "heavy video opens under forced VPX_DECODE=hw")
	if not opened:
		return
	var start := Time.get_ticks_msec()
	var next_log := start + 1000
	var last_serial: int = player.playback.get_frame_serial()
	var last_log := start
	var stayed_hw := true
	while Time.get_ticks_msec() - start < 5000 and player.playback != null:
		_sync_once()
		await process_frame
		if player.playback == null:
			break
		var info: Dictionary = player.playback.get_frame_info()
		if not bool(info.get("hardware", false)):
			stayed_hw = false
		var now := Time.get_ticks_msec()
		if now >= next_log:
			var cur_serial: int = player.playback.get_frame_serial()
			var dt := maxf(float(now - last_log) / 1000.0, 0.001)
			_log_state("FORCED_HW", float(now - start) / 1000.0, float(cur_serial - last_serial) / dt)
			last_serial = cur_serial
			last_log = now
			next_log += 1000
	check(stayed_hw, "forced VPX_DECODE=hw never auto-switches to sw")


func _check_real_videos(heavy: String) -> void:
	var opened := await _open_with_env(heavy, "auto", false)
	check(opened, "heavy video opens under VPX_DECODE=auto")
	if not opened:
		return
	var start := Time.get_ticks_msec()
	var next_log := start + 1000
	var last_log := start
	var last_serial: int = player.playback.get_frame_serial()
	var switched_msec := -1
	var serial_at_switch := 0
	var hw_fmt := -1
	var sw_fmt := -1
	var hw_tier2_seen := false
	var sw_tier2_seen := false
	while Time.get_ticks_msec() - start < 14000 and player.playback != null:
		_sync_once()
		await process_frame
		if player.playback == null:
			break
		var now := Time.get_ticks_msec()
		var info: Dictionary = player.playback.get_frame_info()
		var hw_now := bool(info.get("hardware", false))
		var tier_now := int(info.get("adaptive_tier", 0))
		if hw_now:
			hw_fmt = int(info.get("format", -1))
			if tier_now >= 2:
				hw_tier2_seen = true
		else:
			switched_msec = now - start
			serial_at_switch = player.playback.get_frame_serial()
			_log_state("HEAVY_SWITCH", float(switched_msec) / 1000.0, 0.0)
			break
		if now >= next_log:
			var cur_serial: int = player.playback.get_frame_serial()
			var dt := maxf(float(now - last_log) / 1000.0, 0.001)
			_log_state("HEAVY_AUTO", float(now - start) / 1000.0, float(cur_serial - last_serial) / dt)
			last_serial = cur_serial
			last_log = now
			next_log += 1000
	check(switched_msec >= 0, "heavy video auto-switches to sw within 14s (switched_msec=%d)" % switched_msec)
	var sw_ready_msec := -1
	if switched_msec >= 0 and player.playback != null:
		var sw_wait_start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - sw_wait_start < 2500 and player.playback != null:
			_sync_once()
			await process_frame
			if player.playback == null:
				break
			var rinfo: Dictionary = player.playback.get_frame_info()
			if not bool(rinfo.get("hardware", false)) and int(rinfo.get("adaptive_tier", 0)) >= 2:
				sw_tier2_seen = true
			var cur_fmt := int(player.frame_info.get("format", -1))
			if not player.hardware_decoding and player.playback.get_frame_serial() > serial_at_switch and (hw_fmt < 0 or cur_fmt != hw_fmt):
				sw_fmt = cur_fmt
				sw_ready_msec = Time.get_ticks_msec() - sw_wait_start
				break
	check(sw_ready_msec >= 0, "sw renders first frame within 2.5s of switch (sw_ready_msec=%d)" % sw_ready_msec)
	var post_start := Time.get_ticks_msec()
	var post_serial_start: int = player.playback.get_frame_serial() if player.playback != null else 0
	while Time.get_ticks_msec() - post_start < 7000 and player.playback != null:
		_sync_once()
		await process_frame
		if player.playback == null:
			break
		var pinfo: Dictionary = player.playback.get_frame_info()
		if not bool(pinfo.get("hardware", false)) and int(pinfo.get("adaptive_tier", 0)) >= 2:
			sw_tier2_seen = true
	var post_dt := maxf(float(Time.get_ticks_msec() - post_start) / 1000.0, 0.001)
	var final_serial: int = player.playback.get_frame_serial() if player.playback != null else post_serial_start
	var final_fps := float(final_serial - post_serial_start) / post_dt
	_log_state("HEAVY_FINAL", float(Time.get_ticks_msec() - start) / 1000.0, final_fps)
	print("HEAVY_TIERS hw_tier2_seen=%s sw_tier2_seen=%s switched_msec=%d sw_ready_msec=%d hw_fmt=%d sw_fmt=%d" % [str(hw_tier2_seen), str(sw_tier2_seen), switched_msec, sw_ready_msec, hw_fmt, sw_fmt])
	check(not hw_tier2_seen, "heavy video avoids bogus hw tier 2 before switch")
	check(not sw_tier2_seen, "heavy video avoids bogus sw tier 2 after switch")
	var final_info: Dictionary = player.playback.get_frame_info() if player.playback != null else {}
	check(not bool(final_info.get("hardware", true)) and not player.hardware_decoding, "heavy video stays on sw and player.hardware_decoding agrees")
	check(final_fps >= 50.0, "heavy video sustains >=50 fps after sw fallback (got %.1f)" % final_fps)
	var heavy2 := OS.get_environment("VPX_TEST_HEAVY_VIDEO_2")
	var reopen_target := heavy2 if (not heavy2.is_empty() and FileAccess.file_exists(heavy2)) else heavy
	var reopened := await _open_with_env(reopen_target, "auto", false)
	check(reopened, "heavy video reopens under VPX_DECODE=auto")
	if reopened:
		var reopen_info: Dictionary = player.playback.get_frame_info()
		check(not bool(reopen_info.get("hardware", true)) and not player.hardware_decoding, "reopened heavy video starts immediately on sw")
	var normal := OS.get_environment("VPX_TEST_NORMAL_VIDEO")
	if not normal.is_empty() and FileAccess.file_exists(normal):
		var normal_opened := await _open_with_env(normal, "auto", false)
		check(normal_opened, "normal video opens under VPX_DECODE=auto")
		if normal_opened:
			var n_start := Time.get_ticks_msec()
			var stayed_hw := true
			while Time.get_ticks_msec() - n_start < 3000 and player.playback != null:
				_sync_once()
				await process_frame
				if player.playback == null:
					break
				if not bool(player.playback.get_frame_info().get("hardware", false)):
					stayed_hw = false
			_log_state("NORMAL_AUTO", float(Time.get_ticks_msec() - n_start) / 1000.0, 0.0)
			check(stayed_hw and player.hardware_decoding, "normal video stays on hw")


func _retire_player() -> void:
	player._retire_stream()
	player.stream = null
	player.playback = null
	player.playback_state.clear()
	var deadline := Time.get_ticks_msec() + 2000
	while not player.retired_streams.is_empty() and Time.get_ticks_msec() < deadline:
		player._process(0.0)
		await process_frame
	check(player.retired_streams.is_empty(), "retired decoder is released")
	player.current_path = ""
