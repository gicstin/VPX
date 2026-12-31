shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D subtitle_texture : source_color, filter_linear, repeat_disable;
uniform float flat_curve = 0.0;
uniform float flat_rotation = 0.0;
uniform float quad_y_offset = 0.0;

void vertex()
{
	if (abs(flat_rotation) > 0.001)
	{
		float rot = radians(flat_rotation);
		float c = cos(rot);
		float s = sin(rot);
		vec2 p = vec2(VERTEX.x, VERTEX.y + quad_y_offset);
		VERTEX.x = p.x * c + p.y * s;
		VERTEX.y = -p.x * s + p.y * c;
	}
	if (flat_curve > 0.0001)
	{
		float radius = 1.0 / flat_curve;
		float theta = VERTEX.x * flat_curve;
		VERTEX.x = radius * sin(theta);
		VERTEX.z += radius * (1.0 - cos(theta));
	}
}

void fragment()
{
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 tex_sz = vec2(textureSize(subtitle_texture, 0));
	vec2 pdx = dx * tex_sz;
	vec2 pdy = dy * tex_sz;
	vec4 c;
	if (max(dot(pdx, pdx), dot(pdy, pdy)) > 1.8225)
	{
		vec2 sx = dx * 0.25;
		vec2 sy = dy * 0.25;
		c = (
			texture(subtitle_texture, UV + sx + sy) +
			texture(subtitle_texture, UV + sx - sy) +
			texture(subtitle_texture, UV - sx + sy) +
			texture(subtitle_texture, UV - sx - sy)
		) * 0.25;
	}
	else
	{
		c = texture(subtitle_texture, UV);
	}
	if (c.a <= 0.001)
		discard;
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
