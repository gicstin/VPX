shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform float clock = 0.0;
uniform float wave_mode = 0.0;
uniform float lfe_energy = 0.0;
uniform int speaker_count = 0;
uniform vec4 speaker_data[16];
uniform vec3 accent_color = vec3(0.32, 0.65, 1.0);

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float ring_az = atan(-v_local.x, -v_local.z);
	vec3 col = mix(vec3(0.75, 0.86, 1.0), accent_color, 0.45) * 0.14;
	for (int i = 0; i < 16; i++) {
		if (i >= speaker_count) {
			break;
		}
		vec4 sp = speaker_data[i];
		if (sp.y <= 0.004) {
			continue;
		}
		float d = abs(atan(sin(ring_az - sp.x), cos(ring_az - sp.x)));
		vec3 tint = clamp(accent_color * (0.75 + sp.y * 0.65) + vec3(sp.z * 0.35, sp.y * 0.25, sp.w * 0.55), vec3(0.0), vec3(1.6));
		float rear_f = smoothstep(1.05, 2.2, abs(sp.x));
		tint = mix(tint, vec3(1.0, 0.45, 0.85), rear_f * 0.45);
		float glow = exp(-(d * d) / (0.26 * 0.26)) * sp.y;
		float sweep = (0.5 + 0.5 * sin(d * 7.0 - clock * 6.5)) * exp(-d * mix(1.15, 0.70, wave_mode)) * sp.y * mix(0.32, 0.72, wave_mode);
		float contrib = glow + sweep;
		if (abs(sp.x) > 1.05) {
			float pulse = (0.35 + 0.35 * wave_mode) * (0.72 + 0.28 * sin(clock * 8.0 - d * 4.0));
			if (abs(sp.x) > 2.95) {
				float dcl = abs(atan(sin(ring_az - 0.58), cos(ring_az - 0.58)));
				float dcr = abs(atan(sin(ring_az + 0.58), cos(ring_az + 0.58)));
				contrib += (exp(-(dcl * dcl) / (0.26 * 0.26)) + exp(-(dcr * dcr) / (0.26 * 0.26))) * 0.65 * sp.y * pulse;
			} else {
				float cue_az = sign(sp.x) * 0.58;
				float dc = abs(atan(sin(ring_az - cue_az), cos(ring_az - cue_az)));
				contrib += exp(-(dc * dc) / (0.26 * 0.26)) * sp.y * pulse;
			}
		}
		col += tint * contrib;
	}
	if (lfe_energy > 0.004) {
		float lfe_pulse = lfe_energy * (0.22 + 0.14 * sin(clock * 4.2));
		col += vec3(1.0, 0.56, 0.18) * lfe_pulse;
	}
	ALBEDO = col / (vec3(1.0) + col * 0.45);
}
