shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/resonance_stereo_core.gdshaderinc"

Pulse phosphor_dome(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float frame = id;
		if (frame > 23.0) {
			return hidden();
		}
		float radius = 14.0 + frame * 0.6;
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec2 a = scope_point(frame, v.x);
		vec2 b = scope_point(frame, next_u);
		vec3 point = dome(a.x * 1.1, 0.25 + a.y * 0.6) * radius;
		vec3 next = dome(b.x * 1.1, 0.25 + b.y * 0.6) * radius;
		vec3 tint = mix(vec3(0.35, 1.0, 0.5), vec3(1.0, 0.65, 0.2), frame / 23.0);
		return make(ribbon(point, point + (next - point) * step_dir, v.y * (0.06 + frame * 0.01)), tint, 0.85 / (1.0 + frame * 0.4) * intensity, v.y);
	} else if (shape == 1) {
		float frame = floor(id / 256.0);
		if (frame > 5.0) {
			return hidden();
		}
		vec2 a = scope_point(frame, mod(id, 256.0) / 255.0);
		return make(dome(a.x * 1.1, 0.25 + a.y * 0.6) * (14.0 + frame * 0.6) + v * 0.06, vec3(0.8, 1.0, 0.85), (0.2 + treble * 0.5) / (1.0 + frame) * intensity, 0.0);
	} else if (shape == 2) {
		if (id < 8.5) {
			float el = 0.25 + (id / 8.0 * 2.0 - 1.0) * 0.6;
			vec3 point = dome((v.x * 2.0 - 1.0) * 1.1, el) * 14.2;
			return make(point + vec3(0.0, v.y * 0.03, 0.0), vec3(0.15, 0.4, 0.25), 0.04 * intensity, v.y);
		} else if (id < 17.5) {
			float az = ((id - 9.0) / 8.0 * 2.0 - 1.0) * 1.1;
			vec3 point = dome(az, 0.25 + (v.x * 2.0 - 1.0) * 0.6) * 14.2;
			return make(point + vec3(cos(az), 0.0, sin(az)) * v.y * 0.03, vec3(0.15, 0.4, 0.25), 0.04 * intensity, v.y);
		}
	}
	return hidden();
}

vec2 polar_sample(float frame, float along) {
	vec2 s = scope_point(frame, along);
	float r = length(s);
	float flip = s.y < 0.0 ? -1.0 : 1.0;
	float angle = atan(s.x * flip, abs(s.y) + 0.00001);
	return vec2(angle, r);
}

vec3 polar_position(vec2 polar, float scale) {
	return vec3(sin(polar.x), cos(polar.x), 0.0) * polar.y * scale + vec3(0.0, -1.0, -4.8);
}

vec3 polar_colour(float angle) {
	float side = angle / (PI * 0.5);
	return side < 0.0 ? mix(vec3(1.0), vec3(0.2, 0.55, 1.0), -side) : mix(vec3(1.0), vec3(1.0, 0.3, 0.25), side);
}

