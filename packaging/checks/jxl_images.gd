extends SceneTree

const PanoramaFiles := preload("res://scripts/panorama_files.gd")
const FormatDetector := preload("res://scripts/format_detector.gd")
const MediaProbeNative := preload("res://scripts/media_probe_native.gd")
const RadioMetadata := preload("res://scripts/radio_metadata.gd")
const FileFormatScanner := preload("res://scripts/file_format_scanner.gd")

var failures := 0
var checks := 0
var directory := ""


func _initialize() -> void:
	if not preload("res://packaging/checks/isolated_data.gd").verify():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)


func _run_cmd(exe: String, args: Array) -> int:
	var out: Array = []
	return OS.execute(exe, PackedStringArray(args), out, true)


func _encode_jxl(src: String, dst: String, extra: Array = []) -> bool:
	var args := [src, dst]
	args.append_array(extra)
	var rc := _run_cmd("cjxl", args)
	return rc == 0 and FileAccess.file_exists(dst)


func _write_ppm(path: String, w: int, h: int, fill: Color) -> void:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(fill)
	img.save_png(path)


func _gen_cpp_source() -> String:
	return """
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <cmath>
#include <vector>
#include <string>
#include <jxl/encode.h>
static void put_be32(std::vector<uint8_t>& b, size_t off, uint32_t v) {
    b[off] = (v >> 24) & 255; b[off+1] = (v >> 16) & 255; b[off+2] = (v >> 8) & 255; b[off+3] = v & 255;
}
static void put_xyz(std::vector<uint8_t>& b, size_t off, float x, float y, float z) {
    memcpy(&b[off], "XYZ ", 4);
    put_be32(b, off + 8, (uint32_t)(int32_t)lroundf(x * 65536.0f));
    put_be32(b, off + 12, (uint32_t)(int32_t)lroundf(y * 65536.0f));
    put_be32(b, off + 16, (uint32_t)(int32_t)lroundf(z * 65536.0f));
}
static std::vector<uint8_t> make_rgb_icc(float rx, float ry, float rz, float gx, float gy, float gz, float bx, float by, float bz) {
    std::vector<uint8_t> b(312, 0);
    put_be32(b, 0, 312);
    put_be32(b, 8, 0x04300000);
    memcpy(&b[12], "mntrRGB XYZ ", 12);
    memcpy(&b[36], "acsp", 4);
    put_be32(b, 68, 63189); put_be32(b, 72, 65536); put_be32(b, 76, 54061);
    put_be32(b, 128, 7);
    const char* sigs[7] = {"rXYZ", "gXYZ", "bXYZ", "wtpt", "rTRC", "gTRC", "bTRC"};
    uint32_t offs[7] = {216, 236, 256, 276, 296, 296, 296};
    uint32_t lens[7] = {20, 20, 20, 20, 14, 14, 14};
    for (int i = 0; i < 7; i++) {
        memcpy(&b[132 + i * 12], sigs[i], 4);
        put_be32(b, 136 + i * 12, offs[i]);
        put_be32(b, 140 + i * 12, lens[i]);
    }
    put_xyz(b, 216, rx, ry, rz);
    put_xyz(b, 236, gx, gy, gz);
    put_xyz(b, 256, bx, by, bz);
    put_xyz(b, 276, 0.9642f, 1.0f, 0.8249f);
    memcpy(&b[296], "curv", 4);
    put_be32(b, 304, 1);
    b[308] = 0x02; b[309] = 0x33;
    return b;
}
static bool finish_enc(JxlEncoder* enc, const std::string& path) {
    JxlEncoderCloseInput(enc);
    std::vector<uint8_t> out(4096);
    uint8_t* next = out.data(); size_t avail = out.size();
    while (JxlEncoderProcessOutput(enc, &next, &avail) == JXL_ENC_NEED_MORE_OUTPUT) {
        size_t off = next - out.data(); out.resize(out.size() * 2); next = out.data() + off; avail = out.size() - off;
    }
    out.resize(next - out.data()); JxlEncoderDestroy(enc);
    FILE* f = fopen(path.c_str(), "wb"); if (!f) return false;
    fwrite(out.data(), 1, out.size(), f); fclose(f); return true;
}
static bool save_jxl(const std::string& path, uint32_t w, uint32_t h, uint32_t bits, uint32_t exp_bits, JxlColorSpace cs, JxlPrimaries pri, JxlTransferFunction tf, JxlOrientation orient, float it, bool lossless, const void* px, size_t nbytes, JxlDataType dtype, uint32_t ch) {
    JxlEncoder* enc = JxlEncoderCreate(nullptr);
    JxlBasicInfo bi; JxlEncoderInitBasicInfo(&bi);
    bi.xsize = w; bi.ysize = h; bi.bits_per_sample = bits; bi.exponent_bits_per_sample = exp_bits;
    bi.num_color_channels = (cs == JXL_COLOR_SPACE_GRAY) ? 1 : 3;
    bi.orientation = orient; bi.uses_original_profile = lossless ? JXL_TRUE : JXL_FALSE;
    if (it > 0.0f) bi.intensity_target = it;
    if (JxlEncoderSetBasicInfo(enc, &bi) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlColorEncoding ce{}; ce.color_space = cs; ce.white_point = JXL_WHITE_POINT_D65; ce.primaries = pri;
    ce.transfer_function = tf; ce.rendering_intent = JXL_RENDERING_INTENT_RELATIVE;
    if (JxlEncoderSetColorEncoding(enc, &ce) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlEncoderFrameSettings* fs = JxlEncoderFrameSettingsCreate(enc, nullptr);
    if (lossless) JxlEncoderSetFrameLossless(fs, JXL_TRUE);
    JxlPixelFormat fmt = {ch, dtype, JXL_NATIVE_ENDIAN, 0};
    if (JxlEncoderAddImageFrame(fs, &fmt, px, nbytes) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    return finish_enc(enc, path);
}
static bool save_icc_jxl(const std::string& path, const std::vector<uint8_t>& icc) {
    std::vector<uint8_t> px(64 * 32 * 3);
    for (int i = 0; i < 64 * 32; i++) { px[i*3]=220; px[i*3+1]=40; px[i*3+2]=40; }
    JxlEncoder* enc = JxlEncoderCreate(nullptr);
    JxlBasicInfo bi; JxlEncoderInitBasicInfo(&bi);
    bi.xsize = 64; bi.ysize = 32; bi.bits_per_sample = 8; bi.num_color_channels = 3; bi.uses_original_profile = JXL_TRUE;
    if (JxlEncoderSetBasicInfo(enc, &bi) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    if (JxlEncoderSetICCProfile(enc, icc.data(), icc.size()) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlEncoderFrameSettings* fs = JxlEncoderFrameSettingsCreate(enc, nullptr);
    JxlEncoderSetFrameLossless(fs, JXL_TRUE);
    JxlPixelFormat fmt = {3, JXL_TYPE_UINT8, JXL_NATIVE_ENDIAN, 0};
    if (JxlEncoderAddImageFrame(fs, &fmt, px.data(), px.size()) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    return finish_enc(enc, path);
}
static bool save_xmp_brob_jxl(const std::string& path) {
    std::vector<uint8_t> px(64 * 32 * 3, 90);
    const char* xmp = R"(<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description xmlns:GPano="http://ns.google.com/photos/1.0/panorama/" GPano:ProjectionType="equirectangular" GPano:UsePanoramaViewer="True"/></rdf:RDF></x:xmpmeta>)";
    JxlEncoder* enc = JxlEncoderCreate(nullptr);
    JxlBasicInfo bi; JxlEncoderInitBasicInfo(&bi);
    bi.xsize = 64; bi.ysize = 32; bi.bits_per_sample = 8; bi.num_color_channels = 3; bi.uses_original_profile = JXL_TRUE;
    if (JxlEncoderUseBoxes(enc) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    if (JxlEncoderSetBasicInfo(enc, &bi) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlColorEncoding ce{}; JxlColorEncodingSetToSRGB(&ce, JXL_FALSE);
    if (JxlEncoderSetColorEncoding(enc, &ce) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    if (JxlEncoderAddBox(enc, "xml ", (const uint8_t*)xmp, strlen(xmp), JXL_TRUE) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlEncoderCloseBoxes(enc);
    JxlEncoderFrameSettings* fs = JxlEncoderFrameSettingsCreate(enc, nullptr);
    JxlEncoderSetFrameLossless(fs, JXL_TRUE);
    JxlPixelFormat fmt = {3, JXL_TYPE_UINT8, JXL_NATIVE_ENDIAN, 0};
    if (JxlEncoderAddImageFrame(fs, &fmt, px.data(), px.size()) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    return finish_enc(enc, path);
}
static bool save_alpha_jxl(const std::string& path) {
    std::vector<uint8_t> px(64 * 32 * 4);
    for (int y = 0; y < 32; y++) for (int x = 0; x < 64; x++) {
        size_t i = (size_t)(y * 64 + x) * 4;
        if (x < 32) { px[i]=255; px[i+1]=0; px[i+2]=0; px[i+3]=0; }
        else { px[i]=0; px[i+1]=200; px[i+2]=0; px[i+3]=255; }
    }
    JxlEncoder* enc = JxlEncoderCreate(nullptr);
    JxlBasicInfo bi; JxlEncoderInitBasicInfo(&bi);
    bi.xsize = 64; bi.ysize = 32; bi.bits_per_sample = 8; bi.num_color_channels = 3;
    bi.num_extra_channels = 1; bi.alpha_bits = 8; bi.alpha_premultiplied = JXL_FALSE; bi.uses_original_profile = JXL_TRUE;
    if (JxlEncoderSetBasicInfo(enc, &bi) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlExtraChannelInfo eci; JxlEncoderInitExtraChannelInfo(JXL_CHANNEL_ALPHA, &eci);
    eci.bits_per_sample = 8; eci.alpha_premultiplied = JXL_FALSE;
    if (JxlEncoderSetExtraChannelInfo(enc, 0, &eci) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlColorEncoding ce{}; JxlColorEncodingSetToSRGB(&ce, JXL_FALSE);
    if (JxlEncoderSetColorEncoding(enc, &ce) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    JxlEncoderFrameSettings* fs = JxlEncoderFrameSettingsCreate(enc, nullptr);
    JxlEncoderSetFrameLossless(fs, JXL_TRUE);
    JxlPixelFormat fmt = {4, JXL_TYPE_UINT8, JXL_NATIVE_ENDIAN, 0};
    if (JxlEncoderAddImageFrame(fs, &fmt, px.data(), px.size()) != JXL_ENC_SUCCESS) { JxlEncoderDestroy(enc); return false; }
    return finish_enc(enc, path);
}
int main(int argc, char** argv) {
    std::string d = argv[1];
    std::vector<uint16_t> d16(64 * 32 * 3);
    for (int i = 0; i < 64 * 32; i++) { d16[i*3]=40000; d16[i*3+1]=20000; d16[i*3+2]=10000; }
    if (!save_jxl(d + "/deep16.jxl", 64, 32, 16, 0, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_SRGB, JXL_TRANSFER_FUNCTION_SRGB, JXL_ORIENT_IDENTITY, 255.0f, true, d16.data(), d16.size()*2, JXL_TYPE_UINT16, 3)) return 1;
    std::vector<uint16_t> p3(64 * 32 * 3);
    for (int i = 0; i < 64 * 32; i++) { p3[i*3]=65535; p3[i*3+1]=0; p3[i*3+2]=0; }
    if (!save_jxl(d + "/p3.jxl", 64, 32, 10, 0, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_P3, JXL_TRANSFER_FUNCTION_SRGB, JXL_ORIENT_IDENTITY, 255.0f, false, p3.data(), p3.size()*2, JXL_TYPE_UINT16, 3)) return 2;
    std::vector<float> pq(64 * 32 * 3), hlg(64 * 32 * 3), flt(64 * 32 * 3);
    for (int y = 0; y < 32; y++) for (int x = 0; x < 64; x++) {
        size_t i = (size_t)(y * 64 + x) * 3;
        pq[i] = y < 16 ? (x < 32 ? 0.0f : 0.65f) : (x >= 32 ? 0.90f : 0.580689f);
        pq[i+1] = pq[i+2] = y < 16 ? 0.0f : pq[i];
        hlg[i] = y < 16 ? (x < 32 ? 0.0f : 0.85f) : (x >= 32 ? 1.0f : 0.75f);
        hlg[i+1] = hlg[i+2] = y < 16 ? 0.0f : hlg[i];
        flt[i] = y < 16 ? (x < 32 ? 0.0f : 1.0f) : (x >= 32 ? 400.0f : 0.18f);
        flt[i+1] = flt[i+2] = y < 16 ? (x < 32 ? 0.0f : 0.02f) : flt[i];
    }
    if (!save_jxl(d + "/pq.jxl", 64, 32, 10, 0, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_2100, JXL_TRANSFER_FUNCTION_PQ, JXL_ORIENT_IDENTITY, 10000.0f, false, pq.data(), pq.size()*4, JXL_TYPE_FLOAT, 3)) return 3;
    if (!save_jxl(d + "/hlg.jxl", 64, 32, 10, 0, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_2100, JXL_TRANSFER_FUNCTION_HLG, JXL_ORIENT_IDENTITY, 1000.0f, false, hlg.data(), hlg.size()*4, JXL_TYPE_FLOAT, 3)) return 4;
    if (!save_jxl(d + "/flt16.jxl", 64, 32, 16, 5, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_SRGB, JXL_TRANSFER_FUNCTION_LINEAR, JXL_ORIENT_IDENTITY, 0.0f, false, flt.data(), flt.size()*4, JXL_TYPE_FLOAT, 3)) return 5;
    std::vector<uint8_t> rot(32 * 16 * 3, 140), gray(64 * 32, 128);
    if (!save_jxl(d + "/rot90.jxl", 32, 16, 8, 0, JXL_COLOR_SPACE_RGB, JXL_PRIMARIES_SRGB, JXL_TRANSFER_FUNCTION_SRGB, JXL_ORIENT_ROTATE_90_CW, 255.0f, true, rot.data(), rot.size(), JXL_TYPE_UINT8, 3)) return 6;
    if (!save_jxl(d + "/gray.jxl", 64, 32, 8, 0, JXL_COLOR_SPACE_GRAY, JXL_PRIMARIES_SRGB, JXL_TRANSFER_FUNCTION_SRGB, JXL_ORIENT_IDENTITY, 255.0f, true, gray.data(), gray.size(), JXL_TYPE_UINT8, 1)) return 7;
    if (!save_icc_jxl(d + "/p3_icc.jxl", make_rgb_icc(0.51512f, 0.24120f, -0.00105f, 0.29198f, 0.69225f, 0.04189f, 0.15710f, 0.06657f, 0.78407f))) return 8;
    if (!save_icc_jxl(d + "/srgb_icc.jxl", make_rgb_icc(0.43607f, 0.22250f, 0.01393f, 0.38506f, 0.71687f, 0.09710f, 0.14307f, 0.06062f, 0.71417f))) return 9;
    if (!save_xmp_brob_jxl(d + "/xmp_brob.jxl")) return 10;
    if (!save_alpha_jxl(d + "/alpha_straight.jxl")) return 11;
    return 0;
}
"""


