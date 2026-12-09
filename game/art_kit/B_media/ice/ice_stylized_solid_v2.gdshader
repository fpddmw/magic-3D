shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx;

#include "res://art_kit/B_media/ice/ice_phase_front_v2.gdshaderinc"


// GS1-GS4 v2.6 B01 Stylized Dark-Fantasy Chiaroscuro Solid Ice / Scattered-Crumb Rime / Wet Melt / Snow / Cleavage
// Hard Contract:
//   - STRICTLY NO ALPHA (opaque-order depth write + screen refraction via refracted background EMISSION)
//   - LIGHTS-OFF == 0.000 LAW: EMISSION only outputs depth-guarded refracted screen_tex; all ice body color,
//     inner crack scatter, arris knife-edge glint, crystallization front rim, backlight, slush & snow respond to real scene lighting!
//   - WATERTIGHT VERTEX DISPLACEMENT: snow_puff & rime_coat_weight use strictly continuous position-derived UVs
//     and welded CUSTOM1 (or continuous radial fallback) — NEVER discontinuous per-facet vertex color or flat NORMAL!
//   - ZERO snowflakes/dendrites, ZERO polka-dot rime, ZERO wiggly worm cracks, ZERO periodic stripes, ZERO TIME trickle!

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform sampler2D kit_normal_tex : hint_normal, repeat_disable, filter_linear_mipmap;
uniform sampler2D kit_masks_tex : repeat_disable, filter_linear_mipmap; // R=Thickness, G=ConvexCurvature, B=CavityAO, A=MicroRoughness
uniform sampler2D interior_cracks_tex : repeat_enable, filter_linear_mipmap; // R=Bubbles (G/B replaced by frost_scatter_tex)
uniform sampler2D snow_rime_grain_tex : repeat_enable, filter_linear_mipmap; // GB=CrystalMicroNrm, A=PorosityTuft
uniform sampler2D cleavage_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_scatter_tex : repeat_enable, filter_linear_mipmap; // R=ScatteredCrumbs, G=AngularCracks, B=CrystalPlanes, A=WindDrift

// Core state & slot controls
uniform bool has_baked_kit_uv = true;
uniform bool is_cleavage_slot = false;
uniform float instance_thickness_scale : hint_range(0.1, 2.5) = 1.0;
uniform float porosity_air : hint_range(0.0, 1.0) = 0.05;
uniform float load_stress_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float slump_progress : hint_range(0.0, 1.0) = 0.0;
uniform float sigma_mass : hint_range(0.0, 1.0) = 0.55;
uniform float sigma_flux : hint_range(0.0, 1.0) = 0.65;
uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;
uniform int debug_view_mode = 0; // 0 = Stylized Lit, 1 = Pure Clay White

// Dark-fantasy painterly chiaroscuro palette (aligned to Chapel cold slate masonry & AgX!)
uniform vec3 deep_core_color : source_color = vec3(0.004, 0.042, 0.072);
uniform vec3 albedo_lit_tint : source_color = vec3(0.022, 0.205, 0.265);
uniform vec3 deep_core_scatter_color : source_color = vec3(0.008, 0.115, 0.165);
uniform vec3 thin_backlight_color : source_color = vec3(0.660, 0.940, 1.000);
uniform vec3 inner_crack_color : source_color = vec3(0.460, 0.910, 0.985);
uniform vec3 arris_frost_color : source_color = vec3(0.780, 0.955, 1.000);
uniform vec3 hoarfrost_color : source_color = vec3(0.740, 0.865, 0.935);
uniform vec3 snow_albedo_color : source_color = vec3(0.755, 0.835, 0.905);
uniform vec3 cleavage_albedo_tint : source_color = vec3(0.165, 0.420, 0.510);

uniform vec3 absorption_sigma = vec3(5.60, 1.15, 0.72);
uniform float refraction_strength : hint_range(0.0, 1.0) = 0.68;
uniform float refraction_fade_curve : hint_range(0.1, 2.0) = 1.05;
uniform float screen_refract_uv_scale : hint_range(0.0, 0.08) = 0.028;
uniform float max_blur_mip : hint_range(0.0, 4.0) = 2.6;
uniform float backlight_power : hint_range(0.5, 5.0) = 2.05;
uniform float backlight_strength : hint_range(0.0, 2.5) = 1.55;

uniform float crack_uv_scale : hint_range(0.2, 4.0) = 0.62;
uniform float crack_intensity : hint_range(0.0, 2.0) = 1.25;
uniform float arris_threshold : hint_range(0.05, 0.85) = 0.38;
uniform float arris_breakup_scale : hint_range(0.3, 4.0) = 1.35;
uniform float arris_strength : hint_range(0.0, 1.5) = 0.95;

uniform float normal_map_depth : hint_range(0.0, 2.0) = 1.05;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.86;
uniform float base_roughness : hint_range(0.02, 0.6) = 0.062;
uniform float clearcoat_strength : hint_range(0.0, 1.0) = 0.95;
uniform float clearcoat_roughness : hint_range(0.02, 0.4) = 0.05;
uniform float cleavage_roughness : hint_range(0.3, 0.95) = 0.76;
uniform float cleavage_normal_tile : hint_range(0.3, 4.0) = 1.55;

