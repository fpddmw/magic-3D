// Linear RG/B field interpolation. The baked guard band isolates mip footprints.
vec3 fluid_frame(sampler2D atlas, vec2 uv, float index) {
    vec2 cell = vec2(mod(index, 8.0), floor(index / 8.0));
    return texture(atlas, (cell + clamp(uv, vec2(0.012), vec2(0.988))) / 8.0).rgb;
}
vec3 fluid_sample(sampler2D atlas, vec2 uv, float frame) {
    float current = floor(mod(frame, 64.0));
    return mix(fluid_frame(atlas, uv, current), fluid_frame(atlas, uv, mod(current + 1.0, 64.0)), fract(frame));
}
