shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
#include "res://art_kit/media/thermal/fluid_atlas.gdshaderinc"
#include "res://art_kit/media/thermal/blackbody.gdshaderinc"
uniform sampler2D atlas:repeat_disable,filter_linear_mipmap;
uniform int mode=0;
uniform float age=0.;
uniform float heat=0.;
uniform float reach;
uniform float launch_height;
uniform float energy;
uniform float sector_scale=1.;
uniform vec4 family:source_color=vec4(.57,.52,.72,1.);
varying vec4 detail;
void vertex(){
	detail=INSTANCE_CUSTOM;
	float s=max(0.,age-detail.z*.14);
	float spread=1.-exp(-s*(3.8+detail.y));
	float dist=reach*spread*(.62+.45*detail.x)*sector_scale;
	float rise=.06+reach*(.08+.23*detail.z)*sin(PI*min(s/1.65,1.));
	if(mode==1){
		dist*=.35+.48*detail.y;
		rise+=launch_height*exp(-1.6*s)+reach*s*(.22+.39*detail.y);
	}
	float theta=float(INSTANCE_ID)*2.399963+.34*detail.x;
	vec3 n=vec3(cos(theta),0.,sin(theta));
	vec3 tangent=vec3(-n.z,0.,n.x);
	vec3 offset=n*dist+tangent*reach*(detail.w-.5)*(.18+s*.34)+vec3(0,rise,0);
	vec3 centre=(MODEL_MATRIX*vec4(offset,1.)).xyz;
	float diameter=reach*(.30+.43*detail.w)*(.22+1.38*spread);
	detail.w=smoothstep(0.,.065,s)*(1.-smoothstep(.51+detail.y*.23,1.59+detail.y*.2,s))*min(1.,energy);
	float a=detail.x*6.283+.32*age*(detail.z-.5);
	vec2 axis=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*(VERTEX.xy*vec2(1.16+.46*detail.z,1.)*diameter);
	vec3 p=(VIEW_MATRIX*vec4(centre,1.)).xyz+vec3(axis,0.);
	POSITION=PROJECTION_MATRIX*vec4(p,1.);
}
void fragment(){
	vec2 xy=UV*2.-1.;
	float f=fluid_sample(atlas,UV,detail.y*60.+age*(13.+detail.x*9.)).r;
	if(f<=0. || dot(xy,xy)>=1. || detail.w<=0.)discard;
	float density=smoothstep(.004,.74,f);
	float rim=1.-smoothstep(.56,1.,dot(xy,xy));
	vec3 shade=mix(vec3(.055,.042,.033),vec3(.49,.39,.28),density*(.79-.25*xy.y));
	if(mode==1) {
		float curl=f*(.52+.48*sin(13.*xy.x-7.*xy.y+3.*sin(4.*xy.y+detail.x*6.)));
		float flame=clamp((.10+.21*density+.145*curl+.12*detail.z)*heat,.0,.78);
		shade=mix(vec3(.055,.031,.024),1.65*fire_radiance(flame),smoothstep(.13,.50,flame));
	} else if(mode==2) {
		shade=mix(vec3(.033,.023,.052),mix(family.rgb,vec3(.58,.64,.76),.37),density*(.9-.24*xy.y));
	}
	ALBEDO=shade;
	ALPHA=clamp((1.-exp(-4.0*f))*rim*detail.w,0.,.94);
}
