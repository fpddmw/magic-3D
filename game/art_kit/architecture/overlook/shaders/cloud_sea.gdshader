shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform float drift_m = 0.0;
uniform vec3 abyss_color : source_color = vec3(0.026, 0.048, 0.092);
uniform vec3 crest_color : source_color = vec3(0.165, 0.215, 0.305);
uniform vec3 twilight_tint : source_color = vec3(0.42, 0.22, 0.22);

varying vec2 world_xz;

float hash2(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1087, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise2(p);
		p = mat2(vec2(1.82, 0.78), vec2(-0.74, 1.88)) * p + vec2(11.3, 27.9);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 flow_a = world_xz * 0.016 + vec2(-drift_m * 0.014, drift_m * 0.008);
	vec2 flow_b = world_xz * 0.031 + vec2(-drift_m * 0.022, -drift_m * 0.006);

	float n_a = fbm2(flow_a);
	float n_b = fbm2(flow_b + vec2(n_a * 1.35));
	float billow = clamp(mix(n_a, n_b, 0.45), 0.0, 1.0);

	float v_height = clamp(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
	float crest_factor = smoothstep(0.22, 0.84, mix(v_height, billow, 0.58));

	vec3 mist_col = mix(abyss_color, crest_color, crest_factor);

	// Subtle warm twilight sheen toward +X/-Z canyon horizon gap
	vec2 dir_xz = normalize(world_xz + vec2(1e-4));
	vec2 twi_xz = normalize(vec2(0.32, -0.94));
	float gap_align = smoothstep(-0.15, 0.88, dot(dir_xz, twi_xz));
	float dist_factor = smoothstep(45.0, 260.0, length(world_xz));
	mist_col = mix(mist_col, twilight_tint, gap_align * dist_factor * crest_factor * 0.55);

	// Smooth radial fade at outer sea perimeter (no hard plane border)
	float edge_fade = 1.0 - smoothstep(290.0, 415.0, length(world_xz));
	float density = mix(0.62, 0.94, billow);

	ALBEDO = mist_col;
	ALPHA = edge_fade * density;
}
