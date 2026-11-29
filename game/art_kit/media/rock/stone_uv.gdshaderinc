// Recover metres per UV axis on a face so that long masonry spans retain grain.
vec2 stone_uv(vec2 uv, vec3 view_position) {
    vec2 dx = dFdx(uv);
    vec2 dy = dFdy(uv);
    float det = dx.x * dy.y - dy.x * dx.y;
    if (abs(det) < 1e-12) { return uv; }
    vec3 px = dFdx(view_position);
    vec3 py = dFdy(view_position);
    vec2 metres = vec2(length(px * dy.y - py * dx.y), length(py * dx.x - px * dy.x)) / abs(det);
    return uv * clamp(metres / 1.20, vec2(1.0), vec2(32.0));
}

vec3 stone_normal_layers(sampler2D normal_texture, vec2 uv, float grain_strength) {
    vec2 planes = texture(normal_texture, uv).rg * 2.0 - 1.0;
    vec2 grain = texture(normal_texture, uv * 4.0 + vec2(0.17, 0.31)).rg * 2.0 - 1.0;
    return normalize(vec3(planes + grain * grain_strength, 1.0)) * 0.5 + 0.5;
}
