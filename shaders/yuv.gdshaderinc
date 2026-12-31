uniform sampler2D plane_y : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D plane_c : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D plane_c2 : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D plane_a : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool semiplanar = false;
uniform bool chroma_in_alpha = false;
uniform bool has_alpha = false;
uniform float sample_scale = 1.0;
uniform float y_offset = 0.0627451;
uniform float c_offset = 0.5019608;
uniform vec2 yuv_scale = vec2(1.1643836, 1.1383929);
uniform int color_matrix = 1;
uniform bool full_range = false;
uniform int transfer_function = 0;
uniform float hdr_exposure = 1.0;
uniform bool wide_gamut = false;
uniform vec2 chroma_offset = vec2(0.0);
uniform bool packed_rgb = false;

vec4 sample_yuva_set(sampler2D y_tex, sampler2D c_tex, sampler2D c2_tex, sampler2D a_tex, vec2 uv)
{
	if (packed_rgb)
		return texture(y_tex, uv);
	vec2 chroma_uv = uv + chroma_offset;
	float y = texture(y_tex, uv).r;
	vec2 c;
	if (semiplanar)
	{
		vec4 t = texture(c_tex, chroma_uv);
		c = vec2(t.r, chroma_in_alpha ? t.a : t.g);
	}
	else
		c = vec2(texture(c_tex, chroma_uv).r, texture(c2_tex, chroma_uv).r);
	float a = has_alpha ? texture(a_tex, uv).r : 1.0;
	return vec4(vec3(y, c) * sample_scale, a);
}

vec4 sample_yuva(vec2 uv)
{
	return sample_yuva_set(plane_y, plane_c, plane_c2, plane_a, uv);
}

vec4 sample_yuva_lod(vec2 uv, float lod)
{
	if (packed_rgb)
		return textureLod(plane_y, uv, lod);
	vec2 chroma_uv = uv + chroma_offset;
	float y = textureLod(plane_y, uv, lod).r;
	vec2 c;
	if (semiplanar)
	{
		vec4 t = textureLod(plane_c, chroma_uv, lod);
		c = vec2(t.r, chroma_in_alpha ? t.a : t.g);
	}
	else
		c = vec2(textureLod(plane_c, chroma_uv, lod).r, textureLod(plane_c2, chroma_uv, lod).r);
	float a = has_alpha ? textureLod(plane_a, uv, lod).r : 1.0;
	return vec4(vec3(y, c) * sample_scale, a);
}

vec4 sample_yuva_grad(vec2 uv, vec2 dx, vec2 dy)
{
	if (packed_rgb)
		return textureGrad(plane_y, uv, dx, dy);
	vec2 chroma_uv = uv + chroma_offset;
	float y = textureGrad(plane_y, uv, dx, dy).r;
	vec2 c;
	if (semiplanar)
	{
		vec4 t = textureGrad(plane_c, chroma_uv, dx, dy);
		c = vec2(t.r, chroma_in_alpha ? t.a : t.g);
	}
	else
		c = vec2(textureGrad(plane_c, chroma_uv, dx, dy).r, textureGrad(plane_c2, chroma_uv, dx, dy).r);
	float a = has_alpha ? textureGrad(plane_a, uv, dx, dy).r : 1.0;
	return vec4(vec3(y, c) * sample_scale, a);
}

vec3 sample_yuv_lod(vec2 uv, float lod)
{
	vec2 chroma_uv = uv + chroma_offset;
	float y = textureLod(plane_y, uv, lod).r;
	vec2 c;
	if (semiplanar)
	{
		vec4 t = textureLod(plane_c, chroma_uv, lod);
		c = vec2(t.r, chroma_in_alpha ? t.a : t.g);
	}
	else
		c = vec2(textureLod(plane_c, chroma_uv, lod).r, textureLod(plane_c2, chroma_uv, lod).r);
	return vec3(y, c) * sample_scale;
}

vec3 sample_yuv_grad(vec2 uv, vec2 dx, vec2 dy)
{
	vec2 chroma_uv = uv + chroma_offset;
	float y = textureGrad(plane_y, uv, dx, dy).r;
	vec2 c;
	if (semiplanar)
	{
		vec4 t = textureGrad(plane_c, chroma_uv, dx, dy);
		c = vec2(t.r, chroma_in_alpha ? t.a : t.g);
	}
	else
		c = vec2(textureGrad(plane_c, chroma_uv, dx, dy).r, textureGrad(plane_c2, chroma_uv, dx, dy).r);
	return vec3(y, c) * sample_scale;
}

vec3 yuv_to_rgb_gamma(vec3 yuv)
{
	float y = yuv.x;
	vec2 c = yuv.yz;
	if (full_range)
	{
		c -= c_offset;
	}
	else
	{
		y = (y - y_offset) * yuv_scale.x;
		c = (c - c_offset) * yuv_scale.y;
	}
	vec3 rgb;
	if (color_matrix == 0)
		rgb = vec3(y + 1.402 * c.y, y - 0.344136 * c.x - 0.714136 * c.y, y + 1.772 * c.x);
	else if (color_matrix == 2)
		rgb = vec3(y + 1.4746 * c.y, y - 0.164553 * c.x - 0.571353 * c.y, y + 1.8814 * c.x);
	else
		rgb = vec3(y + 1.5748 * c.y, y - 0.187324 * c.x - 0.468124 * c.y, y + 1.8556 * c.x);
	return clamp(rgb, 0.0, 1.0);
}

