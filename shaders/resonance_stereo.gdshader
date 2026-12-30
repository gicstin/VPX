shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/resonance_stereo_core.gdshaderinc"

Pulse source_stage(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 3) {
		if (id > 0.5) {
			return hidden();
		}
		vec3 point = dir_az((v.x * 2.0 - 1.0) * 1.0) * 9.0 + vec3(0.0, FLOOR, 0.0);
		return make(point + vec3(0.0, v.y * 0.04, 0.0), vec3(0.7, 0.8, 1.0), (0.06 + bass * 0.3) * intensity, v.y);
	}
	float slot = mod(id, 8.0);
	int i = int(slot);
	vec4 s = sources[i];
	if (s.z < 0.01) {
		return hidden();
	}
	float level = gate(s.z);
	vec3 centre = stage_point(s, 1.0, 9.0, -0.6, 3.4);
	vec3 tint = hue(source_info[i].x);
	if (shape == 1) {
		float z = c.z * 2.0 - 1.0;
		float a = c.w * TAU + spin * 0.4;
		float r = sqrt(max(0.0, 1.0 - z * z));
		vec3 d = vec3(r * cos(a), z, r * sin(a));
		float shimmer = gate(band_at(s.y + (c.x - 0.5) * max(0.05, s.w), 0.0).y);
		float radius = (0.12 + level * 0.55 * intensity) * (0.75 + shimmer * 0.4 + source_info[i].z * 0.3);
		return make(centre + d * radius + v * 0.018, mix(tint, vec3(1.0), shimmer * 0.3), (0.12 + level * 0.9 + source_info[i].z * 0.6) * intensity, 0.0);
	} else if (shape == 0) {
		float k = floor(id / 8.0);
		float total = slot_count(count);
		float a = k / total * TAU + spin * 0.25;
		vec3 top = vec3(centre.x * 0.9, 7.0, centre.z * 0.9);
		vec3 bottom = floor_circle(vec3(centre.x, FLOOR, centre.z), 0.5 + level * 0.9, a);
		vec3 point = mix(top, bottom, v.x);
		return make(point + billboard(point, normalize(bottom - top), v.y * 0.03), tint, level * 0.14 * intensity * (0.4 + v.x * 0.6), v.y);
	} else if (shape == 2) {
		float k = floor(id / 8.0);
		float total = slot_count(count);
		float radius = (0.35 + (k + fract(mt * 0.4)) * 0.3) * (1.0 + level * 0.5);
		vec3 point = floor_circle(vec3(centre.x, FLOOR + 0.01, centre.z), radius + v.y * 0.02, v.x * TAU);
		return make(point, tint, level * 0.5 * intensity * (1.0 - (k + fract(mt * 0.4)) / total), v.y);
	}
	return hidden();
}

Pulse vectorscope(vec3 v, float id, float count, vec4 c) {
	vec3 centre = vec3(0.0, 0.5, -7.0);
	float scale = 3.0;
	if (shape == 0) {
		float frame = id;
		if (frame > 23.0) {
			return hidden();
		}
		float zoom = 1.0 + frame * 0.045;
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec2 a = scope_point(frame, v.x) * scale * zoom;
		vec2 b = scope_point(frame, next_u) * scale * zoom;
		vec2 t = normalize((b - a) * step_dir + vec2(0.00001, 0.0));
		vec2 n = vec2(-t.y, t.x);
		vec3 point = centre + vec3(a + n * v.y * 0.02, -frame * 0.05);
		vec3 tint = mix(vec3(0.3, 1.0, 0.55), vec3(0.2, 0.6, 1.0), frame / 23.0);
		return make(point, mix(tint, hue(palette * 2.0), 0.15), 0.85 / (1.0 + frame * 0.5) * intensity, v.y);
	} else if (shape == 1) {
		float frame = floor(id / 256.0);
		if (frame > 5.0) {
			return hidden();
		}
		float along = mod(id, 256.0) / 255.0;
		vec2 a = scope_point(frame, along) * scale * (1.0 + frame * 0.045);
		return make(centre + vec3(a, 0.02) + v * 0.016, vec3(0.7, 1.0, 0.8), (0.25 + treble * 0.4) / (1.0 + frame) * intensity, 0.0);
	} else if (shape == 2) {
		vec3 tint = vec3(0.2, 0.5, 0.3);
		float light = 0.05 * intensity;
		if (id < 0.5) {
			vec3 point = centre + vec3(cos(v.x * TAU), sin(v.x * TAU), 0.0) * (scale + v.y * 0.015);
			return make(point, tint, light, v.y);
		}
		vec2 axis;
		if (id < 1.5) {
			axis = normalize(vec2(-1.0, 1.0));
		} else if (id < 2.5) {
			axis = normalize(vec2(1.0, 1.0));
		} else if (id < 3.5) {
			axis = vec2(0.0, 1.0);
		} else if (id < 4.5) {
			axis = vec2(1.0, 0.0);
		} else {
			return hidden();
		}
		vec2 n = vec2(-axis.y, axis.x);
		vec3 point = centre + vec3(axis * (v.x * 2.0 - 1.0) * scale + n * v.y * 0.012, 0.0);
		return make(point, id < 2.5 ? vec3(0.3, 0.6, 1.0) : tint, light * (id < 2.5 ? 1.6 : 1.0), v.y);
	}
	if (id < 1.5) {
		float side = id < 0.5 ? -1.0 : 1.0;
		float level = shaped(id < 0.5 ? channel_balance.x : channel_balance.y);
		vec3 point = centre + vec3(side * (scale + 0.8) + v.y * 0.08, -scale + v.x * level * scale * 2.0, 0.0);
		return make(point, id < 0.5 ? vec3(0.2, 0.7, 1.0) : vec3(1.0, 0.35, 0.3), 0.6 * intensity, v.y);
	} else if (id < 2.5) {
		vec3 point = centre + vec3(balance * scale + v.y * 0.05, -scale - 0.4 + v.x * 0.4, 0.0);
		return make(point, vec3(1.0, 0.9, 0.5), 0.8 * intensity, v.y);
	}
	return hidden();
}

