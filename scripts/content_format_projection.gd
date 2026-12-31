class_name ContentFormatProjection
extends RefCounted

const ContentFormatStereo := preload("res://scripts/content_format_stereo.gd")
const ContentFormatFusion := preload("res://scripts/content_format_fusion.gd")

const CUBE_NORMALS := [
	Vector3.RIGHT,
	Vector3.LEFT,
	Vector3.UP,
	Vector3.DOWN,
	Vector3.FORWARD,
	Vector3.BACK,
]
const CUBE_SAMPLES := 20
const CUBE_EPS := 0.04
const CURV_SIZE := 64
const RADIAL_RAYS := 36
const RADIAL_STEPS := 48
const WRAP_ROWS := 64

static var _cube_mutex := Mutex.new()
static var _cube_edges_eac: Array = []
static var _cube_edges_std: Array = []


static func _cube_basis(face: int, eac: bool) -> Array:
	if eac:
		match face:
			0: return [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0), Vector2(2, 0)]
			1: return [Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0), Vector2(0, 0)]
			2: return [Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector2(2, 1)]
			3: return [Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector2(0, 1)]
			4: return [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0), Vector2(1, 0)]
			_: return [Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector2(1, 1)]
	match face:
		0: return [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0), Vector2(0, 0)]
		1: return [Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0), Vector2(1, 0)]
		2: return [Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector2(2, 0)]
		3: return [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector2(0, 1)]
		4: return [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0), Vector2(1, 1)]
		_: return [Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector2(2, 1)]


static func _cube_face_uv(d: Vector3, face: int, eac: bool) -> Vector2:
	var basis := _cube_basis(face, eac)
	var n: Vector3 = basis[0]
	var u: Vector3 = basis[1]
	var v: Vector3 = basis[2]
	var cell: Vector2 = basis[3]
	var depth := maxf(d.dot(n), 1e-5)
	var sx := d.dot(u) / depth
	var sy := d.dot(v) / depth
	if eac:
		sx = atan(sx) * (4.0 / PI)
		sy = atan(sy) * (4.0 / PI)
	return Vector2((cell.x + clampf(sx * 0.5 + 0.5, 0.0, 1.0)) / 3.0, (cell.y + clampf(sy * 0.5 + 0.5, 0.0, 1.0)) / 2.0)


static func _build_cube_edges(eac: bool) -> Array:
	var edges: Array = []
	for i in 6:
		var ni: Vector3 = CUBE_NORMALS[i]
		for j in range(i + 1, 6):
			var nj: Vector3 = CUBE_NORMALS[j]
			if absf(ni.dot(nj)) > 0.1:
				continue
			var tangent := ni.cross(nj)
			var uvs_a := PackedVector2Array()
			var uvs_b := PackedVector2Array()
			var uvs_ctrl := PackedVector2Array()
			uvs_a.resize(CUBE_SAMPLES)
			uvs_b.resize(CUBE_SAMPLES)
			uvs_ctrl.resize(CUBE_SAMPLES)
			for s in CUBE_SAMPLES:
				var t := -0.92 + 1.84 * float(s) / float(CUBE_SAMPLES - 1)
				var base := ni + nj + tangent * t
				uvs_a[s] = _cube_face_uv(base - nj * CUBE_EPS, i, eac)
				uvs_b[s] = _cube_face_uv(base - ni * CUBE_EPS, j, eac)
				uvs_ctrl[s] = _cube_face_uv((ni + nj - tangent * t) - ni * CUBE_EPS, j, eac)
			edges.append([uvs_a, uvs_b, uvs_ctrl])
	return edges


