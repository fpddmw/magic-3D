shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.008, 0.026, 0.044);
uniform vec3 shallow_color : source_color = vec3(0.022, 0.058, 0.074);
uniform vec3 moon_dir = vec3(-0.21, 0.245, -0.946);
uniform sampler2D bathymetry_tex : hint_default_black, filter_linear, repeat_disable;
uniform bool use_bathymetry = false;

// WorldLaw / external physical drivers only -- strictly ZERO hardcoded TIME!
uniform vec3 wind_velocity = vec3(0.0);
uniform float wind_path_m = 0.0;
uniform float flow_speed = 0.0;
uniform float flow_path_m = 0.0;
uniform vec4 ripple_sources[8]; // (x, z, amplitude, age_radius)

// Finite angular-footprint emitters (star-lanterns) casting crisp analytic glints onto water
uniform int emitter_count = 0;
uniform vec4 emitter_sites[12];
uniform vec4 emitter_radiance[12];

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 sample_wave_slope(vec2 xz) {
	vec2 slope = vec2(0.0);
	float w_spd = length(wind_velocity);
	if (w_spd > 0.001) {
		vec2 wdir = wind_velocity.xz / max(0.001, length(wind_velocity.xz));
		if (length(wind_velocity.xz) < 0.001) {
			wdir = vec2(1.0, 0.0);
		}
		float p1 = dot(xz, wdir) * 1.45 + xz.x * 0.62 - wind_path_m * 1.35;
		float p2 = dot(xz, vec2(-wdir.y, wdir.x)) * 2.25 + xz.y * 0.88 - wind_path_m * 1.85;
		float w_scale = smoothstep(0.001, 4.5, w_spd) * 0.042;
		slope += vec2(cos(p1) * 0.65 + cos(p2 * 1.3) * 0.35, sin(p1 * 1.1) * 0.55 + sin(p2) * 0.45) * w_scale;
	}
	if (abs(flow_speed) > 0.001) {
		float fp = xz.y * 3.8 + flow_path_m * 3.2 + sin(xz.x * 5.2) * 0.45;
		float f_scale = smoothstep(0.001, 2.5, abs(flow_speed)) * 0.030;
		slope += vec2(sin(xz.x * 6.4 + fp * 0.4), cos(fp)) * f_scale;
	}
	for (int i = 0; i < 8; i++) {
		float amp = ripple_sources[i].z;
		if (amp > 0.001) {
			vec2 d = xz - ripple_sources[i].xy;
			float r = length(d);
			float front = ripple_sources[i].w;
			float env = exp(-r * 0.55) * (1.0 - smoothstep(0.0, 2.8, abs(r - front)));
			vec2 dir_r = (r > 0.001) ? (d / r) : vec2(0.0);
			float ring = cos((r - front) * 10.5) * amp * env;
			slope += dir_r * ring * 0.082;
		}
	}
	return slope;
}

vec3 reflected_light(vec3 point, vec3 dir, float roughness) {
	vec3 c = vec3(0.0);
	int count = min(emitter_count, 12);
	for (int i = 0; i < count; ++i) {
		vec3 d = emitter_sites[i].xyz - point;
		float r = max(0.08, length(d));
		vec3 l = d / r;
		float rad = emitter_sites[i].w / r;
		float f = rad * rad;
		float variance = 0.00024 + 0.003 * roughness + f * 0.36;
		float energy = f / variance;
		float q = max(0.0, 1.0 - dot(dir, l)) / variance;
		float z = 1.0 / (1.0 + q);
		float broad = 1.0 / (1.0 + 0.085 * q);
		float visible = 1.0 - smoothstep(1.1, 2.4, r / max(0.1, emitter_radiance[i].w));
		c += min(visible * emitter_radiance[i].rgb * energy * (3.2 * z * z + 0.006 * broad * broad), vec3(0.78, 0.42, 0.16));
	}
	return min(c, vec3(0.78, 0.42, 0.16));
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec2 slope_xz = sample_wave_slope(xz);
	float activity = clamp(length(slope_xz) * 12.0, 0.0, 1.0);

	vec3 n_world = normalize(vec3(-slope_xz.x * 1.45, 1.0, -slope_xz.y * 1.45));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n_world);

	vec3 view_world = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 refl_dir = reflect(-view_world, n_world);
	float ndotv = clamp(dot(n_world, view_world), 0.0, 1.0);
	float fresnel = clamp(0.04 + 0.94 * pow(1.0 - ndotv, 4.5), 0.04, 0.98);

	float shore_prox = 1.0 - smoothstep(6.0, 38.0, length(vec2(xz.x * 0.55, max(0.0, -xz.y))));
	float foam_hint = smoothstep(0.32, 0.92, activity) * 0.035;
	vec3 body_col = mix(deep_color, shallow_color, shore_prox * 0.70) + vec3(0.24, 0.32, 0.36) * foam_hint;
	float rough = 0.052 + 0.19 * activity;

	if (use_bathymetry) {
		vec2 bath_uv = vec2((xz.x + 140.0) / 280.0, (xz.y + 75.0) / 250.0);
		float in_bounds = step(0.002, bath_uv.x) * step(bath_uv.x, 0.998) * step(0.002, bath_uv.y) * step(bath_uv.y, 0.998);
		if (in_bounds > 0.5) {
			float terrain_y = -3.0 + textureLod(bathymetry_tex, bath_uv, 0.0).b * 5.0;
			float water_depth = max(0.0, -0.32 - terrain_y);
			float shallow_t = 1.0 - smoothstep(0.0, 1.05, water_depth);
			body_col = mix(body_col, vec3(0.036, 0.068, 0.072), shallow_t * 0.78);
			float meniscus = (1.0 - smoothstep(0.0, 0.065, water_depth)) * smoothstep(-0.02, 0.008, water_depth);
			float w_rip = 0.45 + 0.55 * sin(xz.x * 0.65 + xz.y * 0.52 - wind_path_m * 1.8);
			float foam_rim = meniscus * mix(0.25, w_rip, clamp(length(wind_velocity) * 0.8, 0.0, 1.0));
			body_col += vec3(0.28, 0.34, 0.38) * foam_rim * 0.55;
			rough = mix(rough, 0.22, foam_rim);
		}
	}

	vec3 lantern_glint = reflected_light(world_pos, refl_dir, rough);
	vec3 m_dir = normalize(moon_dir);
	float moon_align = max(0.0, dot(refl_dir, m_dir));
	float moon_glint = pow(moon_align, 140.0) * 0.26 + pow(moon_align, 26.0) * 0.032;

	ALBEDO = body_col;
	EMISSION = (lantern_glint + vec3(0.96, 0.80, 0.56) * moon_glint) * (0.35 + 0.65 * fresnel);
	METALLIC = 0.24;
	SPECULAR = 0.82;
	ROUGHNESS = rough;
}
