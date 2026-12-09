shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// GS1 Ice v2.6 Dark-Fantasy Unified 2D Water-Ice Canal Field + Tri-Source Causal Shallow-Water & Wind Shader
// Zero hardcoded clock scrolling! Fluid ripples strictly driven by:
//   (1) wave_field_tex (RGBA8 sampled visual ripple field: RG=slope, B=eta, A=splash agitation)
//   (2) E13 CPU-integrated phase-continuous wind vector (multi-scale non-orthogonal domain-warped wavelets, ZERO polka-dot grid!)
//   (3) FlowState CPU-integrated advection phase (flow_speed_mps, flow_phase_uv)
// When wind==0, flow==0, ripple==0 -> wave_n is IDENTICALLY vec2(0.0) (glassy dark mirror)!

uniform sampler2D emitter_radiance;
uniform bool emitter_reflection = false;
uniform vec4 emitter_window = vec4(0.0, 0.0, 1.0, 1.0);
uniform float short_wave_strength = 0.12;

uniform sampler2D mass_field_tex : repeat_disable, filter_linear;
uniform sampler2D star_fracture_tex : repeat_disable, filter_linear;
uniform sampler2D wave_field_tex : repeat_disable, filter_linear;
uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D facet_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D bed_stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bed_relief_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D water_wave_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D interior_cracks_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_scatter_tex : repeat_enable, filter_linear_mipmap; // R=ScatteredCrumbs, G=AngularCracks, B=CrystalPlanes, A=WindDrift

uniform vec2 field_world_origin = vec2(0.0);
uniform vec2 field_world_size = vec2(1.0);
uniform vec2 texel_size = vec2(0.0416667, 0.0119048);
uniform vec3 bed_albedo_tint : source_color = vec3(0.32, 0.37, 0.41);
uniform int debug_view_mode = 0; // 0 = Lit Stylized, 1 = Pure Clay White Model
uniform float load_stress_uv_x = -10.0;
uniform float load_stress_uv_y = -10.0;
uniform float load_stress_amount : hint_range(0.0, 1.0) = 0.0;

// C21 Canal Thermal Melt Controls (irregular jagged-tongue meltwater breach, zero mathematical circle!)
uniform vec2 melt_locus_xz = vec2(-999.0, -999.0);
uniform float melt_radius_m : hint_range(0.0, 8.0) = 0.0;
uniform float melt_glaze_weight : hint_range(0.0, 1.0) = 0.0;

// Locked 5-uniform 4D modulation contract
uniform float sigma_mass : hint_range(0.0, 1.0) = 0.35;
uniform float sigma_flux : hint_range(0.0, 1.0) = 0.35;
uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float porosity_air : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;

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

vec2 rot2d(vec2 p, float c, float s) {
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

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
	float ridge_tex = textureLod(frost_scatter_tex, w_xz * 0.42, 0.0).a;
	float bevel_crest = (ridge_tex - 0.42) * 0.048 * smoothstep(0.04, 0.14, h_ice);
	return (h_ice * 0.22 + max(bevel_crest, -0.006)) * structural;
}

