shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D wave : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D local_flux : repeat_disable, filter_linear;
uniform vec3 launch_m_s;
uniform vec3 acceleration_m_s2;
uniform float travel_s;
uniform float flow_time_s;
varying float along;
varying float transverse;
varying float fall;
varying float volume;
varying float turn;

void vertex() {
	float f = clamp(VERTEX.x, 0.0, 1.0);
	float t = f * travel_s;
	vec3 v = launch_m_s + acceleration_m_s2 * t;
	vec3 dir = normalize(v);
	vec3 width = normalize(cross(dir, vec3(0.,1.,0.)));
	vec3 height = cross(width, dir);
	vec3 axis = launch_m_s * t + acceleration_m_s2 * (0.5*t*t);
	float q = textureLod(local_flux,vec2(f,0.5),0.0).r;
	float r = sqrt(q / max(0.09, PI*length(v)));
	float d = t - flow_time_s;
	float a = VERTEX.y;
	float z = VERTEX.z;
	float phi = atan(a,z);
	float plume = smoothstep(0.,5.,-v.y);
	float fray = sin(phi*9.+d*6.) * 0.14 + sin(phi*17.-d*3.)*0.125;
	float tear = smoothstep(.4,.97,sin(phi*6.3 + d*12.7+sin(d*19.+phi*3.)));
	fray += .37*tear;
	float glint = sin(d*13.+phi*2.)*0.07 + sin(d*31.+phi*3.)*0.041;
	float u = r*(1.+glint+plume*fray);
	// The bed stays fixed when the depth of a race drops.
	float in_race = 1.-step(0.1,length(acceleration_m_s2));
	float aspect = mix(mix(1.46,.85,plume),1.56,in_race);
	float lower = (r/aspect-0.194)*in_race;
	along = d;
	fall = plume;
	turn = f;
	transverse = phi;
	volume = q;
	NORMAL = normalize(height*a*aspect+width*z/aspect+dir*min(1.,.12*plume));
	VERTEX = axis + height*(a*u/aspect+lower)+width*(z*u*aspect);
}

void fragment() {
	if (volume < 0.001) discard;
	float s=along;
	float v=transverse;
	vec2 n = texture(wave,vec2(s*.85, v*.64)).rg-.5;
	float p = v*4.+s*1.6+0.63*sin(s*9.2+v)+n.x*.45;
	float cut = smoothstep(.73,.97,sin(p*2.5)) * smoothstep(-.42,.83,cos(s*13.+v*3.)+n.y*.7);
	float feather = smoothstep(.67,.96,sin(p*4.+n.x)) * smoothstep(.0,1.,sin(s*8.+v));
	float contour = pow(1.-abs(dot(normalize(NORMAL),VIEW)),2.);
	float breakup = sin(v*16.+s*9.7+sin(s*12.+v*5.));
	float froth = smoothstep(.43,1.,sin(p)*.41+n.y*1.9+turn*fall*.87+fall*breakup*.32);
	float curl = smoothstep(.79,1.,sin(27.*v+sin(7.*v+13.*s)+s*8.)) * fall;
	float flecks = smoothstep(.67,.98,cos(s*54.+v*10.+n.x*2.))*smoothstep(.36,.9,breakup);
	vec3 ink = mix(vec3(.003,.033,.072),vec3(.03,.31,.36),.50+sin(p*.71)*.29+n.y*.35);
	vec3 glints = vec3(.66,.90,1.)*(cut*.72+feather*.5+contour*.55+froth*.85+curl*.54+flecks*fall*.94);
	ALBEDO = (ink+glints)*mix(.71,1.,fall);
	BACKLIGHT = ink*1.2+glints*.68;
	ROUGHNESS = .42+froth*.29;
	SPECULAR = .24;
}
