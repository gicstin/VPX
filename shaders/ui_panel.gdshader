shader_type spatial;
render_mode unshaded, cull_back, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform sampler2D panel_texture : source_color, filter_linear, repeat_disable;
uniform float opacity = 1.0;
uniform bool video_glow = false;
uniform bool has_mipmaps = false;
uniform float glow_lod = 6.5;
uniform int stereo_layout = 0;
uniform float glass_strength = 0.0;
uniform vec3 accent_color : source_color = vec3(0.439, 0.788, 0.863);
uniform vec3 ambient_tint : source_color = vec3(0.0);
uniform float rim_sheen = 0.18;

varying flat vec3 v_glow;
varying flat vec3 v_rim_tint;

vec3 sample_video_ambient()
{
	vec2 vuv = vec2(stereo_layout == 1 ? 0.25 : 0.5, stereo_layout == 2 ? 0.25 : 0.5);
	if (has_mipmaps)
	{
		vec3 raw = sample_yuva_lod(vuv, glow_lod + 2.0).xyz;
		vec3 gamma_rgb = packed_rgb ? raw : yuv_to_rgb_gamma(raw);
		return max(video_to_linear(gamma_rgb), vec3(0.0));
	}
	vec2 span = vec2(stereo_layout == 1 ? 0.12 : 0.24, stereo_layout == 2 ? 0.12 : 0.24);
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 4; i++)
	{
		vec2 o = vec2((i & 1) == 0 ? -span.x : span.x, i < 2 ? -span.y : span.y);
		vec3 s = sample_yuva_lod(vuv + o, 0.0).xyz;
		acc += max(video_to_linear(packed_rgb ? s : yuv_to_rgb_gamma(s)), vec3(0.0));
	}
	return acc * 0.25;
}

vec3 capped_ambient(vec3 raw)
{
	vec3 c = max(raw, vec3(0.0));
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float c_max = max(max(c.r, c.g), c.b);
	float c_min = min(min(c.r, c.g), c.b);
	float sat = (c_max - c_min) / max(c_max, 0.001);
	float energy = max(luma, c_max * 0.5);
	float cap = mix(0.04, 0.42, sat);
	float compressed = energy > 0.001 ? (energy * cap) / (energy + cap) : 0.0;
	return energy > 0.001 ? c * (compressed / energy) : vec3(0.0);
}

void vertex()
{
	if (glass_strength > 0.001)
	{
		vec3 va = video_glow ? capped_ambient(sample_video_ambient()) : vec3(0.0);
		vec3 at = capped_ambient(ambient_tint);
		v_glow = (video_glow ? mix(at, va, 0.75) : at) * (0.045 * glass_strength);
		v_rim_tint = mix(vec3(1.0), accent_color, 0.12) * (rim_sheen * 0.07 * glass_strength);
	}
	else
	{
		v_glow = vec3(0.0);
		v_rim_tint = vec3(0.0);
	}
}

void fragment()
{
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 tex_sz = vec2(textureSize(panel_texture, 0));
	vec2 pdx = dx * tex_sz;
	vec2 pdy = dy * tex_sz;
	vec4 c;
	if (max(dot(pdx, pdx), dot(pdy, pdy)) > 1.8225)
	{
		vec2 sx = dx * 0.25;
		vec2 sy = dy * 0.25;
		c = (
			texture(panel_texture, UV + sx + sy) +
			texture(panel_texture, UV + sx - sy) +
			texture(panel_texture, UV - sx + sy) +
			texture(panel_texture, UV - sx - sy)
		) * 0.25;
	}
	else
	{
		c = texture(panel_texture, UV);
	}

	vec3 color = c.rgb;
	float interior = smoothstep(0.55, 0.92, c.a);
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	float surface_mask = (1.0 - smoothstep(0.008, 0.095, luma)) * interior;

	if (glass_strength > 0.001 && interior > 0.001)
	{
		color += v_glow * surface_mask;
		float f_v = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float fresnel = f_v * f_v * f_v;
		color += v_rim_tint * (fresnel * interior);
	}

	float inv_a = max(1.0 - c.a, 0.0);
	float panel_alpha = mix(c.a, 1.0 - inv_a * inv_a, interior);
	float inv_op = max(1.0 - opacity, 0.0);
	float eff_opacity = mix(opacity, 1.0 - inv_op * inv_op, smoothstep(0.4, 0.75, opacity));

	ALBEDO = color;
	ALPHA = panel_alpha * eff_opacity;
}