Pulse lissajous_tunnel(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float frame = id;
		if (frame > 47.0) {
			return hidden();
		}
		float z = -4.0 - frame * 0.62;
		float angle = frame * 0.07 + spin * 0.12;
		mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		float scale = 1.6 + frame * 0.08;
		float step_dir;
		float next_u = scope_next_u(v.x, step_dir);
		vec2 a = turn * scope_point(frame, v.x) * scale;
		vec2 b = turn * scope_point(frame, next_u) * scale;
		vec2 t = normalize((b - a) * step_dir + vec2(0.00001, 0.0));
		vec3 point = vec3(a + vec2(-t.y, t.x) * v.y * 0.025, z) + vec3(0.0, 0.3, 0.0);
		float fade = (1.0 - smoothstep(30.0, 47.0, frame));
		return make(point, hue(frame * 0.02 + palette * 2.0 + 0.5), (0.7 - frame * 0.008) * fade * intensity, v.y);
	} else if (shape == 1) {
		float frame = floor(c.z * 48.0);
		vec2 a = scope_point(frame, c.w) * (1.6 + frame * 0.08);
		float angle = frame * 0.07 + spin * 0.12;
		a = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * a;
		return make(vec3(a, -4.0 - frame * 0.62) + vec3(0.0, 0.3, 0.0) + v * 0.02, vec3(1.0), (0.04 + treble * 0.3) * intensity * (1.0 - smoothstep(20.0, 47.0, frame)), 0.0);
	}
	return hidden();
}

vec3 star(float pan, float band, float radius) {
	return dome(pan * 1.25, -0.08 + band * 0.85) * radius;
}

Pulse constellation(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float k = id;
		if (k > 11.0) {
			return hidden();
		}
		float delay = k * 0.12;
		vec4 a = band_at(v.x, delay);
		vec4 b = band_at(v.x + 0.01, delay);
		vec3 point = star(a.x, v.x, 18.0 - k * 0.3);
		vec3 next = star(b.x, v.x + 0.01, 18.0 - k * 0.3);
		float level = gate(a.y);
		return make(ribbon(point, next, v.y * 0.03), band_colour(v.x), level * level * 0.7 * (1.0 - k / 12.0) * intensity, v.y);
	} else if (shape == 1) {
		if (id < 960.0) {
			float band = mod(id, 48.0) / 47.0;
			float k = floor(id / 48.0);
			vec4 a = band_at(band, k * 0.05);
			float level = gate(a.y);
			return make(star(a.x, band, 18.0) + v * (0.03 + level * 0.08), mix(band_colour(band), vec3(1.0), 0.3), level * level * (1.0 - k / 20.0) * 1.2 * intensity, 0.0);
		}
		vec3 d = sphere_dir(c.z, c.w);
		float tw0 = max(0.0, sin(c.x * 50.0 + mt * 2.0));
		float tw2 = tw0 * tw0;
		float tw4 = tw2 * tw2;
		float twinkle = tw4 * tw4;
		return make(d * 40.0 + v * 0.05, vec3(0.8, 0.85, 1.0), (0.03 + twinkle * treble * 0.4) * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5) {
			return hidden();
		}
		int i = int(id);
		vec4 s = sources[i];
		if (s.z < 0.01) {
			return hidden();
		}
		float level = gate(s.z);
		vec3 point = facing_circle(star(s.x, s.y, 17.5), 0.5 + level * 0.9 + v.y * 0.03, v.x * TAU);
		return make(point, hue(source_info[i].x), level * 0.7 * intensity, v.y);
	}
	return hidden();
}

Pulse terrain(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float delay = id / count * 3.6;
		float z = -2.5 - delay * 9.0;
		vec4 f = field_at(v.x, delay);
		float h = energy(f.x);
		vec3 point = vec3((v.x * 2.0 - 1.0) * 11.0, FLOOR + h * 2.8 * intensity + v.y * 0.025, z);
		float fade = (1.0 - smoothstep(2.6, 3.6, delay));
		return make(point, band_colour(f.y), (0.03 + h * 0.9) * fade * intensity, v.y);
	} else if (shape == 2) {
		float x = (id + 0.5) / count;
		float delay = v.x * 3.6;
		vec4 f = field_at(x, delay);
		float h = energy(f.x);
		vec3 point = vec3((x * 2.0 - 1.0) * 11.0 + v.y * 0.02, FLOOR + h * 2.8 * intensity, -2.5 - delay * 9.0);
		return make(point, band_colour(f.y), (0.015 + h * 0.4) * (1.0 - smoothstep(2.6, 3.6, delay)) * intensity, v.y);
	} else if (shape == 1) {
		if (id > 1500.0) {
			return hidden();
		}
		float delay = c.z * 0.4;
		vec4 f = field_at(c.x, delay);
		float h = energy(f.x);
		float rise = fract(c.w + mt * 0.3);
		vec3 point = vec3((c.x * 2.0 - 1.0) * 11.0, FLOOR + h * 2.8 * intensity + rise * h * 1.5, -2.5 - delay * 9.0);
		return make(point + v * 0.02, mix(band_colour(f.y), vec3(1.0), 0.4), h * h * (1.0 - rise) * 0.8 * intensity, 0.0);
	}
	return hidden();
}

vec3 burst_origin(vec4 b) {
	return dir_az(b.x * 1.2) * 16.0 + vec3(0.0, 2.0 + b.y * 7.0, 0.0);
}

vec3 burst_path(vec3 origin, vec3 direction, float speed, float age) {
	return origin + direction * speed * (1.0 - exp(-age * 1.6)) / 1.6 + vec3(0.0, -0.9 * age * age, 0.0);
}