static func _sample_rgb(frame: Dictionary, region: Rect2i, u: float, v: float) -> Vector3:
	var fw: int = frame["w"]
	var fh: int = frame["h"]
	var fx := clampf(float(region.position.x) + clampf(u, 0.0, 1.0) * float(maxi(region.size.x - 1, 1)), 0.0, float(fw - 1))
	var fy := clampf(float(region.position.y) + clampf(v, 0.0, 1.0) * float(maxi(region.size.y - 1, 1)), 0.0, float(fh - 1))
	var x0 := int(floorf(fx))
	var y0 := int(floorf(fy))
	var x1 := mini(x0 + 1, fw - 1)
	var y1 := mini(y0 + 1, fh - 1)
	var wx := fx - float(x0)
	var wy := fy - float(y0)
	var i00 := y0 * fw + x0
	var i10 := y0 * fw + x1
	var i01 := y1 * fw + x0
	var i11 := y1 * fw + x1
	var w00 := (1.0 - wx) * (1.0 - wy)
	var w10 := wx * (1.0 - wy)
	var w01 := (1.0 - wx) * wy
	var w11 := wx * wy
	var fr: PackedFloat32Array = frame["r"]
	var fg: PackedFloat32Array = frame["g"]
	var fb: PackedFloat32Array = frame["b"]
	return Vector3(
		fr[i00] * w00 + fr[i10] * w10 + fr[i01] * w01 + fr[i11] * w11,
		fg[i00] * w00 + fg[i10] * w10 + fg[i01] * w01 + fg[i11] * w11,
		fb[i00] * w00 + fb[i10] * w10 + fb[i01] * w01 + fb[i11] * w11
	)


static func _sample_luma(frame: Dictionary, region: Rect2i, u: float, v: float) -> float:
	var fw: int = frame["w"]
	var fh: int = frame["h"]
	var fx := clampf(float(region.position.x) + clampf(u, 0.0, 1.0) * float(maxi(region.size.x - 1, 1)), 0.0, float(fw - 1))
	var fy := clampf(float(region.position.y) + clampf(v, 0.0, 1.0) * float(maxi(region.size.y - 1, 1)), 0.0, float(fh - 1))
	var x0 := int(floorf(fx))
	var y0 := int(floorf(fy))
	var x1 := mini(x0 + 1, fw - 1)
	var y1 := mini(y0 + 1, fh - 1)
	var wx := fx - float(x0)
	var wy := fy - float(y0)
	var y: PackedFloat32Array = frame["y"]
	return y[y0 * fw + x0] * (1.0 - wx) * (1.0 - wy) + y[y0 * fw + x1] * wx * (1.0 - wy) + y[y1 * fw + x0] * (1.0 - wx) * wy + y[y1 * fw + x1] * wx * wy


static func _rgb_dist(a: Vector3, b: Vector3) -> float:
	return (absf(a.x - b.x) + absf(a.y - b.y) + absf(a.z - b.z)) * (1.0 / 3.0)


static func _cube_topology_score(frame: Dictionary, region: Rect2i, eac: bool) -> Dictionary:
	if (eac and _cube_edges_eac.is_empty()) or (not eac and _cube_edges_std.is_empty()):
		_cube_mutex.lock()
		if eac and _cube_edges_eac.is_empty():
			_cube_edges_eac = _build_cube_edges(true)
		elif not eac and _cube_edges_std.is_empty():
			_cube_edges_std = _build_cube_edges(false)
		_cube_mutex.unlock()
	var edges: Array = _cube_edges_eac if eac else _cube_edges_std
	var match_errs := PackedFloat32Array()
	var ctrl_errs := PackedFloat32Array()
	var active_edges := 0
	for edge: Array in edges:
		var uvs_a: PackedVector2Array = edge[0]
		var uvs_b: PackedVector2Array = edge[1]
		var uvs_c: PackedVector2Array = edge[2]
		var em := PackedFloat32Array()
		var ec := PackedFloat32Array()
		var mn_l := 1.0
		var mx_l := 0.0
		for s in CUBE_SAMPLES:
			var ca := _sample_rgb(frame, region, uvs_a[s].x, uvs_a[s].y)
			var cb := _sample_rgb(frame, region, uvs_b[s].x, uvs_b[s].y)
			var cc := _sample_rgb(frame, region, uvs_c[s].x, uvs_c[s].y)
			var l := 0.299 * ca.x + 0.587 * ca.y + 0.114 * ca.z
			mn_l = minf(mn_l, l)
			mx_l = maxf(mx_l, l)
			em.append(_rgb_dist(ca, cb))
			ec.append(_rgb_dist(ca, cc))
		if mx_l - mn_l < 0.04:
			continue
		active_edges += 1
		match_errs.append(ContentFormatStereo._median(em))
		ctrl_errs.append(ContentFormatStereo._median(ec))
	if active_edges < 4:
		return {"cont": -0.5, "active": active_edges, "e_match": 1.0, "e_ctrl": 0.0}
	var e_match := ContentFormatStereo._median(match_errs)
	var e_ctrl := ContentFormatStereo._median(ctrl_errs)
	return {"cont": clampf(1.0 - e_match / maxf(e_ctrl, 0.02), -0.5, 1.0), "active": active_edges, "e_match": e_match, "e_ctrl": e_ctrl}


