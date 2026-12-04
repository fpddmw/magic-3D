shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// GS1 Ice v2: Unified 2D Continuous Water-Ice Mass Field + Tri-Source Causal Shallow-Water & Wind Shader
// Zero hardcoded clock scrolling! Fluid ripples strictly driven by:
//   (1) wave_field_tex (64x192 RGBA8 live 2D damped shallow-water PDE: RG=slope, B=eta, A=splash agitation)
//   (2) E13 CPU-integrated phase-continuous wind vector (wind_dir_xz, wind_speed_mps, wind_phase_uv1/uv2 + lee curb shelter)
//   (3) FlowState CPU-integrated advection phase (flow_speed_mps, flow_phase_uv)

uniform sampler2D mass_field_tex : repeat_disable, filter_linear;
uniform sampler2D star_fracture_tex : repeat_disable, filter_linear;
uniform sampler2D wave_field_tex : repeat_disable, filter_linear;
uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D facet_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D bed_stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bed_relief_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D water_wave_tex : hint_normal, repeat_enable, filter_linear_mipmap;

uniform vec2 field_world_origin = vec2(-3.2, -5.8);
uniform vec2 field_world_size = vec2(6.4, 11.6);
uniform vec2 texel_size = vec2(0.0416667, 0.0119048);
uniform int debug_view_mode = 0; // 0 = Lit Stylized, 1 = Pure Clay White Model
uniform float load_stress_uv_x = -10.0;
uniform float load_stress_uv_y = -10.0;
uniform float load_stress_amount : hint_range(0.0, 1.0) = 0.0;

// Tri-source causal fluid surface uniforms (CPU phase-integrated, zero clock-multiplied phase jumps!)
uniform vec2 wind_dir_xz = vec2(1.0, 0.0);
uniform float wind_speed_mps = 0.0;
uniform vec2 wind_phase_uv1 = vec2(0.0, 0.0);
uniform vec2 wind_phase_uv2 = vec2(0.0, 0.0);
uniform float flow_speed_mps = 0.0;
uniform vec2 flow_phase_uv = vec2(0.0, 0.0);

varying vec3 v_world_pos;
varying vec2 v_field_uv;
varying vec2 v_freeze_dir;

vec4 sample_decoded(vec2 uv) {
	vec2 cuv = clamp(uv, vec2(0.001), vec2(0.999));
	vec4 raw = textureLod(mass_field_tex, cuv, 0.0);
	vec2 sf = textureLod(star_fracture_tex, cuv, 0.0).rg;
	float sdf_m = (sf.r - 0.5) * 0.24;
	float hole_intact = smoothstep(-0.005, 0.006, sdf_m);
	float h_ice = raw.r * raw.r * 0.25;
	float h_water = raw.g * raw.g * 0.55;
	return vec4(h_ice, h_water, raw.b, hole_intact);
}

float surface_displacement(vec4 dec, vec2 w_xz) {
	float h_ice = dec.x;
	float intact = dec.w;
	float structural = smoothstep(0.0035, 0.024, h_ice) * intact;
	float ridge_tex = textureLod(frost_fissure_tex, w_xz * 0.36, 0.0).r;
	float bevel_crest = (ridge_tex - 0.36) * 0.058 * smoothstep(0.04, 0.14, h_ice);
	return (h_ice * 0.22 + max(bevel_crest, -0.008)) * structural;
}