Pulse fireworks(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	float slot = mod(id, 8.0);
	int i = int(slot);
	vec4 b = source_bursts[i];
	float age = b.z;
	if (age > 3.2 || shape == 2) {
		return hidden();
	}
	vec3 origin = burst_origin(b);
	vec3 tint = hue(source_info[i].x);
	float strength = 0.4 + gate(b.w);
	float life = 1.0 - smoothstep(0.6, 3.0, age);
	if (shape == 1) {
		vec3 d = sphere_dir(c.z, c.w);
		float speed = (3.5 + c.x * 3.0) * (0.6 + strength * 0.6);
		vec3 point = burst_path(origin, d, speed, age);
		vec3 ahead = burst_path(origin, d, speed, age + 0.05);
		vec3 local = v * 0.03;
		local += normalize(ahead - point + vec3(0.00001)) * dot(v, vec3(0.0, 1.0, 0.0)) * 0.12;
		float crackle = age > 1.2 ? step(0.45, hash(id + floor(mt * 20.0))) : 1.0;
		return make(point + local, mix(vec3(1.0), tint, smoothstep(0.0, 0.4, age)), life * crackle * strength * 0.9 * intensity, 0.0);
	} else if (shape == 0) {
		float k = floor(id / 8.0);
		vec3 d = sphere_dir(hash(k * 13.1 + slot), hash(k * 7.7 + slot * 3.0));
		float speed = (4.0 + hash(k * 3.3) * 2.0) * (0.6 + strength * 0.6);
		float tau = v.x * age;
		vec3 point = burst_path(origin, d, speed, tau);
		vec3 next = burst_path(origin, d, speed, tau + 0.02);
		return make(ribbon(point, next, v.y * 0.025), tint, v.x * v.x * life * strength * 0.5 * intensity, v.y);
	}
	if (id > 7.5) {
		return hidden();
	}
	vec3 point = facing_circle(origin, age * 7.0 + v.y * 0.08, v.x * TAU);
	return make(point, mix(tint, vec3(1.0), 0.5), exp(-age * 4.0) * strength * intensity, v.y);
}

Pulse planets(vec3 v, float id, float count, vec4 c) {
	float slot = mod(id, 8.0);
	int i = int(slot);
	vec4 s = sources[i];
	if (s.z < 0.01) {
		return hidden();
	}
	float level = gate(s.z);
	vec3 centre = stage_point(s, 1.1, 10.0, -0.4, 3.6);
	float radius = 0.35 + level * 1.0 * intensity;
	vec3 tint = hue(source_info[i].x);
	float k = floor(id / 8.0);
	if (shape == 0) {
		float total = min(slot_count(count), 10.0);
		if (k >= total) {
			return hidden();
		}
		float lat = ((k + 0.5) / total - 0.5) * PI;
		float wobble = 1.0 + gate(band_at(s.y + ((k + 0.5) / total - 0.5) * max(0.1, s.w) * 2.0, 0.0).y) * 0.15;
		float a = v.x * TAU + spin * 0.3;
		vec3 point = centre + vec3(cos(a) * cos(lat), sin(lat), sin(a) * cos(lat)) * radius * wobble;
		vec3 next = centre + vec3(cos(a + 0.02) * cos(lat), sin(lat), sin(a + 0.02) * cos(lat)) * radius * wobble;
		return make(ribbon(point, next, v.y * 0.02), tint, (0.1 + level * 0.6) * intensity, v.y);
	} else if (shape == 2) {
		if (k > 5.0) {
			return hidden();
		}
		float a = v.x * TAU + spin * 0.1;
		float r = radius * (1.6 + k * 0.2);
		float tilt = 0.45;
		vec3 local = vec3(cos(a) * r, sin(a) * r * sin(tilt), sin(a) * r * cos(tilt));
		vec3 next = vec3(cos(a + 0.02) * r, sin(a + 0.02) * r * sin(tilt), sin(a + 0.02) * r * cos(tilt));
		float ring_level = gate(band_at(s.y + (k / 5.0 - 0.5) * 0.3, 0.0).y);
		return make(ribbon(centre + local, centre + next, v.y * 0.015), mix(tint, vec3(1.0, 0.9, 0.7), 0.4), ring_level * 0.45 * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 320.0) {
			return hidden();
		}
		float r = radius * (2.2 + c.x * 1.6);
		float a = c.w * TAU + spin * 1.2 / (1.0 + c.x);
		float tilt = (c.z - 0.5) * 1.2;
		vec3 local = vec3(cos(a) * r, sin(a) * r * sin(tilt), sin(a) * r * cos(tilt));
		return make(centre + local + v * 0.035, mix(tint, vec3(1.0), 0.5), level * 0.7 * intensity, 0.0);
	}
	return hidden();
}

Pulse aurora(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float u = (id + 0.5) / count;
		float az = (u * 2.0 - 1.0) * 1.4;
		vec4 f = field_at(u, v.x * 0.9);
		float h = energy(f.x);
		float radius = 22.0 + sin(u * 31.0 + mt * 0.35) * 1.4;
		float el = 0.18 + v.x * (0.35 + h * 0.5);
		vec3 point = dome(az + sin(v.x * 3.0 + mt * 0.2 + u * 9.0) * 0.03, el) * radius;
		vec3 across = vec3(cos(az), 0.0, sin(az)) * v.y * 0.22;
		vec3 tint = mix(mix(band_colour(f.y), vec3(0.2, 1.0, 0.5), 0.35), vec3(0.6, 0.2, 1.0), v.x * 0.7);
		float inv_vx = 1.0 - v.x;
		return make(point + across, tint, h * (inv_vx > 1e-6 ? pow(inv_vx, 0.6) : 0.0) * 0.32 * intensity, v.y);
	} else if (shape == 1) {
		float z = c.z * 0.9 + 0.1;
		float a = c.w * TAU;
		float r = sqrt(max(0.0, 1.0 - z * z));
		vec3 d = vec3(r * cos(a), z, r * sin(a));
		float tw0 = max(0.0, sin(c.x * 40.0 + mt * 1.5));
		float tw2 = tw0 * tw0;
		float twinkle = tw2 * tw2 * tw2;
		return make(d * 38.0 + v * 0.05, vec3(0.85, 0.9, 1.0), (0.03 + twinkle * 0.08 + treble * twinkle * 0.2) * intensity, 0.0);
	} else if (shape == 2) {
		float u = (id + 0.5) / count;
		float az = (u * 2.0 - 1.0) * 1.4;
		float h = energy(field_at(u, 0.0).x);
		vec3 point = dir_az(az) * (14.0 + v.x * 8.0) + vec3(0.0, FLOOR, 0.0);
		return make(point + vec3(cos(az), 0.0, sin(az)) * v.y * 0.1, vec3(0.2, 0.8, 0.6), h * 0.08 * (1.0 - v.x) * intensity, v.y);
	}
	return hidden();
}