static func _line_seam_ratio(frame: Dictionary, region: Rect2i, pos_frac: float, vertical: bool, range_lo: float, range_hi: float) -> float:
	var n := 32
	var seam := 0.0
	var ref_a := 0.0
	var ref_b := 0.0
	var d_step := 1.0 / float(maxi(region.size.x if vertical else region.size.y, 16))
	for i in n:
		var t := lerpf(range_lo, range_hi, (float(i) + 0.5) / float(n))
		if vertical:
			var ca := _sample_rgb(frame, region, pos_frac - d_step, t)
			var cb := _sample_rgb(frame, region, pos_frac + d_step, t)
			seam += _rgb_dist(ca, cb)
			ref_a += _rgb_dist(_sample_rgb(frame, region, pos_frac - d_step * 3.0, t), ca)
			ref_b += _rgb_dist(cb, _sample_rgb(frame, region, pos_frac + d_step * 3.0, t))
		else:
			var ca := _sample_rgb(frame, region, t, pos_frac - d_step)
			var cb := _sample_rgb(frame, region, t, pos_frac + d_step)
			seam += _rgb_dist(ca, cb)
			ref_a += _rgb_dist(_sample_rgb(frame, region, t, pos_frac - d_step * 3.0), ca)
			ref_b += _rgb_dist(cb, _sample_rgb(frame, region, t, pos_frac + d_step * 3.0))
	var ref := maxf(0.5 * (ref_a + ref_b) / float(n), 0.008)
	return (seam / float(n)) / ref


static func _detect_fisheye_circle(frame: Dictionary, region: Rect2i) -> Dictionary:
	var eye_aspect := float(region.size.x) / maxf(float(region.size.y), 1.0)
	var norm_aspect := absf(eye_aspect - 1.0) > 0.08
	var rx_scale := (1.0 / eye_aspect) if (norm_aspect and eye_aspect > 1.0) else 1.0
	var ry_scale := eye_aspect if (norm_aspect and eye_aspect < 1.0) else 1.0
	var radii := PackedFloat32Array()
	var rect_radii := PackedFloat32Array()
	var diag_dark := 0
	var diag_total := 0
	for k in RADIAL_RAYS:
		var ang := TAU * float(k) / float(RADIAL_RAYS)
		var ca := cos(ang)
		var sa := sin(ang)
		var is_diag := absf(cos(2.0 * ang)) < 0.5
		if is_diag:
			diag_total += 1
		var hit := -1.0
		for s in RADIAL_STEPS:
			var r_val := lerpf(0.20, 0.68, float(s) / float(RADIAL_STEPS - 1))
			var u := 0.5 + ca * r_val * rx_scale
			var v := 0.5 + sa * r_val * ry_scale
			if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
				break
			if _sample_luma(frame, region, u, v) < 0.06:
				var stays_dark := true
				for chk: float in [0.03, 0.06]:
					var cu: float = 0.5 + ca * (r_val + chk) * rx_scale
					var cv: float = 0.5 + sa * (r_val + chk) * ry_scale
					if cu >= 0.0 and cu <= 1.0 and cv >= 0.0 and cv <= 1.0 and _sample_luma(frame, region, cu, cv) >= 0.08:
						stays_dark = false
						break
				if stays_dark:
					hit = r_val
					break
		if hit > 0.0:
			radii.append(hit)
			rect_radii.append(minf(0.5 / maxf(absf(ca) * rx_scale, 1e-4), 0.5 / maxf(absf(sa) * ry_scale, 1e-4)))
			if is_diag and hit >= 0.40 and hit <= 0.53:
				diag_dark += 1
	var corner_dark := 0
	var corner_total := 0
	var inner_sum := 0.0
	var inner_sum2 := 0.0
	var inner_n := 0
	for gy in 24:
		var v := (float(gy) + 0.5) / 24.0
		for gx in 24:
			var u := (float(gx) + 0.5) / 24.0
			var d := Vector2((u - 0.5) / rx_scale, (v - 0.5) / ry_scale).length()
			var l := _sample_luma(frame, region, u, v)
			if d > 0.52:
				corner_total += 1
				if l < 0.055:
					corner_dark += 1
			elif d < 0.40:
				inner_sum += l
				inner_sum2 += l * l
				inner_n += 1
	var corner_dark_frac := float(corner_dark) / maxf(float(corner_total), 1.0)
	var inner_mean := inner_sum / maxf(float(inner_n), 1.0)
	var inner_var := maxf(0.0, inner_sum2 / maxf(float(inner_n), 1.0) - inner_mean * inner_mean)
	var diag_frac := float(diag_dark) / maxf(float(diag_total), 1.0)
	var med_r := ContentFormatStereo._median(radii)
	var mad_circle := 1.0
	var mad_rect := 1.0
	if radii.size() >= 8:
		var dc := PackedFloat32Array()
		var dr := PackedFloat32Array()
		for i in radii.size():
			dc.append(absf(radii[i] - med_r))
			dr.append(absf(radii[i] - rect_radii[i] * (med_r / 0.5)))
		mad_circle = ContentFormatStereo._median(dc)
		mad_rect = ContentFormatStereo._median(dr)
	var is_circle := diag_frac >= 0.70 and corner_dark_frac >= 0.65 and inner_var >= 0.002 and mad_circle < 0.032 and mad_circle < mad_rect * 0.45
	return {"is_circle": is_circle, "radius": med_r, "diag_dark": diag_frac, "corner_dark": corner_dark_frac, "mad_circle": mad_circle, "mad_rect": mad_rect}


