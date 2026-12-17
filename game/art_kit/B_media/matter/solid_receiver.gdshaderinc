// Independent receiver of the current condensed solid. Integrate contacts
// from the local bed; a floating fragment makes a softer, lighter shadow.
uniform bool solid_present=false;
uniform sampler3D rigid_field : filter_linear, repeat_disable;
uniform vec3 solid_lo;
uniform vec3 solid_span;
float solid_depth(vec3 p){
	if(!solid_present)return 0.;
	vec3 uv=(p-solid_lo)/solid_span;
	if(any(lessThan(uv.xz,vec2(0.))) || any(greaterThan(uv,vec3(1.))))return 0.;
	float score=0.;
	float step_y=(1.-max(uv.y,0.))/20.;
	for(int i=0;i<20;i++){
		float y=max(uv.y,0.)+(float(i)+.5)*step_y;
		float rise=max(.0,(y-uv.y)*solid_span.y);
		vec2 offset=vec2(-.23,.16)*rise/solid_span.xz;
		float v=textureLod(rigid_field,vec3(uv.x+offset.x,y,uv.z+offset.y),0.).r;
		score+=smoothstep(.06,.45,v)*step_y*solid_span.y/(.029+rise);
	}
	return .78*(1.-exp(-1.4*score));
}
