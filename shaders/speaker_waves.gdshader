shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform float clock = 0.0;
uniform float intensity = 0.85;
uniform vec3 accent_color = vec3(0.32, 0.65, 1.0);

varying vec2 local_uv;
varying vec4 v_custom;
varying vec4 v_bands;

void vertex() {
	local_uv = UV * 2.0 - 1.0;
	v_custom = INSTANCE_CUSTOM;
	v_bands = COLOR;
}

vec3 milk_palette(float t, vec3 bands, float is_lfe) {
	vec3 wave = vec3(0.55) + 0.45 * sin(vec3(1.13, 1.47, 1.91) * t + vec3(0.0, 2.09, 4.19));
	vec3 band_tint = vec3(
		0.45 + bands.x * 0.95 + bands.y * 0.25,
		0.35 + bands.y * 0.90 + bands.z * 0.35,
		0.40 + bands.z * 1.10 + bands.x * 0.15
	);
	vec3 lfe_tint = vec3(1.0, 0.56, 0.18);
	vec3 base = mix(accent_color * 0.45 + wave * 0.55, lfe_tint, is_lfe * 0.72);
	return clamp(base * band_tint, vec3(0.0), vec3(1.8));
}

void fragment() {
	float phase = v_custom.x;
	float kind = v_custom.y;
	float energy = v_custom.z;
	float is_lfe = v_custom.w;
	vec3 bands = v_bands.rgb;
	if (energy <= 0.004) {
		discard;
	}
	float r = length(local_uv);
	float ang = atan(local_uv.y, local_uv.x);
	float alpha = 0.0;
	vec3 col = milk_palette(clock * 0.8 + phase * 0.75 + ang * 0.5, bands, is_lfe);
	if (kind < 0.5) {
		float age = fract(phase);
		float target_r = mix(0.14, 0.94, age);
		float warp = sin(ang * 3.0 + clock * 2.4 + phase * 6.283185) * (0.04 + 0.11 * bands.y);
		warp += sin(ang * 5.0 - clock * 3.3 + phase * 9.0) * (0.02 + 0.07 * bands.z);
		float d = abs(r - (target_r + warp));
		float width = mix(0.045, 0.018, age) + energy * 0.024;
		float ring = exp(-(d * d) / max(width * width, 0.0001));
		float fade = sin(age * 3.14159265) * (1.0 - smoothstep(0.75, 1.0, r));
		alpha = ring * fade * (0.35 + energy * 0.95) * intensity;
	} else {
		float swirl = ang + r * (2.6 + bands.y * 2.2) - phase;
		float lobes = 0.5 + 0.5 * sin(swirl * 3.0 + sin(r * 7.0 - clock * 2.2) * (0.8 + bands.x * 1.8));
		float core = pow(lobes, 3.0);
		float env = smoothstep(0.06, 0.24, r) * (1.0 - smoothstep(0.55, 0.98, r));
		float pulse = 0.5 + 0.5 * sin(clock * 4.5 + phase * 2.0);
		alpha = core * env * (0.28 + energy * 0.85) * (0.75 + 0.25 * pulse) * intensity;
		col = mix(col, milk_palette(swirl * 0.35 + clock, bands, is_lfe), 0.55);
	}
	if (alpha <= 0.004) {
		discard;
	}
	ALBEDO = col * alpha;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