static func _detect_wrap_360(frame: Dictionary, region: Rect2i) -> Dictionary:
	var l_r := PackedFloat32Array(); var l_g := PackedFloat32Array(); var l_b := PackedFloat32Array()
	var r_r := PackedFloat32Array(); var r_g := PackedFloat32Array(); var r_b := PackedFloat32Array()
	l_r.resize(WRAP_ROWS); l_g.resize(WRAP_ROWS); l_b.resize(WRAP_ROWS)
	r_r.resize(WRAP_ROWS); r_g.resize(WRAP_ROWS); r_b.resize(WRAP_ROWS)
	var e_wrap := 0.0
	var e_adj := PackedFloat32Array()
	var e_far := PackedFloat32Array()
	var sum_l := Vector3.ZERO
	var sum_r := Vector3.ZERO
	for i in WRAP_ROWS:
		var v := lerpf(0.06, 0.94, float(i) / float(WRAP_ROWS - 1))
		var cl := _sample_rgb(frame, region, 0.01, v)
		var cr := _sample_rgb(frame, region, 0.99, v)
		l_r[i] = cl.x; l_g[i] = cl.y; l_b[i] = cl.z
		r_r[i] = cr.x; r_g[i] = cr.y; r_b[i] = cr.z
		sum_l += cl
		sum_r += cr
		e_wrap += _rgb_dist(cl, cr)
		e_adj.append(_rgb_dist(_sample_rgb(frame, region, 0.25, v), _sample_rgb(frame, region, 0.27, v)))
		e_far.append(_rgb_dist(_sample_rgb(frame, region, 0.20, v), _sample_rgb(frame, region, 0.70, v)))
	var inv := 1.0 / float(WRAP_ROWS)
	e_wrap *= inv
	var ml := sum_l * inv
	var mr := sum_r * inv
	var num := 0.0
	var dl := 0.0
	var dr := 0.0
	for i in WRAP_ROWS:
		var al := Vector3(l_r[i], l_g[i], l_b[i]) - ml
		var ar := Vector3(r_r[i], r_g[i], r_b[i]) - mr
		num += al.dot(ar)
		dl += al.length_squared()
		dr += ar.length_squared()
	if sqrt(dl * inv / 3.0) < 0.03 or sqrt(dr * inv / 3.0) < 0.03:
		return {"s_wrap": 0.0, "zncc": 0.0, "seam_match": 0.0}
	var zncc := num / maxf(sqrt(dl * dr), 1e-6)
	var adj := ContentFormatStereo._median(e_adj)
	var far := ContentFormatStereo._median(e_far)
	var seam_match := clampf((far - e_wrap) / maxf(far - adj, 0.015), 0.0, 1.0)
	return {"s_wrap": clampf(0.55 * maxf(0.0, zncc) + 0.45 * seam_match, 0.0, 1.0), "zncc": zncc, "seam_match": seam_match}


