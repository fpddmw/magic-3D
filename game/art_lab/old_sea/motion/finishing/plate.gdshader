shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D relief_atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D reserve_atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brush_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base : source_color;
uniform vec4 tint : source_color;
uniform float rough;
uniform float metal;
uniform float sheen;
uniform float grain;
uniform float vein;
uniform float hair;
uniform float thread;
uniform float shine;
uniform vec2 material_mm;
uniform vec2 weft;
uniform vec2 warp;
uniform bool planar;
uniform bool transfer;
uniform bool finish;
uniform bool paint;
uniform bool clay;
uniform bool unlit;

varying vec3 thread_dir;
varying float nap;
varying float satin;

float sq(float x){ return x*x; }

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 tx = normalize(TANGENT-n*dot(n,TANGENT));
	vec3 ty = normalize(cross(n,tx))*sign(UV2.x);
	vec2 mm = vec2(abs(UV2.x)-1.,UV2.y)*material_mm;
	vec3 du = tx*weft.x + ty*weft.y;
	vec3 dv = tx*warp.x + ty*warp.y;
	if(planar) {
		// Derivatives recover the original object-bound grain axes after projection.
		vec2 s=dFdx(mm);
		vec2 t=dFdy(mm);
		vec3 x=dFdx(VERTEX);
		vec3 y=dFdy(VERTEX);
		float jac=s.x*t.y-s.y*t.x;
		if(abs(jac)>1.e-10) {
			du=normalize((x*t.y-y*s.y)*sign(jac));
			dv=normalize((y*s.x-x*t.x)*sign(jac));
		}
	}
	vec4 mask = texture(reserve_atlas,UV);
	vec4 fibres = texture(grain_map,mm/(24.*thread));
	vec4 stroke = texture(brush_map,mm/vec2(69.,93.)+.005*fibres.ba);
	stroke = mix(stroke,texture(brush_map,mm/vec2(27.,47.)+.072*stroke.ba),.37);
	vec3 fitted = texture(relief_atlas,UV).xyz*2.-1.;
	if (transfer) {
		n = normalize(n*fitted.z+tx*fitted.x+ty*fitted.y);
	}
	float turn = clamp(.5-mask.x,-.47,.47);
	float contact = smoothstep(.0,.5,turn);
	float polish = smoothstep(.0,.49,-turn);
	float strength = (finish && !clay)?grain:0.;
	vec2 slope = (fibres.rg*2.-1.)*strength;
	float brush = (paint && !clay)?1.:0.;
	slope += (stroke.xy-.5)*brush*.14;
	n = normalize(n+du*slope.x+dv*slope.y);
	thread_dir = normalize(dv-n*dot(n,dv));
	NORMAL = n;
	float patches = stroke.b*.68+stroke.a*.32;
	float chalk = brush*smoothstep(.49,.97,patches)*.038;
	vec3 shade = mix(base.rgb,tint.rgb,chalk+strength*mix(.056,.27,vein)*smoothstep(.46,.93,fibres.a));
	shade *= 1.+.17*brush*(patches-.5)+strength*(fibres.b-.5)*mix(.42,1.83,vein);
	shade *= 1.+polish*.43-contact*mix(.15,.76,metal);
	shade *= 1.-vein*.32*(1.-smoothstep(.0,.4,abs(dot(n,VIEW))));
	shade *= 1.-(1.-mask.g)*.05;
	if (!FRONT_FACING) { shade *= vec3(.89,.87,.83); }
	ALBEDO = clay?vec3(.55,.51,.458):shade;
	METALLIC = clay?0.:metal;
	ROUGHNESS = clay?.8:clamp(rough+(fibres.a-.5)*.24*strength+.09*contact-.14*polish,.16,.94);
	SPECULAR = clay?.23:shine;
	AO = 1.-.46*contact;
	AO_LIGHT_AFFECT = .32;
	nap = clay?0.:sheen;
	satin = clay?0.:hair;
	if (unlit) {
		EMISSION = base.rgb;
		ALBEDO = vec3(0.);
		METALLIC = 0.;
		SPECULAR = 0.;
	}
}

void light() {
	if (!unlit) {
		vec3 n = normalize(NORMAL);
		vec3 h = normalize(LIGHT+VIEW);
		float nl = max(0.,dot(n,LIGHT));
		float nv = max(.002,dot(n,VIEW));
		float nh = max(0.,dot(n,h));
		float wrap = mix(nl,max(0.,(dot(n,LIGHT)+.16)/1.16),nap);
		vec3 radiance = LIGHT_COLOR*ATTENUATION;
		DIFFUSE_LIGHT += radiance*(wrap/PI);
		// Charlie distribution and Neubelt visibility. Cloth sheen and the
		// anisotropic highlight are distinct, as are a polished metal and a fibre.
		float inv_width = 1./max(.12,sq(ROUGHNESS));
		float fuzzy = (2.+inv_width)*pow(max(.008,1.-nh*nh),inv_width*.5)/(2.*PI);
		float visibility = .25/max(.002,nl+nv*(1.-nl));
		vec3 gleam = fuzzy*visibility*nap*tint.rgb;
		vec3 warp_dir = normalize(thread_dir);
		float a = max(.04,sq(ROUGHNESS));
		float ax = a*(1.+satin*.88);
		float ay = a*(1.-satin*.46);
		float tx = dot(h,warp_dir);
		float ty = dot(h,normalize(cross(n,warp_dir)));
		float spec = 1./(PI*ax*ay*sq(sq(tx/ax)+sq(ty/ay)+sq(nh)));
		float k = sq(ROUGHNESS+1.)*.125;
		float geometry = .25/(mix(nl,1.,k)*mix(nv,1.,k));
		vec3 f0 = mix(vec3(.16*sq(shine)),ALBEDO,METALLIC);
		if (clay) { f0=vec3(.009); }
		vec3 fresnel = mix(f0,vec3(1.),pow(1.-clamp(dot(h,VIEW),0.,1.),5.));
		SPECULAR_LIGHT += radiance*nl*(gleam+fresnel*min(8.,spec*geometry));
	}
}
