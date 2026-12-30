shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/resonance_stereo_core.gdshaderinc"

uniform float source_spread = 0.9;

Pulse spectrum_observatory(vec3 v, float id, float count) {
	float arc = clamp(source_spread * 1.45, 0.78, 1.35);
	if (shape == 0) {
		if (id >= 96.0) return hidden();
		float channel = floor(id / 48.0);
		float band = mod(id, 48.0) / 47.0;
		vec4 f = band_at(band, 0.0);
		float level = channel < 0.5 ? f.z : f.w;
		float az = mix(-arc, arc, band) + (channel - 0.5) * 0.025;
		vec3 base = dir_az(az) * (7.0 + channel * 0.8);
		base.y = -1.4;
		vec3 point = base + vec3(0.0, v.x * level * 5.5, 0.0);
		return make(point + vec3(cos(az), 0.0, sin(az)) * v.y * 0.055, mix(studio_channel(channel), band_colour(band), 0.3), (0.12 + level * 0.8) * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 7.0) return hidden();
		float az = mix(-(arc + 0.05), arc + 0.05, v.x);
		vec3 point = dir_az(az) * (7.0 + v.y * 0.025);
		point.y = -1.4 + id * 5.5 / 6.0;
		return make(point, vec3(0.2, 0.4, 0.6), (id == 0.0 ? 0.24 : 0.065) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 96.0) return hidden();
		float channel = floor(id / 48.0);
		float band = mod(id, 48.0) / 47.0;
		vec4 f = band_at(band, 0.0);
		float level = channel < 0.5 ? f.z : f.w;
		vec3 point = dir_az(mix(-arc, arc, band) + (channel - 0.5) * 0.025) * (7.0 + channel * 0.8);
		point.y = -1.4 + level * 5.5;
		return make(point + v * 0.055, vec3(0.85, 0.95, 1.0), 0.6 * level * intensity, 0.0);
	}
	return hidden();
}

Pulse phase_cathedral(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 40.0) return hidden();
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec2 s = scope_point(id, v.x);
		vec2 next = scope_point(id, next_u);
		vec3 point = vec3(s.x * 3.0, s.y * 3.0 + 0.5, -5.0 - id * 0.45);
		vec3 tangent = vec3((next - s) * (3.0 * step_dir), 0.0);
		vec3 tint = mix(vec3(1.0, 0.28, 0.12), vec3(0.12, 1.0, 0.65), clamp(correlation * 0.5 + 0.5, 0.0, 1.0));
		return make(ribbon(point, point + tangent, v.y * 0.035), tint, 0.95 / (1.0 + id * 0.15) * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 12.0) return hidden();
		float frame = floor(id / 3.0);
		float axis = mod(id, 3.0);
		float a = (v.x * 2.0 - 1.0) * 3.8;
		float angle = v.x * TAU;
		vec3 point;
		vec3 offset;
		if (axis < 0.5) {
			point = vec3(a, 0.5, -5.1 - frame * 4.0);
			offset = vec3(0.0, v.y * 0.015, 0.0);
		} else if (axis < 1.5) {
			point = vec3(0.0, a + 0.5, -5.1 - frame * 4.0);
			offset = vec3(v.y * 0.015, 0.0, 0.0);
		} else {
			point = vec3(cos(angle) * 3.8, sin(angle) * 3.8 + 0.5, -5.1 - frame * 4.0);
			offset = vec3(cos(angle), sin(angle), 0.0) * (v.y * 0.015);
		}
		return make(point + offset, axis < 0.5 ? vec3(1.0, 0.28, 0.12) : vec3(0.15, 0.6, 0.55), 0.09 / (1.0 + frame) * intensity, v.y);
	}
	return hidden();
}

