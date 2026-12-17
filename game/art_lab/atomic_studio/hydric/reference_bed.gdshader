shader_type spatial;
render_mode cull_back, unshaded, shadows_disabled;
#include "res://art_kit/D_events/D03_surface_film/wet_contact.gdshaderinc"
#include "res://art_kit/B_media/matter/solid_receiver.gdshaderinc"
uniform sampler3D field : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
uniform bool occupied = false;
varying vec3 world_pos;

void vertex() {
	VERTEX = (VERTEX-vec3(0.,1.,0.))*vec3(42.,.06,42.);
	world_pos = VERTEX;
}

float grid(vec2 p) {
	vec2 f = abs(fract(p+.5)-.5)/max(vec2(.0001),fwidth(p));
	return 1. - smoothstep(.06,1.05,min(f.x,f.y));
}

uniform bool inspect_film = false;

void fragment() {
	vec2 p = world_pos.xz;
	float fade = exp(-.079*dot(p,p));
	float rule = (.27*grid(p*2.)+.73*grid(p));
	vec3 slate = mix(vec3(.002,.004,.012),vec3(.025,.054,.081),fade);
	float shade = solid_depth(world_pos);
	vec2 uv = (p-lower.xz)/max(extent.xz,vec2(.001));
	if (occupied && all(greaterThan(uv,vec2(0.))) && all(lessThan(uv,vec2(1.)))) {
		for (int i=0;i<16;++i) {
			float t = (float(i)+.5)/16.;
			vec3 val = textureLod(field,vec3(uv.x,t,uv.y),0.).rgb;
			float y = lower.y+t*extent.y;
			shade += (val.r+val.g)*.105*extent.y/(.5+y);
			if (i==0 && lower.y<.001) shade += min(.76,val.b*10.);
		}
	}
	vec2 film=water_film(world_pos,.42,1.);
	slate=mix(slate,slate*vec3(.36,.45,.56),film.x);
	slate+=vec3(.017,.049,.066)*(film.x-film.y)*.63+film.y*vec3(.0,.010,.019);
	if (inspect_film) {
		vec2 st=(world_pos.xz-film_origin.xz)/film_extent;
		float coat=textureLod(film_cells,st,0.).r;
		if (any(lessThan(st,vec2(0.)))||any(greaterThan(st,vec2(1.)))||!film_enabled) coat=0.;
		slate=vec3(.017)+vec3(.45,.49,.53)*sqrt(coat);
	}
	ALBEDO = (slate + fade*rule*vec3(.013,.019,.024)) * (1.-.86*smoothstep(.0,1.0,shade));
}