static func _band_anisotropy(grid: PackedFloat32Array, gw: int, y0: int, y1: int) -> Vector2:
	var ex := 0.0
	var ey := 0.0
	var sum := 0.0
	var sum2 := 0.0
	var prod := 0.0
	var cnt := 0.0
	for py in range(y0, y1):
		var row := py * gw
		for px in range(1, gw - 3):
			var c := grid[row + px]
			ex += absf(grid[row + px + 1] - grid[row + px - 1])
			ey += absf(grid[(py + 1) * gw + px] - grid[(py - 1) * gw + px])
			sum += c
			sum2 += c * c
			prod += c * grid[row + px + 3]
			cnt += 1.0
	if cnt <= 0.0:
		return Vector2(0.5, 0.0)
	var mean := sum / cnt
	var v := sum2 / cnt - mean * mean
	var rh := (prod / cnt - mean * mean) / v if v > 1e-4 else 0.0
	return Vector2(ex / maxf(ex + ey, 1e-5), clampf(rh, -1.0, 1.0))


static func _detect_curvature_and_polar(frame: Dictionary, region: Rect2i) -> Dictionary:
	var eye_aspect := float(region.size.x) / maxf(float(region.size.y), 1.0)
	var gw := clampi(roundi(float(CURV_SIZE) * clampf(eye_aspect, 0.75, 2.2)), 48, 112)
	var gh := CURV_SIZE
	var fw: int = frame["w"]
	var fh: int = frame["h"]
	var fy: PackedFloat32Array = frame["y"]
	var rx := float(region.position.x)
	var ry := float(region.position.y)
	var sx := float(maxi(region.size.x - 1, 1)) / float(gw - 1)
	var sy := float(maxi(region.size.y - 1, 1)) / float(gh - 1)
	var x_lut := PackedInt32Array()
	var y_lut := PackedInt32Array()
	x_lut.resize(gw)
	y_lut.resize(gh)
	for px in gw:
		x_lut[px] = clampi(roundi(rx + float(px) * sx), 0, fw - 1)
	for py in gh:
		y_lut[py] = clampi(roundi(ry + float(py) * sy), 0, fh - 1) * fw
	var grid := PackedFloat32Array()
	grid.resize(gw * gh)
	for py in gh:
		var src_row := y_lut[py]
		var dst_row := py * gw
		for px in gw:
			grid[dst_row + px] = fy[src_row + x_lut[px]]
	var top := _band_anisotropy(grid, gw, 2, int(gh * 0.14))
	var eq := _band_anisotropy(grid, gw, int(gh * 0.34), int(gh * 0.66))
	var bot := _band_anisotropy(grid, gw, int(gh * 0.86), gh - 2)
	var aniso_drop := minf(eq.x - top.x, eq.x - bot.x)
	var corr_rise := minf(top.y - eq.y, bot.y - eq.y)
	var s_polar := clampf(aniso_drop * 3.2 + maxf(0.0, corr_rise) * 0.9, -0.5, 1.0)
	var h_num := 0.0
	var h_den := 0.0
	var v_num := 0.0
	var v_den := 0.0
	for py in range(2, gh - 2):
		var v := float(py) / float(gh - 1)
		if absf(v - 0.5) <= 0.15:
			continue
		for px in range(2, gw - 2):
			var u := float(px) / float(gw - 1)
			if absf(u - 0.5) <= 0.15:
				continue
			var r0 := (py - 1) * gw + px
			var r1 := py * gw + px
			var r2 := (py + 1) * gw + px
			var gx := (-grid[r0 - 1] + grid[r0 + 1] - 2.0 * grid[r1 - 1] + 2.0 * grid[r1 + 1] - grid[r2 - 1] + grid[r2 + 1]) * 0.25
			var gy := (-grid[r0 - 1] - 2.0 * grid[r0] - grid[r0 + 1] + grid[r2 - 1] + 2.0 * grid[r2] + grid[r2 + 1]) * 0.25
			var mag := sqrt(gx * gx + gy * gy)
			if mag < 0.04:
				continue
			var sign_q := 1.0 if (0.5 - u) * (0.5 - v) > 0.0 else -1.0
			if absf(gy) > 1.25 * absf(gx):
				h_num += mag * sign_q * clampf(gx / gy, -0.8, 0.8)
				h_den += mag
			elif absf(gx) > 1.25 * absf(gy):
				v_num += mag * sign_q * clampf(gy / gx, -0.8, 0.8)
				v_den += mag
	return {
		"s_polar": s_polar,
		"aniso_drop": aniso_drop,
		"erp_bow": h_num / h_den if h_den > 0.5 else 0.0,
		"vert_bow": v_num / v_den if v_den > 0.5 else 0.0,
		"h_weight": h_den,
		"v_weight": v_den,
	}


