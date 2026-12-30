#include "res://shaders/yuv.gdshaderinc"

uniform int projection = 0;
uniform int stereo_layout = 0;
uniform bool swap_eyes = false;
uniform bool single_eye = false;
uniform float fisheye_fov = 180.0;
uniform float brightness = 1.0;
uniform float sharpness = 0.0;
uniform float gamma = 1.0;
uniform float saturation = 1.0;
uniform int background_mode = 0;
uniform vec3 cut_color : source_color = vec3(0.0, 0.12, 0.24);
uniform bool cut_enabled = false;
uniform bool cut_invert = false;
uniform float cut_similarity = 0.08;
uniform float cut_feather = 0.08;
uniform float edge_fade = 0.04;
uniform float menu_dim = 1.0;
uniform float visualizer_media_dim = 1.0;
uniform int alpha_mask = 0;
uniform float mask_threshold = 0.5;
uniform float mask_trim = 0.0;
uniform float mask_darken = 2.0;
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
uniform float flat_curve = 0.0;
uniform float stereo_depth = 0.0;
uniform float stereo_vertical = 0.0;
uniform float picture_zoom = 1.0;
uniform vec3 zoom_forward = vec3(0.0, 0.0, -1.0);
uniform int flat_repeat = 1;
uniform float flat_rotation = 0.0;
uniform float flat_source_aspect = 1.777778;
uniform bool flat_flip_h = false;
uniform bool flat_flip_v = false;
uniform vec2 photo_pan = vec2(0.0);
uniform vec2 flat_angles = vec2(60.0, 34.0);
uniform mat3 content_rotation = mat3(1.0);
uniform float equirect_fov = 180.0;
uniform float eye_roll = 0.0;
uniform vec2 lens_k = vec2(0.0);
uniform vec4 crop = vec4(0.0);
uniform float cube_padding = 0.0;
uniform vec2 deband = vec2(0.0);
uniform float frame_seed = 0.0;
uniform bool has_mipmaps = false;
uniform bool direction_identity = false;
instance uniform int layer_output = 0;
instance uniform int layer_eye = 0;
instance uniform vec4 layer_angles = vec4(0.0);

varying vec3 local_position;


vec2 equirect_uv(vec3 d)
{
	float u = 0.5 + atan(d.x, -d.z) / (2.0 * PI);
	float v = 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI;
	return vec2(u, v);
}

vec3 adjust_direction(vec3 d, float eye_sign)
{
	if (abs(picture_zoom - 1.0) > 0.0001)
	{
		vec3 center = (projection == 1 || projection == 4 || projection == 5) ? normalize(zoom_forward) : vec3(0.0, 0.0, -1.0);
		float cosine = clamp(dot(d, center), -1.0, 1.0);
		vec3 tangent = d - center * cosine;
		float zoom = max(picture_zoom, 0.01);
		float denominator = max(zoom * zoom * (1.0 + cosine) + 1.0 - cosine, 0.00001);
		float zoomed_cosine = (zoom * zoom * (1.0 + cosine) - 1.0 + cosine) / denominator;
		d = center * zoomed_cosine + tangent * (2.0 * zoom / denominator);
	}
	if (abs(eye_roll) > 0.0001)
	{
		float roll = radians(eye_roll) * 0.5 * eye_sign;
		float cr = cos(roll);
		float sr = sin(roll);
		d = vec3(d.x * cr - d.y * sr, d.x * sr + d.y * cr, d.z);
	}
	if (abs(stereo_depth) > 0.0001)
	{
		float yaw = radians(stereo_depth) * 0.5 * eye_sign;
		float cy = cos(yaw);
		float sy = sin(yaw);
		d = vec3(d.x * cy + d.z * sy, d.y, -d.x * sy + d.z * cy);
	}
	if (abs(stereo_vertical) > 0.0001)
	{
		float pitch = radians(stereo_vertical) * 0.5 * eye_sign;
		float cp = cos(pitch);
		float sp = sin(pitch);
		d = vec3(d.x, d.y * cp - d.z * sp, d.y * sp + d.z * cp);
	}
	return content_rotation * d;
}

vec2 adjust_flat(vec2 uv, float eye_sign)
{
	uv = 0.5 + (uv - 0.5) / max(picture_zoom, 0.01);
	uv += photo_pan;
	uv.x -= stereo_depth * 0.5 * eye_sign / max(flat_angles.x, 1.0);
	uv.y += stereo_vertical * 0.5 * eye_sign / max(flat_angles.y, 1.0);
	if (abs(eye_roll) > 0.0001)
	{
		float roll = radians(eye_roll) * 0.5 * eye_sign;
		float cr = cos(roll);
		float sr = sin(roll);
		vec2 centered = (uv - 0.5) * flat_angles;
		centered = vec2(centered.x * cr + centered.y * sr, -centered.x * sr + centered.y * cr);
		uv = 0.5 + centered / max(flat_angles, vec2(1.0));
	}
	if (flat_flip_h)
		uv.x = 1.0 - uv.x;
	if (flat_flip_v)
		uv.y = 1.0 - uv.y;
	if (abs(flat_rotation) > 0.001)
	{
		float theta = radians(flat_rotation);
		float c = cos(theta);
		float s = sin(theta);
		float src_a = max(flat_source_aspect, 0.05);
		float w_rot = src_a * abs(c) + abs(s);
		float h_rot = src_a * abs(s) + abs(c);
		vec2 q = (uv - 0.5) * vec2(w_rot, h_rot);
		vec2 src = vec2(q.x * c + q.y * s, -q.x * s + q.y * c);
		uv = 0.5 + vec2(src.x / src_a, src.y);
	}
	return uv;
}

int cube_face(vec3 d)
{
	vec3 a = abs(d);
	if (a.x >= a.y && a.x >= a.z)
		return d.x > 0.0 ? 0 : 1;
	if (a.y >= a.z)
		return d.y > 0.0 ? 2 : 3;
	return d.z < 0.0 ? 4 : 5;
}

