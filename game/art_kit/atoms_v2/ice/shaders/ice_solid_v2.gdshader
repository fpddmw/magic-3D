shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// GS1 Ice v2: Continuous Solid Crystal Accretion, Eruption & True Cleavage Shader (A01.a, A01.b, B01, C01, C10, D08)
// Zero chunk visibility toggling! Zero fake vertex-squashing fracture!
// Object-space dominant-plane crystal projection -> ZERO UV stretching on steep monoliths or runtime cleaved caps,
// and ZERO ARRAY_TANGENT overhead during sub-millisecond runtime mesh cleavage!

uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D facet_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;

uniform bool is_fracture_slot = false;
uniform int growth_mode = 0; // 0 = Realized/Cleaved Stump/Shard, 1 = A01.b Live Eruption, 2 = A01.a Live Lance Accretion
uniform int debug_view_mode = 0; // 0 = Lit Stylized, 1 = Pure Clay White Model

// Continuous physical readouts
uniform float realized_path_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float height_envelope_cap : hint_range(0.0, 1.0) = 1.0;
uniform float accretion_envelope : hint_range(0.0, 1.0) = 1.0;
uniform float custody_sheen : hint_range(0.0, 1.0) = 0.0;
uniform float load_stress_ratio : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying float v_local_thickness;

void vertex() {
	vec4 vc = COLOR; // R=bevel arris wear, G=path/axial [0..1], B=height/radial [0..1], A=physical thickness norm
	float thick_est = clamp(vc.a, 0.04, 1.0);

	if (growth_mode == 1) {
		float s_prog = vc.g;
		float h_norm = vc.b;

		float front_env = clamp((realized_path_ratio * 1.18 - s_prog) / 0.24, 0.0, 1.0);
		float erupt = front_env * front_env * (3.0 - 2.0 * front_env) * height_envelope_cap;

		float target_y = mix(-0.18, VERTEX.y, erupt);
		float girth = mix(0.12, 1.0, clamp(erupt * 1.25, 0.0, 1.0));
		float thrust_z = (1.0 - erupt) * 0.28 * h_norm;

		VERTEX.x *= girth;
		VERTEX.y = target_y;
		VERTEX.z += thrust_z;

		thick_est = clamp(erupt * (1.15 - 0.45 * h_norm), 0.05, 1.0);
	} else if (growth_mode == 2) {
		float radial = vc.b;

		float len_env = clamp(accretion_envelope * 1.45, 0.08, 1.0);
		float rad_env = mix(0.14, 1.0, pow(clamp(accretion_envelope, 0.0, 1.0), 0.82));
		float barb_emerge = mix(0.22, 1.0, smoothstep(0.10, 0.88, accretion_envelope));
		float xy_scale = mix(rad_env, rad_env * barb_emerge, radial);

		VERTEX.x *= xy_scale;
		VERTEX.y *= xy_scale;
		VERTEX.z *= len_env;
		thick_est = clamp(accretion_envelope * (1.1 - 0.4 * radial), 0.08, 1.0);
	}

	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
	v_local_thickness = thick_est;
}