vec3 srgb_to_linear(vec3 c)
{
	vec3 lo = c * (1.0 / 12.92);
	vec3 hi = c * (c * (c * (c * -0.0840059 + 0.4615011) + 0.6014382) + 0.0193555) + 0.0017111;
	return mix(lo, hi, step(0.04045, c));
}

vec3 linear_to_srgb(vec3 c)
{
	vec3 clamped = max(c, vec3(0.0));
	vec3 lo = clamped * 12.92;
	vec3 q = sqrt(sqrt(clamped));
	vec3 hi = (((0.0655327 * q - 0.2934978) * q + 1.0828355) * q + 0.2119473) * q - 0.0667981;
	return clamp(mix(lo, hi, step(0.0031308, clamped)), 0.0, 1.0);
}

vec3 pq_to_linear(vec3 e)
{
	const float inv_m1 = 1.0 / 0.1593017578125;
	const float inv_m2 = 1.0 / 78.84375;
	const float c1 = 0.8359375;
	const float c2 = 18.8515625;
	const float c3 = 18.6875;
	vec3 p = exp2(log2(max(e, vec3(1e-8))) * inv_m2);
	vec3 num = max(p - c1, vec3(0.0));
	vec3 l = exp2(log2(max(num / (c2 - c3 * p), vec3(1e-12))) * inv_m1);
	return l * (10000.0 / 203.0);
}

vec3 hlg_to_linear(vec3 e)
{
	const float b = 0.28466892;
	vec3 lo = e * e * (1.0 / 3.0);
	vec3 hi = (exp2(e * 8.0672855 - 4.5169606) + b) * (1.0 / 12.0);
	vec3 scene = mix(lo, hi, step(0.5, e));
	float luma = dot(scene, vec3(0.2627, 0.6780, 0.0593));
	vec3 display = scene * exp2(log2(max(luma, 1e-6)) * 0.2);
	return display * (1000.0 / 203.0);
}

vec3 bt2020_to_bt709_soft(vec3 c)
{
	float luma2020 = dot(c, vec3(0.2627, 0.6780, 0.0593));
	vec3 rgb709 = vec3(
		1.6605 * c.r - 0.5876 * c.g - 0.0728 * c.b,
		-0.1246 * c.r + 1.1329 * c.g - 0.0083 * c.b,
		-0.0182 * c.r - 0.1006 * c.g + 1.1187 * c.b);
	float min_c = min(min(rgb709.r, rgb709.g), rgb709.b);
	if (min_c < 0.0 && luma2020 > 1e-6)
	{
		float t = luma2020 / max(luma2020 - min_c, 1e-6);
		rgb709 = mix(vec3(luma2020), rgb709, clamp(t, 0.0, 1.0));
	}
	return max(rgb709, vec3(0.0));
}

vec3 bt2020_to_bt709(vec3 c)
{
	return bt2020_to_bt709_soft(c);
}

vec3 tonemap_hdr(vec3 c)
{
	const vec3 weights = vec3(0.2126, 0.7152, 0.0722);
	vec3 pos = min(max(c, vec3(0.0)), vec3(65504.0));
	float luma = dot(pos, weights);
	float inv_denom = 1.0 / (1.0 + luma * 0.85);
	vec3 mapped = pos * inv_denom;
	float peak = max(max(mapped.r, mapped.g), mapped.b);
	if (peak <= 1.0)
		return mapped;
	float inv_peak = 1.0 / peak;
	vec3 clipped = mapped * inv_peak;
	float ml = luma * inv_denom;
	float cl = ml * inv_peak;
	float lost = min(ml, 1.0) - cl;
	float room = 1.0 - cl;
	return clipped + (vec3(1.0) - clipped) * clamp(lost / max(room, 1e-6), 0.0, 1.0);
}

vec3 tonemap_scene(vec3 c)
{
	return tonemap_hdr(max(c, vec3(0.0)) * hdr_exposure);
}

vec3 video_to_linear(vec3 rgb_gamma)
{
	vec3 linear;
	if (transfer_function == 1)
	{
		linear = pq_to_linear(rgb_gamma) * hdr_exposure;
		if (wide_gamut)
			linear = bt2020_to_bt709_soft(linear);
		return tonemap_hdr(linear);
	}
	if (transfer_function == 2)
	{
		linear = hlg_to_linear(rgb_gamma) * hdr_exposure;
		if (wide_gamut)
			linear = bt2020_to_bt709_soft(linear);
		return tonemap_hdr(linear);
	}
	if (transfer_function == 3)
	{
		linear = max(rgb_gamma, vec3(0.0)) * hdr_exposure;
		if (wide_gamut)
			linear = bt2020_to_bt709_soft(linear);
		return tonemap_hdr(linear);
	}
	if (transfer_function == 4)
	{
		linear = max(rgb_gamma, vec3(0.0));
		if (wide_gamut)
			linear = bt2020_to_bt709_soft(linear);
		return linear;
	}
	linear = srgb_to_linear(rgb_gamma);
	if (wide_gamut)
		linear = bt2020_to_bt709_soft(linear);
	return linear;
}
