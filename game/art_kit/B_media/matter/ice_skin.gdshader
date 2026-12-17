shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, depth_prepass_alpha, fog_disabled;

uniform sampler2D behind : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D z_buffer : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D occupancy : filter_linear, repeat_disable;
uniform vec3 lower;
uniform vec3 extent;
// Constant calibration inputs for a mesh with no phase history.
uniform float wetness : hint_range(0.,1.) = 0.;
uniform float entrained : hint_range(0.,1.) = .65;
uniform float stress : hint_range(0.,1.) = .45;
uniform int diagnostic = 0;
varying vec3 local_hit;

#include "ice_field.gdshaderinc"

void vertex() {
	local_hit = VERTEX;
}

void fragment() {
	mat3 basis = mat3(MODEL_MATRIX);
	mat3 chart = mat3(vec3(length(basis[0]),0.,0.),
		vec3(0.,length(basis[1]),0.),vec3(0.,0.,length(basis[2])));
	vec3 normal_world = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 eye_world = normalize(mat3(INV_VIEW_MATRIX)*VIEW);
	// The dry shell on the bench is surrounded by air. The live interface
	// will select the incident medium before invoking the same field query.
	vec3 bend = refract(-eye_world, normal_world, .763);
	vec3 travel;
	IceSample sample_ice = ice_from_field(local_hit, MODEL_MATRIX, normal_world, eye_world,
		bend, chart*local_hit, chart, vec3(wetness,entrained,stress), travel);
	vec3 hit_view = VERTEX+mat3(VIEW_MATRIX)*travel;
	vec4 projected = PROJECTION_MATRIX*vec4(hit_view,1.);
	vec2 uv = clamp(projected.xy/projected.w*.5+.5,vec2(.001),vec2(.999));
	// Reject refractions onto opaque foreground silhouettes (reversed depth).
	if(textureLod(z_buffer,uv,0.).r>FRAGCOORD.z+.000001) uv=SCREEN_UV;
	vec3 transmitted = textureLod(behind,uv,0.).rgb;
	ALBEDO = ice_radiance(sample_ice,light_direction,rim_direction,light_energy,transmitted);
	if(diagnostic==1) ALBEDO = vec3(1.-exp(-sample_ice.path_m),1.-exp(-sample_ice.sky_m),.1);
}
