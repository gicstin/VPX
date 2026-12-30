shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D spectrum_texture : filter_linear, repeat_disable;
uniform int immersive_style = 0;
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

void vertex() {
	vec3 d = normalize(VERTEX);
	direction = d;
	float pitch = clamp(d.y * 0.5 + 0.5, 0.0, 1.0);
	float ch = smoothstep(-0.2, 0.2, d.x);
	v_channel = ch;
	float sample = textureLod(spectrum_texture, vec2(mix(0.5 / 48.0, 47.5 / 48.0, pitch), (ch + 0.5) / 50.0), 0.0).r;
	v_energy = sample > 0.0001 ? 1.0 - exp(-pow(sample, 1.6) * sensitivity * 1.8) : 0.0;
}

void fragment() {
	vec3 d = normalize(direction);
	float t = clock;
	float channel = v_channel;
	float energy = v_energy;
	float field = 0.0;
	vec3 tint = vec3(0.15, 0.05, 0.015);
	if (immersive_style == 0) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float c0 = 0.5 + 0.5 * cos(az * 24.0 + t * 0.08);
		float c2 = c0 * c0; float c4 = c2 * c2; float c8 = c4 * c4;
		field = (c8 * c8 * c2) * exp(-abs(h) * 3.0);
		tint = mix(vec3(0.18, 0.055, 0.01), vec3(0.015, 0.1, 0.17), d.y * 0.5 + 0.5);
	} else if (immersive_style == 1) {
		float caustic = sin(d.x * 18.0 + t * 0.15 + sin(d.z * 11.0)) * sin(d.z * 20.0 - t * 0.12 + d.y * 9.0);
		float c0 = 0.5 + caustic * 0.5; float c2 = c0 * c0; float c4 = c2 * c2;
		field = (c4 * c2 * c0) * (0.3 + 0.7 * abs(d.y));
		tint = vec3(0.008, 0.1, 0.15);
	} else if (immersive_style == 2) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float c0 = 0.5 + 0.5 * sin(az * 4.0 + sin(h * 8.0 + t * 0.2));
		float c2 = c0 * c0; float c4 = c2 * c2;
		field = c4 * c4 * c2;
		tint = mix(vec3(0.015, 0.1, 0.04), vec3(0.065, 0.015, 0.15), d.y * 0.5 + 0.5);
	} else if (immersive_style == 3) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		vec2 p = vec2(az * 9.0 / TAU, h * 3.0 * 1.7320508);
		vec2 r = vec2(1.0, 1.7320508);
		vec2 a = mod(p, r) - r * 0.5;
		vec2 b = mod(p - r * 0.5, r) - r * 0.5;
		vec2 q = abs(dot(a, a) < dot(b, b) ? a : b);
		field = exp(-abs(max(q.x * 0.5 + q.y * 0.8660254, q.x) - 0.5) * 80.0);
		tint = vec3(0.16, 0.065, 0.006);
	} else if (immersive_style == 4) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float eye = sin(az * 8.0 + sin(h * 6.0)) * cos(h * 12.0);
		float c0 = 0.5 + 0.5 * eye; float c2 = c0 * c0; float c4 = c2 * c2;
		field = c4 * c4 * c0;
		tint = mix(vec3(0.005, 0.13, 0.07), vec3(0.02, 0.035, 0.14), channel);
	} else if (immersive_style == 5) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float c0 = 0.5 + 0.5 * cos(az * 6.0 + sin(h * 4.0) * 3.0 + t * 0.1);
		float c2 = c0 * c0; float c4 = c2 * c2; float c8 = c4 * c4;
		field = (c8 * c8 * c4 * c2) * exp(-abs(h) * 2.0);
		tint = mix(vec3(0.16, 0.01, 0.04), vec3(0.01, 0.06, 0.18), channel);
	} else if (immersive_style == 6) {
		vec3 p = abs(d * 12.0);
		float tr = abs(sin(p.x + p.y) * sin(p.y + p.z) * sin(p.z + p.x));
		float tr2 = tr * tr; float tr4 = tr2 * tr2;
		field = tr4 * tr4 * tr2;
		tint = vec3(0.075, 0.02, 0.14);
	} else if (immersive_style == 7) {
		float nodes = sin(d.x * 18.0) * sin(d.z * 12.0) - sin(d.z * 18.0) * sin(d.x * 12.0);
		field = exp(-abs(nodes) * 35.0) * exp(-abs(d.y) * 3.0);
		tint = vec3(0.025, 0.045, 0.15);
	} else if (immersive_style == 8) {
		float v = abs(sin(d.x * 13.0 + d.z * 5.0 + t * 0.04) * cos(d.y * 17.0 - d.z * 8.0));
		float v2 = v * v; float v4 = v2 * v2; float v8 = v4 * v4;
		field = v8 * v4 * v2;
		tint = mix(vec3(0.005, 0.09, 0.14), vec3(0.14, 0.015, 0.04), channel);
	} else {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float h = asin(clamp(d.y, -1.0, 1.0));
		float c0 = 0.5 + 0.5 * cos(az * 8.0 + sin(h * 6.0 + t * 0.1));
		float c2 = c0 * c0; float c4 = c2 * c2; float c8 = c4 * c4;
		field = c8 * c8;
		tint = vec3(0.15, 0.02, 0.055);
	}
	ALBEDO = (vec3(0.0001, 0.00015, 0.0003) + tint * field * (0.001 + energy * (0.13 + (bass + sub * 0.5) * 0.025 + beat_pulse * 0.05 + drop_pulse * 0.07))) * intensity * dim;
}
