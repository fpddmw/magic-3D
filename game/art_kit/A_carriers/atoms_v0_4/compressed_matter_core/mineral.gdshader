shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
#include "res://art_kit/B_media/thermal/blackbody.gdshaderinc"
uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D cleavage_field : repeat_disable, filter_linear;
uniform float melt_nucleation=0.;
uniform float degenerate_crush=0.;
uniform float redshift_quench=0.;
uniform float horizon_closure=0.;
uniform float temperature=293.;
uniform float seconds=0.;
uniform float ion_flash=0.;
uniform bool mantle=false;
instance uniform vec3 rock_origin=vec3(0.);
varying vec3 p;

// This lookup is the Blender-sampled 3-D F2-F1 and FBM in rock-local
// rest metres. Interpolate successive slices; thermal thresholds remain live.
vec2 cleavage_slice(vec2 cell,float slice){
	vec2 tile=vec2(mod(slice,16.),floor(slice/16.));
	return textureLod(cleavage_field,(132.*tile+2.5+cell)/vec2(2112.,1056.),0.).ra;
}
vec2 cleavage_at(vec3 rest){
	vec3 grid=clamp(rest/2.50+.5,vec3(0.),vec3(1.))*127.;
	float layer=floor(grid.z);
	return mix(cleavage_slice(grid.xy,layer),cleavage_slice(grid.xy,min(layer+1.,127.)),fract(grid.z));
}
void vertex(){ p=VERTEX+rock_origin; }
void fragment(){
	vec3 pigment=texture(paint,UV).rgb;
	vec3 grain=texture(relief,UV).rgb;
	vec2 field=cleavage_at(p);
	float strata=field.y*1.39;
	float distance_to_seam=max(0.,field.x-.012);
	float melt=melt_nucleation;
	float onset=clamp((strata-.35)*.79,.025,.73);
	float nucleated=smoothstep(onset-.10,onset+.14,melt)*smoothstep(0.,.12,melt);
	float crack=1.-smoothstep(.009,.030+(.050+.109*strata)*melt,distance_to_seam);
	float hair=1.-smoothstep(.001,.014+.023*melt,distance_to_seam);
	float blister=smoothstep(.66,1.,melt)*smoothstep(.85,1.11,strata);
	float vein=nucleated*max(crack,.67*blister);
	float abras=COLOR.r*(.22+.25*strata);
	float cold_seam=1.-smoothstep(.008,.042,distance_to_seam);
	float cold_bevel=smoothstep(.025,.065,distance_to_seam)*(1.-smoothstep(.065,.14,distance_to_seam));
	vec3 stone_body=mix(pigment*(1.34+.55*COLOR.b)+vec3(.006,.007,.009)*strata,vec3(.16,.19,.20),abras)*(1.-.59*vein);
	stone_body=stone_body*(1.-.52*cold_seam)+vec3(.05,.07,.085)*cold_bevel*(1.-melt);
	ALBEDO=stone_body;
	NORMAL_MAP=vec3(grain.rg*.71+.145,1.);
	ROUGHNESS=mix(mix(.84,.42,cold_bevel*.70),.73,vein);
	SPECULAR=.24+.28*cold_bevel*(1.-melt);
	AO=clamp(1.-cold_seam*.68,.25,1.);
	float heat=clamp((temperature-780.)/2450.,0.,1.);
	float flux=mix(.43,1.14,clamp(strata+.12*sin(seconds*2.+7.*strata),0.,1.));
	float bed=mantle ? (.13+.35*strata)*melt*melt : 0.;
	vec3 cherry=vec3(1.36,.013,.032)*smoothstep(0.,.36,melt);
	vec3 liquid=cherry+fire_radiance(heat*flux)*3.4;
	vec3 hot=liquid*(vein*(1.3+hair)+bed);
	float ion=smoothstep(.53,.99,degenerate_crush);
	vec3 blue=mix(vec3(.023,.20,1.32),vec3(2.1,3.5,4.8),clamp(.11+strata*.39+hair*.44,0.,1.));
	vec3 spectrum=mix(blue,vec3(3.8,3.5,3.25),smoothstep(.0,.35,redshift_quench));
	spectrum=mix(spectrum,vec3(2.0,.62,.11),smoothstep(.25,.69,redshift_quench));
	spectrum=mix(spectrum,vec3(.80,.031,.14),smoothstep(.65,.95,redshift_quench));
	float transmission=(1.-redshift_quench)*(1.-horizon_closure);
	EMISSION=mix(hot,spectrum*(.72+.65*crack),ion)*transmission;
	EMISSION+=vec3(.53,1.69,3.55)*ion_flash*hair*nucleated*transmission;
	ALBEDO*=mix(1.,.42,ion)*(1.-horizon_closure);
}
