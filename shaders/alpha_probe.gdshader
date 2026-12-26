shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform vec2 jitter = vec2(0.0);

const int GRID = 40;
const int TILES = 20;
const int TILE_STEP = 2;

vec2 packed_alpha_uv(vec2 uv)
{
	float x = uv.x < 0.5 ? 0.4 * uv.x + 0.4 : fract(0.4 * uv.x + 0.7);
	return vec2(x, fract(0.4 * uv.y + 0.8));
}

vec3 classify(vec2 uv)
{
	vec4 yuva = sample_yuva_lod(uv, 1.0);
	vec3 rgb = packed_rgb ? yuva.xyz : yuv_to_rgb_gamma(yuva.xyz);
	float lo = min(rgb.r, min(rgb.g, rgb.b));
	float hi = max(rgb.r, max(rgb.g, rgb.b));
	bool black = hi < 0.15;
	bool red = rgb.r > 0.35 && rgb.g < 0.3 && rgb.b < 0.3;
	bool white = lo > 0.6;
	bool mask = !black && (red || white);
	return vec3(mask ? 1.0 : 0.0, black ? 1.0 : 0.0, (!mask && !black) ? 1.0 : 0.0);
}

void fragment()
{
	int tx = clamp(int(UV.x * float(TILES)), 0, TILES - 1);
	int ty = clamp(int(UV.y * float(TILES)), 0, TILES - 1);
	int l_mask = 0;
	int l_other = 0;
	int r_mask = 0;
	int r_other = 0;
	int both = 0;
	int either = 0;
	int count = 0;
	for (int dy = 0; dy < TILE_STEP; dy++)
	{
		for (int dx = 0; dx < TILE_STEP; dx++)
		{
			int i = tx * TILE_STEP + dx;
			int j = ty * TILE_STEP + dy;
			vec2 eye = (vec2(float(i), float(j)) + 0.5 + jitter) / float(GRID);
			vec2 g = eye * 2.0 - 1.0;
			if (dot(g, g) > 1.0)
				continue;
			vec3 l = classify(packed_alpha_uv(vec2(eye.x * 0.5, eye.y)));
			vec3 r = classify(packed_alpha_uv(vec2(0.5 + eye.x * 0.5, eye.y)));
			l_mask += int(l.x > 0.5);
			l_other += int(l.z > 0.5);
			r_mask += int(r.x > 0.5);
			r_other += int(r.z > 0.5);
			both += int(l.x > 0.5 && r.x > 0.5);
			either += int(l.x > 0.5 || r.x > 0.5);
			count += 1;
		}
	}
	COLOR = vec4(
		float(count * 25 + l_mask * 5 + l_other) / 255.0,
		float(r_mask * 5 + r_other) / 255.0,
		float(both * 5 + either) / 255.0,
		1.0
	);
}
