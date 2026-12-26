shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform int stereo_layout = 0;
uniform float glow_lod = 8.0;
uniform bool has_mipmaps = false;

vec3 sample_linear_rgb(vec2 uv, float lod)
{
	vec3 s = sample_yuva_lod(uv, lod).xyz;
	return video_to_linear(packed_rgb ? s : yuv_to_rgb_gamma(s));
}

void fragment()
{
	vec2 uv = UV;
	vec2 eye_max = vec2(1.0);
	if (stereo_layout == 1)
	{
		uv.x *= 0.5;
		eye_max.x = 0.5;
	}
	else if (stereo_layout == 2)
	{
		uv.y *= 0.5;
		eye_max.y = 0.5;
	}
	if (has_mipmaps)
	{
		COLOR = vec4(sample_linear_rgb(uv, glow_lod), 1.0);
	}
	else
	{
		vec2 half_step = eye_max * vec2(1.0 / 16.0, 0.125);
		vec2 lo = vec2(0.001);
		vec2 hi = eye_max - vec2(0.001);
		vec3 acc = sample_linear_rgb(clamp(uv + vec2(-half_step.x, -half_step.y), lo, hi), 0.0);
		acc += sample_linear_rgb(clamp(uv + vec2(half_step.x, -half_step.y), lo, hi), 0.0);
		acc += sample_linear_rgb(clamp(uv + vec2(-half_step.x, half_step.y), lo, hi), 0.0);
		acc += sample_linear_rgb(clamp(uv + vec2(half_step.x, half_step.y), lo, hi), 0.0);
		COLOR = vec4(acc * 0.25, 1.0);
	}
}
