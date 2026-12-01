shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D mist_ring : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color;
uniform vec4 sharp : source_color;
uniform vec4 umbra : source_color;
uniform bool eclipse = false;
uniform float hdr = 2.0;
uniform float reveal = 0.0;

float brush(float distance_to_line, float width) {
	float aa = max(fwidth(distance_to_line), 0.0007);
	return 1.0 - smoothstep(width-aa, width+aa, abs(distance_to_line));
}
float triangle_line(vec2 p) {
	vec2 n = vec2(0.8660254,-0.5);
	return max(dot(abs(vec2(p.x,0.0)),n) + p.y*n.y, p.y);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float a = atan(p.y,p.x+0.000001);
	float sweep = fract(a/TAU+.5);
	float draw = smoothstep(-.06,.04,reveal-sweep)*smoothstep(.0,.045,reveal);
	float fibers = .62+.20*sin(5.0*a+.7*sin(3.0*a))+.13*sin(13.0*a+20.0*r);
	vec2 brush_uv=vec2(.49+.31*cos(a+.21*sin(3.*a)),.50+.32*sin(a+.27*cos(4.*a)));
	float oil=texture(mist_ring,(vec2(2.,3.)+brush_uv)/8.).r;
	float ink_r = r+.0025*sin(6.0*a)+.0019*sin(17.0*a+r*4.0)+.0028*(oil-.4);
	float outer = brush(ink_r-.913, eclipse ? .037 : .012);
	float inner = brush(ink_r-(eclipse ? .863 : .854), eclipse ? .006 : .009);
	float inner_ring = brush(r-.46,.009);
	float chords = brush(triangle_line(p)-.395,.0065);
	chords=max(chords,brush(triangle_line(-p)-.395,.0065));
	float halo = exp(-abs(ink_r-.902)*(eclipse ? 14.0 : 24.0));
	float wash = (.5+.5*sin(r*25.0-3.0*a+.6*sin(a*4.0)))*.12;
	float dark_disc = eclipse ? (1.0-smoothstep(.886,.93,r)) : 0.0;
	float hair = eclipse ? inner : max(inner,max(chords,inner_ring));
	float glaze = eclipse ? dark_disc*.94 : .06*(1.0-smoothstep(.0,.92,r));
	float solid = max(outer,hair*.9);
	float opacity=max(glaze,max(solid,halo*(eclipse ? .40 : .32)));
	float swath=.5+.5*cos(2.*a+18.*r+1.5*sin(3.*a-12.*r));
	vec3 field=eclipse ? umbra.rgb*(.92+2.5*swath)+vec3(.014,.006,.022)*exp(-2.8*r)*swath*(.48+oil) : tint.rgb*.18;
	vec3 glaze_light;
	if(eclipse){
		vec3 purple=tint.rgb*vec3(.73,.49,.54);
		glaze_light=purple*(outer*(.22+.45*fibers+.59*oil)*hdr+halo*.52);
		glaze_light+=sharp.rgb*inner*(.50+.50*fibers)*1.25;
		glaze_light+=purple*.25*exp(-abs(r-.54-.045*sin(a*2.+2.))*13.)*(.3+.7*swath);
	} else {
		vec3 teal=tint.rgb*vec3(.23,1.0,1.17);
		glaze_light=teal*(outer*(.40+.63*fibers+.52*oil)+halo*.36+hair*(.30+.34*fibers))*hdr;
		glaze_light+=sharp.rgb*.30*brush(ink_r-.915,.0025)*fibers;
	}
	ALBEDO=(field*glaze+glaze_light)/max(opacity,.001);
	ALPHA=opacity*draw;
}
