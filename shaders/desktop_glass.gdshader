shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur_radius = 10.0;
uniform float glass_strength = 1.0;
uniform float backdrop_mix = 0.26;
uniform vec3 accent_color : source_color = vec3(0.439, 0.788, 0.863);
uniform vec3 ambient_tint : source_color = vec3(0.0);
uniform float rim_sheen = 0.14;

varying flat vec3 v_rim_tint;

void vertex()
{
	v_rim_tint = mix(vec3(1.0), accent_color, 0.12);
}

vec3 frosted_backdrop(vec2 suv, vec2 px)
{
	vec2 r = px * (blur_radius * 1.15);
	vec3 sum = textureLod(screen_tex, suv + vec2(r.x, r.y), 2.6).rgb;
	sum += textureLod(screen_tex, suv + vec2(-r.x, r.y), 2.6).rgb;
	sum += textureLod(screen_tex, suv + vec2(r.x, -r.y), 2.6).rgb;
	sum += textureLod(screen_tex, suv + vec2(-r.x, -r.y), 2.6).rgb;
	return sum * 0.25;
}

vec3 dark_glass_tint(vec3 bg, float bg_luma)
{
	float bg_max = max(max(bg.r, bg.g), bg.b);
	float bg_min = min(min(bg.r, bg.g), bg.b);
	float bg_sat = (bg_max - bg_min) / max(bg_max, 0.001);
	float energy = max(bg_luma, bg_max * 0.5);
	float cap = mix(0.09, 0.22, bg_sat);
	float compressed = energy > 0.001 ? (energy * cap) / (energy + cap) : 0.0;
	return energy > 0.001 ? bg * (compressed / energy) : vec3(0.0);
}

void fragment()
{
	vec4 ui = texture(TEXTURE, UV);
	float mask = ui.a;
	if (mask <= 0.002)
	{
		COLOR = vec4(0.0);
	}
	else
	{
		float mod_alpha = COLOR.a / max(mask, 0.0001);
		vec3 color = ui.rgb;
		float luma = dot(color, vec3(0.299, 0.587, 0.114));
		float surface_mask = 1.0 - smoothstep(0.09, 0.34, luma);
		float out_mask = mask;

		if (glass_strength > 0.001)
		{
			float frost = clamp(((1.0 - mask) * 0.35 + backdrop_mix) * surface_mask, 0.0, 0.38) * glass_strength;
			if (frost > 0.002)
			{
				vec3 bg = clamp(frosted_backdrop(SCREEN_UV, SCREEN_PIXEL_SIZE), vec3(0.0), vec3(1.0));
				float bg_luma = dot(bg, vec3(0.299, 0.587, 0.114));
				vec3 glass_bg = dark_glass_tint(bg, bg_luma);
				color += (glass_bg + ambient_tint * 0.14) * frost;
				float interior = smoothstep(0.68, 0.85, mask);
				float bright_guard = smoothstep(0.18, 0.55, bg_luma);
				out_mask = mix(mask, max(mask, 0.97), interior * bright_guard * glass_strength);
			}

			vec2 px = TEXTURE_PIXEL_SIZE;
			if (UV.y < px.y * 22.0 || UV.x < px.x * 16.0 || UV.x > 1.0 - px.x * 16.0)
			{
				float top_bevel = (1.0 - smoothstep(0.0, px.y * 22.0, UV.y)) * smoothstep(0.0, px.x * 16.0, UV.x) * (1.0 - smoothstep(1.0 - px.x * 16.0, 1.0, UV.x));
				float edge_x = 1.0 - smoothstep(0.0, px.x * 16.0, min(UV.x, 1.0 - UV.x));
				color += v_rim_tint * (top_bevel * rim_sheen + edge_x * rim_sheen * 0.25) * glass_strength * smoothstep(0.65, 0.98, mask);
			}
		}

		COLOR = vec4(color, out_mask * mod_alpha);
	}
}
