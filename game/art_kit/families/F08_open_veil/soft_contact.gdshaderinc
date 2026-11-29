uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

float eye_depth(vec2 uv, mat4 inverse_projection) {
    vec4 p = inverse_projection * vec4(uv * 2.0 - 1.0, textureLod(scene_depth, uv, 0.0).r, 1.0);
    return -p.z / p.w;
}
