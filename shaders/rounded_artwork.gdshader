shader_type canvas_item;

uniform vec2 bounds = vec2(128.0);
uniform vec2 rect_offset = vec2(0.0);
uniform float corner_radius = 18.0;
uniform float zoom = 1.0;

varying vec2 local_position;
varying vec4 vertex_color;

void vertex() {
	local_position = VERTEX;
	vertex_color = COLOR;
}

void fragment() {
	if (zoom > 1.001) {
		vec2 zoomed_uv = (UV - vec2(0.5)) / zoom + vec2(0.5);
		COLOR = texture(TEXTURE, zoomed_uv) * vertex_color;
	}
	vec2 pos = local_position - rect_offset;
	float radius = min(corner_radius, min(bounds.x, bounds.y) * 0.5);
	vec2 edge = abs(pos - bounds * 0.5) - bounds * 0.5 + radius;
	float distance = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - radius;
	float width = max(fwidth(distance), 0.001);
	COLOR.a *= 1.0 - smoothstep(-width * 0.5, width * 0.5, distance);
}
