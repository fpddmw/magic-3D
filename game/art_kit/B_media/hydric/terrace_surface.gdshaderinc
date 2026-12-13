uniform sampler2D heights : filter_linear, repeat_disable;
uniform int layer = 0;
uniform vec2 extent_m;
uniform vec4 disturbance;
uniform float normal_speed = 0.;
uniform int pulse_count = 0;
uniform vec4 pulses[20];
uniform float impact_scale[20];
varying vec3 impact_wash;

// Each pulse travels outwards from its own measured contact. The negative
// height gradient and the local aeration are interpolated with the mesh.
vec4 impact_waves(vec2 st, float depth) {
	vec4 signal=vec4(0.);
	for(int i=0; i<pulse_count; ++i) {
		vec2 delta=st-pulses[i].xy;
		float r=length(delta);
		float d=r-pulses[i].z;
		float j=pulses[i].w;
		float broad=impact_scale[i];
		float weight=mix(.15*j/(.18+j),j/(110.+j),broad);
		float spread=mix(154.,14.,broad);
		float k=mix(46.,14.,broad);
		float falloff=weight*exp(-spread*d*d)/(1.+1.6*pulses[i].z);
		float height=min(.046,.17*depth)*falloff;
		float slope=-height*(k*sin(k*d)+2.*spread*d*cos(k*d));
		signal+=vec4(slope*delta/max(.03,r),falloff,-height*cos(k*d));
	}
	return signal;
}

// A submerged sink depresses the skin. Suction directed upwards raises
// a short neck at the same contact. The wave never supplies mass.
float exchange_height(vec2 delta, float depth) {
	float r=length(delta);
	float wave=sin(24.*(r-disturbance.z))*exp(-2.*r);
	float pull=exp(-34.*r*r);
	float displacement=disturbance.w*min(.053,.2*depth)*(wave*.7+pull);
	float head=normal_speed*abs(normal_speed)/19.62;
	// The velocity head alone would raise a full-size mound under a
	// trickle. Scale its area and height by the admitted flux.
	float section=sqrt(clamp(-disturbance.w,0.,1.));
	float scale=r*r/max(.12,section);
	displacement+=section*clamp(head,-depth*.48,depth*.48)*(exp(-38.*scale)-.148*exp(-5.62*scale));
	return displacement;
}
varying vec3 local;
varying float level;
varying vec3 profile;
varying float wet;
// Cardinal quadratic reconstruction for the cell-centred measurements.
// Smoothing covers at most a neighbouring cell. No mass writes or clocks.
vec4 read_field(vec2 st) {
	vec2 d = .51 / vec2(textureSize(heights, 0));
	vec4 c = textureLod(heights, st, 0.);
	c += .5*(textureLod(heights, st+d, 0.) + textureLod(heights, st-d, 0.)
		+ textureLod(heights, st+vec2(d.x,-d.y), 0.) + textureLod(heights, st+vec2(-d.x,d.y), 0.));
	return c / 3.;
}
void vertex() {
	impact_wash=vec3(0.);
	vec2 st = VERTEX.xz + .5;
	level = VERTEX.y;
	vec4 data = read_field(st);
	wet = data.a;
	profile = data.rgb / max(.001,wet);
	float rim = smoothstep(.56,.94,wet);
	float height = layer == 0 ? profile.y * level : profile.y + level * profile.x;
	if (layer > 1) {
		height = profile.y + profile.x + .002 + level * .005;
	}
	float seam_y = layer == 0 ? profile.y : profile.y + profile.x*.52;
	height = mix(seam_y, height, rim);
	if (layer == 0 && (abs(disturbance.w)>0. || abs(normal_speed)>0.)) {
		float loose=exp(-180.*profile.x);
		height+=level*rim*loose*exchange_height(VERTEX.xz*extent_m-disturbance.xy,profile.y);
	}
	if (layer == 0 && pulse_count>0) {
		vec4 push=impact_waves(VERTEX.xz*extent_m,profile.y);
		float strength=level*rim*exp(-180.*profile.x);
		height+=strength*clamp(push.w,-.35*profile.y,.35*profile.y);
		impact_wash=strength*push.xyz;
	}
	VERTEX = vec3(VERTEX.x*extent_m.x, height, VERTEX.z*extent_m.y);
	local = VERTEX;
}
