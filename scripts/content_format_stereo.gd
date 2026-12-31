class_name ContentFormatStereo
extends RefCounted

const AlphaSwap := preload("res://scripts/content_format_alpha_swap.gd")

const EVAL_W := 72
const EVAL_H := 48
const GRID_X := 9
const GRID_Y := 6
const PATCH_HALF := 2
const MAX_DX := 9
const MIN_STD_A := 0.032
const MATCH_ZNCC := 0.64
const MATCH_UNIQUENESS := 0.07
const MATCH_CHROMA := 0.15
const MIN_TEXTURED := 6
const MIN_MEDIAN_ZNCC := 0.64
const MIN_MATCH_FRAC := 0.22
const STEREO_THRESHOLD := 0.155
const STEREO_MARGIN := 0.05


static func prepare_frame(img: Image) -> Dictionary:
	if img == null or img.is_empty():
		return {}
	var work := img
	if work.is_compressed():
		work = img.duplicate()
		work.decompress()
	if work.get_format() != Image.FORMAT_RGB8:
		if work == img:
			work = img.duplicate()
		if work.detect_alpha() != Image.ALPHA_NONE:
			work.convert(Image.FORMAT_RGBA8)
			var rgba := work.get_data()
			var pn := work.get_width() * work.get_height()
			if rgba.size() >= pn * 4:
				var rgb_bytes := PackedByteArray()
				rgb_bytes.resize(pn * 3)
				for i in pn:
					var s := i * 4
					var a := float(rgba[s + 3]) * (1.0 / 255.0)
					var d := i * 3
					rgb_bytes[d] = roundi(float(rgba[s]) * a)
					rgb_bytes[d + 1] = roundi(float(rgba[s + 1]) * a)
					rgb_bytes[d + 2] = roundi(float(rgba[s + 2]) * a)
				work = Image.create_from_data(work.get_width(), work.get_height(), false, Image.FORMAT_RGB8, rgb_bytes)
			else:
				return {}
		else:
			work.convert(Image.FORMAT_RGB8)
	var w := work.get_width()
	var h := work.get_height()
	if w < 16 or h < 16:
		return {}
	var raw := work.get_data()
	var n := w * h
	if raw.size() < n * 3:
		return {}
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var b := PackedFloat32Array()
	var y := PackedFloat32Array()
	r.resize(n)
	g.resize(n)
	b.resize(n)
	y.resize(n)
	var sum_y := 0.0
	var sum_y2 := 0.0
	var inv255 := 1.0 / 255.0
	for i in n:
		var o := i * 3
		var rv := raw[o] * inv255
		var gv := raw[o + 1] * inv255
		var bv := raw[o + 2] * inv255
		var yv := 0.299 * rv + 0.587 * gv + 0.114 * bv
		r[i] = rv
		g[i] = gv
		b[i] = bv
		y[i] = yv
		sum_y += yv
		sum_y2 += yv * yv
	var mean_y := sum_y / float(n)
	var std_y := sqrt(maxf(0.0, sum_y2 / float(n) - mean_y * mean_y))
	var edges := 0
	var tested := 0
	for py in range(0, h - 1, 2):
		var row := py * w
		for px in range(0, w - 1, 2):
			var idx := row + px
			var grad := absf(y[idx + 1] - y[idx]) + absf(y[idx + w] - y[idx])
			if grad > 0.03:
				edges += 1
			tested += 1
	var edge_ratio := float(edges) / maxf(float(tested), 1.0)
	var informative := std_y >= 0.025 and edge_ratio >= 0.035
	var active := _find_active_rect(y, w, h)
	return {
		"w": w,
		"h": h,
		"r": r,
		"g": g,
		"b": b,
		"y": y,
		"mean_y": mean_y,
		"std_y": std_y,
		"edge_ratio": edge_ratio,
		"informative": informative,
		"active_rect": active,
	}


