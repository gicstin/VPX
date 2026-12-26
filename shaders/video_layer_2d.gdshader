shader_type canvas_item;
render_mode blend_disabled;

#include "res://shaders/yuv.gdshaderinc"

uniform int layer_output = 2;
uniform int layer_eye = 1;
uniform vec4 layer_angles = vec4(3.14159265, 1.5707, 1.5707, 0.0);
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
uniform bool direction_identity = true;

varying flat vec3 v_cut_linear;

void vertex()
{
	v_cut_linear = cut_enabled || background_mode == 0 ? srgb_to_linear(cut_color) : vec3(0.0);
}


vec2 equirect_uv(vec3 d)
{
	return vec2(0.5 + atan(d.x, -d.z) / (2.0 * PI), 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI);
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
	if (projection == 0 && (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0))
		return 0.0;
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
		c = pow(max(c, vec3(0.0)), vec3(1.0 / max(gamma, 0.01)));
	c *= menu_dim * brightness;
	float excess = max(brightness - 1.0, saturation - 1.0);
	if (excess > 0.001)
		c = soft_clip(c, excess * 4.0);
	return c;
}

vec3 linear_to_srgb(vec3 c)
{
	vec3 clamped = max(c, vec3(0.0));
	vec3 lo = clamped * 12.92;
	vec3 q = sqrt(sqrt(clamped));
	vec3 hi = (((0.0655327 * q - 0.2934978) * q + 1.0828355) * q + 0.2119473) * q - 0.0667981;
	return clamp(mix(lo, hi, step(0.0031308, clamped)), 0.0, 1.0);
}

vec3 dither_srgb(vec3 c, vec2 coord)
{
	float n = fract(52.9829189 * fract(dot(coord + frame_seed * 17.0, vec2(0.06711056, 0.00583715))));
	float t = n * 2.0 - 1.0;
	float tri = sign(t) * (1.0 - sqrt(1.0 - abs(t)));
	vec3 active = step(vec3(1e-5), c);
	return clamp(c + tri * (1.0 / 255.0) * active, 0.0, 1.0);
}

