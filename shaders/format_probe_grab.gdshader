shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform int picture_source = 0;
uniform sampler2DArray tile_y : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray tile_cb : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray tile_cr : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tile_geometry = vec4(1.0, 1.0, 0.0, 1.0);
uniform int tile_count = 1;
uniform bool rgb_planes = false;
uniform bool has_mipmaps = false;

vec3 grab_tile_planes(vec2 uv)
{
	float x = uv.x * tile_geometry.x;
	float tile = clamp(floor(x / max(tile_geometry.y, 1.0)), 0.0, float(max(tile_count - 1, 0)));
	vec3 coord = vec3((x - tile * tile_geometry.y + tile_geometry.z) / max(tile_geometry.w, 1.0), uv.y, tile);
	return vec3(textureLod(tile_y, coord, 1.0).r, textureLod(tile_cb, coord, 1.0).r, textureLod(tile_cr, coord, 1.0).r);
}

vec3 grab_video(vec2 uv)
{
	return packed_rgb ? sample_yuva_lod(uv, 1.0).xyz : yuv_to_rgb_gamma(sample_yuv_lod(uv, 1.0));
}

void fragment()
{
	vec3 rgb;
	if (picture_source == 1)
	{
		vec3 planes = grab_tile_planes(UV);
		rgb = rgb_planes ? planes : yuv_to_rgb_gamma(planes);
	}
	else if (!has_mipmaps)
	{
		vec2 d = fwidth(UV) * 0.25;
		rgb = (grab_video(clamp(UV + vec2(-d.x, -d.y), vec2(0.0), vec2(1.0))) +
			grab_video(clamp(UV + vec2(d.x, -d.y), vec2(0.0), vec2(1.0))) +
			grab_video(clamp(UV + vec2(-d.x, d.y), vec2(0.0), vec2(1.0))) +
			grab_video(clamp(UV + vec2(d.x, d.y), vec2(0.0), vec2(1.0)))) * 0.25;
	}
	else
	{
		rgb = grab_video(UV);
	}
	if (transfer_function != 0)
	{
		rgb = linear_to_srgb(video_to_linear(rgb));
	}
	COLOR = vec4(clamp(rgb, 0.0, 1.0), 1.0);
}