static func _find_active_rect(y: PackedFloat32Array, w: int, h: int) -> Rect2i:
	var top := 0
	while top < h / 4:
		var mx := 0.0
		var row := top * w
		for x in w:
			if y[row + x] > mx:
				mx = y[row + x]
		if mx >= 0.05:
			break
		top += 1
	var bottom := h - 1
	while bottom > h - 1 - h / 4:
		var mx := 0.0
		var row := bottom * w
		for x in w:
			if y[row + x] > mx:
				mx = y[row + x]
		if mx >= 0.05:
			break
		bottom -= 1
	var left := 0
	while left < w / 4:
		var mx := 0.0
		for py in range(top, bottom + 1):
			var v := y[py * w + left]
			if v > mx:
				mx = v
		if mx >= 0.05:
			break
		left += 1
	var right := w - 1
	while right > w - 1 - w / 4:
		var mx := 0.0
		for py in range(top, bottom + 1):
			var v := y[py * w + right]
			if v > mx:
				mx = v
		if mx >= 0.05:
			break
		right -= 1
	var v_pad := mini(top, h - 1 - bottom)
	var h_pad := mini(left, w - 1 - right)
	var crop_v := false
	if v_pad >= maxi(4, h / 20):
		var mid_row := (h / 2) * w
		var mid_ok := false
		for x in w:
			if y[mid_row + x] >= 0.05:
				mid_ok = true
				break
		var ry_t := mini(v_pad + 1, h - 1)
		var ry_b := maxi(h - 2 - v_pad, 0)
		var wx1 := w / 8
		var wx2 := (w * 7) / 8
		var wide_t := y[ry_t * w + wx1] >= 0.05 or y[ry_t * w + wx2] >= 0.05
		var wide_b := y[ry_b * w + wx1] >= 0.05 or y[ry_b * w + wx2] >= 0.05
		crop_v = mid_ok and wide_t and wide_b
	if crop_v:
		top = v_pad
		bottom = h - 1 - v_pad
	else:
		top = 0
		bottom = h - 1
	var crop_h := false
	if h_pad >= maxi(4, w / 20):
		var mid_col := w / 2
		var mid_ok := false
		for py in h:
			if y[py * w + mid_col] >= 0.05:
				mid_ok = true
				break
		var rx_l := mini(h_pad + 1, w - 1)
		var rx_r := maxi(w - 2 - h_pad, 0)
		var wy1 := h / 8
		var wy2 := (h * 7) / 8
		var tall_l := y[wy1 * w + rx_l] >= 0.05 or y[wy2 * w + rx_l] >= 0.05
		var tall_r := y[wy1 * w + rx_r] >= 0.05 or y[wy2 * w + rx_r] >= 0.05
		crop_h = mid_ok and tall_l and tall_r
	if crop_h:
		left = h_pad
		right = w - 1 - h_pad
	else:
		left = 0
		right = w - 1
	var aw := right - left + 1
	var ah := bottom - top + 1
	if aw < w / 2 or ah < h / 2:
		return Rect2i(0, 0, w, h)
	return Rect2i(left, top, aw, ah)


static func detect_alpha(frame: Dictionary, raw_aspect: float) -> Dictionary:
	return AlphaSwap.detect_alpha(frame, raw_aspect)


static func detect_eye_swap(eval_data: Dictionary) -> Dictionary:
	return AlphaSwap.detect_eye_swap(eval_data)


