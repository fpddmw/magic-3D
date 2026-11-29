shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;
#include "res://art_kit/deformation/surface_offset.gdshaderinc"

uniform sampler2D crack_mask : repeat_disable, filter_linear_mipmap;
uniform vec3 tangent_u;
uniform vec3 tangent_v;
uniform vec3 face_normal;
uniform float load_ratio;
uniform float diameter_m = 2.0;
varying vec3 offset_m;
varying vec3 surface_normal;

void vertex() {
    surface_normal = MODEL_NORMAL_MATRIX * NORMAL;
    offset_m = mat3(MODEL_MATRIX) * (VERTEX - surface_region.xyz);
    VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
}

void fragment() {
    vec2 uv = vec2(dot(offset_m, tangent_u), -dot(offset_m, tangent_v)) / diameter_m + 0.5;
    float ink = texture(crack_mask, uv).r;
    float support = 1.0 - smoothstep(0.38, 0.62, abs(dot(offset_m, face_normal)) / diameter_m);
    float stress = smoothstep(0.025, 0.63, ink) * load_ratio * support;
    ALBEDO = mix(vec3(0.72, 0.32, 0.10), vec3(3.4, 2.1, 0.95), ink);
    ALPHA = stress * smoothstep(-0.08, 0.27, dot(normalize(surface_normal), face_normal));
}
