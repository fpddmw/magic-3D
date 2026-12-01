shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform vec4 silver : source_color;
uniform float life = 1.;
uniform float clock = 0.;

void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1].xyz),INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p=UV*2.-1.;
	float r=length(p), a=atan(p.y,p.x+.000001);
	float limb=.556;
	float d=max(0.,r-limb);
	float tide=.68+.18*sin(3.*a+clock*.24)+.10*sin(8.*a-.37*clock);
	float cusp=exp(-d*99.);
	float grains=texture(fibers,vec2(p.x*.57+.5+clock*.006,p.y*.57+.5)).b;
	tide=mix(tide,tide*(.66+.67*grains),smoothstep(0.,.19,d));
	float corona=exp(-d*(23.-8.*tide));
	float haze=exp(-d*(10.-2.4*tide));
	float edge=(1.-smoothstep(.81,.99,r))*smoothstep(limb-.017,limb-.004,r);
	ALBEDO=silver.rgb*(.42+1.14*corona+3.*cusp);
	ALPHA=edge*life*(.64*corona+.38*haze)*tide;
}