void cube_face_basis(int face, bool eac, out vec3 n, out vec3 u, out vec3 v, out vec2 cell)
{
	if (eac)
	{
		if (face == 0) { n = vec3(1.0, 0.0, 0.0); u = vec3(0.0, 0.0, 1.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(2.0, 0.0); }
		else if (face == 1) { n = vec3(-1.0, 0.0, 0.0); u = vec3(0.0, 0.0, -1.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(0.0, 0.0); }
		else if (face == 2) { n = vec3(0.0, 1.0, 0.0); u = vec3(0.0, 0.0, -1.0); v = vec3(-1.0, 0.0, 0.0); cell = vec2(2.0, 1.0); }
		else if (face == 3) { n = vec3(0.0, -1.0, 0.0); u = vec3(0.0, 0.0, 1.0); v = vec3(-1.0, 0.0, 0.0); cell = vec2(0.0, 1.0); }
		else if (face == 4) { n = vec3(0.0, 0.0, -1.0); u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(1.0, 0.0); }
		else { n = vec3(0.0, 0.0, 1.0); u = vec3(0.0, 1.0, 0.0); v = vec3(-1.0, 0.0, 0.0); cell = vec2(1.0, 1.0); }
	}
	else
	{
		if (face == 0) { n = vec3(1.0, 0.0, 0.0); u = vec3(0.0, 0.0, 1.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(0.0, 0.0); }
		else if (face == 1) { n = vec3(-1.0, 0.0, 0.0); u = vec3(0.0, 0.0, -1.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(1.0, 0.0); }
		else if (face == 2) { n = vec3(0.0, 1.0, 0.0); u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, 0.0, 1.0); cell = vec2(2.0, 0.0); }
		else if (face == 3) { n = vec3(0.0, -1.0, 0.0); u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, 0.0, -1.0); cell = vec2(0.0, 1.0); }
		else if (face == 4) { n = vec3(0.0, 0.0, -1.0); u = vec3(1.0, 0.0, 0.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(1.0, 1.0); }
		else { n = vec3(0.0, 0.0, 1.0); u = vec3(-1.0, 0.0, 0.0); v = vec3(0.0, -1.0, 0.0); cell = vec2(2.0, 1.0); }
	}
}

vec2 cube_face_uv(vec3 d, int face, bool eac)
{
	vec3 n;
	vec3 u;
	vec3 v;
	vec2 cell;
	cube_face_basis(face, eac, n, u, v, cell);
	float depth = max(dot(d, n), 1e-5);
	vec2 st = vec2(dot(d, u), dot(d, v)) / depth;
	if (eac)
		st = atan(st) * (4.0 / PI);
	vec2 local = clamp(st * 0.5 + 0.5, 0.0, 1.0);
	local = cube_padding + local * (1.0 - 2.0 * cube_padding);
	return (cell + local) / vec2(3.0, 2.0);
}

void cube_face_grad(vec3 d, int face, bool eac, out vec2 gx, out vec2 gy)
{
	vec3 n;
	vec3 u;
	vec3 v;
	vec2 cell;
	cube_face_basis(face, eac, n, u, v, cell);
	float inv_depth = 1.0 / max(dot(d, n), 1e-5);
	vec2 st = vec2(dot(d, u), dot(d, v)) * inv_depth;
	vec3 ddx = dFdx(d);
	vec3 ddy = dFdy(d);
	vec2 dst_x = (vec2(dot(ddx, u), dot(ddx, v)) - st * dot(ddx, n)) * inv_depth;
	vec2 dst_y = (vec2(dot(ddy, u), dot(ddy, v)) - st * dot(ddy, n)) * inv_depth;
	vec2 scale = vec2(0.5 * (1.0 - 2.0 * cube_padding)) / vec2(3.0, 2.0);
	if (eac)
		scale *= (4.0 / PI) / (vec2(1.0) + st * st);
	gx = dst_x * scale;
	gy = dst_y * scale;
}

float fisheye_radius(float theta, float inv_half_fov)
{
	float x = theta * inv_half_fov;
	if (lens_k.x == 0.0 && lens_k.y == 0.0)
		return 0.5 * x;
	float x2 = x * x;
	float shaped = x * (1.0 + lens_k.x * x2 + lens_k.y * x2 * x2);
	return 0.5 * shaped / max(1.0 + lens_k.x + lens_k.y, 0.05);
}

vec2 project(vec3 d, vec2 mesh_uv, out float out_theta, out float out_inv_half_fov)
{
	out_theta = 0.0;
	out_inv_half_fov = 0.0;
	if (projection == 0)
		return mesh_uv;
	if (projection == 1)
		return equirect_uv(d);
	if (projection == 2)
	{
		vec2 e = equirect_uv(d);
		return vec2(0.5 + (e.x - 0.5) * 360.0 / max(equirect_fov, 1.0), e.y);
	}
	if (projection == 4 || projection == 5)
		return cube_face_uv(d, cube_face(d), projection == 4);
	out_theta = acos(clamp(-d.z, -1.0, 1.0));
	out_inv_half_fov = 1.0 / max(radians(fisheye_fov) * 0.5, 0.0001);
	float r = fisheye_radius(out_theta, out_inv_half_fov);
	float xy_len_sq = dot(d.xy, d.xy);
	vec2 dir2 = xy_len_sq > 1e-12 ? d.xy * inversesqrt(xy_len_sq) : vec2(1.0, 0.0);
	return vec2(0.5 + r * dir2.x, 0.5 - r * dir2.y);
}

float coverage(vec2 uv, float theta, float inv_half_fov)
{
	if (projection == 0)
	{
		bool rotated_single = abs(flat_rotation) > 0.001 && flat_repeat <= 1;
		vec2 fw = vec2(1.0);
		if (rotated_single)
			fw = max(fwidth(uv), vec2(1e-5));
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)
			return 0.0;
		float aa = 1.0;
		if (rotated_single)
		{
			vec2 d = min(uv, 1.0 - uv) / fw;
			aa = clamp(min(d.x, d.y), 0.0, 1.0);
		}
		if (edge_fade < 0.0001)
			return aa;
		float f = edge_fade;
		return aa * smoothstep(0.0, f, uv.x) * smoothstep(0.0, f, uv.y)
			* smoothstep(0.0, f, 1.0 - uv.x) * smoothstep(0.0, f, 1.0 - uv.y);
	}
	if (projection == 2 && (uv.x < 0.0 || uv.x > 1.0))
		return 0.0;
	if (projection == 3)
	{
		float rim = 1.0 - theta * inv_half_fov;
		return smoothstep(0.0, max(edge_fade, 0.0001), rim);
	}
	if (projection == 1 || projection >= 4 || edge_fade < 0.0001)
		return 1.0;
	float f = edge_fade;
	return smoothstep(0.0, f, uv.x) * smoothstep(0.0, f, uv.y)
		* smoothstep(0.0, f, 1.0 - uv.x) * smoothstep(0.0, f, 1.0 - uv.y);
}

float key_alpha(vec3 linear_color)
{
	if (!cut_enabled)
		return 1.0;
	float dist = distance(linear_color, cut_color);
	float a = smoothstep(cut_similarity, cut_similarity + max(cut_feather, 0.0001), dist);
	return cut_invert ? 1.0 - a : a;
}

vec3 soft_clip(vec3 c, float strength)
{
	float knee = mix(1.0, 0.8, clamp(strength, 0.0, 1.0));
	float peak = max(max(c.r, c.g), c.b);
	if (peak <= knee)
		return c;
	float headroom = max(1.0 - knee, 0.001);
	float compressed = knee + headroom * (1.0 - exp(-(peak - knee) / headroom));
	return c * (compressed / peak);
}

vec3 grade(vec3 linear_color)
{
	vec3 c = linear_color;
	if (abs(saturation - 1.0) > 0.001)
	{
		float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
		c = max(mix(vec3(luma), c, saturation), vec3(0.0));
	}
	if (abs(gamma - 1.0) > 0.001)
		c = pow(max(c, vec3(1e-7)), vec3(1.0 / max(gamma, 0.01))) * step(vec3(1e-7), c);
	c *= menu_dim * brightness;
	float excess = max(brightness - 1.0, saturation - 1.0);
	if (excess > 0.001)
		c = soft_clip(c, excess * 4.0);
	return c;
}

vec2 eye_uv(vec2 uv, bool right_view, vec2 inv_tex_size)
{
	vec2 texel = max(0.5 * inv_tex_size, abs(chroma_offset) + 0.5 * inv_tex_size);
	bool right = (right_view && !single_eye) != swap_eyes;
	uv = crop.xy + uv * (1.0 - crop.xy - crop.zw);
	if (stereo_layout == 1)
	{
		float x = uv.x * 0.5 + (right ? 0.5 : 0.0);
		x = right ? max(x, 0.5 + texel.x) : min(x, 0.5 - texel.x);
		return vec2(clamp(x, texel.x, 1.0 - texel.x), clamp(uv.y, texel.y, 1.0 - texel.y));
	}
	if (stereo_layout == 2)
	{
		float y = uv.y * 0.5 + (right ? 0.5 : 0.0);
		y = right ? max(y, 0.5 + texel.y) : min(y, 0.5 - texel.y);
		return vec2(clamp(uv.x, texel.x, 1.0 - texel.x), clamp(y, texel.y, 1.0 - texel.y));
	}
	return clamp(uv, texel, 1.0 - texel);
}

void eye_bounds(bool right_view, vec2 inv_tex_size, out vec2 lo, out vec2 hi)
{
	vec2 texel = max(0.5 * inv_tex_size, abs(chroma_offset) + 0.5 * inv_tex_size);
	bool right = (right_view && !single_eye) != swap_eyes;
	vec2 c_lo = crop.xy;
	vec2 c_hi = vec2(1.0) - crop.zw;
	if (stereo_layout == 1)
	{
		float ox = right ? 0.5 : 0.0;
		lo = vec2(ox + c_lo.x * 0.5, c_lo.y) + texel;
		hi = vec2(ox + c_hi.x * 0.5, c_hi.y) - texel;
	}
	else if (stereo_layout == 2)
	{
		float oy = right ? 0.5 : 0.0;
		lo = vec2(c_lo.x, oy + c_lo.y * 0.5) + texel;
		hi = vec2(c_hi.x, oy + c_hi.y * 0.5) - texel;
	}
	else
	{
		lo = c_lo + texel;
		hi = c_hi - texel;
	}
	lo = min(lo, hi);
}

vec2 packed_alpha_uv(vec2 uv, vec2 inv_tex_size)
{
	vec2 texel = inv_tex_size;
	float x = fract(0.4 * uv.x + 0.7);
	float y = fract(0.4 * uv.y + 0.8);
	if (uv.x < 0.5)
		x = clamp(0.4 * uv.x + 0.4, 0.4 + texel.x, 0.6 - texel.x);
	else if (x < 0.5)
		x = clamp(x, texel.x, 0.1 - texel.x);
	else
		x = clamp(x, 0.9 + texel.x, 1.0 - texel.x);
	if (y < 0.5)
		y = clamp(y, texel.y, 0.2 - texel.y);
	else
		y = clamp(y, 0.8 + texel.y, 1.0 - texel.y);
	return vec2(x, y);
}

float mask_luma_lod(vec2 uv, float lod)
{
	if (packed_rgb)
		return dot(textureLod(plane_y, uv, lod).rgb, vec3(0.2126, 0.7152, 0.0722));
	float y = textureLod(plane_y, uv, lod).r * sample_scale;
	return full_range ? y : (y - y_offset) * yuv_scale.x;
}

float mask_alpha(vec2 uv, vec2 dx, vec2 dy, vec2 tex_size, vec2 inv_tex_size, vec2 mask_lo, vec2 mask_hi)
{
	float lod = 0.0;
	if (has_mipmaps)
	{
		vec2 sx = dx * tex_size;
		vec2 sy = dy * tex_size;
		lod = max(0.0, 0.5 * log2(max(dot(sx, sx), dot(sy, sy))));
	}
	float soft = background_mode == 0 ? 0.05 : 0.35;
	float lo_edge = mask_threshold - soft;
	float hi_edge = mask_threshold + soft;
	float y_raw;
	vec3 rgb_raw = vec3(0.0);
	float luma;
	if (packed_rgb)
	{
		rgb_raw = textureLod(plane_y, uv, lod).rgb;
		y_raw = rgb_raw.r;
		luma = dot(rgb_raw, vec3(0.2126, 0.7152, 0.0722));
	}
	else
	{
		y_raw = textureLod(plane_y, uv, lod).r * sample_scale;
		luma = full_range ? y_raw : (y_raw - y_offset) * yuv_scale.x;
	}
	if (luma <= lo_edge * 0.16)
		return 0.0;
	if (mask_trim > 0.01)
	{
		vec2 step_uv = mask_trim * inv_tex_size;
		luma = min(luma, min(
			min(mask_luma_lod(clamp(uv + vec2(step_uv.x, 0.0), mask_lo, mask_hi), lod), mask_luma_lod(clamp(uv - vec2(step_uv.x, 0.0), mask_lo, mask_hi), lod)),
			min(mask_luma_lod(clamp(uv + vec2(0.0, step_uv.y), mask_lo, mask_hi), lod), mask_luma_lod(clamp(uv - vec2(0.0, step_uv.y), mask_lo, mask_hi), lod))));
		if (luma <= lo_edge * 0.16)
			return 0.0;
	}
	float rgb_r;
	if (packed_rgb)
		rgb_r = clamp(rgb_raw.r, 0.0, 1.0);
	else
	{
		vec2 chroma_uv = uv + chroma_offset;
		float cr_raw;
		if (semiplanar)
		{
			vec4 ct = textureLod(plane_c, chroma_uv, lod);
			cr_raw = (chroma_in_alpha ? ct.a : ct.g) * sample_scale;
		}
		else
			cr_raw = textureLod(plane_c2, chroma_uv, lod).r * sample_scale;
		float cr = full_range ? (cr_raw - c_offset) : (cr_raw - c_offset) * yuv_scale.y;
		float y_lin = full_range ? y_raw : (y_raw - y_offset) * yuv_scale.x;
		float k_cr = color_matrix == 0 ? 1.402 : (color_matrix == 2 ? 1.4746 : 1.5748);
		rgb_r = clamp(y_lin + k_cr * cr, 0.0, 1.0);
	}
	float value = min(rgb_r, luma / 0.16);
	return smoothstep(lo_edge, hi_edge, value);
}

float hash12(vec2 p)
{
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec4 deband_yuva(vec4 center, vec2 uv, vec2 frag_xy, vec2 gx, vec2 gy, vec2 inv_tex_size, vec2 eye_lo, vec2 eye_hi)
{
	float h = fract(52.9829189 * fract(dot(frag_xy + frame_seed * 17.0, vec2(0.06711056, 0.00583715))));
	float angle = h * 6.2831853;
	float dist = deband.y * (0.5 + 0.5 * fract(h * 17.31));
	vec2 offset = vec2(cos(angle), sin(angle)) * dist * inv_tex_size;
	vec2 side = vec2(-offset.y, offset.x);
	vec2 u_a = clamp(uv + offset, eye_lo, eye_hi);
	vec2 u_b = clamp(uv - offset, eye_lo, eye_hi);
	vec2 u_c = clamp(uv + side, eye_lo, eye_hi);
	vec2 u_e = clamp(uv - side, eye_lo, eye_hi);
	vec3 a = has_mipmaps ? sample_yuv_grad(u_a, gx, gy) : sample_yuv_lod(u_a, 0.0);
	vec3 b = has_mipmaps ? sample_yuv_grad(u_b, gx, gy) : sample_yuv_lod(u_b, 0.0);
	vec3 c = has_mipmaps ? sample_yuv_grad(u_c, gx, gy) : sample_yuv_lod(u_c, 0.0);
	vec3 e = has_mipmaps ? sample_yuv_grad(u_e, gx, gy) : sample_yuv_lod(u_e, 0.0);
	vec3 average = (a + b + c + e) * 0.25;
	vec3 spread = max(max(abs(a - center.xyz), abs(b - center.xyz)), max(abs(c - center.xyz), abs(e - center.xyz)));
	vec3 keep = step(vec3(deband.x), spread);
	return vec4(mix(average, center.xyz, keep), center.w);
}

vec3 dither_linear(vec3 c, vec2 coord)
{
	float n = fract(52.9829189 * fract(dot(coord + frame_seed * 17.0, vec2(0.06711056, 0.00583715))));
	float t = n * 2.0 - 1.0;
	float tri = sign(t) * (1.0 - sqrt(1.0 - abs(t)));
	float noise = tri * (1.0 / 255.0);
	vec3 active = step(vec3(1e-6), c);
	vec3 slope = max(vec3(1.0 / 12.92), 2.2 * sqrt(max(c, vec3(0.0))));
	return max(c + slope * noise * active, vec3(0.0));
}

float cas_sharpen_luma(float center, vec2 uv, vec2 inv_tex_size, vec2 eye_lo, vec2 eye_hi, float lod)
{
	float fade = lod > 1.0 ? clamp(1.0 - (lod - 1.0) * 0.5, 0.0, 1.0) : 1.0;
	if (fade <= 0.001)
		return center;
	vec2 step_uv = lod > 0.0 ? inv_tex_size * exp2(lod) : inv_tex_size;
	vec2 u_l = clamp(uv - vec2(step_uv.x, 0.0), eye_lo, eye_hi);
	vec2 u_r = clamp(uv + vec2(step_uv.x, 0.0), eye_lo, eye_hi);
	vec2 u_u = clamp(uv - vec2(0.0, step_uv.y), eye_lo, eye_hi);
	vec2 u_d = clamp(uv + vec2(0.0, step_uv.y), eye_lo, eye_hi);
	float l = textureLod(plane_y, u_l, lod).r * sample_scale;
	float r = textureLod(plane_y, u_r, lod).r * sample_scale;
	float u = textureLod(plane_y, u_u, lod).r * sample_scale;
	float d = textureLod(plane_y, u_d, lod).r * sample_scale;
	float mn = min(center, min(min(l, r), min(u, d)));
	float mx = max(center, max(max(l, r), max(u, d)));
	float amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, 1e-4), 0.0, 1.0));
	float w = -amp * clamp(sharpness * 0.0625, 0.0, 0.2) * fade;
	return clamp((center + (l + r + u + d) * w) / (1.0 + 4.0 * w), mn * 0.96, min(mx * 1.04, 1.0));
}