vec3 pool_point(vec4 s) {
	return dir_az(s.x * 1.1) * 7.0 + vec3(0.0, FLOOR, 0.0);
}

Pulse ripples(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	float slot = mod(id, 8.0);
	int i = int(slot);
	vec4 s = sources[i];
	vec3 centre = pool_point(s);
	vec3 tint = hue(source_info[i].x);
	if (shape == 0) {
		if (source_info[i].w < 0.5 && s.z < 0.01) {
			return hidden();
		}
		float total = slot_count(count);
		float k = floor(id / 8.0);
		float phase = (k + fract(mt * 0.45)) / total;
		float r = phase * 9.0;
		float amplitude = energy(field_at(s.x * 0.5 + 0.5, phase * 3.0).x);
		vec3 point = floor_circle(centre, r + v.y * (0.02 + amplitude * 0.04), v.x * TAU);
		point.y += sin(v.x * TAU * 8.0 + mt) * amplitude * 0.05;
		return make(point, mix(tint, band_colour(s.y), 0.3), amplitude * (1.0 - phase) * smoothstep(0.0, 0.08, phase) * 0.8 * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 480.0) {
			return hidden();
		}
		vec4 b = source_bursts[i];
		float age = b.z;
		if (age > 1.6) {
			return hidden();
		}
		vec3 origin = pool_point(b);
		float a = c.w * TAU;
		float up = 2.5 + c.x * 2.5;
		float outward = 0.6 + c.z * 1.4;
		vec3 point = origin + vec3(cos(a) * outward * age, up * age - 4.9 * age * age, sin(a) * outward * age);
		return make(point + v * 0.025, mix(tint, vec3(1.0), 0.5), step(FLOOR, point.y) * (1.0 - age / 1.6) * gate(b.w) * 0.9 * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5 || s.z < 0.01) {
			return hidden();
		}
		float level = gate(s.z);
		vec3 point = centre + vec3(0.0, v.x * (0.3 + level * 3.2), 0.0);
		return make(point + billboard(point, vec3(0.0, 1.0, 0.0), v.y * 0.05), tint, level * 0.8 * intensity * (1.0 - v.x * 0.7), v.y);
	}
	return hidden();
}

Pulse harp(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float u = (id + 0.5) / count;
		float az = (u * 2.0 - 1.0) * 1.2;
		vec4 f = field_at(u, 0.0);
		float a = energy(f.x);
		float mode = 1.0 + floor(f.y * 5.0);
		vec3 base = dir_az(az) * 6.0;
		vec3 tangent = vec3(cos(az), 0.0, sin(az));
		float swing = sin(v.x * PI * mode) * sin(mt * (9.0 + f.y * 30.0) + u * 20.0) * a * 0.35 * intensity;
		vec3 point = base + vec3(0.0, mix(FLOOR, 4.4, v.x), 0.0) + tangent * swing;
		return make(point + tangent * v.y * (0.012 + a * 0.02), band_colour(f.y), (0.03 + a * 1.0) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 2000.0) {
			return hidden();
		}
		vec4 f = field_at(c.x, 0.0);
		float a = energy(f.x);
		float mode = 1.0 + floor(f.y * 5.0);
		float az = (c.x * 2.0 - 1.0) * 1.2;
		float n0 = abs(sin(c.z * PI * mode));
		float n2 = n0 * n0;
		float node = n2 * n2 * n2;
		vec3 point = dir_az(az) * 5.9 + vec3(0.0, mix(FLOOR, 4.4, c.z), 0.0) + (vec3(cos(az), 0.0, sin(az)) * (c.w - 0.5) * a * 0.6);
		return make(point + v * 0.015, mix(band_colour(f.y), vec3(1.0), 0.5), a * a * node * 0.6 * intensity, 0.0);
	} else if (shape == 2) {
		if (id > 1.5) {
			return hidden();
		}
		float az = (v.x * 2.0 - 1.0) * 1.25;
		vec3 point = dir_az(az) * 6.0 + vec3(0.0, id < 0.5 ? FLOOR : 4.4, 0.0);
		return make(point + vec3(0.0, v.y * 0.05, 0.0), vec3(0.9, 0.75, 0.5), (0.06 + bass * 0.25) * intensity, v.y);
	}
	return hidden();
}

vec3 radar_point(float pan, float band) {
	return dir_az(pan * 1.0) * (1.5 + band * 8.5) + vec3(0.0, FLOOR + 0.25, 0.0);
}

float sweep_glow(vec3 point) {
	float az = atan(point.x, -point.z);
	float behind = mod(spin * 1.2 - az, TAU);
	return exp(-behind * 1.1);
}

Pulse radar(vec3 v, float id, float count, vec4 c) {
	vec3 green = vec3(0.25, 1.0, 0.45);
	float y = FLOOR + 0.25;
	if (shape == 0) {
		if (id < 4.5) {
			vec3 point = floor_circle(vec3(0.0, y, 0.0), (id + 1.0) * 2.0 + v.y * 0.02, v.x * TAU);
			return make(point, green, 0.05 * intensity, v.y);
		} else if (id < 16.5) {
			float az = (id - 5.0) / 12.0 * TAU;
			vec3 point = dir_az(az) * v.x * 10.0 + vec3(0.0, y, 0.0) + vec3(cos(az), 0.0, sin(az)) * v.y * 0.015;
			return make(point, green, 0.035 * intensity, v.y);
		} else if (id < 28.5) {
			float j = id - 17.0;
			float az = spin * 1.2 - j * 0.035;
			vec3 point = dir_az(az) * v.x * 10.0 + vec3(0.0, y, 0.0) + vec3(cos(az), 0.0, sin(az)) * v.y * 0.03;
			return make(point, green, (j < 0.5 ? 0.9 : 0.25 * exp(-j * 0.3)) * intensity * smoothstep(0.0, 0.1, v.x), v.y);
		}
		return hidden();
	} else if (shape == 1) {
		float band = mod(id, 48.0) / 47.0;
		float k = floor(id / 48.0);
		if (k > 11.0) {
			return hidden();
		}
		vec4 a = band_at(band, k * 0.08);
		vec3 point = radar_point(a.x, band);
		float level = gate(a.y);
		return make(point + v * (0.04 + level * 0.06), mix(green, band_colour(band), 0.45), level * level * (0.25 + sweep_glow(point)) * (1.0 - k / 12.0) * 1.1 * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5) {
			return hidden();
		}
		int i = int(id);
		vec4 s = sources[i];
		if (s.z < 0.01) {
			return hidden();
		}
		float level = gate(s.z);
		vec3 point = floor_circle(radar_point(s.x, s.y), 0.35 + level * 0.6 + v.y * 0.03, v.x * TAU);
		return make(point, hue(source_info[i].x), level * 0.8 * intensity, v.y);
	}
	return hidden();
}