func _write_fixtures() -> Dictionary:
	var src_path := directory.path_join("gen_jxl.cpp")
	var exe_path := directory.path_join("gen_jxl")
	var sf := FileAccess.open(src_path, FileAccess.WRITE)
	sf.store_string(_gen_cpp_source())
	sf.close()
	var out: Array = []
	var ok := OS.execute("g++", PackedStringArray(["-O2", src_path, "-ljxl", "-o", exe_path]), out, true) == 0
	if ok:
		ok = OS.execute(exe_path, PackedStringArray([directory]), out, true) == 0
	if not ok:
		print("GEN_ERR: ", "\n".join(PackedStringArray(out)))
	DirAccess.remove_absolute(src_path)
	DirAccess.remove_absolute(exe_path)
	check(ok, "generate deep/P3/PQ/HLG/float16/rot90/gray/ICC/XMP/alpha JXL fixtures")
	var out_map := {}
	for k in ["deep16", "p3", "pq", "hlg", "flt16", "rot90", "gray", "p3_icc", "srgb_icc", "xmp_brob", "alpha_straight"]:
		out_map[k] = directory.path_join(k + ".jxl")
	return out_map


func _load_pano(paths: PackedStringArray, layout: int, wrap := true, max_extent := 0) -> Dictionary:
	var loader := VPXPanorama.new()
	if loader.start(paths, layout, wrap, max_extent) != OK:
		return {"status": VPXPanorama.STATUS_FAILED, "error": "start failed", "info": {}, "loader": loader}
	var status := VPXPanorama.STATUS_LOADING
	for i in 1200:
		status = loader.poll()
		if status != VPXPanorama.STATUS_LOADING:
			break
		await process_frame
	return {"status": status, "error": loader.get_error(), "info": loader.get_info(), "loader": loader}


