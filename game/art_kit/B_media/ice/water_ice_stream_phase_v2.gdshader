shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx;

// GS1 Ice v2.6: Closed Volumetric Bishop RMF Stream / Ice-Shell / Frazil-Slush / Core-Lock Shader
// Strict Invariants:
//   - ZERO clock/elapsed keyword! Advected ripples & bubbles driven strictly by CPU-integrated state_tex_b.g (flow_phase_m).
//   - LIGHTS_OFF == 0.000: EMISSION ONLY carries depth-guarded refracted screen_tex (0 ambient/emissive cheat).
//   - Stress cracks strictly gated by state_tex_b.b (stress_ratio == 0 -> 0 cracks).

#include "res://art_kit/B_media/ice/phase_strokes.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform sampler2D state_tex_a : repeat_disable, filter_linear; // R=R_m, G=shell_ice_ratio, B=frazil_slush_ratio, A=core_lock_ratio
uniform sampler2D state_tex_b : repeat_disable, filter_linear; // R=turbulence, G=flow_phase_m, B=stress_ratio, A=alive_mask

uniform bool section_resolved = false;
uniform sampler2D section_tex : repeat_disable, filter_linear; // inner radius (m), fill fraction, speed (m/s)

uniform sampler2D water_wave_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_fissure_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D facet_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D interior_cracks_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_rime_grain_tex : repeat_enable, filter_linear_mipmap;

// Locked 5-uniform modulation contract
uniform float sigma_mass : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_flux : hint_range(0.0, 1.0) = 0.50;
uniform float sigma_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float porosity_air : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_front_progress : hint_range(0.0, 1.0) = 0.0;

uniform float total_arc_length_m = 3.5;
uniform float wet_sheen_override : hint_range(0.0, 1.0) = 0.0;
uniform float stress_override : hint_range(0.0, 1.0) = 0.0;
uniform int debug_view_mode = 0;

uniform vec3 water_absorption_sigma = vec3(2.85, 0.72, 0.48);
uniform vec3 ice_absorption_sigma = vec3(3.60, 0.65, 0.42);
uniform vec3 deep_water_color : source_color = vec3(0.006, 0.036, 0.058);
uniform vec3 ice_shell_color : source_color = vec3(0.055, 0.300, 0.380);
uniform vec3 slush_milky_color : source_color = vec3(0.420, 0.620, 0.700);
uniform vec3 solid_core_color : source_color = vec3(0.005, 0.055, 0.095);
uniform vec3 inner_crack_color : source_color = vec3(0.660, 0.950, 1.000);
uniform vec3 thin_backlight_color : source_color = vec3(0.620, 0.940, 1.000);

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_world_nrm;
varying vec3 v_tangent_world;
varying float v_phys_s;
varying float v_wet_sheen;
varying float v_thinness;
varying float v_is_droplet;
varying vec4 v_st_a;
varying vec4 v_st_b;

