uniform sampler2D correlation_texture : filter_linear, repeat_disable;
uniform float correlation_head = -1.0;
uniform float correlation_fraction = 0.0;
uniform sampler2D band_texture : filter_linear, repeat_disable;
uniform sampler2D field_texture : filter_linear, repeat_disable;
uniform sampler2D source_texture : filter_nearest, repeat_disable;
uniform sampler2D scope_texture : filter_linear, repeat_disable;
uniform float band_head = -1.0;
uniform float band_fraction = 0.0;
uniform float field_head = -1.0;
uniform float field_fraction = 0.0;
uniform float source_head = -1.0;
uniform float source_fraction = 0.0;
uniform float scope_head = 0.0;
uniform vec4 sources[8];
uniform vec4 source_info[8];
uniform vec4 source_bursts[8];
uniform vec2 channel_balance = vec2(0.0);
uniform float balance = 0.0;
uniform float width = 0.0;
uniform float correlation = 1.0;
uniform int stereo_style = 0;
uniform int shape = 0;
uniform int instance_count = 64;
uniform float clock = 0.0;
uniform float travel = 0.0;
uniform float spin = 0.0;
uniform float beat_age = 4.0;
uniform float beat_count = 0.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float treble = 0.0;
uniform float sub = 0.0;
uniform float snare = 0.0;
uniform float hat = 0.0;
uniform float beat_pulse = 0.0;
uniform float bar_pulse = 0.0;
uniform float drop_pulse = 0.0;
uniform float beat_phase = 0.0;
uniform float bar_phase = 0.0;
uniform float beat_period = 0.5;
uniform vec3 transients = vec3(0.0);
uniform float intensity = 0.75;
uniform float sensitivity = 1.75;
uniform float motion = 0.6;
uniform float palette = 0.0;
uniform float dim = 1.0;

varying vec3 colour;
varying float glow;
varying float edge;

const float FLOOR = -1.6;

struct Pulse {
	vec3 point;
	vec3 colour;
	float glow;
	float edge;
};

Pulse hidden() {
	Pulse p;
	p.point = vec3(0.0);
	p.colour = vec3(0.0);
	p.glow = 0.0;
	p.edge = 0.0;
	return p;
}

Pulse make(vec3 point, vec3 tint, float light, float across) {
	Pulse p;
	p.point = point;
	p.colour = tint;
	p.glow = light;
	p.edge = across;
	return p;
}

