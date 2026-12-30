shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D spectrum_texture : filter_linear, repeat_disable;
uniform int live_style = 0;
uniform float clock = 0.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float sub = 0.0;
uniform float beat_pulse = 0.0;
uniform float bar_pulse = 0.0;
uniform float drop_pulse = 0.0;
uniform float beat_period = 0.5;
uniform float beat_age = 4.0;
uniform float intensity = 0.75;
uniform float sensitivity = 1.75;
uniform float dim = 1.0;
varying vec3 direction;
varying float v_energy;
varying float v_channel;
varying flat vec4 v_const;
varying flat vec3 v_offset;
varying flat vec3 v_cool;
varying flat vec3 v_warm;
varying flat vec2 v_trig;

float field(vec3 p) {
	return sin(p.x + sin(p.z * 1.3)) * cos(p.y - sin(p.x * 0.8)) + sin(p.z * 1.6 + p.y) * 0.4;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	direction = d;
	float height = asin(clamp(d.y, -1.0, 1.0));
	float pitch = clamp(height * 0.7 + 0.5, 0.0, 1.0);
	float ch = smoothstep(-0.15, 0.15, d.x);
	v_channel = ch;
	float sample = textureLod(spectrum_texture, vec2(mix(0.5 / 48.0, 47.5 / 48.0, pitch), (ch + 0.5) / 50.0), 0.0).r;
	v_energy = sample > 0.12 ? 1.0 - exp2(-pow((sample - 0.12) * (1.0 / 0.88), 2.1) * sensitivity * 2.596851) : 0.0;
	float t = clock * 0.055;
	float rate = clamp(4.5 / max(beat_period, 0.25), 3.0, 18.0);
	float hit = max(beat_pulse, exp(-beat_age * rate) * bass);
	v_const = vec4(t, 0.001 + (hit + sub * 0.3 + drop_pulse * 0.5 + bar_pulse * 0.2) * 0.008, 0.14 + mids * 0.06, intensity * dim);
	v_offset = vec3(t, -t * 0.4, t * 0.7);
	v_trig = vec2(cos(t), sin(t));
	if (live_style == 1) {
		v_cool = vec3(0.015, 0.32, 0.22);
		v_warm = vec3(0.2, 0.025, 0.35);
	} else if (live_style == 2) {
		v_cool = vec3(0.015, 0.08, 0.24);
		v_warm = vec3(0.28, 0.055, 0.005);
	} else if (live_style == 3) {
		v_cool = vec3(0.14, 0.015, 0.38);
		v_warm = vec3(0.4, 0.025, 0.1);
	} else if (live_style == 4) {
		v_cool = vec3(0.005, 0.15, 0.26);
		v_warm = vec3(0.19, 0.015, 0.25);
	} else if (live_style == 5) {
		v_cool = vec3(0.02, 0.06, 0.34);
		v_warm = vec3(0.36, 0.14, 0.015);
	} else {
		v_cool = vec3(0.025, 0.12, 0.36);
		v_warm = vec3(0.35, 0.018, 0.11);
	}
}

void fragment() {
	vec3 d = normalize(direction);
	vec3 p = d * 4.0 + v_offset;
	float cloud = field(p + field(p * 1.7) * 0.55);
	float vc = clamp(cloud * 0.38 + 0.4, 0.0, 1.0);
	float veil = vc * vc * vc;
	if (live_style == 1) {
		vec2 xz = vec2(d.x, -d.z);
		float r2 = max(dot(xz, xz), 1e-8);
		float s2 = 2.0 * xz.x * xz.y / r2;
		float c2 = (xz.y * xz.y - xz.x * xz.x) / r2;
		float w = s2 * v_trig.x + c2 * v_trig.y;
		veil *= exp2(-abs(d.y - w * 0.2) * 3.606738);
	} else if (live_style == 2) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float height = asin(clamp(d.y, -1.0, 1.0));
		float s = abs(sin(az * 6.0 + height * 3.0));
		float s2 = s * s;
		veil *= s2 * s2 * s;
	} else if (live_style == 3) {
		float v3 = clamp(cloud * 0.42 + 0.4, 0.0, 1.0);
		veil = v3 * v3;
	} else if (live_style == 4) {
		veil *= exp2(-abs(d.y) * 5.77078);
	} else if (live_style == 5) {
		float az = dot(d.xz, d.xz) > 1e-8 ? atan(d.x, -d.z) : 0.0;
		float twist = az + log(max(0.08, length(d.xy))) * 2.0;
		float s = abs(sin(twist * 3.0 + v_const.x));
		veil *= 0.4 + 0.6 * (s * s * s);
	}
	vec3 colour = mix(v_cool, v_warm, clamp(v_channel * 0.65 + cloud * 0.15 + 0.15, 0.0, 1.0));
	float pressure = v_const.y + v_energy * v_const.z;
	ALBEDO = (vec3(0.0002, 0.0003, 0.0008) + colour * (veil * pressure)) * v_const.w;
}
