shader_type spatial;
render_mode unshaded, cull_disabled;

// An opaque, wind-bent mantle also contributes its hot core to probe captures.
varying float height;
varying float azimuth;
varying float phase;

void vertex() {
	height = UV.y;
	azimuth = UV.x * 6.283185;
	phase = dot(MODEL_MATRIX[3].xz, vec2(1.72, 0.83));
	float t = TIME * 3.1 + phase;
	float ripple = sin(t - height * 7.0 + azimuth) + 0.45 * sin(1.7 * t - height * 9.0);
	VERTEX.x += height * height * (0.035 + 0.053 * ripple);
	VERTEX.z += height * height * 0.043 * sin(t * 0.91 + height * 6.0);
	VERTEX.y *= 1.0 + height * 0.10 * sin(t * 1.37 + azimuth);
}

void fragment() {
	float lick = height + 0.14 * sin(azimuth * 3.0 - height * 5.0 + TIME * 3.1 + phase);
	float core = (1.0 - smoothstep(0.15, 0.64, lick)) * smoothstep(0.0, 0.15, height);
	vec3 amber = mix(vec3(1.95, 0.36, 0.023), vec3(0.86, 0.066, 0.008), smoothstep(0.38, 1.0, lick));
	ALBEDO = mix(amber, vec3(5.7, 2.45, 0.42), core);
}
