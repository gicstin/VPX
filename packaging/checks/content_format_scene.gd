extends RefCounted

const BOXES := [
	[Vector3(-1.35, -2.2, -1.75), Vector3(-0.75, 0.45, -1.25), Vector3(0.95, 0.28, 0.18)],
	[Vector3(0.65, -2.2, -2.35), Vector3(1.35, 0.85, -1.75), Vector3(0.18, 0.82, 0.92)],
	[Vector3(-0.25, -2.2, -3.15), Vector3(0.45, 0.20, -2.65), Vector3(0.92, 0.78, 0.20)],
]


static func _hash2(ix: int, iy: int, seed_v: int) -> float:
	var h := (ix * 374761393 + iy * 668265263 + seed_v * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xfff) / 4095.0


static func _checker_tex(u: float, v: float, base_a: Color, base_b: Color, freq: float, seed_v: int) -> Color:
	var gx := int(floorf(u * freq))
	var gy := int(floorf(v * freq))
	var fx := u * freq - float(gx)
	var fy := v * freq - float(gy)
	var n := _hash2(gx, gy, seed_v)
	var c := base_a.lerp(base_b, n)
	var border := 1.0 if (fx < 0.08 or fy < 0.08) else 0.0
	var fine := _hash2(int(floorf(u * freq * 3.0)), int(floorf(v * freq * 3.0)), seed_v + 17)
	c = c * (0.78 + 0.34 * fine)
	if border > 0.5:
		c = c * 0.42
	return Color(clampf(c.r, 0.05, 0.98), clampf(c.g, 0.05, 0.98), clampf(c.b, 0.05, 0.98))


static func _hit_aabb(ro: Vector3, rd: Vector3, mn: Vector3, mx: Vector3) -> Vector2:
	var inv_x := 1.0 / (rd.x if absf(rd.x) > 1e-6 else 1e-6)
	var inv_y := 1.0 / (rd.y if absf(rd.y) > 1e-6 else 1e-6)
	var inv_z := 1.0 / (rd.z if absf(rd.z) > 1e-6 else 1e-6)
	var tx1 := (mn.x - ro.x) * inv_x
	var tx2 := (mx.x - ro.x) * inv_x
	var tmin := minf(tx1, tx2)
	var tmax := maxf(tx1, tx2)
	var ty1 := (mn.y - ro.y) * inv_y
	var ty2 := (mx.y - ro.y) * inv_y
	tmin = maxf(tmin, minf(ty1, ty2))
	tmax = minf(tmax, maxf(ty1, ty2))
	var tz1 := (mn.z - ro.z) * inv_z
	var tz2 := (mx.z - ro.z) * inv_z
	tmin = maxf(tmin, minf(tz1, tz2))
	tmax = minf(tmax, maxf(tz1, tz2))
	return Vector2(tmin, tmax)


static func _trace(ro: Vector3, rd: Vector3, alt_scene := false) -> Color:
	var best_t := 1e9
	var best_c := Color(0.5, 0.5, 0.5)
	if not alt_scene:
		for bi in BOXES.size():
			var box: Array = BOXES[bi]
			var mn: Vector3 = box[0]
			var mx: Vector3 = box[1]
			var col_v: Vector3 = box[2]
			var hit := _hit_aabb(ro, rd, mn, mx)
			if hit.y >= maxf(hit.x, 0.05) and hit.x > 0.05 and hit.x < best_t:
				best_t = hit.x
				var p := ro + rd * best_t
				var u := (p.x - mn.x) / maxf(mx.x - mn.x, 0.01) + (p.z - mn.z) / maxf(mx.z - mn.z, 0.01)
				var v := (p.y - mn.y) / maxf(mx.y - mn.y, 0.01)
				var ca := Color(col_v.x, col_v.y, col_v.z)
				var cb := Color(col_v.x * 0.45 + 0.15, col_v.y * 0.45 + 0.25, col_v.z * 0.45 + 0.15)
				best_c = _checker_tex(u, v, ca, cb, 5.0, 100 + bi * 19)
				if absf(p.y - mx.y) < 0.02:
					best_c = best_c * 1.15
	var room_faces := [
		[-5.0, 2, -1.0],
		[5.0, 2, 1.0],
		[-5.0, 0, -1.0],
		[5.0, 0, 1.0],
		[-2.2, 1, -1.0],
		[2.6, 1, 1.0],
	]
	for fi in room_faces.size():
		var f: Array = room_faces[fi]
		var plane: float = f[0]
		var axis: int = f[1]
		var comp := rd[axis]
		if absf(comp) < 1e-6:
			continue
		var t := (plane - ro[axis]) / comp
		if t <= 0.05 or t >= best_t:
			continue
		var p := ro + rd * t
		if absf(p.x) > 5.02 or absf(p.z) > 5.02 or p.y < -2.22 or p.y > 2.62:
			continue
		best_t = t
		if alt_scene:
			best_c = _room_color_alt(fi, p)
		else:
			best_c = _room_color(fi, p)
	return best_c


