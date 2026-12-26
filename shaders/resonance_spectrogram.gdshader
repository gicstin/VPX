shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D spectral_history_texture : filter_linear, repeat_disable;
uniform int spectral_history_head = -1;
uniform float spectral_history_fraction = 0.0;
uniform float spectral_history_valid = 0.0;
uniform int spectral_channel_count = 2;
uniform int spectrogram_style = 0;
uniform int shape = 0;
uniform int instance_count = 8;
uniform float intensity = 0.75;
uniform float sensitivity = 1.75;
uniform float dim = 1.0;

varying vec2 chart_uv;
varying flat float chart_channel;
varying flat vec3 v_channel_tint;
varying flat vec3 v_dark;
varying flat vec3 v_middle;
varying flat vec4 v_params;
varying flat vec2 v_grid_scales;

float sample_history_row(float x, float base_y, float row, float f) {
	if (row < 191.0) {
		return textureLod(spectral_history_texture, vec2(x, (base_y + row + f + 0.5) * (1.0 / 384.0)), 0.0).r;
	}
	float a = textureLod(spectral_history_texture, vec2(x, (base_y + 191.5) * (1.0 / 384.0)), 0.0).r;
	float b = textureLod(spectral_history_texture, vec2(x, (base_y + 0.5) * (1.0 / 384.0)), 0.0).r;
	return mix(a, b, f);
}

const float BAND_S1_LO = 0.2167794;
const float BAND_S1_HI = 0.8732070;
const float BAND_S2_SCALE = 0.3600049;

float band_at(float u) {
	if (spectrogram_style == 1) {
		return mix(BAND_S1_LO, BAND_S1_HI, u);
	}
	if (spectrogram_style == 2) {
		return u * BAND_S2_SCALE;
	}
	return u;
}

vec2 measurement_at(float band, float delay, float channel, float valid_sec) {
	if (spectral_history_head < 0) {
		return vec2(0.0);
	}
	float valid = 1.0 - smoothstep(valid_sec, valid_sec + 0.025, delay);
	if (valid <= 0.0) {
		return vec2(0.0);
	}
	float index = float(spectral_history_head) + min(0.0, spectral_history_fraction - delay * 45.0);
	float row = mod(floor(index), 192.0);
	float f = fract(index);
	float x = clamp(band, 0.5 / 48.0, 47.5 / 48.0);
	if (spectrogram_style == 4) {
		float left = sample_history_row(x, 0.0, row, f) * valid;
		float right = sample_history_row(x, spectral_channel_count == 1 ? 0.0 : 192.0, row, f) * valid;
		float peak = max(left, right);
		float audible = smoothstep(0.0, 0.08, peak);
		return vec2(clamp((right - left) * 2.5, -1.0, 1.0) * audible, peak);
	}
	float base_y = (spectral_channel_count == 1 ? 0.0 : channel) * 192.0;
	float value = sample_history_row(x, base_y, row, f) * valid;
	if (spectrogram_style == 3) {
		float d_prev = delay + (3.0 / 45.0);
		float valid_prev = 1.0 - smoothstep(valid_sec, valid_sec + 0.025, d_prev);
		float idx_prev = float(spectral_history_head) + min(0.0, spectral_history_fraction - d_prev * 45.0);
		float before = sample_history_row(x, base_y, mod(floor(idx_prev), 192.0), fract(idx_prev)) * valid_prev;
		float valid_s = step(d_prev, valid_sec);
		value = clamp((value - before) * (60.0 / 18.0), 0.0, 1.0) * valid_s;
		return vec2(value);
	}
	if (spectrogram_style == 5) {
		value = clamp(value * (60.0 / 36.0), 0.0, 1.0);
	}
	return vec2(value);
}

vec2 measurement(vec2 uv, float channel) {
	return measurement_at(band_at(uv.x), uv.y * 3.8, channel, spectral_history_valid * 3.8);
}

vec3 chart_point(vec2 uv, float channel, float sector, float value) {
	float side = channel < 0.5 ? -1.0 : 1.0;
	float angle = (uv.x - 0.5) * 1.4;
	float radius = 9.0 + uv.y * 1.6;
	vec3 point;
	if (spectrogram_style == 0) {
		point = vec3(sin(angle) * radius, -side * 2.0 + (0.5 - uv.y) * 3.0, -cos(angle) * radius);
	} else if (spectrogram_style == 1) {
		point = vec3(side * (4.0 + value * 0.8), (uv.x - 0.5) * 6.5, -3.0 - uv.y * 22.0);
	} else if (spectrogram_style == 2) {
		point = vec3(side * (2.0 + uv.x * 6.0), -3.0 + value * 3.2, -3.0 - uv.y * 22.0);
	} else if (spectrogram_style == 3) {
		point = vec3((uv.x - 0.5) * 12.0, -side * 2.2 + value * 1.7, -3.0 - uv.y * 22.0);
	} else if (spectrogram_style == 4) {
		point = vec3((uv.x - 0.5) * 12.0, -1.6 + value * 3.2, -4.0 - uv.y * 22.0);
	} else if (spectrogram_style == 5) {
		radius = 7.0 - value * 0.65;
		point = vec3(sin(angle * 1.07) * radius, -side * 2.4 + (0.5 - uv.y) * 3.8, -cos(angle * 1.07) * radius);
	} else if (spectrogram_style == 6) {
		point = vec3(side * (1.0 + uv.x * 7.2), -2.8 + value * 5.0, -3.0 - uv.y * 24.0);
	} else {
		angle = (uv.x - 0.5) * (PI * 0.5 - 0.035);
		radius = 4.5 + uv.y * 19.0;
		point = vec3(sin(angle) * radius, -side * 1.8 + value * 1.2, -cos(angle) * radius);
	}
	int s = int(sector + 0.5) & 3;
	if (s == 1) {
		return vec3(-point.z, point.y, point.x);
	}
	if (s == 2) {
		return vec3(-point.x, point.y, -point.z);
	}
	if (s == 3) {
		return vec3(point.z, point.y, -point.x);
	}
	return point;
}