static func detect_stereo(frame: Dictionary, region: Rect2i) -> Dictionary:
	var rw := region.size.x
	var rh := region.size.y
	if rw < 24 or rh < 24:
		return {"stereo": 0, "score": 0.0, "confidence": 0.0, "stereo_cos_falloff": 1.0, "swap": {"valid": false, "swap_evidence": 0.0}}
	var sbs_a := Rect2i(region.position.x, region.position.y, rw / 2, rh)
	var sbs_b := Rect2i(region.position.x + rw / 2, region.position.y, rw - rw / 2, rh)
	var ou_a := Rect2i(region.position.x, region.position.y, rw, rh / 2)
	var ou_b := Rect2i(region.position.x, region.position.y + rh / 2, rw, rh - rh / 2)
	var sbs := _eval_split(frame, sbs_a, sbs_b, region, true)
	var ou := _eval_split(frame, ou_a, ou_b, region, false)
	var sbs_score: float = sbs["score"]
	var ou_score: float = ou["score"]
	var winner := 0
	var win_eval := {}
	var win_score := 0.0
	var margin := 0.0
	var sbs_mf: float = sbs["match_frac"]
	var ou_mf: float = ou["match_frac"]
	if maxf(sbs_score, ou_score) >= STEREO_THRESHOLD:
		if sbs_score >= ou_score and (sbs_score - ou_score >= STEREO_MARGIN or ou_score < 0.10 or sbs_mf >= ou_mf * 1.8):
			winner = 1
			win_eval = sbs
			win_score = sbs_score
			margin = sbs_score - ou_score
		elif ou_score > sbs_score and (ou_score - sbs_score >= STEREO_MARGIN or sbs_score < 0.10 or ou_mf >= sbs_mf * 1.8):
			winner = 2
			win_eval = ou
			win_score = ou_score
			margin = ou_score - sbs_score
	var is_mirrored: bool = float(sbs["med_mirror"]) > 0.72 and float(sbs["med_mirror"]) > float(sbs["med_zncc"]) + 0.03
	var conf := clampf(0.55 + win_score * 0.55 + margin * 0.45, 0.0, 0.99) if winner != 0 else clampf(0.88 - maxf(sbs_score, ou_score) * 1.8, 0.55, 0.96)
	var swap := AlphaSwap.detect_eye_swap(win_eval) if winner != 0 else {"valid": false, "swap_evidence": 0.0, "occ_score": 0.0, "vergence_score": 0.0, "vert_score": 0.0}
	return {
		"stereo": winner,
		"score": win_score,
		"sbs_score": sbs_score,
		"ou_score": ou_score,
		"is_mirrored": is_mirrored,
		"confidence": conf,
		"stereo_cos_falloff": float(win_eval.get("stereo_cos_falloff", 1.0)) if winner != 0 else 1.0,
		"swap": swap,
	}


static func _resample_rect(frame: Dictionary, rect: Rect2i) -> Dictionary:
	var fw: int = frame["w"]
	var fh: int = frame["h"]
	var fr: PackedFloat32Array = frame["r"]
	var fg: PackedFloat32Array = frame["g"]
	var fb: PackedFloat32Array = frame["b"]
	var fy: PackedFloat32Array = frame["y"]
	var n := EVAL_W * EVAL_H
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var b := PackedFloat32Array()
	var y := PackedFloat32Array()
	r.resize(n)
	g.resize(n)
	b.resize(n)
	y.resize(n)
	var rx := float(rect.position.x)
	var ry := float(rect.position.y)
	var sx := float(maxi(rect.size.x - 1, 1)) / float(EVAL_W - 1)
	var sy := float(maxi(rect.size.y - 1, 1)) / float(EVAL_H - 1)
	var x_lut := PackedInt32Array()
	var y_lut := PackedInt32Array()
	x_lut.resize(EVAL_W)
	y_lut.resize(EVAL_H)
	for px in EVAL_W:
		x_lut[px] = clampi(roundi(rx + float(px) * sx), 0, fw - 1)
	for py in EVAL_H:
		y_lut[py] = clampi(roundi(ry + float(py) * sy), 0, fh - 1) * fw
	var idx := 0
	for py in EVAL_H:
		var row_off := y_lut[py]
		for px in EVAL_W:
			var src_i := row_off + x_lut[px]
			r[idx] = fr[src_i]
			g[idx] = fg[src_i]
			b[idx] = fb[src_i]
			y[idx] = fy[src_i]
			idx += 1
	return {"r": r, "g": g, "b": b, "y": y}