float analyzer_angle(float u, out float rear) {
	rear = step(0.5, u);
	float pan = fract(u * 2.0) * 2.0 - 1.0;
	return rear < 0.5 ? pan * 1.5 : (pan < 0.0 ? -1.0 : 1.0) * (PI - abs(pan) * 1.5);
}

Pulse analyzer(vec3 v, float id, float count, vec4 c) {
	float u = (id + 0.5) / count;
	float rear;
	float az = analyzer_angle(u, rear);
	float pan01 = fract(u * 2.0);
	vec4 f = field_at(pan01, 0.0);
	float h = energy(f.x);
	vec3 base = dir_az(az) * 5.5;
	vec3 tangent = vec3(cos(az), 0.0, sin(az));
	float strength = rear > 0.5 ? 0.45 : 1.0;
	if (shape == 0) {
		vec3 point = base + vec3(0.0, FLOOR + v.x * (0.08 + h * 4.0 * intensity), 0.0) + tangent * v.y * 0.07;
		vec3 tint = mix(band_colour(f.y), vec3(1.0), smoothstep(0.7, 1.0, v.x) * h * 0.5);
		return make(point, tint, (0.04 + h * 0.9) * strength * intensity, v.y);
	} else if (shape == 2) {
		vec3 point = base + vec3(0.0, FLOOR - v.x * h * 1.5, 0.0) + tangent * v.y * 0.07;
		return make(point, band_colour(f.y), h * 0.12 * (1.0 - v.x) * strength * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1200.0) {
			return hidden();
		}
		float uu = c.x;
		float az2 = analyzer_angle(uu, rear);
		float peak = 0.0;
		for (int k = 0; k < 6; k++) {
			peak = max(peak, energy(field_at(fract(uu * 2.0), float(k) * 0.1).x));
		}
		vec3 point = dir_az(az2) * 5.5 + vec3(0.0, FLOOR + 0.12 + peak * 4.0 * intensity + c.z * 0.05, 0.0);
		return make(point + v * 0.025, vec3(1.0, 0.95, 0.85), peak * 0.35 * (rear > 0.5 ? 0.45 : 1.0) * intensity, 0.0);
	}
	return hidden();
}

vec3 comet_point(vec4 t, float delay) {
	return dir_az(t.x * 1.1) * (12.0 - delay * 5.5) + vec3(0.0, mix(-0.4, 4.0, t.y) - delay * 0.4, 0.0);
}

Pulse comets(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	float slot = mod(id, 8.0);
	if (shape == 0) {
		float k = floor(id / 8.0);
		if (k > 3.0) {
			return hidden();
		}
		float delay = v.x * 1.35;
		vec4 t = trail(slot, delay);
		vec4 n = trail(slot, delay + 0.03);
		float twist = v.x * 9.0 + mt * 2.0 + k * PI * 0.5;
		vec3 offset = vec3(cos(twist), sin(twist), 0.0) * v.x * k * 0.06;
		vec3 point = comet_point(t, delay) + offset;
		vec3 next = comet_point(n, delay + 0.03) + offset;
		float level = gate(t.z);
		float inv_vx = 1.0 - v.x;
		return make(ribbon(point, next, v.y * (0.04 + level * 0.1) * (1.0 - v.x * 0.6)), hue(t.w), level * (inv_vx > 0.0001 ? pow(inv_vx, 1.3) : 0.0) * (k < 0.5 ? 1.2 : 0.45) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 2400.0) {
			return hidden();
		}
		float delay = c.z * 1.35;
		vec4 t = trail(slot, delay);
		vec3 point = comet_point(t, delay) + sphere_dir(c.x, c.w) * delay * 0.7;
		return make(point + v * 0.02, mix(hue(t.w), vec3(1.0), 0.4), gate(t.z) * (1.0 - c.z) * 0.45 * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5) {
			return hidden();
		}
		vec4 t = trail(slot, 0.0);
		float level = gate(t.z);
		vec3 point = facing_circle(comet_point(t, 0.0), 0.2 + level * 0.5 + v.y * 0.03, v.x * TAU);
		return make(point, mix(hue(t.w), vec3(1.0), 0.5), level * 0.8 * intensity, v.y);
	}
	return hidden();
}

vec3 petal_point(float theta, float along, float len, float edge_side) {
	float phi = theta + sin(along * PI) * 0.13 * edge_side;
	float r = along * len;
	return vec3(sin(phi) * r, cos(phi) * r, along * len * 0.25) + vec3(0.0, 0.6, -5.5);
}

float petal_length(float theta) {
	float band = 0.5 + 0.5 * cos(theta);
	vec4 b = band_at(band, 0.0);
	float side = sin(theta) < 0.0 ? -1.0 : 1.0;
	float lean = clamp(1.0 + b.x * side * 1.3, 0.12, 1.8);
	return 0.4 + gate(b.y) * 3.0 * lean * intensity;
}

