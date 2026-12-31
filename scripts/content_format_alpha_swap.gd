class_name ContentFormatAlphaSwap
extends RefCounted

const EVAL_W := 72
const EVAL_H := 48
const GRID_X := 9
const GRID_Y := 6
const SWAP_MIN_MATCHES := 8
const SWAP_MIN_SPREAD := 0.45
const SWAP_EDGE_JUMP := 1.5
const SWAP_EDGE_MAX_JUMP := 10.0
const SWAP_EVIDENCE_MIN := 0.35
const SWAP_OCC_VETO := 0.25


static func detect_alpha(frame: Dictionary, raw_aspect: float) -> Dictionary:
	var w: int = frame["w"]
	var h: int = frame["h"]
	var r: PackedFloat32Array = frame["r"]
	var g: PackedFloat32Array = frame["g"]
	var b: PackedFloat32Array = frame["b"]
	var y: PackedFloat32Array = frame["y"]
	var stacked := _check_stacked_below(r, g, b, y, w, h)
	if stacked["mode"] != 0:
		return stacked
	if raw_aspect >= 1.8 and raw_aspect <= 2.2:
		var packed := _check_packed_corners(r, g, b, w, h)
		if packed["mode"] != 0:
			return packed
	return {"mode": 0, "confidence": 0.0}


static func _check_stacked_below(r: PackedFloat32Array, g: PackedFloat32Array, b: PackedFloat32Array, y: PackedFloat32Array, w: int, h: int) -> Dictionary:
	var hh := h / 2
	if hh < 16:
		return {"mode": 0, "confidence": 0.0}
	var sampled := 0
	var chroma_t := 0.0
	var mid_t := 0
	var chroma_b := 0.0
	var dark_b := 0
	var bright_b := 0
	for py in range(0, hh, 2):
		var ot := py * w
		var ob := (py + hh) * w
		for px in range(0, w, 2):
			var it := ot + px
			var ib := ob + px
			var ct := maxf(r[it], maxf(g[it], b[it])) - minf(r[it], minf(g[it], b[it]))
			var yt := y[it]
			chroma_t += ct
			if yt >= 0.14 and yt <= 0.84:
				mid_t += 1
			var cb := maxf(r[ib], maxf(g[ib], b[ib])) - minf(r[ib], minf(g[ib], b[ib]))
			var yb := y[ib]
			chroma_b += cb
			if yb < 0.14:
				dark_b += 1
			elif yb > 0.84:
				bright_b += 1
			sampled += 1
	var inv := 1.0 / maxf(float(sampled), 1.0)
	var mean_chroma_t := chroma_t * inv
	var midtone_t := float(mid_t) * inv
	var mean_chroma_b := chroma_b * inv
	var dark_frac := float(dark_b) * inv
	var bright_frac := float(bright_b) * inv
	var bimodal := dark_frac + bright_frac
	if mean_chroma_b >= 0.03 or bimodal <= 0.72 or dark_frac <= 0.04 or bright_frac <= 0.04:
		return {"mode": 0, "confidence": 0.0}
	if mean_chroma_t <= 0.055 and midtone_t <= 0.25:
		return {"mode": 0, "confidence": 0.0}
	var gt := PackedFloat32Array()
	var gb := PackedFloat32Array()
	gt.resize(32 * 16)
	gb.resize(32 * 16)
	var st := 0.0
	var sb := 0.0
	var idx := 0
	for gy in 16:
		var yt_i := clampi(int((float(gy) + 0.5) / 16.0 * float(hh - 1)), 0, hh - 2)
		var yb_i := yt_i + hh
		for gx in 32:
			var xi := clampi(int((float(gx) + 0.5) / 32.0 * float(w - 1)), 0, w - 2)
			var it := yt_i * w + xi
			var ib := yb_i * w + xi
			var gtv := absf(y[it + 1] - y[it]) + absf(y[it + w] - y[it])
			var gbv := absf(y[ib + 1] - y[ib]) + absf(y[ib + w] - y[ib])
			gt[idx] = gtv
			gb[idx] = gbv
			st += gtv
			sb += gbv
			idx += 1
	var count := float(gt.size())
	var mt := st / count
	var mb := sb / count
	var num := 0.0
	var dt := 0.0
	var db := 0.0
	for i in gt.size():
		var at := gt[i] - mt
		var ab := gb[i] - mb
		num += at * ab
		dt += at * at
		db += ab * ab
	var corr := num / maxf(sqrt(dt * db), 1e-6)
	if corr <= 0.22:
		return {"mode": 0, "confidence": 0.0}
	var conf := clampf(0.85 + (corr - 0.22) * 0.28 + (bimodal - 0.72) * 0.2, 0.85, 0.99)
	return {"mode": 2, "confidence": conf, "edge_corr": corr, "bimodal": bimodal}


