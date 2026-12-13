shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D fibre : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float strength : hint_range(0., 1.) = 0.;
uniform float flow_phase = 0.;
uniform vec3 silver : source_color = vec3(.37,.79,1.);
uniform vec3 gold : source_color = vec3(1.,.69,.28);

void vertex() {
	float curve = sin(UV.x * PI);
	float twist = .086 * curve * sin(flow_phase + COLOR.b * TAU + 5.4 * UV.x);
	VERTEX.xz *= 1. + .16 * curve * sin(4. * UV.x - flow_phase + COLOR.b * TAU);
	VERTEX.xz = mat2(vec2(cos(twist),-sin(twist)),vec2(sin(twist),cos(twist))) * VERTEX.xz;
}

void fragment() {
	float t = UV.x;
	float k = t*11. - flow_phase*2. + COLOR.b*TAU;
	float falloff = smoothstep(.0,.14,t) * smoothstep(.0,.27,1.-t);
	float across = abs(UV.y*2.-1. + .09*sin(k));
	float aa = clamp(fwidth(across),.015,1.);
	float line = 1. - smoothstep(.025,.16+aa*.53,across);
	float veil = max(0., 1.-across);
	vec3 ink = texture(fibre, vec2(t+COLOR.b-flow_phase*(.2/TAU),UV.y)).rgb;
	float gleam = .5+.5*sin(k);
	float sweep = pow(max(0.,gleam),8.) * (.45+1.3*ink.b);
	float satin = (.10+.9*ink.r)*(.38+.49*gleam+.68*sweep);
	float accent = smoothstep(.3,.74,COLOR.g);
	vec3 hue = mix(silver,gold,accent);
	float density = (.39 + .61 * COLOR.r) * mix(.55,1.14,accent);
	vec3 pen = mix(hue,vec3(.9,.98,1.),line*.24);
	vec3 fine = (1.03+3.4*sweep)*pen*line + ink.g*veil*hue*1.69;
	ALBEDO = density * (fine + hue*veil*veil*.37)*satin*1.51;
	ALPHA = strength*falloff;
}
