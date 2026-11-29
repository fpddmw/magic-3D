shader_type spatial;
render_mode cull_disabled;

uniform sampler2D strokes : repeat_disable, filter_linear;
uniform sampler2D gilding : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D etching : repeat_enable, filter_linear_mipmap;
uniform float front = 0.0;
uniform vec2 gap = vec2(0.0);
uniform bool sampled = false;
uniform float fill_bind = 0.0;
uniform float breath = 0.0;
uniform bool clay = false;

void fragment() {
	vec3 channels = texture(strokes, UV).rgb;
	float order = channels.g;
	if (channels.r < 0.40 || front <= 0.0 || order > front || (gap.x < gap.y && order >= gap.x && order <= gap.y)) { discard; }
	vec2 surface_uv = vec2(UV.x*1.8+UV.y*0.25, UV.y*3.0);
	vec3 gild = texture(gilding,surface_uv).rgb;
	vec3 chips = texture(etching,surface_uv).rgb;
	float bevel = 1.0 - channels.b;
	float rim = 0.25 + bevel*0.62 + chips.r*0.60;
	float reserve = (1.0-smoothstep(fill_bind-0.018,fill_bind+0.018,order))*fill_bind;
	ALBEDO = vec3(0.24,0.12,0.04) + gild*(0.64+bevel);
	ROUGHNESS = 0.40+chips.g*0.24;
	METALLIC = 0.54;
	EMISSION = vec3(0.95,0.51,0.14)*rim*(0.23+reserve*(0.24+0.11*breath))*float(sampled);
	if (clay) { ALBEDO=vec3(0.46); EMISSION=vec3(0.0); METALLIC=0.0; }
}