Pulse polar_scope(vec3 v, float id, float count, vec4 c) {
	float scale = 3.4;
	if (shape == 1) {
		float frame = floor(id / 256.0);
		if (frame > 15.0) {
			return hidden();
		}
		vec2 polar = polar_sample(frame, mod(id, 256.0) / 255.0);
		vec3 point = polar_position(polar, scale) + vec3(0.0, 0.0, -frame * 0.08);
		return make(point + v * 0.022, polar_colour(polar.x), 0.5 / (1.0 + frame * 0.45) * intensity, 0.0);
	} else if (shape == 0) {
		vec2 polar = polar_sample(0.0, (id + 0.5) / count);
		vec3 tip = polar_position(polar, scale);
		vec3 origin = vec3(0.0, -1.0, -4.8);
		vec3 point = mix(origin, tip, v.x);
		return make(point + billboard(point, normalize(tip - origin + vec3(0.00001)), v.y * 0.012), polar_colour(polar.x), 0.22 * v.x * intensity, v.y);
	} else if (shape == 2) {
		vec3 origin = vec3(0.0, -1.0, -4.8);
		if (id < 2.5) {
			float r = (id + 1.0) / 3.0 * scale;
			float angle = (v.x * 2.0 - 1.0) * PI * 0.5;
			return make(origin + vec3(sin(angle), cos(angle), 0.0) * (r + v.y * 0.015), vec3(0.3, 0.35, 0.45), 0.05 * intensity, v.y);
		} else if (id < 5.5) {
			float angle = (id - 4.0) * PI * 0.25;
			vec3 point = origin + vec3(sin(angle), cos(angle), 0.0) * v.x * scale + vec3(cos(angle), -sin(angle), 0.0) * v.y * 0.012;
			return make(point, polar_colour(angle), 0.07 * intensity, v.y);
		}
	} else if (shape == 3) {
		if (id > 0.5) {
			return hidden();
		}
		float angle = (v.x * 2.0 - 1.0) * PI * 0.5;
		float reach = 0.0;
		for (int i = 0; i < 16; i++) {
			vec2 polar = polar_sample(0.0, float(i) / 15.0);
			reach = max(reach, polar.y * gaussian((polar.x - angle) / 0.16));
		}
		vec3 point = vec3(0.0, -1.0, -4.8) + vec3(sin(angle), cos(angle), 0.0) * (reach * scale + v.y * 0.03);
		return make(point, mix(polar_colour(angle), vec3(1.0), 0.3), (0.15 + reach * 0.6) * intensity, v.y);
	}
	return hidden();
}

vec3 halo_point(float frame, float along) {
	vec2 s = scope_point(frame, along);
	float az = along * TAU + spin * 0.15;
	return dir_az(az) * (5.0 + s.x * 1.6) + vec3(0.0, 0.4 + s.y * 1.3 - frame * 0.17, 0.0);
}

Pulse scope_halo(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float frame = id;
		if (frame > 23.0) {
			return hidden();
		}
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec3 point = halo_point(frame, v.x);
		vec3 next = halo_point(frame, next_u);
		return make(ribbon(point, point + (next - point) * step_dir, v.y * 0.025), hue(v.x + palette * 2.0 + frame * 0.02), 0.75 / (1.0 + frame * 0.35) * intensity, v.y);
	} else if (shape == 1) {
		if (id > 767.0) {
			return hidden();
		}
		float frame = floor(id / 256.0);
		vec3 point = halo_point(frame, mod(id, 256.0) / 255.0);
		float tw0 = max(0.0, sin(id * 1.7 + mt * 6.0));
		float tw2 = tw0 * tw0;
		float tw4 = tw2 * tw2;
		float twinkle = tw4 * tw4;
		return make(point + v * 0.03, vec3(1.0), (0.05 + twinkle * (0.2 + treble)) / (1.0 + frame) * intensity, 0.0);
	} else if (shape == 2) {
		if (id > 1.5) {
			return hidden();
		}
		vec3 point = floor_circle(vec3(0.0, id < 0.5 ? FLOOR : 0.4, 0.0), 5.0 + v.y * 0.02, v.x * TAU);
		return make(point, vec3(0.3, 0.4, 0.6), (id < 0.5 ? 0.05 + bass * 0.2 : 0.025) * intensity, v.y);
	}
	return hidden();
}

vec2 kaleido_point(float frame, float along, float copy) {
	vec2 s = scope_point(frame, along) * 2.6 * (1.0 + frame * 0.06);
	float angle = copy / 6.0 * TAU + spin * 0.1;
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (s + vec2(0.0, 0.35));
}

Pulse scope_kaleidoscope(vec3 v, float id, float count, vec4 c) {
	vec3 centre = vec3(0.0, 0.5, -7.5);
	if (shape == 0) {
		float copy = mod(id, 6.0);
		float frame = floor(id / 6.0);
		if (frame > 11.0) {
			return hidden();
		}
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec2 a = kaleido_point(frame, v.x, copy);
		vec2 b = kaleido_point(frame, next_u, copy);
		vec2 t = normalize((b - a) * step_dir + vec2(0.00001, 0.0));
		vec3 point = centre + vec3(a + vec2(-t.y, t.x) * v.y * 0.02, -frame * 0.1);
		return make(point, hue(copy / 6.0 + frame * 0.03 + palette * 2.0), 0.6 / (1.0 + frame * 0.5) * intensity, v.y);
	} else if (shape == 1) {
		float copy = mod(id, 6.0);
		float sample_index = floor(id / 6.0);
		if (sample_index > 255.0) {
			return hidden();
		}
		vec2 a = kaleido_point(0.0, sample_index / 255.0, copy);
		return make(centre + vec3(a, 0.02) + v * 0.02, vec3(1.0), (0.08 + treble * 0.4) * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 0.5) {
			return hidden();
		}
		float radius = 0.5 + (1.0 - exp(-beat_age * 3.0)) * 4.0;
		vec3 point = centre + vec3(cos(v.x * TAU), sin(v.x * TAU), 0.0) * (radius + v.y * 0.04);
		return make(point, hue(beat_count * 0.13 + palette), kick() * 0.6 * intensity, v.y);
	}
	return hidden();
}

