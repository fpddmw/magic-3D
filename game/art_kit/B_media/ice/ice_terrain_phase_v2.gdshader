shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx;

// GS1 Ice v2.6 Dark-Fantasy Unified Terrain Phase Overlay (Universal across any stone/courtyard floor!)
//   - Dry frost: multi-scale scattered angular snow crumbs & recessed frost dust; bare stone pixels DISCARD natively!
//   - Wet film: deep luminous damp slate (never pitch-black, never brighter than dry stone, never ghost-leaks when pf == 0!).
//   - Glaze ice: obsidian-glass refraction with shard-broken edge & ZERO fuzzy grey halo; ZERO brittle cracks when glaze_stress_ratio <= 0.05!
//   - Snow & slush: chiaroscuro wind-sculpted snow pillows (indigo troughs vs moonlit crests) with scattered-crumb wind fringes.
//   - STRICTLY ZERO ALPHA & ZERO EMISSION (lights_off_max_luma == 0.000).

#include "res://art_kit/B_media/rock/cut_stone.gdshaderinc"
uniform sampler2D painted_stone : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D cracks_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_rime_grain_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_scatter_tex : repeat_enable, filter_linear_mipmap; // R=ScatteredCrumbs, G=AngularCracks, B=CrystalPlanes, A=WindDrift

uniform vec2 flagstone_world_uv_scale = vec2(0.26, 0.26);
uniform vec3 stone_albedo_tint : source_color = vec3(0.32, 0.37, 0.41);
uniform vec3 patch_center_world = vec3(0.0, 0.0, 0.0);
uniform float patch_radius_m : hint_range(0.2, 8.0) = 2.4;

uniform sampler2D depths : repeat_disable, filter_linear;
uniform bool measured = false;
#include "res://art_kit/B_media/matter/local_occlusion.gdshaderinc"
uniform bool use_field_textures = false;
uniform sampler2D phase_field_tex : repeat_disable, filter_linear; // R=wet, G=glaze, B=dry_frost, A=snow
uniform sampler2D phase_aux_tex : repeat_disable, filter_linear;   // R=slush_ratio, G=sublimate_heat, B=seed
uniform vec2 field_origin_xz = vec2(0.0);
uniform vec2 field_size_xz = vec2(1.0);

uniform float dry_frost_amount : hint_range(0.0, 1.0) = 0.0;
uniform float wet_puddle_amount : hint_range(0.0, 1.0) = 0.0;
uniform float evap_progress : hint_range(0.0, 1.0) = 0.0;
uniform float glaze_ice_amount : hint_range(0.0, 1.0) = 0.0;
uniform float glaze_melt_retract : hint_range(0.0, 1.0) = 0.0;
uniform float glaze_stress_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float slush_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_max_height_m : hint_range(0.0, 0.6) = 0.14;

uniform int support_rect_count = 1;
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

// A thick column can saturate its own optical area, never the full
// interpolation square. Filter coverage over a circular footprint.
vec2 film_coverage(vec2 uv,vec2 depth_m) {
	if (max(depth_m.x,depth_m.y)<=0.) return vec2(0.);
	ivec2 size=textureSize(depths,0);
	vec2 p=uv*vec2(size)-.5;
	ivec2 home=ivec2(floor(p+.5));
	vec2 optical=vec2(0.);
	float area=0.;
	for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++) {
		ivec2 k=home+ivec2(i,j);
		vec2 q=p-vec2(k);
		float u=max(0.,1.-dot(q,q)/2.25);
		float w=u*u;
		vec2 h=texelFetch(depths,clamp(k,ivec2(0),size-1),0).gb;
		optical+=w*h/(h+vec2(.00014,.00015));
		area+=w;
	}
	return optical/area*smoothstep(vec2(0.),vec2(.00002),depth_m);
}

