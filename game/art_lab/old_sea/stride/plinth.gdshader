shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// Neutral studio receiver. The slope, height and shadow casters never change.
uniform vec3 centre;
uniform vec3 marble : source_color;
uniform vec3 far_tone : source_color;
uniform vec3 horizon : source_color;
uniform bool show_scale;
uniform bool seamless;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(world.xz - centre.xz);
	float fade = seamless ? smoothstep(.39, 1.54, r) : 0.0;
	vec3 surface = mix(marble, far_tone, smoothstep(.22, 1.51, r));
	vec2 q = world.xz * 2.;
	vec2 lines = abs(fract(q + .5) - .5) / max(fwidth(q), vec2(.0001));
	if (show_scale) {
		surface *= .90 + .10 * smoothstep(.2, 1.2, min(lines.x, lines.y));
	}
	ALBEDO = surface * (1.0 - fade);
	EMISSION = horizon * fade;
	ROUGHNESS = .96;
}