void vertex() {
	vec2 u_coord = vec2(clamp(UV.x, 0.005, 0.995), 0.5);
	vec4 sa = textureLod(state_tex_a, u_coord, 0.0);
	vec4 sb = textureLod(state_tex_b, u_coord, 0.0);
	v_is_droplet = (COLOR.b < 0.5) ? 1.0 : 0.0;
	if (v_is_droplet > 0.5) {
		sa = vec4(max(COLOR.g, 0.035), 0.0, 0.0, 0.0);
		sb = vec4(0.16, 0.0, 0.0, 1.0);
	}
	v_st_a = sa;
	v_st_b = sb;
	v_phys_s = (abs(CUSTOM0.w) > 1e-5) ? CUSTOM0.w : (UV.x * total_arc_length_m);
	v_wet_sheen = max(wet_sheen_override, COLOR.r);
	v_thinness = (COLOR.b >= 0.5) ? clamp(COLOR.g, 0.0, 1.0) : 0.0;

	vec3 nrm = normalize(NORMAL);
	vec3 pos = VERTEX;
	float r_local = max(sa.r, 0.025);
	float turb = clamp(sb.r, 0.0, 1.0);
	float phase_m = sb.g;
	float slush = clamp(sa.b, 0.0, 1.0);
	float shell = clamp(sa.g, 0.0, 1.0);
	float locked = clamp(sa.a, 0.0, 1.0);

	// 3D physical surface displacement (crests/wrinkles locked dead in space when flow_phase_m stops!)
	vec2 turb_uv = vec2(v_phys_s * 1.15 - phase_m * 1.15, UV.y * 2.0);
	vec2 fine_uv = vec2(v_phys_s * 2.40 - phase_m * 1.65, UV.y * 3.0);
	float w_coarse = textureLod(water_wave_tex, turb_uv, 0.0).r - 0.5;
	float f_bump = (textureLod(frost_fissure_tex, fine_uv, 0.0).r - 0.45) * clamp(max(shell, max(slush, locked)), 0.0, 1.0);
	float slush_clump = (textureLod(snow_rime_grain_tex, turb_uv * 0.9, 0.0).a - 0.42);
	float t_gate = smoothstep(0.10, 0.82, turb);
	float wave_packet = 0.72 + 0.42 * sin(v_phys_s * 2.6 - phase_m * 1.55);
	float water_amp = r_local * (0.05 + 0.48 * t_gate * wave_packet) * (1.0 - shell * 0.32 * (1.0 - locked)) * (1.0 - locked);
	if (section_resolved) {
		float speed = textureLod(section_tex, u_coord, 0.).b;
		water_amp *= smoothstep(0.,.45,speed)*(1.-smoothstep(0.,.03,shell));
	}
	float slush_amp = r_local * 0.28 * slush;
	float disp = (w_coarse * 1.35 + f_bump * 0.95) * water_amp + slush_clump * slush_amp;
	float cap_taper = (abs(COLOR.a - 0.5) < 0.45) ? clamp(COLOR.a * 2.0, 0.0, 1.0) : 1.0;
	pos += nrm * (disp * cap_taper);

	VERTEX = pos;
	v_local_pos = pos;
	v_world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(nrm, 0.0)).xyz);
	vec3 tan_local = (dot(CUSTOM0.xyz, CUSTOM0.xyz) > 1e-4) ? normalize(CUSTOM0.xyz) : vec3(1.0, 0.0, 0.0);
	v_tangent_world = normalize((MODEL_MATRIX * vec4(tan_local, 0.0)).xyz);
}

