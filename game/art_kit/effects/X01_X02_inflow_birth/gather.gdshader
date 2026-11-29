shader_type particles;
render_mode disable_velocity;
uniform float time_s = 0.;
uniform int mode = 0;

float random01(uint s) {
	s = (s^(s>>16u))*2246822519u;
	s = (s^(s>>13u))*3266489917u;
	return float(s^(s>>16u))/4294967295.;
}
vec3 position_at(float t, uint id) {
	float a = random01(id), b = random01(id+1u), c = random01(id+2u);
	float phase = fract(b - min(t,.55)*(.87+.4*c));
	float contract = 1.-smoothstep(mode == 2 ? .20 : .55,.75,t);
	float radius = (.085 + pow(phase,1.42)*mix(1.3,3.05,c))*contract+.035;
	float angle = TAU*(floor(a*11.)/11.+.045*(c-.5)) + 1.35*(1.-phase)+(.55-.55*contract);
	float z = sin(angle)*radius;
	float y = radius*(.43*sin(angle)+.32*sin(2.*angle+.7)+.23*(random01(id+3u)-.5));
	vec3 point = vec3(cos(angle)*radius,y,z);
	if (mode == 1) {
		float lat = 2.*b-1.;
		vec3 shell = vec3(cos(angle)*sqrt(1.-lat*lat),lat,sin(angle)*sqrt(1.-lat*lat));
		point = shell*(.95+phase*contract*2.);
	}
	return point;
}
void process() {
	uint id = INDEX*13u+RANDOM_SEED;
	vec3 p = position_at(time_s,id);
	vec3 dir = p-position_at(max(0.,time_s-.008),id);
	TRANSFORM = mat4(1.);
	TRANSFORM[3].xyz = p;
	TRANSFORM[1].xyz = normalize(dir+vec3(.00001));
	COLOR = vec4(random01(id+4u),random01(id+5u),float(mode)*.5,
		(.20+.80*smoothstep(0.,.11,time_s))*(1.-smoothstep(mode==1 ? .78 : .716,mode==1 ? .92 : .75,time_s))*(mode==2 ? .42 : 1.));
}