static func _macro_rgb_match(a: Dictionary, b: Dictionary) -> Vector3:
	var ra: PackedFloat32Array = a["r"]
	var ga: PackedFloat32Array = a["g"]
	var ba: PackedFloat32Array = a["b"]
	var rb: PackedFloat32Array = b["r"]
	var gb: PackedFloat32Array = b["g"]
	var bb: PackedFloat32Array = b["b"]
	var ca := PackedFloat32Array()
	var cb := PackedFloat32Array()
	var cm := PackedFloat32Array()
	ca.resize(144)
	cb.resize(144)
	cm.resize(144)
	var inv_cell := 1.0 / 72.0
	var mean_a := 0.0
	var mean_b := 0.0
	var l1 := 0.0
	for cy in 6:
		var y0 := cy * 8
		for cx in 8:
			var x0 := cx * 9
			var sr_a := 0.0; var sg_a := 0.0; var sb_a := 0.0
			var sr_b := 0.0; var sg_b := 0.0; var sb_b := 0.0
			for dy in 8:
				var row := (y0 + dy) * EVAL_W + x0
				for dx in 9:
					var i := row + dx
					sr_a += ra[i]; sg_a += ga[i]; sb_a += ba[i]
					sr_b += rb[i]; sg_b += gb[i]; sb_b += bb[i]
			var o := (cy * 8 + cx) * 3
			var ar := sr_a * inv_cell; var ag := sg_a * inv_cell; var ab := sb_a * inv_cell
			var br := sr_b * inv_cell; var bg := sg_b * inv_cell; var b_b := sb_b * inv_cell
			ca[o] = ar; ca[o + 1] = ag; ca[o + 2] = ab
			cb[o] = br; cb[o + 1] = bg; cb[o + 2] = b_b
			var om := (cy * 8 + (7 - cx)) * 3
			cm[om] = br; cm[om + 1] = bg; cm[om + 2] = b_b
			mean_a += ar + ag + ab
			mean_b += br + bg + b_b
			l1 += absf(ar - br) + absf(ag - bg) + absf(ab - b_b)
	mean_a /= 144.0
	mean_b /= 144.0
	var num := 0.0
	var num_m := 0.0
	var da := 0.0
	var db := 0.0
	for i in 144:
		var va := ca[i] - mean_a
		var vb := cb[i] - mean_b
		var vm := cm[i] - mean_b
		num += va * vb
		num_m += va * vm
		da += va * va
		db += vb * vb
	var denom := maxf(sqrt(da * db), 1e-6)
	return Vector3(num / denom, l1 / 144.0, num_m / denom)


static func _seam_ratio(frame: Dictionary, region: Rect2i, is_sbs: bool) -> float:
	var fw: int = frame["w"]
	var r: PackedFloat32Array = frame["r"]
	var g: PackedFloat32Array = frame["g"]
	var b: PackedFloat32Array = frame["b"]
	var rx := region.position.x
	var ry := region.position.y
	var rw := region.size.x
	var rh := region.size.y
	var fracs := [0.2, 0.35, 0.65, 0.8]
	var refs := PackedFloat32Array()
	if is_sbs:
		var sx := rx + rw / 2
		var seam := 0.0
		for py in range(ry, ry + rh):
			var i0 := py * fw + sx - 1
			seam += absf(r[i0] - r[i0 + 1]) + absf(g[i0] - g[i0 + 1]) + absf(b[i0] - b[i0 + 1])
		seam /= maxf(float(rh), 1.0)
		for f: float in fracs:
			var cx := clampi(rx + int(float(rw) * f), rx + 1, rx + rw - 1)
			var acc := 0.0
			for py in range(ry, ry + rh):
				var i0 := py * fw + cx - 1
				acc += absf(r[i0] - r[i0 + 1]) + absf(g[i0] - g[i0 + 1]) + absf(b[i0] - b[i0 + 1])
			refs.append(acc / maxf(float(rh), 1.0))
		return seam / maxf(_median(refs), 0.01)
	var sy := ry + rh / 2
	var seam := 0.0
	for px in range(rx, rx + rw):
		var i0 := (sy - 1) * fw + px
		var i1 := sy * fw + px
		seam += absf(r[i0] - r[i1]) + absf(g[i0] - g[i1]) + absf(b[i0] - b[i1])
	seam /= maxf(float(rw), 1.0)
	for f: float in fracs:
		var cy := clampi(ry + int(float(rh) * f), ry + 1, ry + rh - 1)
		var acc := 0.0
		for px in range(rx, rx + rw):
			var i0 := (cy - 1) * fw + px
			var i1 := cy * fw + px
			acc += absf(r[i0] - r[i1]) + absf(g[i0] - g[i1]) + absf(b[i0] - b[i1])
		refs.append(acc / maxf(float(rw), 1.0))
	return seam / maxf(_median(refs), 0.01)