void fragment() {
	if (v_st_b.a < 0.02) {
		discard;
	}
	if (debug_view_mode == 1) {
		ALBEDO = vec3(0.56, 0.58, 0.60);
		ROUGHNESS = 0.62;
		SPECULAR = 0.22;
		METALLIC = 0.0;
	} else {
		vec2 u_coord = vec2(clamp(UV.x, 0.005, 0.995), 0.5);
		vec4 sa = texture(state_tex_a, u_coord);
		vec4 sb = texture(state_tex_b, u_coord);
		if (v_is_droplet > 0.5) {
			sa = vec4(max(v_st_a.r, 0.035), 0.0, 0.0, 0.0);
			sb = vec4(0.16, 0.0, 0.0, 1.0);
		}

		float r_m = max(sa.r, 0.025);
		float shell = clamp(sa.g, 0.0, 1.0);
		float slush = clamp(max(sa.b, porosity_air * 0.45 * max(shell, sa.a)), 0.0, 1.0);
		float core_lock = clamp(sa.a, 0.0, 1.0);
		float turb = clamp(sb.r, 0.0, 1.0);
		float phase_m = sb.g;
		float stress = clamp(max(sb.b, stress_override), 0.0, 1.0);
		float wet_melt = clamp(v_wet_sheen, 0.0, 1.0);

		vec3 section = texture(section_tex, u_coord).rgb;
		bool resolved = section_resolved && v_is_droplet < .5;
		float flow = resolved ? smoothstep(.0, .65, section.b) : 1.;
		float coating = resolved ? smoothstep(0.,.075,shell) : 0.;
		vec2 flow_uv_fast = vec2(v_phys_s * 0.42 - phase_m * 1.85, UV.y * 6.5);
		vec2 flow_uv_mid = vec2(v_phys_s * 0.95 - phase_m * 1.15, UV.y * 3.2);
		vec2 ice_uv = vec2(v_phys_s * 1.15, UV.y * 2.0);
		vec2 w_fast = texture(water_wave_tex, flow_uv_fast).rg * 2.0 - 1.0;
		vec2 w_mid = texture(water_wave_tex, flow_uv_mid).rg * 2.0 - 1.0;
		vec2 water_n = mix(w_mid, w_fast, 0.58) * (1.0 - core_lock * 0.90) * flow * (1.-coating);
		vec3 facet_ts = texture(facet_normal_tex, ice_uv * 1.25).rgb;
		vec4 frost_sample = texture(frost_fissure_tex, ice_uv * 1.4);
		vec4 bubble_sample = texture(interior_cracks_tex, flow_uv_mid * 1.45);
		vec4 deep_crack_sample = texture(interior_cracks_tex, ice_uv * 1.05 + vec2(0.19, 0.37));
		vec4 slush_grain = texture(snow_rime_grain_tex, ice_uv * 2.1);

		vec3 N = normalize(NORMAL);
		vec3 V = normalize(VIEW);
		float ndv = clamp(abs(dot(N, V)), 0.06, 1.0);

		vec3 wave_ts = normalize(vec3(water_n.x * (0.38 + 0.78 * turb), water_n.y * (0.28 + 0.55 * turb), 1.0)) * 0.5 + 0.5;
		vec3 slush_ts = normalize(vec3((slush_grain.g - 0.5) * 1.55, (slush_grain.b - 0.5) * 1.55, 1.0)) * 0.5 + 0.5;
		float solid_w = max(coating, clamp(max(shell * 0.85, core_lock), 0.0, 1.0));
		vec3 surface_nrm_map = mix(wave_ts, facet_ts, solid_w * (1.0 - slush * 0.65));
		surface_nrm_map = mix(surface_nrm_map, slush_ts, slush * 0.72);
		surface_nrm_map = mix(surface_nrm_map, vec3(0.5, 0.5, 1.0), wet_melt * 0.65);
		NORMAL_MAP = surface_nrm_map;
		NORMAL_MAP_DEPTH = mix(0.68 + 0.42 * turb, 1.05, solid_w) * (1.0 - wet_melt * 0.65);

		float calm = (1.0 - smoothstep(0.12, 0.67, turb)) * (1.0 - v_is_droplet);
		float shell_annulus = (1.0 - smoothstep(0.22, 0.68, ndv)) * shell;
		float core_channel = (1.0 - shell_annulus) * (1.0 - core_lock) * (1.0 - slush * 0.85);
		float wave_fil_a = texture(water_wave_tex, vec2(v_phys_s * 0.28 - phase_m * 1.95, UV.y * 7.5)).g;
		float wave_fil_b = texture(water_wave_tex, vec2(v_phys_s * 0.52 - phase_m * 1.40, UV.y * 4.5 + 0.37)).b;
		float surge_crest = smoothstep(0.15, 0.85, 0.5 + 0.5 * sin(v_phys_s * 2.4 - phase_m * 1.55));
		float flow_streak = smoothstep(0.56, 0.93, wave_fil_a * 0.65 + wave_fil_b * 0.35) * (0.28 + 0.72 * v_thinness + 0.30 * surge_crest) * (1.0 - core_lock);
		float bubble_raw = smoothstep(0.54, 0.90, bubble_sample.r) * 0.38;
		float tracer_bubbles = bubble_raw * smoothstep(0.28, 0.86, turb) * (1.0 - core_lock);
		float crest_foam = clamp(flow_streak * (0.32 + 0.65 * v_thinness) + wave_fil_a * surge_crest * 0.24 * turb, 0.0, 0.65) * (1.0 - core_lock) * (1.0 - slush * 0.75);

		float stress_gate = smoothstep(0.08, 0.52, stress);
		float overpressure_crack = clamp(smoothstep(0.36, 0.86, deep_crack_sample.g) * 0.88 + smoothstep(0.42, 0.88, frost_sample.b) * 0.68, 0.0, 1.0) * stress_gate;

		float frag_dist = -VERTEX.z;
		vec2 refr_offset = vec2(N.x + water_n.x * 0.35 * (1.0 - core_lock), -N.y + water_n.y * 0.25 * (1.0 - core_lock)) * clamp(r_m * 0.28 + v_thinness * 0.016, 0.014, 0.048);
		vec2 refr_uv = clamp(SCREEN_UV + refr_offset, vec2(0.002), vec2(0.998));
		float refr_raw_d = textureLod(depth_tex, refr_uv, 0.0).r;
		vec4 refr_bg = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, refr_raw_d, 1.0);
		refr_bg.xyz /= max(refr_bg.w, 1e-5);
		if (-refr_bg.z < frag_dist - 0.03) {
			refr_uv = SCREEN_UV;
		}
		float blur_mip = mix(0.2, 2.4, clamp(slush * 0.80 + core_lock * 0.40, 0.0, 1.0));
		vec3 bg_refr = textureLod(screen_tex, refr_uv, blur_mip).rgb;
		float path_len = clamp(2.0 * r_m / max(ndv, 0.28), 0.03, 0.40);
		vec3 sigma_eff = mix(water_absorption_sigma, ice_absorption_sigma, max(shell * 0.5, core_lock));
		vec3 beer_atten = exp(-sigma_eff * path_len * 1.10);
		float through = mix(0.94, 0.14, core_lock) * (1.0 - slush * 0.72) * (1.0 - overpressure_crack * 0.55);
		through = mix(through, 0.98, v_thinness * (1.0 - core_lock) * (1.0 - slush));
		EMISSION = bg_refr * beer_atten * through;

		vec3 water_col = mix(vec3(0.004, 0.022, 0.038), vec3(0.018, 0.115, 0.175), tracer_bubbles * 0.38 + flow_streak * 0.40 + pow(1.0 - ndv, 2.4) * 0.45);
		water_col = mix(water_col, vec3(0.028, 0.145, 0.210), v_thinness * (0.28 + 0.45 * flow_streak));
		water_col = mix(water_col, vec3(0.42, 0.72, 0.84), crest_foam * 0.78);
		float sheet_vein = smoothstep(0.32, 0.88, deep_crack_sample.b) * core_lock * (1.0 - slush * 0.75);
		vec3 ice_col = mix(ice_shell_color, solid_core_color, core_lock * (0.48 + 0.52 * ndv));
		ice_col += inner_crack_color * (sheet_vein * 0.36 + tracer_bubbles * (0.30 + 0.45 * core_lock));
		vec3 body_col = mix(water_col, ice_col, clamp(max(core_lock, shell_annulus * 1.15 + shell * 0.32), 0.0, 1.0));
		body_col = mix(body_col, vec3(0.006, 0.038, 0.068), core_channel * shell * 0.88);
		body_col = mix(body_col, vec3(0.280, 0.740, 0.860), shell_annulus * (1.0 - core_lock) * 0.55);
		float slush_patch = smoothstep(0.22, 0.78, slush_grain.r * 0.65 + frost_sample.g * 0.35);
		vec3 slush_col = mix(water_col * 1.15, mix(slush_milky_color * 0.72, slush_milky_color * 1.08, slush_grain.r * 0.65 + tracer_bubbles * 0.35), clamp(0.35 + slush_patch * 0.65, 0.0, 1.0));
		body_col = mix(body_col, slush_col, slush * (1.0 - core_lock * 0.35));
		body_col = mix(body_col, vec3(0.86, 0.98, 1.0), clamp(overpressure_crack * 0.92, 0.0, 1.0));
		vec3 wet_dark_glass = vec3(0.032, 0.048, 0.064);
		body_col = mix(body_col, wet_dark_glass, wet_melt * 0.88);
		// Side-lit laminar streams show an advancing crystalline annulus
		// around a darker moving core. Turbulent spray keeps its foam response.
		vec3 current = water_pigment(v_phys_s, UV.y, phase_m, water_n, ndv);
		float fracture = max(sheet_vein, overpressure_crack);
		float ice_edge = 1.0 - smoothstep(0.11, 0.62, ndv);
		vec3 cut = ice_pigment(v_phys_s, UV.y, frost_sample.rg, ice_edge, fracture);
		float depth = sqrt(shell) * 0.78;
		float rind = max(core_lock, (1.0 - smoothstep(depth - 0.13, depth + 0.14, ndv)) * sqrt(shell));
		if (resolved) {
			// Project the radius onto the cross-section perpendicular to
			// the local axis. The view selects a ray, never an ice fraction.
			vec3 view_world = (INV_VIEW_MATRIX * vec4(V,0.)).xyz;
			vec3 axis = normalize(v_tangent_world);
			vec3 across = cross(view_world,axis);
			across /= max(length(across), .0001);
			float y = dot(normalize(v_world_nrm),across);
			float offset = abs(y);
			float bore = clamp(section.r/r_m,0.,1.);
			float width = clamp(fwidth(offset)*1.25,.012,.072);
			float edge = smoothstep(bore-width,bore+width,offset);
			float water_chord = sqrt(max(0.,bore*bore-y*y));
			float ice_path = sqrt(max(0.,1.-y*y))-water_chord;
			float film = smoothstep(.0,.045,shell);
			rind = max(1.-smoothstep(.0,.045,bore), film*edge);
			float frostline = (1.-smoothstep(.006,width+.028,abs(offset-bore))) * film;
			float fill = mix(1.,clamp(section.g,0.,1.),film);
			vec3 still = mix(vec3(.002,.034,.078),vec3(.018,.21,.28),.4+.46*y);
			still += vec3(.14,.28,.32)*pow(offset,5.);
			// Bubbles travel only within the remaining wet chord. Small
			// highlights make the direction legible through the rigid rind.
			vec2 lane = vec2((v_phys_s-phase_m)*.94,y*3.1);
			lane.y += .29*sin(lane.x*2.6);
			vec2 cell = floor(lane);
			float key = fract(sin(dot(mod(cell,vec2(47.,39.)),vec2(23.2,35.9)))*8643.89);
			vec2 fleck = fract(lane)-.5;
			fleck.x += .61*(key-.5);
			fleck.y += .46*(fract(key*834.72)-.5);
			float bead = (1.-smoothstep(.029,.124,length(fleck*vec2(1.5,.64))))*smoothstep(.51,.92,key);
			current = mix(still,current*vec3(.56,.82,.93)+vec3(.84,1.,.94)*bead*1.6,flow);
			current = mix(vec3(.009,.025,.057),current,fill);
			current *= 1.-.52*film;
			cut = ice_pigment(v_phys_s,UV.y,frost_sample.rg,ice_edge,max(overpressure_crack,deep_crack_sample.b*.34));
			current = mix(current,cut,clamp(ice_path*.22,0.,.26));
			cut += vec3(.21,.53,.52)*frostline;
			current += vec3(.22,.52,.55)*frostline;
			EMISSION = bg_refr*beer_atten*(.14+.46*fill)*(1.-rind*.84)*(1.-film*.45);
		}
		current *= 1.0 - 0.36 * shell;
		float intact = calm * (1.0 - wet_melt) * (1.0 - slush * 0.75);
		ALBEDO = mix(body_col, mix(current, cut, rind), intact);

		float r_water = 0.032 + 0.04 * turb * (1.0 - core_lock);
		float r_ice = 0.060 + frost_sample.a * 0.08;
		float r_slush = mix(0.26, 0.46, slush);
		float rough = mix(mix(r_water, r_ice, max(shell, core_lock)), r_slush, slush * (1.0 - core_lock * 0.4));
		rough = mix(rough, 0.022, wet_melt);
		ROUGHNESS = clamp(rough, 0.02, 0.72);
		SPECULAR = mix(0.74, 0.92, max(max(wet_melt, shell * 0.5), v_thinness));
		METALLIC = 0.0;
		CLEARCOAT = clamp(mix(0.72, 0.98, max(max(shell, core_lock), max(wet_melt, v_thinness * 0.6))) * (1.0 - slush * 0.72), 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = mix(0.04, 0.02, wet_melt);

		float rim_back = pow(clamp(1.0 - ndv, 0.0, 1.0), 1.65);
		vec3 bl_col = mix(thin_backlight_color, vec3(0.16, 0.19, 0.22), wet_melt * 0.90);
		BACKLIGHT = bl_col * (mix(0.08, 0.82, max(shell, core_lock)) * (1.0 - slush * 0.55) + rim_back * mix(0.18, 0.48, max(shell, core_lock)) + v_thinness * mix(0.14, 0.62, max(shell, core_lock))) * (1.0 - wet_melt * 0.75) * (1.0 - core_channel * shell * 0.78);
		BACKLIGHT = mix(BACKLIGHT, ALBEDO * mix(0.58, 0.79, rind), intact);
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
		DIFFUSE_LIGHT += ndl * ATTENUATION * (LIGHT_COLOR / PI);

		float fwd_view = pow(clamp(dot(-L, V) * 0.5 + 0.5, 0.0, 1.0), 1.45);
		float back_only = pow(max(dot(-N, L), 0.0), 1.25) * mix(0.45, 1.0, fwd_view);
		float wrap_s = smoothstep(0.22, -0.45, ndl_raw) * mix(0.38, 1.0, fwd_view);
		SPECULAR_LIGHT += BACKLIGHT * max(back_only, wrap_s * 0.55) * ATTENUATION * (LIGHT_COLOR / PI);

		float r = clamp(ROUGHNESS, 0.03, 0.95);
		float a = r * r;
		float a2 = a * a;
		float ndh = max(dot(N, H), 0.0);
		float ndv_s = max(dot(N, V), 0.001);
		float denom = ndh * ndh * (a2 - 1.0) + 1.0;
		float D = a2 / max(PI * denom * denom, 1e-5);
		float k = (r + 1.0);
		k = (k * k) * 0.125;
		float G = (ndv_s / (ndv_s * (1.0 - k) + k)) * (ndl / (ndl * (1.0 - k) + k));
		vec3 F0 = vec3(0.035);
		vec3 F = F0 + (1.0 - F0) * pow(clamp(1.0 - max(dot(H, V), 0.0), 0.0, 1.0), 5.0);
		float spec_gate = clamp(SPECULAR_AMOUNT * 2.0, 0.0, 1.0);
		float fres_rim = pow(clamp(1.0 - ndv_s, 0.0, 1.0), 2.8);
		SPECULAR_LIGHT += (D * G * F / max(4.0 * ndv_s * ndl, 1e-4)) * ndl * ATTENUATION * LIGHT_COLOR * spec_gate;
		SPECULAR_LIGHT += vec3(0.76, 0.95, 1.0) * fres_rim * (0.28 + 0.52 * v_thinness) * ATTENUATION * (LIGHT_COLOR / PI) * spec_gate;
	}
}