Pulse bloom(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float petal = floor(id / 2.0);
		float petals = max(1.0, floor(count / 2.0));
		float edge_side = mod(id, 2.0) * 2.0 - 1.0;
		float theta = (petal + 0.5) / petals * TAU;
		float len = petal_length(theta);
		vec3 point = petal_point(theta, v.x, len, edge_side);
		vec3 next = petal_point(theta, v.x + 0.01, len, edge_side);
		float band = 0.5 + 0.5 * cos(theta);
		float level = clamp((len - 0.4) / (3.0 * intensity + 0.001), 0.0, 1.5);
		vec3 tint = mix(band_colour(band), sin(theta) < 0.0 ? vec3(0.2, 0.6, 1.0) : vec3(1.0, 0.3, 0.5), 0.35);
		return make(ribbon(point, next, v.y * 0.022), tint, (0.05 + level * 0.9) * smoothstep(0.0, 0.1, v.x) * intensity, v.y);
	} else if (shape == 2) {
		float theta = hash(id * 1.7) * TAU;
		float len = 0.25 + bass * 0.9 + kick() * 0.3;
		vec3 point = petal_point(theta, v.x, len, 0.0);
		vec3 next = petal_point(theta, v.x + 0.02, len, 0.0);
		return make(ribbon(point, next, v.y * 0.015), vec3(1.0, 0.85, 0.5), (0.1 + bass * 0.4) * smoothstep(0.6, 1.0, v.x) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1600.0) {
			return hidden();
		}
		float age = fract(c.z + mt * 0.12);
		vec4 b = band_at(c.y, 0.0);
		vec3 dv = sphere_dir(c.x, c.w) + vec3(b.x * 1.6, 0.0, 0.0);
		float dv_len = length(dv);
		vec3 d = dv_len > 1e-4 ? dv / dv_len : vec3(0.0, 0.0, -1.0);
		vec3 point = vec3(0.0, 0.6, -5.5) + d * age * 5.0;
		return make(point + v * 0.02, band_colour(c.y), gate(b.y) * (1.0 - age) * 0.5 * intensity, 0.0);
	}
	return hidden();
}

vec3 width_ring(float theta, float progress, float spread) {
	float z = mix(-40.0, 3.0, progress);
	return vec3(sin(theta) * spread, 0.4 - cos(theta) * 2.6, z);
}

Pulse width_tunnel(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		float progress = fract((id + 0.5) / count + travel * 0.04);
		float delay = progress * 3.4;
		float w = field_at(0.5, delay).w;
		float spread = 2.2 + w * 6.0 * intensity;
		float theta = v.x * TAU;
		vec4 f = field_at(sin(theta) * 0.5 + 0.5, delay);
		float e = energy(f.x);
		vec3 point = width_ring(theta, progress, spread);
		vec3 next = width_ring(theta + 0.02, progress, spread);
		float fade = smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.82, 0.94, progress));
		return make(ribbon(point, next, v.y * (0.02 + e * 0.05)), band_colour(f.y), (0.03 + e * 1.1) * fade * intensity, v.y);
	} else if (shape == 2) {
		if (id > 1.5) {
			return hidden();
		}
		float side = id < 0.5 ? -1.0 : 1.0;
		float progress = mix(0.05, 0.85, v.x);
		float w = field_at(0.5, progress * 3.4).w;
		vec3 point = width_ring(side * PI * 0.5, progress, 2.2 + w * 6.0 * intensity);
		return make(point + vec3(0.0, v.y * 0.04, 0.0), vec3(1.0, 0.95, 0.8), (0.1 + w * 0.6) * intensity * smoothstep(0.05, 0.2, progress) * (1.0 - smoothstep(0.7, 0.85, progress)), v.y);
	} else if (shape == 1) {
		if (id >= 2500.0) {
			return hidden();
		}
		float progress = fract(c.z + travel * 0.09);
		float theta = c.w * TAU;
		float w = field_at(0.5, progress * 3.4).w;
		float e = energy(field_at(sin(theta) * 0.5 + 0.5, progress * 3.4).x);
		vec3 point = width_ring(theta, progress, (2.2 + w * 6.0 * intensity) * (0.6 + c.x * 0.5));
		return make(point + v * 0.02, vec3(0.9, 0.9, 1.0), e * 0.4 * smoothstep(0.0, 0.2, progress) * (1.0 - smoothstep(0.8, 0.9, progress)) * intensity, 0.0);
	}
	return hidden();
}

vec3 choir_point(vec4 t) {
	return dir_az(t.x * 2.2) * 6.0;
}

Pulse choir(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	float slot = mod(id, 8.0);
	if (shape == 0) {
		float total = slot_count(count);
		float k = floor(id / 8.0);
		float delay = k / total * 1.3;
		vec4 t = trail(slot, delay);
		float level = gate(t.z);
		if (level < 0.005) {
			return hidden();
		}
		vec3 centre = choir_point(t) + vec3(0.0, FLOOR + k / total * 4.4, 0.0);
		float radius = 0.15 + level * 0.65 * (1.0 - k / total * 0.5) + sin(v.x * TAU * 3.0 + mt * 2.0) * 0.025;
		vec3 point = floor_circle(centre, radius + v.y * 0.02, v.x * TAU);
		return make(point, hue(t.w), level * 0.75 * (1.0 - k / total) * intensity, v.y);
	} else if (shape == 1) {
		if (id >= 1600.0) {
			return hidden();
		}
		float rise = fract(c.z + mt * 0.3);
		vec4 t = trail(slot, rise * 1.3);
		float level = gate(t.z);
		vec3 point = choir_point(t) + vec3(cos(c.w * TAU), 0.0, sin(c.w * TAU)) * c.x * (0.15 + level * 0.5) + vec3(0.0, FLOOR + rise * 4.4, 0.0);
		return make(point + v * 0.018, mix(hue(t.w), vec3(1.0), 0.5), level * (1.0 - rise) * 0.6 * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5) {
			return hidden();
		}
		vec4 t = trail(slot, 0.0);
		float level = gate(t.z);
		vec3 point = floor_circle(choir_point(t) + vec3(0.0, FLOOR + 0.01, 0.0), 0.7 + level * 0.8 + v.y * 0.03, v.x * TAU);
		return make(point, hue(t.w), level * 0.6 * intensity, v.y);
	}
	return hidden();
}

