shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D substrate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_orm : repeat_enable, filter_linear_mipmap;
uniform sampler2D wet_orm : repeat_enable, filter_linear_mipmap;
uniform sampler2D coverage : repeat_disable, filter_linear_mipmap;

#include "res://art_kit/media/rock/stone_uv.gdshaderinc"

// Tiled masonry carries metre UVs. An optional local XZ footprint places one film across the deck.
instance uniform vec4 film_xz_rect = vec4(0.0);
varying vec2 film_uv;

void vertex() {
    film_uv = film_xz_rect.z > 0.0 && film_xz_rect.w > 0.0
        ? (VERTEX.xz - film_xz_rect.xy) / film_xz_rect.zw : UV;
}

void fragment() {
    vec2 uv = stone_uv(UV, VERTEX);
    vec3 dry = texture(stone_orm, uv).rgb;
    float wet = texture(coverage, film_uv).a;
    ALBEDO = texture(substrate, uv).rgb;
    ALBEDO *= mix(1.0, 0.42, wet);
    ROUGHNESS = mix(dry.g, clamp(texture(wet_orm, film_uv).g, 0.08, 0.14), wet);
    AO = dry.r;
    NORMAL_MAP = stone_normal_layers(stone_normal, uv, 0.33);
    NORMAL_MAP_DEPTH = mix(0.66, 0.28, wet);
    SPECULAR = mix(0.34, 0.35355, wet);
}
