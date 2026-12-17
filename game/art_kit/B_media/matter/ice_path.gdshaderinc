// In object metres. Both a resolved phase and a closed reference shell supply
// solid occupancy in R, with an empty margin around the active domain.
float ice_fill(vec3 p) {
	return textureLod(occupancy,(p-lower)/extent,0.).r;
}

float ice_limit(vec3 p,vec3 dir) {
	// Clip at the first box wall along the ray, then at the absorption horizon.
	vec3 near_edge=mix(p-lower,lower+extent-p,step(vec3(0.),dir));
	vec3 t=max(near_edge,vec3(0.))/max(abs(dir),vec3(.00001));
	return min(3.,min(t.x,min(t.y,t.z)));
}

float boundary_between(vec3 p,vec3 dir,vec2 bounds) {
	for(int i=0;i<3;i++){
		float t=.5*(bounds.x+bounds.y);
		if(ice_fill(p+dir*t)>.5) bounds.x=t;
		else bounds.y=t;
	}
	return .5*(bounds.x+bounds.y);
}

float ice_path(vec3 p,vec3 dir) {
	float delta=ice_limit(p,dir)/10.;
	float length_m=0.;
	float prev=ice_fill(p);
	for(int i=1;i<=10;i++){
		float t=float(i)*delta;
		float current=ice_fill(p+dir*t);
		if((prev>.5)!=(current>.5)){
			vec2 span=vec2(t-delta,t);
			if(current>.5) span=span.yx;
			float a=boundary_between(p,dir,span);
			length_m+=abs(a-span.x);
		} else {
			length_m+=step(.5,current)*delta;
		}
		prev=current;
	}
	return length_m;
}

vec3 ice_exit_normal(vec3 p,vec3 cell) {
	vec3 x=vec3(cell.x,0.,0.), y=vec3(0.,cell.y,0.), z=vec3(0.,0.,cell.z);
	return normalize(vec3(ice_fill(p-x)-ice_fill(p+x),
		ice_fill(p-y)-ice_fill(p+y),ice_fill(p-z)-ice_fill(p+z))/cell+vec3(.00001));
}

// Resolve the nearest exit for refraction. Only occupied spans absorb light.
vec2 ice_trace(vec3 p,vec3 dir) {
	float reach=ice_limit(p,dir);
	float path=0., last=0., exit_t=reach;
	float prev=1.;
	for(int i=1;i<=15;i++){
		float f=float(i)/15.;
		float t=reach*f*(.31+.69*f);
		float fill=ice_fill(p+dir*t);
		if((prev>.5)!=(fill>.5)){
			vec2 span=vec2(last,t);
			if(fill>.5) span=span.yx;
			float a=boundary_between(p,dir,span);
			path+=abs(a-span.x);
			exit_t=min(exit_t,a);
		} else {
			path+=step(.5,fill)*(t-last);
		}
		last=t;
		prev=fill;
	}
	return vec2(path,exit_t);
}
