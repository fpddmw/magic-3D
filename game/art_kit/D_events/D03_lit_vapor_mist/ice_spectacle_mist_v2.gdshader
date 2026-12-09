shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// GS1-GS4 v2.5 Volumetric Lit Mie-Scattering Mist/Vapor & Non-Emissive B06 Dry Cyclone Ribbon Shader:
//   - STRICTLY NO `unshaded` white fog clouds! Responds to real directional moonlight (bright crown, cool shadowed underbelly).
//   - Active vapor/mist + refracting wind swirls maintain 0.000000 pixel output when scene lights are OFF.
//   - fx_mode:
//       0 = D09 Mantaflow Sinking Mist
//       1 = D08 High-HDR Refract Flash (non-emissive screen refraction when unlit)
//       2 = D06 Blizzard / Aerial Snowfall Flake
//       3 = Volumetric Lit Boiling Vapor Cloud (Beer-Lambert extinction_alpha)
//       4 = B06+E13 Dry Air Cyclone Refracting Streamline Ribbon (ZERO white fog!)

uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D mist_atlas : repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// Locked 5-uniform contract
uniform float sigma_mass : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_flux : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float porosity_air : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_front_progress : hint_range(0.0, 1.0) = 1.0;

uniform int fx_mode = 0;
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float extinction_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float mie_forward_g : hint_range(0.0, 0.90) = 0.62;
uniform vec3 lit_scatter_tint : source_color = vec3(0.95, 0.98, 1.00);
uniform vec3 shadow_ambient_tint : source_color = vec3(0.14, 0.26, 0.36);
uniform float extinction_gain : hint_range(0.1, 3.0) = 2.15;
uniform float density_knee_bias : hint_range(0.0, 0.5) = 0.04;
uniform int debug_view_mode = 0;

varying float v_life;
varying float v_seed;
varying vec2 v_puff_uv;
varying vec3 v_flow_screen_dir;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	v_puff_uv = UV;
	v_flow_screen_dir = vec3(1.0, 0.0, 0.0);

	if (fx_mode == 4) {
		// Velocity-aligned ribbon billboard for B06 cyclone wind ribbons (4)
		vec3 pos_scale = vec3(
			length(MODEL_MATRIX[0].xyz),
			length(MODEL_MATRIX[1].xyz),
			length(MODEL_MATRIX[2].xyz)
		);
		vec3 world_pos = MODEL_MATRIX[3].xyz;
		vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - world_pos);
		vec3 vel_y = MODEL_MATRIX[1].xyz / max(pos_scale.y, 1e-5);
		vec3 side_raw = cross(vel_y, to_cam);
		bool valid_vel = dot(side_raw, side_raw) > 1e-4;
		vec3 x_ax = valid_vel ? normalize(side_raw) : normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 y_ax = valid_vel ? vel_y : normalize(INV_VIEW_MATRIX[1].xyz);
		vec3 z_ax = cross(x_ax, y_ax);
		vec3 view_dir = (VIEW_MATRIX * vec4(y_ax, 0.0)).xyz;
		v_flow_screen_dir = normalize(view_dir + vec3(1e-4, 0.0, 0.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(x_ax * pos_scale.x, 0.0),
			vec4(y_ax * pos_scale.y, 0.0),
			vec4(z_ax * pos_scale.z, 0.0),
			MODEL_MATRIX[3]
		);
		// View-space pseudo-spherical normal for crown/belly lighting
		NORMAL = normalize(vec3((UV.x - 0.5) * 0.85, (0.5 - UV.y) * 1.15, 0.72));
	} else if (fx_mode == 0) {
		// Camera-facing horizontally stretched billboard for low-creeping D09 cold mist wisps (0)
		vec3 pos_scale = vec3(
			length(MODEL_MATRIX[0].xyz),
			length(MODEL_MATRIX[1].xyz),
			length(MODEL_MATRIX[2].xyz)
		);
		vec3 x_ax = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 y_ax = normalize(INV_VIEW_MATRIX[1].xyz);
		vec3 z_ax = normalize(INV_VIEW_MATRIX[2].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(x_ax * pos_scale.x * 1.55, 0.0),
			vec4(y_ax * pos_scale.y * 0.64, 0.0),
			vec4(z_ax * pos_scale.z, 0.0),
			MODEL_MATRIX[3]
		);
		NORMAL = normalize(vec3((UV.x - 0.5) * 0.95, (0.5 - UV.y) * 1.45, 0.62));
	} else if (fx_mode != 1) {
		// Camera-facing quad billboard for lit vapor puffs (3) & snowflakes (2)
		vec3 pos_scale = vec3(
			length(MODEL_MATRIX[0].xyz),
			length(MODEL_MATRIX[1].xyz),
			length(MODEL_MATRIX[2].xyz)
		);
		vec3 x_ax = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 y_ax = normalize(INV_VIEW_MATRIX[1].xyz);
		vec3 z_ax = normalize(INV_VIEW_MATRIX[2].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(x_ax * pos_scale.x, 0.0),
			vec4(y_ax * pos_scale.y, 0.0),
			vec4(z_ax * pos_scale.z, 0.0),
			MODEL_MATRIX[3]
		);
		// View-space spherical puff normal (top = +Y in view, sides wrap outward)
		NORMAL = normalize(vec3((UV.x - 0.5) * 1.25, (0.5 - UV.y) * 1.45, 0.68));
	}
}

