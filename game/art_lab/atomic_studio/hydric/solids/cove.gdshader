shader_type spatial;
render_mode specular_disabled, fog_disabled;
uniform bool pure_clay = false;
varying vec3 pos;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(pos.xz);
	float pool = exp(-.016 * r * r);
	float curtain = smoothstep(4., 36., r);
	if (pure_clay) {
		ALBEDO = vec3(.078, .083, .092) * pool + .003 * (1. - curtain);
		EMISSION = vec3(.005, .006, .009);
	} else {
		ALBEDO = vec3(.0006, .0026, .00575) * pool;
		EMISSION = mix(vec3(.0006, .0010, .0021), vec3(.022, .0286, .045), curtain);
	}
}
