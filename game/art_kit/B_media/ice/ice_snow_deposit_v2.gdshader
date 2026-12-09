shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// GS1-GS4 Supported Ground A13 Radial Frost Veins + h_snow Snowbank Deposit Shader
// Strictly clipped inside physical supporting geometry rectangles (support_rects_xz)!
// Zero floating frost/snow over empty abyss beside narrow suspended bridges!

uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D facet_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;

// Locked 5-uniform contract
uniform float sigma_mass : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_flux : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float porosity_air : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;

uniform vec3 impact_locus_world = vec3(0.0, 0.0, 0.0);
uniform vec3 line_half_axis_world = vec3(0.0, 0.0, 0.0);
uniform float outer_radius_m = 4.2;
uniform float vein_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_max_height_m = 0.34;
uniform int support_rect_count = 1;
// Each vec4 is (min_x, min_z, max_x, max_z) in world XZ
uniform vec4 support_rects_xz[4];
uniform int debug_view_mode = 0;

varying vec3 v_world_pos;
varying float v_radial_u;

float inside_support_mask(vec2 xz) {
	float inside = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i < support_rect_count) {
			vec4 r = support_rects_xz[i];
			float mx = step(r.x, xz.x) * step(xz.x, r.z);
			float mz = step(r.y, xz.y) * step(xz.y, r.w);
			inside = max(inside, mx * mz);
		}
	}
	return inside;
}

void vertex() {
	// Patch grid plane centered on impact_locus_world XZ
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 seg = line_half_axis_world.xz;
	float seg_len2 = dot(seg, seg);
	vec2 closest_xz = impact_locus_world.xz;
	if (seg_len2 > 1e-4) {
		float proj_t = clamp(dot(wp.xz - impact_locus_world.xz, seg) / seg_len2, -1.0, 1.0);
		closest_xz += seg * proj_t;
	}
	float dist = length(wp.xz - closest_xz);
	float u_r = clamp(dist / max(outer_radius_m, 0.1), 0.0, 1.0);
	v_radial_u = u_r;

	// Check real physical support geometry BEFORE raising h_snow mounds!
	float sup = inside_support_mask(wp.xz);
	float snow_w = smoothstep(0.52, 0.82, porosity_air);
	float dome = pow(max(0.0, 1.0 - u_r), 1.35) * (0.72 + 0.28 * sin(wp.x * 4.5 + wp.z * 3.8));
	float drift_ridge = 0.85 + 0.15 * sin(wp.x * 6.5 - wp.z * 5.0);
	float h_snow = snow_max_height_m * snow_amount * snow_w * dome * drift_ridge * sup;

	VERTEX.y += h_snow;
	wp.y += h_snow;
	v_world_pos = wp;
}

void fragment() {
	float sup = inside_support_mask(v_world_pos.xz);
	if (sup < 0.5) {
		discard;
	}

	if (debug_view_mode == 1) {
		float snow_w = smoothstep(0.52, 0.82, porosity_air);
		if (snow_amount * snow_w < 0.05) {
			discard;
		}
		ALBEDO = vec3(0.68, 0.70, 0.72);
		ROUGHNESS = 0.78;
		SPECULAR = 0.18;
		METALLIC = 0.0;
	} else {
		vec2 seg = line_half_axis_world.xz;
		float seg_len2 = dot(seg, seg);
		vec2 closest_xz = impact_locus_world.xz;
		if (seg_len2 > 1e-4) {
			float proj_t = clamp(dot(v_world_pos.xz - impact_locus_world.xz, seg) / seg_len2, -1.0, 1.0);
			closest_xz += seg * proj_t;
		}
		vec2 delta = v_world_pos.xz - closest_xz;
		float dist = length(delta);
		vec2 dir = dist > 1e-4 ? (delta / dist) : vec2(1.0, 0.0);

		vec3 ff = texture(frost_fissure_tex, v_world_pos.xz * 0.48).rgb;
		vec3 ff_fine = texture(frost_fissure_tex, v_world_pos.xz * 1.25 + vec2(0.17, -0.29)).rgb;

		// Flagstone masonry mortar seams + hairline stone cracks (no radial cross starburst over stone centers!)
		vec2 brick_uv = v_world_pos.xz * vec2(1.45, 1.15);
		float row_id = floor(brick_uv.y);
		brick_uv.x += mod(row_id, 2.0) * 0.5;
		vec2 seam_dist = abs(fract(brick_uv) - 0.5);
		float stone_mortar = 1.0 - smoothstep(0.466, 0.496, max(seam_dist.x, seam_dist.y) + (ff.r - 0.5) * 0.022);
		float mortar_veins = 1.0 - stone_mortar;

		float ang = atan(dir.y, dir.x);
		float hex_rays = pow(abs(cos(ang * 3.0 + ff.b * 0.65)), 5.5);
		float hairline = smoothstep(0.80, 0.95, ff_fine.g * 0.65 + ff.g * 0.40);
		float flux_knee = smoothstep(0.35, 0.92, sigma_flux);
		float vein_reach = mix(0.28, 0.95, flux_knee) * vein_reveal * outer_radius_m;
		float dir_reach = vein_reach * (0.74 + 0.32 * hex_rays);

		float plane_edge_fade = smoothstep(0.96, 0.32, dist / max(outer_radius_m, 0.1));
		float reach_mask = (1.0 - smoothstep(dir_reach * 0.42, max(0.08, dir_reach), dist + (ff.r - 0.5) * 0.28)) * plane_edge_fade;
		float collar_glow = exp(-dist * 6.8) * 0.45 * plane_edge_fade;
		float seam_bite = clamp(mortar_veins * 0.98 + hairline * 0.45, 0.0, 1.0);
		float vein_alpha = clamp((seam_bite * reach_mask + collar_glow) * flux_knee, 0.0, 0.88);

		float snow_w = smoothstep(0.52, 0.82, porosity_air);
		float snow_reach = smoothstep(1.0, 0.35, v_radial_u + (ff.r - 0.5) * 0.22);
		float snow_cov = clamp(snow_amount * snow_w * snow_reach * 1.25, 0.0, 0.98);

		float total_alpha = max(vein_alpha, snow_cov);
		if (total_alpha < 0.025) {
			discard;
		}

		vec3 frost_col = mix(vec3(0.32, 0.66, 0.74), vec3(0.84, 0.97, 1.0), clamp(mortar_veins * 0.55 + hex_rays * 0.45 + collar_glow * 0.45, 0.0, 1.0));
		vec3 snow_col = mix(vec3(0.48, 0.64, 0.70), vec3(0.84, 0.93, 0.96), clamp(ff.r * 0.55 + (1.0 - v_radial_u) * 0.45, 0.0, 1.0));

		ALBEDO = mix(frost_col, snow_col, smoothstep(0.05, 0.55, snow_cov));
		EMISSION = vec3(0.14, 0.42, 0.50) * vein_alpha * 0.58 * (1.0 - snow_cov);

		vec3 fn = texture(facet_normal_tex, v_world_pos.xz * 0.95).rgb * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + vec3(fn.x, 0.0, fn.y) * mix(0.22, 0.38, snow_cov));
		ROUGHNESS = mix(0.32, 0.90, snow_cov);
		SPECULAR = mix(0.48, 0.14, snow_cov);
		ALPHA = total_alpha;
	}
}