Pulse stereo_ribbonfall(vec3 v, float id, float count) {
	float density = 96.0 / max(96.0, count);
	if (shape == 0) {
		float channel = mod(id, 2.0);
		float delay = floor(id / 2.0) / max(1.0, floor(count / 2.0) - 1.0) * 3.8;
		vec4 f = band_at(v.x, delay);
		float level = channel < 0.5 ? f.z : f.w;
		float x = (channel < 0.5 ? -1.0 : 1.0) * (1.0 + v.x * 8.0);
		vec3 point = vec3(x, -1.6 + level * 4.0, -3.2 - delay * 7.5);
		return make(point + vec3(0.0, v.y * 0.035, 0.0), mix(studio_channel(channel), band_colour(v.x), 0.4), (0.035 + level * level * 0.9) * (1.0 - smoothstep(3.0, 3.8, delay)) * density * intensity, v.y);
	} else if (shape == 2) {
		float channel = mod(id, 2.0);
		float band = floor(id / 2.0) / max(1.0, floor(count / 2.0) - 1.0);
		vec4 f = band_at(band, v.x * 3.8);
		float level = channel < 0.5 ? f.z : f.w;
		vec3 point = vec3((channel < 0.5 ? -1.0 : 1.0) * (1.0 + band * 8.0) + v.y * 0.018, -1.6 + level * 4.0, -3.2 - v.x * 28.5);
		return make(point, studio_channel(channel), (0.02 + level * 0.2) * (1.0 - smoothstep(0.8, 1.0, v.x)) * intensity, v.y);
	}
	return hidden();
}

Pulse pan_meridian(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 96.0) return hidden();
		float band = mod(id, 48.0) / 47.0;
		float frame = floor(id / 48.0);
		vec4 f = band_at(band, frame * 0.25);
		float x = (v.x * 2.0 - 1.0) * 7.0;
		float level = gate(f.y);
		float peak = gaussian((x / 7.0 - f.x) / 0.065) * level;
		vec3 point = vec3(x, -1.5 + band * 5.0 + peak * 0.18, -6.0 - frame * 2.0 - peak * 0.8);
		return make(point + vec3(0.0, v.y * (0.018 + peak * 0.045), 0.0), band_colour(band), (0.018 + peak * 1.5) / (1.0 + frame) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1536.0) return hidden();
		float band = mod(id, 48.0) / 47.0;
		float age = floor(id / 48.0) / 31.0;
		vec4 f = band_at(band, age * 2.5);
		return make(vec3(f.x * 7.0, -1.5 + band * 5.0, -6.0 - age * 13.0) + v * (0.035 + gate(f.y) * 0.04), band_colour(band), gate(f.y) * (1.0 - age) * 0.6 * intensity, 0.0);
	} else if (shape == 2) {
		if (id >= 5.0) return hidden();
		return make(vec3((id / 4.0 * 2.0 - 1.0) * 7.0 + v.y * 0.02, -1.5 + v.x * 5.0, -6.1), vec3(0.3, 0.45, 0.6), (id == 2.0 ? 0.22 : 0.06) * intensity, v.y);
	}
	return hidden();
}

Pulse transient_loom(vec3 v, float id, float count) {
	if (shape == 0 || shape == 2) {
		float density = 96.0 / max(96.0, count);
		float band = shape == 0 ? (id + 0.5) / count : v.x;
		float delay = shape == 0 ? v.x * 3.8 : id / count * 3.8;
		vec4 f = band_at(band, delay);
		vec4 old = band_at(band, delay + 0.045);
		float attack = max(0.0, f.y - old.y) * 5.0;
		float height = f.y * 2.0 + min(1.5, attack) * 2.0;
		vec3 point = vec3((band * 2.0 - 1.0) * 10.0, -1.8 + height, -3.0 - delay * 8.0);
		point += shape == 0 ? vec3(v.y * 0.025, 0.0, 0.0) : vec3(0.0, v.y * 0.025, 0.0);
		vec3 tint = mix(band_colour(band) * 0.65, vec3(1.0, 0.85, 0.35), min(1.0, attack));
		return make(point, tint, (0.025 + f.y * 0.22 + attack * 0.8) * (1.0 - smoothstep(3.0, 3.8, delay)) * density * intensity, v.y);
	}
	return hidden();
}

