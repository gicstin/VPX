shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/resonance_world.gdshaderinc"

const float RADIUS = 60.0;

uniform int world_src_count = 0;
uniform vec4 world_src_geo[8];
uniform vec4 world_src_col[8];
uniform float world_src_pool[8];

varying vec3 ground_point;
varying float ridge_light;
varying float grid_sound;
varying flat vec4 ground_const;
varying flat vec3 v_base;
varying flat vec3 v_out_mul;

float ridges(float a, float r) {
	float n = sin(a * 5.0 + 1.3) * 0.5 + sin(a * 11.0 + r * 0.05) * 0.3 + sin(a * 23.0 - 0.7) * 0.2;
	return n * 0.5 + 0.5;
}

void vertex() {
	float a = VERTEX.x * TAU;
	float v = VERTEX.y;
	float r = RADIUS * v * v;
	vec2 dir = vec2(sin(a), -cos(a));
	float far = smoothstep(16.0, 46.0, r);
	float sound = sound_at(a, clamp((r - 16.0) * 0.03, 0.0, 1.5));
	grid_sound = sound_at(a, r * 0.015);
	float h = 0.0;
	if (world_style == 0) {
		float shape_n = ridges(a, r);
		h = far * (2.5 + shape_n * 7.0 + sound * (5.0 + section_energy * 6.0) + sub * 1.8 + build * 2.0);
	} else if (world_style == 1) {
		h = -smoothstep(0.0, 9.0, r) * 0.15 + far * 0.5;
	} else {
		float dune = sin(dir.x * r * 0.22 + clock * motion * 0.02) * cos(dir.y * r * 0.19) * 0.6;
		h = dune * smoothstep(5.0, 18.0, r) + far * (sound * 3.0 + sub * 1.1 + ridges(a, r) * 3.5);
	}
	ridge_light = far * sound;
	VERTEX = vec3(dir.x * r, ground_level + h, dir.y * r);
	ground_point = VERTEX;
	float shock_env = exp(-drop_age * 0.7) * smoothstep(0.0, 0.25, drop_age) * 0.6;
	float el = energy_level();
	ground_const = vec4(el, shock_env, 1.0 / (0.8 + drop_age * 1.2), 1.0 / (0.9 - build * 0.6));
	v_base = mix(colour_a, colour_c, 0.25) * (world_style == 2 ? 0.010 : 0.006);
	v_out_mul = vec3(el * intensity * 1.3 * dim, 0.55 + min(bass, 1.0) * 0.9, (0.6 + harmonic * 0.5 + build * 0.6));
}

float line(float coordinate, float spacing, float width) {
	float d = abs(fract(coordinate / spacing + 0.5) - 0.5) * spacing;
	float aa = max(fwidth(coordinate), 0.0001);
	return 1.0 - smoothstep(width, width + aa * 1.5, d);
}

void fragment() {
	vec2 p = ground_point.xz;
	float r = length(p);
	float a = dot(p, p) > 1e-8 ? atan(p.x, -p.y) : 0.0;
	float fade = exp2(-r * (world_style == 2 ? (1.442695 / 22.0) : (1.442695 / 34.0)));
	float grid_strength = (world_style == 1 ? 0.07 : (world_style == 2 ? 0.018 : 0.055)) * mix(0.35, 1.0, smoothstep(2.0, 12.0, r));
	float rings = line(r, world_style == 1 ? 1.5 : 2.0, 0.025);
	float half_spokes = world_style == 1 ? 16.0 : 12.0;
	float spoke_dist = abs(sin(a * half_spokes)) * (r / half_spokes);
	float spoke_aa = max(fwidth(spoke_dist), 0.0001);
	float spokes = (1.0 - smoothstep(0.02, 0.02 + spoke_aa * 1.5, spoke_dist)) * smoothstep(1.0, 3.0, r);
	float grid = max(rings, spokes) * grid_strength * v_out_mul.z * mix(0.45, 1.35, grid_sound);
	vec3 glow = palette3(a * (1.0 / TAU) + 0.5) * grid;
	for (int i = 0; i < world_src_count; i++) {
		vec4 g = world_src_geo[i];
		vec2 dp = p - g.xy;
		float d_sq = dot(dp, dp);
		float wave = 0.0;
		if (g.w > 0.001) {
			float lo_r = max(g.z - 1.5, 0.0);
			float hi_r = g.z + 1.5;
			if (d_sq >= lo_r * lo_r && d_sq <= hi_r * hi_r) {
				float d = sqrt(d_sq);
				float w_arg = (d - g.z) * (1.0 / 0.45);
				wave = exp2(-(w_arg * w_arg) * 1.442695) * g.w;
			}
		}
		float sp = world_src_pool[i];
		float pool = (sp > 0.001 && d_sq < 42.0) ? exp2(-d_sq * 0.259685) * sp : 0.0;
		glow += world_src_col[i].rgb * (wave + pool);
	}
	if (ground_const.y > 0.0001) {
		float shock_radius = 3.0 + drop_age * 16.0;
		float s_arg = (r - shock_radius) * ground_const.z;
		float s2 = s_arg * s_arg;
		if (s2 < 10.0) {
			glow += colour_c * (exp2(-s2 * 1.442695) * ground_const.y);
		}
	}
	if (build > 0.0001) {
		float c_arg = wrap_angle(a) * ground_const.w;
		glow += colour_b * (exp2(-(c_arg * c_arg) * 1.442695) * build * smoothstep(4.0, 30.0, r) * 0.18);
	}
	if (ridge_light > 0.0001) {
		glow += colour_b * (ridge_light * 0.12 * (0.5 + harmonic));
	}
	if (percussive > 0.0001 || beat_pulse > 0.0001) {
		glow += colour_a * ((percussive * 0.08 + beat_pulse * 0.06 + bar_pulse * 0.04) * smoothstep(3.0, 8.0, r) * exp2(-r * 0.115416));
	}
	ALBEDO = (v_base + glow * (fade * v_out_mul.y)) * v_out_mul.x + v_base * (flash * 2.0 * dim);
}
