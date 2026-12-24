shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "surface_noise.gdshaderinc"

uniform float clock_s;
uniform float lifetime_s;
uniform bool pure_clay;
varying flat vec4 stroke;
varying flat float opacity;
varying vec2 ground;
void vertex(){
	stroke=INSTANCE_CUSTOM;
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	float t=(clock_s-stroke.w)/lifetime_s;
	opacity=(1.-smoothstep(.42,1.,t))*(stroke.w>0.?1.:0.);
}
void fragment(){
	vec2 uv=UV*2.-1.;
	float grain=mottling(ground*165.);
	float dust=mottling(ground*52.+3.55);
	float wear=smoothstep(.09,.64,grain+stroke.x*.42);
	float edge=1.-smoothstep(.24,.98,dot(uv,uv)+.45*(dust-.5));
	float groove=abs(uv.y+.16*sin(20.*ground.x+stroke.x*6.)+.09*(grain-.5));
	float vein=1.-smoothstep(.015,.12+fwidth(groove),groove);
	float tint=stroke.z;
	vec3 scoured=mix(vec3(.155,.126,.098),vec3(.053,.192,.259),tint);
	vec3 fresh=mix(vec3(.61,.53,.373),vec3(.464,.864,1.24),tint);
	vec3 result=mix(scoured*(.47+.87*grain),fresh,vein*wear*.68);
	ALBEDO=pure_clay?vec3(.5+.35*vein):result;
	ALPHA=opacity*edge*stroke.y*(.069+.123*wear+.174*vein);
}
