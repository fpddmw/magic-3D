shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, diffuse_lambert;

uniform sampler2D rows : repeat_disable, filter_linear;
#include "river_paint.gdshaderinc"
uniform float samples;
uniform bool airborne;
uniform bool detached;
varying vec4 flow;
varying vec4 face;
varying vec3 pos;
varying vec3 across;
varying vec3 downstream;

void vertex(){
	float u=clamp(VERTEX.x,0.,1.);
	float x=(.5+u*(samples-1.))/float(textureSize(rows,0).x);
	vec4 center=textureLod(rows,vec2(x,.5/3.),0.);
	vec4 dir=textureLod(rows,vec2(x,.5),0.);
	flow=textureLod(rows,vec2(x,2.5/3.),0.);
	float s=flow.y, a=VERTEX.z, b=VERTEX.y, h=center.w;
	float moving=smoothstep(.035,.88,abs(flow.x));
	float turbulence=flow.z;
	vec3 tangent=normalize(dir.xyz);
	vec3 side=normalize(cross(tangent,vec3(0.,1.,0.)));
	vec3 up=cross(side,tangent);
	float breakage=airborne ? smoothstep(.07,.88,turbulence):0.;
	breakage*=detached?.57:1.;
	float flutter=(sin(s*8.+a*5.5)+.57*cos(16.*s+a*2.)+.26*sin(s*23.-a*8.))*moving;
	float knots=textureLod(noise_tex,vec2(s*.86,a*.47+.28*sin(s*2.1)),0.).r-.5;
	float wave=(knots*.21+flutter*.069)*(1.+turbulence*1.8);
	float amp=1.+wave*moving*(.16+.8*b+breakage);
	float rough=sin(a*31.+s*4.)*.55+.43*sin(a*13.-s*8.+.67*sin(34.*s));
	float taper=smoothstep(.0,.088,h);
	float fringe=breakage*(rough*.43+knots*.72+.17*sin(s*17.));
	float span=dir.w*.5*(.21+.79*taper)*(1.+.019*flutter+.035*turbulence*rough);
	float rim=a*span+fringe*.16;
	float y=h*(b*amp-.5)+a*flow.w*b+fringe*.15;
	y-=(1.-b)*moving*(.009+.012*turbulence)*(sin(17.*s+a*3.)+.59*sin(s*43.-a*8.))*taper;
	pos=center.xyz+side*rim+up*y;
	vec3 n=normalize(up*NORMAL.y*span + side*NORMAL.z*max(h,.021)+tangent*NORMAL.x*.3);
	NORMAL=n;
	VERTEX=pos;
	face=vec4(a,b,h,breakage);
	across=side;
	downstream=tangent;
}

void fragment(){
	float a=face.x,b=face.y,h=face.z,fall=face.w;
	if(h<.0015)discard;
	float s=flow.y;
	float motion=smoothstep(.04,.87,abs(flow.x));
	float surface=smoothstep(.85,1.,b);
	float y=mix(b*1.65,a*.9,surface*.94);
	RiverPaint paint=river_paint(s,y,0.);
	vec2 grain=paint.grain;
	vec2 wash=paint.wash;
	float swirl=paint.swirl;
	float k=y+swirl;
	float broad=paint.broad;
	float ribbons=paint.ribbons;
	float silver=paint.silver;
	float broken=paint.broken;
	float stria=sin(a*31.+2.*s+swirl*2.+.45*sin(a*23.-s*9.));
	float shower=smoothstep(.32,.99,.6*stria+.5*sin(56.*a+.36*sin(17.*s)+grain.y*1.7)+.32*sin(18.*s+3.*k));
	float froth=(.35+flow.z*.67+fall*.31)*broken*motion+shower*fall;
	float edge=smoothstep(.929,1.,abs(a))*(.11+.48*motion*surface);
	float bubbles=paint.bubbles;
	float blade=(ribbons*.55+silver*.58+froth*.84+bubbles*.78)*motion;
	float lip=smoothstep(.84,.99,b)*(.26+.26*broad)+.55*(1.-smoothstep(.008,.094,b));
	vec3 deep=RIVER_DEEP;
	vec3 jade=RIVER_JADE;
	vec3 ink=mix(deep,jade,clamp(b*.65+surface*.27+.22*broad*motion+wash.x*.52*motion,0.,1.));
	vec3 foam=RIVER_FOAM;
	vec3 c=ink+foam*(.32*edge+lip*.39+blade*.84+fall*.033);
	ALBEDO=clamp(c,vec3(.001),vec3(.9))*.69;
	BACKLIGHT=ALBEDO*.53;
	ROUGHNESS=mix(.34,.61,min(1.,blade));
	SPECULAR=.28;
	NORMAL=normalize(NORMAL+(mat3(VIEW_MATRIX)*downstream)*wash.x*motion*.31+(mat3(VIEW_MATRIX)*across)*wash.y*motion*.26);
}