float hash(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

float shaped(float value) {
	return value > 0.0001 ? 1.0 - exp(-pow(value, 1.35) * sensitivity * 1.5) : 0.0;
}

float gate(float value) {
	return shaped(max(0.0, value - 0.12) / 0.88);
}

float energy(float value) {
	return 1.0 - exp(-max(0.0, value) * sensitivity * 0.45);
}

float gaussian(float x) {
	return exp(-x * x);
}

float kick() {
	float rate = clamp(4.5 / max(beat_period, 0.25), 3.0, 18.0);
	return max(beat_pulse, max(transients.x * 0.85, exp(-beat_age * rate)));
}

vec4 ring_at(sampler2D tex, float u, float columns, float rows, float head, float fraction, float delay) {
	if (head < 0.0) {
		return vec4(0.0);
	}
	float index = head + min(0.0, fraction - delay * 45.0);
	float a = mod(floor(index), rows);
	float f = fract(index);
	float x = mix(0.5 / columns, (columns - 0.5) / columns, clamp(u, 0.0, 1.0));
	if (a < rows - 1.0) {
		return textureLod(tex, vec2(x, (a + f + 0.5) / rows), 0.0);
	}
	vec4 first = textureLod(tex, vec2(x, (rows - 0.5) / rows), 0.0);
	vec4 second = textureLod(tex, vec2(x, 0.5 / rows), 0.0);
	return mix(first, second, f);
}

vec4 band_at(float band, float delay) {
	return ring_at(band_texture, band, 48.0, 192.0, band_head, band_fraction, delay);
}

vec4 field_at(float pan01, float delay) {
	return ring_at(field_texture, pan01, 64.0, 192.0, field_head, field_fraction, delay);
}

vec4 trail(float slot, float delay) {
	if (source_head < 0.0) {
		return vec4(0.0);
	}
	float clamped_delay = min(delay, 62.5 / 45.0);
	float index = source_head + min(0.0, source_fraction - clamped_delay * 45.0);
	float row = mod(floor(index), 64.0);
	return textureLod(source_texture, vec2((slot + 0.5) / 8.0, (row + 0.5) / 64.0), 0.0);
}

float scope_value(float frame, float channel, float along) {
	float row = mod(scope_head - frame, 48.0) * 2.0 + channel;
	return textureLod(scope_texture, vec2(mix(0.5 / 256.0, 255.5 / 256.0, clamp(along, 0.0, 1.0)), (row + 0.5) / 96.0), 0.0).r;
}

vec2 scope_point(float frame, float along) {
	float left = scope_value(frame, 0.0, along);
	float right = scope_value(frame, 1.0, along);
	return vec2(right - left, right + left) * 0.7071;
}

float scope_next_u(float along, out float dir) {
	if (along > 0.996) {
		dir = -1.0;
		return along - 1.0 / 255.0;
	}
	dir = 1.0;
	return along + 1.0 / 255.0;
}

vec3 hue(float h) {
	vec3 c = 0.5 + 0.5 * cos(TAU * (h + vec3(0.0, 0.33, 0.67)));
	return clamp((c - 0.5) * 1.35 + 0.55, 0.0, 1.0);
}

vec3 band_colour(float band) {
	band = clamp(band, 0.0, 1.0);
	vec3 low = vec3(1.0, 0.22, 0.1);
	vec3 mid = vec3(0.15, 1.0, 0.55);
	vec3 high = vec3(0.4, 0.3, 1.0);
	vec3 c = band < 0.5 ? mix(low, mid, band * 2.0) : mix(mid, high, band * 2.0 - 1.0);
	return mix(c, hue(palette * 2.0 + band * 0.5), 0.2);
}

vec3 dir_az(float az) {
	return vec3(sin(az), 0.0, -cos(az));
}

vec3 dome(float az, float el) {
	return vec3(sin(az) * cos(el), sin(el), -cos(az) * cos(el));
}

vec3 billboard(vec3 point, vec3 direction, float size) {
	vec3 side = cross(direction, point);
	float length_side = length(side);
	return length_side > 0.0001 ? side / length_side * size : vec3(0.0);
}

vec3 ribbon(vec3 point, vec3 next, float across) {
	return point + billboard(point, normalize(next - point + vec3(0.00001)), across);
}

vec3 facing_circle(vec3 centre, float radius, float angle) {
	vec3 forward = normalize(centre);
	vec3 right = normalize(cross(forward, vec3(0.0, 1.0, 0.0)) + vec3(0.00001, 0.0, 0.0));
	vec3 up = cross(right, forward);
	return centre + (right * cos(angle) + up * sin(angle)) * radius;
}

vec3 floor_circle(vec3 centre, float radius, float angle) {
	return centre + vec3(cos(angle), 0.0, sin(angle)) * radius;
}

vec3 stage_point(vec4 s, float spread, float distance, float low, float high) {
	return dir_az(s.x * spread) * distance + vec3(0.0, mix(low, high, s.y), 0.0);
}

float slot_count(float count) {
	return max(1.0, floor(count / 8.0));
}

float terrain_height(float x01, float delay) {
	return energy(field_at(x01, delay).x);
}

vec3 sphere_dir(float a, float b) {
	float z = a * 2.0 - 1.0;
	float angle = b * TAU;
	float r = sqrt(max(0.0, 1.0 - z * z));
	return vec3(r * cos(angle), z, r * sin(angle));
}

vec3 studio_channel(float channel) {
	return channel < 0.5 ? vec3(0.08, 0.8, 1.0) : vec3(1.0, 0.22, 0.55);
}
