// Direct 3-D evaluation. Stable coordinates are supplied by the material chart.
vec4 strata_hash(vec4 cell) {
	uvec4 b=uvec4(ivec4(cell));
	b^=b>>16u;
	b*=2246822519u;
	b^=b>>13u;
	b*=3266489917u;
	b^=b>>16u;
	return vec4(b)*(1./4294967296.);
}
float strata_noise(vec3 q) {
	vec3 u=fract(q);
	u=u*u*(3.-2.*u);
	vec4 c=dot(floor(q),vec3(1.,149.,8291.))+vec4(0.,1.,149.,150.);
	vec4 taps=mix(strata_hash(c),strata_hash(c+8291.),u.z);
	return mix(mix(taps.x,taps.y,u.x),mix(taps.z,taps.w,u.x),u.y);
}
vec3 strata_curl(vec3 q) {
	return vec3(strata_noise(q),strata_noise(q+vec3(5.3,4.7,-3.8)),
		strata_noise(q+vec3(-2.5,8.7,12.1)))-.5;
}
float strata_fog(vec3 p) {
	const mat3 r=mat3(vec3(.8,.6,0.),vec3(-.48,.64,.6),vec3(.36,-.48,.8));
	float v=0.;
	float a=.45;
	for(int i=0;i<4;i++) {
		v+=strata_noise(p)*a;
		p=(r*p)*2.06;
		a*=.603;
	}
	return v-.493;
}

vec3 strata_cell(vec3 c) {
	vec3 x=vec3(dot(c,vec3(73.,157.,11.)),dot(c,vec3(31.,19.,83.)),dot(c,vec3(7.,13.,149.)));
	return strata_hash(vec4(x,1.)).xyz;
}

float seam_margin(vec3 q) {
	vec3 cell=floor(q), p=fract(q);
	float a=12.,b=12.;
	vec3 base=step(vec3(.5),p)-1.;
	for(int i=0;i<8;i++) {
		vec3 h=base+vec3(float(i & 1),float((i>>1) & 1),float(i>>2));
		vec3 delta=h+.16+.68*strata_cell(cell+h)-p;
		float d=dot(delta,delta);
		b=min(b,max(a,d));
		a=min(a,d);
	}
	return sqrt(b)-sqrt(a);
}

// Trace air lenses along the refracted ray through a short run of material
// cells. Keep the lens centre and radius in metres when the camera moves.
vec2 trapped_air(vec3 p, vec3 direction, float span, float pixel) {
	const float air_cell_m=.031;
	const mat3 frame=mat3(vec3(.8,.6,0.),vec3(-.48,.64,.6),vec3(.36,-.48,.8));
	vec3 o=(frame*p)/air_cell_m;
	vec3 v=normalize(frame*direction+vec3(0.00001));
	vec3 step_dir=sign(v);
	vec3 inv=1./max(abs(v),vec3(1.e-5));
	vec3 cell=floor(o);
	vec3 edge=inv*(.5+step_dir*(cell+.5-o));
	float limit=span/air_cell_m;
	vec2 light=vec2(0.);
	for (int i=0;i<5;i++) {
		vec3 v0=strata_cell(cell);
		float r=.026+.113*v0.x*v0.x*v0.y;
		vec3 d=cell+r+(1.-2.*r)*v0-o;
		float t=dot(v,d);
		float seed=fract(dot(v0,vec3(5.33,8.54,3.12)));
		float dist=length(d-t*v);
		float aa=max(.003,min(.22,pixel/air_cell_m)*.65);
		float disc=(1.-smoothstep(r-aa,r+aa,dist))*step(0.,t)*step(t,limit);
		float rim=smoothstep(.4*r,r,dist);
		float power=smoothstep(.25,.68,seed)*disc*(1.-smoothstep(2.,3.8,t))*min(1.,r/aa);
		light+=power*vec2(.59, .12+1.44*rim+.63*max(0.,(d.y-t*v.y)/r));
		vec3 next=step(edge,min(edge.yzx,edge.zxy));
		edge+=next*inv;
		cell+=next*step_dir;
	}
	return light;
}
