shader_type spatial;
render_mode unshaded, cull_front, depth_draw_always, shadows_disabled;
#define ADVECTED_COAT
#include "river_paint.gdshaderinc"
#include "liquid_surface.gdshaderinc"
