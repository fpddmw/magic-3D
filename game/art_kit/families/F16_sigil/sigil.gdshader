shader_type spatial;
render_mode cull_disabled;

uniform sampler2D strokes : repeat_disable, filter_linear;
uniform sampler2D gilding : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D etching : repeat_enable, filter_linear_mipmap;
uniform float written = 0.0;
uniform float fill_bind = 0.0;
uniform float breath = 0.0;
uniform float activation = -1.0;
uniform bool clay = false;
uniform float burin_at = -1.0;
uniform float burin_gain = 0.0;
uniform float relay_gain = 1.0;

void fragment() {
	vec3 channels = texture(strokes, UV).rgb;
	float order = channels.g;
	if (channels.r < 0.40 || written <= 0.0 || order > written) { discard; }
	vec2 surface_uv = vec2(UV.x*1.8+UV.y*0.25, UV.y*3.0);
	vec3 gild = texture(gilding,surface_uv).rgb;
	vec3 chips = texture(etching,surface_uv).rgb;
	float bevel = 1.0 - channels.b;
	float rim = 0.25 + bevel*0.62 + chips.r*0.60;
	float reserve = (1.0-smoothstep(fill_bind-0.018,fill_bind+0.018,order))*fill_bind;
	float head = burin_gain*(1.0-smoothstep(0.0,0.029,abs(burin_at-order)));
	float relay = 1.0-smoothstep(0.012,0.112,abs(activation-order));
	ALBEDO = vec3(0.24,0.12,0.04) + gild*(0.64+bevel);
	ROUGHNESS = 0.40+chips.g*0.24;
	METALLIC = 0.54;
	EMISSION = vec3(0.95,0.51,0.14)*rim*(0.23+reserve*(0.24+0.11*breath)+head*1.45+relay*relay_gain*2.75);
	if (clay) { ALBEDO=vec3(0.46); EMISSION=vec3(0.0); METALLIC=0.0; }
}
