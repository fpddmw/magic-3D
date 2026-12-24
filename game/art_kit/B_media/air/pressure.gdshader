shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, fog_disabled;
#include "res://art_kit/B_media/matter/volume_bounds.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
uniform float sensitivity = .006;

// The slope of the optical path integral bends the background. Match
// optical sampling to the air mesh. The front has no analytical shape.
void fragment() {
	vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 span=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
	float d=textureLod(scene_depth,SCREEN_UV,0.).r;
	vec4 view=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.);
	if(view.w>0.)span.y=min(span.y,dot(entry-view.xyz/view.w,eye));
	float length_m=max(0.,span.y-span.x);
	int count=min(96,1+int(length_m/(.68*pitch)));
	float ds=length_m/float(count);
	vec3 p=(entry-lower-eye*(span.x+.5*ds))/extent;
	vec3 step_uv=-eye*ds/extent;
	vec4 column=vec4(0.);
	for(int i=0;i<count;i++) {
		vec3 edge=(.5-abs(p-.5))*extent;
		float power=smoothstep(0.,pitch*1.5,min(edge.x,min(edge.y,edge.z)));
		column+=textureLod(occupancy,p,0.)*power;
		p+=step_uv;
	}
	float path=column.w*ds;
	vec2 slope=(mat3(VIEW_MATRIX)*column.xyz).xy*vec2(1.,-1.)*ds*sensitivity;
	vec2 bend=slope/(1.+length(slope));
	float rim=dot(bend,bend);
	if(length_m<=0. || rim<.0001)discard;
	vec2 shift=bend*vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.)*.016;
	vec3 behind=textureLod(background,SCREEN_UV+shift,0.).rgb;
	vec3 pearl=mix(vec3(.24,.46,.76),vec3(1.,.85,.65),smoothstep(-6.,6.,path));
	ALBEDO=pure_clay ? vec3(.61+.31*sign(path)) : behind+pearl*rim*rim*1.46;
	ALPHA=pure_clay ? .84*rim : smoothstep(.0,.18,rim);
}
