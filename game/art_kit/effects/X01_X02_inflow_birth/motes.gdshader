shader_type spatial;
render_mode unshaded,cull_disabled,skip_vertex_transform,depth_draw_never;
uniform sampler2D depth : hint_depth_texture, repeat_disable;
varying vec4 grain;
void vertex(){
	grain = COLOR;
	bool silk = COLOR.g < .17;
	vec2 dims = silk ? vec2(.009,.12+.22*COLOR.r) : vec2(.010,.017)*(.55+1.65*COLOR.r);
	vec2 axis = normalize(MODELVIEW_MATRIX[1].xy+vec2(.00001));
	vec2 side = vec2(axis.y,-axis.x);
	VERTEX = MODELVIEW_MATRIX[3].xyz+vec3(side*VERTEX.x*dims.x+axis*VERTEX.y*dims.y,0.);
}
void fragment(){
	vec2 q = UV*2.-1.;
	float mask = 1.-smoothstep(.15,1.,dot(q,q));
	vec4 bg = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(depth,SCREEN_UV).r,1.);
	bool silk = grain.g < .17;
	vec3 ash = mix(vec3(.047,.043,.039),vec3(.52,.46,.36),grain.r);
	if(grain.b>.35 && grain.b<.65) { ash = mix(vec3(.12,.06,.035),vec3(.84,.37,.105),grain.r); }
	ALBEDO = silk ? vec3(.031,.029,.027) : ash;
	ALPHA = grain.a*mask*(silk ? .63 : .89)*smoothstep(.0,.08,VERTEX.z-bg.z/bg.w);
}
