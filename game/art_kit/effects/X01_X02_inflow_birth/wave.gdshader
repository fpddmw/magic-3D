shader_type spatial;
render_mode unshaded,skip_vertex_transform,cull_disabled,depth_draw_never,fog_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float front = .1;
uniform float strength = 1.;
varying vec2 projected_radius;
void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float radius = 3.65*length(MODEL_MATRIX[0].xyz);
	VERTEX = center + vec3(VERTEX.xy*radius*2.,0.);
	POSITION = PROJECTION_MATRIX*vec4(VERTEX,1.);
	projected_radius = .5*radius*vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1])/max(.1,-center.z);
}
float scene_z(vec2 uv, mat4 inv) {
	vec4 p = inv*vec4(uv*2.-1.,texture(depth,uv).r,1.);
	return p.z/p.w;
}
void fragment(){
	vec2 q = UV*2.-1.;
	float r = length(q);
	float band = (r-front)/(.047+.065*front);
	float edge = exp(-band*band);
	float bend = (.65-band)*edge*(1.-smoothstep(.70,.99,front));
	vec2 offset = q/max(.001,r)*projected_radius*strength*.23*bend;
	vec2 tap = clamp(SCREEN_UV+offset,vec2(.001),vec2(.999));
	float gap = VERTEX.z-max(scene_z(tap,INV_PROJECTION_MATRIX),scene_z(SCREEN_UV,INV_PROJECTION_MATRIX));
	ALBEDO = texture(scene,tap).rgb;
	ALPHA = smoothstep(.0,.12,gap)*smoothstep(.006,.21,edge)*(1.-smoothstep(.94,1.,front));
}
