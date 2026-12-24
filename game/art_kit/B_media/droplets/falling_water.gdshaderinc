// Imported tapered strokes are bent along this parcel's measured history.
// No timeline, spell ID or birth animation. The same seeds cross custody.
uniform sampler2D moments : filter_nearest, repeat_disable;
uniform sampler2D glaze : filter_linear_mipmap, repeat_enable;
uniform int copies = 1;
uniform float brush_width : hint_range(.1, 3.) = 1.;
uniform float opacity : hint_range(0., 2.) = 1.;
uniform bool clay = false;
uniform int emitter_count = 0;
uniform vec4 emitter_sites[8];
uniform vec4 emitter_radiance[8];

varying float coverage;
varying float leading;
varying float sheen;
varying float contraction;
varying vec3 lamp;
varying vec3 wall_normal;

float hash1(float n) {
	// Integer hash keeps a mark stable as unrelated packets retire.
	uint z = uint(n) + 1234567u;
	z = ((z >> 16u) ^ z) * 0x45d9f3bu;
	z = ((z >> 16u) ^ z) * 0x45d9f3bu;
	return float(((z >> 16u) ^ z) & 65535u) * (1./65535.);
}

vec4 cell(int row, int column) {
	return texelFetch(moments,ivec2(column,row),0);
}

vec3 point_at(vec4 p, vec3 noise) {
	return p.xyz + p.w * noise;
}

void vertex() {
	int row = INSTANCE_ID / copies;
	int strand = INSTANCE_ID % copies;
	vec4 current = cell(row,0);
	vec4 motion = cell(row,5);
	vec3 share = cell(row,6).xyz;
	float key = motion.w*83. + float(strand)*107.;
#ifdef RAINDROP
	key += 22552.;
#endif
#ifdef RUNNEL
	key += 906.;
#endif
	float x = hash1(key);
	float y = hash1(key + 37.);
	float z = hash1(key + 71.);
	float size = hash1(key + 101.);
	// These are reconstruction offsets, never simulated extra water.
	float theta = x * TAU;
	vec3 jitter = vec3(cos(theta)*sqrt(y),1.35*(z-.5),sin(theta)*sqrt(y));
	vec3 head = point_at(current,jitter);
	vec3 path = motion.xyz;
	float speed = length(path);
	vec3 ray = speed > .0001 ? path / speed : vec3(0.,-1.,0.);
	float tight = 1.-smoothstep(.028,.31,current.w);
	float slant = smoothstep(.22,2.15,length(path.xz)+max(0.,path.y)*.65);
	float wet = clamp(pow(max(0.,share.x)/.016,.37),0.,1.75);
	float fine = 1.-smoothstep(.001,.045,current.w);
	vec3 p;
	float radius;
	float lum = .59 + .61*size;
	coverage = 0.;
	leading = VERTEX.y+.5;
#ifdef RAINDROP
	float len = (.0018+.0052*size*size) * (.67+.48*wet) * (1.+.82*tight);
	p = head + ray * VERTEX.y * len * (1.+.08*speed);
	radius = len * (.84 + .2*x);
	coverage = (.24+.25*tight) * (.24+.76*y);
#else
	float behind = .5 - VERTEX.y;
#ifdef RUNNEL
	// Use the two earlier moments to retain bends in the fast approach.
	// Distribute the exposure inside the measured interval. A glancing
	// reflection may retain a narrow highlight but not a parallel bundle.
	float glint = hash1(key+16.);
	float lag = (.024*z + behind*mix(.012,.083,size*size)) * (1.-.64*fine) / max(.001,share.y);
	vec3 tail = point_at(cell(row,1),jitter);
	vec3 second = point_at(cell(row,2),jitter);
	vec3 middle = point_at(cell(row,3),jitter);
	vec3 first = point_at(cell(row,4),jitter);
	p = mix(head,tail,min(1.,lag));
	p = mix(p,second,clamp(lag-1.,0.,1.));
	p = mix(p,middle,clamp(.5*lag-1.,0.,1.));
	p = mix(p,first,clamp(.25*lag-1.,0.,1.));
	vec3 span = mix(head-tail,second-middle,smoothstep(.5,3.,lag));
	span = mix(span,middle-first,smoothstep(3.,6.,lag));
	if (dot(span,span)>.0000001) ray = normalize(span);
	radius = (.040+.059*glint)*(.68+.53*tight)*(1.-.62*fine);
	coverage = (.018+.30*max(slant,tight)) * (.23+.77*glint*glint) * smoothstep(.24,2.1,speed);
#else
	float lag = min(2.,(.004*x + behind * (.003 + .026 * size) * (1.-.53*slant)) / max(.001,share.y));
	vec3 last = point_at(cell(row,1),jitter);
	p = mix(head,last,min(1.,lag));
	p = mix(p,point_at(cell(row,2),jitter),max(0.,lag-1.));
	radius = (.034+.033*size) * (1.-.24*tight)*(1.-.43*fine);
	coverage = (.14+.20*y+.175*size*size) * smoothstep(.06,2.5,speed) * (1.-.48*tight);
#endif
#endif
	// Taper the world-space footprint and protect the near lens.
	vec3 side = normalize(cross(ray,abs(ray.z)<.93?vec3(0.,0.,1.):vec3(1.,0.,0.)));
	mat3 axes = mat3(side,ray,cross(side,ray));
	vec3 mark = axes * vec3(VERTEX.x,0.,VERTEX.z);
	vec3 world = p + mark * brush_width * radius;
	vec3 eye_offset = CAMERA_POSITION_WORLD - world;
	float distance_m = length(eye_offset);
	coverage *= smoothstep(.095,.76,distance_m) * smoothstep(.0,.028,world.y - share.z) * wet;
	coverage *= 1.-smoothstep(5.6,15.,distance_m);
	wall_normal = normalize(axes * NORMAL);
	NORMAL = wall_normal;
	VERTEX = world;
	sheen = lum;
	contraction = tight;
	lamp = vec3(0.);
	for (int i=0;i<emitter_count;i++) {
		vec3 l = emitter_sites[i].xyz - head;
		float f = clamp(1.-length(l)/max(.01,emitter_radiance[i].w),0.,1.);
		lamp += emitter_radiance[i].xyz * f*f/(.34+dot(l,l));
	}
}

