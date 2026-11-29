shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D body_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cleavage_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D optics_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;

#define ICE_RELIEF cleavage_map
const float tile_scale = 1.64;
const float transmission = 0.65;
const float relief_tile = 1.0;
const float relief_gain = 0.64;
const float split_scatter = 0.55;
#include "res://art_kit/media/ice/ice_optics.gdshaderinc"
