shader_type spatial;
render_mode unshaded, cull_back, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform sampler2D panel_texture : source_color, filter_linear;
uniform float opacity = 1.0;
uniform bool video_glow = false;
uniform float glow_lod = 6.5;
uniform int stereo_layout = 0;
uniform float glass_strength = 0.0;
uniform vec2 pointer_uv = vec2(-1.0, -1.0);
uniform float pointer_glow = 0.0;
uniform vec2 panel_aspect = vec2(1.62, 1.0);
uniform vec3 accent_color : source_color = vec3(0.439, 0.788, 0.863);
uniform vec3 ambient_tint : source_color = vec3(0.0);
uniform float rim_sheen = 0.18;

vec3 sample_video_ambient(vec2 uv)
{
	vec2 vuv = clamp(uv, vec2(0.04), vec2(0.96));
	if (stereo_layout == 1)
		vuv.x *= 0.5;
	else if (stereo_layout == 2)
		vuv.y *= 0.5;
	vec2 spread = vec2(0.06, 0.06);
	vec3 s = (
		yuv_to_rgb_gamma(sample_yuva_lod(vuv + vec2(-spread.x, -spread.y), glow_lod).xyz) +
		yuv_to_rgb_gamma(sample_yuva_lod(vuv + vec2(spread.x, -spread.y), glow_lod).xyz) +
		yuv_to_rgb_gamma(sample_yuva_lod(vuv + vec2(-spread.x, spread.y), glow_lod).xyz) +
		yuv_to_rgb_gamma(sample_yuva_lod(vuv + vec2(spread.x, spread.y), glow_lod).xyz)
	) * 0.25;
	return max(s, vec3(0.0));
}

void fragment()
{
	vec2 dx = dFdx(UV) * 0.25;
	vec2 dy = dFdy(UV) * 0.25;
	vec4 c = (
		texture(panel_texture, UV + dx + dy) +
		texture(panel_texture, UV + dx - dy) +
		texture(panel_texture, UV - dx + dy) +
		texture(panel_texture, UV - dx - dy)
	) * 0.25;

	vec3 color = c.rgb;
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	float surface_mask = 1.0 - smoothstep(0.08, 0.34, luma);

	if (glass_strength > 0.001)
	{
		vec3 glow = ambient_tint;
		if (video_glow)
			glow = mix(ambient_tint, sample_video_ambient(UV), 0.85);
		color += glow * (0.17 * glass_strength * surface_mask);

		float top_bevel = smoothstep(0.032, 0.0, UV.y) * smoothstep(0.0, 0.015, UV.x) * smoothstep(1.0, 0.985, UV.x);
		float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.4);
		vec3 rim_tint = mix(vec3(0.88, 0.94, 1.0), accent_color, 0.25);
		color += rim_tint * (top_bevel * 0.085 + fresnel * rim_sheen * 0.45) * glass_strength;
	}

	if (pointer_glow > 0.001 && pointer_uv.x >= 0.0 && pointer_uv.y >= 0.0)
	{
		vec2 delta = (UV - pointer_uv) * panel_aspect;
		float dist = length(delta);
		float halo = exp(-dist * dist * 16.0);
		float core = exp(-dist * dist * 110.0);
		color += accent_color * (halo * 0.11 * surface_mask + core * 0.055) * pointer_glow;
	}

	ALBEDO = color;
	ALPHA = c.a * opacity;
}