void fragment()
{
	bool right_view = layer_eye == 2;
	float eye_sign = right_view ? 1.0 : -1.0;
	bool direct_equirect = layer_output == 2 && (projection == 1 || projection == 2) && direction_identity;
	vec3 direction = vec3(0.0, 0.0, -1.0);
	float fisheye_theta = 0.0;
	float fisheye_inv_half = 0.0;
	vec2 uv;
	if (direct_equirect)
		uv = UV;
	else if (projection == 0)
		uv = adjust_flat((UV - 0.5) * float(flat_repeat) + 0.5, eye_sign);
	else
	{
		float lon = (UV.x - 0.5) * layer_angles.x;
		float lat = mix(layer_angles.y, -layer_angles.z, UV.y);
		float cl = cos(lat);
		direction = vec3(sin(lon) * cl, sin(lat), -cos(lon) * cl);
		if (!direction_identity)
			direction = adjust_direction(direction, eye_sign);
		uv = project(direction, UV, fisheye_theta, fisheye_inv_half);
	}
	bool explicit_grad = has_mipmaps && ((!direct_equirect && (projection == 1 || projection >= 4)) || (projection == 0 && flat_repeat > 1) || deband.x > 0.0 || alpha_mask != 0);
	vec2 gx = vec2(0.0);
	vec2 gy = vec2(0.0);
	if (explicit_grad)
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
	if (projection == 0 && flat_repeat > 1)
		uv = fract(uv);
	float cover = direct_equirect ? (projection == 1 || edge_fade < 0.0001 ? 1.0 : smoothstep(0.0, edge_fade, uv.x) * smoothstep(0.0, edge_fade, uv.y) * smoothstep(0.0, edge_fade, 1.0 - uv.x) * smoothstep(0.0, edge_fade, 1.0 - uv.y)) : coverage(uv, fisheye_theta, fisheye_inv_half);
	vec3 srgb_out = vec3(0.0);
	vec3 lin_out = vec3(0.0);
	bool used_fast_sdr = false;
	float video_alpha = 1.0;
	float k_alpha = 1.0;
	if (cover > 0.0001)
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
			vec4 yuva = has_mipmaps ? (explicit_grad ? sample_yuva_grad(packed_uv, grad_x, grad_y) : sample_yuva(packed_uv)) : sample_yuva_lod(packed_uv, 0.0);
			if (!packed_rgb && deband.x > 0.0)
				yuva = deband_yuva(yuva, packed_uv, FRAGCOORD.xy, grad_x, grad_y, inv_tex_size, eye_lo, eye_hi);
			if (sharpness > 0.001)
			{
				float cas_lod = 0.0;
				if (has_mipmaps)
				{
					vec2 sx = (explicit_grad ? grad_x : dFdx(packed_uv)) * tex_size;
					vec2 sy = (explicit_grad ? grad_y : dFdy(packed_uv)) * tex_size;
					cas_lod = 0.5 * log2(max(max(dot(sx, sx), dot(sy, sy)), 1.0));
				}
				float fade = clamp(1.0 - max(cas_lod - 1.0, 0.0) * 0.5, 0.0, 1.0);
				if (fade > 0.001)
				{
					vec2 t = inv_tex_size * exp2(cas_lod);
					if (!packed_rgb)
					{
						float l = textureLod(plane_y, clamp(packed_uv - vec2(t.x, 0.0), eye_lo, eye_hi), cas_lod).r * sample_scale;
						float r = textureLod(plane_y, clamp(packed_uv + vec2(t.x, 0.0), eye_lo, eye_hi), cas_lod).r * sample_scale;
						float u = textureLod(plane_y, clamp(packed_uv - vec2(0.0, t.y), eye_lo, eye_hi), cas_lod).r * sample_scale;
						float d = textureLod(plane_y, clamp(packed_uv + vec2(0.0, t.y), eye_lo, eye_hi), cas_lod).r * sample_scale;
						float mn = min(yuva.x, min(min(l, r), min(u, d)));
						float mx = max(yuva.x, max(max(l, r), max(u, d)));
						float amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, 1e-4), 0.0, 1.0));
						float w = -amp * clamp(sharpness * 0.0625, 0.0, 0.2) * fade;
						yuva.x = clamp((yuva.x + (l + r + u + d) * w) / (1.0 + 4.0 * w), mn * 0.96, min(mx * 1.04, 1.0));
					}
					else
					{
						vec3 l = textureLod(plane_y, clamp(packed_uv - vec2(t.x, 0.0), eye_lo, eye_hi), cas_lod).rgb;
						vec3 r = textureLod(plane_y, clamp(packed_uv + vec2(t.x, 0.0), eye_lo, eye_hi), cas_lod).rgb;
						vec3 u = textureLod(plane_y, clamp(packed_uv - vec2(0.0, t.y), eye_lo, eye_hi), cas_lod).rgb;
						vec3 d = textureLod(plane_y, clamp(packed_uv + vec2(0.0, t.y), eye_lo, eye_hi), cas_lod).rgb;
						vec3 mn = min(yuva.rgb, min(min(l, r), min(u, d)));
						vec3 mx = max(yuva.rgb, max(max(l, r), max(u, d)));
						vec3 amp = sqrt(clamp(min(mn, vec3(1.0) - mx) / max(mx, vec3(1e-4)), vec3(0.0), vec3(1.0)));
						vec3 w = -amp * clamp(sharpness * 0.0625, 0.0, 0.2) * fade;
						yuva.rgb = clamp((yuva.rgb + (l + r + u + d) * w) / (vec3(1.0) + 4.0 * w), mn * 0.96, min(mx * 1.04, vec3(1.0)));
					}
				}
			}
			vec3 rgb_gamma = packed_rgb ? yuva.xyz : yuv_to_rgb_gamma(yuva.xyz);
			video_alpha = yuva.w * mask;
			bool opaque_out = cover * video_alpha >= 0.9999;
			bool fast_sdr = opaque_out && transfer_function == 0 && !wide_gamut && !cut_enabled
				&& abs(saturation - 1.0) <= 0.001 && abs(gamma - 1.0) <= 0.001
				&& abs(brightness - 1.0) <= 0.001 && abs(menu_dim - 1.0) <= 0.001
				&& abs(visualizer_media_dim - 1.0) <= 0.001 && (alpha_mask == 0 || background_mode == 0 || mask >= 0.9999);
			if (fast_sdr)
			{
				srgb_out = rgb_gamma;
				used_fast_sdr = true;
			}
			else
			{
				vec3 raw = video_to_linear(rgb_gamma);
				if (cut_enabled)
				{
					float dist = distance(raw, v_cut_linear);
					float a = smoothstep(cut_similarity, cut_similarity + max(cut_feather, 0.0001), dist);
					k_alpha = cut_invert ? 1.0 - a : a;
				}
				vec3 lin = grade(raw);
				if (alpha_mask != 0 && background_mode != 0 && mask < 0.9999)
					lin *= abs(mask_darken - 2.0) < 0.001 ? (mask * mask) : pow(mask, mask_darken);
				lin_out = lin * visualizer_media_dim;
			}
		}
	}
	float alpha = cover * video_alpha * k_alpha;
	if (!used_fast_sdr)
	{
		if (background_mode == 1)
			srgb_out = linear_to_srgb(lin_out);
		else if (background_mode == 0)
			srgb_out = linear_to_srgb(mix(v_cut_linear, lin_out, alpha));
		else
			srgb_out = linear_to_srgb(lin_out * alpha);
		if (alpha > 0.0001 || background_mode == 0)
			srgb_out = dither_srgb(srgb_out, FRAGCOORD.xy);
		COLOR = vec4(srgb_out, background_mode == 1 ? alpha : 1.0);
	}
	else
	{
		if (alpha > 0.0001)
			srgb_out = dither_srgb(srgb_out, FRAGCOORD.xy);
		COLOR = vec4(srgb_out, 1.0);
	}
}