vec3 cube_direction(vec3 d)
{
	return vec3(d.x, d.y, -d.z);
}

vec3 tile_coord(vec2 uv)
{
	float x = uv.x * tile_geometry.x;
	float tile = clamp(floor(x / tile_geometry.y), 0.0, float(tile_count - 1));
	return vec3((x - tile * tile_geometry.y + tile_geometry.z) / tile_geometry.w, uv.y, tile);
}

vec3 sample_tiles(vec3 coord, vec2 gx, vec2 gy)
{
	return vec3(textureGrad(tile_y, coord, gx, gy).r, textureGrad(tile_cb, coord, gx, gy).r, textureGrad(tile_cr, coord, gx, gy).r);
}

vec3 sample_cube(vec3 q, vec3 qx, vec3 qy)
{
	return vec3(textureGrad(cube_y, q, qx, qy).r, textureGrad(cube_cb, q, qx, qy).r, textureGrad(cube_cr, q, qx, qy).r);
}

vec2 wrap_uv(vec2 uv)
{
	if (projection == 0 && flat_repeat > 1)
		return fract(uv);
	return projection == 1 ? vec2(fract(uv.x), uv.y) : uv;
}

vec3 planes_to_linear(vec3 planes)
{
	return video_to_linear(rgb_planes ? planes : yuv_to_rgb_gamma(planes));
}

