shader_type fog;

uniform float density = 0.046;
uniform vec4 dust_color : source_color = vec4(0.61961, 0.67059, 0.69804, 1.0);
uniform float edge_fade = 0.64;
uniform vec3 radii = vec3(4.1, 2.5, 3.05);

void fog() {
	vec3 local = (WORLD_POSITION - OBJECT_POSITION) / radii;
	float normalized_radius_squared = dot(local, local);
	// Keep the authored ellipsoid and its edge falloff inside the dispatch box.
	if (normalized_radius_squared < 1.0) {
		float radius = sqrt(normalized_radius_squared);
		float gradient = length(local / radii);
		float half_width = min(radii.x, min(radii.y, radii.z));
		float inner_distance = clamp(radius * (1.0 - radius) / max(gradient * half_width, 0.000001), 0.0, 1.0);
		DENSITY = density * pow(inner_distance, edge_fade);
		ALBEDO = dust_color.rgb;
	}
}