static func _patch_zncc(ya: PackedFloat32Array, yb: PackedFloat32Array, ax: int, ay: int, bx: int, by: int, mean_a: float, inv_std_a: float, flip_b := false, wrap_by := false) -> float:
	var sum_b := 0.0
	var sum_b2 := 0.0
	var sum_ab := 0.0
	var cnt := 0.0
	for dy in range(-PATCH_HALF, PATCH_HALF + 1):
		var py_a := ay + dy
		var py_b := (by + dy + EVAL_H) % EVAL_H if wrap_by else by + dy
		if py_b < 0 or py_b >= EVAL_H:
			continue
		var ra := py_a * EVAL_W
		var rb := py_b * EVAL_W
		for dx in range(-PATCH_HALF, PATCH_HALF + 1):
			var px_b := (EVAL_W - 1 - (bx + dx)) if flip_b else (bx + dx)
			if px_b < 0 or px_b >= EVAL_W:
				continue
			var va := ya[ra + ax + dx] - mean_a
			var vb := yb[rb + px_b]
			sum_b += vb
			sum_b2 += vb * vb
			sum_ab += va * vb
			cnt += 1.0
	if cnt < 16.0:
		return -1.0
	var mean_b := sum_b / cnt
	var var_b := sum_b2 / cnt - mean_b * mean_b
	if var_b < 1e-5:
		return 0.0
	return (sum_ab / cnt) * inv_std_a / sqrt(var_b)


static func _patch_chroma_err(a: Dictionary, b: Dictionary, ax: int, ay: int, bx: int, by: int) -> float:
	var ra: PackedFloat32Array = a["r"]
	var ga: PackedFloat32Array = a["g"]
	var ba: PackedFloat32Array = a["b"]
	var rb: PackedFloat32Array = b["r"]
	var gb: PackedFloat32Array = b["g"]
	var bb: PackedFloat32Array = b["b"]
	var err := 0.0
	var cnt := 0.0
	for dy in range(-PATCH_HALF, PATCH_HALF + 1):
		var oa := (ay + dy) * EVAL_W
		var ob := (by + dy) * EVAL_W
		for dx in range(-PATCH_HALF, PATCH_HALF + 1):
			var ia := oa + ax + dx
			var ib := ob + bx + dx
			err += absf((ra[ia] - ga[ia]) - (rb[ib] - gb[ib])) + absf((ba[ia] - ga[ia]) - (bb[ib] - gb[ib]))
			cnt += 1.0
	return err / maxf(cnt, 1.0)


