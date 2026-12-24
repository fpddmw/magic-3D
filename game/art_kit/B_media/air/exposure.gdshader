shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D positions : filter_nearest, repeat_disable;
uniform vec3 lower;
uniform vec3 upper;
uniform int lifetime;
uniform int frame;
uniform bool pure_clay = true;
varying float opacity;
varying float across;
varying float age;
varying float sample_id;
varying float rim;
varying float speed;
uniform vec3 key = vec3(-.55,.78,.31);

vec3 site(int id, int offset) {
	int n = textureSize(positions, 0).y;
	return texelFetch(positions,ivec2(id,(frame+n-offset)%n),0).rgb;
}

void vertex(){
	int id = INSTANCE_ID;
	int count = textureSize(positions,0).y;
	int life = (frame+lifetime-(id%lifetime))%lifetime;
	int end = min(min(frame,life),count-1);
	int i = min(int(UV.x+.25),end);
	vec3 p = site(id,i);
	vec3 a = site(id,max(i-1,0));
	vec3 b = site(id,min(i+1,end));
	vec3 v = a-b;
	vec3 eye = INV_VIEW_MATRIX[3].xyz-p;
	vec3 side = cross(v,eye);
	side *= inversesqrt(max(1.e-14,dot(side,side)));
	age = float(i)/float(count-1);
	sample_id = fract(float(id)*.61803399);
	across = UV.y;
	vec3 margin = min(upper-p,p-lower);
	float active = smoothstep(.0,.38,min(margin.x,min(margin.y,margin.z)));
	float fade = smoothstep(0.,4.,float(life-i))*smoothstep(0.,6.,float(lifetime-life));
	float motion = smoothstep(.001,.046,length(v));
	float width = mix(.003,.006,sample_id)*(1.-.67*age);
	rim = pow(.5+.5*dot(normalize(eye),normalize(-key)),3.);
	speed = smoothstep(.0,.34,length(v));
	if (!pure_clay) {
		width = (.006+.013*pow(sample_id,3.))*(1.-.77*age);
	}
	opacity = fade*active*motion*pow(1.-age,1.8);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p+side*width*across,1.);
}
void fragment(){
	float mask = max(0.,1.-across*across);
	if (pure_clay) {
		ALBEDO = vec3(1.);
		ALPHA = opacity*mask*.7;
	} else {
		float s = sample_id;
		float r = fract(s*431.228);
		float k = fract(s*713.28);
		float taper = smoothstep(.0,.012+.022*(1.-speed),age);
		float head = exp(-age*(24.+r*60.))*taper;
		float core = pow(mask,20.);
		float thread = pow(mask,6.)*exp(-age*(2.+k*12.));
		float broad = mask*mask*exp(-age*2.);
		float stroke = (.058+.42*pow(k,3.))*thread*taper;
		float highlight = (.33+4.*pow(s,4.))*head*(.26*mask+core);
		float scatter = broad*.065*(.4+k)*taper;
		float strength = (highlight+stroke+scatter)*(.31+.93*speed);
		vec3 light = mix(vec3(.29,.55,.92),vec3(1.26,1.68,1.83),s);
		vec3 warm = mix(vec3(1.54,.51,.13),vec3(2.68,1.86,.89),s);
		ALBEDO = mix(light,warm,smoothstep(.76,.83,r))*(1.2+1.85*rim+.94*head);
		ALPHA = min(.94,opacity*strength);
	}
}
