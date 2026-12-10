shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "res://shaders/yuv.gdshaderinc"

uniform vec3 screen_center = vec3(0.0, 1.5, -3.0);
uniform vec3 screen_right = vec3(1.0, 0.0, 0.0);
uniform vec3 screen_up = vec3(0.0, 1.0, 0.0);
uniform vec2 screen_half = vec2(1.7, 1.0);
uniform float screen_curve = 0.0;
uniform int stereo_layout = 0;
uniform bool video_glow = true;
uniform vec3 fallback_glow : source_color = vec3(0.35, 0.35, 0.4);
uniform float glow_lod = 8.0;
uniform float glow_gain = 2.0;
uniform float brightness = 1.0;
uniform float house_lights = 0.22;
uniform float room_floor = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 local_position;
varying vec4 vert_data;

const int COLUMNS = 7;
const int ROWS = 2;

vec3 video_color(vec2 uv)
{
	if (stereo_layout == 1)
		uv.x *= 0.5;
	else if (stereo_layout == 2)
		uv.y *= 0.5;
	vec3 sample_rgb = sample_yuva_lod(uv, glow_lod).xyz;
	return video_to_linear(packed_rgb ? sample_rgb : yuv_to_rgb_gamma(sample_rgb));
}

float hash(vec2 p)
{
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float smooth_noise(vec2 p)
{
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void screen_sample(vec2 uv, vec3 screen_normal, out vec3 source, out vec3 source_normal)
{
	float x = (uv.x * 2.0 - 1.0) * screen_half.x;
	float y = (1.0 - uv.y * 2.0) * screen_half.y;
	if (screen_curve > 0.0001)
	{
		float radius = 1.0 / screen_curve;
		float theta = x * screen_curve;
		float s = sin(theta);
		float c = cos(theta);
		source = screen_center + screen_right * (radius * s) + screen_normal * (radius * (1.0 - c)) + screen_up * y;
		source_normal = normalize(-screen_right * s + screen_normal * c);
	}
	else
	{
		source = screen_center + screen_right * x + screen_up * y;
		source_normal = screen_normal;
	}
}

float curved_ground_shadow(vec3 p, vec3 n, vec3 screen_normal)
{
	if (n.y < 0.35)
		return 1.0;
	vec3 rel = p - screen_center;
	float lx = dot(rel, screen_right);
	float ly = dot(rel, screen_up);
	float lz = dot(rel, screen_normal);
	float arc_x;
	float arc_z;
	vec2 inward;
	if (screen_curve > 0.0001)
	{
		float radius = 1.0 / screen_curve;
		float half_angle = min(screen_half.x * screen_curve, PI);
		float ang = clamp(atan(lx, radius - lz), -half_angle, half_angle);
		arc_x = radius * sin(ang);
		arc_z = radius * (1.0 - cos(ang));
		inward = vec2(-sin(ang), cos(ang));
	}
	else
	{
		arc_x = clamp(lx, -screen_half.x, screen_half.x);
		arc_z = 0.0;
		inward = vec2(0.0, 1.0);
	}
	vec2 delta = vec2(lx - arc_x, lz - arc_z);
	float dist_arc = length(delta);
	float front_side = dot(delta, inward);
	float clearance = max(-ly - screen_half.y, 0.15);
	float shadow_width = 0.35 + clearance * 0.45;
	float under_shadow = smoothstep(0.0, shadow_width, dist_arc);
	float back_shadow = smoothstep(-0.65, 0.35, front_side);
	float shadow = mix(0.26, 1.0, under_shadow) * mix(0.32, 1.0, back_shadow);
	return mix(1.0, shadow, smoothstep(0.35, 0.75, n.y));
}

void surface_material(vec3 lp, vec3 n, vec4 data, out vec3 albedo, out float spec_strength, out float roughness, out vec3 emissive)
{
	int mat_id = int(round(data.r * 10.0));
	float ao = data.g;
	emissive = vec3(0.0);
	spec_strength = 0.05;
	roughness = 0.85;
	if (mat_id == 0)
	{
		float weave = smooth_noise(lp.xz * 26.0) * 0.012 + smooth_noise(lp.xz * 6.0) * 0.008;
		float front_darken = smoothstep(-1.5, -5.0, lp.z);
		vec3 carpet = mix(vec3(0.055, 0.052, 0.062), vec3(0.028, 0.027, 0.033), front_darken);
		float aisle_edge = abs(abs(lp.x) - 3.6);
		float aisle_runner = smoothstep(0.45, 0.38, aisle_edge);
		carpet = mix(carpet, vec3(0.036, 0.034, 0.042), aisle_runner * 0.55);
		albedo = (carpet + weave) * ao;
		spec_strength = 0.06;
		roughness = 0.82;
		float guide_z = step(-4.2, lp.z) * step(lp.z, 5.2);
		float strip = smoothstep(0.028, 0.008, abs(abs(lp.x) - 3.6)) * guide_z;
		float dash = smoothstep(0.15, 0.45, fract(lp.z * 0.65)) * smoothstep(0.95, 0.65, fract(lp.z * 0.65));
		emissive += vec3(1.0, 0.62, 0.24) * strip * (0.28 + 0.72 * dash) * mix(0.16, 0.55, house_lights);
	}
	else if (mat_id == 1)
	{
		float fabric = smooth_noise(vec2(lp.z * 18.0 + lp.x * 18.0, lp.y * 18.0)) * 0.01;
		float front_darken = smoothstep(-2.0, -6.5, lp.z);
		vec3 base = mix(vec3(0.045, 0.044, 0.052), vec3(0.020, 0.020, 0.024), front_darken);
		float panel_seam = smoothstep(0.02, 0.0, abs(fract(lp.z * 0.5) - 0.5) - 0.485);
		albedo = (base * (1.0 - panel_seam * 0.4) + fabric) * ao;
		spec_strength = 0.03;
		roughness = 0.92;
		float sconce_z = abs(fract((lp.z + 0.75) / 2.5) - 0.5) * 2.5;
		float sconce_band = step(-5.5, lp.z) * step(lp.z, 6.0) * step(6.5, abs(lp.x));
		float cone_up = exp(-pow(sconce_z / 0.55, 2.0)) * exp(-pow((lp.y - 3.55) / 1.15, 2.0));
		float cone_dn = exp(-pow(sconce_z / 0.48, 2.0)) * exp(-pow((lp.y - 2.35) / 0.85, 2.0));
		emissive += vec3(1.0, 0.64, 0.28) * (cone_up * 0.14 + cone_dn * 0.09) * sconce_band * mix(0.12, 0.65, house_lights);
	}
	else if (mat_id == 2)
	{
		albedo = vec3(0.016, 0.016, 0.020) * ao;
		spec_strength = 0.02;
		roughness = 0.95;
	}
	else if (mat_id == 3)
	{
		float slat = smoothstep(0.35, 0.65, fract(lp.z * 14.0 + lp.x * 14.0));
		float grain = smooth_noise(vec2(lp.y * 8.0, (lp.x + lp.z) * 32.0)) * 0.018;
		vec3 walnut = mix(vec3(0.052, 0.032, 0.022), vec3(0.095, 0.058, 0.038), slat) + grain;
		albedo = walnut * ao;
		spec_strength = 0.16;
		roughness = 0.55;
	}
	else if (mat_id == 4)
	{
		float nap = smooth_noise(lp.xz * 22.0 + lp.y * 15.0) * 0.014;
		albedo = (vec3(0.075, 0.022, 0.030) + nap) * ao;
		spec_strength = 0.08;
		roughness = 0.78;
	}
	else if (mat_id == 5)
	{
		albedo = vec3(0.030, 0.028, 0.034) * ao;
		spec_strength = 0.22;
		roughness = 0.42;
	}
	else if (mat_id == 6)
	{
		albedo = vec3(0.08, 0.06, 0.04) * ao;
		spec_strength = 0.35;
		roughness = 0.35;
		emissive = vec3(1.0, 0.68, 0.32) * mix(0.22, 1.05, house_lights);
	}
	else
	{
		albedo = vec3(0.022, 0.024, 0.030) * ao;
		spec_strength = 0.28;
		roughness = 0.30;
		emissive = vec3(0.45, 0.52, 0.68) * mix(0.08, 0.28, house_lights);
	}
}

void vertex()
{
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vert_data = COLOR;
}

void fragment()
{
	vec3 p = world_position;
	vec3 n = normalize(world_normal);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - p);
	vec3 screen_normal = normalize(cross(screen_right, screen_up));
	vec3 albedo;
	float spec_strength;
	float roughness;
	vec3 emissive;
	surface_material(local_position, n, vert_data, albedo, spec_strength, roughness, emissive);
	vec3 diffuse_light = vec3(0.0);
	vec3 spec_light = vec3(0.0);
	float cell_area = (screen_half.x * 2.0 / float(COLUMNS)) * (screen_half.y * 2.0 / float(ROWS));
	float spec_exp = mix(48.0, 6.0, roughness);
	for (int column = 0; column < COLUMNS; column++)
	{
		for (int row = 0; row < ROWS; row++)
		{
			vec2 uv = vec2((float(column) + 0.5) / float(COLUMNS), (float(row) + 0.5) / float(ROWS));
			vec3 source;
			vec3 source_normal;
			screen_sample(uv, screen_normal, source, source_normal);
			vec3 to_source = source - p;
			float distance_sq = dot(to_source, to_source);
			vec3 direction = to_source * inversesqrt(max(distance_sq, 0.0001));
			float recv_facing = max(dot(n, direction), 0.0);
			float emit_facing = max(dot(source_normal, -direction), 0.0);
			float attenuation = cell_area / (distance_sq + 1.15);
			vec3 emitted = video_glow ? video_color(uv) : fallback_glow;
			diffuse_light += emitted * recv_facing * emit_facing * attenuation;
			vec3 half_vec = normalize(direction + view_dir);
			float spec_term = pow(max(dot(n, half_vec), 0.0), spec_exp) * emit_facing * recv_facing;
			spec_light += emitted * spec_term * attenuation;
		}
	}
	float shadow = curved_ground_shadow(p, n, screen_normal);
	float fresnel = pow(1.0 - max(dot(n, view_dir), 0.0), 3.0);
	vec3 ambient = vec3(0.018, 0.017, 0.022) + vec3(0.028, 0.020, 0.013) * house_lights;
	vec3 screen_scale = vec3(glow_gain * brightness * shadow);
	vec3 color = albedo * (ambient + diffuse_light * screen_scale);
	color += spec_light * screen_scale * spec_strength * (0.25 + 0.75 * fresnel);
	color += emissive;
	ALBEDO = color;
}