Pulse point_cloud(vec3 v, float id, float count, vec4 c) {
	if (shape == 1) {
		float band = floor(c.y * 48.0) / 47.0;
		float delay = c.z * 3.2;
		vec4 a = band_at(band, delay);
		float level = gate(a.y);
		vec3 jitter = (vec3(c.x, c.w, hash(id)) - 0.5) * 0.25;
		vec3 point = vec3(a.x * 9.0, -1.2 + band * 5.2, -3.0 - delay * 8.0) + jitter;
		return make(point + v * (0.02 + level * 0.03), band_colour(band), level * level * 0.9 * (1.0 - smoothstep(2.4, 3.2, delay)) * intensity, 0.0);
	} else if (shape == 0) {
		if (id > 2.5) {
			return hidden();
		}
		float x = (id - 1.0) * 9.0;
		vec3 point = vec3(x + v.y * 0.03, FLOOR, -3.0 - v.x * 26.0);
		return make(point, id < 0.5 ? vec3(0.2, 0.6, 1.0) : (id < 1.5 ? vec3(0.8, 0.8, 0.8) : vec3(1.0, 0.35, 0.3)), 0.07 * intensity * (1.0 - v.x), v.y);
	}
	return hidden();
}

const vec3 STAR_LEFT = vec3(-4.2, 0.6, -8.0);
const vec3 STAR_RIGHT = vec3(4.2, 0.6, -8.0);

float star_level(float side) {
	float level = shaped(max(channel_balance.x, channel_balance.y));
	return level * clamp(1.0 + balance * (side < 0.5 ? -1.6 : 1.6), 0.1, 1.9);
}

Pulse binary(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 1) {
		if (id < 1440.0) {
			float band = mod(id, 48.0) / 47.0;
			float k = floor(id / 48.0);
			vec4 a = band_at(band, k * 0.04);
			float t = a.x * 0.5 + 0.5;
			float swirl = c.w * TAU + mt * 2.0;
			vec3 point = mix(STAR_LEFT, STAR_RIGHT, t) + vec3(0.0, sin(t * PI) * (band - 0.5) * 3.0, 0.0) + vec3(0.0, cos(swirl), sin(swirl)) * 0.2;
			float level = gate(a.y);
			return make(point + v * 0.03, band_colour(band), level * level * (1.0 - k / 30.0) * 1.1 * intensity, 0.0);
		}
		float side = mod(id, 2.0);
		float level = star_level(side);
		vec3 centre = side < 0.5 ? STAR_LEFT : STAR_RIGHT;
		float r = 0.3 + c.x * c.x * 4.5 * (0.4 + level);
		float a = c.w * TAU + spin * 2.0 / (r + 0.5) * (side < 0.5 ? 1.0 : -1.0);
		float tilt = 0.5;
		vec3 local = vec3(cos(a) * r, sin(a) * r * sin(tilt) + (c.z - 0.5) * 0.2, sin(a) * r * cos(tilt));
		return make(centre + local + v * 0.02, side < 0.5 ? vec3(0.3, 0.6, 1.0) : vec3(1.0, 0.4, 0.3), (0.08 + level * 0.9) * (1.0 - r / 5.5) * intensity, 0.0);
	} else if (shape == 0) {
		float side = mod(id, 2.0);
		float k = floor(id / 2.0);
		if (k > 9.0) {
			return hidden();
		}
		float level = star_level(side);
		vec3 centre = side < 0.5 ? STAR_LEFT : STAR_RIGHT;
		float r = (0.5 + k * 0.4) * (1.0 + level * 0.4);
		float a = v.x * TAU;
		float tilt = 0.5;
		vec3 point = centre + vec3(cos(a) * r, sin(a) * r * sin(tilt), sin(a) * r * cos(tilt));
		vec3 next = centre + vec3(cos(a + 0.02) * r, sin(a + 0.02) * r * sin(tilt), sin(a + 0.02) * r * cos(tilt));
		return make(ribbon(point, next, v.y * 0.02), side < 0.5 ? vec3(0.3, 0.6, 1.0) : vec3(1.0, 0.4, 0.3), level * 0.3 * (1.0 - k / 10.0) * intensity, v.y);
	} else if (shape == 3) {
		if (id > 1.5) {
			return hidden();
		}
		float level = star_level(id);
		vec3 point = facing_circle(id < 0.5 ? STAR_LEFT : STAR_RIGHT, 0.25 + level * 0.5 + v.y * 0.05, v.x * TAU);
		return make(point, vec3(1.0, 0.95, 0.9), (0.2 + level * 1.0) * intensity, v.y);
	}
	return hidden();
}

vec3 tesla_target(vec4 s) {
	return vec3(s.x * 6.0, mix(-1.2, 3.0, s.y), -10.0);
}

Pulse tesla(vec3 v, float id, float count, vec4 c) {
	float mt = clock * motion;
	if (shape == 0) {
		float slot = mod(id, 8.0);
		float side = mod(floor(id / 8.0), 2.0);
		float k = floor(id / 16.0);
		if (k > 2.0) {
			return hidden();
		}
		int i = int(slot);
		vec4 s = sources[i];
		if (s.z < 0.01) {
			return hidden();
		}
		vec3 start = vec3(side < 0.5 ? -6.5 : 6.5, 4.3, -10.0);
		vec3 end = tesla_target(s);
		float strength = side < 0.5 ? 0.5 - s.x * 0.5 : 0.5 + s.x * 0.5;
		float seed = slot * 17.0 + side * 5.0 + k * 3.0 + floor(mt * 16.0);
		float segment = v.x * 20.0;
		float jag_a = hash(floor(segment) + seed) - 0.5;
		float jag_b = hash(floor(segment) + 1.0 + seed) - 0.5;
		float jag_c = hash(floor(segment) + seed + 50.0) - 0.5;
		float jag_d = hash(floor(segment) + 51.0 + seed) - 0.5;
		float envelope = sin(v.x * PI) * (0.7 + k * 0.4);
		vec3 offset = vec3(0.0, mix(jag_a, jag_b, fract(segment)), mix(jag_c, jag_d, fract(segment))) * envelope;
		vec3 point = mix(start, end, v.x) + offset;
		float level = gate(s.z);
		float flicker = 0.4 + 0.6 * step(0.3, hash(floor(mt * 24.0) + slot + side * 9.0));
		vec3 tint = mix(vec3(0.6, 0.75, 1.0), hue(source_info[i].x), 0.35);
		return make(point + billboard(point, normalize(end - start), v.y * 0.035), tint, level * strength * flicker * (k < 0.5 ? 1.4 : 0.5) * (1.0 + source_info[i].z) * intensity, v.y);
	} else if (shape == 2) {
		float side = mod(id, 2.0);
		float k = floor(id / 2.0);
		if (k > 22.0) {
			return hidden();
		}
		float level = star_level(side);
		vec3 centre = vec3(side < 0.5 ? -6.5 : 6.5, FLOOR + k * 0.25, -10.0);
		float r = k > 21.5 ? 0.7 : 0.35;
		return make(floor_circle(centre, r + v.y * 0.02, v.x * TAU), vec3(0.6, 0.7, 1.0), (0.04 + level * 0.3) * intensity, v.y);
	} else if (shape == 1) {
		float slot = mod(id, 8.0);
		int i = int(slot);
		vec4 s = sources[i];
		if (id >= 960.0 || s.z < 0.01) {
			return hidden();
		}
		float level = gate(s.z);
		float jitter = hash(id + floor(mt * 20.0));
		vec3 point = tesla_target(s) + sphere_dir(c.z, c.w) * (0.1 + jitter * 0.4) * (0.5 + level);
		return make(point + v * 0.02, vec3(0.8, 0.9, 1.0), level * step(0.5, jitter) * 0.6 * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 7.5) {
			return hidden();
		}
		int i = int(id);
		vec4 s = sources[i];
		if (s.z < 0.01) {
			return hidden();
		}
		float level = gate(s.z);
		return make(facing_circle(tesla_target(s), 0.15 + level * 0.4 + v.y * 0.03, v.x * TAU), hue(source_info[i].x), level * 0.8 * intensity, v.y);
	}
	return hidden();
}

