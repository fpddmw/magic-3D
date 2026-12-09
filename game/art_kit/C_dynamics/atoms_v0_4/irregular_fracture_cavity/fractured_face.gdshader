shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
uniform sampler2D paint:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D relief:repeat_enable,filter_linear_mipmap;
uniform float timber=0.;
uniform float ice=0.;
varying vec3 loc;
void vertex(){loc=VERTEX;}
void fragment(){
	vec2 uv=UV;
	float sediment=texture(paint,uv*2.41).g;
	vec3 tangent_eye=vec3(dot(VIEW,TANGENT),dot(VIEW,BINORMAL),max(.28,abs(dot(VIEW,NORMAL))));
	uv+=.018*tangent_eye.xy/tangent_eye.z*(sediment-.10);
	vec3 rock=texture(paint,uv*2.41).rgb;
	float strata=.5+.5*sin(61.*loc.y+9.*loc.x+4.*sin(7.*loc.z)+26.*rock.b);
	float split=pow(.5+.5*sin(69.*uv.x+7.*sin(uv.y*4.)+37.*rock.r),7.);
	vec3 matrix=mix(rock*(1.5+.64*strata)+vec3(.026,.023,.022),vec3(.18,.083,.037)*(.47+.83*split),timber);
	float gravel=1.-smoothstep(.04,.41,COLOR.r);
	matrix=mix(matrix,mix(vec3(.068,.047,.029),vec3(.18,.14,.093),clamp(rock.r*4.1+strata*.16,0.,1.)),gravel*(1.-timber));
	ALBEDO=matrix*mix(.75,1.40,COLOR.r);
	NORMAL_MAP=texture(relief,uv*2.41).rgb;
	NORMAL_MAP_DEPTH=.72;
	ROUGHNESS=.91;SPECULAR=.13;
	float angle=atan(loc.z,loc.x+.00001);
	float r=length(loc.xz);
	float cleavage=1.-smoothstep(.02,.105,abs(sin(angle*8.+.54*sin(angle*3.)+2.1*r+sediment*6.)));
	ALBEDO=mix(ALBEDO,mix(vec3(.054,.15,.20),vec3(.43,.65,.70),cleavage+.16*strata),ice);
	ROUGHNESS=mix(ROUGHNESS,.45,ice);
	AO=.40+.60*COLOR.r;
}