void catmull_rom_weights(vec2 tpos, out vec2 tc0, out vec2 tc12, out vec2 tc3, out vec2 w0, out vec2 w12, out vec2 w3)
{
	vec2 tc1 = floor(tpos - 0.5) + 0.5;
	vec2 f = tpos - tc1;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	w0 = f2 - 0.5 * (f3 + f);
	vec2 w1 = 1.5 * f3 - 2.5 * f2 + 1.0;
	w3 = 0.5 * (f3 - f2);
	vec2 w2 = 1.0 - w0 - w1 - w3;
	w12 = w1 + w2;
	tc0 = tc1 - 1.0;
	tc3 = tc1 + 2.0;
	tc12 = tc1 + w2 / max(w12, vec2(1e-5));
}

vec3 sample_cube_bicubic(vec3 q)
{
	vec3 aq = abs(q);
	vec3 fn;
	vec3 fu;
	vec3 fv;
	if (aq.x >= aq.y && aq.x >= aq.z)
	{
		float sx = q.x >= 0.0 ? 1.0 : -1.0;
		fn = vec3(sx, 0.0, 0.0);
		fu = vec3(0.0, 0.0, -sx);
		fv = vec3(0.0, -1.0, 0.0);
	}
	else if (aq.y >= aq.z)
	{
		float sy = q.y >= 0.0 ? 1.0 : -1.0;
		fn = vec3(0.0, sy, 0.0);
		fu = vec3(1.0, 0.0, 0.0);
		fv = vec3(0.0, 0.0, sy);
	}
	else
	{
		float sz = q.z >= 0.0 ? 1.0 : -1.0;
		fn = vec3(0.0, 0.0, sz);
		fu = vec3(sz, 0.0, 0.0);
		fv = vec3(0.0, -1.0, 0.0);
	}
	float inv_n = 1.0 / max(dot(q, fn), 1e-5);
	vec2 st = vec2(dot(q, fu), dot(q, fv)) * inv_n;
	float fsize = max(picture_size.y, 1.0);
	float inv_half = 2.0 / fsize;
	vec2 tc0;
	vec2 tc12;
	vec2 tc3;
	vec2 w0;
	vec2 w12;
	vec2 w3;
	catmull_rom_weights((st * 0.5 + 0.5) * fsize, tc0, tc12, tc3, w0, w12, w3);
	vec2 s0 = tc0 * inv_half - 1.0;
	vec2 s12 = tc12 * inv_half - 1.0;
	vec2 s3 = tc3 * inv_half - 1.0;
	vec3 d0 = fn + s12.x * fu + s0.y * fv;
	vec3 d1 = fn + s0.x * fu + s12.y * fv;
	vec3 d2 = fn + s12.x * fu + s12.y * fv;
	vec3 d3 = fn + s3.x * fu + s12.y * fv;
	vec3 d4 = fn + s12.x * fu + s3.y * fv;
	float k0 = w12.x * w0.y;
	float k1 = w0.x * w12.y;
	float k2 = w12.x * w12.y;
	float k3 = w3.x * w12.y;
	float k4 = w12.x * w3.y;
	float inv_w = 1.0 / max(k0 + k1 + k2 + k3 + k4, 1e-5);
	if (rgb_planes)
	{
		vec3 sum = vec3(textureLod(cube_y, d0, 0.0).r, textureLod(cube_cb, d0, 0.0).r, textureLod(cube_cr, d0, 0.0).r) * k0
			+ vec3(textureLod(cube_y, d1, 0.0).r, textureLod(cube_cb, d1, 0.0).r, textureLod(cube_cr, d1, 0.0).r) * k1
			+ vec3(textureLod(cube_y, d2, 0.0).r, textureLod(cube_cb, d2, 0.0).r, textureLod(cube_cr, d2, 0.0).r) * k2
			+ vec3(textureLod(cube_y, d3, 0.0).r, textureLod(cube_cb, d3, 0.0).r, textureLod(cube_cr, d3, 0.0).r) * k3
			+ vec3(textureLod(cube_y, d4, 0.0).r, textureLod(cube_cb, d4, 0.0).r, textureLod(cube_cr, d4, 0.0).r) * k4;
		sum *= inv_w;
		return transfer_function == 3 ? max(sum, vec3(0.0)) : clamp(sum, 0.0, 1.0);
	}
	float y = (textureLod(cube_y, d0, 0.0).r * k0 + textureLod(cube_y, d1, 0.0).r * k1 + textureLod(cube_y, d2, 0.0).r * k2
		+ textureLod(cube_y, d3, 0.0).r * k3 + textureLod(cube_y, d4, 0.0).r * k4) * inv_w;
	return vec3(clamp(y, 0.0, 1.0), textureLod(cube_cb, q, 0.0).r, textureLod(cube_cr, q, 0.0).r);
}