vec2 sample_tile_uv(vec2 uv_local, float frame_idx) {
	vec2 tile = vec2(mod(frame_idx, 8.0), floor(frame_idx / 8.0));
	return (tile + clamp(uv_local, vec2(0.008), vec2(0.992))) / 8.0;
}

void fragment() {
	if (debug_view_mode == 1) {
		discard;
	}

	float z_raw = texture(scene_depth, SCREEN_UV).r;
	vec4 depth_eye = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z_raw, 1.0);
	float scene_eye_z = depth_eye.z / max(abs(depth_eye.w), 1e-5) * sign(depth_eye.w);
	float soft_depth = smoothstep(0.0, 0.34, VERTEX.z - scene_eye_z);
	float snow_w = smoothstep(0.54, 0.84, porosity_air);
	float frag_dist = -VERTEX.z;

	if (fx_mode == 1) {
		// D08 0.05s Refract Flash: uses scene screen_tex (0.000 when scene is black!) + lit specular
		float ndv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float core = pow(ndv, 1.8) + pow(1.0 - ndv, 3.0) * 0.45;
		vec2 refr_uv = clamp(SCREEN_UV + vec2(NORMAL.x, -NORMAL.y) * 0.025 * intensity, vec2(0.002), vec2(0.998));
		vec3 bg_r = textureLod(screen_tex, refr_uv, 0.6).rgb;
		vec3 flash_col = mix(vec3(0.75, 0.96, 1.0), vec3(0.92, 0.97, 0.99), snow_w);
		ALBEDO = flash_col * 0.85;
		EMISSION = bg_r * flash_col * clamp(intensity, 0.0, 1.8);
		ROUGHNESS = 0.08;
		ALPHA = clamp(core * intensity * soft_depth * 0.88, 0.0, 0.92);
	} else {
		float life = clamp(v_life, 0.0, 0.999);
		float frame_f = mod(life * 62.0 + COLOR.r * 23.0, 62.0);
		float f0 = floor(frame_f);
		float f1 = min(f0 + 1.0, 63.0);
		float f_blend = fract(frame_f);

		vec2 atlas_uv = vec2(UV.y, 1.0 - UV.x);
		atlas_uv.y += 0.042 * sin(atlas_uv.x * 6.283 + life * 4.8 + COLOR.g * 6.283);

		vec3 atlas_rgb = mix(
			texture(mist_atlas, sample_tile_uv(atlas_uv, f0)).rgb,
			texture(mist_atlas, sample_tile_uv(atlas_uv, f1)).rgb,
			f_blend
		);
		float tendril = atlas_rgb.b;

		float border_feather = smoothstep(0.005, 0.16, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
		float radial_dist = length(UV * 2.0 - 1.0);
		float radial_soft = pow(clamp(1.0 - radial_dist, 0.0, 1.0), 1.65);
		float life_env = smoothstep(0.0, 0.14, life) * (1.0 - smoothstep(0.64, 1.0, life));

		if (fx_mode == 2) {
			// D06 Blizzard / Aerial Snowfall: Organic 3-fleck dark-fantasy winter flurry cluster (zero rigid diamonds or clip-art!)
			vec2 p_raw = UV * 2.0 - 1.0;
			float cluster_mask = 0.0;
			vec2 dominant_tilt = vec2(0.0);
			float speck_hash = 0.0;
			for (int k = 0; k < 3; k++) {
				float fk = float(k);
				float seed_k = fract(v_seed * (3.7 + fk * 5.13) + fk * 0.37);
				vec2 ctr = vec2(
					cos(seed_k * 17.3 + fk * 2.1) * (k == 0 ? 0.14 : 0.44),
					sin(seed_k * 23.7 + fk * 1.9) * (k == 0 ? 0.14 : 0.42)
				);
				float ang = seed_k * 6.28318 + life * (1.1 + fract(seed_k * 4.7) * 1.6) * (k == 1 ? -1.0 : 1.0);
				float cs = cos(ang);
				float sn = sin(ang);
				float sc = (k == 0 ? 3.2 : (k == 1 ? 4.4 : 5.4));
				vec2 q = (p_raw - ctr) * sc;
				vec2 qr = vec2(cs * q.x - sn * q.y, sn * q.x + cs * q.y);
				float qr_len = length(qr * vec2(1.22, 0.86));
				float f_noise = texture(frost_fissure_tex, qr * 0.34 + vec2(seed_k * 3.1, seed_k * 5.7)).g;
				float soft_edge = pow(clamp(1.0 - qr_len, 0.0, 1.0), 1.65);
				float fleck = smoothstep(0.22, 0.66, f_noise * 0.78 + tendril * 0.32 + soft_edge * 0.45) * soft_edge;
				if (fleck > cluster_mask) {
					cluster_mask = fleck;
					dominant_tilt = qr;
					speck_hash = seed_k;
				}
			}
			float sharp_alpha = smoothstep(0.14, 0.46, cluster_mask) * life_env;
			vec2 tile_tilt = vec2(dominant_tilt.x + (speck_hash - 0.5) * 0.65, -dominant_tilt.y + (fract(speck_hash * 7.3) - 0.5) * 0.65);
			NORMAL = normalize(NORMAL + vec3(tile_tilt * 0.55, 0.32));
			vec3 shadow_slate = vec3(0.32, 0.50, 0.64);
			vec3 bright_glint = vec3(0.90, 0.96, 1.0);
			ALBEDO = mix(shadow_slate, bright_glint, smoothstep(0.22, 0.76, cluster_mask));
			ROUGHNESS = mix(0.42, 0.18, smoothstep(0.35, 0.85, speck_hash));
			SPECULAR = 0.82;
			EMISSION = vec3(0.0);
			ALPHA = clamp(sharp_alpha * COLOR.a * 0.78 * soft_depth, 0.0, 0.82);
		} else if (fx_mode == 4) {
			// B06 + E13 Dry Air Cyclone Refracting Wind Streamlines (ZERO white vapor ball!)
			float ribbon_env = pow(clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0), 1.6)
				* smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y) * life_env;
			float fil = smoothstep(0.18, 0.78, tendril) * ribbon_env;
			vec2 warp_dir = normalize(vec2(v_flow_screen_dir.x, -v_flow_screen_dir.y) + vec2(1e-4, 0.0));
			vec2 refr_uv = clamp(SCREEN_UV + warp_dir * (0.014 * fil * clamp(intensity, 0.3, 1.6)), vec2(0.002), vec2(0.998));
			float rd = textureLod(scene_depth, refr_uv, 0.0).r;
			vec4 rbg = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, rd, 1.0);
			rbg.xyz /= max(abs(rbg.w), 1e-5);
			if (-rbg.z < frag_dist - 0.05) {
				refr_uv = SCREEN_UV;
			}
			vec3 refr_col = textureLod(screen_tex, refr_uv, 0.4).rgb;
			ALBEDO = vec3(0.54, 0.78, 0.88);
			ROUGHNESS = 0.25;
			SPECULAR = 0.35;
			EMISSION = refr_col * vec3(0.94, 1.04, 1.10) * fil * 0.92;
			ALPHA = clamp(fil * 0.64 * soft_depth, 0.0, 0.66);
		} else if (fx_mode == 3) {
			// Lit Volumetric Boiling Vapor Cloud (Beer-Lambert continuous extinction_alpha)
			float raw_t = max(0.0, tendril - density_knee_bias);
			float ext_w = clamp(extinction_alpha * clamp(intensity, 0.0, 1.8), 0.0, 1.0);
			float density = (1.0 - exp(-2.25 * raw_t)) * radial_soft * life_env;
			float crown_t = clamp(0.62 * (1.0 - UV.y) + 0.38 * smoothstep(0.18, 0.80, tendril), 0.0, 1.0);
			ALBEDO = mix(shadow_ambient_tint, lit_scatter_tint, crown_t);
			ROUGHNESS = 0.94;
			SPECULAR = 0.0;
			EMISSION = vec3(0.0);
			ALPHA = clamp(density * COLOR.a * pow(ext_w, 0.68) * extinction_gain * soft_depth * 0.88, 0.0, 0.90);
		} else {
			// fx_mode == 0: D09 Heavy Sinking Subcooled Cold Mist (horizontal creeping wisp carving + deep ink-slate underbelly)
			vec2 wisp_uv = vec2(clamp(atlas_uv.x * 0.82 + 0.09, 0.01, 0.99), clamp(atlas_uv.y * 1.15 - 0.06, 0.01, 0.99));
			vec3 wisp_rgb = mix(
				texture(mist_atlas, sample_tile_uv(wisp_uv, f0)).rgb,
				texture(mist_atlas, sample_tile_uv(wisp_uv, f1)).rgb,
				f_blend
			);
			float wisp_t = wisp_rgb.b;
			vec2 lobe_slope = wisp_rgb.rg * 2.0 - 1.0;
			NORMAL = normalize(NORMAL * 0.68 + vec3(lobe_slope.x * 0.58, (lobe_slope.y + 0.48 - UV.y) * 0.72, 0.24));
			float flux_density = smoothstep(0.16, 0.92, max(sigma_flux, 0.25)) * intensity;
			float curl_env = pow(clamp(1.0 - length(vec2((UV.x - 0.5) * 1.55, (UV.y - 0.56) * 2.25)), 0.0, 1.0), 1.40);
			float density = (1.0 - exp(-2.35 * max(0.0, wisp_t - 0.04))) * curl_env * life_env;
			float crest_mix = clamp(0.55 * (1.0 - UV.y) + 0.45 * smoothstep(0.20, 0.82, wisp_t), 0.0, 1.0);
			vec3 cold_belly = vec3(0.05, 0.12, 0.19);
			vec3 frost_crest = vec3(0.58, 0.78, 0.86);
			vec3 snow_mist = vec3(0.68, 0.80, 0.88);
			ALBEDO = mix(mix(cold_belly, frost_crest, crest_mix), snow_mist, snow_w);
			ROUGHNESS = 0.92;
			SPECULAR = 0.0;
			EMISSION = vec3(0.0);
			ALPHA = clamp(density * COLOR.a * flux_density * soft_depth * mix(0.62, 0.76, snow_w), 0.0, 0.72);
		}
	}
}

