shader_type spatial;
render_mode cull_disabled;
uniform sampler2D slate : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D etch : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() { local_pos=VERTEX; }
void fragment() {
	vec2 p=local_pos.xy+local_pos.z*vec2(0.83,0.19);
	vec3 rock=texture(slate,p*1.7).rgb;
	float band=1.0-smoothstep(0.003,0.011,min(abs(local_pos.y-1.248),abs(local_pos.y-0.143)));
	float pin=1.0-smoothstep(0.002,0.006,abs(abs(local_pos.x)-0.236));
	pin*=step(0.27,local_pos.y)*step(local_pos.y,1.13)*step(0.283,local_pos.z);
	vec3 old_gold=vec3(0.15,0.087,0.035)+texture(etch,p*2.6).rgb;
	float tooling=max(band,pin);
	ALBEDO=mix(vec3(0.085,0.097,0.096)+rock*0.83,old_gold,tooling);
	METALLIC=0.15+0.52*tooling;
	ROUGHNESS=0.61-0.24*tooling;
}
