class_name SpeakerTelemetry
extends RefCounted

const REF_SLOTS_71 := [
	{"label": "C", "azimuth": 0.0, "elevation": 0.0},
	{"label": "FL", "azimuth": 30.0, "elevation": 0.0},
	{"label": "FR", "azimuth": -30.0, "elevation": 0.0},
	{"label": "SL", "azimuth": 100.0, "elevation": 0.0},
	{"label": "SR", "azimuth": -100.0, "elevation": 0.0},
	{"label": "RL", "azimuth": 145.0, "elevation": 0.0},
	{"label": "RR", "azimuth": -145.0, "elevation": 0.0},
]

const UP_SLOTS_50 := [
	{"label": "FL", "azimuth": 30.0, "elevation": 0.0},
	{"label": "FR", "azimuth": -30.0, "elevation": 0.0},
	{"label": "C", "azimuth": 0.0, "elevation": 0.0},
	{"label": "SL", "azimuth": 110.0, "elevation": 0.0},
	{"label": "SR", "azimuth": -110.0, "elevation": 0.0},
]

const MODE_LABELS := ["Off", "Stage", "Waves"]


static func ghost_slots() -> Array:
	return REF_SLOTS_71


static func _dir_from_angles(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(-sin(az) * cos(el), sin(el), -cos(az) * cos(el))


static func _bus_peaks() -> Vector2:
	var bus := AudioServer.get_bus_index(VPXPlayer.OUTPUT_BUS)
	if bus < 0:
		return Vector2.ZERO
	var db_l := AudioServer.get_bus_peak_volume_left_db(bus, 0)
	var db_r := AudioServer.get_bus_peak_volume_right_db(bus, 0)
	var l := clampf((db_l + 54.0) / 48.0, 0.0, 1.0) if is_finite(db_l) else 0.0
	var r := clampf((db_r + 54.0) / 48.0, 0.0, 1.0) if is_finite(db_r) else 0.0
	return Vector2(l, r)


static func _synthesize_speakers(channels: int, ambisonic: bool, stereo_mode: int, peaks: Vector2) -> Array:
	var out: Array = []
	var avg := (peaks.x + peaks.y) * 0.5
	if ambisonic:
		var c := 1.0 / sqrt(3.0)
		var labels := ["BFL", "BFR", "TFL", "TFR", "BBL", "BBR", "TBL", "TBR"]
		for i in 8:
			var dx := c if (i & 1) != 0 else -c
			var dy := c if (i & 2) != 0 else -c
			var dz := c if (i & 4) != 0 else -c
			var lvl := peaks.x if dx < 0.0 else peaks.y
			out.append({
				"label": labels[i],
				"azimuth": rad_to_deg(atan2(-dx, -dz)),
				"elevation": rad_to_deg(asin(clampf(dy, -1.0, 1.0))),
				"dir": Vector3(dx, dy, dz).normalized(),
				"lfe": false,
				"active": true,
				"rms": lvl,
				"low": lvl * 0.7,
				"mid": lvl,
				"high": lvl * 0.8,
			})
		return out
	if channels == 2 and stereo_mode == Settings.StereoMode.UPMIX:
		for slot: Dictionary in UP_SLOTS_50:
			var az := float(slot["azimuth"])
			var lvl := peaks.x if az > 1.0 else (peaks.y if az < -1.0 else avg)
			out.append({
				"label": str(slot["label"]),
				"azimuth": az,
				"elevation": 0.0,
				"dir": _dir_from_angles(az, 0.0),
				"lfe": false,
				"active": true,
				"rms": lvl,
				"low": lvl * 0.7,
				"mid": lvl,
				"high": lvl * 0.8,
			})
		return out
	if channels <= 1:
		out.append({
			"label": "C",
			"azimuth": 0.0,
			"elevation": 0.0,
			"dir": Vector3.FORWARD,
			"lfe": false,
			"active": true,
			"rms": avg,
			"low": avg * 0.7,
			"mid": avg,
			"high": avg * 0.8,
		})
		return out
	if channels == 2:
		var ang := Settings.stereo_angle if stereo_mode == Settings.StereoMode.SPEAKERS else 30.0
		for pair in [["FL", ang, peaks.x], ["FR", -ang, peaks.y]]:
			var lvl := float(pair[2])
			out.append({
				"label": str(pair[0]),
				"azimuth": float(pair[1]),
				"elevation": 0.0,
				"dir": _dir_from_angles(float(pair[1]), 0.0),
				"lfe": false,
				"active": true,
				"rms": lvl,
				"low": lvl * 0.7,
				"mid": lvl,
				"high": lvl * 0.8,
			})
		return out
	var base := REF_SLOTS_71 if channels >= 7 else [REF_SLOTS_71[0], REF_SLOTS_71[1], REF_SLOTS_71[2], REF_SLOTS_71[3], REF_SLOTS_71[4]]
	for slot: Dictionary in base:
		var az := float(slot["azimuth"])
		var lvl := peaks.x if az > 1.0 else (peaks.y if az < -1.0 else avg)
		out.append({
			"label": str(slot["label"]),
			"azimuth": az,
			"elevation": 0.0,
			"dir": _dir_from_angles(az, 0.0),
			"lfe": false,
			"active": true,
			"rms": lvl,
			"low": lvl * 0.7,
			"mid": lvl,
			"high": lvl * 0.8,
		})
	if channels >= 6:
		out.append({
			"label": "LFE",
			"azimuth": 0.0,
			"elevation": -18.0,
			"dir": _dir_from_angles(0.0, -18.0),
			"lfe": true,
			"active": true,
			"rms": avg * 0.8,
			"low": avg,
			"mid": avg * 0.25,
			"high": 0.0,
		})
	return out


static func layout_meta(info: Dictionary) -> Dictionary:
	var ch := int(info.get("channels", 0))
	var ambisonic := bool(info.get("ambisonic", false))
	var stereo_mode := int(info.get("stereo_mode", 0))
	var spatial := bool(info.get("spatial", false))
	var mono := bool(info.get("mono", false))
	var raw_layout := str(info.get("layout", ""))
	if ch <= 0:
		return {"layout_badge": "No audio", "stage_title": "7.1 SPATIAL STAGE", "detail": "No active audio track", "is_surround": false, "is_upmix": false}
	if mono:
		return {"layout_badge": "1.0 Mono", "stage_title": "1.0 MONO STAGE", "detail": "Downmixed to mono", "is_surround": false, "is_upmix": false}
	if ambisonic:
		return {"layout_badge": "360° Ambisonic", "stage_title": "360° AMBISONIC STAGE", "detail": "Head-tracked 360° field" if spatial else "Ambisonic stereo fold", "is_surround": true, "is_upmix": false}
	if ch == 1:
		return {"layout_badge": "1.0 Mono", "stage_title": "1.0 MONO STAGE", "detail": "Single center channel", "is_surround": false, "is_upmix": false}
	if ch == 2:
		match stereo_mode:
			Settings.StereoMode.UPMIX:
				return {"layout_badge": "2.0 → Upmix 5.0", "stage_title": "5.0 UPMIX STAGE", "detail": "Stereo upmixed to 5 virtual speakers", "is_surround": true, "is_upmix": true}
			Settings.StereoMode.SPEAKERS:
				return {"layout_badge": "2.0 → Speakers", "stage_title": "2.0 VIRTUAL SPEAKERS", "detail": "Stereo placed on virtual front speakers", "is_surround": false, "is_upmix": false}
			Settings.StereoMode.CROSSFEED:
				return {"layout_badge": "2.0 → Crossfeed", "stage_title": "2.0 CROSSFEED STAGE", "detail": "Stereo with headphone crossfeed", "is_surround": false, "is_upmix": false}
			_:
				return {"layout_badge": "2.0 Stereo", "stage_title": "2.0 STEREO STAGE", "detail": "Left & right stereo channels only", "is_surround": false, "is_upmix": false}
	if ch >= 7 or raw_layout.contains("7.1"):
		return {"layout_badge": "7.1 Surround", "stage_title": "7.1 SURROUND STAGE", "detail": "%d-channel surround" % ch + (" · head-tracked" if spatial else " · downmixed"), "is_surround": true, "is_upmix": false}
	if ch == 6 or raw_layout.contains("5.1"):
		return {"layout_badge": "5.1 Surround", "stage_title": "5.1 SURROUND STAGE", "detail": "6-channel surround" + (" · head-tracked" if spatial else " · downmixed"), "is_surround": true, "is_upmix": false}
	return {"layout_badge": "%d ch" % ch, "stage_title": "%d-CHANNEL STAGE" % ch, "detail": raw_layout if not raw_layout.is_empty() else ("%d audio channels" % ch), "is_surround": ch > 2, "is_upmix": false}


static func sample(playback: Object) -> Dictionary:
	if playback == null:
		return {
			"layout_badge": "No audio",
			"stage_title": "7.1 SPATIAL STAGE",
			"detail": "No active audio track",
			"channels": 0,
			"is_surround": false,
			"is_upmix": false,
			"ambisonic": false,
			"spatial": false,
			"stereo_mode": 0,
			"speakers": [],
		}
	var info: Dictionary = playback.get_audio_info() if playback.has_method("get_audio_info") else {}
	var ch := int(info.get("channels", 0))
	var ambisonic := bool(info.get("ambisonic", false))
	var spatial := bool(info.get("spatial", false))
	var stereo_mode := int(info.get("stereo_mode", 0))
	var meta := layout_meta(info)
	var speakers: Array = []
	if playback.has_method("get_audio_speakers"):
		var raw: Variant = playback.call("get_audio_speakers")
		if raw is Array:
			speakers = raw
	if speakers.is_empty() and ch > 0:
		speakers = _synthesize_speakers(ch, ambisonic, stereo_mode, _bus_peaks())
	return {
		"layout_badge": str(meta["layout_badge"]),
		"stage_title": str(meta["stage_title"]),
		"detail": str(meta["detail"]),
		"channels": ch,
		"is_surround": bool(meta["is_surround"]),
		"is_upmix": bool(meta["is_upmix"]),
		"ambisonic": ambisonic,
		"spatial": spatial,
		"stereo_mode": stereo_mode,
		"speakers": speakers,
	}


static func speakers_only(playback: Object) -> Array:
	if playback == null:
		return []
	if playback.has_method("get_audio_speakers"):
		var raw: Variant = playback.call("get_audio_speakers")
		if raw is Array and not raw.is_empty():
			return raw
	if playback.has_method("get_audio_info"):
		var info: Dictionary = playback.get_audio_info()
		var ch := int(info.get("channels", 0))
		if ch > 0:
			return _synthesize_speakers(ch, bool(info.get("ambisonic", false)), int(info.get("stereo_mode", 0)), _bus_peaks())
	return []


static func short_badge(playback: Object) -> String:
	if playback == null or not playback.has_method("get_audio_info"):
		return ""
	var info: Dictionary = playback.get_audio_info()
	var ch := int(info.get("channels", 0))
	if ch <= 0:
		return ""
	if bool(info.get("mono", false)) or ch == 1:
		return "1.0"
	if bool(info.get("ambisonic", false)):
		return "Ambisonic"
	if ch == 2:
		var sm := int(info.get("stereo_mode", 0))
		if sm == Settings.StereoMode.UPMIX:
			return "2.0→5.0"
		if sm == Settings.StereoMode.SPEAKERS:
			return "2.0 Spk"
		if sm == Settings.StereoMode.CROSSFEED:
			return "2.0 CF"
		return "2.0"
	if ch >= 7:
		return "7.1"
	if ch == 6:
		return "5.1"
	return "%d ch" % ch
