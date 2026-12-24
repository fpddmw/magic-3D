shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 pigment : source_color;
uniform int surface;
uniform float gloss;
uniform sampler2D loom : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool chart = false;
uniform float stitching = 1.0;
varying float trim;
varying float streak;

// Pigments use bind-space masks, not a projected decal or view-dependent flat colour.
// 1 skin, 2 iris, 3 hair, 4 brocade, 5 chased metal, 6 leather, 7 stone, 8 shaft.
void fragment(){
	vec3 rgb=pigment;
	float edge=1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0);
	float warmth=0.0;
	trim=0.0;
	streak=0.0;
	if (surface==1) {
		rgb=COLOR.rgb;
		rgb*=mix(vec3(1.),vec3(1.1,.79,.72),edge*edge*.51);
		warmth=.012;
	} else if (surface==2) {
		rgb=COLOR.rgb;
		warmth=.013;
	} else if (surface==3) {
		float c=clamp((COLOR.r-.145)*4.2,0.,1.);
		if (UV2.y>.00001 && dot(UV,UV)>.1) {
			float angle=atan(UV.y,UV.x);
			float w=UV2.x;
			float drift=.29*sin(24.*w+2.*UV.x);
			float a=angle+drift;
			float grain=.12*sin(11.*a+15.*w)+.065*cos(19.*a+18.*w)+.07*sin(6.*a-6.*w);
			float far=1.-smoothstep(.001,.004,length(fwidth(UV2.x)));
			c=clamp(c+grain*far*smoothstep(.00012,.0024,UV2.y),0.,1.);
		}
		rgb=mix(vec3(.027,.009,.004),vec3(.37,.154,.055),c);
		rgb=mix(rgb,vec3(.83,.49,.24),.73*c*c*c);
		streak=c;
		rgb+=vec3(.93,.55,.28)*pow(edge,3.6)*(.085+.18*c);
		warmth=.008;
	} else if (surface==4 && chart) {
		vec4 t=texture(loom,UV);
		streak=2.*t.a-1.;
		trim=smoothstep(.10,.77,t.b)*stitching;
		rgb*=vec3(1.)+streak*vec3(.22,.255,.32);
		rgb=mix(rgb,vec3(.76,.388,.097),trim*.95);
		// Only perturb the base layer. Keep the cut edge, open lining and lining normals intact.
		NORMAL_MAP=vec3(t.rg,1.);
		NORMAL_MAP_DEPTH=.86;
	} else if (surface==5) {
		trim=1.;
		float bounce=smoothstep(-.12,.54,NORMAL.y+NORMAL.x*.38);
		rgb*=.58+.76*bounce;
		rgb+=vec3(.225,.129,.054)*pow(edge,1.9);
	} else if (surface==6) {
		rgb*=.82+.17*pow(abs(sin(UV.y*PI)),.68);
	} else if (surface==7) {
		float q=clamp(1.-UV.y,0.,1.);
		float cut=clamp(dot(NORMAL,vec3(.58,.5,.56)),0.,1.);
		float inside=.5+.5*sin(34.*UV.x+6.*UV.y);
		rgb=mix(vec3(.008,.168,.334),vec3(.012,.031,.122),smoothstep(.05,.78,q));
		rgb*=.37+cut*.8+.21*inside;
		float split=sin(8.*NORMAL.x-7.*NORMAL.y+4.*NORMAL.z);
		rgb*=.79+.47*split;
		rgb+=vec3(.005,.125,.22)*pow(max(0.,1.-2.*abs(.21-q)),4.);
		rgb+=vec3(.43,.58,.69)*pow(max(split,0.),12.)*smoothstep(.2,.78,q);
		rgb+=vec3(.035,.086,.145)*pow(edge,.74);
		warmth=.29;
	} else if (surface==9) {
		// Cabled silk sash with a narrow relief of paired leaves and small knots.
		float u=UV.x*PI*36.;
		float v=(UV.y-.5)*2.;
		float mute=1.-smoothstep(.31,1.15,fwidth(u));
		float ridge=abs(v)-.32*sin(u)*sin(u);
		float cable=exp(-pow(abs(ridge)*14.,2.));
		float over=exp(-pow(abs(v)*6.,2.)-pow(abs(sin(u))*6.,2.));
		trim=mute*clamp(.8*cable+.97*over,0.,1.);
		rgb=mix(rgb,vec3(.73,.417,.168),trim);
		NORMAL_MAP=vec3(.5+.077*sin(2.*u)*trim,.5+.23*sign(v)*sign(ridge)*trim,1.);
	} else if (surface==8) {
		float g=sin(181.*UV.x+cos(8.*UV.y)*1.7)+.35*cos(304.*UV.x+5.*UV.y);
		rgb*=1.+.145*g;
	}
	ALBEDO=rgb;
	ROUGHNESS=mix(gloss,.32,trim*.61);
	EMISSION=rgb*warmth;
}

void light(){
	float nl=dot(NORMAL,LIGHT);
	float scatter=surface==1 ? .19 : .05;
	float part=max(0.,(nl+scatter)/(1.+scatter));
	float value=mix(part, .41*smoothstep(-scatter,.38,nl)+.59*smoothstep(.27,1.,nl),.29);
	vec3 tint=mix(vec3(.91,.89,1.06), vec3(1.03,.994,.924),smoothstep(.08,.68,part));
	vec3 h=normalize(LIGHT+VIEW);
	float nh=max(0.,dot(NORMAL,h));
	float r=clamp(ROUGHNESS,.04,1.);
	float spec=pow(nh,mix(12.,260.,pow(1.-r,2.3)));
	vec3 metal=mix(vec3(.045),ALBEDO*1.14+.14,trim);
	if (surface==1) {
		metal=vec3(.041,.029,.024);
		tint+=vec3(.176,.02,.003)*pow(1.-part,1.6);
	} else if (surface==2) {
		spec=pow(nh,510.)*2.6+.05*pow(nh,22.);
		metal=vec3(.95);
	} else if (surface==3) {
		metal=vec3(.091,.062,.036)*(.54+streak);
		spec+=.41*pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	} else if (surface==7) {
		metal=vec3(.66,.91,1.);
		spec=2.2*pow(nh,94.)+.31*pow(nh,13.);
	} else if (surface==4) {
		spec+=.55*pow(1.-max(0.,dot(NORMAL,VIEW)),2.);
	}
	vec3 flux=ATTENUATION*LIGHT_COLOR/PI;
	DIFFUSE_LIGHT+=flux*tint*value*(1.-.45*trim);
	SPECULAR_LIGHT+=flux*metal*spec*smoothstep(-.05,.24,nl);
}
