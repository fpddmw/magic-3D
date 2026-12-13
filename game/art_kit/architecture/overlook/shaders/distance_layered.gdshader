shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform float drift_m = 0.0;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
uniform float haze_start = 42.0;
uniform float haze_rate = 0.011;
uniform float haze_max = 0.86;
uniform float fog_low_y = -34.0;
uniform float fog_high_y = -6.0;
uniform float height_fog_strength = 0.72;
uniform float grain_strength = 0.55;
uniform float rim_strength = 0.25;
uniform float window_boost = 2.6;
uniform vec3 key_moon_dir = vec3(-0.10, 0.25, -0.96);
uniform vec3 twilight_dir = vec3(0.28, 0.04, -0.96);
uniform vec3 fog_low_color : source_color = vec3(0.018, 0.036, 0.072);
uniform vec3 fog_high_color : source_color = vec3(0.052, 0.074, 0.128);

varying vec3 point;
varying vec3 n;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 world_n = normalize(n);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - point);
	vec3 moon_n = normalize(key_moon_dir);
	vec3 twi_n = normalize(twilight_dir);

	float grit = texture(stone, UV * 0.32).r;
	float dist = length(CAMERA_POSITION_WORLD - point);
	float haze = clamp((1.0 - exp(-max(0.0, dist - haze_start) * haze_rate)) * haze_max, 0.0, haze_max);
	float low = 1.0 - smoothstep(fog_low_y, fog_high_y, point.y + 0.65 * (grit - 0.5));

	// Cool moonlight diffuse + chiaroscuro indigo ambient floor
	float key = clamp(dot(world_n, moon_n), 0.0, 1.0);
	vec3 lit_env = vec3(0.08, 0.12, 0.20) + vec3(0.32, 0.42, 0.56) * key;

	// Faint warm twilight rim highlight facing/silhouetted against the canyon notch
	float back_twi = pow(clamp(dot(view_dir, -twi_n), 0.0, 1.0), 3.0);
	float graze_twi = clamp(dot(world_n, twi_n), 0.0, 1.0);
	float fresnel = pow(1.0 - clamp(dot(world_n, view_dir), 0.0, 1.0), 2.2);
	float twi_rim = rim_strength * (graze_twi * (0.45 + 0.55 * fresnel) + back_twi * fresnel * 0.75);
	vec3 twilight_rim_col = vec3(0.88, 0.45, 0.20) * twi_rim;

	float grain_mod = mix(1.0, 0.58 + grit * 0.76, grain_strength);
	vec3 shade = COLOR.rgb * lit_env * grain_mod + twilight_rim_col * mix(vec3(1.0), COLOR.rgb, 0.45);

	// Drifting valley mist + distance haze
	float x = point.x - 0.14 * drift_m;
	float mist = sin(0.18 * x + 0.09 * point.z + point.y * 0.42) * 0.055
			   + cos(0.11 * x - point.y * 0.65) * 0.042
			   + sin(0.08 * point.z + 0.16 * x + point.y * 1.1) * 0.030;
	float low_fog = clamp(low * height_fog_strength + low * mist, 0.0, 0.96);
	float fog_blend = clamp(haze + low_fog * (1.0 - haze * 0.5), 0.0, 0.97);
	vec3 fog = mix(fog_high_color, fog_low_color, low);

	vec3 c = mix(shade, fog, fog_blend);

	// Mid/far amber lit cathedral & ward windows as pinpoint embers
	float glass = step(0.956, COLOR.r);
	vec3 glass_col = vec3(1.0, 0.53, 0.18);
	float ember_fade = pow(max(0.0, 1.0 - haze * 0.85), 0.85) * (1.0 - 0.45 * low * height_fog_strength);
	c += glass_col * window_boost * glass * ember_fade * (0.72 + 0.28 * grit);

	ALBEDO = c;
}