vec3 sample_tile_bicubic(vec3 tc, vec2 lo_uv, vec2 hi_uv)
{
	vec2 tsize = vec2(tile_geometry.w, max(picture_size.y, 1.0));
	vec2 inv_tsize = 1.0 / tsize;
	vec2 tc0;
	vec2 tc12;
	vec2 tc3;
	vec2 w0;
	vec2 w12;
	vec2 w3;
	catmull_rom_weights(tc.xy * tsize, tc0, tc12, tc3, w0, w12, w3);
	vec2 u0 = clamp(tc0 * inv_tsize, lo_uv, hi_uv);
	vec2 u12 = clamp(tc12 * inv_tsize, lo_uv, hi_uv);
	vec2 u3 = clamp(tc3 * inv_tsize, lo_uv, hi_uv);
	vec3 c0 = vec3(u12.x, u0.y, tc.z);
	vec3 c1 = vec3(u0.x, u12.y, tc.z);
	vec3 c2 = vec3(u12.x, u12.y, tc.z);
	vec3 c3 = vec3(u3.x, u12.y, tc.z);
	vec3 c4 = vec3(u12.x, u3.y, tc.z);
	float k0 = w12.x * w0.y;
	float k1 = w0.x * w12.y;
	float k2 = w12.x * w12.y;
	float k3 = w3.x * w12.y;
	float k4 = w12.x * w3.y;
	float inv_w = 1.0 / max(k0 + k1 + k2 + k3 + k4, 1e-5);
	if (rgb_planes)
	{
		vec3 sum = vec3(textureLod(tile_y, c0, 0.0).r, textureLod(tile_cb, c0, 0.0).r, textureLod(tile_cr, c0, 0.0).r) * k0
			+ vec3(textureLod(tile_y, c1, 0.0).r, textureLod(tile_cb, c1, 0.0).r, textureLod(tile_cr, c1, 0.0).r) * k1
			+ vec3(textureLod(tile_y, c2, 0.0).r, textureLod(tile_cb, c2, 0.0).r, textureLod(tile_cr, c2, 0.0).r) * k2
			+ vec3(textureLod(tile_y, c3, 0.0).r, textureLod(tile_cb, c3, 0.0).r, textureLod(tile_cr, c3, 0.0).r) * k3
			+ vec3(textureLod(tile_y, c4, 0.0).r, textureLod(tile_cb, c4, 0.0).r, textureLod(tile_cr, c4, 0.0).r) * k4;
		sum *= inv_w;
		return transfer_function == 3 ? max(sum, vec3(0.0)) : clamp(sum, 0.0, 1.0);
	}
	float y = (textureLod(tile_y, c0, 0.0).r * k0 + textureLod(tile_y, c1, 0.0).r * k1 + textureLod(tile_y, c2, 0.0).r * k2
		+ textureLod(tile_y, c3, 0.0).r * k3 + textureLod(tile_y, c4, 0.0).r * k4) * inv_w;
	return vec3(clamp(y, 0.0, 1.0), textureLod(tile_cb, tc, 0.0).r, textureLod(tile_cr, tc, 0.0).r);
}

