shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D field_texture : filter_linear, repeat_disable;
uniform float field_head = -1.0;
uniform int stereo_style = 0;
uniform float clock = 0.0;
uniform float beat_age = 4.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float treble = 0.0;
uniform float sub = 0.0;
uniform float beat_pulse = 0.0;
uniform float bar_pulse = 0.0;
uniform float drop_pulse = 0.0;
uniform float beat_period = 0.5;
uniform vec3 transients = vec3(0.0);
uniform float sensitivity = 1.75;
uniform float intensity = 0.75;
uniform float dim = 1.0;
uniform float width = 0.0;
varying vec3 direction;
varying flat vec4 v_c0;
varying flat vec4 v_c1;

float hash(vec3 p) {
	return fract(52.9829189 * fract(dot(p, vec3(0.06711056, 0.00583715, 0.0137123))));
}

float stars(vec3 d, float scale) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float seed = hash(cell);
	if (seed < 0.965) {
		return 0.0;
	}
	vec3 local = fract(p) - 0.5;
	return (1.0 - smoothstep(0.0, 0.32, length(local))) * (0.4 + 0.6 * hash(cell + 7.0));
}

vec4 field_now(float pan01) {
	if (field_head < 0.0) {
		return vec4(0.0, 0.5, 0.0, 0.0);
	}
	return textureLod(field_texture, vec2(mix(0.5 / 64.0, 63.5 / 64.0, clamp(pan01, 0.0, 1.0)), v_c0.y), 0.0);
}

vec3 band_colour(float band) {
	vec3 low = vec3(1.0, 0.22, 0.1);
	vec3 mid = vec3(0.15, 1.0, 0.55);
	vec3 high = vec3(0.4, 0.3, 1.0);
	return band < 0.5 ? mix(low, mid, band * 2.0) : mix(mid, high, band * 2.0 - 1.0);
}

float spread_for(int style) {
	if (style == 0) return 1.0;
	if (style == 3) return 1.25;
	if (style == 5) return 1.2;
	if (style == 6) return 1.1;
	if (style == 7) return 1.4;
	if (style == 8) return 1.1;
	if (style == 9) return 1.2;
	if (style == 12) return 1.1;
	if (style == 15) return 2.2;
	if (style == 18) return 0.55;
	return 0.0;
}

bool starry(int style) {
	return style == 3 || style == 5 || style == 6 || style == 7 || style == 12 || style == 17 || style == 42 || style == 45;
}

void vertex() {
	direction = normalize(VERTEX);
	float spread = spread_for(stereo_style);
	float row = (mod(max(field_head, 0.0), 192.0) + 0.5) * (1.0 / 192.0);
	v_c0 = vec4(spread, row, sensitivity * 0.6492128, starry(stereo_style) ? 1.0 : 0.0);
	float rate = clamp(4.5 / max(beat_period, 0.25), 3.0, 18.0);
	float k_now = max(beat_pulse, max(transients.x * 0.85, exp(-beat_age * rate)));
	v_c1 = vec4(k_now, exp(-beat_age * (rate * 1.4)), intensity * dim, dim);
}

