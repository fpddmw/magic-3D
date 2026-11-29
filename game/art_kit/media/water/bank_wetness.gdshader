shader_type spatial;
render_mode blend_mul, unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D shore : repeat_enable, filter_linear_mipmap;
const float BAND_M = 0.15;
varying vec3 plane_point;
varying vec2 plane_domain;

void vertex() {
    // Project a shallow volume around the pool footprint onto visible opaque faces.
    // The extra coverage accounts for parallax between the waterline and wet band.
    vec3 point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec3 to_eye = CAMERA_POSITION_WORLD - point;
    float expand = BAND_M * (1.0 + min(length(to_eye.xz) / max(abs(to_eye.y), 0.01), 12.0));
    plane_point = point;
    plane_domain = UV;
    VERTEX.xz += (UV * 2.0 - 1.0)
        * expand / max(vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)), vec2(0.001));
}

void fragment() {
    float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
    vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
    vec3 receiver = (INV_VIEW_MATRIX * vec4(p.xyz / p.w, 1.0)).xyz;
    vec3 face = cross(dFdx(receiver), dFdy(receiver));
    float slope = 1.0 - abs(face.y) / max(length(face), 1e-8);
    float height_m = receiver.y - plane_point.y;

    // Invert the UV-to-world footprint Jacobian, independent of mesh scale or yaw.
    vec2 px = dFdx(plane_point.xz), py = dFdy(plane_point.xz);
    float determinant = px.x * py.y - py.x * px.y;
    vec2 delta = receiver.xz - plane_point.xz;
    vec2 du = dFdx(plane_domain), dv = dFdy(plane_domain);
    if (abs(determinant) < 1e-12 || height_m <= 0.0 || height_m >= BAND_M || slope < 0.20) { discard; }
    vec2 local_uv = plane_domain + (du * (delta.x * py.y - delta.y * py.x)
                                    + dv * (px.x * delta.y - px.y * delta.x)) / determinant;
    vec2 grad_u = vec2(du.x * py.y - dv.x * px.y, dv.x * px.x - du.x * py.x) / determinant;
    vec2 grad_v = vec2(du.y * py.y - dv.y * px.y, dv.y * px.x - du.y * py.x) / determinant;
    vec2 outside_m = max(abs(local_uv - 0.5) - 0.5, vec2(0.0)) / max(vec2(length(grad_u), length(grad_v)), vec2(0.001));
    float grain = texture(shore, receiver.xz * 2.7 + receiver.y * 0.34).r;
    float wet = (1.0 - smoothstep(BAND_M * (0.42 + 0.32 * grain), BAND_M, height_m))
        * (1.0 - smoothstep(0.02, BAND_M, length(outside_m))) * smoothstep(0.20, 0.7, slope);
    ALBEDO = vec3(mix(1.0, 0.55, wet));
    ALPHA = 1.0;
}
