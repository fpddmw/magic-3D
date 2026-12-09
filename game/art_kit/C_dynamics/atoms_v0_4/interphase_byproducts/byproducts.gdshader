shader_type spatial;
render_mode blend_mix,cull_disabled,depth_draw_never,shadows_disabled;
#include "res://art_kit/B_media/thermal/fluid_atlas.gdshaderinc"
uniform sampler2D atlas:repeat_disable,filter_linear_mipmap;
uniform sampler2D smoke_atlas:repeat_disable,filter_linear_mipmap;
uniform vec4 rates;
uniform float seconds;
uniform float radius;
uniform float transmission;
varying float alpha;
varying float mode;
varying float randomness;
varying float life;
void vertex(){
	vec4 k=INSTANCE_CUSTOM;
	int channel=int(k.x*4.);
	mode=float(channel);randomness=k.y;
	life=fract(k.z+seconds*(.43+.36*k.w));
	float a=k.y*TAU+life*.95;
	float r=radius*(.69+.55*life+k.z*.22);
	vec3 offset=vec3(cos(a)*r,radius*.33+life*(.79+1.05*k.w),sin(a)*r);
	float size=radius*(.37+.7*k.w+.56*life);
	vec2 sprite=VERTEX.xy*size;
	if(channel==1 && k.y<=.68){
		offset.xz*=.65+.37*life;
		offset.y+=radius*.26+life*1.03;
		sprite*=vec2(.93+.29*life,1.56+.32*life);
	}
	if(channel==3 || (channel==1 && k.y>.68)){
		offset*=1.+life*.65;
		sprite*=vec2(.10,.43);
	}
	float ang=k.y*TAU+life*1.4;
	sprite=mat2(vec2(cos(ang),sin(ang)),vec2(-sin(ang),cos(ang)))*sprite;
	alpha=rates[channel]*sin(PI*life)*transmission;
	POSITION=PROJECTION_MATRIX*((MODELVIEW_MATRIX*vec4(offset,1.))+vec4(sprite,0,0));
}
void fragment(){
	float frame=seconds*18.+randomness*61.;
	float ink=mode>.5 && mode<1.5 && randomness<=.68 ? fluid_sample(smoke_atlas,UV,frame).b : fluid_sample(atlas,UV,frame).r;
	float spark=step(2.5,mode)+float(mode>.5 && mode<1.5 && randomness>.68);
	float core=1.-smoothstep(.10,.90,length((UV-.5)*2.));
	vec3 smoke=mix(vec3(.22,.20,.18),vec3(.02,.03,.04),step(.5,mode));
	smoke=mix(smoke,vec3(.42,.62,.68),step(1.5,mode));
	vec3 ion=mix(vec3(.80,2.3,3.65),vec3(.59,.055,.091),1.-transmission);
	NORMAL=normalize(vec3((UV.x-.5)*1.2,(0.5-UV.y)*1.2,.72));
	ALBEDO=mix(smoke*(.62+.58*ink),vec3(0.0),spark);
	ROUGHNESS=.90;
	SPECULAR=.04;
	EMISSION=mix(vec3(0.0),mix(vec3(2.8,.58,.10),ion,step(2.5,mode)),spark);
	ALPHA=alpha*mix(smoothstep(.015,.49,ink)*1.20,core,spark)*core;
}
