shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform bool pure_clay = false;
#include "res://art_kit/B_media/optical/stroke.gdshaderinc"

uniform float light_level = 0.;
uniform float transmission = 1.;
uniform vec4 cadence = vec4(0.);
uniform float bearing = 2.76;
uniform float sweep : hint_range(-6.28,6.28) = 4.92;
uniform float arc_width : hint_range(.02,.4) = .329;
uniform vec3 cold : source_color = vec3(.13,.37,1.);
uniform vec3 pearl : source_color = vec3(.29,1.,.89);
uniform vec3 warm : source_color = vec3(1.,.79,.43);
varying vec2 disc;

void vertex() {
	disc = VERTEX.xz*vec2(2.,-2.);
}

void fragment() {
	float r = length(disc);
	float pixel = max(.00001,length(vec2(dFdx(r),dFdy(r))));
	float mask = 1.-smoothstep(1.-.5*pixel,1.+.5*pixel,r);
	if (mask <= 0.) discard;
	float a = atan(disc.y,disc.x+.000001);
	float u = mod(sign(sweep)*(a-bearing),TAU)/max(.0001,abs(sweep));
	// Bow inside the real circumference. The outer edge bounds both the
	// ink and its satellites, even as the centre of the stroke draws in.
	float bow = arc_width*envelope(u);
	float lead = .5+.5*cos(PI*(u-.34));
	float mid = .818-.17*sin(PI*u)+.048*cos(TAU*u+.55)
		-.255*cadence.x*lead+.155*cadence.y*lead;
	mid = min(mid,.96);
	float room = 1.-mid;
	vec4 ink = stroke(u,r-mid,min(arc_width,room),room,pixel,max(.001,abs(sweep)*mid),0.);
	if (abs(sweep)<.0001) ink = vec4(0.);
	float glint = 0.;
	if (accents) {
		float inside = (u-.32)*1.54;
		float radius = mid-.354+.112*inside;
		float margin = mid-radius-bow;
		vec4 turn = stroke(inside,radius-r,.051,margin,pixel,2.92,0.);
		ink.a = max(ink.a,(.18*turn.r+1.37*turn.g+.6*turn.b)*smoothstep(0.,.07,margin));
		float thin = 1.-smoothstep(0.,.004+pixel,abs(.985-r));
		float lift = pow(.5+.5*cos(a+2.55),12.)+.69*pow(.5+.5*sin(a-.5),19.);
		float glints = textureLod(fibre,vec2(a*3./TAU,r*.8),0.).r;
		glint = lift*(thin*(.29+glints)+exp(-34.*(1.-r))*.17);
	}
	ink.rg *= 1.+.33*cadence.x+1.52*cadence.y;
	ink.ba *= (1.-cadence.z)*(1.+cadence.w*2.);
	glint *= (1.-cadence.z)*(1.+cadence.w*3.);
	float body = ink.r;
	float edge = ink.g;
	float weight = smoothstep(.2,.95,envelope(u));
	vec3 tint = mix(cold,pearl,clamp(.21*body+.36*weight-.1,0.,1.));
	vec3 color = cold*.16*body + tint*(.42*body*body+.19*edge)
		+ mix(pearl,vec3(1.,.98,.84),min(1.,weight*edge*.76))*edge*(1.52+2.53*weight)
		+ mix(cold,pearl,.58)*1.42*ink.b + warm*(2.18*ink.a+1.67*glint);
	if (pure_clay) {
		vec4 clay = clay_value(max(ink,vec4(0.,0.,0.,glint)));
		ALPHA = mask*max(1.-transmission,clay.a);
		ALBEDO = mask*clay.rgb*clay.a;
	} else {
		ALPHA = mask*(1.-transmission);
		ALBEDO = mask*light_level*color;
	}
}