void vertex() {
	float groups = spectrogram_style == 4 ? 4.0 : 8.0;
	float traces = float(instance_count) / groups;
	float group = shape == 0 ? float(INSTANCE_ID) : floor(float(INSTANCE_ID) / traces);
	float channel = spectrogram_style == 4 ? 0.0 : mod(group, 2.0);
	float sector = spectrogram_style == 4 ? group : floor(group * 0.5);
	vec2 uv = shape == 0 ? VERTEX.xy : vec2(mod(float(INSTANCE_ID), traces) / max(1.0, traces - 1.0), VERTEX.x);
	float valid_sec = spectral_history_valid * 3.8;
	float value = spectrogram_style == 0 ? 0.0 : measurement_at(band_at(uv.x), uv.y * 3.8, channel, valid_sec).x;
	vec3 point = chart_point(uv, channel, sector, value);
	if (shape == 2) {
		vec2 next_uv = vec2(min(1.0, uv.x + 0.002), uv.y);
		vec2 prev_uv = vec2(max(0.0, uv.x - 0.002), uv.y);
		float v_next = spectrogram_style == 0 ? 0.0 : measurement_at(band_at(next_uv.x), uv.y * 3.8, channel, valid_sec).x;
		float v_prev = spectrogram_style == 0 ? 0.0 : measurement_at(band_at(prev_uv.x), uv.y * 3.8, channel, valid_sec).x;
		vec3 across = chart_point(next_uv, channel, sector, v_next) - chart_point(prev_uv, channel, sector, v_prev);
		point += normalize(across) * VERTEX.y * 0.012;
	}
	VERTEX = point;
	chart_uv = uv;
	chart_channel = channel;
	v_channel_tint = mix(vec3(0.035, 0.7, 1.0), vec3(1.0, 0.08, 0.4), channel);
	v_dark = mix(vec3(0.005, 0.025, 0.10), vec3(0.06, 0.005, 0.08), channel);
	v_middle = mix(vec3(0.025, 0.7, 0.95), vec3(0.95, 0.09, 0.42), channel);
	float drive = clamp(sensitivity * (1.0 / 1.75), 0.28, 2.3);
	v_params = vec4(valid_sec, 0.35 + drive * 0.55, 0.5 * drive, intensity * dim);
	float freq_scale = spectrogram_style == 1 ? (BAND_S1_HI - BAND_S1_LO) * 9.2288187 : (spectrogram_style == 2 ? BAND_S2_SCALE * 9.2288187 : 9.2288187);
	float contour_scale = spectrogram_style == 4 ? 4.0 : (spectrogram_style == 5 ? 3.6 : 6.0);
	v_grid_scales = vec2(freq_scale, contour_scale);
}

float grid_line_aa(float x, float aa) {
	float distance = abs(fract(x + 0.5) - 0.5);
	return 1.0 - smoothstep(aa * 0.35, aa * 1.1, distance);
}

void fragment() {
	vec2 data = measurement_at(band_at(chart_uv.x), chart_uv.y * 3.8, chart_channel, v_params.x);
	float level = data.y;
	vec3 channel_tint = v_channel_tint;
	vec3 colour = mix(mix(v_dark, v_middle, smoothstep(0.0, 0.65, level)), vec3(1.0, 0.83, 0.28), smoothstep(0.65, 1.0, level));
	if (spectrogram_style == 4) {
		channel_tint = data.x < 0.0 ? vec3(0.02, 0.7, 1.0) : vec3(1.0, 0.08, 0.4);
		colour = mix(vec3(0.15, 0.4, 0.33), channel_tint, smoothstep(0.0, 0.35, abs(data.x)));
	}
	float valid = 1.0 - smoothstep(spectral_history_valid, spectral_history_valid + 0.008, chart_uv.y);
	vec3 light;
	if (shape == 0) {
		vec2 aa_uv = fwidth(chart_uv);
		float frequency_grid = grid_line_aa(band_at(chart_uv.x) * 9.2288187, max(aa_uv.x * v_grid_scales.x, 0.001));
		float time_grid = grid_line_aa(chart_uv.y * 7.6, max(aa_uv.y * 7.6, 0.001));
		float cx = data.x * v_grid_scales.y;
		float contour = grid_line_aa(cx, max(fwidth(cx), 0.001)) * step(0.03, level);
		float current = 1.0 - smoothstep(0.0, 0.012, chart_uv.y);
		float border = max(grid_line_aa(chart_uv.x, max(aa_uv.x, 0.001)), grid_line_aa(chart_uv.y, max(aa_uv.y, 0.001)));
		float heat = level * sqrt(max(0.0, level)) * v_params.y;
		light = colour * ((heat + contour * level * 0.22) * valid);
		light += channel_tint * (max(frequency_grid, time_grid) * 0.012 + border * 0.045 + current * 0.1);
	} else {
		light = colour * ((0.012 + level * level * v_params.z) * valid);
	}
	ALBEDO = light * v_params.w;
}
