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
uniform vec4 sigil_color : source_color = vec4(0.95, 0.51, 0.14, 1.0);
uniform float rim_hdr = 0.0;
uniform int motion_signature = -1;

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
	// The unset signature preserves the original amber surface and timing.
	EMISSION = vec3(0.95,0.51,0.14)*rim*(0.23+reserve*(0.24+0.11*breath))*float(sampled);
	if (motion_signature >= 0) {
		float radius = length(UV - vec2(0.5));
		float rate = motion_signature == 2 ? 0.0 : (motion_signature == 3 || motion_signature == 0 ? 1.0 : -1.0);
		float progress = motion_signature == 4 ? UV.x : radius;
		float travel = 0.78 + 0.22 * sin(progress * 44.0 + TIME * rate * 5.0);
		ALBEDO = sigil_color.rgb * (0.14 + bevel * 0.35);
		METALLIC = 0.22;
		EMISSION = sigil_color.rgb * rim * (0.20 + rim_hdr * travel) * float(sampled);
	}
	if (clay) { ALBEDO=vec3(0.46); EMISSION=vec3(0.0); METALLIC=0.0; }
}
