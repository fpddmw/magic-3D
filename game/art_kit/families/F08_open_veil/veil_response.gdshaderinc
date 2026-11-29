// support_load is already gated by the carrier's independent support readout.
#include "res://art_kit/deformation/surface_offset.gdshaderinc"
uniform float support_load : hint_range(0.0, 1.0) = 0.0;
uniform float closure = 0.0;
uniform float erosion_threshold = 0.0;
uniform float weave_tension = 1.0;
uniform float art_clock = 0.0;
uniform float flow_offset = 0.0;
uniform float pour_fraction : hint_range(0.0, 1.0) = 0.0;

vec3 veil_sag(vec2 domain, mat4 model) {
    if (support_load <= 0.0) { return vec3(0.0); }
    float drop = -0.36 * support_load * sin(3.141593 * clamp(domain.x, 0.0, 1.0))
        * smoothstep(0.0, 0.78, domain.y);
    return inverse(mat3(model)) * vec3(0.0, drop, 0.0);
}

vec3 loaded_selvage(vec2 domain) {
    vec2 rim = min(domain, 1.0 - domain);
    float thread = exp(-min(rim.x * 205.0, rim.y * 130.0));
    return support_load * thread * vec3(0.85, 0.57, 0.32);
}

float veil_remnant(vec2 domain, float grain) {
    float seam = min(abs(domain.x - 0.31), abs(domain.x - 0.66));
    float order = 0.32 * grain + 0.37 * (1.0 - domain.y) + 0.31 * min(1.0, seam * 5.8);
    return smoothstep(erosion_threshold - 0.045, erosion_threshold + 0.018, order)
        * (1.0 - smoothstep(0.89, 1.0, closure));
}
