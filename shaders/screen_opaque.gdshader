shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled, depth_draw_opaque;

#include "res://shaders/screen_core.gdshaderinc"

void fragment()
{
	ALBEDO = screen_shade(UV, FRAGCOORD.xy, VIEW_INDEX == VIEW_RIGHT).rgb;
}
