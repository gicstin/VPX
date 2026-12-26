shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_front, depth_draw_opaque;

#include "res://shaders/yuv.gdshaderinc"

uniform int picture_source = 0;
uniform sampler2DArray tile_y : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray tile_cb : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray tile_cr : filter_linear_mipmap_anisotropic, repeat_disable;
uniform samplerCube cube_y : filter_linear_mipmap_anisotropic;
uniform samplerCube cube_cb : filter_linear_mipmap_anisotropic;
uniform samplerCube cube_cr : filter_linear_mipmap_anisotropic;
uniform vec4 tile_geometry = vec4(1.0, 1.0, 0.0, 1.0);
uniform int tile_count = 1;
uniform vec2 picture_size = vec2(1.0);
uniform bool rgb_planes = false;
uniform float scene_yaw = 0.0;
uniform float scene_brightness = 1.0;

varying vec3 local_position;

vec2 equirect_uv(vec3 d)
{
	float u = 0.5 + atan(d.x, -d.z) / (2.0 * PI);
	float v = 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI;
	return vec2(u, v);
}

vec3 tile_coord(vec2 uv)
{
	float x = fract(uv.x) * tile_geometry.x;
	float tile = clamp(floor(x / tile_geometry.y), 0.0, float(tile_count - 1));
	return vec3((x - tile * tile_geometry.y + tile_geometry.z) / tile_geometry.w, clamp(uv.y, 0.0, 1.0), tile);
}

vec3 sample_tiles(vec3 coord, vec2 gx, vec2 gy)
{
	return vec3(textureGrad(tile_y, coord, gx, gy).r, textureGrad(tile_cb, coord, gx, gy).r, textureGrad(tile_cr, coord, gx, gy).r);
}

vec3 sample_cube(vec3 q, vec3 qx, vec3 qy)
{
	return vec3(textureGrad(cube_y, q, qx, qy).r, textureGrad(cube_cb, q, qx, qy).r, textureGrad(cube_cr, q, qx, qy).r);
}

vec3 planes_to_linear(vec3 planes)
{
	return video_to_linear(rgb_planes ? planes : yuv_to_rgb_gamma(planes));
}

vec3 sample_picture_linear(vec3 q, vec3 qx, vec3 qy, vec2 uv, vec2 gx, vec2 gy)
{
	const vec2 SUBSAMPLES[4] = vec2[](vec2(0.125, 0.375), vec2(-0.375, 0.125), vec2(0.375, -0.125), vec2(-0.125, -0.375));
	if (picture_source == 2)
	{
		float max_q = max(abs(q.x), max(abs(q.y), abs(q.z)));
		float cube_scale = picture_size.y * 0.5 / max(max_q, 0.57735);
		if (max(dot(qx, qx), dot(qy, qy)) * cube_scale * cube_scale > 0.56)
		{
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 4; i++)
				acc += planes_to_linear(sample_cube(q + qx * SUBSAMPLES[i].x + qy * SUBSAMPLES[i].y, qx * 0.5, qy * 0.5));
			return acc * 0.25;
		}
		return planes_to_linear(sample_cube(q, qx, qy));
	}
	vec2 scale = vec2(tile_geometry.x / tile_geometry.w, 1.0);
	vec2 px = gx * picture_size;
	vec2 py = gy * picture_size;
	if (max(dot(px, px), dot(py, py)) > 0.56)
	{
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 4; i++)
			acc += planes_to_linear(sample_tiles(tile_coord(uv + gx * SUBSAMPLES[i].x + gy * SUBSAMPLES[i].y), gx * scale * 0.5, gy * scale * 0.5));
		return acc * 0.25;
	}
	return planes_to_linear(sample_tiles(tile_coord(uv), gx * scale, gy * scale));
}

vec3 dither_dome(vec3 c, vec2 coord)
{
	float n = fract(52.9829189 * fract(dot(coord, vec2(0.06711056, 0.00583715))));
	float t = n * 2.0 - 1.0;
	float tri = sign(t) * (1.0 - sqrt(1.0 - abs(t)));
	vec3 slope = max(vec3(1.0 / 12.92), 2.2 * sqrt(max(c, vec3(0.0))));
	return max(c + slope * (tri * (1.0 / 255.0)) * step(vec3(1e-6), c), vec3(0.0));
}

void vertex()
{
	vec3 lp = VERTEX;
	if (abs(scene_yaw) > 0.0001)
	{
		float c = cos(scene_yaw);
		float s = sin(scene_yaw);
		lp = vec3(lp.x * c + lp.z * s, lp.y, -lp.x * s + lp.z * c);
	}
	local_position = lp;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
}

void fragment()
{
	vec3 direction = normalize(local_position);
	if (picture_source == 0)
	{
		float horizon = smoothstep(-0.35, 0.55, direction.y);
		vec3 ground = vec3(0.015, 0.016, 0.022);
		vec3 sky = vec3(0.032, 0.038, 0.055);
		ALBEDO = dither_dome(mix(ground, sky, horizon) * scene_brightness, FRAGCOORD.xy);
	}
	else if (picture_source == 2)
	{
		vec3 q = vec3(direction.x, direction.y, -direction.z);
		vec3 qx = dFdx(q);
		vec3 qy = dFdy(q);
		vec3 raw = sample_picture_linear(q, qx, qy, vec2(0.0), vec2(0.0), vec2(0.0));
		ALBEDO = dither_dome(raw * scene_brightness, FRAGCOORD.xy);
	}
	else
	{
		vec2 uv = equirect_uv(direction);
		vec2 gx = dFdx(uv);
		vec2 gy = dFdy(uv);
		gx.x -= round(gx.x);
		gy.x -= round(gy.x);
		vec3 raw = sample_picture_linear(vec3(0.0), vec3(0.0), vec3(0.0), uv, gx, gy);
		ALBEDO = dither_dome(raw * scene_brightness, FRAGCOORD.xy);
	}
}
