shader_type spatial;
// Reconstruct the nearest real surface and blend pigment only where the footprint lands.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform mat4 world_to_decal;
uniform vec4 pigment : source_color = vec4(0.24, 0.17, 0.13, 1.0);
uniform int mark_kind : hint_range(0, 4, 1) = 0;
uniform float strength : hint_range(0, 1) = 0.75;

float hash_cell(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec3 local = (world_to_decal * vec4(world, 1.0)).xyz;
	vec3 surface_normal = normalize(cross(dFdx(world), dFdy(world)));
	if (depth <= 0.0 || any(greaterThan(abs(local), vec3(0.5))) || abs(surface_normal.y) < 0.60) {
		discard;
	}
	vec2 point = 2.0 * local.xz;
	float r = length(point);
	float angle = atan(point.y, point.x + 0.000001);
	float grain = hash_cell(floor(point * 78.0));
	float cracks = 1.0 - smoothstep(0.035, 0.15, abs(sin(angle * 7.0 + sin(r * 13.0) * 0.47)));
	float edge = 1.0 - smoothstep(0.56, 1.00, r + (grain - 0.5) * 0.12);
	float mask = edge * (0.67 + 0.33 * grain);
	if (mark_kind == 1) { mask = edge * cracks; }
	if (mark_kind == 2) { mask = edge * (0.28 + cracks * 0.55 + 0.17 * grain); }
	if (mark_kind == 3) { mask = edge * (0.54 + 0.23 * grain); }
	if (mark_kind == 4) { mask = 1.0 - smoothstep(0.72, 1.00, r); }
	if (mask < 0.002) { discard; }
	ALBEDO = pigment.rgb * (mark_kind == 4 ? .79 : 0.31 + 0.25 * grain);
	ALPHA = mask * strength;
}