static func _packed_alpha_uv(u: float, v: float) -> Vector2:
	var x := fposmod(0.4 * u + 0.7, 1.0)
	if u < 0.5:
		x = 0.4 * u + 0.4
	return Vector2(x, fposmod(0.4 * v + 0.8, 1.0))


static func _classify_packed(r: float, g: float, b: float) -> int:
	var lo := minf(r, minf(g, b))
	var hi := maxf(r, maxf(g, b))
	if hi < 0.15:
		return 0
	if (r > 0.35 and g < 0.30 and b < 0.30) or lo > 0.60:
		return 1
	return 2


static func _check_packed_corners(r: PackedFloat32Array, g: PackedFloat32Array, b: PackedFloat32Array, w: int, h: int) -> Dictionary:
	var l_mask := 0
	var l_other := 0
	var r_mask := 0
	var r_other := 0
	var both := 0
	var either := 0
	var count := 0
	var grid := 32
	for j in grid:
		var ey := (float(j) + 0.5) / float(grid)
		var gy := ey * 2.0 - 1.0
		for i in grid:
			var ex := (float(i) + 0.5) / float(grid)
			var gx := ex * 2.0 - 1.0
			if gx * gx + gy * gy > 1.0:
				continue
			var luv := _packed_alpha_uv(ex * 0.5, ey)
			var ruv := _packed_alpha_uv(0.5 + ex * 0.5, ey)
			var li := clampi(int(luv.y * float(h)), 0, h - 1) * w + clampi(int(luv.x * float(w)), 0, w - 1)
			var ri := clampi(int(ruv.y * float(h)), 0, h - 1) * w + clampi(int(ruv.x * float(w)), 0, w - 1)
			var lc := _classify_packed(r[li], g[li], b[li])
			var rc := _classify_packed(r[ri], g[ri], b[ri])
			if lc == 1:
				l_mask += 1
			elif lc == 2:
				l_other += 1
			if rc == 1:
				r_mask += 1
			elif rc == 2:
				r_other += 1
			if lc == 1 and rc == 1:
				both += 1
			if lc == 1 or rc == 1:
				either += 1
			count += 1
	if count <= 0:
		return {"mode": 0, "confidence": 0.0}
	var inv := 1.0 / float(count)
	var lm := float(l_mask) * inv
	var lo := float(l_other) * inv
	var rm := float(r_mask) * inv
	var ro := float(r_other) * inv
	var overlap := float(both) / maxf(float(either), 1.0)
	if lo <= 0.025 and ro <= 0.025 and lm >= 0.02 and lm <= 0.62 and rm >= 0.02 and rm <= 0.62 and overlap >= 0.60:
		return {"mode": 1, "confidence": clampf(0.86 + (overlap - 0.60) * 0.3, 0.86, 0.99)}
	return {"mode": 0, "confidence": 0.0}