vec3 apply_picture_sharpness(vec3 rgb_lin, vec3 blur_lin)
{
	float cur_l = dot(rgb_lin, vec3(0.2126, 0.7152, 0.0722));
	float blur_l = dot(blur_lin, vec3(0.2126, 0.7152, 0.0722));
	float lp = sqrt(max(cur_l, 0.0));
	float bp = sqrt(max(blur_l, 0.0));
	float amp = clamp(min(lp, max(1.0 - lp, 0.0)) * 4.0, 0.0, 1.0);
	float detail = clamp((lp - bp) * sharpness * amp, -0.15, 0.15);
	float new_l = max(lp + detail, 0.0);
	return rgb_lin * ((new_l * new_l) / max(cur_l, 1e-6));
}

vec3 sample_picture_linear(vec3 q, vec3 qx, vec3 qy, vec2 uv, vec2 gx, vec2 gy, bool right_view, vec2 inv_tex_size)
{
	const vec2 SUBSAMPLES[4] = vec2[](vec2(0.125, 0.375), vec2(-0.375, 0.125), vec2(0.375, -0.125), vec2(-0.125, -0.375));
	vec3 rgb_lin = vec3(0.0);
	vec2 scale = vec2(tile_geometry.x / tile_geometry.w, 1.0);
	vec2 pack = stereo_layout == 1 ? vec2(0.5, 1.0) : (stereo_layout == 2 ? vec2(1.0, 0.5) : vec2(1.0));
	pack *= 1.0 - crop.xy - crop.zw;
	vec2 pgx = gx * pack;
	vec2 pgy = gy * pack;
	if (picture_source == 2)
	{
		float max_q = max(abs(q.x), max(abs(q.y), abs(q.z)));
		float cube_scale = picture_size.y * 0.5 / max(max_q, 0.57735);
		float fp2 = max(dot(qx, qx), dot(qy, qy)) * cube_scale * cube_scale;
		if (fp2 > 0.56)
		{
			for (int i = 0; i < 4; i++)
				rgb_lin += planes_to_linear(sample_cube(q + qx * SUBSAMPLES[i].x + qy * SUBSAMPLES[i].y, qx * 0.5, qy * 0.5));
			rgb_lin *= 0.25;
		}
		else if (fp2 < 0.45)
			rgb_lin = planes_to_linear(sample_cube_bicubic(q));
		else
			rgb_lin = planes_to_linear(sample_cube(q, qx, qy));
		if (sharpness > 0.001)
			rgb_lin = apply_picture_sharpness(rgb_lin, planes_to_linear(sample_cube(q, qx * 2.0, qy * 2.0)));
		return rgb_lin;
	}
	vec2 px = pgx * picture_size;
	vec2 py = pgy * picture_size;
	float fp2 = max(dot(px, px), dot(py, py));
	if (fp2 > 0.56)
	{
		for (int i = 0; i < 4; i++)
			rgb_lin += planes_to_linear(sample_tiles(tile_coord(eye_uv(wrap_uv(uv + gx * SUBSAMPLES[i].x + gy * SUBSAMPLES[i].y), right_view, inv_tex_size)), pgx * scale * 0.5, pgy * scale * 0.5));
		rgb_lin *= 0.25;
	}
	else if (fp2 < 0.45)
	{
		vec2 euv = eye_uv(uv, right_view, inv_tex_size);
		vec3 tc = tile_coord(euv);
		vec2 lo_e;
		vec2 hi_e;
		eye_bounds(right_view, inv_tex_size, lo_e, hi_e);
		float inv_tw = 1.0 / tile_geometry.w;
		float lo_x = stereo_layout == 1 ? max((lo_e.x * tile_geometry.x - tc.z * tile_geometry.y + tile_geometry.z) * inv_tw, 0.5 * inv_tw) : 0.5 * inv_tw;
		float hi_x = stereo_layout == 1 ? min((hi_e.x * tile_geometry.x - tc.z * tile_geometry.y + tile_geometry.z) * inv_tw, 1.0 - 0.5 * inv_tw) : 1.0 - 0.5 * inv_tw;
		vec2 lo_uv = vec2(min(lo_x, hi_x), lo_e.y);
		vec2 hi_uv = vec2(max(lo_x, hi_x), hi_e.y);
		rgb_lin = planes_to_linear(sample_tile_bicubic(tc, lo_uv, hi_uv));
	}
	else
		rgb_lin = planes_to_linear(sample_tiles(tile_coord(eye_uv(uv, right_view, inv_tex_size)), pgx * scale, pgy * scale));
	if (sharpness > 0.001)
		rgb_lin = apply_picture_sharpness(rgb_lin, planes_to_linear(sample_tiles(tile_coord(eye_uv(uv, right_view, inv_tex_size)), pgx * scale * 2.0, pgy * scale * 2.0)));
	return rgb_lin;
}

