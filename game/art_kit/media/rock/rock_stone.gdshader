shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D properties : repeat_enable, filter_linear_mipmap;
uniform bool fresh_split = false;
uniform float relief_strength : hint_range(0.0, 1.0) = 0.66;

void fragment() {
    vec3 maps = texture(properties, UV).rgb;
    ALBEDO = texture(pigment, UV).rgb;
    ROUGHNESS = fresh_split ? maps.g : maps.r;
    AO = fresh_split ? maps.b : 1.0;
    NORMAL_MAP = texture(relief, UV).rgb;
    NORMAL_MAP_DEPTH = relief_strength;
    SPECULAR = 0.30;
}
