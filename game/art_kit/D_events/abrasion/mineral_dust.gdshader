shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never;
#include "../D06_ice_flakes/flight.gdshaderinc"
#include "surface_noise.gdshaderinc"

uniform bool advected=false;
varying float height;
void vertex(){
	float t,alpha;
	vec3 p=flight(INSTANCE_CUSTOM,MODEL_MATRIX[3].xyz,COLOR,t,alpha);
	if(advected){
		p=MODEL_MATRIX[3].xyz;
		alpha=(1.-smoothstep(.47,1.,t))*smoothstep(-.004,.012,p.y-bed)*step(.0001,INSTANCE_CUSTOM.a);
	}
	seed=COLOR;
	age=t;
	visibility=alpha;
	width=length(MODEL_MATRIX[0].xyz);
	vec2 uv=(mat3(VIEW_MATRIX)*INSTANCE_CUSTOM.xyz).xy;
	float angle=atan(uv.y+1.e-5,uv.x)+(.5-seed.x)*(.98+age*2.);
	vec2 axis=vec2(cos(angle),sin(angle));
	vec2 size=vec2(.93+min(1.,length(uv)*.15),.52+.27*seed.x);
	VERTEX.xy=mat2(axis,vec2(-axis.y,axis.x))*(VERTEX.xy*size)*width*(.52+age*1.38)*step(.0001,visibility);
	height=p.y-bed+INV_VIEW_MATRIX[1].y*VERTEX.y+INV_VIEW_MATRIX[0].y*VERTEX.x;
	MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),VIEW_MATRIX*vec4(p,1.));
}

void fragment(){
	vec2 q=UV*2.-1.;
	vec2 p=q+17.3*seed.rb;
	float swirl=mottling(p*2.8-age*.34);
	float tufts=mottling((p+vec2(swirl*.49,age*.29))*vec2(5.4,7.1));
	float fleck=mottling(p*vec2(23.,31.)+.27*tufts);
	float density=smoothstep(.19,.78,.46*swirl+.41*tufts+.13*fleck);
	float edge=1.-smoothstep(.09,1.,length(q)+.3*(tufts-.5));
	float lit=.28+.69*tufts+.22*fleck;
	vec3 hue=mix(vec3(.76,.64,.48),vec3(.51,.82,1.21),seed.a);
	ALBEDO=pure_clay?vec3(.72):hue*lit;
	ALPHA=visibility*edge*density*smoothstep(.0,.04,height)*(.072+.139*seed.g);
}
