shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled;

// WorldLaw / external physical flow drivers only -- strictly ZERO hardcoded TIME!
uniform float flow_speed = 0.95;
uniform float flow_path_m = 0.0;

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	if (abs(flow_speed) < 0.001) {
		ALPHA = 0.0;
		discard;
	}
	float side = min(UV.x, 1.0 - UV.x);
	float edge_mask = smoothstep(0.0, 0.14, side);
	float s = UV.y - flow_path_m * 2.4;

	float ribbon1 = vnoise2(vec2(UV.x * 11.0, s * 6.5));
	float ribbon2 = vnoise2(vec2(UV.x * 21.0 + 3.1, s * 11.0));
	float streak = smoothstep(0.36, 0.84, ribbon1 * 0.65 + ribbon2 * 0.35);

	float lip_foam = (1.0 - smoothstep(0.0, 0.14, UV.y)) * (0.45 + 0.55 * ribbon1);
	float splash_foam = smoothstep(0.72, 1.0, UV.y) * (0.40 + 0.60 * ribbon2);
	float foam = clamp(streak * 0.58 + lip_foam * 0.52 + splash_foam * 0.85, 0.0, 1.0);

	vec3 jade_core = vec3(0.015, 0.065, 0.085);
	vec3 froth_col = vec3(0.52, 0.62, 0.68);
	ALBEDO = mix(jade_core, froth_col, foam * 0.84);
	BACKLIGHT = ALBEDO * 0.45;
	ROUGHNESS = 0.14 + 0.24 * foam;
	SPECULAR = 0.65;
	ALPHA = clamp(edge_mask * (0.58 + 0.38 * foam), 0.0, 0.94);
}