static func _match_patch(ya: PackedFloat32Array, yb: PackedFloat32Array, ax: int, ay: int, mean_a: float, inv_std_a: float) -> Vector4:
	var coarse_best_dx := 0
	var coarse_best_z := -2.0
	var coarse_z: Array[float] = []
	var coarse_d: Array[int] = []
	for cdx in range(-MAX_DX, MAX_DX + 1, 2):
		var z := _patch_zncc(ya, yb, ax, ay, ax + cdx, ay, mean_a, inv_std_a)
		coarse_z.append(z)
		coarse_d.append(cdx)
		if z > coarse_best_z:
			coarse_best_z = z
			coarse_best_dx = cdx
	var best_z := coarse_best_z
	var best_dx := coarse_best_dx
	var best_dy := 0
	for fdy in range(-1, 2):
		for fdx in range(maxi(-MAX_DX, coarse_best_dx - 2), mini(MAX_DX, coarse_best_dx + 2) + 1):
			var z := _patch_zncc(ya, yb, ax, ay, ax + fdx, ay + fdy, mean_a, inv_std_a)
			if z > best_z:
				best_z = z
				best_dx = fdx
				best_dy = fdy
	var far_sum := 0.0
	var far_cnt := 0
	for k in coarse_z.size():
		if absi(coarse_d[k] - best_dx) >= 3:
			far_sum += coarse_z[k]
			far_cnt += 1
	var uniq := best_z - (far_sum / float(far_cnt) if far_cnt > 0 else 0.0)
	return Vector4(best_z, float(best_dx), float(best_dy), uniq)


