extends SceneTree

const SceneGen := preload("res://packaging/checks/content_format_scene.gd")

var Probe: GDScript
var Scanner: GDScript
var Inspector: GDScript

var failures := 0
var checks := 0
var total_ms := 0.0
var max_ms := 0.0
var sample_count := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS: " + label)
	else:
		failures += 1
		printerr("FAIL: " + label)


func frames(n := 3) -> void:
	for i in n:
		await process_frame


func _eval_img(img: Image, label: String, exp_proj: int, exp_stereo: int, exp_alpha := 0, check_swap := false, exp_swap := false) -> void:
	var t0 := Time.get_ticks_usec()
	var verdict: Dictionary = Probe.analyze_images([img], {})
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	total_ms += ms
	max_ms = maxf(max_ms, ms)
	sample_count += 1
	var got_p := int(verdict["projection"])
	var got_s := int(verdict["stereo"])
	var got_a := int(verdict["alpha_mask"])
	var got_sw := bool(verdict["swap_eyes"])
	var m: Dictionary = verdict.get("metrics", {})
	var ok := got_p == exp_proj and got_s == exp_stereo and got_a == exp_alpha and (not check_swap or got_sw == exp_swap)
	check(ok, "%s (%.1f ms | got p=%d s=%d a=%d sw=%s conf=%.2f | want p=%d s=%d a=%d sw=%s | wrap=%.2f polar=%.2f st=%.2f ev=%.2f occ=%.2f)" % [
		label, ms, got_p, got_s, got_a, str(got_sw), float(verdict["confidence"]),
		exp_proj, exp_stereo, exp_alpha, str(exp_swap),
		float(m.get("s_wrap", 0.0)), float(m.get("s_polar", 0.0)),
		float(m.get("stereo_score", 0.0)), float(m.get("swap_ev", 0.0)), float(m.get("swap_occ", 0.0))
	])


func _check_projections_and_stereo() -> void:
	_eval_img(SceneGen.make_format_image(256, 144, 0, 0), "FLAT MONO 16:9", 0, 0)
	_eval_img(SceneGen.make_format_image(224, 168, 0, 0), "FLAT MONO 4:3", 0, 0)
	_eval_img(SceneGen.make_letterboxed(SceneGen.make_format_image(256, 108, 0, 0), 18), "FLAT MONO letterboxed", 0, 0)
	_eval_img(SceneGen.make_format_image(128, 72, 0, 1), "FLAT Full-SBS 32:9", 0, 1)
	var half_sbs := SceneGen.make_format_image(192, 108, 0, 1)
	half_sbs.resize(256, 144, Image.INTERPOLATE_BILINEAR)
	_eval_img(half_sbs, "FLAT Half-SBS 16:9", 0, 1)
	_eval_img(SceneGen.make_format_image(160, 90, 0, 2), "FLAT OU", 0, 2)

	var left_flat := SceneGen.render_eye(128, 128, 0, 0.0)
	var mirror_r := left_flat.duplicate()
	mirror_r.flip_x()
	_eval_img(SceneGen.pack_views(left_flat, mirror_r, 1), "Anti-FP 2D mirrored SBS", 0, 0)
	var alt_r := SceneGen.render_eye(128, 128, 0, 0.0, 180.0, true)
	_eval_img(SceneGen.pack_views(left_flat, alt_r, 1), "Anti-FP 2D split-screen", 0, 0)
	_eval_img(SceneGen.make_vertical_stripes(256, 128), "Anti-FP repeating vertical stripes", 0, 0)

	_eval_img(SceneGen.make_format_image(256, 128, 1, 0), "EQUIRECT_360 MONO 2:1", 1, 0)
	_eval_img(SceneGen.make_format_image(160, 80, 1, 1), "EQUIRECT_360 SBS 4:1", 1, 1)
	_eval_img(SceneGen.make_format_image(192, 96, 1, 2), "EQUIRECT_360 OU 1:1", 1, 2)

	_eval_img(SceneGen.make_format_image(128, 128, 2, 1), "EQUIRECT_180 SBS 2:1", 2, 1)
	_eval_img(SceneGen.make_format_image(128, 128, 2, 2), "EQUIRECT_180 OU 0.5:1", 2, 2)
	_eval_img(SceneGen.make_format_image(160, 160, 2, 0), "EQUIRECT_180 MONO 1:1", 2, 0)

	_eval_img(SceneGen.make_format_image(128, 128, 3, 1), "FISHEYE 180 SBS", 3, 1, 0, true, false)
	_eval_img(SceneGen.make_format_image(128, 128, 3, 2), "FISHEYE 180 OU", 3, 2)
	_eval_img(SceneGen.make_format_image(160, 160, 3, 0), "FISHEYE 180 MONO", 3, 0)

	_eval_img(SceneGen.make_format_image(240, 160, 4, 0), "EAC MONO 3x2", 4, 0)
	_eval_img(SceneGen.make_format_image(144, 96, 4, 1), "EAC SBS 3:1", 4, 1)
	_eval_img(SceneGen.make_format_image(168, 112, 4, 2), "EAC OU 0.75:1", 4, 2)

	_eval_img(SceneGen.make_format_image(240, 160, 5, 0), "CUBEMAP MONO 3x2", 5, 0)
	_eval_img(SceneGen.make_format_image(144, 96, 5, 1), "CUBEMAP SBS 3:1", 5, 1)
	_eval_img(SceneGen.make_format_image(168, 112, 5, 2), "CUBEMAP OU 0.75:1", 5, 2)

	_eval_img(SceneGen.make_format_image(128, 96, 0, 1, false, 0.36), "SWAP FLAT SBS orthodox", 0, 1, 0, true, false)
	_eval_img(SceneGen.make_format_image(128, 96, 0, 1, true, 0.36), "SWAP FLAT SBS swapped", 0, 1, 0, true, true)
	_eval_img(SceneGen.make_format_image(128, 128, 2, 1, false, 0.36), "SWAP 180 SBS orthodox", 2, 1, 0, true, false)
	_eval_img(SceneGen.make_format_image(128, 128, 2, 1, true, 0.36), "SWAP 180 SBS swapped", 2, 1, 0, true, true)
	_eval_img(SceneGen.make_format_image(128, 128, 3, 1, false, 0.36), "SWAP FISHEYE SBS orthodox", 3, 1, 0, true, false)
	_eval_img(SceneGen.make_format_image(128, 128, 3, 1, true, 0.36), "SWAP FISHEYE SBS swapped", 3, 1, 0, true, true)

	_eval_img(SceneGen.make_packed_corners(128, 128), "ALPHA PACKED_CORNERS", 3, 1, 1)
	_eval_img(SceneGen.make_stacked_alpha(SceneGen.make_format_image(128, 128, 2, 1)), "ALPHA STACKED_BELOW + 180 SBS", 2, 1, 2)


