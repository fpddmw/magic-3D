shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D reserve : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool chased = true;
uniform bool gilt = true;
uniform bool emboss = true;
// 0 loose sheet, 1 folded lip, 2 bronze setting, 3 chased inlay
uniform int craft = 0;
uniform float lightness = 1.0;
varying float beam;
varying float stroke;
varying vec3 glaze;
varying vec3 response;

float square(float v) { return v*v; }

void fragment(){
	if (craft==3 && !chased) { discard; }
	vec3 n=normalize(NORMAL);
	vec3 pigment;
	vec3 mask=vec3(.0,.0,1.);
	vec3 bump=vec3(.0,.0,1.);
	float shade=1.;
	stroke=0.;
	if (craft==0 || craft==3) {
		pigment=texture(ground,UV).rgb;
		vec4 fields=texture(reserve,UV);
		mask=fields.rgb;
		stroke=craft==0 ? (1.-fields.a)*(1.-mask.y*.81) : 0.;
		bump=texture(relief,UV).xyz*2.-1.;
		if (emboss){
			vec3 t=normalize(TANGENT-n*dot(TANGENT,n));
			vec3 b=normalize(cross(n,t))*sign(UV2.x-.5);
			n=normalize(n*bump.z+t*bump.x+b*bump.y);
		}
	} else if (craft==1) {
		float cord=UV.y;
		float thread=UV.x*UV2.x*1000.;
		float detail=1.-smoothstep(.3,1.26,fwidth(thread));
		float fleck=sin(thread*2.86-cord*7.)*detail;
		float turned=smoothstep(.47,.85,cord);
		float stitch=exp(-square((cord-.85)*14.))*max(0.,sin(thread*1.34))*detail;
		mask=vec3(0.,.58+.34*turned,.98-.24*turned-.18*stitch);
		pigment=mix(vec3(.75,.615,.476),vec3(.564,.396,.292),turned);
		pigment*=1.+.06*fleck+.034*sin(thread*.28)+.036*cos(thread*.11+1.);
	} else {
		mask=vec3(UV2,1.);
		float strokes=cos(UV.x*TAU*64.+UV.y*27.);
		pigment=mix(vec3(.066,.029,.015),vec3(.423,.205,.053),smoothstep(.31,1.01,UV2.x));
		pigment*=.95+.05*strokes;
	}
	beam=craft==0 ? 1. : (craft==1 ? .31 : 0.);
	float wire=gilt && craft==0 ? mask.x : 0.;
	float metal=craft>1 ? 1. : wire;
	float tape=craft<2 ? mask.y : 0.;
	float wear=craft>1 ? mask.x : wire;
	if (craft<2) {
		pigment=mix(pigment,vec3(.493,.244,.064)*(.71+.44*wire),wire);
		if (!FRONT_FACING) {
			shade=.897;
			pigment*=vec3(1.,.948,.905);
		}
		// The reserve leaves chalk on a few turning fibres and a larger
		// unbroken area of half-tone between them.
		pigment=mix(pigment,vec3(.824,.678,.56),.173*beam*(1.-metal)*(1.-tape));
		pigment*=lightness;
	}
	// Diffuse light penetrates the two faces of the linen. Keep the
	// deep occlusion in the bronze, spare the valleys of the cloth.
	pigment*=mix(craft<2 ? .82 : .56,1.,mask.z)*shade;
	glaze=mix(vec3(1.,.834,.692),vec3(1.,.64,.265),metal);
	response=vec3(tape,metal,wear);
	NORMAL=n;
	ALBEDO=pigment;
	AO=mix(mask.z,.77+.23*mask.z,beam);
	AO_LIGHT_AFFECT=mix(.35,.12,beam);
	ROUGHNESS=mix(.81-.21*tape,.51-.27*wear,metal);
	SPECULAR=.21;
}

void light(){
	float tape=response.x;
	float metal=response.y;
	float wear=response.z;
	vec3 incident=LIGHT_COLOR*(ATTENUATION/PI);
	vec3 n=normalize(NORMAL);
	vec3 h=normalize(LIGHT+VIEW);
	float side=dot(n,LIGHT);
	float wrapped=clamp((side+.48)/1.48,0.,1.);
	float diffuse=mix(max(.0,(side+.082)/1.082),wrapped*(1.11-.175*wrapped),beam*(1.-metal));
	float nv=clamp(dot(n,VIEW),0.,1.);
	float nh=clamp(dot(n,h),0.,1.);
	float edge=square(1.-nv);
	float hf=pow(1.-max(dot(h,VIEW),0.),3.);
	float fibre=edge*(.22+.49*max(0.,side))+.23*hf;
	float silk=pow(nh,33.+38.*tape)*(.022+.103*tape);
	float roll=smoothstep(.0,.12,side);
	float tint=clamp(.38+side*.81,0.,1.);
	vec3 wool=mix(vec3(1.,.963,1.08),vec3(1.085,1.01,.955),tint);
	float back=beam*max(0.,-side)*(.186+.27*hf)*(1.-.71*tape);
	float slant=pow(max(.0,dot(-LIGHT,VIEW)),4.);
	back+=beam*slant*(.062+.164*edge)*(1.-.57*tape);
	float flash=pow(nh,43.+175.*wear)*(.38+2.29*wear)+pow(nh,17.)*.154;
	float flick=stroke*(.027+.094*pow(nh,5.)+.37*pow(nh,49.))*smoothstep(-.06,.56,side);
	flick+=stroke*edge*(.16*roll+slant*.63);
	float fringe=beam*edge*max(0.,side)*(.28+.86*slant)*(1.-.40*tape);
	DIFFUSE_LIGHT+=incident*(wool*diffuse*(1.-metal*.51)+vec3(1.27,1.046,.836)*back*(1.-metal));
	SPECULAR_LIGHT+=incident*glaze*mix(silk*roll+fibre*(.249+.394*slant)+flick+fringe,flash*roll+edge*.23,metal);
}