static func _rgb_match_err(src: Dictionary, dst: Dictionary, sx: int, sy: int, dx: int) -> float:
	var sr: PackedFloat32Array = src["r"]
	var sg: PackedFloat32Array = src["g"]
	var sb: PackedFloat32Array = src["b"]
	var dr: PackedFloat32Array = dst["r"]
	var dg: PackedFloat32Array = dst["g"]
	var db: PackedFloat32Array = dst["b"]
	var px := clampi(sx, 0, EVAL_W - 1)
	var qx := clampi(sx + dx, 0, EVAL_W - 1)
	var err := 0.0
	var cnt := 0.0
	for oy in range(-1, 2):
		var row := clampi(sy + oy, 0, EVAL_H - 1) * EVAL_W
		var ia := row + px
		var ib := row + qx
		err += absf(sr[ia] - dr[ib]) + absf(sg[ia] - dg[ib]) + absf(sb[ia] - db[ib])
		cnt += 1.0
	return err / maxf(cnt * 3.0, 1.0)


static func _rgb_dist(img: Dictionary, x0: int, y0: int, x1: int, y1: int) -> float:
	var ir: PackedFloat32Array = img["r"]
	var ig: PackedFloat32Array = img["g"]
	var ib: PackedFloat32Array = img["b"]
	var px0 := clampi(x0, 0, EVAL_W - 1)
	var px1 := clampi(x1, 0, EVAL_W - 1)
	var err := 0.0
	var cnt := 0.0
	for oy in range(-1, 2):
		var r0 := clampi(y0 + oy, 0, EVAL_H - 1) * EVAL_W + px0
		var r1 := clampi(y1 + oy, 0, EVAL_H - 1) * EVAL_W + px1
		err += absf(ir[r0] - ir[r1]) + absf(ig[r0] - ig[r1]) + absf(ib[r0] - ib[r1])
		cnt += 1.0
	return err / maxf(cnt * 3.0, 1.0)


