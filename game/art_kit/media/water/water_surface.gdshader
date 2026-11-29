shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://art_kit/families/F08_open_veil/veil_response.gdshaderinc"
#include "res://art_kit/families/F08_open_veil/soft_contact.gdshaderinc"

uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D current : repeat_enable, filter_linear_mipmap;
uniform sampler2D shore : repeat_enable, filter_linear_mipmap;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool veil = false;

void vertex() {
    if (veil) {
        VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
        VERTEX += veil_sag(UV2, MODEL_MATRIX);
        float outlet = sin(3.141593 * clamp(UV2.x, 0.0, 1.0));
        VERTEX.y -= pour_fraction * (0.24 + 0.71 * outlet) * max(VERTEX.y, 0.0);
    }
}

void fragment() {
    vec2 uv = veil ? UV2 * vec2(2.0, 1.0) : UV;
    float clock = veil ? flow_offset : TIME;
    vec3 flow = texture(current, uv).rgb;
    vec2 drift = veil ? vec2((flow.x - 0.5) * 0.08, 0.28) : vec2(0.065, 0.033);
    // Advect in two overlapping cycles so a divergent vector field never stretches indefinitely.
    float phase = fract(clock * 0.42);
    vec2 speed = drift + (flow.rg - 0.5) * 0.14;
    vec3 wave = mix(texture(relief, uv + speed * phase).rgb,
        texture(relief, uv + speed * fract(phase + 0.5)).rgb, abs(2.0 * phase - 1.0));
    vec3 glint = texture(shore, uv * 1.6 + drift * clock * 0.22).rgb;
    vec3 facet = normalize(NORMAL + (wave.x - 0.5) * TANGENT + (wave.y - 0.5) * BINORMAL);
    float fresnel = pow(1.0 - clamp(abs(dot(facet, VIEW)), 0.0, 1.0), 4.0);
    float depth_here = -VERTEX.z;
    vec2 shift = vec2(facet.x * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -facet.y) * 0.041 / max(depth_here, 1.0);
    vec2 refracted = clamp(SCREEN_UV + shift, vec2(0.001), vec2(0.999));
    float safe = smoothstep(0.0, 0.18, eye_depth(refracted, INV_PROJECTION_MATRIX) - depth_here);
    vec3 through = textureLod(background, mix(SCREEN_UV, refracted, safe), 0.3).rgb;
    float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - depth_here;
    float foam = smoothstep(0.62, 0.91, flow.b * 0.74 + glint.b * 0.26);
    float thickness = veil ? 0.26 + 0.21 * flow.b : clamp(gap * 0.4, 0.0, 0.84);
    ALBEDO = mix(vec3(0.033, 0.080, 0.084), vec3(0.44, 0.53, 0.52), foam * 0.54 + fresnel * 0.27);
    NORMAL_MAP = wave;
    ROUGHNESS = clamp(0.18 + 0.12 * foam - glint.b * 0.105, 0.045, 0.45);
    SPECULAR = 0.53;
    EMISSION = through * mix(vec3(0.95, 0.98, 0.98), vec3(0.22, 0.54, 0.55), thickness) * (1.0 - fresnel);
    float remain = 1.0;
    if (veil) {
        float drain_order = 0.08 + 0.76 * (1.0 - UV2.y) + 0.16 * flow.b;
        remain = veil_remnant(UV2, flow.b) * smoothstep(pour_fraction - 0.01, pour_fraction + 0.02, drain_order)
            * (1.0 - smoothstep(0.975, 1.0, pour_fraction));
        EMISSION += loaded_selvage(UV2);
    }
    ALPHA = remain * smoothstep(-0.008, 0.075, gap) * (0.83 + 0.15 * fresnel);
}
