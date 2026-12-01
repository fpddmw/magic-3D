shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D body_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D optics_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float tile_scale : hint_range(0.25, 4.0) = 1.25;
uniform float transmission : hint_range(0.0, 1.0) = 0.72;

uniform float edge_frost_gain : hint_range(0.0, 1.0) = 0.0;
#define ICE_EDGE_FROST edge_frost_gain
#define ICE_RELIEF relief_map
const float relief_tile = 2.35;
const float relief_gain = 0.38;
const float split_scatter = 0.32;
#include "res://art_kit/media/ice/ice_optics.gdshaderinc"