void fragment() {
	vec3 d = normalize(direction);
	vec3 base = vec3(0.002, 0.002, 0.008);
	vec3 sky = vec3(0.0);
	float spread = v_c0.x;
	bool needs_az = (spread > 0.0 && (stereo_style == 7 || abs(d.y - 0.02) < 0.45)) || stereo_style == 28 || stereo_style == 42 || stereo_style == 43 || stereo_style == 45;
	float az = (needs_az && dot(d.xz, d.xz) > 1e-8) ? atan(d.x, -d.z) : 0.0;
	if (spread > 0.0 && (stereo_style == 7 || abs(d.y - 0.02) < 0.45)) {
		float pan = az / spread;
		if (abs(pan) <= 1.0) {
			vec4 f = field_now(pan * 0.5 + 0.5);
			float e = 1.0 - exp2(-f.x * v_c0.z);
			float height = stereo_style == 7 ? exp2(-abs(d.y - 0.45) * 3.606738) : exp2(-abs(d.y - 0.02) * 23.08312);
			sky += band_colour(f.y) * (e * height * (stereo_style == 7 ? 0.04 : 0.045) * (1.0 - smoothstep(0.85, 1.0, abs(pan))));
		}
	}
	if (v_c0.w > 0.5) {
		sky += vec3(0.85, 0.9, 1.0) * (stars(d, 110.0) * (0.05 + treble * 0.12));
	}
	if (stereo_style == 1 || stereo_style == 2) {
		float z = max(0.0, -d.z);
		float z2 = z * z;
		float z4 = z2 * z2;
		sky += vec3(0.02, 0.08, 0.05) * ((z4 * z4) * (0.4 + mids));
	} else if (stereo_style == 10) {
		sky += vec3(0.0, 0.012, 0.005) * (1.0 - smoothstep(-0.6, 0.0, d.y));
	} else if (stereo_style == 14) {
		float z = max(0.0, -d.z);
		float z2 = z * z;
		sky += vec3(0.04, 0.03, 0.09) * ((z2 * z2) * (0.3 + width * 2.0));
	} else if (stereo_style == 20) {
		float z = max(0.0, -d.z);
		sky += vec3(0.01, 0.04, 0.02) * (smoothstep(-0.2, 0.6, d.y) * (z * z) * (0.4 + mids));
	} else if (stereo_style == 28) {
		float el = asin(clamp(d.y, -1.0, 1.0));
		float sun = length(vec2(az, el - 0.12));
		float radius = 0.2 + bass * 0.03 + v_c1.x * 0.02;
		float stripes = step(0.0, sin(el * 90.0 - clock * 1.5)) + step(0.16, el);
		float disc = (1.0 - smoothstep(radius - 0.005, radius + 0.005, sun)) * min(1.0, stripes) * step(0.0, el);
		vec3 sun_colour = mix(vec3(1.0, 0.2, 0.55), vec3(1.0, 0.85, 0.3), smoothstep(0.0, 0.3, el));
		sky += sun_colour * (disc * (0.14 + bass * 0.12));
		sky += vec3(0.25, 0.04, 0.2) * (exp2(-abs(el) * 14.42695) * 0.05);
	} else if (stereo_style == 18) {
		sky += vec3(0.25, 0.3, 0.6) * (v_c1.y * 0.06 * smoothstep(-0.2, 0.6, d.y));
	}
	if (stereo_style >= 42 && stereo_style <= 45) {
		if (stereo_style == 44) {
			float ry = d.y - 0.08;
			float rr = length(vec2(d.x, ry));
			float r = 0.5 + 0.5 * cos((rr > 0.0001 ? atan(ry, d.x) : 0.0) * 8.0);
			float r2 = r * r;
			float r4 = r2 * r2;
			float rays = r4 * r4 * r2 * smoothstep(0.0, 0.06, rr);
			float z = max(0.0, -d.z);
			sky += mix(vec3(0.025, 0.035, 0.11), vec3(0.09, 0.025, 0.065), d.x * 0.5 + 0.5) * ((z * z * z) * (0.2 + rays * 0.5) * (0.3 + mids));
		} else {
			vec4 f = field_now(sin(az) * 0.5 + 0.5);
			float e = 1.0 - exp2(-f.x * v_c0.z);
			float haze = exp2(-abs(d.y - 0.12) * 5.77078);
			if (stereo_style == 42) {
				float c = 0.5 + 0.5 * sin(az * 3.0 + d.y * 11.0 + sin(az * 7.0) + clock * 0.025);
				float cloud = c * c * c;
				sky += mix(vec3(0.045, 0.015, 0.11), vec3(0.01, 0.08, 0.14), d.y * 0.5 + 0.5) * (haze * cloud * (0.2 + e));
			} else if (stereo_style == 43) {
				float s = 0.5 + 0.5 * sin(az * 19.0 + sin(az * 7.0) + clock * 0.035);
				float s2 = s * s;
				float s4 = s2 * s2;
				float shafts = s4 * s4 * s4;
				sky += vec3(0.008, 0.065, 0.085) * (smoothstep(-0.6, 0.9, d.y) * (0.3 + shafts * 0.7) * (0.3 + mids));
				sky += vec3(0.015, 0.09, 0.065) * (exp2(-abs(d.y + 0.35) * 10.098865) * e * 0.4);
			} else {
				float halo = exp2(-length(vec2(az, d.y - 0.06)) * 4.328085);
				sky += vec3(0.16, 0.025, 0.008) * (halo * (0.18 + bass * 0.5));
				sky += vec3(0.07, 0.01, 0.045) * (haze * e * 0.4);
			}
		}
	}
	sky += vec3(0.03, 0.01, 0.04) * (exp2(-abs(d.y + 0.05) * 8.65617) * (bass + sub * 0.5 + (stereo_style < 30 ? (v_c1.x * 0.35 + drop_pulse * 0.3 + bar_pulse * 0.15) : 0.0)) * 0.5);
	ALBEDO = base * v_c1.w + sky * v_c1.z;
}