float eval_snow_mound_h(vec2 fuv, float sup) {
	if(measured) return textureLod(depths,fuv,0.).r*sup;
	vec4 pf = textureLod(phase_field_tex, fuv, 0.0);
	vec4 pa = textureLod(phase_aux_tex, fuv, 0.0);
	float dome_a = smoothstep(0.04, 0.96, pf.a);
	float h_raw = snow_max_height_m * pow(dome_a, 1.15) * (1.0 - pa.r * 0.68);
	vec2 w_uv = (field_origin_xz + fuv * field_size_xz) * 0.38;
	float wind_a = textureLod(frost_scatter_tex, w_uv, 0.6).a;
	float wind_b = textureLod(frost_scatter_tex, w_uv * 2.1 + vec2(0.31, -0.22), 0.6).a;
	float wind_sculpt = wind_a * 0.68 + wind_b * 0.32;
	float h_drift = h_raw * (0.58 + 0.72 * wind_sculpt);
	return h_drift * sup;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sup = inside_support_mask(wp.xz);
	if (use_field_textures) {
		vec2 fuv = clamp((wp.xz - field_origin_xz) / max(field_size_xz, vec2(0.1)), vec2(0.001), vec2(0.999));
		vec4 pf = textureLod(phase_field_tex, fuv, 0.0);
		if(measured){
			vec3 bed = textureLod(depths,fuv,0.).rgb;
			pf.a = 1.0-exp(-bed.r/.008);
			pf.g = max(pf.g,1.-exp(-bed.b/.0005));
		}
		v_radial_u = 0.0;
		float h_snow = eval_snow_mound_h(fuv, sup);
		float h_glaze = 0.003 * pf.g * sup;
		VERTEX.y += h_snow + h_glaze;
		wp.y += h_snow + h_glaze;

		vec2 eps = vec2(1.0 / 160.0, 1.0 / 160.0);
		float s_px = eval_snow_mound_h(clamp(fuv + vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), sup);
		float s_mx = eval_snow_mound_h(clamp(fuv - vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), sup);
		float s_pz = eval_snow_mound_h(clamp(fuv + vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), sup);
		float s_mz = eval_snow_mound_h(clamp(fuv - vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), sup);
		vec2 step_w = eps * field_size_xz;
		vec3 snow_gn = normalize(vec3(-(s_px - s_mx) / max(2.0 * step_w.x, 0.04), 1.0, -(s_pz - s_mz) / max(2.0 * step_w.y, 0.04)));
		NORMAL = normalize(mix(NORMAL, snow_gn, smoothstep(0.04, 0.24, pf.a) * sup));
	} else {
		float dist = length(wp.xz - patch_center_world.xz);
		float u_r = clamp(dist / max(patch_radius_m, 0.1), 0.0, 1.0);
		v_radial_u = u_r;

		float eff_snow = clamp(snow_amount * (1.0 - slush_amount * 0.64), 0.0, 1.0);
		float wind_r = textureLod(frost_scatter_tex, wp.xz * 0.36, 0.8).a;
		float dome = pow(max(0.0, 1.0 - u_r), 1.38) * (0.64 + 0.56 * wind_r);
		float h_snow = snow_max_height_m * eff_snow * dome * sup;
		float h_glaze = 0.003 * glaze_ice_amount * (1.0 - glaze_melt_retract) * pow(max(0.0, 1.0 - u_r), 1.2) * sup;

		VERTEX.y += h_snow + h_glaze;
		wp.y += h_snow + h_glaze;
	}
	v_world_pos = wp;
}