static func analyze_projection(frame: Dictionary, region: Rect2i, stereo_info: Dictionary, alpha_mode: int) -> Dictionary:
	var eye_aspect := float(region.size.x) / maxf(float(region.size.y), 1.0)
	var eac_topo := _cube_topology_score(frame, region, true)
	var std_topo := _cube_topology_score(frame, region, false)
	var seam_y50 := _line_seam_ratio(frame, region, 0.5, false, 0.05, 0.95)
	var seam_x33_t := _line_seam_ratio(frame, region, 1.0 / 3.0, true, 0.05, 0.45)
	var seam_x66_t := _line_seam_ratio(frame, region, 2.0 / 3.0, true, 0.05, 0.45)
	var seam_x33_b := _line_seam_ratio(frame, region, 1.0 / 3.0, true, 0.55, 0.95)
	var seam_x66_b := _line_seam_ratio(frame, region, 2.0 / 3.0, true, 0.55, 0.95)
	var circle := _detect_fisheye_circle(frame, region)
	var wrap := _detect_wrap_360(frame, region)
	var curv := _detect_curvature_and_polar(frame, region)
	var cos_falloff: float = stereo_info.get("stereo_cos_falloff", 1.0)
	var is_mirrored: bool = bool(stereo_info.get("is_mirrored", false))
	if is_mirrored:
		wrap = {"s_wrap": 0.0, "zncc": 0.0, "seam_match": 0.0}
	var logits := ContentFormatFusion.score_logits(eye_aspect, eac_topo, std_topo, seam_y50, seam_x33_t, seam_x66_t, seam_x33_b, seam_x66_b, circle, wrap, curv, cos_falloff, alpha_mode, int(stereo_info.get("stereo", 0)))
	var fov := 180.0
	if bool(circle["is_circle"]) and float(curv["vert_bow"]) > 0.42:
		fov = 200.0
	return {
		"logits": logits,
		"fov": fov,
		"eye_aspect": eye_aspect,
		"eac_cont": float(eac_topo["cont"]),
		"std_cont": float(std_topo["cont"]),
		"seam_y50": seam_y50,
		"seam_top": 0.5 * (seam_x33_t + seam_x66_t),
		"seam_bot": 0.5 * (seam_x33_b + seam_x66_b),
		"is_circle": bool(circle["is_circle"]),
		"s_wrap": float(wrap["s_wrap"]),
		"s_polar": float(curv["s_polar"]),
		"erp_bow": float(curv["erp_bow"]),
		"vert_bow": float(curv["vert_bow"]),
		"cos_falloff": cos_falloff,
	}


static func fuse_frames(frame_results: Array, binary_meta: Dictionary) -> Dictionary:
	return ContentFormatFusion.fuse_frames(frame_results, binary_meta)