func _check_binary_scanner_and_cache(tmp_dir: String) -> void:
	Scanner.clear_memory_cache()
	var xmp_360 := "<x:xmpmeta><rdf:RDF><rdf:Description GPano:ProjectionType=\"equirectangular\" GPano:FullPanoWidthPixels=\"4096\" GPano:CroppedAreaImageWidthPixels=\"4096\" GPano:FullPanoHeightPixels=\"2048\" GPano:CroppedAreaImageHeightPixels=\"2048\"/></rdf:RDF></x:xmpmeta>"
	var p360 := tmp_dir.path_join("flat_2d_fake.bin")
	var f1 := FileAccess.open(p360, FileAccess.WRITE)
	f1.store_buffer(PackedByteArray([0xff, 0xd8, 0xff, 0xe1]))
	f1.store_string(xmp_360)
	f1.close()
	var m360: Dictionary = Scanner.scan_file(p360)
	var d360: Dictionary = load("res://scripts/format_detector.gd").format_from_metadata(m360)
	check(int(d360["projection"]) == 1 and str(m360.get("source_hint", "")) == "GPano XMP", "GPano XMP 360 detected from bytes")

	var xmp_180 := "<x:xmpmeta><rdf:RDF><rdf:Description GPano:ProjectionType=\"equirectangular\" GPano:FullPanoWidthPixels=\"4096\" GPano:CroppedAreaImageWidthPixels=\"2048\" GPano:FullPanoHeightPixels=\"2048\" GPano:CroppedAreaImageHeightPixels=\"2048\"/></rdf:RDF></x:xmpmeta>"
	var p180 := tmp_dir.path_join("photo_360_fake.bin")
	var f2 := FileAccess.open(p180, FileAccess.WRITE)
	f2.store_string(xmp_180)
	f2.close()
	var m180: Dictionary = Scanner.scan_file(p180)
	var d180: Dictionary = load("res://scripts/format_detector.gd").format_from_metadata(m180)
	check(int(d180["projection"]) == 2 and is_equal_approx(float(d180["equirect_fov"]), 180.0), "GPano XMP cropped 180 detected from bytes")

	var xmp_gs := "<x:xmpmeta><rdf:RDF><rdf:Description GSpherical:Spherical=\"true\" GSpherical:ProjectionType=\"equirectangular\" GSpherical:StereoMode=\"left-right\"/></rdf:RDF></x:xmpmeta>"
	var pgs := tmp_dir.path_join("plain_mono_fake.bin")
	var fgs := FileAccess.open(pgs, FileAccess.WRITE)
	fgs.store_string(xmp_gs)
	fgs.close()
	var mgs: Dictionary = Scanner.scan_file(pgs)
	var dgs: Dictionary = load("res://scripts/format_detector.gd").format_from_metadata(mgs)
	check(int(dgs["projection"]) == 1 and int(dgs["stereo"]) == 1, "GSpherical XMP 360 SBS detected from bytes")

	var pcanon := tmp_dir.path_join("normal_flat.bin")
	var fc := FileAccess.open(pcanon, FileAccess.WRITE)
	fc.store_string("ftypmp42....Canon EOS R5 C RF5.2mm F2.8 L DUAL FISHEYE....")
	fc.close()
	var mcanon: Dictionary = Scanner.scan_file(pcanon)
	var dcanon: Dictionary = load("res://scripts/format_detector.gd").format_from_metadata(mcanon)
	check(int(dcanon["projection"]) == 3 and int(dcanon["stereo"]) == 1 and is_equal_approx(float(dcanon["fov"]), 190.0), "Canon RF5.2mm detected as Fisheye 190 SBS")

	var fp1: String = Scanner.fingerprint(pcanon)
	Scanner.put_cached(fp1, {"projection": 3, "stereo": 1, "swap_eyes": false, "fisheye_fov": 190.0, "equirect_fov": 180.0, "alpha_mask": 0, "confidence": 0.98, "reason": "Picture geometry"})
	var renamed := tmp_dir.path_join("totally_different_360_OU.mp4")
	DirAccess.copy_absolute(pcanon, renamed)
	var t0 := Time.get_ticks_usec()
	var fp2: String = Scanner.fingerprint(renamed)
	var hit: Dictionary = Scanner.get_cached(fp2)
	var cache_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	check(fp1 == fp2 and int(hit.get("projection", -1)) == 3 and int(hit.get("stereo", -1)) == 1 and cache_ms < 2.0, "Content-hash cache survives rename (%.3f ms)" % cache_ms)

	var flat_imgs := [SceneGen.make_format_image(256, 144, 0, 0)]
	var stale_meta := {"spherical": {"projection": "equirectangular"}, "source_hint": "Embedded metadata"}
	var reconciled: Dictionary = Probe.analyze_images(flat_imgs, stale_meta)
	check(int(reconciled["projection"]) == 0 and str(reconciled["reason"]).contains("verified"), "Stale 360 metadata overridden by strong flat geometry (got p=%d reason=%s)" % [int(reconciled["projection"]), str(reconciled["reason"])])

	var multi_xmp := "<x:xmpmeta><rdf:RDF><rdf:Description dc:creator=\"cam\"/></rdf:RDF></x:xmpmeta><x:xmpmeta><rdf:RDF><rdf:Description GPano:ProjectionType=\"equirectangular\" GPano:FullPanoWidthPixels=\"4096\" GPano:CroppedAreaImageWidthPixels=\"4096\"/></rdf:RDF></x:xmpmeta>"
	var pmx := tmp_dir.path_join("multi_xmp.bin")
	var fmx := FileAccess.open(pmx, FileAccess.WRITE)
	fmx.store_string(multi_xmp)
	fmx.close()
	var mmx: Dictionary = Scanner.scan_file(pmx)
	check(mmx.has("spherical") and str(mmx.get("source_hint", "")) == "GPano XMP", "Second XMP packet parsed when first lacks GPano")

	var attr_xmp := "<x:xmpmeta><rdf:RDF><rdf:Description><GSpherical:Spherical rdf:datatype=\"http://www.w3.org/2001/XMLSchema#boolean\">true</GSpherical:Spherical><GSpherical:ProjectionType rdf:parseType=\"Literal\">equirectangular</GSpherical:ProjectionType></rdf:Description></rdf:RDF></x:xmpmeta>"
	var pattr := tmp_dir.path_join("attr_xmp.bin")
	var fattr := FileAccess.open(pattr, FileAccess.WRITE)
	fattr.store_string(attr_xmp)
	fattr.close()
	var mattr: Dictionary = Scanner.scan_file(pattr)
	check(mattr.has("spherical"), "XMP tag with XML attributes parsed")

	var false_xmp := "<x:xmpmeta><rdf:RDF><rdf:Description GSpherical:Spherical=\"false\" GSpherical:ProjectionType=\"equirectangular\"/></rdf:RDF></x:xmpmeta>"
	var pfalse := tmp_dir.path_join("false_xmp.bin")
	var ffalse := FileAccess.open(pfalse, FileAccess.WRITE)
	ffalse.store_string(false_xmp)
	ffalse.close()
	check(Scanner.scan_file(pfalse).is_empty(), "GSpherical:Spherical=false ignored")

	var img_alpha_insp: Dictionary = Inspector.inspect(pmx, 2.0, {}, "", 2, null, 2, 1, 0, 180.0, true, false, false, 0, 180.0, {"projection": 2, "stereo": 1, "alpha_mask": 2, "reason": "Picture geometry"})
	check(int(img_alpha_insp["detected_alpha"]) == 0, "FormatInspector forces alpha_mask NONE for images")

	var Fusion := load("res://scripts/content_format_fusion.gd")
	var fake_eac_frame := {"informative": true, "weight": 1.0, "alpha": {"mode": 0, "confidence": 0.9}, "stereo": {"stereo": 1, "confidence": 0.95, "score": 0.5, "swap": {"valid": true, "swap_evidence": 0.9, "occ_score": -0.4}}, "proj": {"logits": PackedFloat32Array([-5.0, -5.0, -5.0, -5.0, 9.0, -5.0]), "s_wrap": 0.0, "s_polar": 0.0, "fov": 180.0}}
	var eac_fused: Dictionary = Fusion.fuse_frames([fake_eac_frame], {})
	check(int(eac_fused["projection"]) == 4 and not bool(eac_fused["swap_eyes"]), "EAC disables pix_swap")

	var fake_erp180_frame := {"informative": true, "weight": 1.0, "alpha": {"mode": 0, "confidence": 0.9}, "stereo": {"stereo": 1, "confidence": 0.95, "score": 0.5, "swap": {"valid": false}}, "proj": {"logits": PackedFloat32Array([-5.0, -5.0, 3.0, 1.0, -5.0, -5.0]), "s_wrap": 0.1, "s_polar": 0.5, "fov": 180.0}}
	var soft_fused: Dictionary = Fusion.fuse_frames([fake_erp180_frame], mcanon)
	check(bool(mcanon.get("soft_fisheye", false)) and int(soft_fused["projection"]) == 2, "Canon RF5.2mm soft_fisheye yields to visual ERP180")

	var half_logits: PackedFloat32Array = Fusion.score_logits(1.0, {"cont": 0.0}, {"cont": 0.0}, 1.0, 1.0, 1.0, 1.0, 1.0, {"is_circle": false}, {"s_wrap": 0.8}, {"s_polar": 0.45, "erp_bow": 0.05, "vert_bow": 0.0, "h_weight": 10.0, "v_weight": 10.0}, 1.0, 0, 1)
	check(half_logits[1] > half_logits[0] and half_logits[1] > half_logits[2], "Half-SBS 360 logits favor EQUIRECT_360")


