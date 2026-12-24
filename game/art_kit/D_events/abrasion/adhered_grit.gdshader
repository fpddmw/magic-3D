shader_type spatial;
render_mode unshaded,cull_back,depth_draw_opaque;
#include "../D06_ice_flakes/flight.gdshaderinc"

uniform vec3 key=vec3(-.55,.78,.31);

void vertex(){
	float t,alpha;
	vec3 p=flight(INSTANCE_CUSTOM,MODEL_MATRIX[3].xyz,COLOR,t,alpha);
	age=t;
	visibility=alpha;
	seed=COLOR;
	float a=age*(1.3+13.*seed.r);
	mat2 turn=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	VERTEX.xy=turn*VERTEX.xy;
	NORMAL.xy=turn*NORMAL.xy;
	VERTEX.yz=turn*VERTEX.yz;
	NORMAL.yz=turn*NORMAL.yz;
	VERTEX*=sqrt(visibility);
	MODELVIEW_MATRIX[3]=VIEW_MATRIX*vec4(p,1.);
}

void fragment(){
	vec3 n=mat3(INV_VIEW_MATRIX)*NORMAL;
	vec3 eye=mat3(INV_VIEW_MATRIX)*VIEW;
	float face=max(.0,dot(key,n));
	float rim=pow(1.-abs(dot(n,eye)),3.);
	float glint=pow(max(.0,dot(reflect(-eye,n),normalize(vec3(.28,.89,-.52)))),8.);
	vec3 dark=mix(vec3(.104,.078,.061),vec3(.063,.183,.41),seed.a);
	vec3 bright=mix(vec3(1.04,.86,.62),vec3(.47,1.16,1.97),seed.a);
	vec3 base=mix(dark,bright,face*.79+.21*seed.r);
	base+=bright*((.16+.39*seed.a)*rim+(.79+4.46*seed.a)*glint);
	ALBEDO=pure_clay?vec3(.23+.65*face):base*(.65+.64*seed.g);
}
