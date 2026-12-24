shader_type spatial;
render_mode diffuse_burley, cull_disabled;

// Linear RGB and the original parameter of a Blender point-attribute ramp.
// The exported vertex colours remain available to ordinary glTF viewers.
uniform vec4 stops[16];
uniform int count;

void fragment() {
	float x = UV2.x;
	float edge = min(0.5, fwidth(x)) * 0.45;
	vec3 shade = stops[0].rgb;
	for (int i = 1; i < count; ++i) {
		vec4 a = stops[i - 1];
		vec4 b = stops[i];
		float width = max(0.00001, b.w - a.w);
		float extent = max(0.0, edge - 0.5 * width);
		float part = clamp((x - a.w + extent) / (width + 2.0 * extent), 0.0, 1.0);
		shade += (b.rgb - a.rgb) * part;
	}
	ALBEDO = shade;
	ROUGHNESS = 0.78;
	SPECULAR = 0.25;
}