Pulse stereo_difference(vec3 v, float id, float count) {
	float arc = clamp(source_spread * 1.4, 0.78, 1.3);
	if (shape == 0) {
		if (id >= 96.0) return hidden();
		float band = mod(id, 48.0) / 47.0;
		float frame = floor(id / 48.0);
		vec4 f = band_at(band, frame * 0.15);
		float left = f.z > 0.001 ? pow(10.0, (f.z * 60.0 - 60.0) / 20.0) : 0.0;
		float right = f.w > 0.001 ? pow(10.0, (f.w * 60.0 - 60.0) / 20.0) : 0.0;
		float delta = (right - left) / max(0.00001, left + right);
		float az = mix(-arc, arc, band);
		vec3 point = dir_az(az) * (8.0 + frame * 2.0);
		point.y = 0.5 + v.x * clamp(delta * gate(f.y) * 3.0, -3.0, 3.0);
		vec3 tint = delta < 0.0 ? studio_channel(0.0) : studio_channel(1.0);
		return make(point + vec3(cos(az), 0.0, sin(az)) * v.y * 0.07, tint, (0.04 + abs(delta) * gate(f.y)) / (1.0 + frame) * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 7.0) return hidden();
		vec3 point = dir_az(mix(-(arc + 0.05), arc + 0.05, v.x)) * (8.0 + v.y * 0.02);
		point.y = 0.5 + (id - 3.0);
		return make(point, id == 3.0 ? vec3(0.85, 0.8, 0.6) : vec3(0.2, 0.3, 0.5), (id == 3.0 ? 0.24 : 0.055) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 48.0) return hidden();
		float band = id / 47.0;
		vec4 f = band_at(band, 0.0);
		vec3 point = dir_az(mix(-arc, arc, band)) * 8.0;
		point.y = 0.5;
		return make(point + v * (0.025 + gate(f.y) * 0.075), vec3(0.9, 0.85, 0.6), gate(f.y) * 0.7 * intensity, 0.0);
	}
	return hidden();
}

vec3 atrium_point(float channel, float frame, float along) {
	vec2 s = scope_point(frame, along);
	float sample_value = channel < 0.5 ? s.y : s.x;
	float angle = along * TAU;
	float radius = 2.3 + sample_value * 0.9 + frame * 0.055;
	return vec3(sin(angle) * radius, (channel < 0.5 ? -0.9 : 1.8) + sample_value * 0.5, -7.0 + cos(angle) * radius - frame * 0.15);
}

Pulse mid_side_atrium(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 48.0) return hidden();
		float channel = mod(id, 2.0);
		float frame = floor(id / 2.0);
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec3 point = atrium_point(channel, frame, v.x);
		vec3 next = atrium_point(channel, frame, next_u);
		vec2 s = scope_point(frame, v.x);
		float level = abs(channel < 0.5 ? s.y : s.x);
		vec3 tint = channel < 0.5 ? vec3(0.1, 0.8, 1.0) : vec3(1.0, 0.65, 0.12);
		return make(ribbon(point, point + (next - point) * step_dir, v.y * 0.035), tint, (0.025 + level * 0.75) / (1.0 + frame * 0.12) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 512.0) return hidden();
		float channel = floor(id / 256.0);
		float along = mod(id, 256.0) / 255.0;
		vec2 s = scope_point(0.0, along);
		float level = abs(channel < 0.5 ? s.y : s.x);
		return make(atrium_point(channel, 0.0, along) + v * 0.025, vec3(0.9, 0.95, 1.0), level * 0.55 * intensity, 0.0);
	}
	return hidden();
}

vec4 phase_at(float delay) {
	return ring_at(correlation_texture, 0.5, 1.0, 192.0, correlation_head, correlation_fraction, delay);
}

vec3 causeway_point(float delay, float offset, float corr) {
	return vec3(corr * 3.2 + offset, -0.5, -3.0 - delay * 8.0);
}

Pulse correlation_causeway(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 20.0) return hidden();
		float delay = v.x * 3.8;
		vec4 f = phase_at(delay);
		vec4 fn = phase_at(delay + 0.015);
		float offset = (id / 19.0 * 2.0 - 1.0) * 0.35;
		vec3 point = causeway_point(delay, offset, f.x);
		vec3 next = causeway_point(delay + 0.015, offset, fn.x);
		vec3 tint = mix(vec3(1.0, 0.12, 0.08), vec3(0.15, 1.0, 0.55), f.x * 0.5 + 0.5);
		return make(ribbon(point, next, v.y * 0.025), tint, gate(f.y) * (0.32 + 0.2 * abs(f.x)) * (1.0 - smoothstep(3.0, 3.8, delay)) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 172.0) return hidden();
		float delay = id / 171.0 * 3.8;
		vec4 f = phase_at(delay);
		vec3 point = causeway_point(delay, 0.0, f.x);
		return make(point + v * 0.045, vec3(0.9, 1.0, 0.9), gate(f.y) * (1.0 - delay / 3.8) * 0.6 * intensity, 0.0);
	} else if (shape == 2) {
		if (id >= 9.0) return hidden();
		float x = (mod(id, 3.0) - 1.0) * 3.2;
		float height = floor(id / 3.0) * 0.7 - 1.2;
		vec3 tint = x < -0.1 ? vec3(1.0, 0.2, 0.1) : (x > 0.1 ? vec3(0.1, 0.8, 0.5) : vec3(0.8, 0.55, 0.2));
		return make(vec3(x + v.y * 0.02, height, -3.0 - v.x * 30.4), tint, 0.07 * intensity, v.y);
	}
	return hidden();
}

