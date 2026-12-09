shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
#include "res://art_kit/B_media/thermal/blackbody.gdshaderinc"
#include "res://art_kit/B_media/thermal/fluid_atlas.gdshaderinc"
uniform sampler2D combustion : repeat_disable, filter_linear_mipmap;
instance uniform float strength = 1.0;
instance uniform float frame = 0.0;
instance uniform vec3 drift = vec3(0.0);

void vertex() {
    // A plume rooted in its fuel bed. Project its buoyant axis onto the
    // camera plane, retaining thickness when seen from above.
    vec3 eye = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
    vec3 up = normalize(MODEL_MATRIX[1].xyz);
    vec3 right = cross(up, eye);
    right = length(right) > 0.05 ? normalize(right) : INV_VIEW_MATRIX[0].xyz;
    vec3 rise = normalize(mix(up, normalize(cross(eye, right)), 0.71));
    float h = 1.0 - UV.y;
    vec3 offset = right * VERTEX.x * length(MODEL_MATRIX[0].xyz)
        + rise * VERTEX.y * length(MODEL_MATRIX[1].xyz) * (0.30 + 0.70 * strength)
        + drift * h * h;
    MODELVIEW_MATRIX = VIEW_MATRIX;
    VERTEX = MODEL_MATRIX[3].xyz + offset;
}

void fragment() {
    vec3 field = fluid_sample(combustion, UV, frame);
    float density = smoothstep(0.012, 0.79, field.r);
    float heat = clamp(0.12 + field.g * 0.42 + field.r * 0.14 - field.b * 0.03, 0.0, 1.0);
    ALBEDO = fire_radiance(heat) * mix(0.38, 0.90, strength);
    ALPHA = density * strength;
}
