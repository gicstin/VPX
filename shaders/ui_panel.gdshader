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

vec3 sample_video_ambient()
{
	vec3 acc = vec3(0.0);
	for (int y = 0; y < 3; y++)
	{
		for (int x = 0; x < 4; x++)
		{
			vec2 vuv = vec2((float(x) + 0.5) / 4.0, (float(y) + 0.5) / 3.0);
			if (stereo_layout == 1)
				vuv.x *= 0.5;
			else if (stereo_layout == 2)
				vuv.y *= 0.5;
			vec3 raw = sample_yuva_lod(vuv, glow_lod).xyz;
			vec3 gamma_rgb = packed_rgb ? raw : yuv_to_rgb_gamma(raw);
			acc += video_to_linear(gamma_rgb);
		}
	}
	return max(acc / 12.0, vec3(0.0));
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
	float interior = smoothstep(0.55, 0.92, c.a);
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	float surface_mask = (1.0 - smoothstep(0.06, 0.28, luma)) * interior;

	if (glass_strength > 0.001 && interior > 0.001)
	{
		vec3 glow = ambient_tint;
		if (video_glow)
			glow = mix(ambient_tint, sample_video_ambient(), 0.75);
		color += glow * (0.045 * glass_strength * surface_mask);

		float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
		vec3 rim_tint = mix(vec3(0.88, 0.94, 1.0), accent_color, 0.25);
		color += rim_tint * (fresnel * rim_sheen * 0.07) * glass_strength * interior;
	}

	ALBEDO = color;
	ALPHA = c.a * opacity;
}