vec3 helix_point(float frame, float along) {
	vec2 s = scope_point(frame, along) * 2.8;
	float angle = frame * 0.3 + spin * 0.3;
	s = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * s;
	return vec3(s.x, 0.5 + s.y, -3.0 - along * 22.0);
}

Pulse stereo_helix(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float frame = id;
		if (frame > 15.0) {
			return hidden();
		}
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec3 point = helix_point(frame, v.x);
		vec3 next = helix_point(frame, next_u);
		vec3 tint = mix(vec3(0.2, 0.9, 1.0), vec3(1.0, 0.3, 0.8), v.x);
		return make(ribbon(point, point + (next - point) * step_dir, v.y * 0.04), mix(tint, hue(palette * 2.0 + frame * 0.05), 0.3), 0.95 / (1.0 + frame * 0.35) * smoothstep(0.0, 0.05, v.x) * intensity, v.y);
	} else if (shape == 1) {
		if (id > 1023.0) {
			return hidden();
		}
		float frame = floor(id / 256.0);
		vec3 point = helix_point(frame, mod(id, 256.0) / 255.0);
		return make(point + v * 0.03, vec3(1.0), (0.06 + treble * 0.3) / (1.0 + frame) * intensity, 0.0);
	} else if (shape == 2) {
		if (id > 0.5) {
			return hidden();
		}
		vec3 point = vec3(0.0, 0.5, -3.0 - v.x * 22.0);
		return make(point + vec3(v.y * 0.02, 0.0, 0.0), vec3(0.5, 0.5, 0.7), 0.05 * intensity, v.y);
	}
	return hidden();
}

vec3 canyon_point(float x01, float delay, float h) {
	float x = (x01 * 2.0 - 1.0) * 11.0;
	float slope = 12.0 * x / 121.0;
	vec3 normal = normalize(vec3(-slope, 1.0, 0.0));
	float xn = abs(x) / 11.0;
	vec3 base = vec3(x, FLOOR + (xn * xn) * 6.0, -2.5 - delay * 9.0);
	return base + normal * h * 2.4 * intensity;
}

Pulse terrain_canyon(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float delay = id / count * 3.6;
		vec4 f = field_at(v.x, delay);
		float h = energy(f.x);
		vec3 point = canyon_point(v.x, delay, h) + vec3(0.0, v.y * 0.025, 0.0);
		return make(point, band_colour(f.y), (0.03 + h * 0.9) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 2) {
		float x = (id + 0.5) / count;
		float delay = v.x * 3.6;
		vec4 f = field_at(x, delay);
		float h = energy(f.x);
		vec3 point = canyon_point(x, delay, h) + vec3(v.y * 0.02, 0.0, 0.0);
		return make(point, band_colour(f.y), (0.015 + h * 0.4) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1500.0) {
			return hidden();
		}
		float rise = fract(c.w + mt * 0.25);
		float delay = c.z * 3.0;
		float h = terrain_height(c.x, delay);
		vec3 point = canyon_point(c.x, delay, h) + vec3(0.0, rise * (0.5 + h * 2.0), 0.0);
		return make(point + v * 0.025, vec3(1.0, 0.9, 0.7), h * h * (1.0 - rise) * 0.6 * intensity, 0.0);
	}
	return hidden();
}

