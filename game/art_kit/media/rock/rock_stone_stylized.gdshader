shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_roughness : repeat_enable, filter_linear_mipmap;
uniform vec4 worn_edge : source_color = vec4(0.58039, 0.70588, 0.74118, 1.0);
uniform vec4 moss : source_color = vec4(0.09412, 0.16078, 0.12941, 1.0);

void fragment() {
    vec3 pigment = texture(paint, UV).rgb;
    vec3 pack = texture(relief_roughness, UV).rgb;
    float wet = COLOR.g;
    ALBEDO = mix(mix(pigment, worn_edge.rgb, COLOR.r), moss.rgb, wet);
    vec2 slope = pack.rg * 2.0 - 1.0;
    NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
    ROUGHNESS = mix(pack.b, 0.16, wet);
    SPECULAR = mix(0.31, 0.36, wet);
}
