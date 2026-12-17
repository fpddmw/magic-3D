shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meadow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Zero hardcoded TIME: swash wet-edge oscillation driven only by external wind_path_m
uniform float wind_path_m = 0.0;

varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 uv_near = world_pos.xz * 0.22;
	float cs = 0.7986355;
	float sn = 0.6018150;
	vec2 uv_rot = vec2(world_pos.x * cs - world_pos.z * sn, world_pos.x * sn + world_pos.z * cs) * 0.047;

	vec3 s_near = texture(sand_albedo, uv_near).rgb;
	vec3 s_far = texture(sand_albedo, uv_rot + vec2(0.17, 0.43)).rgb;
	vec3 s_col = mix(s_near, s_far, 0.38);
	vec3 s_nm = mix(texture(sand_normal, uv_near).rgb, texture(sand_normal, uv_rot + vec2(0.17, 0.43)).rgb, 0.35);
	float s_h = dot(s_col, vec3(0.30, 0.50, 0.20));

	vec3 m_near = texture(meadow_albedo, uv_near * 1.15).rgb;
	vec3 m_far = texture(meadow_albedo, uv_rot * 1.25 + vec2(0.51, 0.23)).rgb;
	vec3 m_col = mix(m_near, m_far, 0.42);
	vec3 m_nm = mix(texture(meadow_normal, uv_near * 1.15).rgb, texture(meadow_normal, uv_rot * 1.25 + vec2(0.51, 0.23)).rgb, 0.38);
	float m_h = dot(m_col, vec3(0.25, 0.55, 0.20));

	vec3 r_near = texture(rock_albedo, uv_near * 1.45).rgb;
	vec3 r_far = texture(rock_albedo, uv_rot * 1.15 + vec2(0.31, 0.77)).rgb;
	vec3 r_col = mix(r_near, r_far, 0.40) * vec3(0.52, 0.56, 0.64);
	vec3 r_nm = texture(rock_normal, uv_near * 1.45).rgb;
	float r_h = dot(r_near, vec3(0.30, 0.50, 0.20));

	// Astra paint.gdshader chiaroscuro value-temperature wash coherence (calibrated for linear-sRGB albedo)
	float macro_val = clamp(dot(m_far * 0.55 + s_far * 0.45, vec3(0.85, 1.45, 0.60)), 0.18, 1.0);
	vec3 wash = mix(vec3(0.78, 0.84, 0.92), vec3(1.16, 1.11, 1.02), macro_val);

	float ax = abs(world_pos.x);
	float t_bay = min(ax / 125.0, 1.15);
	float z_shore = 3.2 - 25.0 * pow(t_bay, 1.55) + 3.2 * sin(0.055 * world_pos.x) + 1.7 * cos(0.11 * world_pos.x + 0.7);
	float d_in = world_pos.z - z_shore;
	float d_dune = 12.5 + 3.8 * sin(0.085 * world_pos.x + 0.6) + 2.4 * cos(0.16 * world_pos.x - 0.4);

	float inland_t = smoothstep(d_dune - 4.5, d_dune + 6.5, d_in) * smoothstep(-0.02, 0.55, world_pos.y);
	float slope_rock = smoothstep(0.83, 0.60, world_n.y);
	float headland = smoothstep(72.0, 102.0, ax) * (1.0 - smoothstep(4.5, 10.5, world_pos.y)) * 0.42;
	float rock_t = clamp(slope_rock + headland, 0.0, 0.92);

	float sand_base = (1.0 - inland_t) * (1.0 - rock_t * 0.75);
	float meadow_base = inland_t * (1.0 - rock_t * 0.85);

	float brush_var = (s_far.r - 0.5) * 0.22;
	float w_s = sand_base + s_h * 0.26 + brush_var;
	float w_m = meadow_base + m_h * 0.30 - brush_var;
	float w_r = rock_t + r_h * 0.32;

	float top_w = max(w_s, max(w_m, w_r)) - 0.32;
	float bs = max(w_s - top_w, 0.0);
	float bm = max(w_m - top_w, 0.0);
	float br = max(w_r - top_w, 0.0);
	float bsum = max(bs + bm + br, 1e-4);
	bs /= bsum;
	bm /= bsum;
	br /= bsum;

	vec3 base_albedo = (s_col * bs + m_col * bm + r_col * br) * wash;
	vec3 n_tan = normalize(
		(s_nm * 2.0 - 1.0) * bs
		+ (m_nm * 2.0 - 1.0) * bm
		+ (r_nm * 2.0 - 1.0) * br
	);
	vec3 nm = n_tan * 0.5 + 0.5;
	float base_rough = mix(0.84, 0.90, bm) * (1.0 - br * 0.10);

	float swash_wet = 1.0 - smoothstep(-0.30, 0.22, world_pos.y);
	vec2 dp_w = (world_pos.xz - vec2(-8.5, 5.5)) / 5.5;
	vec2 dp_e = (world_pos.xz - vec2(8.5, 5.5)) / 5.5;
	vec2 dp_c = (world_pos.xz - vec2(24.0, 4.5)) / 6.0;
	float spring_wet = 0.38 * max(exp(-dot(dp_w, dp_w)), max(exp(-dot(dp_e, dp_e)), exp(-dot(dp_c, dp_c))));
	float wet_base = clamp(max(swash_wet, spring_wet), 0.0, 1.0);
	float swash = clamp(wet_base * (0.90 + 0.10 * sin(world_pos.x * 0.28 + world_pos.z * 0.35 - wind_path_m * 1.4)), 0.0, 1.0);

	ALBEDO = base_albedo * mix(1.0, 0.58, swash);
	METALLIC = 0.0;
	ROUGHNESS = mix(base_rough, 0.10, swash * 0.88);
	SPECULAR = mix(0.22, 0.68, swash);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(0.55, 0.16, swash);
}
