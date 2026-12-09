shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// D02 Standalone Hydrokinetic Water Spray & Fine Aerated Mist Atom Shader
// Strict Invariants:
//   - LIGHTS_OFF == 0.000: EMISSION ONLY carries depth-guarded refracted screen_tex.
//   - ZERO TIME fake scrolling: all motion and breakup keyed off particle lifetime & seed.
//   - spray_mode:
//       0 = TangentDroplets (velocity-aligned stretched liquid droplets & filaments)
//       1 = FineMistVeil (lit cool aerated mist veil)

uniform sampler2D water_wave_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D mist_atlas : repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform int spray_mode = 0;
uniform float intensity : hint_range(0.0, 2.5) = 1.0;
uniform float refraction_strength : hint_range(0.0, 0.06) = 0.028;

varying float v_life;
varying vec2 v_uv;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_uv = UV;

	if (spray_mode == 0) {
		// Preserve native 3D sculpted droplet mesh orientation & smooth 3D normals; add subtle velocity stretch
		float stretch = 1.0 + 0.32 * sin(clamp(v_life, 0.0, 1.0) * PI);
		VERTEX.y *= stretch;
	} else {
		// Camera-facing fine spray mist billboard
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
		NORMAL = normalize(vec3((UV.x - 0.5) * 1.15, (0.5 - UV.y) * 1.35, 0.68));
	}
}

vec2 sample_tile_uv(vec2 uv_local, float frame_idx) {
	vec2 tile = vec2(mod(frame_idx, 8.0), floor(frame_idx / 8.0));
	return (tile + clamp(uv_local, vec2(0.008), vec2(0.992))) / 8.0;
}

void fragment() {
	float z_raw = texture(scene_depth, SCREEN_UV).r;
	vec4 depth_eye = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z_raw, 1.0);
	float scene_eye_z = depth_eye.z / max(abs(depth_eye.w), 1e-5) * sign(depth_eye.w);
	float soft_depth = smoothstep(0.0, 0.24, VERTEX.z - scene_eye_z);
	float life = clamp(v_life, 0.0, 0.999);
	float life_env = smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.68, 1.0, life));

	if (spray_mode == 0) {
		// True 3D sculpted water droplet shading: native 3D NORMAL + physical Fresnel + depth-guarded refraction
		vec2 w_n = texture(water_wave_tex, vec2(UV.x * 1.6 + COLOR.r * 3.7, UV.y * 2.0 - life * 0.45)).rg * 2.0 - 1.0;
		vec3 n_surf = normalize(NORMAL + (TANGENT * w_n.x + BINORMAL * w_n.y) * 0.24);
		NORMAL = n_surf;
		float ndv = clamp(abs(dot(n_surf, VIEW)), 0.04, 1.0);
		float fresnel = pow(1.0 - ndv, 3.2);
		vec2 refr_uv = clamp(SCREEN_UV + vec2(n_surf.x, -n_surf.y) * refraction_strength, vec2(0.002), vec2(0.998));
		float z_shift = texture(scene_depth, refr_uv).r;
		if (z_shift > FRAGCOORD.z) { refr_uv = SCREEN_UV; }
		vec3 bg_refr = textureLod(screen_tex, refr_uv, 0.2).rgb;

		ALBEDO = mix(vec3(0.008, 0.055, 0.095), vec3(0.24, 0.62, 0.76), fresnel * 0.72);
		ROUGHNESS = 0.03;
		SPECULAR = 0.96;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.02;
		EMISSION = bg_refr * vec3(0.84, 0.96, 1.0) * mix(0.86, 0.42, fresnel);
		ALPHA = clamp(mix(0.32, 0.88, fresnel) * COLOR.a * life_env * intensity * soft_depth, 0.0, 0.92);
	} else {
		float frame_f = mod(life * 62.0 + COLOR.r * 23.0, 62.0);
		float f0 = floor(frame_f);
		float f1 = min(f0 + 1.0, 63.0);
		vec2 atlas_uv = vec2(UV.y, 1.0 - UV.x);
		float d0 = texture(mist_atlas, sample_tile_uv(atlas_uv, f0)).b;
		float d1 = texture(mist_atlas, sample_tile_uv(atlas_uv, f1)).b;
		float tendril = mix(d0, d1, fract(frame_f));
		float radial_soft = pow(clamp(1.0 - length(UV * 2.0 - 1.0), 0.0, 1.0), 1.75);
		float density = (1.0 - exp(-1.95 * tendril)) * radial_soft * life_env;
		ALBEDO = mix(vec3(0.18, 0.38, 0.48), vec3(0.78, 0.92, 0.98), smoothstep(0.20, 0.80, tendril));
		ROUGHNESS = 0.86;
		SPECULAR = 0.05;
		EMISSION = vec3(0.0);
		ALPHA = clamp(density * COLOR.a * intensity * soft_depth * 0.42, 0.0, 0.48);
	}
}

void light() {
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	if (spray_mode == 0) {
		vec3 H = normalize(L + V);
		float ndl = max(dot(N, L), 0.0);
		float ndv = clamp(abs(dot(N, V)), 0.05, 1.0);
		float rim = pow(1.0 - ndv, 2.2);
		float spec = pow(max(dot(N, H), 0.0), 42.0) * 1.45;
		DIFFUSE_LIGHT += (0.25 + 0.75 * ndl) * ATTENUATION * (LIGHT_COLOR / PI);
		SPECULAR_LIGHT += (vec3(0.78, 0.96, 1.0) * (spec + rim * 0.55)) * ATTENUATION * (LIGHT_COLOR / PI);
	} else {
		float cos_theta = clamp(dot(-L, V), -1.0, 1.0);
		float hg = (1.0 - 0.36) / max(4.0 * PI * pow(max(1.36 - 1.2 * cos_theta, 0.08), 1.5), 1e-4);
		float crown_lit = smoothstep(-0.30, 0.72, dot(N, L) * 0.5 + (0.5 - v_uv.y) * 0.6);
		DIFFUSE_LIGHT += (0.65 + clamp(hg * 2.8, 0.0, 1.5)) * mix(0.32, 2.5, crown_lit) * ATTENUATION * (LIGHT_COLOR / PI);
	}
}