Pulse stereo_spectrogram(vec3 v, float id, float count) {
	if (shape == 0) {
		float density = 96.0 / max(96.0, count);
		float channel = mod(id, 2.0);
		float age = floor(id / 2.0) / max(1.0, floor(count / 2.0) - 1.0);
		vec4 f = band_at(v.x, age * 3.8);
		float level = channel < 0.5 ? f.z : f.w;
		vec3 tint = mix(studio_channel(channel) * 0.3, vec3(1.0, 0.85, 0.3), level);
		vec3 point = vec3((v.x * 2.0 - 1.0) * 6.0, 3.3 - channel * 3.5 - age * 3.0 + v.y * 0.035, -8.0);
		return make(point, tint, level * level * 2.4 * density * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 18.0) return hidden();
		float channel = floor(id / 9.0);
		float line = mod(id, 9.0);
		vec3 point = line < 5.0 ? vec3((v.x * 2.0 - 1.0) * 6.0, 3.3 - channel * 3.5 - line * 0.75, -8.03) : vec3((line - 5.0) * 4.0 - 6.0, 3.3 - channel * 3.5 - v.x * 3.0, -8.03);
		vec3 offset = line < 5.0 ? vec3(0.0, v.y * 0.012, 0.0) : vec3(v.y * 0.012, 0.0, 0.0);
		return make(point + offset, studio_channel(channel), 0.2 * intensity, v.y);
	}
	return hidden();
}

Pulse dual_waveform(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 48.0) return hidden();
		float channel = mod(id, 2.0);
		float frame = floor(id / 2.0);
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		float sample_value = scope_value(frame, channel, v.x);
		float next_value = scope_value(frame, channel, next_u);
		vec3 point = vec3((v.x * 2.0 - 1.0) * 6.0, 2.0 - channel * 3.2 + sample_value * 1.25, -7.0 - frame * 0.22);
		vec3 next = vec3((next_u * 2.0 - 1.0) * 6.0, 2.0 - channel * 3.2 + next_value * 1.25, point.z);
		return make(ribbon(point, point + (next - point) * step_dir, v.y * 0.045), studio_channel(channel), (0.5 + abs(sample_value) * 0.9) / (1.0 + frame * 0.2) * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 6.0) return hidden();
		float channel = floor(id / 3.0);
		float line = mod(id, 3.0) - 1.0;
		vec3 point = vec3((v.x * 2.0 - 1.0) * 6.0, 2.0 - channel * 3.2 + line * 1.25 + v.y * 0.015, -7.03);
		return make(point, studio_channel(channel), (line == 0.0 ? 0.45 : 0.2) * intensity, v.y);
	}
	return hidden();
}

Pulse spectral_balance(vec3 v, float id, float count) {
	if (shape == 0) {
		float density = 96.0 / max(96.0, count);
		float delay = id / max(1.0, count - 1.0) * 3.8;
		vec4 f = band_at(v.x, delay);
		float difference = clamp((f.w - f.z) * 60.0, -24.0, 24.0);
		vec3 point = vec3((v.x * 2.0 - 1.0) * 6.0, 0.5 + difference / 24.0 * 3.0, -6.0 - delay * 6.0);
		vec3 tint = difference < 0.0 ? studio_channel(0.0) : studio_channel(1.0);
		return make(point + vec3(0.0, v.y * 0.03, 0.0), tint, gate(f.y) * (0.55 + abs(difference) / 24.0) * (1.0 - smoothstep(3.0, 3.8, delay)) * density * intensity, v.y);
	} else if (shape == 2) {
		if (id >= 9.0) return hidden();
		vec3 point = vec3((v.x * 2.0 - 1.0) * 6.0, 0.5 + (id - 4.0) * 0.75 + v.y * 0.015, -6.03);
		return make(point, id == 4.0 ? vec3(0.9, 0.85, 0.6) : vec3(0.2, 0.35, 0.5), (id == 4.0 ? 0.45 : 0.2) * intensity, v.y);
	}
	return hidden();
}

vec3 pan_trail_point(float band, float delay, float pan) {
	vec3 point = dome(pan * 0.62, -0.15 + band * 0.7) * (5.5 + delay * 6.0);
	point.y -= 0.5;
	return point;
}

