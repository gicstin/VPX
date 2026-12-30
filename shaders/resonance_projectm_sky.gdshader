shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D spectrum_texture : filter_linear, repeat_disable;
uniform int projectm_style = 0;
uniform float clock = 0.0;
uniform float bass = 0.0;
uniform float sub = 0.0;
uniform float beat_pulse = 0.0;
uniform float drop_pulse = 0.0;
uniform float intensity = 0.75;
uniform float sensitivity = 1.75;
uniform float dim = 1.0;
varying vec3 direction;
varying float v_energy;
varying float v_channel;
varying flat vec4 v_c0;
varying flat vec3 v_s5_tint;

float stars(vec3 d) {
	vec3 p = d * 95.0;
	vec3 cell = floor(p);
	float seed = fract(52.9829189 * fract(dot(cell, vec3(0.06711056, 0.00583715, 0.0137123))));
	if (seed < 0.96) {
		return 0.0;
	}
	return 1.0 - smoothstep(0.0, 0.2, length(fract(p) - 0.5));
}

void vertex() {
	vec3 d = normalize(VERTEX);
	direction = d;
	float h = asin(clamp(d.y, -1.0, 1.0));
	float ch = smoothstep(-0.2, 0.2, d.x);
	v_channel = ch;
	float band = clamp(h * 0.6 + 0.5, 0.0, 1.0);
	float sample = textureLod(spectrum_texture, vec2(mix(0.5 / 48.0, 47.5 / 48.0, band), (ch + 0.5) / 50.0), 0.0).r;
	v_energy = sample > 0.0001 ? 1.0 - exp2(-pow(sample, 1.6) * sensitivity * 2.596851) : 0.0;
	v_c0 = vec4(0.18 + (bass + sub * 0.5) * 0.04 + beat_pulse * 0.06 + drop_pulse * 0.08, intensity * dim, clock * 0.15 - 1.5, clock * 0.163);
	v_s5_tint = max(vec3(0.01), vec3(0.05, 0.08, 0.14) + 0.08 * sin(clock * vec3(0.666, 0.777, 0.888)));
}

void fragment() {
	vec3 d = normalize(direction);
	float t = clock;
	float channel = v_channel;
	float energy = v_energy;
	vec3 tint = vec3(0.02, 0.18, 0.13);
	float veil = 0.0;
	if (projectm_style == 0) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float s0 = 0.5 + 0.5 * sin(az * 9.0 + sin(h * 10.0 + t * 0.459) + sin(h * 14.0 + t * 0.325));
		float s2 = s0 * s0; float s4 = s2 * s2;
		veil = s4 * s4;
		tint = mix(vec3(0.02, 0.17, 0.13), vec3(0.18, 0.015, 0.07), channel);
	} else if (projectm_style == 1) {
		float h = asin(clamp(d.y, -1.0, 1.0));
		float ah = abs(h);
		if (ah < 1.5) {
			float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
			float s = abs(sin(az * 2.0 + v_c0.z + h * 10.0));
			float s2 = s * s;
			veil = exp2(-ah * 7.213475) * (0.2 + 0.8 * (s2 * s2 * s2));
		}
		tint = mix(vec3(0.24, 0.03, 0.002), vec3(0.08, 0.01, 0.2), d.y * 0.5 + 0.5);
	} else if (projectm_style == 2) {
		vec3 p = d * 9.0;
		vec3 grid = abs(fract(p + 0.5) - 0.5);
		float line = min(max(grid.x, grid.y), min(max(grid.y, grid.z), max(grid.z, grid.x)));
		veil = line < 0.12 ? exp2(-line * 93.775175) * 0.5 : 0.0;
		tint = vec3(0.03, 0.08, 0.24);
	} else if (projectm_style == 3) {
		float horizon = exp2(-abs(d.y) * 25.96851);
		if (horizon > 0.0005) {
			float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
			float swell = 0.5 + 0.5 * sin(az * 3.0 + v_c0.w + sin(az * 6.0 + t * 0.376));
			veil = horizon * (0.3 + swell * 0.7);
		}
		tint = vec3(0.005, 0.2, 0.24);
	} else if (projectm_style == 4) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float seed = 0.5 + 0.5 * sin(dot(d, vec3(11.0, 9.0, 7.0)));
		veil = stars(d) * 8.0 + exp2(-abs(d.y + sin(az) * 0.2) * 21.640425) * 0.04;
		tint = mix(vec3(0.1, 0.16, 0.3), vec3(0.4, 0.18, 0.015), seed);
	} else {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float shear = asin(clamp(d.x * max(0.0, abs(d.y) - 0.2), -0.9, 0.9)) * sign(d.y);
		float storm = sin(az * 7.0 + shear * 8.0 + t * 0.12) * sin(h * 10.0 - t * 0.2);
		float v = clamp(storm * 0.5 + 0.5, 0.0, 1.0); float v2 = v * v;
		veil = v2 * v2 * v;
		tint = v_s5_tint;
	}
	ALBEDO = (vec3(0.00015, 0.0002, 0.0004) + tint * (veil * (0.002 + energy * v_c0.x))) * v_c0.y;
}