static func _eval_split(frame: Dictionary, rect_a: Rect2i, rect_b: Rect2i, region: Rect2i, is_sbs: bool) -> Dictionary:
	var a := _resample_rect(frame, rect_a)
	var b := _resample_rect(frame, rect_b)
	var macro := _macro_rgb_match(a, b)
	if macro.x < 0.55 and macro.y > 0.08:
		return {
			"score": 0.0,
			"seam": 0.0,
			"match_frac": 0.0,
			"matched": 0,
			"textured": 0,
			"med_zncc": 0.0,
			"med_mirror": macro.z if macro.z > 0.72 else 0.0,
			"med_null": 0.0,
			"stereo_cos_falloff": 1.0,
			"a": a,
			"b": b,
			"grid_valid": PackedByteArray(),
			"grid_dx": PackedFloat32Array(),
			"grid_px": PackedInt32Array(),
			"grid_py": PackedInt32Array(),
		}
	var ya: PackedFloat32Array = a["y"]
	var yb: PackedFloat32Array = b["y"]
	var seam := _seam_ratio(frame, region, is_sbs)
	var grid_valid := PackedByteArray()
	var grid_dx := PackedFloat32Array()
	var grid_px := PackedInt32Array()
	var grid_py := PackedInt32Array()
	grid_valid.resize(GRID_X * GRID_Y)
	grid_dx.resize(GRID_X * GRID_Y)
	grid_px.resize(GRID_X * GRID_Y)
	grid_py.resize(GRID_X * GRID_Y)
	var textured := 0
	var matched := 0
	var znccs := PackedFloat32Array()
	var mirrors := PackedFloat32Array()
	var nulls := PackedFloat32Array()
	var sum_abs_dy := 0.0
	var center_dx := PackedFloat32Array()
	var outer_dx := PackedFloat32Array()
	for gy in GRID_Y:
		var ay := clampi(int(roundf((0.10 + 0.80 * float(gy) / float(GRID_Y - 1)) * float(EVAL_H - 1))), PATCH_HALF + 2, EVAL_H - 1 - PATCH_HALF - 2)
		for gx in GRID_X:
			var u_x := 0.10 + 0.80 * float(gx) / float(GRID_X - 1)
			var ax := clampi(int(roundf(u_x * float(EVAL_W - 1))), PATCH_HALF + MAX_DX, EVAL_W - 1 - PATCH_HALF - MAX_DX)
			var cell := gy * GRID_X + gx
			grid_px[cell] = ax
			grid_py[cell] = ay
			var sa := 0.0
			var sa2 := 0.0
			for dy in range(-PATCH_HALF, PATCH_HALF + 1):
				var row := (ay + dy) * EVAL_W
				for dx in range(-PATCH_HALF, PATCH_HALF + 1):
					var v := ya[row + ax + dx]
					sa += v
					sa2 += v * v
			var mean_a := sa / 25.0
			var var_a := sa2 / 25.0 - mean_a * mean_a
			if var_a < MIN_STD_A * MIN_STD_A:
				continue
			textured += 1
			var inv_std_a := 1.0 / sqrt(var_a)
			var m := _match_patch(ya, yb, ax, ay, mean_a, inv_std_a)
			var m_best := maxf(
				_patch_zncc(ya, yb, ax, ay, ax, ay, mean_a, inv_std_a, true, false),
				maxf(_patch_zncc(ya, yb, ax, ay, ax - 2, ay, mean_a, inv_std_a, true, false),
					_patch_zncc(ya, yb, ax, ay, ax + 2, ay, mean_a, inv_std_a, true, false)))
			mirrors.append(m_best)
			nulls.append(_patch_zncc(ya, yb, ax, ay, ax + int(m.y), (ay + 16) % EVAL_H, mean_a, inv_std_a, false, true))
			if m.x >= MATCH_ZNCC and m.w >= MATCH_UNIQUENESS:
				if _patch_chroma_err(a, b, ax, ay, ax + int(m.y), ay + int(m.z)) <= MATCH_CHROMA:
					matched += 1
					znccs.append(m.x)
					sum_abs_dy += absf(m.z)
					grid_valid[cell] = 1
					grid_dx[cell] = m.y
					if absf(u_x - 0.5) < 0.22:
						center_dx.append(absf(m.y))
					elif absf(u_x - 0.5) > 0.30:
						outer_dx.append(absf(m.y))
	var match_frac := float(matched) / maxf(float(textured), 1.0)
	var med_zncc := _median(znccs)
	var med_mirror := _median(mirrors)
	var med_null := _median(nulls)
	var strong_macro := macro.x >= 0.90 and macro.y <= 0.055 and med_null < 0.10 and med_zncc >= 0.70
	var min_mf := 0.15 if strong_macro else MIN_MATCH_FRAC
	var score := 0.0
	if textured >= MIN_TEXTURED and matched > 0 and med_zncc >= MIN_MEDIAN_ZNCC and match_frac >= min_mf:
		if med_mirror <= med_zncc + 0.03 and med_zncc - med_null >= 0.25:
			var lift := maxf(0.0, med_zncc - maxf(med_null, 0.30))
			var vert_ok := clampf(1.0 - (sum_abs_dy / maxf(float(matched), 1.0)) * 0.45, 0.2, 1.0)
			var seam_boost := clampf((seam - 1.15) * 0.12, 0.0, 0.15) if match_frac >= 0.30 else 0.0
			var clean_boost := 0.10 if strong_macro else (0.07 if (macro.x >= 0.70 and macro.y <= 0.15 and med_null < 0.10 and med_zncc >= 0.72) else 0.0)
			score = lift * match_frac * vert_ok + seam_boost * match_frac + clean_boost
	var cos_falloff := 1.0
	if center_dx.size() >= 3 and outer_dx.size() >= 3:
		var mo := _median(outer_dx)
		if mo > 0.2:
			cos_falloff = _median(center_dx) / mo
	return {
		"score": score,
		"seam": seam,
		"match_frac": match_frac,
		"matched": matched,
		"textured": textured,
		"med_zncc": med_zncc,
		"med_mirror": med_mirror,
		"med_null": med_null,
		"stereo_cos_falloff": cos_falloff,
		"a": a,
		"b": b,
		"grid_valid": grid_valid,
		"grid_dx": grid_dx,
		"grid_px": grid_px,
		"grid_py": grid_py,
	}


static func _median(values: PackedFloat32Array) -> float:
	var n := values.size()
	if n == 0:
		return 0.0
	var copy := values.duplicate()
	copy.sort()
	if n % 2 == 1:
		return copy[n / 2]
	return 0.5 * (copy[n / 2 - 1] + copy[n / 2])