func _encode_mp4(img: Image, out_path: String, black_intro_sec := 0.0) -> bool:
	var png := out_path + ".png"
	img.save_png(png)
	var args: Array = []
	if black_intro_sec > 0.0:
		args = [
			"-y", "-f", "lavfi", "-i", "color=c=black:s=%dx%d:r=10:d=%.1f" % [img.get_width(), img.get_height(), black_intro_sec],
			"-loop", "1", "-t", "2.0", "-i", png,
			"-filter_complex", "[0:v]setsar=1[v0];[1:v]fps=10,setsar=1[v1];[v0][v1]concat=n=2:v=1:a=0[out]",
			"-map", "[out]", "-c:v", "libx264", "-g", "10", "-pix_fmt", "yuv420p", out_path
		]
	else:
		args = ["-y", "-loop", "1", "-t", "1.5", "-i", png, "-r", "10", "-c:v", "libx264", "-g", "10", "-pix_fmt", "yuv420p", out_path]
	var code := OS.execute("ffmpeg", args, [], true)
	DirAccess.remove_absolute(png)
	return code == 0 and FileAccess.file_exists(out_path)


func _open_and_wait_probe(main: Node, path: String, exp_proj: int, exp_stereo: int, exp_alpha: int, exp_swap: bool, label: String) -> void:
	var settings := root.get_node("Settings")
	var t0 := Time.get_ticks_msec()
	var opened_ok: bool = await main.player.open(path)
	check(opened_ok, "Opened " + path.get_file())
	var deadline := Time.get_ticks_msec() + 6000
	while main.player.probe_wanted and Time.get_ticks_msec() < deadline:
		await process_frame
	await frames(2)
	var elapsed := Time.get_ticks_msec() - t0
	var insp: Dictionary = Inspector.inspect(path, main.player.aspect_ratio(), main.player.stream_metadata, "", 0, null, settings.projection, settings.stereo, settings.alpha_mask, settings.fisheye_fov, false, false, false, 1 if settings.swap_eyes else 0, settings.equirect_fov, main.player.detected_content_format)
	var ok: bool = settings.projection == exp_proj and settings.stereo == exp_stereo and settings.alpha_mask == exp_alpha and (exp_stereo == 0 or settings.swap_eyes == exp_swap) and int(insp["detected_proj"]) == exp_proj and int(insp["detected_stereo"]) == exp_stereo
	check(ok, "LIVE %s (%d ms | got p=%d s=%d a=%d sw=%s reason=%s | want p=%d s=%d a=%d sw=%s)" % [
		label, elapsed, settings.projection, settings.stereo, settings.alpha_mask, str(settings.swap_eyes),
		str(insp["detected_reason"]), exp_proj, exp_stereo, exp_alpha, str(exp_swap)
	])


