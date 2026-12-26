shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled, depth_draw_opaque, blend_mix;

#include "res://shaders/screen_core.gdshaderinc"

void fragment()
{
	vec4 result = screen_shade(UV, FRAGCOORD.xy, VIEW_INDEX == VIEW_RIGHT);
	if (background_mode == 1 && result.a <= 0.0001)
		discard;
	ALBEDO = result.rgb;
	ALPHA = result.a;
}
