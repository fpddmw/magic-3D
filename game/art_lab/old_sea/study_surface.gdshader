shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform bool clay = true;
uniform bool show_datum = true;
uniform int group = 0;
uniform vec3 tint : source_color = vec3(0.82, 0.79, 0.72);

varying vec3 survey_point;
varying float slope;

void vertex() {
	survey_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 p = survey_point;
	vec3 plaster = vec3(0.76, 0.75, 0.72);
	vec3 base = clay ? plaster : tint;
	float lightness = UV.x;
	if (group == 1) {
		// The trail lives on the bed itself. Its edges cannot hold a player up.
		float path = 1.0 - smoothstep(1.65, 2.25, UV.x);
		float rock = 1.0 - smoothstep(0.80, 0.967, slope);
		float bank = 1.0 - smoothstep(2.2, 5.8, UV.y);
		float shore = 1.0 - smoothstep(0.1, 1.25, p.y);
		float patch = 0.5 + 0.23 * sin(p.x * 0.046 + p.z * 0.061) + 0.22 * sin(p.z * 0.108 - p.x * 0.025);
		base = clay ? plaster * 0.91 : mix(tint, vec3(0.20, 0.27, 0.19), patch);
		base = mix(base, clay ? plaster * 0.74 : vec3(0.34,0.32,0.27), rock);
		base = mix(base, clay ? plaster * 0.68 : vec3(0.18,0.23,0.22), max(shore,bank) * 0.75);
		base = mix(base, clay ? plaster * 0.64 : vec3(0.63,0.53,0.38), path);
		lightness = 1.0;
	}
	if (group == 2 || group == 1) {
		// A fixed geological datum on exposed slopes and outcrops.
		float datum = 1.0 - smoothstep(0.38, 0.57, abs(p.y - 16.0));
		if (group == 1) {
			datum *= 1.0 - smoothstep(0.92,0.976,slope);
		}
		base = mix(base, vec3(0.99,0.968,0.89), datum);
	}
	if (clay) {
		lightness = mix(1.0, lightness, 0.52);
	}
	if (show_datum && group == 0 && p.y < 0.0) {
		lightness *= 0.46;
	}
	ALBEDO = base * lightness;
	ROUGHNESS = 0.92;
	SPECULAR = 0.14;
}
