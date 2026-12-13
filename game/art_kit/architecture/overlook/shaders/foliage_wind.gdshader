shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float drift_m = 0.0;
uniform float wind_strength = 1.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	float weight = smoothstep(0.5, 5.5, VERTEX.y);
	float phase = drift_m * 0.85 + dot(world_origin.xz, vec2(0.37, 0.29));
	float gust = sin(phase + VERTEX.y * 0.45 + VERTEX.x * 0.60);
	float flutter = sin(phase * 2.35 + VERTEX.z * 1.40 + VERTEX.y * 1.15);
	float micro = cos(phase * 4.10 + VERTEX.x * 2.70 - VERTEX.z * 2.10);

	vec2 sway = vec2(
		gust * 0.14 + flutter * 0.045 + micro * 0.015,
		gust * 0.07 - flutter * 0.035 + micro * 0.012
	) * wind_strength * weight;

	VERTEX.x += sway.x;
	VERTEX.z += sway.y;
	VERTEX.y -= length(sway) * 0.08 * weight;
}

void fragment() {
	float stroke = sin(v_world_pos.x * 2.7 + v_world_pos.y * 1.9) * 0.04
				 + cos(v_world_pos.z * 3.1 - v_world_pos.y * 2.4) * 0.03;
	ALBEDO = COLOR.rgb * (0.98 + stroke);
	ROUGHNESS = 0.84;
	SPECULAR = 0.12;
	BACKLIGHT = ALBEDO * 0.22 + vec3(0.03, 0.05, 0.08);
}
