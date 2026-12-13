shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://art_kit/D_events/D03_surface_film/wet_contact.gdshaderinc"
varying vec3 receiver_position;

void vertex() {
    receiver_position = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

uniform sampler2D painted_stone : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap;
uniform vec4 abrasion : source_color = vec4(0.455, 0.535, 0.565, 1.0);
uniform vec4 crevice : source_color = vec4(0.125, 0.161, 0.132, 1.0);

void fragment() {
    vec4 paint = texture(painted_stone, UV);
    vec4 tool = texture(relief, UV);
    float moss = max((1.0 - smoothstep(0.26, 0.50, tool.a)), COLOR.g * (1.0 - smoothstep(0.35, 0.91, paint.a)));
    vec3 pigment = paint.rgb * mix(0.89, 1.11, COLOR.b);
    vec3 glaze = mix(mix(pigment, abrasion.rgb, COLOR.r * 0.24), crevice.rgb, moss * 0.37);
    float peak = min(max(max(glaze.r, glaze.g), glaze.b), 0.31854);
    ALBEDO = clamp(glaze, vec3(min(peak * 0.75, peak * 0.61 + 0.0014)), vec3(peak));
    NORMAL_MAP = tool.rgb;
    NORMAL_MAP_DEPTH = 1.05;
    ROUGHNESS = mix(mix(tool.a, min(tool.a, 0.72), COLOR.r), min(tool.a, 0.30), moss);
    SPECULAR = mix(0.18, 0.36, moss);
    AO = paint.a;
    METALLIC = 0.0;
    if (film_enabled) {
        vec2 film = water_film(receiver_position, tool.a, (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).y);
        ALBEDO *= mix(vec3(1.), vec3(.44,.54,.63), film.x);
        NORMAL_MAP_DEPTH *= 1. - .72*film.y;
        ROUGHNESS = mix(ROUGHNESS, .15, film.y);
        SPECULAR = mix(SPECULAR, .50, film.x);
        CLEARCOAT = film.y * .39;
        CLEARCOAT_ROUGHNESS = .14;
    }
}