func _build_basic_inputs() -> Dictionary:
	var sdr_png := directory.path_join("sdr.png")
	var sdr_img := Image.create(128, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 128:
			var r := 0.1 + 0.8 * float(x) / 127.0
			var g := 0.1 + 0.8 * float(y) / 63.0
			var b := 0.85 if ((x / 4 + y / 4) % 2 == 0) else 0.12
			if x > 20 and x < 48 and y > 10 and y < 44:
				r = 0.95; g = 0.2; b = 0.15
			elif x > 76 and x < 108 and y > 22 and y < 56:
				r = 0.1; g = 0.9; b = 0.25
			sdr_img.set_pixel(x, y, Color(r, g, b))
	sdr_img.save_png(sdr_png)
	var sdr_jxl := directory.path_join("sdr_360.jxl")
	check(_encode_jxl(sdr_png, sdr_jxl, ["-d", "0"]), "encode lossless SDR JXL")
	var pano5k_png := directory.path_join("pano5k.png")
	_write_ppm(pano5k_png, 5120, 2560, Color(0.3, 0.6, 0.9))
	var pano5k_jpg := directory.path_join("pano5k.jpg")
	Image.load_from_file(pano5k_png).save_jpg(pano5k_jpg, 0.85)
	var pano5k_jxl := directory.path_join("pano5k_360.jxl")
	check(_encode_jxl(pano5k_jpg, pano5k_jxl, ["--lossless_jpeg=1"]), "encode JPEG-transcoded 5K JXL")
	var cube_names: Array[String] = []
	for face in PanoramaFiles.CUBE_ORDER:
		var fn := "set_%s_c.jxl" % face
		cube_names.append(fn)
		var fpng := directory.path_join("face_%s.png" % face)
		_write_ppm(fpng, 256, 256, Color(0.2, 0.7, 0.4))
		check(_encode_jxl(fpng, directory.path_join(fn), ["-d", "1"]), "encode cube face " + face)
	check(PanoramaFiles.visible_images(directory, cube_names) == ["set_front_c.jxl"], "6-face _c.jxl cube collapses to front")
	var found_faces := PanoramaFiles.cube_faces(directory.path_join("set_front_c.jxl"))
	check(found_faces.size() == 6, "PanoramaFiles.cube_faces finds all 6 .jxl faces")
	return {"sdr_png": sdr_png, "sdr_jxl": sdr_jxl, "pano5k_jxl": pano5k_jxl, "faces": found_faces}


func _check_color_and_hdr(gen: Dictionary, sdr_jxl: String) -> void:
	var p_sdr := VPXPanorama.probe(sdr_jxl)
	check(int(p_sdr.get("width", 0)) == 128 and int(p_sdr.get("height", 0)) == 64 and not bool(p_sdr.get("hdr", true)) and str(p_sdr.get("codec", "")) == "jxl", "VPXPanorama.probe SDR JXL")
	var mp_sdr := MediaProbeNative.probe(sdr_jxl)
	var mp_streams: Array = mp_sdr.get("streams", [])
	check(mp_streams.size() == 1 and str(mp_streams[0].get("codec_name", "")) == "jpegxl" and int(mp_streams[0].get("width", 0)) == 128, "VPXMediaTools.probe SDR JXL")
	var p_rot := VPXPanorama.probe(gen["rot90"])
	check(int(p_rot.get("width", 0)) == 16 and int(p_rot.get("height", 0)) == 32, "oriented JXL reports display size 16x32")
	for key in ["deep16", "p3", "pq", "hlg", "flt16", "gray"]:
		var pr := VPXPanorama.probe(gen[key])
		var expect_hdr: bool = key in ["pq", "hlg", "flt16"]
		check(int(pr.get("width", 0)) == 64 and int(pr.get("height", 0)) == 32 and bool(pr.get("hdr", false)) == expect_hdr, "probe %s hdr=%s" % [key, str(expect_hdr)])
	check(bool(VPXPanorama.probe(gen["p3"]).get("wide_gamut", false)), "P3 probe flags wide_gamut")
	var r_sdr := await _load_pano(PackedStringArray([sdr_jxl]), VPXPanorama.LAYOUT_TILED, true)
	var i_sdr: Dictionary = r_sdr["info"]
	check(r_sdr["status"] == VPXPanorama.STATUS_READY and not bool(i_sdr.get("hdr", true)) and int(i_sdr.get("transfer_function", -1)) == 0 and not bool(i_sdr.get("wide_gamut", true)) and bool(i_sdr.get("rgb", false)), "SDR JXL tiled loads ready sRGB RGB8 (%s)" % r_sdr["error"])
	var r_gray := await _load_pano(PackedStringArray([gen["gray"]]), VPXPanorama.LAYOUT_TILED, true)
	var i_gray: Dictionary = r_gray["info"]
	check(r_gray["status"] == VPXPanorama.STATUS_READY and not bool(i_gray.get("rgb", true)) and not bool(i_gray.get("hdr", true)), "Grayscale JXL uses fast luma path (%s)" % r_gray["error"])
	var r_deep := await _load_pano(PackedStringArray([gen["deep16"]]), VPXPanorama.LAYOUT_TILED, true)
	var i_deep: Dictionary = r_deep["info"]
	check(r_deep["status"] == VPXPanorama.STATUS_READY and not bool(i_deep.get("hdr", true)) and int(i_deep.get("transfer_function", -1)) == 4 and int(i_deep.get("vram_bytes", 0)) > 64 * 32 * 3, "16-bit SDR JXL uses linear half-float without HDR flag (%s)" % r_deep["error"])
	var r_p3 := await _load_pano(PackedStringArray([gen["p3"]]), VPXPanorama.LAYOUT_TILED, true)
	var i_p3: Dictionary = r_p3["info"]
	check(r_p3["status"] == VPXPanorama.STATUS_READY and not bool(i_p3.get("hdr", true)) and int(i_p3.get("transfer_function", -1)) == 4 and bool(i_p3.get("wide_gamut", false)), "Display P3 JXL flags wide_gamut linear SDR (%s)" % r_p3["error"])
	for key in ["pq", "hlg", "flt16"]:
		var r_hdr := await _load_pano(PackedStringArray([gen[key]]), VPXPanorama.LAYOUT_TILED, true)
		var i_hdr: Dictionary = r_hdr["info"]
		check(r_hdr["status"] == VPXPanorama.STATUS_READY and bool(i_hdr.get("hdr", false)) and int(i_hdr.get("transfer_function", -1)) == 3 and bool(i_hdr.get("rgb", false)), "%s HDR JXL loads ready scene-linear (%s)" % [key, r_hdr["error"]])
		var prev_jpg := directory.path_join(key + "-prev.jpg")
		var perr := VPXPanorama.write_hdr_preview(gen[key], prev_jpg, 32, 1.0)
		var pimg := Image.load_from_file(prev_jpg) if perr.is_empty() else null
		check(pimg != null and pimg.get_size() == Vector2i(32, 16), "%s write_hdr_preview produces 32x16 (%s)" % [key, perr])
		if pimg != null:
			var grey := pimg.get_pixel(4, 12).r8
			var white := pimg.get_pixel(28, 12).r8
			var expect_mid := 109 if key == "flt16" else 190
			check(absi(grey - expect_mid) <= 12 and white >= 200, "%s HDR preview mid=%d (expect ~%d) white=%d" % [key, grey, expect_mid, white])


func _check_v2_features(gen: Dictionary) -> void:
	var xml: String = MediaProbeNative.read_jxl_xmp(gen["xmp_brob"])
	check(xml.contains("GPano:ProjectionType"), "read_jxl_xmp decompresses brob xml box")
	var scanned: Dictionary = FileFormatScanner.scan_file(gen["xmp_brob"])
	var sph: Dictionary = scanned.get("spherical", {})
	check(int(sph.get("projection", -1)) == 0 and str(scanned.get("source_hint", "")).contains("GPano"), "FileFormatScanner detects GPano equirectangular in brob JXL (%s)" % str(scanned))
	var r_p3_icc := await _load_pano(PackedStringArray([gen["p3_icc"]]), VPXPanorama.LAYOUT_TILED, true)
	var i_p3_icc: Dictionary = r_p3_icc["info"]
	check(r_p3_icc["status"] == VPXPanorama.STATUS_READY and bool(i_p3_icc.get("wide_gamut", false)) and int(i_p3_icc.get("transfer_function", -1)) == 4 and not bool(i_p3_icc.get("hdr", true)), "Embedded Display P3 ICC JXL detected as wide_gamut linear SDR (%s)" % str(i_p3_icc))
	var r_srgb_icc := await _load_pano(PackedStringArray([gen["srgb_icc"]]), VPXPanorama.LAYOUT_TILED, true)
	var i_srgb_icc: Dictionary = r_srgb_icc["info"]
	check(r_srgb_icc["status"] == VPXPanorama.STATUS_READY and not bool(i_srgb_icc.get("wide_gamut", true)) and int(i_srgb_icc.get("transfer_function", -1)) == 0, "Embedded sRGB ICC JXL stays sRGB RGB8 (%s)" % str(i_srgb_icc))
	var alpha_img := MediaProbeNative.extract_frame(gen["alpha_straight"], "", 0.0, "", Vector2i(64, 32), false, false, false, false, 0.9)
	check(alpha_img != null and alpha_img.get_size() == Vector2i(64, 32), "extract_frame decodes straight-alpha RGBA JXL")
	if alpha_img != null:
		var left := alpha_img.get_pixel(8, 16)
		var right := alpha_img.get_pixel(48, 16)
		check(left.r8 <= 4 and left.g8 <= 4 and left.b8 <= 4, "straight-alpha transparent side premultiplies to black (%d,%d,%d)" % [left.r8, left.g8, left.b8])
		check(right.g8 >= 180 and right.r8 <= 20 and right.b8 <= 20, "straight-alpha opaque side preserves green (%d,%d,%d)" % [right.r8, right.g8, right.b8])
	var r_alpha := await _load_pano(PackedStringArray([gen["alpha_straight"]]), VPXPanorama.LAYOUT_TILED, true)
	check(r_alpha["status"] == VPXPanorama.STATUS_READY, "VPXPanorama loads straight-alpha RGBA JXL ready (%s)" % r_alpha["error"])


func _check_cube_tools_and_cards(inputs: Dictionary, gen: Dictionary) -> void:
	var sdr_jxl: String = inputs["sdr_jxl"]
	var sdr_png: String = inputs["sdr_png"]
	var pano5k_jxl: String = inputs["pano5k_jxl"]
	var found_faces: PackedStringArray = inputs["faces"]
	var r_cube := await _load_pano(found_faces, VPXPanorama.LAYOUT_CUBE, true)
	var i_cube: Dictionary = r_cube["info"]
	check(r_cube["status"] == VPXPanorama.STATUS_READY and int(i_cube.get("layout", -1)) == VPXPanorama.LAYOUT_CUBE and int(i_cube.get("face_size", 0)) == 256, "6-face JXL cubemap loads ready (%s)" % r_cube["error"])
	var r_5k_full := await _load_pano(PackedStringArray([pano5k_jxl]), VPXPanorama.LAYOUT_TILED, true, 0)
	var r_5k_prev := await _load_pano(PackedStringArray([pano5k_jxl]), VPXPanorama.LAYOUT_TILED, true, 1280)
	var i_full: Dictionary = r_5k_full["info"]
	var i_prev: Dictionary = r_5k_prev["info"]
	check(r_5k_full["status"] == VPXPanorama.STATUS_READY and int(i_full.get("width", 0)) == 5120 and not bool(i_full.get("preview", true)), "5K JXL full decode 5120x2560 (%s)" % r_5k_full["error"])
	check(r_5k_prev["status"] == VPXPanorama.STATUS_READY and bool(i_prev.get("preview", false)) and int(i_prev.get("width", 9999)) <= 1280 and int(i_prev.get("source_width", 0)) == 5120 and int(i_prev.get("vram_bytes", 1 << 60)) < int(i_full.get("vram_bytes", 0)) / 4, "5K JXL preview downscales cleanly with low VRAM")
	var thumb_out := directory.path_join("thumb.jpg")
	var thumb := MediaProbeNative.extract_frame(sdr_jxl, thumb_out, 0.0, "", Vector2i(64, 32), true, false, false, false, 0.85)
	check(thumb != null and thumb.get_size() == Vector2i(64, 32) and FileAccess.file_exists(thumb_out), "VPXMediaTools.extract_frame SDR JXL")
	var hdr_thumb := MediaProbeNative.extract_frame(gen["flt16"], "", 0.0, "", Vector2i(64, 32), true, false, false, false, 0.85)
	check(hdr_thumb != null and hdr_thumb.get_size() == Vector2i(64, 32), "VPXMediaTools.extract_frame HDR JXL")
	var crop_thumb := MediaProbeNative.extract_frame(pano5k_jxl, "", 0.0, "crop=1000:500:100:100,scale=160:80", Vector2i(160, 80), false, false, false, false, 0.85)
	check(crop_thumb != null and crop_thumb.get_size() == Vector2i(160, 80), "VPXMediaTools.extract_frame crop/scale JXL")
	var rot_thumb := MediaProbeNative.extract_frame(gen["rot90"], "", 0.0, "crop=16:32:0:0,scale=16:32", Vector2i(16, 32), false, false, false, false, 0.85)
	check(rot_thumb != null and rot_thumb.get_size() == Vector2i(16, 32), "VPXMediaTools.extract_frame rotated+cropped JXL")
	var pq_probe: Dictionary = VPXPanorama.probe(gen["pq"])
	check(bool(pq_probe.get("hdr", false)), "VPXPanorama.probe flags PQ JXL as HDR")
	var bad_crop := MediaProbeNative.extract_frame(sdr_jxl, "", 0.0, "crop=0:0:9999:9999", Vector2i(64, 32), false, false, false, false, 0.85)
	check(bad_crop == null or bad_crop.get_size() == Vector2i(64, 32), "invalid crop on JXL handled safely without crash")
	var buf_tex := RadioMetadata.decode_art(FileAccess.get_file_as_bytes(sdr_jxl))
	check(buf_tex != null and Vector2i(buf_tex.get_size()) == Vector2i(128, 64), "RadioMetadata.decode_art decodes JXL")
	var ContentFormatProbe := load("res://scripts/content_format_probe.gd")
	var job_res: Dictionary = ContentFormatProbe._run_local_job(sdr_jxl, true, 0.0, 2.0, {}, [false])
	var png_res: Dictionary = ContentFormatProbe._run_local_job(sdr_png, true, 0.0, 2.0, {}, [false])
	check(int(job_res.get("informative_frames", 0)) >= 1 or int(png_res.get("informative_frames", 0)) == 0, "ContentFormatProbe analyzes SDR JXL via native extractor (jxl=%d png=%d)" % [int(job_res.get("informative_frames", 0)), int(png_res.get("informative_frames", 0))])
	var MediaCard := load("res://scripts/media_card.gd")
	var mi := root.get_node("MediaInfo")
	mi.entries[gen["pq"]] = {"sig": "t", "width": 64, "height": 32, "codec": "jxl", "hdr": true}
	mi.entries[sdr_jxl] = {"sig": "t", "width": 128, "height": 64, "codec": "jxl"}
	for item in [[gen["pq"], "HDR"], [sdr_jxl, ""]]:
		var card: Button = MediaCard.new()
		root.add_child(card)
		card.setup(item[0], false, MediaCard.Layout.CARD, func() -> bool: return true)
		card.refresh()
		var badge: String = card.duration_label.text if card.duration_badge.visible else ""
		check(badge == item[1], "MediaCard badge for %s is \"%s\" (got \"%s\")" % [item[0].get_file(), item[1], badge])
		card.free()
	var corrupt := directory.path_join("corrupt.jxl")
	var full_bytes := FileAccess.get_file_as_bytes(pano5k_jxl)
	var cf := FileAccess.open(corrupt, FileAccess.WRITE)
	cf.store_buffer(full_bytes.slice(0, 256))
	cf.close()
	var r_bad := await _load_pano(PackedStringArray([corrupt]), VPXPanorama.LAYOUT_TILED, true)
	check(r_bad["status"] == VPXPanorama.STATUS_FAILED and not str(r_bad["error"]).is_empty(), "truncated JXL fails cleanly: %s" % r_bad["error"])


func _run() -> void:
	create_timer(120).timeout.connect(func() -> void: printerr("FAIL: timeout"); quit(2))
	directory = OS.get_user_data_dir().path_join("jxl_check")
	DirAccess.make_dir_recursive_absolute(directory)
	var FormatInspector := load("res://scripts/format_inspector.gd")
	check(PanoramaFiles.is_image("a.jxl") and PanoramaFiles.is_image("B.JXL"), "PanoramaFiles accepts .jxl/.JXL")
	check(FormatDetector.MEDIA_EXTENSIONS.has("jxl") and FormatDetector.MEDIA_EXTENSIONS_UPPER.has("JXL"), "FormatDetector accepts .jxl/.JXL")
	check("jxl" in FormatInspector.IMAGE_EXTENSIONS, "FormatInspector accepts .jxl")
	var inputs := _build_basic_inputs()
	var gen := _write_fixtures()
	await _check_color_and_hdr(gen, inputs["sdr_jxl"])
	await _check_v2_features(gen)
	await _check_cube_tools_and_cards(inputs, gen)
	print("RESULT: jxl_images checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
