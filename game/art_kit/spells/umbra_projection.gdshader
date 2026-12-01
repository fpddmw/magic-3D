shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D mist_ring : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color;
uniform vec4 sharp : source_color;
uniform vec4 umbra : source_color;
uniform vec3 size_m;
uniform float hdr;
uniform float reveal;
uniform float strength = 1.0;
varying flat mat4 clip_to_stamp;

void vertex() {
	clip_to_stamp = inverse(PROJECTION_MATRIX * MODELVIEW_MATRIX);
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = clip_to_stamp * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 local = surface.xyz / surface.w;
	vec3 metres = local * size_m;
	vec3 normal = cross(dFdx(metres), dFdy(metres));
	vec2 p = local.xz * 2.0;
	float r2 = dot(p, p);
	if (depth <= 0.0 || abs(local.y) > 0.5 || r2 >= 1.0 ||
			normal.y * normal.y < 0.36 * dot(normal, normal)) {
		discard;
	}
	float r = sqrt(r2);
	float a = atan(p.y, p.x + 0.00001);
	float progress = fract(a / TAU + 0.5);
	float draw = smoothstep(-0.06, 0.04, reveal - progress) * smoothstep(0.0, 0.045, reveal);
	float oil = texture(mist_ring, (vec2(2.5, 3.5) + p * 0.35) / 8.0).r;
	float thread = 0.63 + 0.24 * sin(5.0*a + 0.75*sin(3.0*a)) + 0.11*sin(13.0*a + 17.0*r);
	float edge = r + 0.0026*sin(6.0*a) + 0.003*(oil - 0.4);
	float aa = max(fwidth(edge), 0.0008);
	float rim = 1.0 - smoothstep(0.037-aa, 0.037+aa, abs(edge-0.913));
	float hair = 1.0 - smoothstep(0.006-aa, 0.006+aa, abs(edge-0.863));
	float halo = exp2(-21.0 * abs(edge-0.902));
	float dark = 0.96 * (1.0-smoothstep(0.886, 0.94, r));
	float swirl = 0.5 + 0.5*cos(2.0*a + 18.0*r + 1.4*sin(3.0*a-12.0*r));
	vec3 velvet = umbra.rgb*(0.92+2.5*swirl) + vec3(0.014,0.006,0.022)*exp2(-4.0*r)*swirl*(0.48+oil);
	vec3 purple = tint.rgb * vec3(0.73,0.49,0.54);
	float pigment = rim*(0.22+0.45*thread+0.59*oil)*hdr + halo*0.52;
	pigment += 0.25*exp2(-19.0*abs(r-0.54-0.045*sin(2.0*a+2.0)))*(0.3+0.7*swirl);
	float alpha = max(dark,max(rim,max(hair,halo*0.40)));
	ALBEDO = (velvet*dark + purple*pigment + sharp.rgb*hair*(0.5+0.5*thread)*1.25)/max(alpha,0.001);
	ALPHA = draw*strength*alpha;
}
