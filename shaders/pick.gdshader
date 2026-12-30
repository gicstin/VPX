shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform vec2 sample_uv = vec2(0.5);

void fragment()
{
	vec4 yuva = sample_yuva_lod(sample_uv, 0.0);
	vec3 gamma = packed_rgb ? yuva.xyz : yuv_to_rgb_gamma(yuva.xyz);
	COLOR = vec4(linear_to_srgb(video_to_linear(gamma)), 1.0);
}
