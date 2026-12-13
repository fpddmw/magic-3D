// B03. Same pigments and brush shapes on a surveyed reach or a free surface.
// Coordinates are supplied by the carrier. This include has no clock.
uniform sampler2D noise_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_tex : repeat_enable, filter_linear_mipmap;
const vec3 RIVER_DEEP = vec3(.004,.035,.076);
const vec3 RIVER_JADE = vec3(.029,.355,.38);
const vec3 RIVER_FOAM = vec3(.61,.9,.99);

struct RiverPaint {
	vec2 grain;
	vec2 wash;
	float swirl;
	float broad;
	float ribbons;
	float silver;
	float broken;
	float bubbles;
};

#ifdef ADVECTED_COAT
// The free surface samples overlapping material charts in a divergent loop.
// Choose mip from the surface footprint before entering that loop.
#define RIVER_SAMPLE(tex, uv) textureLod(tex, uv, mip)
#else
#define RIVER_SAMPLE(tex, uv) texture(tex, uv)
#endif

RiverPaint river_paint(float s, float y, float mip) {
	vec2 st=vec2(s,y);
	vec2 grain=RIVER_SAMPLE(noise_tex,st*vec2(.59,.65)).rg-.5;
	float swirl=.087*sin(s*6.+y*3.)+.071*sin(s*16.+y*5.)+.07*grain.r;
	float k=y+swirl;
	vec2 wash=RIVER_SAMPLE(noise_tex,vec2(s*.9,k*1.3)).rg-.5;
	float p=RIVER_SAMPLE(foam_tex,vec2(s*1.25+.11*k,k*.86)).a;
	float broad=sin(k*7.+s*2.8+grain.x*.75);
	float ribbons=smoothstep(.77,.985,sin(16.*k+2.*s+wash.x*1.5))*smoothstep(-.25,.66,cos(12.*s+k*5.+grain.y));
	float silver=smoothstep(.89,1.,sin(36.*k+3.*s+.51*sin(s*14.)+wash.x*2.))*smoothstep(.28,.76,cos(s*16.+y*5.));
	float broken=smoothstep(.24,.69,p+.24*wash.r+.13*broad);
	float bubbles=smoothstep(.48,.95,cos(y*41.+sin(7.*s)+s*36.)*.5+sin(s*54.+k*11.)*.5)*smoothstep(.15,.57,grain.y+.25);
	return RiverPaint(grain, wash, swirl, broad, ribbons, silver, broken, bubbles);
}
#undef RIVER_SAMPLE