void fragment() {
	float sup = inside_support_mask(v_world_pos.xz);
	if (sup < 0.5) {
		discard;
	}

	vec2 stone_uv = v_world_pos.xz * flagstone_world_uv_scale;
	vec4 paint = texture(painted_stone, stone_uv);
	vec4 tool = texture(relief, stone_uv);
	vec4 tool_lf = textureLod(relief, stone_uv, 2.2);

	// Dual rotated scales of scattered angular snow crumbs, brittle fractures, crystal slabs & organic drift!
	vec2 sc_uv_a = v_world_pos.xz * 0.56;
	vec2 sc_uv_b = mat2(vec2(0.82, -0.57), vec2(0.57, 0.82)) * (v_world_pos.xz * 1.24) + vec2(0.37, 0.19);
	vec4 sc_a = texture(frost_scatter_tex, sc_uv_a);
	vec4 sc_b = texture(frost_scatter_tex, sc_uv_b);
	// Low-frequency smooth wind-pillow sampling for broad painterly snow dunes (no cauliflower blotches!)
	vec2 dune_uv = v_world_pos.xz * 0.32;
	float dune_lo = textureLod(frost_scatter_tex, dune_uv, 1.3).a;
	vec4 grain_fine = texture(snow_rime_grain_tex, v_world_pos.xz * 1.65 + vec2(0.31, 0.17));

	float crumbs = clamp(max(sc_a.r * 0.94, sc_b.r * 0.88), 0.0, 1.0);
	float crumb_specks = clamp(smoothstep(0.14, 0.56, max(sc_a.r, sc_b.r)), 0.0, 1.0);
	float slab_cut = clamp(sc_a.b * 0.62 + sc_b.b * 0.38, 0.0, 1.0);
	float drift_lo = sc_a.a;
	float drift_mid = sc_b.a;
	float drift_env = clamp(drift_lo * 0.64 + drift_mid * 0.36, 0.0, 1.0);

	// Masonry micro-relief: 1 = recessed mortar joints & stone pits, 0 = smooth stone center
	float mortar_depth = clamp(max(1.0 - smoothstep(0.24, 0.56, tool.a), 1.0 - smoothstep(0.34, 0.88, paint.a)), 0.0, 1.0);
	float stone_pitting = 1.0 - smoothstep(0.25, 0.85, tool.a);
	float stone_height = 1.0 - mortar_depth;
	float h_stone_m = stone_height * 0.016;

	float frost_mask = 0.0;
	float wet_mask = 0.0;
	float glaze_mask = 0.0;
	float glaze_edge_crumbs = 0.0;
	float snow_cov = 0.0;
	float burial_m = 0.0;
	float snow_eff_m = 0.0;
	float local_slush = slush_amount;
	float u_r = length(v_world_pos.xz - patch_center_world.xz) / max(patch_radius_m, 0.1);

	if (use_field_textures) {
		vec2 fuv = clamp((v_world_pos.xz - field_origin_xz) / max(field_size_xz, vec2(0.1)), vec2(0.001), vec2(0.999));
		vec4 pf = texture(phase_field_tex, fuv);
		vec4 pa = texture(phase_aux_tex, fuv);
		local_slush = clamp(pa.r, 0.0, 1.0);
		vec2 column=vec2(0.);
		if(measured){
			vec2 breakup=vec2(drift_env-.47,sc_a.r-.46)*.043;
			vec2 at=fuv+breakup/field_size_xz;
			vec3 bed=texture(depths,at).rgb;
			column=bed.rg;
			// Comparable water-equivalent columns retain comparable
			// coverage across thaw and refreezing. No tint off support.
			pf=vec4(film_coverage(at,bed.gb),pf.b,1.-exp(-column.r/.002));
			local_slush=clamp(column.g/(column.r*.35+column.g+.00015),0.,1.);
		}

		// Strict zero gates so 0-value dry stone pixels NEVER leak ghost mortar lines!
		float w_gate = smoothstep(0.018, 0.085, pf.r);
		float g_gate = smoothstep(0.018, 0.085, pf.g);
		float f_gate = smoothstep(0.018, 0.085, pf.b);
		float s_gate = smoothstep(0.015, 0.075, pf.a);

		// R: Wet film — creeps farther along sunken mortar channels vs damp-satin stone tops
		float wet_field = pf.r - (drift_env - 0.48) * 0.24 + mortar_depth * 0.28 * w_gate;
		wet_mask = smoothstep(0.09, 0.28, wet_field) * w_gate;
		if(measured) wet_mask=smoothstep(.096,.65,pf.r*(.78+.4*drift_env))*w_gate;

		// G: Clear smooth glaze — tight jagged crystal-slab cutout matching wet footprint closely (ZERO wide grey skirt!)
		float shard_break = (slab_cut - 0.50) * 0.22 + (drift_env - 0.50) * 0.20 + (mortar_depth - 0.35) * 0.12;
		glaze_mask = smoothstep(0.07, 0.16, pf.g + shard_break) * g_gate;
		if(measured) glaze_mask=smoothstep(.14,.67,pf.g*(1.+shard_break*1.38))*g_gate;
		float rim_band = smoothstep(0.02, 0.12, pf.g + shard_break) * (1.0 - glaze_mask) * g_gate;
		glaze_edge_crumbs = smoothstep(0.60, 0.86, crumbs) * rim_band;

		// B: Dry frost — scattered snow crumbs & broken patchy frost dust (NO ruler-straight mortar grid bars!)
		float frost_density = clamp(pf.b - pa.g * 0.22, 0.0, 1.0);
		float mortar_broken = mortar_depth * smoothstep(0.24, 0.72, drift_env * 0.65 + sc_b.r * 0.35);
		float pocket_bias = mortar_broken * 0.26 + stone_pitting * 0.20 + drift_env * 0.22;
		float dust_layer = smoothstep(0.46 - frost_density * 0.30, 0.80 - frost_density * 0.22, pocket_bias + sc_a.r * 0.42 + drift_env * 0.22) * 0.52;
		float crumb_layer = smoothstep(0.36 - frost_density * 0.22 - mortar_broken * 0.10, 0.68 - frost_density * 0.18, crumb_specks + pocket_bias * 0.18);
		frost_mask = clamp(max(dust_layer * smoothstep(0.28, 0.68, frost_density), crumb_layer), 0.0, 1.0) * f_gate;

		// A + aux.R: Broad sculpted wind-blown snow drifts with organic wind-stretched edges across brick joints
		float edge_env = 1.0 - smoothstep(0.14, 0.38, pf.a);
		float wind_warp_pa = clamp(pf.a * (1.0 + (dune_lo - 0.48) * 0.56 * edge_env) + (dune_lo - 0.45) * 0.065 * smoothstep(0.02, 0.16, pf.a) * edge_env, 0.0, 1.0);
		float raw_snow_h = wind_warp_pa * snow_max_height_m * (1.0 - local_slush * 0.66);
		if(measured) raw_snow_h = column.r*(1.+.17*(dune_lo-.48));
		float edge_fade_a = smoothstep(0.03, 0.14, wind_warp_pa);
		snow_eff_m = max(0.0, raw_snow_h) * edge_fade_a;
		float eff_h_stone = h_stone_m * 0.45 * (1.0 - smoothstep(0.08, 0.24, wind_warp_pa));
		burial_m = snow_eff_m - eff_h_stone;

		float main_snow = smoothstep(-0.001, 0.006, burial_m) * smoothstep(0.06, 0.18, wind_warp_pa);
		// Outer fringe: wind-scattered snow crumbs only (ZERO mortar_depth spikes sticking out!)
		float fringe_zone = smoothstep(0.02, 0.12, wind_warp_pa) * (1.0 - smoothstep(0.14, 0.28, wind_warp_pa));
		float fringe_crumbs = smoothstep(0.42 - wind_warp_pa * 0.85, 0.72 - wind_warp_pa * 0.55, crumb_specks + drift_env * 0.16) * fringe_zone;
		snow_cov = clamp(max(main_snow, fringe_crumbs * (1.0 - local_slush * 0.7)), 0.0, 1.0) * s_gate;
		if(measured) snow_cov=smoothstep(.015,.74,pf.a);
	} else {
		float edge_fade = smoothstep(0.88, 0.20, u_r);
		float organic_r = u_r + (drift_env - 0.50) * 0.28 + (stone_height - 0.35) * 0.14;

		float f_gate = step(0.01, dry_frost_amount);
		float frost_reach = mix(0.0, 0.86, dry_frost_amount);
		float frost_env = (1.0 - smoothstep(frost_reach - 0.24, frost_reach + 0.08, organic_r)) * edge_fade * f_gate;
		float mortar_broken = mortar_depth * smoothstep(0.24, 0.72, drift_env * 0.65 + sc_b.r * 0.35);
		float pocket_bias = mortar_broken * 0.26 + stone_pitting * 0.20 + drift_env * 0.22;
		float dust_layer = smoothstep(0.46 - frost_env * 0.30, 0.80 - frost_env * 0.22, pocket_bias + sc_a.r * 0.42 + drift_env * 0.22) * 0.52;
		float crumb_layer = smoothstep(0.36 - frost_env * 0.22 - mortar_broken * 0.10, 0.68 - frost_env * 0.18, crumb_specks + pocket_bias * 0.18);
		frost_mask = clamp(max(dust_layer * smoothstep(0.28, 0.68, frost_env), crumb_layer), 0.0, 1.0) * smoothstep(0.02, 0.14, frost_env);

		float wet_outer = mix(0.0, 0.80, wet_puddle_amount);
		float dry_inward = mix(0.0, 0.84, evap_progress);
		float puddle_reach = wet_outer - dry_inward + mortar_depth * 0.24 * (1.0 - evap_progress);
		wet_mask = (1.0 - smoothstep(puddle_reach - 0.06, puddle_reach + 0.03, organic_r)) * edge_fade * step(0.01, wet_puddle_amount) * step(evap_progress, 0.992);

		float glaze_r = u_r + (slab_cut - 0.50) * 0.22 + (drift_env - 0.50) * 0.20 + (stone_height - 0.35) * 0.12;
		float glaze_reach = mix(0.0, 0.78, glaze_ice_amount) - mix(0.0, 0.80, glaze_melt_retract);
		float g_on = step(0.01, glaze_ice_amount) * step(glaze_melt_retract, 0.992);
		glaze_mask = (1.0 - smoothstep(glaze_reach - 0.035, glaze_reach + 0.020, glaze_r)) * edge_fade * g_on;
		float rim_band = (1.0 - smoothstep(glaze_reach - 0.01, glaze_reach + 0.08, glaze_r)) * (1.0 - glaze_mask) * edge_fade * g_on;
		glaze_edge_crumbs = smoothstep(0.56, 0.84, crumbs) * rim_band;

		float eff_snow = clamp(snow_amount * (1.0 - local_slush * 0.64), 0.0, 1.0);
		float snow_reach = (1.0 - smoothstep(mix(0.0, 0.92, eff_snow) - 0.16, mix(0.0, 0.92, eff_snow) + 0.06, organic_r)) * edge_fade * step(0.01, snow_amount);
		snow_eff_m = snow_reach * snow_max_height_m * (0.76 + 0.44 * drift_env);
		burial_m = snow_eff_m - h_stone_m;
		float main_snow = smoothstep(-0.002, 0.005, burial_m) * step(0.02, snow_reach);
		float fringe_zone = smoothstep(0.01, 0.18, snow_reach) * (1.0 - smoothstep(0.18, 0.36, snow_reach));
		float fringe_crumbs = smoothstep(0.48 - snow_reach, 0.76 - snow_reach * 0.7, crumbs + drift_env * 0.22) * fringe_zone;
		snow_cov = clamp(max(main_snow, fringe_crumbs * (1.0 - local_slush * 0.7)), 0.0, 1.0);
	}

	// Merge scattered glaze-edge ice crumbs into frost/snow crumb coverage cleanly
	frost_mask = clamp(max(frost_mask, glaze_edge_crumbs * 0.88), 0.0, 1.0);

	float any_mask = max(max(frost_mask, wet_mask), max(glaze_mask, snow_cov));
	if (any_mask < 0.02) {
		discard;
	}

	float shade=1.;
	if(measured && populated){
		vec3 ground=v_world_pos+vec3(0.,pitch*.21,0.);
		vec2 occlusion=trace(ground,light_direction);
		shade=1.-.71*occlusion.x-.19*occlusion.y;
		shade*=mix(.32,1.,smoothstep(-.19,1.52,nearby(ground)));
	}
	if (debug_view_mode == 1) {
		if(measured && texture(depths,(v_world_pos.xz-field_origin_xz)/field_size_xz).r<.0008 && max(glaze_mask,frost_mask)<.05) discard;
		ALBEDO = (measured?.63:1.)*shade*vec3(0.56, 0.58, 0.62);
		ROUGHNESS = 0.65;
		SPECULAR = 0.20;
		METALLIC = 0.0;
	} else {
		// Calibrated dark cold slate stone base (matches Chapel masonry & never turns light grey!)
		vec3 base_stone = clamp(paint.rgb * stone_albedo_tint * mix(0.88, 1.06, drift_env), vec3(0.020, 0.028, 0.036), vec3(0.18, 0.21, 0.24));

		// Sub-ice optical refraction of dark flagstones underneath smooth obsidian glaze
		vec2 glaze_refr_uv = stone_uv + (vec2(drift_lo, drift_mid) - 0.5) * 0.018 * glaze_mask;
		vec3 stone_under_ice = clamp(texture(painted_stone, glaze_refr_uv).rgb * stone_albedo_tint * vec3(0.76, 0.90, 1.02), vec3(0.015, 0.024, 0.034), vec3(0.17, 0.20, 0.23));

		// Deep luminous wet slate (preserves crisp stone relief & darker than dry stone, floor-clamped above #000000!)
		vec3 wet_stone = max(base_stone * mix(0.72, 0.42, mortar_depth), vec3(0.014, 0.022, 0.030));
		vec3 wet_under_ice = max(stone_under_ice * mix(0.58, 0.38, mortar_depth), vec3(0.010, 0.018, 0.028));

		// Dry frost scattered crumbs & matte frost dust (no grey paint wash!)
		float crumb_val = smoothstep(0.20, 0.78, crumb_specks * 0.78 + drift_mid * 0.22);
		vec3 frost_col = mix(vec3(0.26, 0.44, 0.56), vec3(0.76, 0.86, 0.93), crumb_val);

		// Broad painterly snow dunes: crisp cold slate-indigo shadow valleys vs moonlit silver-white crests (zero warm mud tint!)
		float depth_ratio = clamp(snow_eff_m / 0.032, 0.0, 1.0);
		float pillow_bump = clamp(dune_lo * 0.72 + drift_lo * 0.28, 0.0, 1.0);
		vec3 snow_shadow = vec3(0.18, 0.28, 0.42);
		vec3 snow_crest = vec3(0.78, 0.86, 0.94);
		vec3 dry_snow = mix(snow_shadow, snow_crest, smoothstep(0.04, 0.96, 0.24 + 0.36 * depth_ratio + 0.40 * pillow_bump));

		// Deep saturated dark cold blue-slate slush (never brown-muddy!)
		float eff_slush = clamp(local_slush * (1.15 + 0.35 * (1.0 - depth_ratio)), 0.0, 1.0);
		vec3 slush_col = mix(wet_stone * 0.92, vec3(0.018, 0.062, 0.095), clamp(0.45 + depth_ratio * 0.45, 0.0, 0.94));
		vec3 snow_or_slush = mix(dry_snow, slush_col, eff_slush);

		float eff_wet = max(wet_mask, glaze_mask * 0.95);
		vec3 wet_tint = mix(wet_stone, vec3(0.012, 0.034, 0.050), 0.16 * (1.0 - mortar_depth * 0.4));
		vec3 col = mix(base_stone, wet_tint, wet_mask);

		// Obsidian-glass glaze ice: crisp refracted dark flagstones read cleanly through glass sheet + mortar trapped air-frost
		float crystal_domain = smoothstep(0.12, 0.88, slab_cut);
		vec3 glaze_tint = mix(wet_under_ice * vec3(1.15, 1.48, 1.68), vec3(0.006, 0.036, 0.058), 0.12 + 0.10 * crystal_domain);
		float sub_frost_pocket = clamp(mortar_depth * (1.0 - mortar_depth) * 4.0, 0.0, 1.0) * smoothstep(0.42, 0.82, sc_a.r);
		glaze_tint += vec3(0.42, 0.72, 0.86) * sub_frost_pocket * 0.22;
		// Crisp icy shard edge lip + Fresnel rim
		float glaze_lip = smoothstep(0.08, 0.24, glaze_mask) * (1.0 - smoothstep(0.30, 0.52, glaze_mask));
		float ndv_g = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fres_g = pow(1.0 - ndv_g, 3.6);
		glaze_tint += vec3(0.36, 0.72, 0.84) * glaze_lip * 0.26 + vec3(0.08, 0.20, 0.28) * fres_g;

		// Brittle white cracks ONLY when glaze_stress_ratio > 0.05 — crisp angular fractures (NO wiggly worms!)
		if (glaze_stress_ratio > 0.05) {
			float ck_a = sc_a.g;
			float ck_b = sc_b.g;
			float stress_cracks = clamp(pow(smoothstep(0.24, 0.78, ck_a), 1.45) * 0.78 + pow(smoothstep(0.30, 0.84, ck_b), 1.65) * 0.48, 0.0, 1.0) * smoothstep(0.05, 0.62, glaze_stress_ratio);
			glaze_tint += vec3(0.66, 0.94, 1.00) * stress_cracks * 0.72;
		}

		col = mix(col, glaze_tint, glaze_mask);
		col = mix(col, frost_col, frost_mask);
		if(measured){
			// Exposed ground, wet support, transparent ice and snow are
			// separate optical contributions. Tiny snow traces cannot turn
			// an otherwise dry floor into wet slate.
			vec2 grain;
			vec3 support=dot(stone_tone,stone_tone)>0.?cut_stone(v_world_pos.xz,grain):base_stone;
			float ridge=smoothstep(.0008,.026,snow_eff_m);
			float pearl=clamp(.23+.49*ridge+.34*(drift_mid-.4)+.37*(crumb_val-.4),0.,1.);
			vec3 raised=mix(vec3(.128,.162,.195),vec3(.41,.45,.48),pearl);
			snow_or_slush=mix(raised,mix(raised,support,.53)*.62,eff_slush);
			float fleck=clamp((drift_env-.45)*.43+(sc_a.r-.4)*.32+(crumb_val-.42)*.17,-.34,.35);
			float cover=smoothstep(.0,.00305,snow_eff_m+fleck*.008);
			snow_cov*=mix(cover*cover,1.,smoothstep(.0008,.0048,snow_eff_m));
			snow_cov*=smoothstep(.00018,.0021,snow_eff_m+fleck*.0026);
			if(snow_cov+wet_mask+glaze_mask+frost_mask<.09) discard;
			float facet=clamp(.13+.6*(drift_env-.5)+.38*fres_g+.37*slab_cut,0.,1.);
			float laid=dot(stone_tone,stone_tone)>0.?1.:0.;
			vec3 wet=support*mix(.28,.19+.033*drift_mid,laid)+vec3(.01,.012,.013)*fres_g;
			vec3 ice=support*mix(.47,.262,laid)+vec3(.105,.114,.128)*facet;
			ice+=vec3(.14,.15,.15)*smoothstep(.63,.92,slab_cut)*smoothstep(.46,.79,drift_mid);
			col=mix(mix(.65,.345,laid)*support,wet,wet_mask);
			col=mix(col,ice*(.71+.48*sc_a.r)+.045*glaze_lip,glaze_mask);
			col=mix(col,frost_col,frost_mask);
		}
		col = mix(col, snow_or_slush, snow_cov)*mix(vec3(.45,.68,.94),vec3(1.),shade)*shade;
		ALBEDO = col;

		// Broad sculpted snow-dune normal + mortar-pooled mirror water vs damp satin stone faces!
		vec2 d_dx = vec2(0.035, 0.0);
		vec2 d_dz = vec2(0.0, 0.035);
		float h_c = dune_lo;
		float h_px = textureLod(frost_scatter_tex, dune_uv + d_dx, 1.3).a;
		float h_pz = textureLod(frost_scatter_tex, dune_uv + d_dz, 1.3).a;
		vec3 dn_dir = normalize(vec3((h_c - h_px) * 2.4, (h_c - h_pz) * 2.4, 1.0));

		vec3 flat_n = vec3(0.5, 0.5, 1.0);
		vec3 stone_n = tool.rgb;
		vec3 frost_grain_n = normalize(vec3((grain_fine.g - 0.5) * 1.45 + (sc_a.r - 0.35) * 1.10, (grain_fine.b - 0.5) * 1.45 + (sc_b.r - 0.35) * 1.10, 1.0)) * 0.5 + 0.5;
		vec3 gn_dir = vec3((grain_fine.g - 0.5) * 0.45, (grain_fine.b - 0.5) * 0.45, 1.0);
		vec3 snow_micro_n = normalize(mix(dn_dir, gn_dir, 0.22)) * 0.5 + 0.5;

		float pool_crack = smoothstep(0.32, 0.72, mortar_depth);
		vec3 nrm = mix(stone_n, flat_n, clamp(eff_wet * (0.14 + 0.82 * pool_crack), 0.0, 0.95));
		nrm = mix(nrm, mix(flat_n, vec3(0.5 + (slab_cut - 0.5) * 0.10, 0.5 + (drift_mid - 0.5) * 0.10, 1.0), 0.38), glaze_mask);
		nrm = mix(nrm, frost_grain_n, frost_mask * 0.85);
		nrm = mix(nrm, mix(mix(flat_n, stone_n, 0.08 * (1.0 - depth_ratio)), snow_micro_n, 0.92 * (1.0 - eff_slush * 0.78)), snow_cov);
		NORMAL_MAP = measured?mix(flat_n,nrm,mix(.006+.04*glaze_mask,.9,snow_cov)):nrm;
		NORMAL_MAP_DEPTH = mix(0.95, 0.42, max(wet_mask * (0.20 + 0.55 * pool_crack), glaze_mask * 0.72)) + snow_cov * (1.0 - eff_slush) * 0.55;

		float r_stone = clamp(tool.a, 0.55, 0.85);
		float r_wet = mix(0.24, 0.022, smoothstep(0.22, 0.62, mortar_depth));
		float r = mix(r_stone, r_wet, wet_mask);
		r = mix(r, 0.86, frost_mask);
		r = mix(r, 0.018, glaze_mask);
		r = mix(r, mix(0.95, 0.045, eff_slush), snow_cov);
		ROUGHNESS = r;

		float sp_wet = mix(0.42, 0.88, smoothstep(0.20, 0.65, mortar_depth));
		float sp = mix(0.18, sp_wet, wet_mask);
		sp = mix(sp, 0.82, glaze_mask);
		sp = mix(sp, 0.16, frost_mask);
		sp = mix(sp, mix(0.03, 0.72, eff_slush), snow_cov);
		SPECULAR = sp;

		float cc_wet = wet_mask * mix(0.35, 1.0, smoothstep(0.20, 0.65, mortar_depth));
		float cc = max(cc_wet, glaze_mask * 0.96) * (1.0 - frost_mask * 0.92) * (1.0 - snow_cov * (1.0 - eff_slush * 0.90));
		CLEARCOAT = clamp(cc, 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = mix(0.038, 0.016, max(glaze_mask, eff_slush * 0.7));

		// Contact AO in snow drift crevices & thin edges; neutral AO on scattered frost crumbs
		float snow_contact_ao = mix(0.50, 1.0, smoothstep(0.0, 0.018, snow_eff_m)) * mix(0.68, 1.0, drift_lo);
		float stone_ao = clamp(paint.a, 0.45, 1.0);
		AO = mix(stone_ao, snow_contact_ao, snow_cov);
		if(measured){
			ROUGHNESS = mix(mix(.29,.185,glaze_mask),ROUGHNESS,snow_cov);
			CLEARCOAT *= .08;
			CLEARCOAT_ROUGHNESS = .36;
			SPECULAR = mix(mix(.066,.16,glaze_mask),.078,snow_cov)*shade;
		}
		METALLIC = 0.0;
		EMISSION = vec3(0.0);
	}
}
