shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D density_atlas : repeat_disable, filter_linear_mipmap;
uniform vec4 dye : source_color;
uniform vec4 selvage : source_color;
uniform float phase_offset = 0.;
uniform float clock = 0.;
uniform float opacity = 1.;
uniform int motion_signature = 0;

float smoke(vec2 point, float f) {
	vec2 cell=vec2(mod(f,8.),floor(f/8.));
	return texture(density_atlas,(cell+clamp(point,vec2(.012),vec2(.987)))/8.).r;
}
void vertex() {
	float envelope = sin(UV.x*PI);
	VERTEX += NORMAL*envelope*(.075*sin(UV.x*10.0+clock*1.3+phase_offset)+.04*sin(UV.x*18.0-clock*.9+4.0*UV.y));
}
void fragment() {
	float t=UV.x;
	float v=UV.y;
	float f=28.+11.*sin(clock*1.15+phase_offset+t*2.2);
	float curl=sin(8.*t-clock+phase_offset)*.13 + sin(14.*t+v*3.+phase_offset)*.038;
	float flow = motion_signature==0 ? -clock*.14 : clock*.14;
	// Reflected coordinates advect the neutral gas without a hard repeat seam.
	float along=.20+.63*(.5-.5*cos(TAU*(t*1.7+flow+phase_offset*.17)));
	vec2 sample_uv=vec2(along,clamp(.42+.44*v+curl,.14,.96));
	float gas=mix(smoke(sample_uv,floor(f)),smoke(sample_uv,floor(f)+1.),fract(f));
	float rimpos=.22+.105*sin(7.*t-clock*.9+phase_offset)+.036*sin(19.*t+phase_offset);
	float fold=exp(-pow((v-rimpos)/(.057+.075*gas),2.));
	float veil=sin(PI*v);
	float fibers=.5+.5*sin(26.*v+12.*gas+5.*t+phase_offset+2.*sin(15.*t+8.*v-clock));
	float broken=smoothstep(.12,.55,gas+.20*sin(11.*t+phase_offset-clock*.7));
	float eye=smoothstep(.0,.08,t)*(1.-smoothstep(.70,.92,t));
	float ink=pow(max(0.,veil),1.4)*(.57+.64*gas);
	ALBEDO=dye.rgb*(.40+2.70*gas+.63*fibers)+selvage.rgb*(.81*fold*broken+.22*fibers*gas);
	ALPHA=clamp((ink+.36*fold*broken)*eye*opacity,0.,.92);
}
