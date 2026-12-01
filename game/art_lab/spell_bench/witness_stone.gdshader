shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx,cull_back;
uniform sampler2D pigment : source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D chisel : repeat_enable,filter_linear_mipmap;
uniform float dampness = 0.22;
void fragment() {
	vec2 uv=UV*vec2(2.84,2.31);
	vec3 stone=texture(pigment,uv).rgb;
	vec3 relief=texture(chisel,uv).rgb;
	float worn=smoothstep(.022,.057,max(stone.r,stone.g));
	ALBEDO=(stone*2.8+vec3(.009,.013,.014))*mix(.83,1.08,COLOR.r);
	NORMAL_MAP=vec3(relief.rg,1.0);
	NORMAL_MAP_DEPTH=.96;
	ROUGHNESS=mix(.87,.50,worn*dampness);
	SPECULAR=.27;
}
