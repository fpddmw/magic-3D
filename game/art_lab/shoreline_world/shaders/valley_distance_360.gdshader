shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D stone_grit : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 twilight_tint : source_color = vec3(0.16, 0.13, 0.20);
uniform vec3 haze_color : source_color = vec3(0.048, 0.070, 0.122);
uniform float wind_drift_m = 0.0;

varying vec3 world_pt;
varying vec3 world_n;

void vertex() {
	world_pt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float grit = texture(stone_grit, UV * 0.36).r;
	float dist = length(CAMERA_POSITION_WORLD - world_pt);
	float haze = 1.0 - exp(-max(0.0, dist - 45.0) * 0.0062);
	float low_mist = 1.0 - smoothstep(-4.0, 10.5, world_pt.y + grit * 1.2);

	vec3 key_dir = normalize(vec3(-0.35, 0.42, 0.84));
	float key = clamp(dot(normalize(world_n), key_dir), 0.0, 1.0);
	float rim = clamp(dot(normalize(world_n), vec3(-0.25, 0.15, -0.95)), 0.0, 1.0);
	float glass = step(0.88, COLOR.r) * step(0.15, COLOR.r - COLOR.b);

	vec3 shade = COLOR.rgb * (vec3(0.16, 0.20, 0.30) + vec3(0.88, 0.58, 0.42) * key + vec3(0.20, 0.25, 0.36) * rim) * (0.58 + grit * 0.62);
	float x = world_pt.x - 0.12 * wind_drift_m;
	float mist_wave = sin(0.08 * x + 0.05 * world_pt.z + world_pt.y * 0.45) * 0.08 + 0.06 * cos(x * 0.05 - world_pt.y * 0.65);

	vec3 valley_fog = mix(twilight_tint, haze_color, low_mist);
	float fog_amt = clamp(haze * 0.68 + low_mist * (0.38 + mist_wave), 0.0, 0.76);
	vec3 col = mix(shade, valley_fog, fog_amt);
	col += vec3(2.6, 1.18, 0.34) * glass * pow(1.0 - haze, 0.65) * (0.75 + 0.25 * grit);
	ALBEDO = col;
}