void fragment() {
	if (debug_view_mode == 1) {
		ALBEDO = vec3(0.58, 0.60, 0.62);
		ROUGHNESS = 0.58;
		SPECULAR = 0.24;
		METALLIC = 0.0;
	} else {
		float bevel_wear = COLOR.r;

		// Distortion-free 3D solid crystal coordinate projection (zero vertical UV striping!)
		vec3 an = abs(v_local_nrm);
		vec2 tri_uv;
		if (an.x >= an.y && an.x >= an.z) {
			tri_uv = v_local_pos.zy;
		} else if (an.y >= an.x && an.y >= an.z) {
			tri_uv = v_local_pos.xz;
		} else {
			tri_uv = v_local_pos.xy;
		}
		vec2 uv_main = tri_uv * (is_fracture_slot ? 1.42 : 0.86);
		vec3 ff = texture(frost_fissure_tex, uv_main).rgb;

		float ndv = clamp(dot(NORMAL, VIEW), 0.06, 1.0);
		vec2 view_parallax = VIEW.xy * (0.065 * v_local_thickness / max(ndv, 0.28));
		float deep_crack = texture(frost_fissure_tex, uv_main * 1.48 - view_parallax).b;
		float mid_dendrite = texture(frost_fissure_tex, uv_main * 2.20 - view_parallax * 0.42).g;

		// True linear RGB Beer-Lambert crystal palette:
		//   #0c2d38 (deep abyssal core) -> vec3(0.004, 0.026, 0.040)
		//   #1b5868 (deep sea-cyan body) -> vec3(0.012, 0.098, 0.142)
		//   #4f9eae (refracted internal vein) -> vec3(0.082, 0.340, 0.425)
		//   #d2fafd (crisp frost bevel / fresh sunlit cleavage) -> vec3(0.644, 0.956, 0.985)
		vec3 core_abyss = vec3(0.004, 0.026, 0.040);
		vec3 sea_cyan = vec3(0.012, 0.098, 0.142);
		vec3 vein_cyan = vec3(0.082, 0.340, 0.425);
		vec3 crisp_frost = vec3(0.644, 0.956, 0.985);

		float thin_sheet = 1.0 - smoothstep(0.06, 0.26, v_local_thickness);
		float thick_body = smoothstep(0.18, 0.78, v_local_thickness);

		vec3 base_col = mix(core_abyss, sea_cyan, thick_body * 0.88 + 0.12 * ff.r);

		// Tight parallax internal crystal veins
		float dc = clamp(deep_crack, 0.0, 1.0);
		float sharp_vein = (dc * dc * dc) * smoothstep(0.14, 0.65, v_local_thickness);
		base_col = mix(base_col, vein_cyan, sharp_vein * 0.62);

		// Narrow razor-focused 1-seg bevel arris line (#d2fafd ONLY on chamfer ridges!)
		float am_raw = smoothstep(0.56, 0.95, bevel_wear);
		float arris_mask = am_raw * am_raw;
		float arris_strength = mix(0.30, 0.88, smoothstep(0.05, 0.38, v_local_thickness));

		vec3 key_world = normalize(vec3(-0.42, 0.76, 0.49));
		vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float key_catch = clamp(dot(world_n, key_world) * 0.62 + 0.38, 0.12, 1.0);
		float f1 = 1.0 - ndv;
		float fresnel = (f1 * f1) * (f1 * f1);

		if (!is_fracture_slot) {
			// Surface 0: Glossy dark sea-teal crystal planes + razor-sharp #d2fafd chamfer ridges!
			base_col = mix(base_col, crisp_frost, arris_mask * arris_strength * (0.45 + 0.55 * key_catch));
			base_col = mix(base_col, vein_cyan, fresnel * 0.40 * (1.0 - 0.55 * thin_sheet));
		} else {
			// Surface 1: Freshly cleaved inner crystal face (D08 crater / C10 shard cut / snapped floe cliff)!
			float hackle = smoothstep(0.22, 0.84, mid_dendrite * 0.60 + ff.r * 0.52);
			float rim_snap = smoothstep(0.46, 0.94, bevel_wear);
			vec3 frac_recess = mix(vec3(0.014, 0.105, 0.152), vec3(0.088, 0.345, 0.425), thick_body);
			vec3 frac_step = mix(vec3(0.215, 0.575, 0.660), crisp_frost, 0.38 + 0.62 * key_catch);
			base_col = mix(frac_recess, frac_step, clamp(hackle * 0.66 + rim_snap * 0.62, 0.16, 1.0));
			base_col = mix(base_col, vec3(0.065, 0.255, 0.320), thin_sheet * 0.58);
		}

		float stress = load_stress_ratio * smoothstep(0.38, 0.88, deep_crack + bevel_wear * 0.35);
		base_col = mix(base_col, crisp_frost, stress * 0.58);

		ALBEDO = base_col;

		// Strictly edge-and-key gated luminescence (ZERO uniform milky shadow wash!)
		float edge_glow = (arris_mask * (0.26 + 0.34 * custody_sheen) + fresnel * (0.15 + 0.36 * custody_sheen)) * key_catch;
		float frac_glow = is_fracture_slot ? (0.13 * key_catch * smoothstep(0.10, 0.55, v_local_thickness)) : 0.0;
		EMISSION = vec3(0.08, 0.38, 0.48) * (edge_glow + frac_glow + stress * 0.35);

		// Tangent-free micro-facet crystal normal perturbation!
		vec3 n_sample = texture(facet_normal_tex, uv_main * (is_fracture_slot ? 1.65 : 1.0)).rgb * 2.0 - 1.0;
		float n_strength = is_fracture_slot ? 0.32 : 0.14;
		NORMAL = normalize(NORMAL + vec3(n_sample.x, n_sample.y, 0.0) * n_strength);

		ROUGHNESS = is_fracture_slot
			? mix(0.22, 0.44, mid_dendrite)
			: mix(0.07, 0.19, arris_mask * 0.65 + ff.g * 0.35);
		SPECULAR = is_fracture_slot ? 0.56 : 0.66;
		CLEARCOAT = is_fracture_slot ? 0.22 : 0.78;
		CLEARCOAT_ROUGHNESS = 0.08;
		METALLIC = 0.0;
	}
}
