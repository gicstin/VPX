shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_back, depth_draw_opaque;

uniform vec3 screen_center = vec3(0.0, 1.5, -3.0);
uniform vec3 screen_right = vec3(1.0, 0.0, 0.0);
uniform vec3 screen_up = vec3(0.0, 1.0, 0.0);
uniform vec2 screen_half = vec2(1.7, 1.0);
uniform float screen_curve = 0.0;
uniform int stereo_layout = 0;
uniform bool packed_rgb = false;
uniform bool video_glow = true;
uniform vec3 fallback_glow : source_color = vec3(0.35, 0.35, 0.4);
uniform float glow_lod = 8.0;
uniform float glow_gain = 2.0;
uniform float brightness = 1.0;
uniform float house_lights = 0.22;
uniform sampler2D glow_map : filter_nearest;
uniform bool use_glow_map = true;
uniform vec3 glow_pos[8];
uniform vec3 glow_norm[8];
uniform bool use_glow_cells = true;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 local_position;
varying vec4 vert_data;
varying flat vec3 v_glow0;
varying flat vec3 v_glow1;
varying flat vec3 v_glow2;
varying flat vec3 v_glow3;
varying flat vec3 v_glow4;
varying flat vec3 v_glow5;
varying flat vec3 v_glow6;
varying flat vec3 v_glow7;

const int COLUMNS = 4;
const int ROWS = 2;

