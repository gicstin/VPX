shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

#include "res://shaders/resonance_world.gdshaderinc"

varying vec3 direction;
varying flat vec4 sky_const;
varying flat vec4 sky_mul;

void vertex() {
	direction = normalize(VERTEX);
	float level = energy_level();
	float lofty = 0.5 + min(treble, 1.0) * 1.3 + brightness * 0.4;
	float inv_f = 1.0 / (1.4 - build * 0.9);
	float drop_env = exp(-drop_age * 0.8) * smoothstep(0.0, 0.3, drop_age) * 0.14;
	sky_const = vec4(level, lofty, inv_f, drop_env);
	sky_mul = vec4(intensity * dim, (0.5 + harmonic * 0.6) * 0.035, (0.02 + harmonic * 0.09 + brightness * 0.04) * level * lofty, 1.0 - build * 0.5);
}

float stars(vec3 d) {
	vec3 cell = floor(d * 160.0);
	float n = fract(52.9829189 * fract(dot(cell, vec3(0.06711056, 0.00583715, 0.0137123))));
	if (n < 0.985) {
		return 0.0;
	}
	vec3 centre = (cell + 0.5) * (1.0 / 160.0);
	float near = 1.0 - smoothstep(0.0, 0.0026, length(d - normalize(centre)));
	return near * (0.6 + 0.4 * sin(clock * (1.0 + n * 4.0) + n * 30.0));
}

void fragment() {
	vec3 d = normalize(direction);
	float elevation = asin(clamp(d.y, -1.0, 1.0));
	float a = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
	float t = clock;
	float horizon = exp2(-abs(elevation) * 8.65617);
	float toward = mix(0.35, 1.45, sound_at(a, 0.15));
	vec3 zenith = colour_a * 0.004;
	vec3 band = mix(colour_a, colour_b, 0.5 + 0.5 * sin(a + t * 0.02));
	vec3 colour = zenith + band * (horizon * sky_mul.y * toward * (1.0 + beat_pulse * 0.35 + bar_pulse * 0.2 + sub * 0.25));
	if (world_style == 0) {
		if (elevation > 0.05) {
			colour += vec3(0.6, 0.7, 1.0) * (stars(d) * 0.35 * smoothstep(0.05, 0.4, elevation) * sky_mul.w);
		}
		float curtain = sin(a * 3.0 + sin(a * 7.0 + t * 0.05) * 0.8 + t * 0.03) * 0.5 + 0.5;
		float au_arg = (elevation - 0.55 - curtain * 0.2) * 5.0;
		float au2 = au_arg * au_arg;
		if (au2 < 10.0) {
			float aurora = exp2(-au2 * 1.442695) * (curtain * curtain);
			colour += palette3(a * (1.0 / TAU) + t * 0.003) * (aurora * sky_mul.z * toward);
		}
	} else if (world_style == 1) {
		float vault = smoothstep(0.6, 1.4, elevation);
		if (vault > 0.001) {
			colour += colour_c * vault * (0.006 + harmonic * 0.03 * toward * sky_const.y + anticipation * 0.04);
			colour += vec3(0.6, 0.7, 1.0) * (stars(d) * 0.18 * vault);
		}
	} else {
		float surface = smoothstep(0.3, 1.3, elevation);
		float c_val = abs(sin(d.x * 18.0 + t * 0.3) * sin(d.z * 15.0 - t * 0.25));
		float c2 = c_val * c_val;
		float caustic = c2 * c2 * c2;
		colour = mix(colour_a * 0.006, colour_a * 0.03, surface) + colour_c * caustic * surface * (0.01 + (harmonic * 0.05 + percussive * 0.03) * toward * sky_const.y);
		colour *= 0.3 + 0.7 * smoothstep(-0.5, 0.0, elevation);
	}
	if (build > 0.0001) {
		float f_arg = wrap_angle(a) * sky_const.z;
		float front = exp2(-(f_arg * f_arg) * 1.442695);
		colour += colour_b * (front * horizon * build * 0.16);
		colour *= 1.0 - build * 0.35 * (1.0 - front);
	}
	if (sky_const.w > 0.0001) {
		float wave_height = drop_age * 0.9;
		float w_arg = (elevation + 0.1 - wave_height) * 4.0;
		float w2 = w_arg * w_arg;
		if (w2 < 10.0) {
			colour += colour_c * (exp2(-w2 * 1.442695) * sky_const.w);
		}
	}
	if (flash > 0.0001) {
		colour += mix(colour_b, vec3(1.0), 0.3) * (flash * 0.05 * (0.4 + horizon));
	}
	if (section_change > 0.0001) {
		colour += colour_a * (section_change * 0.01);
	}
	ALBEDO = colour * sky_mul.x;
}