void fragment() {
	vec3 n = normalize(wall_normal);
	if (clay) {
		ALBEDO = vec3(.44,.48,.52) * (.43+.78*max(0.,dot(n,normalize(vec3(-.5,.6,.3)))));
		ALPHA = clamp(coverage*9.,0.,1.);
	} else {
		vec3 paint = texture(glaze,UV).rgb;
		float f = 1.-clamp(dot(NORMAL,VIEW),0.,1.);
		float flash = pow(max(0.,dot(n,normalize(vec3(-.6,.75,.22)))),9.);
		vec3 sky_light = vec3(.41,.74,.94);
		vec3 ink = mix(vec3(.13,.38,.52),sky_light,.35+.44*contraction);
#ifdef RAINDROP
		float band = max(.0,n.y);
		vec3 c = ink * (.19+.36*band+.19*paint.g);
		c += vec3(.89,1.,1.)*(2.8*flash + .55*f*f + .64*paint.b);
		c += lamp * (.46+2.*paint.r);
		ALBEDO = c * sheen;
		ALPHA = min(.96,opacity*coverage*(.34+.92*f+.63*flash+.6*paint.r));
#else
		vec3 c = ink * (.56+.97*paint.g+paint.b*.37+f*.35);
		c += vec3(.91,.99,1.) * (.62*paint.r+.77*flash);
		c += lamp * (.36+.98*paint.r);
		ALBEDO = c * sheen;
		ALPHA = min(.86,opacity*coverage*(.10+1.42*leading*leading+.29*paint.r));
#endif
	}
}