void vertex()
{
	if (layer_output == 0 && projection == 0 && flat_curve > 0.0001)
	{
		float radius = 1.0 / flat_curve;
		float theta = VERTEX.x * flat_curve;
		VERTEX.x = radius * sin(theta);
		VERTEX.z += radius * (1.0 - cos(theta));
	}
	local_position = VERTEX;
	if (layer_output == 0 && projection != 0)
		VERTEX += transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
}

vec4 screen_shade(vec2 mesh_uv, vec2 frag_xy, bool view_right)
{
	bool right_view = layer_eye == 0 ? view_right : layer_eye == 2;
	float eye_sign = right_view ? 1.0 : -1.0;
	vec3 direction = vec3(0.0, 0.0, -1.0);
	if (projection != 0)
	{
		if (layer_output == 2)
		{
			float lon = (mesh_uv.x - 0.5) * layer_angles.x;
			float lat = mix(layer_angles.y, -layer_angles.z, mesh_uv.y);
			float cl = cos(lat);
			direction = vec3(sin(lon) * cl, sin(lat), -cos(lon) * cl);
		}
		else
			direction = normalize(local_position);
		if (!direction_identity)
			direction = adjust_direction(direction, eye_sign);
	}
	float fisheye_theta = 0.0;
	float fisheye_inv_half = 0.0;
	vec2 uv = projection == 0 ? adjust_flat((mesh_uv - 0.5) * float(flat_repeat) + 0.5, eye_sign) : project(direction, mesh_uv, fisheye_theta, fisheye_inv_half);
	vec2 gx = vec2(0.0);
	vec2 gy = vec2(0.0);
	if (picture_source != 0 || has_mipmaps)
	{
		if (projection == 4 || projection == 5)
			cube_face_grad(direction, cube_face(direction), projection == 4, gx, gy);
		else
		{
			gx = dFdx(uv);
			gy = dFdy(uv);
			if (projection == 1)
			{
				gx.x -= round(gx.x);
				gy.x -= round(gy.x);
			}
		}
	}
	vec3 q = vec3(0.0);
	vec3 qx = vec3(0.0);
	vec3 qy = vec3(0.0);
	if (picture_source == 2)
	{
		q = cube_direction(direction);
		qx = dFdx(q);
		qy = dFdy(q);
	}
	if (projection == 0 && flat_repeat > 1)
		uv = fract(uv);
	float cover = coverage(uv, fisheye_theta, fisheye_inv_half);
	vec3 color = vec3(0.0);
	vec3 raw = vec3(0.0);
	float video_alpha = 1.0;
	if (cover > 0.0001 && picture_source != 0)
	{
		vec2 inv_tex_size = 1.0 / picture_size;
		raw = sample_picture_linear(q, qx, qy, uv, gx, gy, right_view, inv_tex_size);
		color = grade(raw);
	}
	else if (cover > 0.0001)
	{
		vec2 tex_size = vec2(textureSize(plane_y, 0));
		vec2 inv_tex_size = 1.0 / tex_size;
		vec2 pack = stereo_layout == 1 ? vec2(0.5, 1.0) : (stereo_layout == 2 ? vec2(1.0, 0.5) : vec2(1.0));
		pack *= 1.0 - crop.xy - crop.zw;
		vec2 packed_uv = eye_uv(uv, right_view, inv_tex_size);
		vec2 grad_x = gx * pack;
		vec2 grad_y = gy * pack;
		vec2 eye_lo = vec2(0.0);
		vec2 eye_hi = vec2(1.0);
		vec2 texel_guard = vec2(0.0);
		if (alpha_mask != 0 || deband.x > 0.0 || sharpness > 0.001)
		{
			eye_bounds(right_view, inv_tex_size, eye_lo, eye_hi);
			texel_guard = max(0.5 * inv_tex_size, abs(chroma_offset) + 0.5 * inv_tex_size);
		}
		float mask = 1.0;
		if (alpha_mask == 1)
			mask = mask_alpha(packed_alpha_uv(packed_uv, inv_tex_size), grad_x * 0.4, grad_y * 0.4, tex_size, inv_tex_size, texel_guard, vec2(1.0) - texel_guard);
		else if (alpha_mask == 2)
		{
			vec2 mask_lo = vec2(eye_lo.x, 0.5 + (eye_lo.y - texel_guard.y) * 0.5 + texel_guard.y);
			vec2 mask_hi = vec2(eye_hi.x, 0.5 + (eye_hi.y + texel_guard.y) * 0.5 - texel_guard.y);
			mask_lo.y = min(mask_lo.y, mask_hi.y);
			mask = mask_alpha(vec2(packed_uv.x, 0.5 + packed_uv.y * 0.5), grad_x * vec2(1.0, 0.5), grad_y * vec2(1.0, 0.5), tex_size, inv_tex_size, mask_lo, mask_hi);
			packed_uv.y *= 0.5;
			pack.y *= 0.5;
			grad_x.y *= 0.5;
			grad_y.y *= 0.5;
			eye_lo.y = (eye_lo.y - texel_guard.y) * 0.5 + texel_guard.y;
			eye_hi.y = (eye_hi.y + texel_guard.y) * 0.5 - texel_guard.y;
			eye_lo.y = min(eye_lo.y, eye_hi.y);
		}
		if (mask <= 0.0001)
			video_alpha = 0.0;
		else
		{
			vec4 yuva = has_mipmaps ? sample_yuva_grad(packed_uv, grad_x, grad_y) : sample_yuva_lod(packed_uv, 0.0);
			if (!packed_rgb && deband.x > 0.0)
				yuva = deband_yuva(yuva, packed_uv, frag_xy, grad_x, grad_y, inv_tex_size, eye_lo, eye_hi);
			if (sharpness > 0.001)
			{
				float cas_lod = 0.0;
				if (has_mipmaps)
				{
					vec2 sx = grad_x * tex_size;
					vec2 sy = grad_y * tex_size;
					cas_lod = 0.5 * log2(max(max(dot(sx, sx), dot(sy, sy)), 1.0));
				}
				if (!packed_rgb)
					yuva.x = cas_sharpen_luma(yuva.x, packed_uv, inv_tex_size, eye_lo, eye_hi, cas_lod);
				else
				{
					float fade = clamp(1.0 - max(cas_lod - 1.0, 0.0) * 0.5, 0.0, 1.0);
					if (fade > 0.001)
					{
						vec2 step_uv = inv_tex_size * exp2(cas_lod);
						vec3 l = textureLod(plane_y, clamp(packed_uv - vec2(step_uv.x, 0.0), eye_lo, eye_hi), cas_lod).rgb;
						vec3 r = textureLod(plane_y, clamp(packed_uv + vec2(step_uv.x, 0.0), eye_lo, eye_hi), cas_lod).rgb;
						vec3 u = textureLod(plane_y, clamp(packed_uv - vec2(0.0, step_uv.y), eye_lo, eye_hi), cas_lod).rgb;
						vec3 d = textureLod(plane_y, clamp(packed_uv + vec2(0.0, step_uv.y), eye_lo, eye_hi), cas_lod).rgb;
						vec3 mn = min(yuva.rgb, min(min(l, r), min(u, d)));
						vec3 mx = max(yuva.rgb, max(max(l, r), max(u, d)));
						vec3 amp = sqrt(clamp(min(mn, vec3(1.0) - mx) / max(mx, vec3(1e-4)), vec3(0.0), vec3(1.0)));
						vec3 w = -amp * clamp(sharpness * 0.0625, 0.0, 0.2) * fade;
						yuva.rgb = clamp((yuva.rgb + (l + r + u + d) * w) / (vec3(1.0) + 4.0 * w), mn * 0.96, min(mx * 1.04, vec3(1.0)));
					}
				}
			}
			raw = video_to_linear(packed_rgb ? yuva.xyz : yuv_to_rgb_gamma(yuva.xyz));
			video_alpha = yuva.w * mask;
			color = grade(raw);
			if (alpha_mask != 0 && background_mode != 0 && mask < 0.9999 && mask_darken > 0.0)
				color *= abs(mask_darken - 2.0) < 0.001 ? (mask * mask) : pow(mask, mask_darken);
		}
	}
	float alpha = cover * video_alpha;
	if (alpha > 0.0001)
	{
		color = dither_linear(color, frag_xy);
		color *= visualizer_media_dim;
		alpha *= key_alpha(raw);
	}
	if (background_mode == 1 || (background_mode >= 3 && projection == 0))
		return vec4(color, alpha);
	if (background_mode == 0)
		return vec4(mix(cut_color, color, alpha), 1.0);
	return vec4(color * alpha, 1.0);
}