vec3 pivot(float band) {
	return vec3((band * 2.0 - 1.0) * 7.0, 4.6, -8.0 - sin(band * PI) * 1.5);
}

vec3 bob(float band, float pan) {
	float angle = pan * 1.15;
	return pivot(band) + vec3(sin(angle), -cos(angle), 0.0) * 5.0;
}

Pulse pendulums(vec3 v, float id, float count, vec4 c) {
	if (shape == 0) {
		if (id < 47.5) {
			float band = id / 47.0;
			vec4 a = band_at(band, 0.0);
			float level = gate(a.y);
			vec3 top = pivot(band);
			vec3 bottom = bob(band, a.x);
			vec3 point = mix(top, bottom, v.x);
			return make(point + billboard(point, normalize(bottom - top), v.y * 0.012), band_colour(band), (0.04 + level * 0.25) * intensity, v.y);
		} else if (id < 95.5) {
			float band = (id - 48.0) / 47.0;
			float delay = v.x * 1.0;
			vec4 a = band_at(band, delay);
			vec4 b = band_at(band, delay + 0.02);
			float level = gate(a.y);
			return make(ribbon(bob(band, a.x), bob(band, b.x), v.y * 0.03), band_colour(band), level * (1.0 - v.x) * 0.45 * intensity, v.y);
		}
		return hidden();
	} else if (shape == 1) {
		if (id >= 960.0) {
			return hidden();
		}
		float band = mod(id, 48.0) / 47.0;
		vec4 a = band_at(band, 0.0);
		float level = gate(a.y);
		vec3 point = bob(band, a.x) + sphere_dir(c.z, c.w) * (0.06 + level * 0.22) * sqrt(c.x);
		return make(point + v * (0.025 + level * 0.03), mix(band_colour(band), vec3(1.0), 0.3), (0.1 + level * 1.4) * intensity, 0.0);
	} else if (shape == 3) {
		if (id > 0.5) {
			return hidden();
		}
		vec3 point = pivot(v.x);
		return make(point + vec3(0.0, v.y * 0.05, 0.0), vec3(0.8, 0.8, 0.9), (0.08 + bass * 0.2) * intensity, v.y);
	}
	return hidden();
}

void vertex() {
	float id = float(INSTANCE_ID);
	float count = max(1.0, float(instance_count));
	vec4 c = INSTANCE_CUSTOM;
	Pulse p;
	if (stereo_style == 0) {
		p = source_stage(VERTEX, id, count, c);
	} else if (stereo_style == 1) {
		p = vectorscope(VERTEX, id, count, c);
	} else if (stereo_style == 2) {
		p = lissajous_tunnel(VERTEX, id, count, c);
	} else if (stereo_style == 3) {
		p = constellation(VERTEX, id, count, c);
	} else if (stereo_style == 4) {
		p = terrain(VERTEX, id, count, c);
	} else if (stereo_style == 5) {
		p = fireworks(VERTEX, id, count, c);
	} else if (stereo_style == 6) {
		p = planets(VERTEX, id, count, c);
	} else if (stereo_style == 7) {
		p = aurora(VERTEX, id, count, c);
	} else if (stereo_style == 8) {
		p = ripples(VERTEX, id, count, c);
	} else if (stereo_style == 9) {
		p = harp(VERTEX, id, count, c);
	} else if (stereo_style == 10) {
		p = radar(VERTEX, id, count, c);
	} else if (stereo_style == 11) {
		p = analyzer(VERTEX, id, count, c);
	} else if (stereo_style == 12) {
		p = comets(VERTEX, id, count, c);
	} else if (stereo_style == 13) {
		p = bloom(VERTEX, id, count, c);
	} else if (stereo_style == 14) {
		p = width_tunnel(VERTEX, id, count, c);
	} else if (stereo_style == 15) {
		p = choir(VERTEX, id, count, c);
	} else if (stereo_style == 16) {
		p = point_cloud(VERTEX, id, count, c);
	} else if (stereo_style == 17) {
		p = binary(VERTEX, id, count, c);
	} else if (stereo_style == 18) {
		p = tesla(VERTEX, id, count, c);
	} else if (stereo_style == 19) {
		p = pendulums(VERTEX, id, count, c);
	} else {
		p = hidden();
	}
	float k_pulse = max(beat_pulse, transients.x * 0.85);
	float plen_raw = length(p.point);
	if (plen_raw > 0.001) {
		p.point += (p.point / plen_raw) * ((sub * 0.14 + drop_pulse * 0.28 + k_pulse * 0.06) * intensity);
	}
	VERTEX = p.point;
	colour = p.colour;
	edge = p.edge;
	float plen = length(p.point);
	float accent = 1.0 + k_pulse * 0.28 + bar_pulse * 0.12 + drop_pulse * 0.25 + snare * 0.14 + hat * 0.08;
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