// C21 4-Layer Physical Melting Controls (driven strictly by WorldLaw readouts & CPU-integrated melt_rivulet_phase)
uniform float melt_progress : hint_range(0.0, 1.0) = 0.0;
uniform float melt_rate : hint_range(0.0, 2.0) = 0.0;
uniform float melt_rivulet_phase = 0.0;
uniform vec3 heat_dir_local = vec3(0.0, 1.0, 0.0);
uniform float puddle_floor_y_world = 0.0;
uniform vec3 slush_albedo_color : source_color = vec3(0.042, 0.120, 0.162);
uniform float rime_coat_weight : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rime_wind_dir_world = vec3(1.0, 0.0, 0.0);

varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying vec3 v_world_nrm;
varying vec3 v_world_pos;
varying vec3 v_obj_cam_pos;
varying vec4 v_col;
varying vec2 v_uv2;
varying float v_round_t;
varying float v_melt_prio;
varying float v_wet_film;
varying float v_edge_glint;
varying float v_rime_matte;

void vertex() {
	v_col = COLOR;
	v_uv2 = UV2;
	vec3 pos = VERTEX;
	vec3 nrm = NORMAL;
	// Strictly continuous fallback for melt_prio on welded vertices
	v_melt_prio = (dot(CUSTOM0.xyz, CUSTOM0.xyz) > 1e-6) ? CUSTOM0.w : clamp(smoothstep(-0.2, 1.2, pos.y) * 0.55 + 0.35, 0.05, 1.0);

	// 1. C20 3D Crystallization Burst along the advancing wavefront (watertight via welded CUSTOM0!)
	if (phase_front_enabled) {
		vec3 wp_raw = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
		float raw_u = eval_phase_front_raw(wp_raw);
		float burst = eval_ice_burst_factor(raw_u);
		pos += CUSTOM0.xyz * mix(0.42, -0.025, burst);
	}

	// 2. Welded CUSTOM0/1 for snow slumping & thermal rounding — strictly continuous position UVs (ZERO seam tear!)
	float melt_clamped = clamp(melt_progress, 0.0, 1.0);
	float round_t = smoothstep(0.06, 0.88, clamp(melt_clamped * (0.78 + 0.44 * v_melt_prio), 0.0, 1.0));
	v_round_t = round_t;
	float snow_puff = smoothstep(0.45, 0.78, clamp(porosity_air, 0.0, 1.0));
	float round_morph = max(round_t, 0.22 * snow_puff);
	if (round_morph > 0.001) {
		pos += CUSTOM0.xyz * round_morph;
		if (dot(CUSTOM1.xyz, CUSTOM1.xyz) > 0.01) {
			vec3 n_weld = normalize(CUSTOM1.xyz);
			nrm = normalize(mix(nrm, n_weld, smoothstep(0.05, 0.76, round_morph)));
		}
	}
	if (snow_puff > 0.001) {
		vec3 radial_dir = normalize(vec3(pos.x, max(pos.y * 0.15, 0.0), pos.z) + vec3(1e-5));
		vec3 n_smooth = (dot(CUSTOM1.xyz, CUSTOM1.xyz) > 0.01) ? normalize(CUSTOM1.xyz) : radial_dir;
		// Strictly continuous position-only UV guarantees identical displacement on split hard-edge vertices!
		vec2 puff_uv = pos.xz * 1.35 + vec2(pos.y * 0.82, pos.x * 0.30 - pos.z * 0.26);
		float drift_tuft = textureLod(frost_scatter_tex, puff_uv * 0.55, 0.4).a;
		float grain_tuft = textureLod(snow_rime_grain_tex, puff_uv, 0.5).a;
		float tuft = drift_tuft * 0.65 + grain_tuft * 0.35;
		pos += n_smooth * ((0.015 + 0.044 * tuft) * snow_puff);
		float slump_t = clamp(slump_progress, 0.0, 1.0);
		if (slump_t > 0.001) {
			vec2 rad_xz = vec2(pos.x, pos.z);
			float r_l = length(rad_xz);
			if (r_l > 1e-4) {
				vec2 rad_dir = rad_xz / r_l;
				float skirt = smoothstep(0.35, -0.35, pos.y);
				float lobe = 0.75 + 0.55 * tuft;
				pos.xz += rad_dir * (0.14 * slump_t * skirt * lobe * snow_puff);
			}
		}
		float snow_slump = snow_puff * smoothstep(0.04, 0.72, melt_clamped);
		if (snow_slump > 0.001 && pos.y > 0.0) {
			pos.y *= mix(1.0, 0.36, snow_slump);
		}
	}

	// 3. Watertight 3D Windward Rime Shell Displacement (position-only continuous UVs & radial fallback!)
	if (rime_coat_weight > 0.005 && !is_cleavage_slot) {
		vec3 w_dir_v = normalize(rime_wind_dir_world + vec3(1e-4, 0.0, 0.0));
		vec3 radial_v = normalize(vec3(pos.x, max(pos.y * 0.15, 0.0), pos.z) + vec3(1e-5));
		vec3 n_weld_v = (dot(CUSTOM1.xyz, CUSTOM1.xyz) > 0.01) ? normalize(CUSTOM1.xyz) : radial_v;
		vec3 w_nrm_v = normalize((MODEL_MATRIX * vec4(n_weld_v, 0.0)).xyz);
		float windward_v = clamp(dot(w_nrm_v, -w_dir_v) * 0.92 + 0.18, 0.0, 1.0);
		vec2 rime_uv_v = vec2(pos.y * 1.45 + pos.x * 1.05, pos.z * 1.35 - pos.x * 0.30);
		float rime_drift = textureLod(frost_scatter_tex, rime_uv_v, 0.2).a;
		float tip_bias = mix(0.42, 1.12, smoothstep(0.0, 1.15, pos.y));
		float shell_m = rime_coat_weight * windward_v * tip_bias * (0.008 + 0.036 * pow(rime_drift, 0.90));
		pos += n_weld_v * shell_m;
		nrm = normalize(mix(nrm, n_weld_v, 0.38 * rime_coat_weight * windward_v));
	}

	VERTEX = pos;
	NORMAL = nrm;
	v_local_pos = pos;
	v_local_nrm = nrm;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(nrm, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 cam_world = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_obj_cam_pos = (inverse(MODEL_MATRIX) * vec4(cam_world, 1.0)).xyz;
}

void fragment() {
	if (debug_view_mode == 1) {
		ALBEDO = vec3(0.56, 0.59, 0.62);
		ROUGHNESS = 0.60;
		SPECULAR = 0.20;
		METALLIC = 0.0;
		CLEARCOAT = 0.0;
		EMISSION = vec3(0.0);
		v_edge_glint = 0.0;
		v_rime_matte = 0.0;
		v_wet_film = 0.0;
	} else {
		// 0. C20 3D Opaque Jagged Wavefront & committed freeze-fraction frost tint
		float front_rime = 0.0;
		if (phase_front_enabled) {
			float f_coord = eval_phase_front_coord(v_world_pos, v_world_nrm, interior_cracks_tex);
			if (f_coord > phase_front_progress) {
				discard;
			}
			front_rime = eval_ice_front_rime(f_coord);
		} else if (freeze_front_progress < 0.995) {
			front_rime = (1.0 - smoothstep(0.35, 1.0, freeze_front_progress)) * 0.35;
		}

		// 1. Surface Masks: Auto-detect baked kit UV1 atlas (no UV2, UV in [0,1]) vs sculpted/cleaved meshes (UV2 present)
		bool has_uv2 = (dot(v_uv2, v_uv2) > 1e-6);
		bool uv_in_atlas = (UV.x >= 0.002 && UV.x <= 0.998 && UV.y >= 0.002 && UV.y <= 0.998);
		bool use_baked_atlas = has_baked_kit_uv && !has_uv2 && uv_in_atlas;

		vec4 masks;
		bool local_cleave_face = is_cleavage_slot;
		if (use_baked_atlas) {
			masks = texture(kit_masks_tex, UV);
		} else if (has_baked_kit_uv) {
			// Non-atlas intact carrier (e.g. A01a lance, A01b ground crest, procedural solids): COLOR.r = arris/tip wear!
			float edge_proxy = smoothstep(0.60, 0.94, v_col.r);
			float thick_proxy = clamp(mix(0.90, 0.16, smoothstep(0.12, 0.90, edge_proxy)), 0.10, 0.96);
			float cav_proxy = clamp(mix(0.50, 0.98, 1.0 - thick_proxy * 0.42 + edge_proxy * 0.24), 0.32, 1.0);
			masks = vec4(thick_proxy, edge_proxy, cav_proxy, 0.14);
		} else {
			// Cleaved/shattered fracture carrier (C10, D06, D08): COLOR.r = edge/tip wear, COLOR.g > 0.96 = Slot-1 cleavage, COLOR.a = thickness
			float edge_proxy = smoothstep(0.60, 0.94, v_col.r);
			float thick_attr = clamp(v_col.a, 0.08, 1.0);
			float thick_proxy = clamp(mix(0.88, 0.16, smoothstep(0.14, 0.90, edge_proxy)) * mix(0.65, 1.05, thick_attr), 0.10, 0.96);
			float cav_proxy = clamp(mix(0.50, 0.98, 1.0 - thick_proxy * 0.42 + edge_proxy * 0.24), 0.32, 1.0);
			masks = vec4(thick_proxy, edge_proxy, cav_proxy, 0.14);
			if (v_col.g > 0.96) {
				local_cleave_face = true;
			}
		}

		float melt_p = clamp(melt_progress, 0.0, 1.0);
		vec3 heat_dir_u = (dot(heat_dir_local, heat_dir_local) > 1e-4) ? normalize(heat_dir_local) : vec3(0.0, 1.0, 0.0);
		float heat_face = clamp(dot(normalize(v_local_nrm), heat_dir_u) * 0.5 + 0.5, 0.0, 1.0);
		float local_melt = clamp(melt_p * mix(0.84, 1.32, heat_face * 0.55 + v_melt_prio * 0.45), 0.0, 1.0);
		// Retain a dense dark icy core during melt so melting ice stays glossy-wet obsidian, NOT hollow plastic!
		float thin_rem = mix(1.0, 0.52, smoothstep(0.14, 0.92, melt_p));
		float t_eff = (local_cleave_face ? 0.68 : clamp(masks.r * instance_thickness_scale, 0.0, 1.0)) * thin_rem;
		float porosity = clamp(porosity_air, 0.0, 1.0);
		float hoarfrost_w = smoothstep(0.14, 0.44, porosity) * (1.0 - smoothstep(0.54, 0.78, porosity));
		float snow_w = smoothstep(0.56, 0.80, porosity);

		// 2. Non-Periodic Triplanar + Facet-Hash Coordinates (zero snowflakes, zero polka dots!)
		vec3 an = abs(normalize(v_local_nrm));
		vec2 tri_uv;
		if (an.x >= an.y && an.x >= an.z) {
			tri_uv = v_local_pos.zy * vec2(1.0, 0.78);
		} else if (an.y >= an.x && an.y >= an.z) {
			tri_uv = v_local_pos.xz;
		} else {
			tri_uv = v_local_pos.xy * vec2(1.0, 0.78);
		}
		vec2 facet_seed = vec2(v_col.b * 0.37, v_col.b * 0.71);
		vec2 crack_uv = tri_uv * crack_uv_scale + facet_seed;
		vec4 grain_p = texture(snow_rime_grain_tex, tri_uv * 1.15 + facet_seed * 0.5);
		vec4 grain_f = texture(snow_rime_grain_tex, tri_uv * 2.85 + facet_seed);
		vec4 scatter_a = texture(frost_scatter_tex, tri_uv * 1.10 + facet_seed * 0.4);
		vec4 scatter_b = texture(frost_scatter_tex, mat2(vec2(0.82, -0.57), vec2(0.57, 0.82)) * (tri_uv * 1.95) + facet_seed);

		float drift_a = scatter_a.a;
		float drift_fine = scatter_b.a;
		// Scattered angular snow crumbs & frost dust (small, natural, zero circular polka spots!)
		float crumb_specks = clamp(smoothstep(0.12, 0.52, max(scatter_a.r, scatter_b.r)), 0.0, 1.0);
		float frost_crumbs = clamp(scatter_a.r * 0.62 + scatter_b.r * 0.58, 0.0, 1.0);
		float slab_var = clamp(scatter_a.b * 0.62 + scatter_b.b * 0.38, 0.0, 1.0);

		// C21 Layer 4: Final ground-height seamless etch dissolve into puddle (zero 1-frame pop!)
		if (melt_p > 0.76) {
			float h_rel = clamp((v_world_pos.y - puddle_floor_y_world) / 0.30, 0.0, 1.0);
			float etch_field = (1.0 - h_rel) * 0.46 + drift_a * 0.34 + v_melt_prio * 0.20;
			float etch_cut = mix(1.06, -0.05, smoothstep(0.76, 0.995, melt_p));
			if (etch_field > etch_cut) {
				discard;
			}
		}

		// C21 Layer 1: Heat-ward stripping of arris_frost & hoarfrost + Layer 2 wet glaze coat!
		float defrost_mask = 1.0 - smoothstep(0.02, 0.30, local_melt);
		float wet_coat = smoothstep(0.05, 0.26, local_melt);
		float slush_t = snow_w * smoothstep(0.05, 0.48, local_melt);

		// Razor cold-silver arris & thin blade ridge mask (chiseled painterly bevel edges!)
		float conv_mask = local_cleave_face ? 0.0 : masks.g;
		float root_fade = use_baked_atlas ? mix(0.24, 1.0, smoothstep(0.04, 0.55, v_col.g)) : mix(0.38, 1.0, conv_mask);
		float arris_breakup = mix(0.76, 1.12, slab_var * 0.72 + frost_crumbs * 0.28);
		float arris_raw = conv_mask * arris_breakup * root_fade;
		float arris_frost = smoothstep(arris_threshold, arris_threshold + 0.34, arris_raw) * (arris_strength * 0.22) * (1.0 - snow_w) * defrost_mask;
		v_edge_glint = clamp(smoothstep(arris_threshold - 0.04, arris_threshold + 0.30, arris_raw) * (1.0 - snow_w) * (1.0 - wet_coat * 0.35), 0.0, 1.0);

		float up_bias = clamp(v_world_nrm.y * 0.55 + 0.35, 0.0, 1.0);
		float ridge_cav = max(conv_mask * 1.15, (1.0 - masks.b) * 0.72);

		// Matte scattered-crumb & powdery frost rime (clings to ridges & windward faces, zero polka-dot blotches!)
		float frost_veil = smoothstep(0.28, 0.82, drift_a * 0.56 + ridge_cav * 0.54 + clamp(v_world_nrm.y, 0.0, 1.0) * 0.24 + crumb_specks * 0.30) * 0.78;
		float rime_cov = (local_cleave_face ? 0.0 : clamp(max(frost_veil, crumb_specks * 0.95), 0.0, 1.0)) * hoarfrost_w * defrost_mask;
		if (rime_coat_weight > 0.01) {
			vec3 w_dir_n = normalize(rime_wind_dir_world + vec3(1e-4, 0.0, 0.0));
			float windward_align = clamp(dot(normalize(v_world_nrm), -w_dir_n) * 0.88 + 0.24, 0.0, 1.0);
			float wind_rime = clamp(smoothstep(0.24, 0.76, drift_a * 0.46 + conv_mask * 0.48 + crumb_specks * 0.62) * windward_align * rime_coat_weight * 1.18, 0.0, 1.0);
			rime_cov = clamp(max(rime_cov, wind_rime) * defrost_mask, 0.0, 1.0);
		}
		v_rime_matte = clamp(rime_cov, 0.0, 1.0);

		// 3. Layer 1: Hard Planar Normal vs Matte Frost Dust vs Sculpted Snow vs Glossy Wet-Melt Rivulets
		vec2 riv_uv = vec2(tri_uv.x * 3.8 + facet_seed.x, v_world_pos.y * 1.35 + melt_rivulet_phase);
		float rv_c = texture(frost_scatter_tex, riv_uv).a;
		float rv_x = texture(frost_scatter_tex, riv_uv + vec2(0.012, 0.0)).a;
		float rv_y = texture(frost_scatter_tex, riv_uv + vec2(0.0, 0.012)).a;
		vec3 trickle_nrm = normalize(vec3((rv_c - rv_x) * 4.2, (rv_c - rv_y) * 2.0, 1.0)) * 0.5 + 0.5;
		float trickle_w = max(clamp(melt_rate, 0.0, 1.0), wet_coat * 0.55) * wet_coat * 0.76;
		v_wet_film = max(wet_coat * (1.0 - snow_w * (1.0 - slush_t)), slush_t * 0.85);

		if (use_baked_atlas) {
			if (local_cleave_face) {
				vec3 clv_nrm = texture(cleavage_normal_tex, UV * cleavage_normal_tile).rgb;
				clv_nrm = mix(clv_nrm, vec3(0.5, 0.5, 1.0), smoothstep(0.10, 0.72, v_round_t) * 0.45);
				NORMAL_MAP = mix(clv_nrm, trickle_nrm, trickle_w);
				NORMAL_MAP_DEPTH = mix(1.12, 0.45, v_round_t * 0.55) + trickle_w * 0.42;
				AO = mix(0.78, 0.94, wet_coat * 0.7);
			} else {
				vec3 snow_grain_ts = normalize(vec3((grain_f.g - 0.5) * 1.65 + (scatter_a.a - 0.5) * 1.25, (grain_f.b - 0.5) * 1.65 + (scatter_b.a - 0.5) * 1.25, 1.0)) * 0.5 + 0.5;
				vec4 grain_rime = texture(snow_rime_grain_tex, tri_uv * 4.2 + facet_seed);
				vec3 rime_grain_ts = normalize(vec3((grain_rime.g - 0.5) * 2.15 + (scatter_a.r - 0.4) * 1.15, (grain_rime.b - 0.5) * 2.15 + (scatter_b.r - 0.4) * 1.15, 1.0)) * 0.5 + 0.5;

				vec3 base_nrm_map = mix(texture(kit_normal_tex, UV).rgb, rime_grain_ts, clamp(rime_cov * 0.92, 0.0, 1.0));
				base_nrm_map = mix(base_nrm_map, snow_grain_ts, snow_w * 0.92 * (1.0 - slush_t * 0.65));
				base_nrm_map = mix(base_nrm_map, vec3(0.5, 0.5, 1.0), smoothstep(0.08, 0.78, v_round_t) * 0.35);
				NORMAL_MAP = mix(base_nrm_map, trickle_nrm, trickle_w);
				NORMAL_MAP_DEPTH = mix(normal_map_depth, 1.12, max(rime_cov * 0.88, snow_w * (1.0 - slush_t))) * (1.0 - v_round_t * 0.35) + trickle_w * 0.55;
				if (snow_w > 0.01) {
					vec3 view_up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
					NORMAL = normalize(mix(NORMAL, normalize(NORMAL * 0.82 + view_up * 0.24), snow_w * 0.26));
				}
				AO = mix(1.0, clamp(masks.b, 0.08, 1.0), mix(ao_strength, 0.42, max(snow_w * 0.7, wet_coat * 0.45)));
			}
		} else {
			// Tangent-free triplanar surface perturbation for A01a/A01b/C10/D06/D08
			vec2 f_uv = tri_uv * (cleavage_normal_tile * (local_cleave_face ? 1.22 : 0.76));
			vec2 clv_xy = texture(cleavage_normal_tex, f_uv).rg * 2.0 - 1.0;
			float pl_c = texture(frost_scatter_tex, f_uv * 0.72).b;
			float pl_x = texture(frost_scatter_tex, f_uv * 0.72 + vec2(0.015, 0.0)).b;
			float pl_y = texture(frost_scatter_tex, f_uv * 0.72 + vec2(0.0, 0.015)).b;
			vec2 plane_xy = vec2(pl_c - pl_x, pl_c - pl_y) * 2.8;
			vec2 snow_xy = vec2((grain_f.g - 0.5) * 1.45 + (scatter_a.a - 0.5) * 0.85, (grain_f.b - 0.5) * 1.45 + (scatter_b.a - 0.5) * 0.85);
			vec2 chisel_xy = clv_xy * (local_cleave_face ? 0.56 : 0.34) + plane_xy * (local_cleave_face ? 0.22 : 0.30);
			vec2 bump_xy = mix(chisel_xy, snow_xy * 0.34, max(rime_cov, snow_w));
			bump_xy *= (1.0 - smoothstep(0.10, 0.75, v_round_t) * 0.55);
			vec3 vn_up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
			vec3 ref_axis = (abs(dot(vn_up, NORMAL)) > 0.95) ? normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz) : vn_up;
			vec3 vn_rt = normalize(cross(ref_axis, NORMAL));
			vec3 vn_fw = normalize(cross(NORMAL, vn_rt));
			NORMAL = normalize(NORMAL + (vn_rt * bump_xy.x + vn_fw * bump_xy.y));
			if (snow_w > 0.01) {
				NORMAL = normalize(mix(NORMAL, normalize(NORMAL * 0.82 + vn_up * 0.24), snow_w * 0.26));
			}
			AO = mix(1.0, clamp(masks.b, 0.16, 1.0), mix(0.76, 0.32, max(snow_w * 0.7, wet_coat * 0.45)));
		}
		AO_LIGHT_AFFECT = mix(0.82, 0.46, snow_w * (1.0 - slush_t));

		// 4. Layer 2: Thickness-Driven Screen Refraction (with Reverse-Z Foreground Guard!)
		// Note: EMISSION ONLY carries refracted screen_tex -> guarantees 0.000 pixel output when scene lights are OFF!
		float frag_dist = -VERTEX.z;
		vec2 refr_offset = vec2(NORMAL.x, -NORMAL.y) * screen_refract_uv_scale * mix(0.40, 1.25, t_eff);
		vec2 refr_uv = clamp(SCREEN_UV + refr_offset, vec2(0.002), vec2(0.998));
		float refr_raw_d = textureLod(depth_tex, refr_uv, 0.0).r;
		vec4 refr_bg = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, refr_raw_d, 1.0);
		refr_bg.xyz /= max(refr_bg.w, 1e-5);
		if (-refr_bg.z < frag_dist - 0.03) {
			refr_uv = SCREEN_UV;
		}
		float blur_mip = mix(0.0, max_blur_mip, smoothstep(0.10, 0.86, t_eff));
		vec3 bg_refr = textureLod(screen_tex, refr_uv, blur_mip).rgb;
		vec3 beer_atten = exp(-absorption_sigma * mix(0.10, 1.55, t_eff));
		float through = refraction_strength * (1.0 - smoothstep(0.16, 0.90, t_eff) * refraction_fade_curve) * (1.0 - snow_w * (1.0 - slush_t * 0.40)) * (1.0 - smoothstep(0.12, 0.60, rime_cov) * 0.96);
		if (local_cleave_face && use_baked_atlas && wet_coat < 0.25) {
			through *= 0.12;
		} else if (local_cleave_face) {
			through *= mix(0.32, 0.72, wet_coat);
		}
		through *= mix(1.0, 1.32, wet_coat);
		EMISSION = bg_refr * beer_atten * through;

		// 5. Layer 3: Dual-Depth Snell Tangent Parallax Broad Crystal Planes + Crisp Angular Brittle Fractures
		vec3 obj_view = normalize(v_obj_cam_pos - v_local_pos);
		vec3 local_n_unit = normalize(v_local_nrm);
		float ndv = clamp(abs(dot(local_n_unit, obj_view)), 0.12, 1.0);
		vec3 p_vec = obj_view - local_n_unit * dot(obj_view, local_n_unit);
		vec2 para_dir;
		if (an.x >= an.y && an.x >= an.z) {
			para_dir = p_vec.zy;
		} else if (an.y >= an.x && an.y >= an.z) {
			para_dir = p_vec.xz;
		} else {
			para_dir = p_vec.xy;
		}
		para_dir /= max(1.31 * ndv, 0.35);

		float thick_crack_gate = smoothstep(0.08, 0.42, t_eff) * (1.0 - snow_w) * (1.0 - rime_cov * 0.88);
		float eff_stress = clamp(max(load_stress_ratio, sigma_impulse * 0.28 * float(local_cleave_face)), 0.0, 1.0);
		float stress_gate = smoothstep(0.18, 0.90, eff_stress);

		vec4 fs_shallow = texture(frost_scatter_tex, crack_uv - para_dir * mix(0.022, 0.082, t_eff));
		vec4 fs_deep = texture(frost_scatter_tex, mat2(vec2(0.82, -0.57), vec2(0.57, 0.82)) * (crack_uv * 0.82) - para_dir * mix(0.062, 0.205, t_eff) + vec2(0.23, 0.47));
		vec4 fs_deep2 = texture(frost_scatter_tex, crack_uv * 0.58 - para_dir * mix(0.115, 0.310, t_eff) + vec2(0.61, 0.13));
		float bubbles = texture(interior_cracks_tex, crack_uv * 1.15 - para_dir * mix(0.030, 0.095, t_eff)).r;

		// High-contrast broad internal crystal slabs (painterly dark/light volumetric facets via Snell parallax!)
		float sh1 = smoothstep(0.26, 0.86, fs_deep.b);
		float sh2 = smoothstep(0.30, 0.88, fs_deep2.b);
		float sheet_val = clamp(sh1 * 0.65 + sh2 * 0.52 - (1.0 - sh1) * (1.0 - sh2) * 0.20, 0.0, 1.0) * thick_crack_gate * crack_intensity;
		float sheet_depth_shadow = clamp(1.0 - (sh1 * 0.58 + sh2 * 0.42), 0.0, 1.0) * thick_crack_gate;

		// Crisp straight/angular internal brittle ice fractures + subtle trapped micro-bubbles
		float ambient_vein = clamp(
			pow(smoothstep(0.28, 0.82, fs_shallow.g), 1.55) * 0.64
			+ pow(smoothstep(0.32, 0.86, fs_deep.g), 1.75) * 0.48
			+ smoothstep(0.48, 0.92, bubbles) * 0.20,
			0.0, 1.0
		) * thick_crack_gate * crack_intensity;

		// High-load brittle stress fracturing (strictly gated by stress_gate!)
		float crack_val = clamp(smoothstep(0.24, 0.78, fs_shallow.g) * 0.82 + bubbles * 0.32, 0.0, 1.0) * thick_crack_gate * crack_intensity * stress_gate;
		float stress_white = smoothstep(0.50, 0.96, eff_stress) * clamp(fs_shallow.g * 1.55 + fs_deep.g * 0.85, 0.0, 1.0);

		// 6. Layer 5: Dark-Fantasy Chiaroscuro Obsidian Ice vs Matte Scattered-Crumb Rime vs Wet Glaze vs Sculpted Snow
		float core_depth = smoothstep(0.06, 0.72, t_eff);
		vec3 crystal_base = mix(albedo_lit_tint, deep_core_color, core_depth);
		// Use internal crystal slabs strictly for subtle dark/deep obsidian depth facets (NEVER cloudy white marble!)
		crystal_base *= mix(0.68, 1.12, sheet_val * 0.75 + (1.0 - sheet_depth_shadow) * 0.25);
		crystal_base += inner_crack_color * (ambient_vein * 0.42 + crack_val * 0.68 + sheet_val * 0.06);
		crystal_base += vec3(0.86, 0.96, 1.0) * (stress_white * 0.65);
		crystal_base = mix(crystal_base, thin_backlight_color * 0.92, clamp(arris_frost, 0.0, 0.34));

		// Matte frost-crumb rime crust (bright silver-blue scattered crumbs over cool frosted slate veil)
		vec3 rime_veil_col = hoarfrost_color * vec3(0.46, 0.62, 0.74);
		vec3 rime_crumb_col = hoarfrost_color * 1.12;
		vec3 rime_col = mix(rime_veil_col, rime_crumb_col, clamp(crumb_specks * 0.78 + drift_a * 0.22 + up_bias * 0.16, 0.0, 1.0));
		vec3 ice_or_rime = mix(crystal_base, rime_col, rime_cov);

		// Sculpted chiaroscuro alpine snow: cool slate-indigo shadow crevices vs moonlit silver-white wind crests!
		float snow_sculpt = clamp(0.08 + 0.56 * drift_a + 0.14 * drift_fine + 0.34 * up_bias - (1.0 - masks.b) * 0.48, 0.0, 1.0);
		vec3 snow_shadow_col = vec3(0.13, 0.24, 0.37);
		vec3 snow_col = mix(snow_shadow_col, snow_albedo_color * 1.04, smoothstep(0.18, 0.86, snow_sculpt));
		vec3 wet_snow_col = mix(snow_col, slush_albedo_color * mix(0.76, 1.24, drift_fine), slush_t);
		vec3 slot0_albedo = mix(ice_or_rime, wet_snow_col, snow_w);

		// Cleavage facet: chiseled frosted aquamarine-slate with crisp beveled step contrast
		vec3 cleave_tint = use_baked_atlas ? vec3(0.320, 0.565, 0.650) : cleavage_albedo_tint;
		vec3 dry_slot1 = mix(cleave_tint * 0.62, cleave_tint * 1.18, clamp(v_col.r * 0.75 + slab_var * 0.25, 0.0, 1.0));
		dry_slot1 += inner_crack_color * (ambient_vein * 0.28 + arris_frost * 0.45);
		vec3 melted_slot1 = mix(dry_slot1, crystal_base * 0.88, smoothstep(0.08, 0.42, local_melt));
		vec3 slot1_albedo = mix(mix(melted_slot1, rime_col, rime_cov * 0.82), wet_snow_col, snow_w);

		vec3 body_albedo = local_cleave_face ? slot1_albedo : slot0_albedo;
		body_albedo *= mix(1.0, 0.44, wet_coat * (1.0 - snow_w));
		float front_edge_mask = clamp(conv_mask * 1.25 + crack_val * 0.90 + frost_crumbs * 0.25, 0.0, 1.0);
		body_albedo = mix(body_albedo, arris_frost_color, clamp(front_rime * front_edge_mask * 0.62, 0.0, 0.65));
		ALBEDO = body_albedo;

		// Backlight & Thick-Core Volumetric Transmission (lights-off strictly 0.000!)
		float thin_back = pow(clamp(1.0 - t_eff, 0.0, 1.0), backlight_power);
		float blade_back = clamp(thin_back + conv_mask * 0.42 * (1.0 - core_depth * 0.45), 0.0, 1.28);
		float thick_core_back = mix(0.24, 0.72, smoothstep(0.18, 0.88, t_eff)) * (1.0 - snow_w * (0.92 - 0.50 * slush_t)) * (1.0 - rime_cov * 0.65);
		vec3 sheet_back = inner_crack_color * ((sheet_val * 0.16 + ambient_vein * 0.58) * (1.0 - snow_w) * (1.0 - rime_cov * 0.55));
		BACKLIGHT = local_cleave_face
			? mix(deep_core_scatter_color * 0.75 * (1.0 - snow_w * 0.75) + thin_backlight_color * (conv_mask * 0.38 * (1.0 - snow_w)), deep_core_scatter_color * 0.95, wet_coat)
			: (thin_backlight_color * (blade_back * backlight_strength * (1.0 - snow_w * (0.90 - 0.42 * slush_t)) * (1.0 - rime_cov * 0.62))
				+ deep_core_scatter_color * thick_core_back
				+ sheet_back
				+ thin_backlight_color * (front_rime * 0.52));

		float rough_crystal = clamp(base_roughness + masks.a * 0.16 + arris_frost * 0.12, 0.035, 0.62);
		float rough_slot0 = mix(mix(rough_crystal, 0.89, rime_cov), mix(0.96, 0.055, slush_t), snow_w);
		rough_slot0 = mix(rough_slot0, 0.018, wet_coat * (1.0 - snow_w * (1.0 - slush_t)));
		ROUGHNESS = local_cleave_face ? mix(cleavage_roughness, 0.020, wet_coat) : mix(rough_slot0, 0.52, front_rime * 0.6);

		SPECULAR = local_cleave_face ? mix(0.26, 0.86, wet_coat) : mix(mix(0.56, 0.10, rime_cov), mix(0.03, 0.70, slush_t), snow_w);
		SPECULAR = mix(SPECULAR, 0.92, wet_coat * 0.90);
		METALLIC = 0.0;
		float clear_base = local_cleave_face ? 0.0 : clearcoat_strength * (1.0 - smoothstep(0.10, 0.52, rime_cov)) * (1.0 - snow_w);
		CLEARCOAT = clamp(mix(clear_base, 1.00, max(wet_coat, slush_t * 0.88)) * (1.0 - front_rime * 0.55), 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = mix(clearcoat_roughness, 0.016, wet_coat);
	}
}

