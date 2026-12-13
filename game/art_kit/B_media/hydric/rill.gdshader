shader_type spatial;
render_mode cull_disabled;
#include "clay.gdshaderinc"
#include "optics.gdshaderinc"
uniform sampler2D flux : filter_linear, repeat_disable;
uniform vec3 launch_m_s;
uniform vec3 acceleration_m_s2;
uniform float travel_s;
uniform float flow_time_s;
uniform bool traces = false;
varying float radius;
varying float label;
varying vec3 pos;
varying vec3 radial;
void vertex() {
	float u = clamp(VERTEX.x, 0., 1.);
	float t = travel_s * u;
	// Lagrangian label at the point of emission. The pattern accelerates with the water.
	label = flow_time_s - t;
	vec3 vel = launch_m_s + t * acceleration_m_s2;
	vec3 side = normalize(cross(normalize(vel), abs(normalize(vel).z) < .96 ? vec3(0.,0.,1.) : vec3(0.,1.,0.)));
	vec3 up = normalize(cross(side, vel));
	float q = textureLod(flux, vec2(u,.5), 0.).r;
	radius = sqrt(max(0., q) / (3.14159 * max(.05, length(vel))));
	float ang = .28*sin(10.*label) + .12*cos(21.*label);
	vec2 section = mat2(vec2(cos(ang),sin(ang)),vec2(-sin(ang),cos(ang))) * VERTEX.yz;
	// Centrifugal relief at low speed. Preserve area while widening the sheet.
	float spread = 1. + min(.66, radius * length(acceleration_m_s2) / max(.1,dot(vel,vel)) * 2.);
	section *= vec2(1./spread,spread);
	vec3 r = side * section.x + up * section.y;
	radial = normalize(r);
	float swell = 1.+.095*sin(17.*label+2.*section.y)+.061*sin(41.*label+section.x);
	r += side * (.066*cos(27.*label) + .043*sin(52.*label+section.y));
	VERTEX = t * (launch_m_s + .5*t*acceleration_m_s2) + radius * r * swell;
	pos = VERTEX;
	NORMAL = radial;
}
void fragment() {
	if (radius < .0005) discard;
	ALBEDO = clay_color();
	ROUGHNESS = .73;
	if (!pure_clay) {
		vec3 n = normalize(radial);
		vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW,0.)).xyz);
		float meridian = n.z*.36 + n.y*.24 + n.x*.13;
		vec2 st = vec2(label*1.45, meridian + .061*sin(label*13.+3.*n.z));
		float ink = texture(strokes,st*vec2(.64,2.15)).b;
		vec3 c;
		if (traces) {
			float dash = sin(17.*label+UV.y*51.)*.5+.5;
			if (dash + ink*.69 < .63) discard;
			c = mix(vec3(.16,.68,.85),vec3(1.65,1.83,1.55),dash*ink*1.87);
		} else {
			c = water(n,eye,st,.72, radius*2.);
			c += vec3(.02,.31,.4)*ink*ink;
		}
		ALBEDO = c*.14;
		EMISSION = c*.93;
		ROUGHNESS = .23;
	}
}
