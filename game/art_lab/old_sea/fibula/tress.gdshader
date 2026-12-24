shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// The pinned crown keeps its original vertex value. Only the locks at
// the shoulders have a cylindrical chart and an explicit length tangent.
uniform bool combed = false;
uniform bool fine = false;
uniform bool filaments = true;
varying vec3 axis;
varying vec2 silk;

float ring(float count,float u,float v) {
	float q=count*u;
	float band=1.-smoothstep(.23,.59,fwidth(q));
	return band*cos(TAU*q+v);
}

void fragment(){
	float depth=clamp((COLOR.r-.088)*3.22,.0,1.);
	vec3 n=normalize(NORMAL);
	float gloss=.0;
	float stroke=0.;
	if (combed) {
		float strand=UV2.y;
		float v=UV.y;
		float a=TAU*UV.x;
		float w=cos(a*3.+11.*strand+v*5.);
		float curl=.066*w+.051*sin(6.*v+strand*19.)+v*.079+.017*sin(v*13.+a);
		float u=UV.x+curl;
		float p=ring(5.,u,v*.65);
		float q=ring(11.,u+.019*sin(4.*a+strand*4.),v*3.);
		float r=ring(23.,UV.x+curl*.61,v*1.7+strand*9.);
		float f=ring(40.,UV.x+curl*.75+q*.001,w*1.7);
		gloss=.38*p+.26*q+.23*r+.13*f;
		stroke=(p*.12+q*.16+r*.19+f*.24)*(fine?.35:1.);
		depth=UV2.x+.125*(strand-.47)+.047*sin(11.*v+strand*45.);
		if (filaments) depth+=gloss*.22;
		vec3 t=normalize(TANGENT-n*dot(TANGENT,n));
		// The major wave bends with the chain. The combed groups split
		// into narrower lobes along the length of that same wave.
		float lay=.124*sin(2.*a+v*8.+strand*21.)+.123*p+.067*q+.033*r;
		axis=normalize(t+cross(n,t)*lay+(filaments?.12*gloss:0.)*n);
		if (filaments) n=normalize(n+cross(n,t)*stroke*.58);
	} else {
		axis=vec3(0.);
	}
	vec3 walnut=vec3(.042,.022,.018);
	vec3 honey=vec3(.223,.111,.064);
	vec3 wheat=vec3(.482,.310,.189);
	float value=smoothstep(.03,.97,depth);
	vec3 tone=mix(walnut,honey,value);
	tone=mix(tone,wheat,smoothstep(.50,1.02,depth)*.79);
	silk=vec2(value,gloss);
	NORMAL=n;
	ALBEDO=tone;
	SPECULAR=.27;
	ROUGHNESS=.60;
}

void light(){
	vec3 n=normalize(NORMAL);
	vec3 h=normalize(LIGHT+VIEW);
	float nv=clamp(dot(n,VIEW),0.,1.);
	float nl=dot(n,LIGHT);
	float edge=pow(1.-nv,2.);
	vec3 light_in=LIGHT_COLOR*(ATTENUATION/PI);
	float shade=clamp((nl+.22)*.847,0.,1.);
	float scatter=pow(max(0.,dot(VIEW,-LIGHT)),3.);
	float halo=(fine ? 1.64:.165)*max(-nl,.0)*(.22+1.06*scatter);
	vec3 lobe=vec3(1.,.793,.57);
	float peak=pow(max(dot(h,n),0.),17.)*.13;
	if (combed) {
		float dist=dot(h,normalize(axis+.092*n));
		float secondary=dot(h,normalize(axis-.165*n));
		float tilt=max(.0,dot(n,h));
		peak=( .336*exp(-174.*dist*dist)+.052*exp(-26.*secondary*secondary))*(.37+.68*tilt);
		peak+=1.49*exp(-358.*dist*dist)*smoothstep(.17,.71,silk.y);
	}
	peak*=smoothstep(-.18,.43,nl);
	float pulse=(.369+.788*silk.x)*max(.16,1.+silk.y*1.08);
	float rim=pow(1.-nv,3.)*max(.0,nl)*(.78+4.1*scatter);
	vec3 back=vec3(1.,.675,.426)*(rim+halo+edge*.323*(.21+1.56*scatter));
	DIFFUSE_LIGHT+=light_in*shade;
	SPECULAR_LIGHT+=light_in*pulse*(lobe*peak+back);
}