void light() {
	if (debug_view_mode == 1) {
		DIFFUSE_LIGHT += max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0) * ATTENUATION * (LIGHT_COLOR / PI);
	} else {
		vec3 N = normalize(NORMAL);
		vec3 L = normalize(LIGHT);
		vec3 V = normalize(VIEW);
		vec3 H = normalize(L + V);

		float ndl_raw = dot(N, L);
		float ndl = max(ndl_raw, 0.0);
		float slush_soft = smoothstep(0.08, 0.62, clamp(melt_progress, 0.0, 1.0));
		float snow_soft = smoothstep(0.56, 0.80, clamp(porosity_air, 0.0, 1.0)) * (1.0 - slush_soft * 0.65);

		float ice_ndl = pow(ndl, 1.12);
		float snow_ndl = max(ndl_raw * 0.62 + 0.38, 0.0) * mix(0.32, 1.0, smoothstep(-0.35, 0.45, ndl_raw));
		float diff_term = mix(ice_ndl, snow_ndl, snow_soft * 0.52);
		DIFFUSE_LIGHT += diff_term * ATTENUATION * (LIGHT_COLOR / PI);

		float fwd_view = pow(clamp(dot(-L, V) * 0.5 + 0.5, 0.0, 1.0), 1.45);
		float back_only = pow(max(dot(-N, L), 0.0), 1.25) * mix(0.45, 1.0, fwd_view);
		float shadow_wrap = smoothstep(0.24, -0.40, ndl_raw) * mix(0.42, 1.0, fwd_view);
		float scatter_dir = max(back_only, shadow_wrap * 0.56);
		float core_atten = (LIGHT_IS_DIRECTIONAL && ndl_raw < 0.0) ? mix(0.48, 1.0, ATTENUATION) : ATTENUATION;
		SPECULAR_LIGHT += BACKLIGHT * scatter_dir * core_atten * (LIGHT_COLOR / PI);

		float spec_gate = clamp(SPECULAR_AMOUNT * 2.0, 0.0, 1.0);
		float r = clamp(ROUGHNESS, 0.035, 0.98);
		float a = r * r;
		float a2 = a * a;
		float ndh = max(dot(N, H), 0.0);
		float denom = ndh * ndh * (a2 - 1.0) + 1.0;
		float d_ggx = a2 / max(PI * denom * denom, 1e-4);
		float fresnel = mix(0.045 * SPECULAR_AMOUNT * 2.0, 1.0, pow(1.0 - max(dot(H, V), 0.0), 5.0));
		float ndv_l = max(dot(N, V), 1e-4);
		float vis = 0.25 / max(mix(ndv_l, 1.0, 0.5) * mix(max(ndl, 1e-4), 1.0, 0.5), 1e-4);
		float matte_suppress = (1.0 - snow_soft * 0.92) * (1.0 - v_rime_matte * 0.78);
		SPECULAR_LIGHT += clamp(d_ggx * fresnel * vis, 0.0, 12.0) * ndl * ATTENUATION * (LIGHT_COLOR / PI) * matte_suppress * spec_gate;

		float rim_fres = pow(1.0 - ndv_l, 3.2);
		float lit_rim_gate = smoothstep(-0.22, 0.55, ndl_raw) * (1.0 - snow_soft) * (1.0 - v_rime_matte * 0.65);
		float knife_glint = (v_edge_glint * 0.58 + rim_fres * 0.34 + v_edge_glint * rim_fres * 0.78) * lit_rim_gate;
		SPECULAR_LIGHT += thin_backlight_color * knife_glint * 0.42 * ATTENUATION * (LIGHT_COLOR / PI) * spec_gate;

		float cc_weight = (1.0 - smoothstep(0.20, 0.65, r)) * (1.0 - snow_soft) * (1.0 - v_rime_matte * 0.85) * (is_cleavage_slot ? clamp(melt_progress * 2.8, 0.0, 1.0) * mix(clearcoat_strength, 1.45, v_wet_film) : mix(clearcoat_strength, 1.45, v_wet_film));
		if (cc_weight > 0.01) {
			float cc_r = mix(max(clearcoat_roughness, 0.028), 0.018, v_wet_film);
			float cc_a2 = (cc_r * cc_r) * (cc_r * cc_r);
			float cc_denom = ndh * ndh * (cc_a2 - 1.0) + 1.0;
			float cc_d = cc_a2 / max(PI * cc_denom * cc_denom, 1e-4);
			float cc_f = mix(0.05, 1.0, pow(1.0 - max(dot(H, V), 0.0), 5.0)) * cc_weight;
			SPECULAR_LIGHT += clamp(cc_d * cc_f * 0.52, 0.0, 14.0) * ndl * ATTENUATION * (LIGHT_COLOR / PI) * spec_gate;
		}
		if (v_wet_film > 0.02) {
			float wet_r = 0.095;
			float wet_a2 = (wet_r * wet_r) * (wet_r * wet_r);
			float wet_den = ndh * ndh * (wet_a2 - 1.0) + 1.0;
			float wet_d = wet_a2 / max(PI * wet_den * wet_den, 1e-4);
			float wet_fres = pow(1.0 - ndv_l, 3.2);
			SPECULAR_LIGHT += clamp(wet_d * 0.48, 0.0, 12.0) * ndl * v_wet_film * ATTENUATION * (LIGHT_COLOR / PI) * spec_gate;
			SPECULAR_LIGHT += vec3(0.72, 0.95, 1.0) * wet_fres * max(ndl_raw * 0.55 + 0.45, 0.0) * v_wet_film * 0.78 * ATTENUATION * (LIGHT_COLOR / PI) * spec_gate;
		}
	}
}
