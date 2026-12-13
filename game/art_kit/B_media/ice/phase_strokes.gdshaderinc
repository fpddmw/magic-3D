// Fine broken strokes across a closed tube. Coordinate x is distance along
// the spine in metres. The only clock is the advected phase of the sample.
float stroke_band(float d, float width) {
	float aa = clamp(fwidth(d), 0.002, 0.085);
	return 1.0 - smoothstep(width - aa, width + aa, abs(d));
}

vec3 water_pigment(float s, float v, float phase, vec2 noise, float ndv) {
	float x = s - phase;
	float arc = v * TAU;
	float eddy = 0.38 * sin(x * 2.1 + 0.45 * sin(x * 3.7)) + noise.x * 0.12;
	float brush = sin(arc * 6.0 + eddy * 2.6 + sin(x * 3.2 + arc) * 0.55);
	float fleck = smoothstep(-0.4, 0.85, sin(x * 4.4 + arc * 2.0) + noise.y * 0.6);
	float sheen = stroke_band(brush, 0.105) * fleck;
	float hair = stroke_band(sin(arc * 11.0 + x * 1.25 + eddy * 3.1), 0.125);
	float curl = sin(arc * 3.0 + eddy + x * 0.52);
	vec3 blue = mix(vec3(0.002, 0.023, 0.085), vec3(0.008, 0.31, 0.39),
			0.23 + 0.58 * smoothstep(0.34, 0.75, curl) + 0.17 * brush);
	return blue + vec3(0.64, 0.96, 1.0) * (sheen * 0.96 +
			hair * (1.0 - fleck) * 0.42 + pow(1.0 - ndv, 2.4) * 0.56);
}

// Skewed bands cut through one another like chisel marks. Ice is fixed in
// material space and changes with shell thickness, never with scene time.
vec3 ice_pigment(float s, float v, vec2 grain, float rim, float vein) {
	vec2 p = vec2(s * 1.8, v * 5.0);
	p.x += 0.28 * sin(p.y * TAU + 0.65 * s) + 0.11 * grain.x;
	vec2 a = vec2(p.x + 1.3 * p.y, p.x * 1.55 - p.y * 1.4);
	vec2 face = fract(a);
	float chisel = fract(sin(dot(mod(floor(a), vec2(37.0, 29.0)), vec2(11.03, 73.53))) * 341.61);
	float tint = smoothstep(0.18, 0.85, 0.62 * chisel + 0.28 * face.y + 0.17 * grain.y);
	float bevel = stroke_band(face.x - 0.075, 0.036) * (1.0 - smoothstep(0.24, 0.8, face.y));
	vec3 facets = mix(vec3(0.011, 0.08, 0.24), vec3(0.32, 0.84, 0.96), tint);
	return facets + vec3(0.84, 0.97, 1.0) *
			(0.56 * bevel + 0.86 * rim + 0.74 * vein);
}
