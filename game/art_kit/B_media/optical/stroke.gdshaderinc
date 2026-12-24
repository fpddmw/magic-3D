#include "res://art_kit/B_media/optical/section.gdshaderinc"
uniform sampler2D breadth : repeat_disable, filter_linear;
uniform sampler2D barb : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D fibre : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D marble : repeat_disable, filter_linear_mipmap_anisotropic;
uniform bool uniform_width = false;
uniform bool accents = true;

float envelope(float u) {
	return uniform_width ? .83 : textureLod(breadth,vec2(u,.5),0.).r;
}

float cleft(vec2 local, vec2 dx, vec2 dy) {
	// Anisotropic footprints near a point can exceed the entire mark.
	// Clamp-to-edge on its own would then repeat the smallest mip.
	if (max(abs(local.x-.5),abs(local.y-.5))>=.5) return 0.;
	vec3 leaf = textureGrad(barb,local,dx,dy).rgb;
	return max(.57*leaf.r,leaf.g)*(1.-leaf.b);
}

// Work in metres or in radii, consistently within one call. Room is clear
// distance to the next support. It can remove secondary marks, never a path.
vec4 stroke(float u, float across, float width, float room, float pixel, float run, float pin) {
	float weight = max(envelope(u),.24*pin);
	float half_width = max(pixel*.45,width*weight);
	float v = across/half_width;
	if (u<0. || u>1. || abs(v)>1.52) return vec4(0.);
	float taper = smoothstep(.0,1.8*pixel,width*weight);
	vec2 du = vec2(pixel/run,0.);
	vec2 dv = vec2(0.,pixel/(2.*half_width));
	// Share the tilt of the brush across the body and the smaller marks.
	// Pin the brightest ridge to a real shared knot, not a projected crossing.
	float pull = .084*sin(10.6*u+.93)+.028*sin(24.*u-.6);
	if (!uniform_width) v += pull*(1.-pin);
	float crest = textureLod(profile,vec2(u,.5),0.).a;
	float y = .5-.5*v+(crest-.5)*pin;
	// Use the red wash and green veins of the ice drawing. Neither its
	// fracture channel nor any temperature or phase state is involved.
	vec2 wash_uv = vec2(.04+.92*u,.47+.214*v+.12*sin(9.*u+.4));
	vec2 grain = textureGrad(marble,wash_uv,du*.92,dv*.43).rg;
	if (accents) y += (.021+.034*abs(v))*(grain.r-.5)*(1.-pin);
	vec3 ink = section_coverage(vec2(u,y),du,dv);
	ink *= 1.-smoothstep(.477,.5,abs(y-.5));
	if (!accents) return vec4(ink.rg,0.,0.)*taper;
	float sides = smoothstep(.02,.65,room/half_width-1.);
	vec2 comb = vec2(u+.07*v,.58*v+.14*sin(8.*u-v)+.12*grain.r);
	vec3 thread = textureGrad(fibre,comb,du,dv*1.16).rgb;
	float ridges = thread.g*thread.g;
	float wash = .13+.38*thread.r+.82*grain.r+.79*grain.g;
	float sparkle = grain.g*grain.g+.69*ridges;
	float pressure = .38+.46*weight+.27*sin(18.*u+1.6);
	float flare = smoothstep(.45,.91,grain.r)*(.38+1.4*grain.g);
	float line = ink.g*(.23+.58*grain.r+.63*thread.b+sparkle);
	float local = (y-crest)*4.4;
	float soft = pure_clay ? 0. : exp(-local*local)*(1.-smoothstep(.88,1.24,abs(v)));
	ink.g = pressure*(line*(.65+flare)+ink.r*flare*(.18+sparkle)+.063*soft);
	ink.r = (ink.r*wash+.29*soft)*pressure;
	ink.b *= sides*(.09+.49*thread.r+.77*grain.g+.21*ridges);
	float cut = cleft(vec2((u-.16)*2.6,.67+.87*v),du*2.6,dv*1.74);
	ink.rg *= 1.-min(1.,1.5*cut);
	float k = 6.*u;
	float j = floor(k);
	float size = .35+.64*(.5+.5*cos(2.41*j+1.35));
	float dir = 1.-mod(j,2.)*2.;
	float free = smoothstep(.31,.74,room/half_width-1.);
	vec2 leaf = vec2((fract(k)-.5)/size+.5,.5+(1.-dir*v)/(1.12*size));
	float mark = cleft(leaf,du*6./size,dv*1.79/size);
	return vec4(ink,free*(mark*size*(wash+.52*ridges)+.68*cut*grain.r))*taper;
}

vec4 clay_value(vec4 ink) {
	float alpha = max(max(ink.r,ink.g),max(ink.b,ink.a));
	float relief = .15+.48*ink.r+.31*ink.g+.24*ink.b+.51*ink.a;
	return vec4(vec3(relief),smoothstep(.0,.55,alpha));
}