Pulse pan_trails(vec3 v, float id, float count) {
	if (shape == 0) {
		if (id >= 48.0) return hidden();
		float band = id / 47.0;
		float delay = v.x * 3.8;
		vec4 f = band_at(band, delay);
		vec4 fn = band_at(band, delay + 0.015);
		vec3 point = pan_trail_point(band, delay, f.x);
		vec3 next = pan_trail_point(band, delay + 0.015, fn.x);
		return make(ribbon(point, next, v.y * 0.035), band_colour(band), gate(f.y) * (1.0 - smoothstep(2.8, 3.8, delay)) * 0.8 * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1536.0) return hidden();
		float band = mod(id, 48.0) / 47.0;
		float delay = floor(id / 48.0) / 31.0 * 3.8;
		vec4 f = band_at(band, delay);
		return make(pan_trail_point(band, delay, f.x) + v * (0.025 + gate(f.y) * 0.03), band_colour(band), gate(f.y) * (1.0 - delay / 3.8) * 0.65 * intensity, 0.0);
	} else if (shape == 2) {
		if (id >= 6.0) return hidden();
		vec3 point = dome(mix(-0.62, 0.62, v.x), -0.15) * (5.5 + id * 4.56 + v.y * 0.025);
		point.y -= 0.5;
		return make(point, vec3(0.2, 0.4, 0.6), 0.055 * intensity, v.y);
	}
	return hidden();
}

vec3 orrery_point(float band, float layer, float along, float channel, float level) {
	float angle = along * TAU + layer * 0.42 + spin * 0.13 * (channel < 0.5 ? 1.0 : -1.0);
	float radius = 2.2 + band * 5.6 + level * 0.65;
	vec3 p = vec3(cos(angle) * radius, sin(angle) * radius, 0.0);
	float tilt = layer * 0.31 + 0.35;
	p.yz = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * p.yz;
	p.xz = mat2(vec2(0.9, 0.4359), vec2(-0.4359, 0.9)) * p.xz;
	return p + vec3(0.0, 0.8, -11.0);
}

Pulse celestial_orrery(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float channel = mod(id, 2.0);
		float band = floor(id / 2.0) / max(1.0, floor(count / 2.0) - 1.0);
		float layer = floor(id / 12.0);
		vec4 f = band_at(band, v.x * 2.6);
		vec4 fn = band_at(band, (v.x + 0.002) * 2.6);
		float level = gate(channel < 0.5 ? f.z : f.w);
		float next_level = gate(channel < 0.5 ? fn.z : fn.w);
		vec3 p = orrery_point(band, layer, v.x, channel, level);
		vec3 next = orrery_point(band, layer, v.x + 0.002, channel, next_level);
		vec3 tint = mix(channel < 0.5 ? vec3(0.08, 0.65, 1.0) : vec3(1.0, 0.6, 0.18), band_colour(band), 0.28);
		return make(ribbon(p, next, v.y * (0.02 + level * 0.045)), tint, (0.035 + level * 0.65) * intensity, v.y);
	} else if (shape == 1) {
		float band = c.x;
		float channel = mod(id, 2.0);
		float along = fract(c.z + spin * 0.02);
		vec4 f = band_at(band, along * 2.6);
		float level = gate(channel < 0.5 ? f.z : f.w);
		vec3 p = orrery_point(band, floor(c.y * 12.0), along, channel, level);
		return make(p + v * (0.015 + level * 0.045), mix(band_colour(band), vec3(0.85, 0.95, 1.0), 0.55), level * (0.3 + c.w * 0.8) * intensity, 0.0);
	} else if (shape == 2) {
		float angle = v.x * TAU;
		float radius = 1.1 + id / count * 0.75 + bass * 0.45;
		vec3 p = vec3(cos(angle) * radius, sin(angle) * radius, sin(angle * 3.0 + spin * 0.2 + id) * 0.3);
		return make(p + vec3(0.0, 0.8, -11.0) + normalize(p) * v.y * 0.018, mix(vec3(0.3, 0.5, 1.0), vec3(1.0, 0.8, 0.4), id / count), (0.045 + bass * 0.16) * intensity, v.y);
	} else {
		float angle = v.x * TAU;
		vec3 p = dome(angle, sin(angle * 2.0 + id) * 0.3) * (13.0 + id * 0.3);
		return make(p + vec3(0.0, 0.0, -5.0) + normalize(p) * v.y * 0.025, vec3(0.15, 0.3, 0.55), (0.025 + mids * 0.035) * intensity, v.y);
	}
}