float eval_hex_dendrite(vec2 w_xz, vec4 fs_a, vec4 fs_b) {
	float shard = clamp(fs_a.b * 0.44 + fs_b.a * 0.36 + fs_a.g * 0.34, 0.0, 1.0);
	return clamp(smoothstep(0.18, 0.86, shard), 0.0, 1.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 fuv = clamp((wp.xz - field_world_origin) / field_world_size, vec2(0.001), vec2(0.999));
	vec4 dec = sample_decoded(fuv);
	vec4 wf_v = textureLod(wave_field_tex, fuv, 0.0);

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

		float h_ice_raw = raw.r * raw.r * 0.25;
		float h_water = raw.g * raw.g * 0.55;
		float rime = raw.b;

		vec2 w_uv = v_world_pos.xz * 0.42;
		vec4 fs_a = texture(frost_scatter_tex, w_uv);
		vec4 fs_b = texture(frost_scatter_tex, rot2d(w_uv * 2.25, 0.81915, 0.57358) + vec2(0.31, -0.19));
		vec3 ff = texture(frost_fissure_tex, w_uv * 0.85).rgb;
		vec3 ff_fine = texture(frost_fissure_tex, w_uv * 2.15 + vec2(0.31, -0.19)).rgb;

		// 0. Asymmetric Elongated Jagged-Peninsula Thermal Melt Breach (destroys circular hole + blurry halo!)
		vec2 d_melt = v_world_pos.xz - melt_locus_xz;
		float melt_dist = (melt_radius_m > 0.01) ? length(d_melt) : 999.0;
		// Low-frequency anisotropic elongation + angular crystal-slab lobe distortion (+-55% radius!)
		float ang_m = atan(d_melt.y, d_melt.x);
		float lobe_asym = 1.0 + 0.28 * cos(ang_m * 2.0 + 0.9) + 0.16 * sin(ang_m * 3.0 - 0.5);
		vec2 melt_warp_uv = d_melt * 0.34 + vec2(0.17, 0.41);
		float macro_drift = textureLod(frost_scatter_tex, melt_warp_uv, 0.8).a;
		float drift_warp = (macro_drift - 0.48) * 0.62 + (fs_b.a - 0.50) * 0.26;
		float slab_warp = (fs_a.b - 0.50) * 0.42 + (fs_b.b - 0.50) * 0.18;
		float warped_melt_dist = (melt_dist / max(lobe_asym, 0.55)) * (1.0 + drift_warp + slab_warp);
		float hole_u = warped_melt_dist / max(melt_radius_m, 0.1);

		// Re-shape the underlying smooth preview circular attenuation along the jagged ice-peninsula breach contour!
		float melt_active = (melt_radius_m > 0.01 && melt_dist < melt_radius_m * 1.85) ? melt_glaze_weight : 0.0;
		float h_ice = h_ice_raw;
		if (melt_active > 0.01) {
			float reshape_w = smoothstep(0.05, 0.45, melt_active);
			float env_ice = max(h_ice_raw, 0.16 * smoothstep(0.52, 0.72, hole_u));
			float breach_profile = smoothstep(0.56, 0.68, hole_u + (fs_a.b - 0.5) * 0.16);
			h_ice = mix(h_ice_raw, env_ice * breach_profile, reshape_w);
		}
		float total_water_eq = h_water + h_ice * 0.917;
		float has_liquid = smoothstep(0.0003, 0.0018, total_water_eq);

		float hex_spear = (h_ice < 0.034 || (has_liquid < 0.5 && rime > 0.02))
			? eval_hex_dendrite(v_world_pos.xz, fs_a, fs_b)
			: fs_b.a;

		float melt_radial = (melt_radius_m > 0.01) ? (1.0 - smoothstep(0.54, 0.74, hole_u)) * melt_glaze_weight : 0.0;
		float melt_zone = melt_radial * (1.0 - smoothstep(0.006, 0.036, h_ice));

		float is_2mm_film = (1.0 - smoothstep(0.001, 0.005, total_water_eq)) * smoothstep(0.00025, 0.0018, h_ice);
		float front_prog = clamp(h_ice / 0.024, 0.0, 1.0);
		float melt_smooth_gate = smoothstep(0.008, 0.014, h_ice + (fs_b.a - 0.48) * 0.002);
		float freeze_needle_gate = (is_2mm_film > 0.2)
			? (clamp(h_ice / 0.0016, 0.0, 1.0) + hex_spear * 0.48)
			: (front_prog + hex_spear * 0.62 * smoothstep(0.0003, 0.003, h_ice));
		float freeze_presence = smoothstep(0.58, 0.68, freeze_needle_gate);
		float raw_ice_presence = mix(freeze_presence, melt_smooth_gate, melt_radial);
		float ice_coverage = raw_ice_presence * hole_intact;

		// 1. Tri-Source Causal Water Surface Ripples (2D Shallow-Water PDE + Non-Orthogonal Wind + FlowState)
		float effective_depth = (sdf_m < 0.005 || melt_zone > 0.35) ? max(h_water, 0.45) : h_water;
		float deep_liquid = smoothstep(0.0035, 0.0090, effective_depth);
		float open_water_mask = deep_liquid * (1.0 - ice_coverage * smoothstep(0.004, 0.022, h_ice));

		// Source A: Event-driven ripple gradient
		vec2 ripple_slope = (wf.rg - vec2(0.5019608)) * 4.25 * open_water_mask;
		float splash_foam = wf.a * open_water_mask;

		// Source B: E13 Wind-driven capillary & swell ripples — 4 non-orthogonal angles + domain warp (ZERO polka-dot grid!)
		vec2 b_min = field_world_origin;
		vec2 b_max = field_world_origin + field_world_size;
		float d_up_x = (wind_dir_xz.x >= 0.0) ? max(v_world_pos.x - b_min.x, 0.0) : max(b_max.x - v_world_pos.x, 0.0);
		float d_up_z = (wind_dir_xz.y >= 0.0) ? max(v_world_pos.z - b_min.y, 0.0) : max(b_max.y - v_world_pos.z, 0.0);
		float fetch_x = (abs(wind_dir_xz.x) > 0.08) ? (d_up_x / abs(wind_dir_xz.x)) : 99.0;
		float fetch_z = (abs(wind_dir_xz.y) > 0.08) ? (d_up_z / abs(wind_dir_xz.y)) : 99.0;
		float upwind_fetch_m = min(fetch_x, fetch_z);
		float lee_shelter = mix(0.02, 1.0, smoothstep(0.08, 0.46, upwind_fetch_m));

		vec2 wd = normalize(wind_dir_xz + vec2(1e-5, 0.0));
		vec2 wp_basis = vec2(dot(v_world_pos.xz, wd), dot(v_world_pos.xz, vec2(-wd.y, wd.x)));
		float adv1 = dot(wind_phase_uv1, vec2(0.85, 0.35));
		float adv2 = dot(wind_phase_uv2, vec2(0.75, -0.45));

		// Non-orthogonal angles: +11 deg, -27 deg, +43 deg, -8 deg with irrational scale ratios!
		vec2 p_sw1 = rot2d(wp_basis, 0.98163, 0.19081) * vec2(0.68, 0.28) - vec2(adv1 * 0.42, adv2 * 0.11);
		vec2 p_sw2 = rot2d(wp_basis, 0.89101, -0.45399) * vec2(1.31, 0.54) - vec2(adv2 * 0.58, -adv1 * 0.14);
		vec2 n_sw1 = texture(water_wave_tex, p_sw1).rg * 2.0 - 1.0;
		vec2 n_sw2 = texture(water_wave_tex, p_sw2).rg * 2.0 - 1.0;

		// Low-frequency swell domain-warps high-frequency wind ripples so crests weave organically!
		vec2 swell_warp = (n_sw1 * 0.60 + n_sw2 * 0.40) * 0.24;
		vec2 p_rp1 = rot2d(wp_basis + swell_warp, 0.73135, 0.68200) * vec2(2.47, 1.05) - vec2(adv1 * 0.95, adv2 * 0.22);
		vec2 p_rp2 = rot2d(wp_basis - swell_warp * 0.7, 0.99027, -0.13917) * vec2(4.19, 1.72) - vec2(adv2 * 1.18, -adv1 * 0.29);
		vec2 n_rp1 = texture(water_wave_tex, p_rp1).rg * 2.0 - 1.0;
		vec2 n_rp2 = texture(water_wave_tex, p_rp2).rg * 2.0 - 1.0;

		// Rotate tangent slopes back to world XZ
		vec2 s_loc = n_sw1 * 0.95 + n_sw2 * 0.75 + n_rp1 * 0.55 + n_rp2 * 0.35;
		vec2 cap_world = wd * s_loc.x + vec2(-wd.y, wd.x) * s_loc.y;
		float wind_amp = clamp(wind_speed_mps / 7.2, 0.0, 1.35) * lee_shelter * open_water_mask;

		// Source C: FlowState advection ripples
		float flow_amp = clamp(flow_speed_mps / 2.2, 0.0, 0.85) * open_water_mask;
		vec2 flow_raw = (texture(water_wave_tex, v_world_pos.xz * 0.78 - flow_phase_uv).rg * 2.0 - 1.0);

		// When wind==0, flow==0, and ripple field is quiescent -> wave_n is IDENTICALLY vec2(0.0) (mirror stillness)!
		vec2 wave_n = ripple_slope + cap_world * wind_amp + flow_raw * flow_amp;
		float wave_energy = length(wave_n);

		vec2 refract_offset = wave_n * min(effective_depth, 0.55) * 0.20;
		vec2 stone_uv = v_world_pos.xz * 0.26 + refract_offset * has_liquid;
		vec4 stone_paint = texture(bed_stone_tex, stone_uv);
		vec4 stone_tool = texture(bed_relief_tex, stone_uv);
		vec3 dry_stone_col = clamp(stone_paint.rgb * bed_albedo_tint * 0.98, vec3(0.022, 0.030, 0.038), vec3(0.18, 0.21, 0.24));

		// Canal curb depth shadow wrap along x=0 and x=1 walls so water sits deeply in the sunken stone channel!
		float curb_dist = min(cuv.x, 1.0 - cuv.x);
		float wall_ao = mix(0.58, 1.0, smoothstep(0.0, 0.14, curb_dist));

		float wet_dark = mix(1.0, 0.56, smoothstep(0.0002, 0.0018, total_water_eq));
		vec3 wetted_bed = max(dry_stone_col * wet_dark, vec3(0.012, 0.020, 0.028));
		vec3 absorb = exp(-vec3(5.20, 2.35, 1.65) * (effective_depth * 1.85));
		vec3 deep_canal_teal = vec3(0.007, 0.036, 0.056);
		vec3 water_col = mix(deep_canal_teal, wetted_bed, absorb) * wall_ao;

		// Subtle refracted bed caustics & crisp silk wave-crest sheen ONLY when waves exist (0 when calm mirror!)
		float wave_act_gate = smoothstep(0.015, 0.15, wave_energy);
		float c_raw = max(0.0, 1.0 - abs(wave_n.x + wave_n.y) * 1.35);
		float caustic = (c_raw * c_raw * c_raw) * wave_act_gate * smoothstep(0.01, 0.12, effective_depth) * exp(-effective_depth * 2.6);
		water_col += vec3(0.014, 0.052, 0.072) * caustic;

		float ripple_crest_band = smoothstep(0.05, 0.55, length(ripple_slope)) * (0.45 + 0.55 * clamp(dot(normalize(ripple_slope + vec2(1e-5)), normalize(vec2(-0.45, 0.65))) * 0.5 + 0.5, 0.0, 1.0));
		float crest_catch = clamp(dot(wave_n, normalize(vec2(-0.55, 0.45))) * 0.35 + wave_energy * 0.16 + ripple_crest_band * 0.55, 0.0, 1.0) * wave_act_gate;
		// Restrained dark-spring crest sheen (relies on 3D NORMAL_MAP + GGX moonlight glint, NOT flat grey paint!)
		water_col = mix(water_col, vec3(0.032, 0.122, 0.165), crest_catch * 0.32);
		water_col = mix(water_col, vec3(0.18, 0.44, 0.52), clamp(splash_foam * 0.24, 0.0, 0.26));

		float water_meniscus = smoothstep(-0.028, -0.002, sdf_m) * (1.0 - hole_intact);
		water_col = mix(water_col, vec3(0.024, 0.088, 0.118), water_meniscus * 0.55);

		// 2. Dark-Fantasy Chiaroscuro Sea-Obsidian Ice + Crisp Angular Brittle Cracks (ZERO wiggly worms!)
		float ndv = clamp(dot(NORMAL, VIEW), 0.12, 1.0);
		vec2 parallax = (VIEW.xz / max(ndv, 0.25)) * min(h_ice, 0.18) * 0.46;
		vec4 ck_shallow = texture(frost_scatter_tex, w_uv * 1.25 - parallax * 0.45);
		vec4 ck_deep = texture(frost_scatter_tex, rot2d(w_uv * 0.95, 0.80, -0.60) - parallax * 0.92 + vec2(0.23, 0.47));
		vec4 ck_deep2 = texture(frost_scatter_tex, w_uv * 0.68 - parallax * 1.35 + vec2(0.61, 0.13));

		// Crisp straight/angular brittle cleavage cracks & broad parallax internal crystal slabs
		float fine_vein = clamp(smoothstep(0.12, 0.56, ck_shallow.g) * 0.78 + smoothstep(0.16, 0.62, ck_deep.g) * 0.52, 0.0, 1.0);
		float deep_slab = clamp(smoothstep(0.24, 0.86, ck_deep.b) * 0.62 + smoothstep(0.28, 0.88, ck_deep2.b) * 0.48, 0.0, 1.0);

		float thick_factor = smoothstep(0.018, 0.115, h_ice);
		float hs2 = hex_spear * hex_spear;
		vec3 b1_lit_teal = vec3(0.018, 0.185, 0.242);
		vec3 b1_deep_core = vec3(0.004, 0.044, 0.072);
		vec3 b1_inner_cyan = vec3(0.420, 0.900, 0.975);
		vec3 b1_frost_crest = vec3(0.760, 0.945, 0.990);

		vec3 needle_spine_tint = mix(b1_deep_core, b1_lit_teal, hs2 * 0.65 + 0.18);
		vec3 thin_brittle_tint = mix(b1_deep_core * 0.80, needle_spine_tint, 0.48 + 0.42 * (1.0 - front_prog));
		thin_brittle_tint = mix(thin_brittle_tint, b1_deep_core * 0.65, melt_radial * 0.85);
		vec3 thick_body_tint = mix(b1_lit_teal, b1_deep_core, smoothstep(0.014, 0.115, h_ice));
		thick_body_tint *= mix(0.86, 1.06, deep_slab);
		thick_body_tint += b1_inner_cyan * (fine_vein * 0.58) * thick_factor;

		vec3 ice_surface_col = mix(thin_brittle_tint, thick_body_tint, thick_factor) * mix(0.76, 1.0, wall_ao);
		ice_surface_col = mix(ice_surface_col, vec3(0.06, 0.18, 0.24), is_2mm_film * 0.55);

		// Tight jagged wet-ice transition lip along irregular melt breach (zero circular grey halo!)
		float melt_lip = melt_radial * smoothstep(0.006, 0.011, h_ice) * (1.0 - smoothstep(0.011, 0.020, h_ice)) * ice_coverage;
		ice_surface_col = mix(ice_surface_col, b1_deep_core * 0.72, melt_zone * 0.78);
		ice_surface_col += vec3(0.04, 0.18, 0.26) * melt_lip * 0.32;

		// 3. Natural D08 Broken Polygonal Ice Edge + D11 Radial Hairline Cracks (suppressed inside melt breach!)
		float rim_width_m = clamp(h_ice * 0.42 + 0.009, 0.010, 0.042);
		float d08_edge_band = hole_intact * (1.0 - smoothstep(0.002, rim_width_m, sdf_m)) * (1.0 - melt_radial * 0.88);
		vec3 thin_rim_col = vec3(0.045, 0.195, 0.255);
		vec3 thick_rim_col = vec3(0.560, 0.910, 0.970);
		vec3 d08_rim_col = mix(thin_rim_col, thick_rim_col, thick_factor);
		ice_surface_col = mix(ice_surface_col, d08_rim_col, d08_edge_band * 0.88);

		float crack_vis = radial_crack_d11 * hole_intact * smoothstep(0.001, 0.008, h_ice) * (1.0 - melt_radial * 0.82);
		vec3 crack_col = mix(vec3(0.085, 0.310, 0.385), vec3(0.620, 0.940, 0.985), thick_factor);
		ice_surface_col = mix(ice_surface_col, crack_col, crack_vis * 0.82);

		float dist_stress = length(v_world_pos.xz - vec2(load_stress_uv_x, load_stress_uv_y));
		float stress_white = load_stress_amount * (1.0 - smoothstep(0.15, 0.95, dist_stress)) * ck_shallow.g;
		ice_surface_col = mix(ice_surface_col, b1_frost_crest, stress_white * 0.65);

		float spine_highlight = (1.0 - front_prog) * pow(smoothstep(0.62, 0.96, hex_spear), 1.8) * 0.24 * (1.0 - melt_radial);
		float ice_opacity = clamp(0.46 + 0.42 * smoothstep(0.012, 0.105, h_ice) + spine_highlight + d08_edge_band * 0.30 + crack_vis * 0.26, 0.0, 0.90);
		ice_opacity = mix(ice_opacity, smoothstep(0.004, 0.036, h_ice) * 0.88, melt_zone * 0.82);

		// Calm mirror Fresnel sky sheen on flat dark water so 0 m/s mirror stillness reads like polished dark obsidian glass!
		float f1 = 1.0 - ndv;
		float water_fresnel = (f1 * f1) * (f1 * f1) * deep_liquid;
		vec3 mirror_water_col = mix(water_col, vec3(0.042, 0.118, 0.158), clamp(0.12 * deep_liquid + water_fresnel * 0.58, 0.0, 0.72));

		vec3 base_liquid_or_stone = mix(dry_stone_col, mirror_water_col, has_liquid);
		float dry_frost = (1.0 - has_liquid) * rime * smoothstep(0.50, 0.88, fs_a.r);
		base_liquid_or_stone = mix(base_liquid_or_stone, vec3(0.28, 0.46, 0.54), dry_frost * 0.65);

		// Scattered ice crumbs floating tightly near the thermal melt breach rim
		float breach_crumbs = melt_active * smoothstep(0.42, 0.74, hole_u) * (1.0 - smoothstep(0.74, 0.95, hole_u)) * smoothstep(0.62, 0.86, fs_b.r);

		vec3 solid_ice_phase = mix(ice_surface_col, vec3(0.38, 0.58, 0.66), smoothstep(0.18, 0.55, porosity_air) * 0.65 * (1.0 - melt_zone));
		solid_ice_phase = mix(solid_ice_phase, vec3(0.74, 0.86, 0.92), smoothstep(0.58, 0.88, porosity_air) * (1.0 - melt_zone * 0.6));
		vec3 final_albedo = mix(base_liquid_or_stone, solid_ice_phase, ice_coverage * ice_opacity);
		final_albedo = mix(final_albedo, vec3(0.42, 0.68, 0.78), breach_crumbs * 0.55);
		ALBEDO = final_albedo;

		EMISSION = vec3(0.0);
		if (emitter_reflection) {
			vec2 mirrored_uv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y);
			vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
			vec2 perturbed = mirrored_uv + wave_n * aspect * short_wave_strength;
			vec2 target_uv = (clamp(perturbed, vec2(0.001), vec2(0.999)) - emitter_window.xy) / emitter_window.zw;
			vec3 reflected_emitters = texture(emitter_radiance, clamp(target_uv, vec2(0.001), vec2(0.999))).rgb;
			float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
			EMISSION = reflected_emitters * fresnel * has_liquid * (1.0 - ice_coverage);
		}

		vec3 stone_n = stone_tool.rgb;
		vec3 water_n = normalize(vec3(wave_n * 0.92, 1.0)) * 0.5 + 0.5;
		vec3 ice_n = mix(texture(facet_normal_tex, w_uv * 1.35).rgb, vec3(0.5, 0.5, 1.0), melt_zone * 0.72);
		vec3 base_n = mix(stone_n, water_n, has_liquid * deep_liquid);
		NORMAL_MAP = mix(base_n, ice_n, ice_coverage);
		NORMAL_MAP_DEPTH = mix(0.85, 1.48, max(ice_coverage * (0.38 + 0.62 * thick_factor + d08_edge_band * 0.5) * (1.0 - melt_zone * 0.68), open_water_mask * min(wave_energy * 1.45, 1.0)));

		// Mirror-flat roughness (0.032) at 0 m/s calm water; crisp silk specular on wind waves; obsidian glaze on melt rim!
		float water_rough = mix(0.032, 0.078, clamp(wave_energy * 0.55 + splash_foam * 0.45, 0.0, 1.0));
		float base_rough = mix(clamp(stone_tool.a, 0.55, 0.85), mix(0.14, water_rough, deep_liquid), has_liquid);
		float ice_rough = mix(0.068, 0.22, thick_factor * 0.55 + ff_fine.g * 0.35);
		ice_rough = mix(ice_rough, 0.88, smoothstep(0.54, 0.84, porosity_air));
		ice_rough = mix(ice_rough, 0.020, melt_zone * 0.92);
		ROUGHNESS = mix(base_rough, ice_rough, ice_coverage);

		float water_spec = mix(0.68, 0.82, wave_act_gate);
		float ice_spec = mix(0.60, 0.16, smoothstep(0.54, 0.84, porosity_air) * (1.0 - melt_zone));
		SPECULAR = mix(0.24, mix(water_spec, ice_spec, ice_coverage), max(has_liquid, ice_coverage));
		SPECULAR = mix(SPECULAR, 0.88, melt_zone * ice_coverage);

		float water_cc = 0.48 * open_water_mask * (1.0 - ice_coverage);
		float ice_cc = ice_coverage * (1.0 - smoothstep(0.54, 0.84, porosity_air) * (1.0 - melt_zone)) * mix(0.88, 0.98, melt_zone);
		CLEARCOAT = clamp(max(water_cc, ice_cc), 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = mix(0.055, 0.020, max(melt_zone, open_water_mask * 0.5));
		METALLIC = 0.0;
	}
}