// Procedural + texture-warped 6-fold (60 deg) hexagonal dendritic crystal spears & secondary barbs!
float eval_hex_dendrite(vec2 w_xz, vec2 freeze_dir, vec3 ff, vec3 ff_fine) {
	vec2 warp = (vec2(ff.b, ff_fine.b) - 0.5) * 0.16;
	vec2 p = w_xz + warp;

	vec2 ax0 = vec2(1.0, 0.0);
	vec2 ax1 = vec2(0.5, 0.8660254);
	vec2 ax2 = vec2(-0.5, 0.8660254);

	float best_spear = 0.0;
	for (int k = 0; k < 3; k++) {
		vec2 dir = (k == 0) ? ax0 : ((k == 1) ? ax1 : ax2);
		vec2 perp = vec2(-dir.y, dir.x);
		float s = dot(p, dir);
		float u = dot(p, perp);

		float lane_id = floor(u * 5.8);
		float lane_hash = fract(sin(lane_id * 127.1 + float(k) * 311.7) * 43758.5453);
		float lane_phase = abs(fract(u * 5.8) - 0.5) * 2.0;
		float sp_raw = max(0.0, 1.0 - lane_phase);
		float primary_spine = sp_raw * sp_raw * sp_raw;

		vec2 barb_dir = (k == 0) ? ax1 : ((k == 1) ? ax2 : ax0);
		float barb_u = abs(fract(dot(p, vec2(-barb_dir.y, barb_dir.x)) * 18.5 + lane_hash) - 0.5) * 2.0;
		float sb_raw = max(0.0, 1.0 - barb_u);
		float side_barb = (sb_raw * sb_raw * sb_raw) * smoothstep(0.85, 0.12, lane_phase);

		float align = 0.52 + 0.48 * abs(dot(dir, freeze_dir));
		float reach_var = 0.42 + 0.58 * lane_hash * (0.65 + 0.35 * sin(s * 3.2 + lane_hash * 6.28));
		float spear_k = max(primary_spine, side_barb * 0.86) * reach_var * align;
		best_spear = max(best_spear, spear_k);
	}
	return clamp(best_spear * 0.82 + ff_fine.g * 0.28, 0.0, 1.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 fuv = clamp((wp.xz - field_world_origin) / field_world_size, vec2(0.001), vec2(0.999));
	vec4 dec = sample_decoded(fuv);
	vec4 wf_v = textureLod(wave_field_tex, fuv, 0.0);

	// Real 2D shallow-water vertical heave eta(x,z) strictly on >3.5mm unfrozen liquid water (0 on dry stone, 2mm film & solid ice!)
	float open_water_v = smoothstep(0.0035, 0.012, dec.y) * (1.0 - smoothstep(0.010, 0.025, dec.x) * dec.w);
	float eta_m = (wf_v.b - 0.5019608) * 0.142 * open_water_v;
	float dy = surface_displacement(dec, wp.xz) + eta_m;
	VERTEX.y += dy;
	wp.y += dy;

	vec2 step_w = texel_size * field_world_size;
	float r_px = textureLod(mass_field_tex, clamp(fuv + vec2(texel_size.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).r;
	float r_mx = textureLod(mass_field_tex, clamp(fuv - vec2(texel_size.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).r;
	float r_pz = textureLod(mass_field_tex, clamp(fuv + vec2(0.0, texel_size.y), vec2(0.001), vec2(0.999)), 0.0).r;
	float r_mz = textureLod(mass_field_tex, clamp(fuv - vec2(0.0, texel_size.y), vec2(0.001), vec2(0.999)), 0.0).r;

	float h_px = (r_px * r_px * 0.25) * 0.22;
	float h_mx = (r_mx * r_mx * 0.25) * 0.22;
	float h_pz = (r_pz * r_pz * 0.25) * 0.22;
	float h_mz = (r_mz * r_mz * 0.25) * 0.22;
	vec3 grad_ice_n = normalize(vec3(-(h_px - h_mx) / max(2.0 * step_w.x, 0.02), 1.0, -(h_pz - h_mz) / max(2.0 * step_w.y, 0.02)));
	vec2 v_slope = (wf_v.rg - vec2(0.5019608)) * 1.65 * open_water_v;
	vec3 wave_geom_n = normalize(vec3(-v_slope.x, 1.0, -v_slope.y));
	vec3 target_n = mix(wave_geom_n, grad_ice_n, smoothstep(0.004, 0.03, dec.x) * dec.w);
	NORMAL = normalize(mix(NORMAL, target_n, max(open_water_v, smoothstep(0.004, 0.03, dec.x) * dec.w)));

	vec2 grad_ice = vec2(r_mx - r_px, r_mz - r_pz);
	v_freeze_dir = (length(grad_ice) > 1e-4) ? normalize(grad_ice) : vec2(0.0, 1.0);
	v_world_pos = wp;
	v_field_uv = fuv;
}

void fragment() {
	if (debug_view_mode == 1) {
		ALBEDO = vec3(0.56, 0.58, 0.60);
		ROUGHNESS = 0.62;
		SPECULAR = 0.22;
		METALLIC = 0.0;
	} else {
		vec2 cuv = clamp(v_field_uv, vec2(0.001), vec2(0.999));
		vec4 raw = texture(mass_field_tex, cuv);
		vec2 sf = texture(star_fracture_tex, cuv).rg;
		vec4 wf = texture(wave_field_tex, cuv);
		float sdf_m = (sf.r - 0.5) * 0.24;
		float radial_crack_d11 = sf.g;

		float hole_intact = smoothstep(-0.004, 0.005, sdf_m);

		float h_ice = raw.r * raw.r * 0.25;
		float h_water = raw.g * raw.g * 0.55;
		float rime = raw.b;
		float total_water_eq = h_water + h_ice * 0.917;

		vec2 w_uv = v_world_pos.xz * 0.36;
		vec3 ff = texture(frost_fissure_tex, w_uv).rgb;
		vec3 ff_fine = texture(frost_fissure_tex, w_uv * 2.45 + vec2(0.31, -0.19)).rgb;
		float has_liquid = smoothstep(0.0003, 0.0018, total_water_eq);
		float hex_spear = (h_ice < 0.034 || (has_liquid < 0.5 && rime > 0.02))
			? eval_hex_dendrite(v_world_pos.xz, normalize(v_freeze_dir + vec2(1e-4, 0.0)), ff, ff_fine)
			: ff_fine.g;

		// Evaluate ice presence first so solid ice cleanly damps/blocks open-water wave shading
		float is_2mm_film = (1.0 - smoothstep(0.001, 0.005, total_water_eq)) * smoothstep(0.00025, 0.0018, h_ice);
		float front_prog = clamp(h_ice / 0.024, 0.0, 1.0);
		float needle_gate = (is_2mm_film > 0.2)
			? (clamp(h_ice / 0.0016, 0.0, 1.0) + hex_spear * 0.55)
			: (front_prog + hex_spear * 0.84 * smoothstep(0.00025, 0.0022, h_ice));
		float raw_ice_presence = smoothstep(0.74, 0.785, needle_gate);
		float ice_coverage = raw_ice_presence * hole_intact;

		// 1. Tri-Source Causal Water Surface Ripples (2D Shallow-Water PDE + E13 Wind + FlowState)
		float effective_depth = (sdf_m < 0.005) ? max(h_water, 0.48) : h_water;
		// Strict depth gate: dry stone & <=2mm wet film have deep_liquid == 0.0 (ZERO fake wet-film wobble!)
		float deep_liquid = smoothstep(0.0035, 0.0090, effective_depth);
		float open_water_mask = deep_liquid * (1.0 - ice_coverage * smoothstep(0.004, 0.025, h_ice));

		// Source A: 2D Damped Shallow-Water PDE gradient (wading wakes, plunge rings, wall/ice reflections, C10 bobbing)
		vec2 pde_slope = (wf.rg - vec2(0.5019608)) * 4.25 * open_water_mask;
		float splash_foam = wf.a * open_water_mask;

		// Source B: E13 Wind-driven capillary ripples aligned to wind_dir_xz +- 18 deg + windward stone-curb lee shelter (0.35-0.45m)
		float in_canal = step(0.15, v_world_pos.x);
		vec2 b_min = mix(vec2(-2.50, 1.25), vec2(0.20, -5.50), in_canal);
		vec2 b_max = mix(vec2(-0.55, 4.05), vec2(3.00, 5.50), in_canal);
		float d_up_x = (wind_dir_xz.x >= 0.0) ? max(v_world_pos.x - b_min.x, 0.0) : max(b_max.x - v_world_pos.x, 0.0);
		float d_up_z = (wind_dir_xz.y >= 0.0) ? max(v_world_pos.z - b_min.y, 0.0) : max(b_max.y - v_world_pos.z, 0.0);
		float fetch_x = (abs(wind_dir_xz.x) > 0.08) ? (d_up_x / abs(wind_dir_xz.x)) : 99.0;
		float fetch_z = (abs(wind_dir_xz.y) > 0.08) ? (d_up_z / abs(wind_dir_xz.y)) : 99.0;
		float upwind_fetch_m = min(fetch_x, fetch_z);
		// Within 0.35-0.45m of the windward stone curb, the wall shelters water into a calm leeward shadow band!
		float lee_shelter = mix(0.02, 1.0, smoothstep(0.08, 0.46, upwind_fetch_m));

		vec2 wd = normalize(wind_dir_xz + vec2(1e-5, 0.0));
		vec2 rot1 = vec2(wd.x * 0.9510565 - wd.y * 0.3090170, wd.x * 0.3090170 + wd.y * 0.9510565);
		vec2 rot2 = vec2(wd.x * 0.9510565 + wd.y * 0.3090170, -wd.x * 0.3090170 + wd.y * 0.9510565);
		float along_w1 = dot(v_world_pos.xz, rot1);
		float across_w1 = dot(v_world_pos.xz, vec2(-rot1.y, rot1.x));
		float along_w2 = dot(v_world_pos.xz, rot2);
		float across_w2 = dot(v_world_pos.xz, vec2(-rot2.y, rot2.x));

		vec2 uv_cap1 = vec2(along_w1 * 1.55, across_w1 * 0.55) - wind_phase_uv1;
		vec2 uv_cap2 = vec2(along_w2 * 2.75, across_w2 * 1.05) - wind_phase_uv2;
		vec2 n1 = texture(water_wave_tex, uv_cap1).rg * 2.0 - 1.0;
		vec2 n2 = texture(water_wave_tex, uv_cap2).rg * 2.0 - 1.0;
		vec2 cap_raw = n1 * 1.35 + n2 * 0.95;

		// Organic multi-scale broken wind wavelets (warped laterally so crests are natural scalloped wavelets, NEVER straight stripes!)
		float ph1 = (wind_phase_uv1.x * rot1.x + wind_phase_uv1.y * rot1.y) * 10.5;
		float ph2 = (wind_phase_uv2.x * rot2.x + wind_phase_uv2.y * rot2.y) * 13.0;
		float warp_lat1 = sin(across_w1 * 3.4 + ff.b * 5.2) * 2.1 + n1.y * 2.4;
		float warp_lat2 = cos(across_w2 * 5.1 - ff_fine.b * 4.8) * 1.8 + n2.x * 2.0;
		float wavelet1 = sin(along_w1 * 15.5 + warp_lat1 - ph1);
		float wavelet2 = sin(along_w2 * 24.0 + warp_lat2 - ph2);
		float wind_chop = (wavelet1 * 0.58 + wavelet2 * 0.42) * (0.45 + 0.55 * smoothstep(-0.4, 0.6, n1.x + n2.y));

		vec2 cap_world = wd * (cap_raw.x + wind_chop * 0.52) + vec2(-wd.y, wd.x) * (cap_raw.y * 0.55);
		float wind_amp = clamp(wind_speed_mps / 7.2, 0.0, 1.35) * lee_shelter * open_water_mask;

		// Source C: FlowState advection ripples
		float flow_amp = clamp(flow_speed_mps / 2.2, 0.0, 0.85) * open_water_mask;
		vec2 flow_raw = (texture(water_wave_tex, v_world_pos.xz * 0.78 - flow_phase_uv).rg * 2.0 - 1.0);

		// When wind==0, flow==0, and PDE is quiescent -> wave_n is IDENTICALLY vec2(0.0) (glassy mirror)!
		vec2 wave_n = pde_slope + cap_world * wind_amp + flow_raw * flow_amp;
		float wave_energy = length(wave_n);

		vec2 refract_offset = wave_n * min(effective_depth, 0.55) * 0.16;
		vec2 stone_uv = v_world_pos.xz * 0.26 + refract_offset * has_liquid;
		vec4 stone_paint = texture(bed_stone_tex, stone_uv);
		vec4 stone_tool = texture(bed_relief_tex, stone_uv);
		vec3 dry_stone_col = clamp(stone_paint.rgb * 0.88, vec3(0.045, 0.068, 0.078), vec3(0.28, 0.33, 0.35));

		float wet_dark = mix(1.0, 0.50, smoothstep(0.0002, 0.0018, total_water_eq));
		vec3 wetted_bed = dry_stone_col * wet_dark;
		vec3 absorb = exp(-vec3(7.4, 3.45, 2.50) * (effective_depth * 2.60));
		vec3 deep_canal_teal = vec3(0.004, 0.024, 0.032); // True linear #0d2930 deep canal abyss!
		vec3 water_col = mix(deep_canal_teal, wetted_bed, absorb);

		// Caustics & crest sky-catch ONLY appear when actual waves exist (0 when calm mirror!)
		float wave_act_gate = smoothstep(0.015, 0.16, wave_energy);
		float c_raw = max(0.0, 1.0 - abs(wave_n.x + wave_n.y) * 1.45);
		float caustic = (c_raw * c_raw * c_raw) * wave_act_gate * smoothstep(0.01, 0.12, effective_depth) * exp(-effective_depth * 2.4);
		water_col += vec3(0.018, 0.056, 0.074) * caustic;

		// Moonlit directional sky-catch on propagating wave crests (crisp rings, wall reflections & lee calm strip!)
		float pde_crest_band = smoothstep(0.05, 0.55, length(pde_slope)) * (0.45 + 0.55 * clamp(dot(normalize(pde_slope + vec2(1e-5)), normalize(vec2(-0.45, 0.65))) * 0.5 + 0.5, 0.0, 1.0));
		float crest_catch = clamp(dot(wave_n, normalize(vec2(-0.55, 0.45))) * 0.52 + wave_energy * 0.24 + pde_crest_band * 0.72, 0.0, 1.0) * wave_act_gate;
		water_col = mix(water_col, vec3(0.095, 0.285, 0.355), crest_catch * 0.76);
		water_col = mix(water_col, vec3(0.22, 0.52, 0.60), clamp(splash_foam * 0.24, 0.0, 0.28));

		// Subtle water meniscus just inside broken jagged star-crack holes (-2.5cm .. 0cm)
		float water_meniscus = smoothstep(-0.028, -0.002, sdf_m) * (1.0 - hole_intact);
		water_col = mix(water_col, vec3(0.035, 0.115, 0.145), water_meniscus * 0.55);

		// 2. Razor-Sharp Hexagonal Dendritic Frontier -> Coalesced Ice Sheet (C20 + B01)
		float ndv = clamp(dot(NORMAL, VIEW), 0.12, 1.0);
		vec2 parallax = (VIEW.xz / max(ndv, 0.25)) * min(h_ice, 0.18) * 0.35;
		float deep_fissure = texture(frost_fissure_tex, w_uv * 1.45 - parallax).b;
		float mid_fissure = texture(frost_fissure_tex, w_uv * 2.65 - parallax * 0.45).b;
		float iv_raw = clamp(deep_fissure * 0.65 + mid_fissure * 0.45, 0.0, 1.0);
		float internal_vein = iv_raw * iv_raw;

		float thick_factor = smoothstep(0.025, 0.115, h_ice);

		float hs2 = hex_spear * hex_spear;
		vec3 needle_spine_tint = mix(vec3(0.012, 0.068, 0.092), vec3(0.145, 0.425, 0.505), hs2);
		vec3 thin_brittle_tint = mix(vec3(0.007, 0.042, 0.058), needle_spine_tint, 0.55 + 0.45 * (1.0 - front_prog));
		vec3 thick_body_tint = mix(vec3(0.022, 0.145, 0.198), vec3(0.240, 0.585, 0.665), clamp(ff.r * 0.55 + internal_vein * 0.60, 0.0, 1.0));
		float rc_raw = smoothstep(0.58, 0.93, ff.r);
		float ridge_crest = (rc_raw * rc_raw) * thick_factor;
		thick_body_tint = mix(thick_body_tint, vec3(0.640, 0.952, 0.985), ridge_crest * 0.78);

		vec3 ice_surface_col = mix(thin_brittle_tint, thick_body_tint, thick_factor);
		ice_surface_col = mix(ice_surface_col, vec3(0.12, 0.28, 0.34), is_2mm_film * 0.55);

		// 3. Natural D08 Broken Polygonal Ice Edge + D11 Radial Hairline Cracks (Strictly scaled by local h_ice!)
		float rim_width_m = clamp(h_ice * 0.42 + 0.009, 0.010, 0.042);
		float d08_edge_band = hole_intact * (1.0 - smoothstep(0.002, rim_width_m, sdf_m));
		vec3 thin_rim_col = vec3(0.055, 0.235, 0.295);
		vec3 thick_rim_col = vec3(0.560, 0.910, 0.960);
		vec3 d08_rim_col = mix(thin_rim_col, thick_rim_col, thick_factor);
		ice_surface_col = mix(ice_surface_col, d08_rim_col, d08_edge_band * 0.88);

		float crack_vis = radial_crack_d11 * hole_intact * smoothstep(0.001, 0.008, h_ice);
		vec3 crack_col = mix(vec3(0.085, 0.310, 0.385), vec3(0.620, 0.940, 0.980), thick_factor);
		ice_surface_col = mix(ice_surface_col, crack_col, crack_vis * 0.82);

		float dist_stress = length(v_world_pos.xz - vec2(load_stress_uv_x, load_stress_uv_y));
		float stress_white = load_stress_amount * (1.0 - smoothstep(0.15, 0.95, dist_stress)) * mid_fissure;
		ice_surface_col = mix(ice_surface_col, vec3(0.640, 0.952, 0.985), stress_white * 0.58);

		float spine_highlight = (1.0 - front_prog) * smoothstep(0.55, 0.95, hex_spear) * 0.34;
		float ice_opacity = clamp(0.46 + 0.51 * smoothstep(0.010, 0.095, h_ice) + spine_highlight + d08_edge_band * 0.35 + crack_vis * 0.30, 0.0, 0.98);

		// Calm mirror Fresnel sky sheen on flat dark water so 0 m/s mirror stillness reads like polished dark glass!
		float f1 = 1.0 - ndv;
		float water_fresnel = (f1 * f1) * (f1 * f1) * deep_liquid;
		vec3 mirror_water_col = mix(water_col, vec3(0.032, 0.092, 0.118), water_fresnel * 0.55);

		vec3 base_liquid_or_stone = mix(dry_stone_col, mirror_water_col, has_liquid);
		float dry_frost = (1.0 - has_liquid) * rime * smoothstep(0.52, 0.90, hex_spear);
		base_liquid_or_stone = mix(base_liquid_or_stone, vec3(0.24, 0.42, 0.48), dry_frost * 0.50);

		ALBEDO = mix(base_liquid_or_stone, ice_surface_col, ice_coverage * ice_opacity);

		float needle_tip_glint = ice_coverage * (1.0 - smoothstep(0.002, 0.022, h_ice)) * (hs2 * hex_spear);
		EMISSION = vec3(0.06, 0.24, 0.30) * (ridge_crest * 0.38 + needle_tip_glint * 0.52 + stress_white * 0.35);

		vec3 stone_n = stone_tool.rgb;
		vec3 water_n = normalize(vec3(wave_n * 0.72, 1.0)) * 0.5 + 0.5;
		vec3 ice_n = texture(facet_normal_tex, w_uv * 1.40).rgb;
		vec3 base_n = mix(stone_n, water_n, has_liquid * deep_liquid);
		NORMAL_MAP = mix(base_n, ice_n, ice_coverage);
		NORMAL_MAP_DEPTH = mix(0.85, 1.38, max(ice_coverage * (0.35 + 0.65 * thick_factor + d08_edge_band * 0.5), open_water_mask * min(wave_energy * 1.2, 1.0)));

		// Mirror-flat roughness (0.038) at 0 m/s calm water; slightly roughened (0.085) in choppy wind/splash!
		float water_rough = mix(0.038, 0.092, clamp(wave_energy * 0.65 + splash_foam * 0.5, 0.0, 1.0));
		float base_rough = mix(clamp(stone_tool.a, 0.55, 0.85), mix(0.16, water_rough, deep_liquid), has_liquid);
		float ice_rough = mix(0.08, 0.24, thick_factor * 0.55 + ff_fine.g * 0.35);
		ROUGHNESS = mix(base_rough, ice_rough, ice_coverage);
		SPECULAR = mix(0.24, mix(0.68, 0.56, ice_coverage), max(has_liquid, ice_coverage));
		METALLIC = 0.0;
	}
}