vec3 garden_point(float seed, float along, float level) {
	float angle = seed * TAU;
	float radius = 5.0 + hash(seed * 81.0) * 15.0;
	float height = 3.0 + hash(seed * 37.0) * 5.0;
	vec3 root = vec3(sin(angle) * radius, -3.2, cos(angle) * radius - 4.0);
	float sway = sin(along * 4.5 + clock * motion * 0.35 + seed * 31.0);
	return root + vec3(sway * along * along * (0.5 + level * 1.8), along * height, cos(along * 5.0 + seed * 19.0 + spin * 0.2) * along * 0.8);
}

Pulse abyssal_garden(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float seed = (id + 0.5) / count;
		float channel = mod(id, 2.0);
		float band = fract(id * 0.618034);
		vec4 f = band_at(band, (1.0 - v.x) * 3.2);
		vec4 fn = band_at(band, max(0.0, (1.0 - (v.x + 0.002)) * 3.2));
		float level = gate(channel < 0.5 ? f.z : f.w);
		float next_level = gate(channel < 0.5 ? fn.z : fn.w);
		vec3 p = garden_point(seed, v.x, level);
		vec3 next = garden_point(seed, v.x + 0.002, next_level);
		float n0 = 0.5 + 0.5 * cos(v.x * 90.0 - spin * 0.3 + seed * 12.0);
		float n2 = n0 * n0;
		float nodes = n2 * n2 * n2;
		vec3 tint = mix(channel < 0.5 ? vec3(0.02, 0.95, 0.65) : vec3(0.55, 0.16, 1.0), vec3(0.5, 1.0, 1.0), nodes * v.x);
		return make(ribbon(p, next, v.y * (0.02 + sin(v.x * PI) * (0.07 + level * 0.12))), tint, (0.03 + level * (0.15 + nodes * 1.1)) * intensity, v.y);
	} else if (shape == 1) {
		vec4 f = band_at(c.x, c.w * 3.0);
		float level = gate(mod(id, 2.0) < 0.5 ? f.z : f.w);
		float angle = c.z * TAU + spin * 0.015;
		float rise = fract(c.y + clock * motion * (0.006 + c.w * 0.012));
		vec3 p = vec3(sin(angle) * (4.0 + c.x * 22.0), -3.0 + rise * 12.0, cos(angle) * (4.0 + c.x * 22.0) - 4.0);
		float fade = smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.75, 1.0, rise));
		return make(p + v * (0.018 + level * 0.045), mix(vec3(0.05, 0.8, 0.65), vec3(0.5, 0.45, 1.0), c.x), fade * level * (0.3 + c.w) * intensity, 0.0);
	} else if (shape == 2) {
		float angle = v.x * TAU;
		float radius = 2.5 + id / count * 28.0;
		vec4 f = band_at(fract(id * 0.618034), 0.0);
		vec3 p = vec3(sin(angle) * radius, -3.3 + sin(angle * 8.0 + radius - travel * 0.3) * (0.08 + bass * 0.2), cos(angle) * radius - 4.0);
		return make(p + vec3(0.0, v.y * 0.022, 0.0), mix(vec3(0.015, 0.2, 0.3), vec3(0.02, 0.8, 0.65), f.y), (0.05 + gate(f.y) * 0.16) * intensity, v.y);
	}
	return hidden();
}

vec3 sanctuary_point(float layer_norm, float along, float level) {
	float angle = along * TAU;
	float facets = 8.0;
	float polygon = cos(PI / facets) / cos(mod(angle, TAU / facets) - PI / facets);
	float radius = (4.2 + width * 0.8 + level * 0.35) * polygon;
	return vec3(cos(angle) * radius, sin(angle) * radius + 1.0, 8.5 - layer_norm * 41.8);
}

