shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool clay = true;

void fragment() {
	// A still survey plane. Keep submerged masonry legible at grazing angles.
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 gap = (INV_VIEW_MATRIX * vec4(hit.xyz / max(hit.w, 0.00001) - VERTEX, 0.0)).xyz;
	float depth = max(-gap.y, 0.0);
	float deep = smoothstep(0.06, 2.7, depth);
	vec3 flood = mix(vec3(0.08,0.33,0.35), vec3(0.019,0.12,0.19), deep);
	if (clay) {
		flood = mix(vec3(0.43,0.56,0.61), vec3(0.20,0.30,0.37), deep);
	}
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = mix(flood, clay ? vec3(0.53,0.61,0.65) : vec3(0.22,0.39,0.53),rim * 0.7);
	SPECULAR = 0.26;
	ROUGHNESS = 0.33;
	ALPHA = mix(0.51, 0.98, smoothstep(0.0, 1.85, depth));
}
