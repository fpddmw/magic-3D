shader_type spatial;

uniform vec4 tone : source_color = vec4(0.48, 0.50, 0.52, 1.0);
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D strata_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float masonry : hint_range(0.0, 1.0) = 1.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world;
varying vec3 outward;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	outward = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// The normal map and masonry relief share a right-handed frame on each face.
	vec3 n = normalize(outward);
	vec3 axis = abs(n);
	bool horizontal = axis.y > max(axis.x, axis.z);
	vec3 u = horizontal ? vec3(1, 0, 0) : (axis.x > axis.z ?
			vec3(0, 0, -sign(n.x)) : vec3(sign(n.z), 0, 0));
	vec3 v = horizontal ? vec3(0, 0, -sign(n.y)) : vec3(0, 1, 0);
	vec2 p = vec2(dot(world, u), dot(world, v));
	vec2 span = horizontal ? vec2(1.64, 0.93) : vec2(1.30, 0.54);
	vec2 cell = p / span;
	cell.x += 0.5 * mod(floor(cell.y), 2.0);
	vec2 id = floor(cell);
	float seed = fract(sin(dot(id, vec2(53.7, 113.1))) * 43758.54);
	vec2 uv = p / 2.7 + masonry * vec2(seed, fract(seed * 7.91));
	// Use the continuous projection for mip selection across the staggered joints.
	vec2 dx = dFdx(p) / 2.7;
	vec2 dy = dFdy(p) / 2.7;
	vec3 scan = textureGrad(rock, uv, dx, dy).rgb;
	vec2 arm = textureGrad(stone_arm, uv, dx, dy).rg;
	vec2 relief = textureGrad(strata_normal, uv, dx, dy).rg * 2.0 - 1.0;
	vec2 fine = textureGrad(strata_normal, uv * 3.7, dx * 3.7, dy * 3.7).rg * 2.0 - 1.0;
	vec2 side = fract(cell) - 0.5;
	vec2 dist = (0.5 - abs(side)) * span;
	float edge = min(dist.x, dist.y);
	float filter_width = clamp(length(fwidth(p)) * 0.35, 0.001, 0.024);
	float joint = smoothstep(0.003 - filter_width, 0.022 + filter_width, edge);
	float lip = (1.0 - smoothstep(0.008, 0.030 + filter_width, edge)) * joint * masonry;
	vec2 lip_slope = dist.x < dist.y ? vec2(sign(side.x), 0) : vec2(0, sign(side.y));
	float grain = dot(scan, vec3(0.2126, 0.7152, 0.0722));
	// Moisture gathers along the two low runs beside the central paving.
	float patina = texture(slate, p * 0.14, 3.5).g;
	float runnel = 1.0 - smoothstep(0.48, 1.55, abs(abs(world.x) - 3.8) + (patina - 0.12) * 15.0);
	float soak = 0.24 + 0.50 * smoothstep(0.096, 0.148, patina) + 0.64 * runnel;
	float film = wetness * min(soak, 1.0) * joint * max(n.y, 0.0);
	vec2 slope = (relief * 0.35 + fine * 0.095) * (1.0 - 0.84 * film) + lip_slope * lip * 0.48;
	vec3 tangent = normalize(u - n * dot(n, u));
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + tangent * slope.x + cross(n, tangent) * slope.y));

	ALBEDO = tone.rgb * (0.27 + 2.8 * mix(vec3(grain), scan, 0.26))
			* mix(1.0, (0.55 + 0.45 * joint) * (0.90 + 0.15 * seed), masonry)
			* (1.0 - 0.34 * film);
	ROUGHNESS = mix(clamp(arm.g, 0.56, 0.95), 0.095, film);
	SPECULAR = mix(0.42, 0.55, film);
	AO = arm.r * mix(1.0, 0.52 + 0.48 * joint, masonry);
	AO_LIGHT_AFFECT = 0.23;
}
