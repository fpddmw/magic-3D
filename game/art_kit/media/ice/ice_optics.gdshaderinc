// Positive values override the pivot-centred convex slab estimate on offset meshes.
uniform float slab_thickness_m : hint_range(0.0, 4.0) = 0.0;
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
    vec2 uv = UV * tile_scale;
    vec2 slope = (texture(ICE_RELIEF, uv * relief_tile).rg * 2.0 - 1.0) * relief_gain;
    vec3 facet = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
    float ndv = clamp(dot(facet, VIEW), 0.0, 1.0);
    float cos_inside = sqrt(1.0 - (1.0 - ndv * ndv) / (1.31 * 1.31));
    vec2 tangent_ray = vec2(dot(VIEW, TANGENT), -dot(VIEW, BINORMAL)) / (1.31 * cos_inside);

    // Ray length in metres. A narrow edge or chip gives a shorter chord than a block.
    float span = 2.0 * abs(dot(VERTEX - NODE_POSITION_VIEW, NORMAL));
    float thickness = slab_thickness_m > 0.0 ? slab_thickness_m : clamp(span, 0.012, 3.0);
    float path_m = thickness / cos_inside;
    vec3 attenuation = exp(-vec3(2.25, 0.76, 0.25) * path_m);

    float frost = smoothstep(0.18, 0.83, texture(optics_map, uv * 2.35).g);
    float frost_island = textureLod(optics_map, uv * 0.74, 4.0).g;
    frost *= smoothstep(0.015, 0.26, frost_island);
    #ifdef ICE_EDGE_FROST
    float edge_grain = 0.07 + 0.84 * smoothstep(0.12, 0.57, frost_island);
    frost = max(frost, ICE_EDGE_FROST * COLOR.r * edge_grain);
#endif
    float layer_scale = smoothstep(0.0, 0.35, thickness);
    vec2 crack_uv = uv - tangent_ray * mix(0.008, 0.043, layer_scale);
    vec2 bubble_uv = uv - tangent_ray * mix(0.023, 0.125, layer_scale);
    float fissure = texture(optics_map, crack_uv).b;
    float bubbles = texture(optics_map, bubble_uv).r;
    float scatter = clamp(fissure * split_scatter + bubbles * 0.43, 0.0, 0.80);
    float grazing = pow(1.0 - ndv, 5.0);
    vec3 body = texture(body_map, crack_uv).rgb;
    float through = mix(transmission, 0.26, frost) * (1.0 - scatter) * (1.0 - grazing);

    vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
    vec2 tap = clamp(SCREEN_UV + facet.xy * aspect * min(path_m, 0.85) * 0.06 / max(-VERTEX.z, 0.35),
                     vec2(0.001), vec2(0.999));
    vec4 behind = INV_PROJECTION_MATRIX * vec4(tap * 2.0 - 1.0, textureLod(opaque_depth, tap, 0.0).r, 1.0);
    tap = mix(SCREEN_UV, tap, smoothstep(0.0, 0.08, VERTEX.z - behind.z / behind.w));
    EMISSION = textureLod(background, tap, 1.8 * frost).rgb * attenuation * through;
    vec3 interior = vec3(0.011, 0.095, 0.19) * (1.0 - exp(-path_m)) + body * 0.24;
    ALBEDO = mix(interior + scatter * vec3(0.42, 0.63, 0.69), vec3(0.61, 0.76, 0.80), frost * 0.70);
    BACKLIGHT = (0.02 + 0.12 * grazing) * attenuation * vec3(0.68, 0.90, 1.0);
    NORMAL_MAP = vec3(slope * 0.5 + 0.5, 1.0);
    SPECULAR = 0.335;
    ROUGHNESS = mix(0.06, 0.58, frost);
    CLEARCOAT = 0.88 * (1.0 - frost);
    CLEARCOAT_ROUGHNESS = 0.08;
}