float hash(vec2 p)
{
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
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

float curved_ground_shadow(vec3 p, vec3 n, vec3 screen_normal)
{
	if (n.y < 0.35)
		return 1.0;
	vec3 rel = p - screen_center;
	float lx = dot(rel, screen_right);
	float ly = dot(rel, screen_up);
	float lz = dot(rel, screen_normal);
	float clearance = max(-ly - screen_half.y, 0.15);
	float shadow_width = 0.35 + clearance * 0.45;
	if (screen_curve <= 0.0001 && lz > max(shadow_width, 0.35))
		return 1.0;
	float arc_x;
	float arc_z;
	vec2 inward;
	if (screen_curve > 0.0001)
	{
		float radius = 1.0 / screen_curve;
		float half_angle = min(screen_half.x * screen_curve, PI);
		float denom = radius - lz;
		float ang = (abs(lx) < 1e-5 && abs(denom) < 1e-5) ? 0.0 : clamp(atan(lx, denom), -half_angle, half_angle);
		float s = sin(ang);
		float c = cos(ang);
		arc_x = radius * s;
		arc_z = radius * (1.0 - c);
		inward = vec2(-s, c);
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
		float weave = smooth_noise(lp.xz * 22.0) * 0.016;
		float front_darken = 1.0 - smoothstep(-5.0, -1.5, lp.z);
		vec3 carpet = mix(vec3(0.055, 0.052, 0.062), vec3(0.028, 0.027, 0.033), front_darken);
		float aisle_edge = abs(abs(lp.x) - 3.6);
		float aisle_runner = 1.0 - smoothstep(0.38, 0.45, aisle_edge);
		carpet = mix(carpet, vec3(0.036, 0.034, 0.042), aisle_runner * 0.55);
		albedo = (carpet + weave) * ao;
		spec_strength = 0.06;
		roughness = 0.82;
		float guide_z = step(-4.2, lp.z) * step(lp.z, 5.2);
		float strip = (1.0 - smoothstep(0.008, 0.028, aisle_edge)) * guide_z;
		if (strip > 0.0)
		{
			float fz = fract(lp.z * 0.65);
			float dash = smoothstep(0.15, 0.45, fz) * (1.0 - smoothstep(0.65, 0.95, fz));
			emissive = vec3(1.0, 0.62, 0.24) * strip * (0.28 + 0.72 * dash) * mix(0.16, 0.55, house_lights);
		}
	}
	else if (mat_id == 1)
	{
		float fabric = smooth_noise(vec2((lp.z + lp.x) * 18.0, lp.y * 18.0)) * 0.01;
		float front_darken = 1.0 - smoothstep(-6.5, -2.0, lp.z);
		vec3 base = mix(vec3(0.045, 0.044, 0.052), vec3(0.020, 0.020, 0.024), front_darken);
		float panel_seam = 1.0 - smoothstep(0.0, 0.02, abs(fract(lp.z * 0.5) - 0.5) - 0.485);
		albedo = (base * (1.0 - panel_seam * 0.4) + fabric) * ao;
		spec_strength = 0.03;
		roughness = 0.92;
		if (abs(lp.x) >= 6.5 && lp.z >= -5.5 && lp.z <= 6.0)
		{
			float sconce_z = abs(fract((lp.z + 0.75) * 0.4) - 0.5) * 2.5;
			float uz = sconce_z * (1.0 / 0.55);
			float uy = (lp.y - 3.55) * (1.0 / 1.15);
			float dz = sconce_z * (1.0 / 0.48);
			float dy = (lp.y - 2.35) * (1.0 / 0.85);
			float u2 = uz * uz + uy * uy;
			float d2 = dz * dz + dy * dy;
			float cone_up = u2 < 9.0 ? exp2(-u2 * 1.442695) : 0.0;
			float cone_dn = d2 < 9.0 ? exp2(-d2 * 1.442695) : 0.0;
			emissive = vec3(1.0, 0.64, 0.28) * (cone_up * 0.14 + cone_dn * 0.09) * mix(0.12, 0.65, house_lights);
		}
	}
	else if (mat_id == 2)
	{
		albedo = vec3(0.016, 0.016, 0.020) * ao;
		spec_strength = 0.02;
		roughness = 0.95;
	}
	else if (mat_id == 3)
	{
		float slat = smoothstep(0.35, 0.65, fract((lp.z + lp.x) * 14.0));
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
	float area_gain = (screen_half.x * 2.0 / float(COLUMNS)) * (screen_half.y * 2.0 / float(ROWS)) * glow_gain * brightness;
	if (video_glow && use_glow_map)
	{
		v_glow0 = texelFetch(glow_map, ivec2(0, 0), 0).rgb * area_gain;
		v_glow1 = texelFetch(glow_map, ivec2(1, 0), 0).rgb * area_gain;
		v_glow2 = texelFetch(glow_map, ivec2(2, 0), 0).rgb * area_gain;
		v_glow3 = texelFetch(glow_map, ivec2(3, 0), 0).rgb * area_gain;
		v_glow4 = texelFetch(glow_map, ivec2(0, 1), 0).rgb * area_gain;
		v_glow5 = texelFetch(glow_map, ivec2(1, 1), 0).rgb * area_gain;
		v_glow6 = texelFetch(glow_map, ivec2(2, 1), 0).rgb * area_gain;
		v_glow7 = texelFetch(glow_map, ivec2(3, 1), 0).rgb * area_gain;
	}
	else
	{
		vec3 fb = fallback_glow * area_gain;
		v_glow0 = fb; v_glow1 = fb; v_glow2 = fb; v_glow3 = fb;
		v_glow4 = fb; v_glow5 = fb; v_glow6 = fb; v_glow7 = fb;
	}
}

void fragment()
{
	vec3 p = world_position;
	vec3 n = normalize(world_normal);
	vec3 screen_normal = normalize(cross(screen_right, screen_up));
	vec3 ambient = vec3(0.018, 0.017, 0.022) + vec3(0.028, 0.020, 0.013) * house_lights;
	vec3 albedo;
	float spec_strength;
	float roughness;
	vec3 emissive;
	surface_material(local_position, n, vert_data, albedo, spec_strength, roughness, emissive);
	vec3 glow_em[8] = vec3[](v_glow0, v_glow1, v_glow2, v_glow3, v_glow4, v_glow5, v_glow6, v_glow7);
	vec3 diffuse_light = vec3(0.0);
	vec3 spec_light = vec3(0.0);
	if (spec_strength <= 0.10)
	{
		for (int idx = 0; idx < 8; idx++)
		{
			vec3 to_source = glow_pos[idx] - p;
			float r_dot = dot(n, to_source);
			float e_dot = -dot(glow_norm[idx], to_source);
			if (r_dot > 0.0 && e_dot > 0.0)
			{
				float dist_sq = dot(to_source, to_source);
				float w = (r_dot * e_dot) / (max(dist_sq, 0.0001) * (dist_sq + 1.15));
				diffuse_light += glow_em[idx] * w;
			}
		}
		float shadow = curved_ground_shadow(p, n, screen_normal);
		ALBEDO = albedo * (ambient + diffuse_light * shadow) + emissive;
	}
	else
	{
		vec3 to_cam = CAMERA_POSITION_WORLD - p;
		float cam_sq = dot(to_cam, to_cam);
		vec3 view_dir = cam_sq > 1e-8 ? to_cam * inversesqrt(cam_sq) : vec3(0.0, 0.0, 1.0);
		float spec_exp = mix(48.0, 6.0, roughness);
		for (int idx = 0; idx < 8; idx++)
		{
			vec3 to_source = glow_pos[idx] - p;
			float r_dot = dot(n, to_source);
			float e_dot = -dot(glow_norm[idx], to_source);
			if (r_dot > 0.0 && e_dot > 0.0)
			{
				float dist_sq = dot(to_source, to_source);
				float inv_dist = inversesqrt(max(dist_sq, 0.0001));
				float w = (r_dot * e_dot) * (inv_dist * inv_dist) / (dist_sq + 1.15);
				vec3 emitted = glow_em[idx];
				diffuse_light += emitted * w;
				vec3 half_raw = to_source * inv_dist + view_dir;
				float half_sq = dot(half_raw, half_raw);
				vec3 half_vec = half_sq > 1e-8 ? half_raw * inversesqrt(half_sq) : vec3(0.0);
				float ndoth = max(dot(n, half_vec), 0.0);
				float spec = ndoth / (spec_exp - spec_exp * ndoth + ndoth + 0.00001);
				spec_light += emitted * (spec * w);
			}
		}
		float shadow = curved_ground_shadow(p, n, screen_normal);
		float f_v = 1.0 - max(dot(n, view_dir), 0.0);
		float fresnel = f_v * f_v * f_v;
		ALBEDO = albedo * (ambient + diffuse_light * shadow) + spec_light * (shadow * spec_strength * (0.25 + 0.75 * fresnel)) + emissive;
	}
}
