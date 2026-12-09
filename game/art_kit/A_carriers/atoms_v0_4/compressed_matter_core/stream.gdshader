shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
#include "res://art_kit/B_media/thermal/fluid_atlas.gdshaderinc"
#include "res://art_kit/B_media/thermal/blackbody.gdshaderinc"
uniform sampler2D atlas : repeat_disable,filter_linear_mipmap;
uniform float seconds=0.;
uniform float temperature=2400.;
uniform float melt_nucleation=0.;
uniform float degenerate_crush=0.;
uniform float redshift_quench=0.;
uniform float horizon_closure=0.;
varying float seed;

vec3 path(float u,float i) {
	float base=i*2.39996+seconds*(.32+.014*i);
	float a=base+u*(.94+.31*mod(i,4.))+.15*sin(7.*u+i);
	float r=1.+.44*degenerate_crush+.24*sin(4.*u+i)+.17*u;
	vec3 v=vec3(r*cos(a),-.40+.16*sin(i)+u*(1.55+.34*sin(i*1.3)),r*sin(a));
	float t=degenerate_crush*.86*sin(i*1.6);
	v.xy=mat2(vec2(cos(t),sin(t)),vec2(-sin(t),cos(t)))*v.xy;
	v+=.19*vec3(sin(9.*u+i),sin(11.*u+i*.4),cos(9.*u+i*.8))*sin(PI*u);
	return v;
}
void vertex(){
	float u=UV.x,i=UV2.x;
	seed=i;
	vec3 c=(MODELVIEW_MATRIX*vec4(path(u,i),1.)).xyz;
	vec3 d=mat3(MODELVIEW_MATRIX)*(path(u+.002,i)-path(u-.002,i));
	vec3 across=normalize(cross(normalize(d),normalize(-c)));
	float width=mix(.84,.59,degenerate_crush)*length(MODEL_MATRIX[0].xyz)*(.11+.89*sin(PI*u));
	POSITION=PROJECTION_MATRIX*vec4(c+across*(UV.y-.5)*width,1.);
}
void fragment(){
	float f=fluid_sample(atlas,vec2(UV.y,1.-UV.x),seconds*19.+seed*8.).r;
	float ink=smoothstep(.036,.75,f);
	float cross_fade=sin(PI*UV.y)*sin(PI*UV.x);
	float ion=smoothstep(.53,.99,degenerate_crush);
	vec3 glow=fire_radiance(clamp((temperature-780.)/3100.*(.78+.8*ink),0.,.80))*(1.2+ink);
	vec3 ion_tint=mix(vec3(.10,.29,1.06),vec3(.97,2.45,3.1),ink);
	ion_tint=mix(ion_tint,vec3(1.85,1.62,1.51),smoothstep(0.,.33,redshift_quench));
	ion_tint=mix(ion_tint,vec3(1.21,.26,.12),smoothstep(.32,.80,redshift_quench));
	ALBEDO=mix(glow,ion_tint,ion);
	ALPHA=.65*ink*cross_fade*smoothstep(.42,1.,melt_nucleation)*(1.-redshift_quench)*(1.-horizon_closure);
}