func _check_live_mp4_pipeline(tmp_dir: String) -> void:
	var flat_mp4 := tmp_dir.path_join("fake_360_SBS_FISHEYE200.mp4")
	var fish_mp4 := tmp_dir.path_join("flat_2d_black_intro.mp4")
	var erp180_mp4 := tmp_dir.path_join("normal_movie.mp4")
	var stacked_mp4 := tmp_dir.path_join("fake_OU.mp4")
	check(_encode_mp4(SceneGen.make_format_image(256, 144, 0, 0), flat_mp4), "Encoded misleading FLAT MP4")
	check(_encode_mp4(SceneGen.make_format_image(128, 128, 3, 1), fish_mp4, 1.5), "Encoded black-intro FISHEYE SBS MP4")
	check(_encode_mp4(SceneGen.make_format_image(128, 128, 2, 1), erp180_mp4), "Encoded misleading 180 SBS MP4")
	check(_encode_mp4(SceneGen.make_stacked_alpha(SceneGen.make_format_image(128, 128, 2, 1)), stacked_mp4), "Encoded misleading STACKED_BELOW MP4")

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(6)
	var settings := root.get_node("Settings")
	settings.hide_menu_on_play = false
	settings.auto_detect = true
	await _open_and_wait_probe(main, flat_mp4, 0, 0, 0, false, "fake_360_SBS_FISHEYE200.mp4 -> FLAT MONO")
	await _open_and_wait_probe(main, fish_mp4, 3, 1, 0, false, "flat_2d_black_intro.mp4 -> FISHEYE SBS")
	await _open_and_wait_probe(main, erp180_mp4, 2, 1, 0, false, "normal_movie.mp4 -> 180 SBS")
	await _open_and_wait_probe(main, stacked_mp4, 2, 1, 2, false, "fake_OU.mp4 -> STACKED_BELOW + 180 SBS")
	var pano_png := tmp_dir.path_join("flat_2d_photo.png")
	SceneGen.make_format_image(256, 128, 1, 0).save_png(pano_png)
	var opened_img: bool = await main.player.open(pano_png)
	check(opened_img, "Opened flat_2d_photo.png")
	var img_deadline := Time.get_ticks_msec() + 4000
	while main.player.probe_wanted and Time.get_ticks_msec() < img_deadline:
		await process_frame
	await frames(2)
	check(settings.projection == 1 and settings.stereo == 0, "LIVE flat_2d_photo.png -> 360 MONO (got p=%d s=%d)" % [settings.projection, settings.stereo])
	main.queue_free()
	await frames(2)


func _run() -> void:
	if not load("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	var tmp_dir := OS.get_data_dir().path_join("content_fmt_test")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	Probe = load("res://scripts/content_format_probe.gd")
	Scanner = load("res://scripts/file_format_scanner.gd")
	Inspector = load("res://scripts/format_inspector.gd")
	_check_projections_and_stereo()
	_check_binary_scanner_and_cache(tmp_dir)
	await _check_live_mp4_pipeline(tmp_dir)
	var avg_ms := total_ms / maxf(float(sample_count), 1.0)
	check(avg_ms < 30.0, "Average CPU analysis time < 30 ms (%.1f ms)" % avg_ms)
	print("content_format_detection: %d checks, %d failures (avg %.1f ms, max %.1f ms across %d frames)" % [checks, failures, avg_ms, max_ms, sample_count])
	quit(1 if failures > 0 else 0)
