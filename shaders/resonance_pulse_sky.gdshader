shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D spectrum_texture : filter_linear, repeat_disable;
uniform int pulse_style = 0;
uniform float clock = 0.0;
uniform float travel = 0.0;
uniform float spin = 0.0;
uniform float beat_age = 4.0;
uniform float beat_count = 0.0;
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
uniform float palette = 0.0;
uniform float intensity = 0.75;
uniform float dim = 1.0;
varying vec3 direction;
varying flat float kick_v;
varying flat vec4 v_c0;
varying flat vec4 v_c1;
varying flat vec4 v_c2;

float band_level(float band) {
	float u = mix(0.5 / 48.0, 47.5 / 48.0, clamp(band, 0.0, 1.0));
	float value = max(textureLod(spectrum_texture, vec2(u, 0.5 / 50.0), 0.0).r, textureLod(spectrum_texture, vec2(u, 1.5 / 50.0), 0.0).r);
	if (value <= 0.0001) {
		return 0.0;
	}
	return 1.0 - exp2(-exp2(log2(value) * 1.35) * v_c0.w);
}

float hash(vec3 p) {
	return fract(52.9829189 * fract(dot(p, vec3(0.06711056, 0.00583715, 0.0137123))));
}

vec3 rainbow(float x) {
	float ang = TAU * x;
	float c = cos(ang);
	float s = sin(ang);
	return 0.5 + 0.5 * vec3(c, -0.4817537 * c - 0.8763067 * s, -0.4817537 * c + 0.8763067 * s);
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

void vertex() {
	direction = normalize(VERTEX);
	float rate = clamp(4.5 / max(beat_period, 0.25), 3.0, 18.0);
	float k = max(beat_pulse, max(transients.x * 0.85, exp(-beat_age * rate)));
	kick_v = k;
	v_c0 = vec4(spin * 0.1, travel * 0.03, palette * 3.0 + clock * 0.01, sensitivity * 2.1640425);
	v_c1 = vec4(0.3 + mids * 1.2, 0.6 + k * 0.5, intensity * dim, beat_age * 18.0);
	v_c2 = vec4(clock * 0.4, clock * 0.3, dim, floor(beat_count * 0.25) * 0.17 + palette);
}

void fragment() {
	vec3 d = normalize(direction);
	float kick = kick_v;
	vec3 sky = vec3(0.0);
	if (pulse_style == 0) {
		float axis = length(d.xy);
		if (-d.z > 0.0 && axis < 0.6) {
			float ahead = 1.0 - smoothstep(0.0, 0.35, axis);
			float r = max(0.0, sin((axis > 0.0001 ? atan(d.y, d.x) : 0.0) * 24.0 + clock * 0.2));
			float r2 = r * r;
			float rays = (r2 * r2 * r2) * (1.0 - smoothstep(0.05, 0.6, axis)) * smoothstep(0.0, 0.05, axis);
			sky += vec3(0.5, 0.2, 1.0) * (ahead * (0.04 + bass * 0.12 + kick * 0.08));
			sky += vec3(0.2, 0.4, 1.0) * (rays * (0.01 + mids * 0.05));
		}
		sky += vec3(0.8, 0.85, 1.0) * (stars(d, 90.0) * (0.04 + treble * 0.08));
	} else if (pulse_style == 1) {
		float z = max(0.0, -d.z);
		float z2 = z * z;
		float stage = exp2(-abs(d.y - 0.05) * 12.984255) * (z2 * z2 * z2);
		float haze = exp2(-abs(d.y + 0.15) * 5.77078);
		vec3 tint = rainbow(v_c2.w);
		sky += tint * (stage * (0.02 + bass * 0.1 + kick * 0.12));
		sky += vec3(0.04, 0.05, 0.09) * (haze * (0.2 + mids * 0.5));
	} else if (pulse_style == 2) {
		float horizon = exp2(-abs(d.y + 0.08) * 14.42695);
		float xz = length(d.xz);
		float ripple = mix(0.5, 0.5 + 0.5 * sin((xz > 0.0001 ? atan(d.x, -d.z) : 0.0) * 8.0 + clock * 0.3), smoothstep(0.0, 0.08, xz));
		sky += vec3(0.5, 0.06, 0.02) * (horizon * (0.03 + (bass + sub * 0.5) * 0.16 + kick * 0.1 + drop_pulse * 0.08));
		sky += vec3(0.05, 0.08, 0.3) * (smoothstep(0.0, 1.0, d.y) * ripple * (0.01 + mids * 0.04 + bar_pulse * 0.02));
	} else if (pulse_style == 3) {
		float cloud = sin(d.x * 4.0 + sin(d.z * 3.0 + clock * 0.01)) * sin(d.y * 5.0 + d.z * 2.0 - clock * 0.008) + sin(d.z * 7.0 - d.x * 3.0) * 0.4;
		float cm = max(0.0, cloud);
		float veil = cm * cm * sqrt(cm);
		vec3 hue = mix(vec3(0.35, 0.06, 0.5), vec3(0.05, 0.3, 0.55), 0.5 + 0.5 * sin(d.x * 2.0 + palette * TAU));
		sky += hue * (veil * (0.02 + mids * 0.08));
		sky += vec3(0.9, 0.9, 1.0) * (stars(d, 120.0) * (0.05 + treble * 0.25 * (0.5 + 0.5 * sin(clock * 3.0 + d.x * 40.0))));
	} else {
		float spread = acos(clamp(-d.z, -1.0, 1.0));
		float xy = length(d.xy);
		float pole = smoothstep(0.0, 0.08, xy);
		float around = (xy > 0.0001 ? atan(d.y, d.x) : 0.0) + v_c0.x;
		const float sector = TAU / 6.0;
		float folded = abs(mod(around, sector) - sector * 0.5) * pole;
		vec2 q = vec2(cos(folded), sin(folded)) * (spread * pole);
		float flow = fract(spread * 0.28 - v_c0.y);
		float rings = band_level(flow);
		float lattice = sin(q.x * 9.0 - v_c2.x) * sin(q.y * 11.0 + v_c2.y);
		float weave = smoothstep(0.2, 0.9, lattice) * v_c1.x * pole;
		vec3 hue = rainbow(spread * 0.18 + folded * 0.4 + v_c0.z);
		float gain = (rings * rings * 0.11 + weave * 0.05) * v_c1.y;
		if (kick > 0.0005) {
			float sw = max(0.0, sin(spread * 14.0 - v_c1.w));
			float sw2 = sw * sw;
			float sw4 = sw2 * sw2;
			gain += (sw4 * sw4 * sw4) * (kick * 0.08);
		}
		sky += hue * gain;
	}
	ALBEDO = vec3(0.002, 0.002, 0.008) * v_c2.z + sky * v_c1.z;
}