static func _room_color(fi: int, p: Vector3) -> Color:
	match fi:
		0: return _checker_tex((p.x + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.86, 0.34, 0.26), Color(0.95, 0.80, 0.42), 8.0, 11)
		1: return _checker_tex((p.x + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.24, 0.56, 0.88), Color(0.55, 0.88, 0.78), 8.0, 23)
		2: return _checker_tex((p.z + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.32, 0.76, 0.36), Color(0.76, 0.90, 0.44), 8.0, 37)
		3: return _checker_tex((p.z + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.72, 0.30, 0.78), Color(0.94, 0.56, 0.76), 8.0, 53)
		4: return _checker_tex((p.x + 5.0) * 0.1, (p.z + 5.0) * 0.1, Color(0.32, 0.36, 0.44), Color(0.76, 0.62, 0.42), 10.0, 71)
		_: return _checker_tex((p.x + 5.0) * 0.1, (p.z + 5.0) * 0.1, Color(0.68, 0.52, 0.30), Color(0.92, 0.84, 0.66), 9.0, 89)


static func _room_color_alt(fi: int, p: Vector3) -> Color:
	match fi:
		0: return _checker_tex((p.x + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.16, 0.72, 0.76), Color(0.22, 0.36, 0.82), 12.0, 211)
		1: return _checker_tex((p.x + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.88, 0.46, 0.18), Color(0.56, 0.16, 0.42), 12.0, 223)
		2: return _checker_tex((p.z + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.82, 0.78, 0.24), Color(0.24, 0.58, 0.32), 11.0, 237)
		3: return _checker_tex((p.z + 5.0) * 0.1, (p.y + 2.2) / 4.8, Color(0.42, 0.24, 0.72), Color(0.90, 0.36, 0.48), 11.0, 253)
		4: return _checker_tex((p.x + 5.0) * 0.1, (p.z + 5.0) * 0.1, Color(0.20, 0.48, 0.36), Color(0.86, 0.82, 0.60), 12.0, 271)
		_: return _checker_tex((p.x + 5.0) * 0.1, (p.z + 5.0) * 0.1, Color(0.28, 0.32, 0.68), Color(0.76, 0.60, 0.88), 10.0, 289)


static func _cube_dir_from_uv(u: float, v: float, eac: bool) -> Vector3:
	var col := clampi(int(floorf(u * 3.0)), 0, 2)
	var row := clampi(int(floorf(v * 2.0)), 0, 1)
	var lu := clampf(u * 3.0 - float(col), 0.0, 1.0) * 2.0 - 1.0
	var lv := clampf(v * 2.0 - float(row), 0.0, 1.0) * 2.0 - 1.0
	if eac:
		lu = tan(lu * (PI * 0.25))
		lv = tan(lv * (PI * 0.25))
	var n := Vector3.FORWARD
	var ax_u := Vector3.RIGHT
	var ax_v := Vector3.DOWN
	var key := row * 3 + col
	if eac:
		match key:
			0: n = Vector3(-1, 0, 0); ax_u = Vector3(0, 0, -1); ax_v = Vector3(0, -1, 0)
			1: n = Vector3(0, 0, -1); ax_u = Vector3(1, 0, 0); ax_v = Vector3(0, -1, 0)
			2: n = Vector3(1, 0, 0); ax_u = Vector3(0, 0, 1); ax_v = Vector3(0, -1, 0)
			3: n = Vector3(0, -1, 0); ax_u = Vector3(0, 0, 1); ax_v = Vector3(-1, 0, 0)
			4: n = Vector3(0, 0, 1); ax_u = Vector3(0, 1, 0); ax_v = Vector3(-1, 0, 0)
			_: n = Vector3(0, 1, 0); ax_u = Vector3(0, 0, -1); ax_v = Vector3(-1, 0, 0)
	else:
		match key:
			0: n = Vector3(1, 0, 0); ax_u = Vector3(0, 0, 1); ax_v = Vector3(0, -1, 0)
			1: n = Vector3(-1, 0, 0); ax_u = Vector3(0, 0, -1); ax_v = Vector3(0, -1, 0)
			2: n = Vector3(0, 1, 0); ax_u = Vector3(1, 0, 0); ax_v = Vector3(0, 0, 1)
			3: n = Vector3(0, -1, 0); ax_u = Vector3(1, 0, 0); ax_v = Vector3(0, 0, -1)
			4: n = Vector3(0, 0, -1); ax_u = Vector3(1, 0, 0); ax_v = Vector3(0, -1, 0)
			_: n = Vector3(0, 0, 1); ax_u = Vector3(-1, 0, 0); ax_v = Vector3(0, -1, 0)
	return (n + ax_u * lu + ax_v * lv).normalized()


