shader_type spatial;
render_mode diffuse_burley, cull_disabled;

// Flat pigments. Optional ramps reuse existing point colours. No pattern, UV,
// illumination, noise, motion, vertex displacement or object lookup is baked in.
uniform vec4 colour : source_color;
uniform vec4 stops[12];
uniform int count=0;
uniform float softness=.8;
uniform float glint=.24;

void fragment() {
	vec3 pigment=colour.rgb;
	if (count>0) {
		pigment=stops[0].rgb;
		for (int j=1;j<count;j++) {
			vec4 low=stops[j-1];
			vec4 high=stops[j];
			pigment+=smoothstep(low.w,high.w,COLOR.r)*(high.rgb-low.rgb);
		}
	}
	ALBEDO=pigment;
	ROUGHNESS=softness;
	SPECULAR=glint;
}
