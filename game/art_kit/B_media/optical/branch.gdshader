shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
#include "res://art_kit/B_media/matter/volume_bounds.gdshaderinc"
#include "res://art_kit/B_media/optical/stroke.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int line_count;
uniform vec4 strokes[4]; // first, end (exclusive), half width and length
uniform vec4 edge_starts[24]; // xyz in world space, w in metres along the line
uniform vec4 edge_ends[24];
uniform vec2 knot_distance[24]; // metres to the closest shared knot before / after the edge
uniform vec3 warm : source_color = vec3(1.,.18,.06);
uniform vec3 ivory : source_color = vec3(1.,.89,.56);
uniform vec3 fringe : source_color = vec3(1.,.46,.13);
uniform float light_level = 1.;
uniform float detail_weight = 1.;

// A stroke can lose its smaller marks as it approaches another support.
// Evaluate at the actual point in space. Foreshortening alone is not contact.
float clearance(int line, vec3 p) {
	float room = 1.e5;
	for (int j=0;j<line_count;j++) {
		if (line==j) continue;
		vec4 spec = strokes[j];
		for (int i=int(spec.x);i<int(spec.y);i++) {
			vec3 ab = edge_ends[i].xyz-edge_starts[i].xyz;
			vec3 q = p-edge_starts[i].xyz;
			float t = clamp(dot(q,ab)/dot(ab,ab),0.,1.);
			room = min(room,length(q-ab*t)-spec.z);
		}
	}
	return room;
}

// At the inner corner the closest foot jumps from one segment to the
// other. Both texture charts must reach the knot on the bisector. The
// outside already has one common foot on the endpoint's round cap.
float shorten(vec3 edge, vec3 adjacent, vec3 radial, vec3 eye) {
	vec3 projected = adjacent-eye*dot(adjacent,eye);
	float scale = length(edge)*length(projected);
	float denom = scale+dot(edge,projected);
	return denom>max(1.e-8,scale*.03) ? max(0.,dot(radial,projected)/denom) : 0.;
}

// Each pixel sees one closest foot and one arc length per continuous line,
// including at corners. Resolve overlaps before blending into the scene.
vec4 trace_line(int line, vec3 eye, vec2 limits, float pixel) {
	vec4 spec = strokes[line];
	float nearest = 1.e10;
	vec3 radial = vec3(0.);
	float hit = 0.;
	int pick = int(spec.x);
	for (int i=int(spec.x);i<int(spec.y);i++) {
		vec4 a = edge_starts[i];
		vec4 b = edge_ends[i];
		vec3 q = a.xyz-entry;
		vec3 ab = b.xyz-a.xyz;
		vec3 projected = ab-eye*dot(ab,eye);
		float t = clamp(-dot(q,projected)/max(dot(projected,projected),1.e-10),0.,1.);
		vec3 to_axis = q+t*ab;
		float depth = -dot(to_axis,eye);
		if (depth < limits.x || depth > limits.y) continue;
		vec3 dr = to_axis+eye*depth;
		float d2 = dot(dr,dr);
		if (d2 < nearest) {
			nearest = d2;
			pick = i;
			hit = t;
			radial = dr;
		}
	}
	if (nearest > 2.4*spec.z*spec.z) return vec4(0.);
	vec4 start = edge_starts[pick];
	vec4 end = edge_ends[pick];
	vec3 ab = end.xyz-start.xyz;
	vec3 edge = ab-eye*dot(ab,eye);
	float before = hit;
	float after = 1.-hit;
	if (pick>int(spec.x)) before -= shorten(edge,start.xyz-edge_starts[pick-1].xyz,radial,eye);
	if (pick+1<int(spec.y)) after -= shorten(edge,edge_ends[pick+1].xyz-end.xyz,-radial,eye);
	float t = before+after>.001 ? clamp(before/(before+after),0.,1.) : hit;
	float u = mix(start.w,end.w,t)/spec.w;
	vec2 gap = knot_distance[pick]+vec2(t,1.-t)*(end.w-start.w);
	float pin = 1.-smoothstep(0.,2.52*spec.z,min(gap.x,gap.y));
	float side = dot(radial,cross(eye,ab)) < 0. ? 1. : -1.;
	return stroke(u,side*sqrt(nearest),spec.z,clearance(line,start.xyz+t*ab),pixel,spec.w,pin);
}

void fragment() {
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 limits = march_limits(eye,INV_VIEW_MATRIX[3].xyz);
	float d = textureLod(scene_depth,SCREEN_UV,0.).r;
	vec4 view = INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.);
	if (view.w>0.) limits.y = min(limits.y,dot(entry-view.xyz/view.w,eye));
	if (limits.y<=limits.x) discard;
	float pixel = 2.*abs(VERTEX.z/PROJECTION_MATRIX[1].y)/VIEWPORT_SIZE.y;
	vec4 ink = vec4(0.);
	for (int i=0;i<line_count;i++) {
		vec4 other = trace_line(i,eye,limits,pixel);
		ink = max(ink,other);
	}
	ink.ba *= detail_weight;
	float body = ink.r;
	float line = ink.g;
	vec3 hue = mix(vec3(.45,.035,.29),warm,smoothstep(.0,.8,body));
	vec3 color = hue*(.37*body+.82*body*body)
		+ mix(fringe,ivory,smoothstep(.04,.83,line))*(4.19*line+.31*line*body)
		+ fringe*(1.18*ink.b)+ivory*(1.54*ink.a);
	if (pure_clay) {
		vec4 clay = clay_value(ink);
		ALBEDO = clay.rgb*clay.a;
		ALPHA = clay.a;
	} else {
		ALBEDO = light_level*color;
		ALPHA = 0.;
	}
}