Pulse prism_sanctuary(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float channel = mod(id, 2.0);
		float layer = floor(id / 8.0);
		float max_layer = max(1.0, floor((count - 1.0) / 8.0));
		float layer_norm = layer / max_layer;
		float inset = mod(floor(id / 2.0), 4.0) * 0.045;
		vec4 f = band_at(fract(v.x * 2.0), layer_norm * 3.2);
		vec4 fn = band_at(fract((v.x + 0.002) * 2.0), layer_norm * 3.2);
		float level = gate(channel < 0.5 ? f.z : f.w);
		float next_level = gate(channel < 0.5 ? fn.z : fn.w);
		vec3 p = sanctuary_point(layer_norm, v.x, level);
		p.xy *= 1.0 + inset;
		p.z -= channel * 0.22;
		vec3 next = sanctuary_point(layer_norm, v.x + 0.002, next_level);
		next.xy *= 1.0 + inset;
		next.z -= channel * 0.22;
		vec3 tint = mix(channel < 0.5 ? vec3(0.12, 0.7, 1.0) : vec3(1.0, 0.18, 0.5), vec3(0.9, 0.7, 1.0), inset * 3.0);
		return make(ribbon(p, next, v.y * (0.035 + level * 0.04)), tint, (0.04 + level * 0.8) / (1.0 + layer_norm * 1.52) * intensity, v.y);
	} else if (shape == 1) {
		float depth = c.y * 30.0;
		vec4 f = band_at(c.x, depth / 30.0 * 3.2);
		float level = gate(mod(id, 2.0) < 0.5 ? f.z : f.w);
		float angle = c.z * TAU + spin * 0.025;
		float radius = 0.8 + c.w * 3.1;
		vec3 p = vec3(cos(angle) * radius, sin(angle) * radius + 1.0, -5.0 - depth);
		float cw2 = c.w * c.w;
		float cw6 = cw2 * cw2 * cw2;
		return make(p + v * (0.015 + level * 0.06), mix(vec3(0.2, 0.65, 1.0), vec3(1.0, 0.4, 0.7), c.x), level * (0.2 + cw6 * 1.4) * intensity, 0.0);
	} else if (shape == 2) {
		float groups = max(1.0, floor(count / 3.0));
		if (id >= groups * 3.0) return hidden();
		float angle = floor(id / 3.0) / groups * TAU;
		float offset = mod(id, 3.0) * 0.035;
		float radius = 4.3 + offset + width * 0.8;
		vec3 p = vec3(cos(angle) * radius, sin(angle) * radius + 1.0, 8.5 - v.x * 44.0);
		return make(p + vec3(cos(angle), sin(angle), 0.0) * v.y * 0.02, mix(vec3(0.2, 0.4, 0.9), vec3(0.9, 0.5, 0.3), mod(id, 3.0) / 2.0), (0.055 + mids * 0.14) * (1.0 - v.x * 0.65) * intensity, v.y);
	} else {
		float angle = v.x * TAU;
		float petal = 1.6 + 0.65 * cos(angle * 8.0 + id * 0.15 + spin * 0.1);
		vec3 p = vec3(cos(angle) * petal, sin(angle) * petal + 1.0, -16.0 - id * 0.7);
		return make(p + vec3(cos(angle), sin(angle), 0.0) * v.y * 0.035, mix(vec3(0.2, 0.8, 1.0), vec3(1.0, 0.55, 0.15), id / count), (0.08 + bass * 0.3) * intensity, v.y);
	}
}

vec3 plasma_point(float band, float along, float channel, float level) {
	float angle = along * TAU * 2.5 + band * TAU + spin * 0.16 * (channel < 0.5 ? 1.0 : -1.0);
	float radius = 1.8 + along * 7.0 + level * 0.5 + bass * 0.3;
	return vec3(cos(angle) * radius, sin(angle) * radius * 0.36 + sin(along * PI) * level * 1.4, sin(angle) * radius * 0.65) + vec3(0.0, 0.7, -12.0);
}

