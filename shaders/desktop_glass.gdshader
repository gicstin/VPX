shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_radius = 10.0;
uniform float glass_strength = 1.0;
uniform float backdrop_mix = 0.26;
uniform vec2 pointer_uv = vec2(-1.0, -1.0);
uniform float pointer_glow = 0.0;
uniform vec2 rect_aspect = vec2(1.6, 1.0);
uniform vec3 accent_color : source_color = vec3(0.439, 0.788, 0.863);
uniform vec3 ambient_tint : source_color = vec3(0.0);
uniform float rim_sheen = 0.14;

vec3 frosted_backdrop(vec2 suv, vec2 px)
{
	vec2 r = px * (blur_radius * 1.35);
	vec3 sum = textureLod(screen_tex, suv + vec2(r.x, r.y), 2.8).rgb;
	sum += textureLod(screen_tex, suv + vec2(-r.x, r.y), 2.8).rgb;
	sum += textureLod(screen_tex, suv + vec2(r.x, -r.y), 2.8).rgb;
	sum += textureLod(screen_tex, suv + vec2(-r.x, -r.y), 2.8).rgb;
	return sum * 0.25;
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

		if (glass_strength > 0.001)
		{
			float frost = clamp((1.0 - mask) * 0.85 + backdrop_mix * surface_mask, 0.0, 0.42) * glass_strength;
			if (frost > 0.002)
			{
				vec3 bg = frosted_backdrop(SCREEN_UV, SCREEN_PIXEL_SIZE);
				color = mix(color, bg * 0.88 + color * 0.35 + ambient_tint * 0.14, frost);
			}

			float top_bevel = smoothstep(0.022, 0.0, UV.y) * smoothstep(0.0, 0.015, UV.x) * smoothstep(1.0, 0.985, UV.x);
			float edge_x = smoothstep(0.016, 0.0, min(UV.x, 1.0 - UV.x));
			vec3 rim_tint = mix(vec3(0.86, 0.94, 1.0), accent_color, 0.28);
			color += rim_tint * (top_bevel * rim_sheen + edge_x * rim_sheen * 0.25) * glass_strength;
		}

		if (pointer_glow > 0.001 && pointer_uv.x >= 0.0 && pointer_uv.y >= 0.0)
		{
			vec2 delta = (UV - pointer_uv) * rect_aspect;
			float dist = length(delta);
			float halo = exp(-dist * dist * 18.0);
			color += accent_color * (halo * 0.10 * surface_mask) * pointer_glow;
		}

		COLOR = vec4(color, clamp(mask * 1.08, 0.0, 1.0) * mod_alpha);
	}
}
