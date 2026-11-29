shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D properties : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool fresh_split = false;
uniform float relief_strength : hint_range(0.0, 1.0) = 0.66;

#include "res://art_kit/media/rock/stone_uv.gdshaderinc"

void fragment() {
    // Each face binds its own matching albedo, OpenGL normal and linear ORM.
    vec2 uv = stone_uv(UV, VERTEX);
    vec3 orm = texture(properties, uv).rgb;
    NORMAL_MAP = stone_normal_layers(relief, uv, fresh_split ? 0.16 : 0.33);
    NORMAL_MAP_DEPTH = relief_strength;
    ALBEDO = texture(pigment, uv).rgb;
    ROUGHNESS = orm.g;
    AO = orm.r;
    SPECULAR = fresh_split ? 0.43 : 0.34;
}