static func detect_eye_swap(eval_data: Dictionary) -> Dictionary:
	var empty := {"valid": false, "swap_evidence": 0.0, "occ_score": 0.0, "vergence_score": 0.0, "vert_score": 0.0}
	if eval_data.is_empty() or int(eval_data.get("matched", 0)) < SWAP_MIN_MATCHES:
		return empty
	var gv: PackedByteArray = eval_data["grid_valid"]
	var gdx: PackedFloat32Array = eval_data["grid_dx"]
	var gpx: PackedInt32Array = eval_data["grid_px"]
	var gpy: PackedInt32Array = eval_data["grid_py"]
	var img_a: Dictionary = eval_data["a"]
	var img_b: Dictionary = eval_data["b"]
	var close_vals := PackedFloat32Array()
	var top_sum := 0.0
	var top_cnt := 0
	var bot_sum := 0.0
	var bot_cnt := 0
	var sum_c := 0.0
	var sum_c2 := 0.0
	for gy in GRID_Y:
		for gx in GRID_X:
			var cell := gy * GRID_X + gx
			if gv[cell] == 0:
				continue
			var c := -gdx[cell]
			close_vals.append(c)
			sum_c += c
			sum_c2 += c * c
			if gy <= 1:
				top_sum += c
				top_cnt += 1
			elif gy >= 4:
				bot_sum += c
				bot_cnt += 1
	var n := close_vals.size()
	if n < SWAP_MIN_MATCHES:
		return empty
	var mean_c := sum_c / float(n)
	var std_c := sqrt(maxf(0.0, sum_c2 / float(n) - mean_c * mean_c))
	if std_c < SWAP_MIN_SPREAD:
		return empty
	close_vals.sort()
	var i20 := int(float(n - 1) * 0.20)
	var i80 := int(float(n - 1) * 0.80)
	var p20 := close_vals[i20]
	var p80 := close_vals[i80]
	var trim_sum := 0.0
	for k in range(i20, i80 + 1):
		trim_sum += close_vals[k]
	var trim_mean := trim_sum / float(i80 - i20 + 1)
	var iqr := maxf(p80 - p20, 1.5)
	var vergence := clampf((trim_mean * 1.4 + (p80 + p20) * 0.35) / iqr, -1.0, 1.0)
	var vert := 0.0
	if top_cnt >= 2 and bot_cnt >= 2:
		vert = clampf((bot_sum / float(bot_cnt) - top_sum / float(top_cnt)) / maxf(std_c * 2.0, 1.0), -1.0, 1.0)
	var occ_weighted := 0.0
	var occ_weight := 0.0
	for gy in GRID_Y:
		for gx in range(GRID_X - 1):
			var c0 := gy * GRID_X + gx
			var c1 := c0 + 1
			if gv[c0] == 0 or gv[c1] == 0:
				continue
			var dx0 := int(roundf(gdx[c0]))
			var dx1 := int(roundf(gdx[c1]))
			var d_diff := dx1 - dx0
			var abs_diff := absf(float(d_diff))
			if abs_diff < SWAP_EDGE_JUMP or abs_diff > SWAP_EDGE_MAX_JUMP:
				continue
			var w_edge := minf(abs_diff, 6.0)
			var py := gpy[c0]
			var x0 := gpx[c0]
			var x1 := gpx[c1]
			if d_diff < 0:
				var best_sx := (x0 + x1) / 2
				var best_unm := -1.0
				for sx in range(x0 + 1, x1):
					var e0 := _rgb_match_err(img_a, img_b, sx, py, dx0)
					var e1 := _rgb_match_err(img_a, img_b, sx, py, dx1)
					var unm := minf(e0, e1)
					if unm > best_unm:
						best_unm = unm
						best_sx = sx
				if best_unm >= 0.08:
					var xl := x0
					for sx in range(best_sx - 1, x0 - 1, -1):
						if _rgb_match_err(img_a, img_b, sx, py, dx0) < best_unm * 0.72:
							xl = sx
							break
					var xr := x1
					for sx in range(best_sx + 1, x1 + 1):
						if _rgb_match_err(img_a, img_b, sx, py, dx1) < best_unm * 0.72:
							xr = sx
							break
					var d_l := _rgb_dist(img_a, best_sx, py, xl, py)
					var d_r := _rgb_dist(img_a, best_sx, py, xr, py)
					occ_weighted += w_edge * clampf((d_r - d_l) / maxf(d_l + d_r, 0.05), -1.0, 1.0)
					occ_weight += w_edge
			else:
				var bx0 := clampi(x0 + dx0, 1, EVAL_W - 2)
				var bx1 := clampi(x1 + dx1, 1, EVAL_W - 2)
				if bx1 - bx0 >= 2:
					var best_bx := (bx0 + bx1) / 2
					var best_unm := -1.0
					for bx in range(bx0 + 1, bx1):
						var e0 := _rgb_match_err(img_b, img_a, bx, py, -dx0)
						var e1 := _rgb_match_err(img_b, img_a, bx, py, -dx1)
						var unm := minf(e0, e1)
						if unm > best_unm:
							best_unm = unm
							best_bx = bx
					if best_unm >= 0.08:
						var bxl := bx0
						for bx in range(best_bx - 1, bx0 - 1, -1):
							if _rgb_match_err(img_b, img_a, bx, py, -dx0) < best_unm * 0.72:
								bxl = bx
								break
						var bxr := bx1
						for bx in range(best_bx + 1, bx1 + 1):
							if _rgb_match_err(img_b, img_a, bx, py, -dx1) < best_unm * 0.72:
								bxr = bx
								break
						var d_l := _rgb_dist(img_b, best_bx, py, bxl, py)
						var d_r := _rgb_dist(img_b, best_bx, py, bxr, py)
						occ_weighted += w_edge * clampf((d_l - d_r) / maxf(d_l + d_r, 0.05), -1.0, 1.0)
						occ_weight += w_edge
	var occ := clampf(occ_weighted / occ_weight, -1.0, 1.0) if occ_weight > 0.0 else 0.0
	var valid := false
	var evidence := 0.0
	if occ_weight > 0.0:
		evidence = -(0.55 * vergence + 0.30 * occ + 0.15 * vert)
		valid = true
	else:
		evidence = -(0.80 * vergence + 0.20 * vert)
		valid = absf(trim_mean) >= 0.85
	return {
		"valid": valid,
		"swap_evidence": evidence,
		"occ_score": occ,
		"vergence_score": vergence,
		"vert_score": vert,
	}
