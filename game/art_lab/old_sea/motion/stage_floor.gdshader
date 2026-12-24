shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec3 marble : source_color = vec3(0.69, 0.695, 0.675);
uniform vec3 far_tone : source_color = vec3(0.48, 0.53, 0.55);
uniform vec3 centre;
uniform bool show_scale = true;
uniform bool seamless = false;
uniform vec3 horizon : source_color = vec3(0.74, 0.74, 0.74);
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = distance(at.xz, centre.xz);
	vec2 q = at.xz * 2.0;
	vec2 w = max(fwidth(q), vec2(0.0001));
	vec2 grid = abs(fract(q - vec2(0.5)) - 0.5) / w;
	float line = 1.0 - smoothstep(0.18, 1.12, min(grid.x, grid.y));
	float alpha = show_scale ? 0.075 * (1.0 - smoothstep(0.9, 4.8, r)) : 0.0;
	ALBEDO = mix(marble, far_tone, smoothstep(0.12, 6.5, r)) * (1.0 - alpha * line);
	if (seamless) {
		float fade = smoothstep(4.5, 17.0, r);
		ALBEDO *= 1.0 - fade;
		EMISSION = horizon * fade;
	}
	ROUGHNESS = 0.96;
}