Pulse pan_ridges(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		if (id > 47.5) {
			return hidden();
		}
		float band = id / 47.0;
		vec4 a = band_at(band, 0.0);
		float level = gate(a.y);
		float x = v.x * 2.0 - 1.0;
		float bump = level * gaussian((x - a.x) / 0.11) * 3.0 * intensity;
		float ripple = level * 0.06 * sin(x * 30.0 + mt * 3.0 + band * 9.0) * gaussian((x - a.x) / 0.4);
		vec3 point = vec3(x * 7.0, FLOOR + 0.3 + band * 3.2 + bump + ripple + v.y * 0.025, -2.5 - band * 10.0);
		return make(point, band_colour(band), (0.07 + level * 0.25 + bump * 0.35) * intensity, v.y);
	} else if (shape == 1) {
		float band = mod(id, 48.0) / 47.0;
		float k = floor(id / 48.0);
		if (k > 15.0) {
			return hidden();
		}
		vec4 a = band_at(band, k * 0.06);
		float level = gate(a.y);
		vec3 point = vec3(a.x * 7.0, FLOOR + 0.3 + band * 3.2 + level * 3.0 * intensity + k * 0.08, -2.5 - band * 10.0);
		return make(point + v * (0.03 + level * 0.04), mix(band_colour(band), vec3(1.0), 0.4), level * level * (1.0 - k / 16.0) * 0.9 * intensity, 0.0);
	} else if (shape == 2) {
		if (id > 0.5) {
			return hidden();
		}
		return make(vec3(v.y * 0.03, FLOOR + 0.3 + v.x * 3.2, -2.5 - v.x * 10.0), vec3(0.6), 0.04 * intensity, v.y);
	}
	return hidden();
}

vec3 tube_point(float pan01, float delay, float h) {
	float theta = mix(-0.88, 0.88, pan01) * PI;
	float radius = 4.2 - h * 2.0 * intensity;
	return vec3(sin(theta) * radius, 0.8 - cos(theta) * radius, -2.5 - delay * 9.0);
}

Pulse terrain_tunnel(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float delay = id / count * 3.6;
		vec4 f = field_at(v.x, delay);
		float h = energy(f.x);
		vec3 point = tube_point(v.x, delay, h);
		vec3 next = tube_point(v.x + 0.01, delay, energy(field_at(v.x + 0.01, delay).x));
		return make(ribbon(point, next, v.y * 0.025), band_colour(f.y), (0.03 + h * 0.9) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 2) {
		float x = (id + 0.5) / count;
		float delay = v.x * 3.6;
		vec4 f = field_at(x, delay);
		float h = energy(f.x);
		vec3 point = tube_point(x, delay, h);
		vec3 next = tube_point(x, delay + 0.02, terrain_height(x, delay + 0.02));
		return make(ribbon(point, next, v.y * 0.02), band_colour(f.y), (0.015 + h * 0.4) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1500.0) {
			return hidden();
		}
		float delay = fract(c.z - mt * 0.12) * 3.6;
		float h = terrain_height(c.x, delay);
		vec3 point = mix(tube_point(c.x, delay, h), vec3(0.0, 0.8, -2.5 - delay * 9.0), 0.15 + c.w * 0.3);
		return make(point + v * 0.02, vec3(0.9, 0.95, 1.0), (0.03 + h * h * 0.5) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, 0.0);
	}
	return hidden();
}

vec3 neon_colour(float x01, float h) {
	return mix(mix(vec3(0.95, 0.15, 0.85), vec3(0.1, 0.85, 1.0), x01), vec3(1.0, 0.85, 0.5), smoothstep(0.6, 1.0, h) * 0.5);
}

