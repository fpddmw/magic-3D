shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx,cull_disabled;
uniform vec3 centre;
uniform float seconds;
uniform float flow_visibility=1.;
uniform float radius;
uniform float heat;
uniform vec4 anchors[336];
uniform int latest_row=0;
uniform float stamp_time=0.;
uniform float redshift;
varying float furnace;
varying float temper;
varying float trail;
vec3 orbit(vec3 source,float t,vec4 k){
	float r0=max(radius*1.43,length(source.xz));
	float a=atan(source.z,source.x+.00001)+(.52*k.y-.26);
	float s=t*t*(3.-2.*t);
	a+=t*(2.3+1.30*k.w)+s*(2.85+.94*k.z);
	float r=mix(r0,radius*.84,s)+r0*.085*sin(5.*t+k.x*11.)*(1.-s);
	float spread=.12*r0+.23*abs(source.y);
	float y=mix(source.y+spread*(k.y-.5),-.06*radius,s)+spread*sin(PI*t)+.32*spread*(1.-s)*sin(2.*a+k.w*4.);
	// As emitters redshift away, luminous grit traces the equatorial
	// accretion flow down to the plunge region. Material inside has quenched.
	float disk=smoothstep(.46,.98,redshift);
	r=mix(r,mix(max(r0,radius*2.3),radius*1.86,s),disk);
	y=mix(y,.065*r*sin(a+.8*k.w),disk);
	return centre+vec3(cos(a)*r,y,sin(a)*r);
}
void vertex(){
	vec4 k=INSTANCE_CUSTOM;
	float t=fract(k.x+seconds*(.27+.13*k.z));
	float lag=clamp((t*1.98-(seconds-stamp_time))/.16,0.,13.);
	int row=(latest_row-int(floor(lag))+14)%14;
	int spoke=INSTANCE_ID%24;
	vec3 source=mix(anchors[row*24+spoke].xyz,anchors[((row+13)%14)*24+spoke].xyz,fract(lag))-centre;
	vec3 pos=orbit(source,t,k);
	vec3 tangent=normalize(orbit(source,t+.002,k)-pos);
	vec3 side=normalize(cross(tangent,vec3(0,1,0)));
	vec3 up=cross(side,tangent);
	float sz=flow_visibility*(.014+.045*k.z*k.z)*smoothstep(0.,.067,t)*(1.-smoothstep(.89,1.,t));
	sz*=mix(1.,smoothstep(radius*1.22,radius*2.28,length(pos-centre)),smoothstep(.42,.95,redshift));
	furnace=heat*(.39+.61*smoothstep(.14,.77,t))*(1.-.93*redshift);
	temper=k.w;
	trail=COLOR.r;
	vec3 v=VERTEX;
	float spin=k.y*TAU+seconds*(.85+2.3*k.z);
	v.xy=mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*v.xy;
	v.z*=mix(1.,3.15*furnace,trail);
	sz*=mix(1.,furnace,trail);
	vec3 wp=pos+(side*v.x+up*v.y+tangent*v.z)*sz;
	NORMAL=normalize(transpose(mat3(MODEL_MATRIX))*(side*NORMAL.x+up*NORMAL.y+tangent*NORMAL.z));
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(wp,1.);
}
void fragment(){
	ALBEDO=mix(vec3(.047,.049,.055),vec3(.17,.133,.10),temper);
	ROUGHNESS=.88;SPECULAR=.16;
	vec3 hot=mix(vec3(.99,.041,.016),vec3(2.85,.81,.18),temper);
	hot=mix(hot,vec3(3.8,2.23,1.42),smoothstep(.72,1.,furnace)*temper);
	EMISSION=hot*furnace*furnace*(.19+1.65*temper*temper+trail*.68);
}