Pulse solar_crucible(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float band = floor(id / 2.0) / max(1.0, floor(count / 2.0) - 1.0);
		float channel = mod(id, 2.0);
		vec4 f = band_at(band, v.x * 3.2);
		vec4 fn = band_at(band, (v.x + 0.002) * 3.2);
		float level = gate(channel < 0.5 ? f.z : f.w);
		float next_level = gate(channel < 0.5 ? fn.z : fn.w);
		vec3 p = plasma_point(band, v.x, channel, level);
		vec3 next = plasma_point(band, v.x + 0.002, channel, next_level);
		vec3 tint = mix(channel < 0.5 ? vec3(1.0, 0.27, 0.025) : vec3(0.85, 0.06, 0.48), vec3(1.0, 0.9, 0.45), level * (1.0 - v.x));
		return make(ribbon(p, next, v.y * (0.025 + level * 0.06)), tint, (0.025 + level * 0.6) * (1.0 - v.x * 0.6) * intensity, v.y);
	} else if (shape == 1) {
		float age = fract(c.y + clock * motion * (0.025 + c.z * 0.025));
		vec4 f = band_at(c.x, age * 3.0);
		float level = gate(mod(id, 2.0) < 0.5 ? f.z : f.w);
		float angle = c.w * TAU + age * 0.5;
		float radius = 1.8 + age * (9.0 + c.z * 8.0);
		vec3 p = dome(angle, (c.x - 0.5) * 1.4) * radius + vec3(0.0, 0.7, -12.0);
		float fade = sin(age * PI);
		return make(p + v * (0.02 + level * 0.04), mix(vec3(1.0, 0.16, 0.03), vec3(1.0, 0.8, 0.4), 1.0 - age), fade * level * (0.25 + treble * 0.5) * intensity, 0.0);
	} else if (shape == 2) {
		float angle = v.x * TAU;
		float az = id / count * TAU + spin * 0.07;
		vec4 f = band_at(id / count, 0.0);
		float level = gate(f.y);
		float radius = 1.5 + bass * 0.4 + sin(angle * 3.0 + az * 5.0) * 0.12;
		vec3 p = vec3(cos(angle) * cos(az), sin(angle), cos(angle) * sin(az)) * radius;
		return make(p + normalize(p) * v.y * 0.025 + vec3(0.0, 0.7, -12.0), mix(vec3(1.0, 0.2, 0.025), vec3(1.0, 0.85, 0.35), level), (0.055 + level * 0.28) * intensity, v.y);
	} else {
		float angle = id / count * TAU;
		float arch = v.x * PI;
		vec3 radial = vec3(cos(angle), 0.0, sin(angle));
		vec3 p = radial * (1.5 + sin(arch) * (2.0 + mids * 2.0));
		p.y = cos(arch) * (1.9 + bass * 0.5);
		return make(p + radial * v.y * 0.04 + vec3(0.0, 0.7, -12.0), vec3(1.0, 0.4, 0.08), (0.08 + mids * 0.3) * intensity, v.y);
	}
}

void vertex() {
	float id = float(INSTANCE_ID);
	float count = max(1.0, float(instance_count));
	vec4 c = INSTANCE_CUSTOM;
	Pulse p;
	if (stereo_style == 30) {
		p = spectrum_observatory(VERTEX, id, count);
	} else if (stereo_style == 31) {
		p = phase_cathedral(VERTEX, id, count);
	} else if (stereo_style == 32) {
		p = stereo_ribbonfall(VERTEX, id, count);
	} else if (stereo_style == 33) {
		p = pan_meridian(VERTEX, id, count);
	} else if (stereo_style == 34) {
		p = transient_loom(VERTEX, id, count);
	} else if (stereo_style == 35) {
		p = stereo_difference(VERTEX, id, count);
	} else if (stereo_style == 36) {
		p = mid_side_atrium(VERTEX, id, count);
	} else if (stereo_style == 37) {
		p = correlation_causeway(VERTEX, id, count);
	} else if (stereo_style == 38) {
		p = stereo_spectrogram(VERTEX, id, count);
	} else if (stereo_style == 39) {
		p = pan_trails(VERTEX, id, count);
	} else if (stereo_style == 40) {
		p = dual_waveform(VERTEX, id, count);
	} else if (stereo_style == 41) {
		p = spectral_balance(VERTEX, id, count);
	} else if (stereo_style == 42) {
		p = celestial_orrery(VERTEX, id, count, c);
	} else if (stereo_style == 43) {
		p = abyssal_garden(VERTEX, id, count, c);
	} else if (stereo_style == 44) {
		p = prism_sanctuary(VERTEX, id, count, c);
	} else if (stereo_style == 45) {
		p = solar_crucible(VERTEX, id, count, c);
	} else {
		p = hidden();
	}
	VERTEX = p.point;
	colour = p.colour;
	edge = p.edge;
	float plen = length(p.point);
	glow = p.glow * dim * (1.0 - smoothstep(42.0, 60.0, plen)) * smoothstep(0.35, 1.0, plen);
}

void fragment() {
	float light = glow;
	if (shape != 1) {
		float aa = max(fwidth(edge), 0.001);
		float ae = abs(edge);
		float core = (1.0 - smoothstep(max(0.0, 0.2 - aa), 0.2 + aa, ae)) * min(1.0, 0.4 / aa);
		float fe = max(0.0, 1.0 - ae);
		float halo = fe * fe * sqrt(fe);
		light *= halo * 0.22 + core;
	}
	vec3 hot = mix(colour, vec3(1.0), clamp(light - 0.9, 0.0, 0.5));
	ALBEDO = hot * light;
}