void light() {
	if (fx_mode == 1) {
		SPECULAR_LIGHT += vec3(0.72, 0.94, 1.0) * pow(max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0), 2.0) * ATTENUATION * (LIGHT_COLOR / PI);
	} else if (fx_mode == 2) {
		vec3 N = normalize(NORMAL);
		vec3 L = normalize(LIGHT);
		vec3 V = normalize(VIEW);
		vec3 H = normalize(L + V);
		float ndl = max(dot(N, L), 0.0);
		float crystal_glint = pow(max(dot(N, H), 0.0), 28.0) * 1.45;
		DIFFUSE_LIGHT += (0.35 + 0.95 * ndl) * ATTENUATION * (LIGHT_COLOR / PI);
		SPECULAR_LIGHT += vec3(0.84, 0.96, 1.0) * crystal_glint * ATTENUATION * (LIGHT_COLOR / PI);
	} else if (fx_mode == 4) {
		float edge_rim = pow(1.0 - abs(v_puff_uv.x * 2.0 - 1.0), 1.4) * clamp(dot(normalize(NORMAL), normalize(LIGHT)) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += vec3(0.55, 0.82, 0.94) * edge_rim * 0.45 * ATTENUATION * (LIGHT_COLOR / PI);
	} else {
		// Henyey-Greenstein Forward Mie Scattering + Puff Crown-to-Underbelly Self-Shadow
		vec3 N = normalize(NORMAL);
		vec3 L = normalize(LIGHT);
		vec3 V = normalize(VIEW);
		float cos_theta = clamp(dot(-L, V), -1.0, 1.0);
		float g = clamp(mie_forward_g, 0.0, 0.88);
		float hg = (1.0 - g * g) / max(4.0 * PI * pow(max(1.0 + g * g - 2.0 * g * cos_theta, 0.06), 1.5), 1e-4);
		float crown_dot = dot(N, L) * 0.55 + (0.5 - v_puff_uv.y) * 0.65;
		float crown_lit = smoothstep(-0.32, 0.72, crown_dot);
		float mie_boost = 0.68 + clamp(hg * 3.4, 0.0, 1.85);
		// Upper lit edges blaze crisp in moonlight; underbellies stay dim slate-cyan in self-shadow
		float shadow_floor = mix(0.28, 3.10, crown_lit);
		DIFFUSE_LIGHT += mie_boost * shadow_floor * ATTENUATION * (LIGHT_COLOR / PI);
	}
}
