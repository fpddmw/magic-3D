shader_type spatial;
render_mode shadows_disabled, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;
uniform sampler2D noise_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool emitter_reflection = false;
uniform sampler2D emitter_radiance;
uniform float wind_m_s;
uniform float wind_path_m;
uniform vec4 waves[8];
uniform vec4 impact_0;
uniform vec4 impact_1;
uniform vec4 impact_2;
uniform vec4 impact_3;
varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}

float ripples(vec4 impact, vec2 point, float n) {
	float r = length(point-impact.xy);
	float l = r*14.-impact.w*9.+n*3.+sin(point.x*12.+point.y*7.)*.68;
	float crest = smoothstep(.74,1.,sin(l+.45*sin(l*1.6)));
	float plume = (1.-smoothstep(.13,.69,r))*(.59+n*.54);
	return (plume+crest*exp(-r*1.18)*(.01+1.12*n))*impact.z;
}

void fragment() {
	float breeze=smoothstep(.04,2.6,abs(wind_m_s));
	vec2 swell=texture(noise_tex,(xz-vec2(.086*wind_path_m,0.))*vec2(.18,1.55)).rg-.5;
	vec2 wind=texture(noise_tex,(xz-vec2(.16*wind_path_m,.012*wind_path_m))*vec2(.37,2.72)).rg-.5;
	vec2 grain = texture(noise_tex,xz*vec2(.38,1.46)+breeze*.45*swell).rg;
	float n = grain.r;
	float foam = ripples(impact_0,xz,n)+ripples(impact_1,xz,n)+ripples(impact_2,xz,n)+ripples(impact_3,xz,n);
	for (int j=0;j<8;j++) {
		if (waves[j].z>0.) {
			float d = abs(length(xz-waves[j].xy)-waves[j].w*1.9);
			foam += waves[j].z * (1.-smoothstep(.01,.19,d))*.5*n;
		}
	}
	foam = min(1.,foam);
	float shade = smoothstep(-4.0,6.,xz.y);
	vec3 deep = mix(vec3(.092,.147,.21),vec3(.003,.012,.032),shade);
	vec2 uv = vec2(1.-SCREEN_UV.x,SCREEN_UV.y);
	vec2 slope = (grain-.5)*min(1.,foam*3.);
	slope+=breeze*(swell*.52+wind*.29);
	vec4 mirrored = texture(emitter_radiance,uv+slope*vec2(.065,.129));
	float thickness = smoothstep(-6.,4.,xz.y);
	deep = mix(deep,vec3(.007,.025,.041),thickness*.68);
	float glint=pow(max(0.,wind.y+swell.x*.8),2.);
	float lamp=emitter_reflection?smoothstep(.18,1.3,mirrored.r-mirrored.b):0.;
	ALBEDO = deep*(.71+.31*n)+foam*vec3(.34,.7,.74)+breeze*(glint*(vec3(.13,.24,.33)+vec3(1.5,1.01,.68)*lamp)+vec3(.011,.021,.03)*(swell.x+.21));
	if(emitter_reflection) {
		ALBEDO *= 1.-mirrored.a*.6;
		EMISSION = mirrored.rgb*vec3(.33,.47,.52)*(1.-clamp(foam,0.,.8));
	}
	ALPHA = smoothstep(-9.45,-4.65,xz.y);
	ROUGHNESS = .18+foam*.36;
	SPECULAR = .38;
	BACKLIGHT = ALBEDO*.48;
}
