shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
#include "res://art_kit/effects/front_segments.gdshaderinc"
uniform sampler2D gas_map : repeat_disable,filter_linear_mipmap;
uniform float clock=0.;
uniform float tail=1.;
float density(vec2 uv,float f) {
	return texture(gas_map,(vec2(mod(f,8.),floor(f/8.))+clamp(uv,vec2(.012),vec2(.988)))/8.).r;
}
void fragment(){
	float s=UV.x, v=UV.y;
	float active=front_segment(s).x;
	float frame=28.+7.*sin(clock*1.45+s*3.5);
	float curl=sin(18.*s-3.*clock+v*5.)+.38*sin(34.*s+3.2*v-clock);
	float along=.35+.24*sin(27.*s+3.8*v-clock*1.6);
	vec2 coord=vec2(along,.60+.23*v+.12*curl);
	float gas=mix(density(coord,floor(frame)),density(coord,floor(frame)+1.),fract(frame));
	float shoulder=.23+.085*curl+.043*sin(s*42.+v*3.);
	float eddy=v-shoulder;
	float paint=exp(-pow(eddy/(.13+.12*gas),2.));
	float hair=exp(-pow((eddy-.12-.12*gas)/.034,2.))*(.26+.74*gas);
	float body=(1.-smoothstep(.22,.67+.16*curl+.16*gas,v))*(.31+.55*gas);
	float grain=sin((v+.06*curl+.09*gas)*63.+4.*s);
	float whites=exp(-pow((v-.072-.035*curl)/.043,2.));
	float open_end=smoothstep(0.,.095,min(s,1.-s));
	vec3 ink=mix(vec3(.006,.112,.17),vec3(.028,1.24,1.53),paint);
	ink+=vec3(.065,.68,.82)*(hair+max(0.,grain)*gas*.37);
	ink+=vec3(.59,1.16,1.24)*whites*1.50;
	ALBEDO=ink;
	ALPHA=clamp(body+.39*paint+.44*whites+.34*hair,0.,.94)*open_end*active*tail;
}