static func render_eye(w: int, h: int, proj: int, eye_x: float, fisheye_fov := 180.0, alt_scene := false) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var ro := Vector3(eye_x, 0.0, 0.0)
	var aspect := float(w) / maxf(float(h), 1.0)
	var tan_half_v := tan(deg_to_rad(30.0))
	var tan_half_h := tan_half_v * aspect
	var half_fov := deg_to_rad(fisheye_fov) * 0.5
	for py in h:
		var v := (float(py) + 0.5) / float(h)
		for px in w:
			var u := (float(px) + 0.5) / float(w)
			var rd := Vector3.FORWARD
			var black := false
			match proj:
				0:
					rd = Vector3((u * 2.0 - 1.0) * tan_half_h, (1.0 - v * 2.0) * tan_half_v, -1.0).normalized()
				1:
					var lon := (u - 0.5) * TAU
					var lat := (0.5 - v) * PI
					var cl := cos(lat)
					rd = Vector3(sin(lon) * cl, sin(lat), -cos(lon) * cl)
				2:
					var lon := (u - 0.5) * PI
					var lat := (0.5 - v) * PI
					var cl := cos(lat)
					rd = Vector3(sin(lon) * cl, sin(lat), -cos(lon) * cl)
				3:
					var dx := u - 0.5
					var dy := 0.5 - v
					var r := sqrt(dx * dx + dy * dy)
					if r > 0.48:
						black = true
					else:
						var theta := (r / 0.48) * half_fov
						var phi := atan2(dy, dx)
						var st := sin(theta)
						rd = Vector3(cos(phi) * st, sin(phi) * st, -cos(theta))
				4:
					rd = _cube_dir_from_uv(u, v, true)
				5:
					rd = _cube_dir_from_uv(u, v, false)
			img.set_pixel(px, py, Color.BLACK if black else _trace(ro, rd, alt_scene))
	return img


static func pack_views(left: Image, right: Image, stereo: int) -> Image:
	if stereo == 0:
		return left
	var lw := left.get_width()
	var lh := left.get_height()
	if stereo == 1:
		var out := Image.create(lw * 2, lh, false, Image.FORMAT_RGB8)
		out.blit_rect(left, Rect2i(0, 0, lw, lh), Vector2i.ZERO)
		out.blit_rect(right, Rect2i(0, 0, lw, lh), Vector2i(lw, 0))
		return out
	var out := Image.create(lw, lh * 2, false, Image.FORMAT_RGB8)
	out.blit_rect(left, Rect2i(0, 0, lw, lh), Vector2i.ZERO)
	out.blit_rect(right, Rect2i(0, 0, lw, lh), Vector2i(0, lh))
	return out


static func make_format_image(eye_w: int, eye_h: int, proj: int, stereo: int, swap_eyes := false, ipd := 0.24, fisheye_fov := 180.0) -> Image:
	if stereo == 0:
		return render_eye(eye_w, eye_h, proj, 0.0, fisheye_fov)
	var ox := -ipd * 0.5
	var rx := ipd * 0.5
	if swap_eyes:
		ox = ipd * 0.5
		rx = -ipd * 0.5
	return pack_views(render_eye(eye_w, eye_h, proj, ox, fisheye_fov), render_eye(eye_w, eye_h, proj, rx, fisheye_fov), stereo)


static func make_stacked_alpha(top_img: Image) -> Image:
	var w := top_img.get_width()
	var h := top_img.get_height()
	var out := Image.create(w, h * 2, false, Image.FORMAT_RGB8)
	out.blit_rect(top_img, Rect2i(0, 0, w, h), Vector2i.ZERO)
	for py in h:
		for px in w:
			var c := top_img.get_pixel(px, py)
			var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			var mask := 1.0 if (c.r > c.b + 0.15 or sat > 0.38) else 0.0
			out.set_pixel(px, h + py, Color(mask, mask, mask))
	return out


static func make_packed_corners(eye_w: int, eye_h: int) -> Image:
	var base := make_format_image(eye_w, eye_h, 3, 1)
	var w := base.get_width()
	var h := base.get_height()
	for py in h:
		var v := (float(py) + 0.5) / float(h)
		for px in w:
			var u := (float(px) + 0.5) / float(w)
			var x := fposmod(0.4 * u + 0.7, 1.0)
			if u < 0.5:
				x = 0.4 * u + 0.4
			var y := fposmod(0.4 * v + 0.8, 1.0)
			var ex := (u if u < 0.5 else u - 0.5) * 2.0
			var gx := ex * 2.0 - 1.0
			var gy := v * 2.0 - 1.0
			var is_fg := (gx * gx + gy * gy) < 0.32
			var mx := clampi(int(x * float(w)), 0, w - 1)
			var my := clampi(int(y * float(h)), 0, h - 1)
			base.set_pixel(mx, my, Color(1.0, 1.0, 1.0) if is_fg else Color.BLACK)
	return base


static func make_letterboxed(img: Image, pad_y: int) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h + pad_y * 2, false, Image.FORMAT_RGB8)
	out.fill(Color.BLACK)
	out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(0, pad_y))
	return out


static func make_vertical_stripes(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for py in h:
		for px in w:
			var band := int(floorf(float(px) / 8.0)) % 3
			var col := Color(0.9, 0.2, 0.2) if band == 0 else (Color(0.2, 0.85, 0.3) if band == 1 else Color(0.2, 0.4, 0.9))
			img.set_pixel(px, py, col)
	return img
