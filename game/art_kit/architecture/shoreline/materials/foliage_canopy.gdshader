shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;

uniform sampler2D foliage_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D foliage_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_scissor : hint_range(0.05, 0.90) = 0.36;
uniform float normal_depth : hint_range(0.0, 1.5) = 0.50;
uniform float dome_normal_preserve : hint_range(0.0, 1.0) = 0.88;
uniform vec3 backlight_tint : source_color = vec3(0.30, 0.36, 0.19);
uniform vec3 wind_velocity = vec3(0.0);
uniform float wind_phase = 0.0;
uniform bool use_instance_tint = false;

varying vec4 inst_tint;

void vertex() {
	inst_tint = INSTANCE_CUSTOM;
	float speed = length(wind_velocity);
	if (speed > 0.001) {
		float flex = COLOR.a;
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float wave = sin(wind_phase * 2.4 + world_pos.x * 1.15 + world_pos.z * 0.92 + world_pos.y * 0.65);
		float gust = cos(wind_phase * 1.5 - world_pos.x * 0.55 + world_pos.z * 0.72) * 0.45 + 0.55;
		vec3 dir = wind_velocity / speed;
		VERTEX += dir * (wave * gust * min(speed, 6.0) * 0.045 * flex);
		VERTEX.y += abs(wave) * 0.015 * min(speed, 6.0) * flex;
	}
}

void fragment() {
	vec4 tex = texture(foliage_albedo, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	// Restore transferred spherical/dome canopy normal on backfaces so crossed cards
	// shade as one coherent volumetric crown rather than flickering flat billboards.
	if (!FRONT_FACING && dome_normal_preserve > 0.5) {
		NORMAL = -NORMAL;
	}

	vec3 tint = COLOR.rgb * 1.14 * (use_instance_tint ? mix(vec3(1.0), inst_tint.rgb, inst_tint.a) : vec3(1.0));
	ALBEDO = tex.rgb * tint;
	METALLIC = 0.0;
	ROUGHNESS = 0.78;
	SPECULAR = 0.24;

	vec3 nm = texture(foliage_normal, UV).rgb;
	if (!FRONT_FACING) {
		nm.xy = vec2(1.0) - nm.xy;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_depth;

	BACKLIGHT = backlight_tint * tex.rgb * tint;
}
