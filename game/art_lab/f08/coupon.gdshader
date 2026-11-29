shader_type spatial;
#include "res://art_kit/deformation/surface_offset.gdshaderinc"

varying vec3 local_position;
void vertex() {
    VERTEX += surface_offset(VERTEX, MODEL_MATRIX);
    local_position = VERTEX;
}
void fragment() {
    // A neutral ruled surface makes the local displacement legible at grazing angles.
    vec2 grid = abs(fract(local_position.xy * 8.0 - 0.5) - 0.5) / max(fwidth(local_position.xy * 8.0), vec2(0.001));
    float line = 1.0 - smoothstep(0.2, 1.2, min(grid.x, grid.y));
    ALBEDO = mix(vec3(0.14, 0.155, 0.165), vec3(0.25), line * 0.5);
    ROUGHNESS = 0.92;
}