Pulse neon_mirror(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float ceiling = mod(id, 2.0);
		float row = floor(id / 2.0);
		float rows = max(1.0, floor(count / 2.0));
		float delay = row / rows * 3.6;
		float h = terrain_height(v.x, delay);
		float y = ceiling < 0.5 ? FLOOR + h * 2.6 * intensity : 5.6 - h * 2.0 * intensity;
		vec3 point = vec3((v.x * 2.0 - 1.0) * 12.0, y + v.y * 0.025, -2.5 - delay * 9.0);
		return make(point, neon_colour(v.x, h), (0.035 + h * 0.8) * (ceiling < 0.5 ? 1.0 : 0.45) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 2) {
		float x = (id + 0.5) / count;
		float delay = v.x * 3.6;
		float h = terrain_height(x, delay);
		vec3 point = vec3((x * 2.0 - 1.0) * 12.0 + v.y * 0.02, FLOOR + h * 2.6 * intensity, -2.5 - delay * 9.0);
		return make(point, neon_colour(x, h), (0.02 + h * 0.4) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 3) {
		if (id > 0.5) {
			return hidden();
		}
		vec3 point = vec3((v.x * 2.0 - 1.0) * 30.0, FLOOR + 0.02 + v.y * 0.05, -35.0);
		return make(point, vec3(1.0, 0.4, 0.7), (0.15 + bass * 0.5) * intensity, v.y);
	}
	return hidden();
}

Pulse crystal_city(vec3 v, float id, float count, vec4 c) {
	if (shape == 1) {
		float columns = 48.0;
		float rows = max(1.0, floor(count / columns));
		float ix = mod(id, columns);
		float it = floor(id / columns);
		float x01 = ix / (columns - 1.0);
		float delay = it / rows * 3.4;
		vec4 f = field_at(x01, delay);
		float h = energy(f.x);
		if (h < 0.08) {
			return hidden();
		}
		vec3 base = vec3((x01 * 2.0 - 1.0) * 11.0, FLOOR, -2.5 - delay * 9.0);
		float tall = 0.05 + h * 3.6 * intensity;
		vec3 point = base + vec3(v.x * 0.06, (v.y * 0.5 + 0.5) * tall, v.z * 0.06);
		vec3 tint = mix(band_colour(f.y), vec3(1.0), (v.y * 0.5 + 0.5) * h * 0.5);
		return make(point, tint, (0.01 + h * h * 0.2) * (1.0 - smoothstep(2.4, 3.4, delay)) * intensity, 0.0);
	} else if (shape == 2) {
		float delay = (id + 0.5) / count * 3.4;
		vec3 point = vec3((v.x * 2.0 - 1.0) * 11.5, FLOOR + v.y * 0.015, -2.5 - delay * 9.0);
		return make(point, vec3(0.3, 0.35, 0.6), 0.025 * (1.0 - smoothstep(2.4, 3.4, delay)) * intensity, v.y);
	}
	return hidden();
}

void vertex() {
	float id = float(INSTANCE_ID);
	float count = max(1.0, float(instance_count));
	vec4 c = INSTANCE_CUSTOM;
	Pulse p;
	if (stereo_style == 20) {
		p = phosphor_dome(VERTEX, id, count, c);
	} else if (stereo_style == 21) {
		p = polar_scope(VERTEX, id, count, c);
	} else if (stereo_style == 22) {
		p = scope_halo(VERTEX, id, count, c);
	} else if (stereo_style == 23) {
		p = scope_kaleidoscope(VERTEX, id, count, c);
	} else if (stereo_style == 24) {
		p = stereo_helix(VERTEX, id, count, c);
	} else if (stereo_style == 25) {
		p = terrain_canyon(VERTEX, id, count, c);
	} else if (stereo_style == 26) {
		p = pan_ridges(VERTEX, id, count, c);
	} else if (stereo_style == 27) {
		p = terrain_tunnel(VERTEX, id, count, c);
	} else if (stereo_style == 28) {
		p = neon_mirror(VERTEX, id, count, c);
	} else if (stereo_style == 29) {
		p = crystal_city(VERTEX, id, count, c);
	} else {
		p = hidden();
	}
	float k_pulse = max(beat_pulse, transients.x * 0.85);
	float plen_raw = length(p.point);
	if (plen_raw > 0.001) {
		p.point += (p.point / plen_raw) * ((sub * 0.12 + drop_pulse * 0.24 + k_pulse * 0.05) * intensity);
	}
	VERTEX = p.point;
	colour = p.colour;
	edge = p.edge;
	float plen = length(p.point);
	float accent = 1.0 + k_pulse * 0.25 + bar_pulse * 0.12 + drop_pulse * 0.22 + snare * 0.12 + hat * 0.08;
	glow = p.glow * accent * dim * (1.0 - smoothstep(42.0, 60.0, plen)) * smoothstep(0.35, 1.0, plen);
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
