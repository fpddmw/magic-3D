// The lobes and their motion are photographed-style ImageGen frames. Data textures are linear.
vec2 frame_uv(vec2 uv, float frame) {
    vec2 tile = vec2(mod(frame, 4.0), floor(frame * 0.25));
    return (tile + clamp(uv, vec2(0.002), vec2(0.998))) * 0.25;
}

vec3 read_frames(sampler2D atlas, vec2 uv, float phase) {
    float f = mod(phase, 16.0);
    vec3 a = texture(atlas, frame_uv(uv, floor(f))).rgb;
    vec3 b = texture(atlas, frame_uv(uv, mod(floor(f) + 1.0, 16.0))).rgb;
    return mix(a, b, smoothstep(0.0, 1.0, fract(f)));
}
