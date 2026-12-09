shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
#include "res://art_kit/A_carriers/F08_open_veil/veil_response.gdshaderinc"
#include "res://art_kit/A_carriers/F08_open_veil/soft_contact.gdshaderinc"
#include "res://art_kit/B_media/thermal/flipbook.gdshaderinc"
#include "res://art_kit/B_media/thermal/blackbody.gdshaderinc"

uniform sampler2D flame_frames : repeat_disable, filter_linear_mipmap;
uniform sampler2D ember_bed : repeat_enable, filter_linear_mipmap;
instance uniform float raised_wick : instance_index(2) = 0.0;
uniform float wick_opening = 1.0;
varying vec2 rising_domain;
varying float carrier_rise;

void vertex() {
    VERTEX += surface_offset(VERTEX, MODEL_MATRIX) + veil_sag(UV2, MODEL_MATRIX);
    vec3 world_offset = mat3(MODEL_MATRIX) * VERTEX;
    vec2 span = MODEL_MATRIX[0].xz;
    vec2 across = length(span) > 0.01 ? normalize(span) : vec2(0.0, 1.0);
    float scale_m = (length(MODEL_MATRIX[0].xyz) + length(MODEL_MATRIX[1].xyz)) * 0.5;
    rising_domain = vec2(dot(world_offset.xz, across), world_offset.y) / max(scale_m, 0.01);
    carrier_rise = abs(normalize(MODEL_MATRIX[1].xyz).y);
    if (raised_wick > 0.5) {
        vec3 root = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
        vec3 view_right = INV_VIEW_MATRIX[0].xyz;
        vec3 right = normalize(vec3(view_right.x, 0.0, view_right.z) + vec3(0.00001, 0.0, 0.0));
        float height = 1.0 - UV.y;
        float curl = sin(height * 4.5 - flow_offset * 3.3 + COLOR.r * 23.0) * height * height;
        float reveal = smoothstep(0.0, 0.75, wick_opening);
        vec3 growth = vec3(0.0, height * (0.50 + 1.36 * COLOR.g), 0.0);
        growth += right * ((UV.x - 0.5) * (1.0 + COLOR.b * 0.94) + 0.13 * curl);
        VERTEX = (inverse(MODEL_MATRIX) * vec4(root + growth * scale_m * reveal, 1.0)).xyz;
    }
}

void fragment() {
    vec4 bed = texture(ember_bed, UV2 * vec2(2.4, 1.1));
    float visibility = veil_remnant(UV2, bed.b);
    float contact = smoothstep(-0.008, 0.135, eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z);
    ALBEDO = vec3(0.030, 0.024, 0.024);
    ROUGHNESS = 0.96;
    float alpha;
    if (raised_wick > 0.5) {
        float phase = flow_offset * (9.0 + COLOR.g * 3.0) + 16.0 * COLOR.r;
        vec2 uv = vec2(COLOR.b < 0.5 ? UV.x : 1.0 - UV.x, UV.y);
        vec3 flame = read_frames(flame_frames, uv, phase);
        EMISSION = fire_radiance(flame.g);
        alpha = smoothstep(0.045, 0.82, flame.r) * (1.0 - smoothstep(0.63 + 0.10 * flame.g, 0.93, uv.y));
    } else {
        // Upright sections transmit a second layer of rolling fire. Flat support
        // retains only the dark ember film beneath its free-standing tongues.
        float vertical = 1.0 - abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
        float upright = smoothstep(0.37, 0.86, min(carrier_rise, vertical));
        vec2 cell = rising_domain / vec2(1.72, 2.15);
        float rise = cell.y - 0.13 * flow_offset + 0.17 * sin(cell.x * 2.8);
        vec2 uv = vec2(fract(cell.x + 0.45), 1.0 - fract(rise));
        vec3 body = read_frames(flame_frames, uv, flow_offset * 8.7 + floor(cell.x + 0.45) * 4.2);
        float sheet = upright * (1.0 - smoothstep(0.64, 0.92, uv.y)) * smoothstep(0.03, 0.88, body.r);
        float pulse = 0.87 + 0.13 * sin(flow_offset * 4.0 + UV2.x * 18.0);
        EMISSION = fire_radiance(max(body.g * sheet, bed.a * pulse * 0.82))
            + loaded_selvage(UV2) * vec3(0.65, 0.18, 0.05);
        alpha = 0.105 + 0.39 * bed.a + 0.40 * sheet + 0.035 * support_load;
    }
    ALPHA = visibility * contact * alpha;
}
