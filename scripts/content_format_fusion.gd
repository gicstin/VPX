class_name ContentFormatFusion
extends RefCounted

const FormatDetector := preload("res://scripts/format_detector.gd")
const AlphaSwap := preload("res://scripts/content_format_alpha_swap.gd")


static func _gauss(x: float, mu: float, sigma: float) -> float:
	var d := (x - mu) / sigma
	return exp(-0.5 * d * d)


static func score_logits(
	eye_aspect: float,
	eac_topo: Dictionary,
	std_topo: Dictionary,
	seam_y50: float,
	seam_x33_t: float,
	seam_x66_t: float,
	seam_x33_b: float,
	seam_x66_b: float,
	circle: Dictionary,
	wrap: Dictionary,
	curv: Dictionary,
	cos_falloff: float,
	alpha_mode: int,
	stereo := 0
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(6)
	var eac_c := float(eac_topo["cont"])
	var std_c := float(std_topo["cont"])
	var top_seam := 0.5 * (seam_x33_t + seam_x66_t)
	var bot_seam := 0.5 * (seam_x33_b + seam_x66_b)
	var s_wrap := float(wrap["s_wrap"])
	var s_polar := float(curv["s_polar"])
	var erp_bow := float(curv["erp_bow"])
	var vert_bow := float(curv["vert_bow"])
	var has_h := float(curv["h_weight"]) > 4.0
	var has_v := float(curv["v_weight"]) > 4.0
	var is_circle := bool(circle["is_circle"])

	var eff_360_aspect := eye_aspect * (2.0 if stereo == 1 else (0.5 if stereo == 2 else 1.0))
	var half_360_ok := s_wrap > 0.55 and s_polar > 0.25 and absf(eff_360_aspect - 2.0) < 0.22
	var aspect_360_ok := absf(eye_aspect - 2.0) < 0.20 or half_360_ok
	var polar_or_bow := s_polar > 0.06 or erp_bow > 0.03
	var l_flat := 0.8 + _gauss(eye_aspect, 1.778, 0.55) * 0.5 + _gauss(eye_aspect, 1.333, 0.28) * 0.35 + _gauss(eye_aspect, 0.89, 0.14) * 0.35
	if s_polar < 0.04:
		l_flat += 0.75
	elif s_polar > 0.48:
		l_flat -= clampf((s_polar - 0.42) * 4.5, 0.0, 2.8)
	if not has_h or erp_bow <= 0.03:
		l_flat += 0.85
	if not has_v or absf(vert_bow) < 0.05:
		l_flat += 0.55
	if s_wrap < 0.25:
		l_flat += 0.35
	elif s_wrap > 0.60 and polar_or_bow and aspect_360_ok:
		l_flat -= 1.8

	var l_360 := -1.8 + maxf(_gauss(eye_aspect, 2.0, 0.16), _gauss(eff_360_aspect, 2.0, 0.16) if (s_wrap > 0.55 and s_polar > 0.25) else 0.0) * 2.2
	l_360 += maxf(0.0, s_wrap - 0.35) * 6.0 + maxf(0.0, s_polar - 0.32) * 3.8
	if s_wrap > 0.45 and polar_or_bow and aspect_360_ok:
		l_360 += 2.2
	elif s_wrap < 0.20 and s_polar < 0.02:
		l_360 -= 1.8

	var l_180 := -1.2 + _gauss(eye_aspect, 1.0, 0.12) * 0.7
	if has_h and erp_bow > 0.06:
		l_180 += clampf((erp_bow - 0.03) * 14.0, 0.0, 2.6)
	if s_polar > 0.35:
		l_180 += clampf((s_polar - 0.20) * 4.5, 0.0, 3.8)
	if has_v and absf(vert_bow) < 0.055:
		l_180 += 0.85
	elif has_v and vert_bow > 0.16:
		l_180 -= 1.4
	if cos_falloff > 1.35:
		l_180 += clampf((cos_falloff - 1.2) * 1.4, 0.0, 1.8)
	if s_wrap > 0.55 and polar_or_bow and (absf(eye_aspect - 2.0) < 0.22 or half_360_ok):
		l_180 -= 2.2
	if s_polar < 0.05 and erp_bow < 0.04:
		l_180 -= 1.2

	var l_fish := -1.6 + _gauss(eye_aspect, 1.0, 0.16) * 0.5
	if is_circle:
		l_fish += 6.5
	if alpha_mode == 1:
		l_fish += 9.0
	if has_v and vert_bow > 0.08 and is_circle:
		l_fish += clampf((vert_bow - 0.04) * 16.0, 0.0, 3.2)
	elif has_v and vert_bow > 0.18:
		l_fish += clampf((vert_bow - 0.10) * 14.0, 0.0, 2.6)
	if has_h and erp_bow > 0.06:
		l_fish += clampf((erp_bow - 0.03) * 8.0, 0.0, 1.4)

	var l_eac := -2.0 + _gauss(eye_aspect, 1.5, 0.14) * 1.4
	if eac_c > 0.10 and eac_c > std_c + 0.08 and seam_y50 > 1.25 and absf(eye_aspect - 1.5) < 0.15:
		l_eac += clampf(3.8 + eac_c * 9.0 + maxf(seam_y50 - 1.1, 0.0) * 1.2, 0.0, 8.0)

	var l_cube := -2.0 + _gauss(eye_aspect, 1.5, 0.14) * 1.4
	if std_c > 0.10 and std_c > eac_c + 0.08 and seam_y50 > 1.15 and absf(eye_aspect - 1.5) < 0.15:
		l_cube += clampf(3.8 + std_c * 9.0 + maxf(seam_y50 - 1.0, 0.0) * 1.0, 0.0, 8.0)
		if top_seam > 1.50 and bot_seam > 1.50:
			l_cube += 1.6

	out[0] = l_flat
	out[1] = l_360
	out[2] = l_180
	out[3] = l_fish
	out[4] = l_eac
	out[5] = l_cube
	return out


static func _softmax(logits: PackedFloat32Array) -> PackedFloat32Array:
	var mx := logits[0]
	for i in range(1, logits.size()):
		if logits[i] > mx:
			mx = logits[i]
	var exps := PackedFloat32Array()
	exps.resize(logits.size())
	var sum := 0.0
	for i in logits.size():
		var e := exp(clampf(logits[i] - mx, -30.0, 30.0))
		exps[i] = e
		sum += e
	for i in exps.size():
		exps[i] /= maxf(sum, 1e-8)
	return exps


static func _argmax_share(votes: PackedFloat32Array) -> Array:
	var total := 0.0
	var best_idx := 0
	var best_val := votes[0]
	for i in votes.size():
		total += votes[i]
		if votes[i] > best_val:
			best_val = votes[i]
			best_idx = i
	return [best_idx, best_val / maxf(total, 1e-6)]


static func fuse_frames(frame_results: Array, binary_meta: Dictionary) -> Dictionary:
	var meta_fmt := FormatDetector.format_from_metadata(binary_meta) if not binary_meta.is_empty() else {"projection": -1, "stereo": -1, "swap": false, "fov": 0.0, "equirect_fov": 0.0}
	var source_hint := str(binary_meta.get("source_hint", "Embedded metadata"))
	var pooled_logits := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var w_total := 0.0
	var stereo_votes := PackedFloat32Array([0.0, 0.0, 0.0])
	var alpha_votes := PackedFloat32Array([0.0, 0.0, 0.0])
	var swap_ev_sum := 0.0
	var swap_occ_sum := 0.0
	var swap_w := 0.0
	var fov_votes := 0.0
	var fish_w := 0.0
	var informative_count := 0
	var avg_wrap := 0.0
	var avg_polar := 0.0
	var avg_stereo_score := 0.0
	for fr: Dictionary in frame_results:
		if not bool(fr.get("informative", false)):
			continue
		informative_count += 1
		var w := clampf(float(fr.get("weight", 0.1)), 0.01, 1.0)
		w_total += w
		var logits: PackedFloat32Array = fr["proj"]["logits"]
		for i in 6:
			pooled_logits[i] += logits[i] * w
		var st := int(fr["stereo"]["stereo"])
		stereo_votes[st] += w * maxf(float(fr["stereo"]["confidence"]), 0.5)
		avg_stereo_score += float(fr["stereo"].get("score", 0.0)) * w
		var am := int(fr["alpha"]["mode"])
		alpha_votes[am] += w
		avg_wrap += float(fr["proj"]["s_wrap"]) * w
		avg_polar += float(fr["proj"]["s_polar"]) * w
		if float(logits[3]) > 2.0:
			fov_votes += float(fr["proj"]["fov"]) * w
			fish_w += w
		var sw: Dictionary = fr["stereo"].get("swap", {})
		if bool(sw.get("valid", false)):
			swap_ev_sum += float(sw.get("swap_evidence", 0.0)) * w
			swap_occ_sum += float(sw.get("occ_score", 0.0)) * w
			swap_w += w
	if informative_count == 0 or w_total <= 0.0:
		var has_meta := int(meta_fmt["projection"]) >= 0 or int(meta_fmt["stereo"]) >= 0
		var fb_proj := maxi(int(meta_fmt["projection"]), 0)
		var fb_stereo := maxi(int(meta_fmt["stereo"]), 0)
		return {
			"projection": fb_proj,
			"stereo": fb_stereo,
			"swap_eyes": bool(meta_fmt["swap"]) if fb_stereo != 0 else false,
			"fisheye_fov": float(meta_fmt["fov"]) if float(meta_fmt["fov"]) > 0.0 else 180.0,
			"equirect_fov": float(meta_fmt["equirect_fov"]) if float(meta_fmt["equirect_fov"]) > 0.0 else 180.0,
			"alpha_mask": 0,
			"confidence": 0.85 if has_meta else 0.0,
			"reason": source_hint if has_meta else "Default (2D)",
			"informative_frames": 0,
			"metrics": {},
		}
	for i in 6:
		pooled_logits[i] /= w_total
	avg_wrap /= w_total
	avg_polar /= w_total
	avg_stereo_score /= w_total
	var probs := _softmax(pooled_logits)
	var pix_proj := 0
	var proj_conf := probs[0]
	for i in range(1, 6):
		if probs[i] > proj_conf:
			proj_conf = probs[i]
			pix_proj = i
	var st_res := _argmax_share(stereo_votes)
	var pix_stereo := int(st_res[0])
	var st_conf := float(st_res[1])
	var al_res := _argmax_share(alpha_votes)
	var al_thresh := 0.65 if informative_count >= 2 else 0.55
	var pix_alpha := int(al_res[0]) if float(al_res[1]) >= al_thresh else 0
	if pix_alpha == 1:
		pix_proj = 3
		pix_stereo = 1
		proj_conf = maxf(proj_conf, 0.90)
		st_conf = maxf(st_conf, 0.90)
	var swap_ev := swap_ev_sum / swap_w if swap_w > 0.0 else 0.0
	var swap_occ := swap_occ_sum / swap_w if swap_w > 0.0 else 0.0
	var pix_swap := false
	if pix_stereo != 0 and swap_w > 0.0 and pix_proj not in [4, 5]:
		if pix_proj == 0:
			pix_swap = swap_occ < -0.15 or (swap_occ <= 0.0 and swap_ev >= 0.55)
		else:
			pix_swap = swap_ev >= AlphaSwap.SWAP_EVIDENCE_MIN and swap_occ <= AlphaSwap.SWAP_OCC_VETO
	var final_proj := pix_proj
	var final_stereo := pix_stereo
	var final_swap := pix_swap
	var final_fov := (fov_votes / fish_w) if fish_w > 0.0 else 180.0
	var final_eq_fov := 180.0
	var reason := "Picture geometry"
	var meta_proj := int(meta_fmt["projection"])
	var meta_stereo := int(meta_fmt["stereo"])
	if meta_proj >= 0:
		var soft_yield := bool(binary_meta.get("soft_fisheye", false)) and meta_proj == 3 and pix_proj == 2 and proj_conf >= 0.70
		if not soft_yield and (meta_proj == pix_proj or proj_conf < 0.90):
			final_proj = meta_proj
			if float(meta_fmt["fov"]) > 0.0:
				final_fov = float(meta_fmt["fov"])
			if float(meta_fmt["equirect_fov"]) > 0.0:
				final_eq_fov = float(meta_fmt["equirect_fov"])
			reason = source_hint
		else:
			reason = "Picture geometry (verified)"
	if meta_stereo >= 0:
		var strong_contradiction := st_conf >= 0.92 and ((meta_stereo == 0 and avg_stereo_score > 0.45) or (meta_stereo != 0 and avg_stereo_score < 0.12) or (meta_stereo != 0 and pix_stereo != 0 and meta_stereo != pix_stereo and avg_stereo_score > 0.35))
		if pix_alpha == 1:
			final_stereo = 1
			final_swap = pix_swap
		elif meta_stereo == pix_stereo or not strong_contradiction:
			final_stereo = meta_stereo
			final_swap = bool(meta_fmt["swap"]) if final_stereo != 0 else false
			if reason == "Picture geometry":
				reason = source_hint
		else:
			reason = "Picture geometry (verified)"
	if pix_alpha != 0 and reason == "Picture geometry":
		reason = "Alpha mask + geometry"
	var p_conf := 0.90 if (meta_proj >= 0 and final_proj == meta_proj) else proj_conf
	var s_conf := 0.90 if (meta_stereo >= 0 and final_stereo == meta_stereo) else st_conf
	var final_conf := minf(p_conf, s_conf)
	return {
		"projection": final_proj,
		"stereo": final_stereo,
		"swap_eyes": final_swap if final_stereo != 0 else false,
		"fisheye_fov": final_fov,
		"equirect_fov": final_eq_fov,
		"alpha_mask": pix_alpha,
		"confidence": clampf(final_conf, 0.0, 0.99),
		"reason": reason,
		"informative_frames": informative_count,
		"metrics": {
			"probs": probs,
			"s_wrap": avg_wrap,
			"s_polar": avg_polar,
			"stereo_score": avg_stereo_score,
			"swap_ev": swap_ev,
			"swap_occ": swap_occ,
		},
	}
