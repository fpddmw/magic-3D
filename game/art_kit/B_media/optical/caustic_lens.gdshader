shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D view_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D view_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D fibre : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float strength : hint_range(0.,1.) = 0.;
uniform float flow_phase = 0.;

void fragment() {
	float angle = max(.0,dot(VIEW, NORMAL));
	float end = smoothstep(.0,.25,UV.x) * smoothstep(.0,.27,1.-UV.x);
	float swirl = sin(10.*UV.x - flow_phase*1.5 + TAU*UV.y);
	vec3 ink = texture(fibre,vec2(UV.x-flow_phase*(.15/TAU),UV.y*3.)).rgb;
	vec2 offset = (NORMAL.xy + .12*swirl) * vec2(.008,.014) * end * strength;
	offset *= .7 + .5*ink.r;
	vec2 uv = clamp(SCREEN_UV + offset,vec2(.0),vec2(1.));
	// Reverse Z. A nearer opaque surface cannot be pulled inside the lens.
	float clear = step(textureLod(view_depth,uv,0.).r, FRAGCOORD.z);
	vec3 scene = textureLod(view_color,mix(SCREEN_UV,uv,clear),0.).rgb;
	float edge = pow(1.-angle,2.8);
	float trace = abs(NORMAL.x + .07*swirl);
	float filament = 1.-smoothstep(.018,.12+fwidth(trace),trace);
	float heart = exp(-dot(vec2(trace,UV.x-.48),vec2(trace*10.,(UV.x-.48)*79.)));
	vec3 light = vec3(.08,.68,.94)*(.07 + 1.16*edge + .14*ink.g);
	light += (vec3(.67,.96,1.)*filament*(.6+1.45*ink.r) + vec3(.26,.79,1.)*heart*2.15)*end;
	ALBEDO = scene + light*strength;
	ALPHA = sqrt(strength)*end*(.67+.31*angle);
}
