// Read-only camera-aligned section. Each arrow is evaluated once in the
// same world plane, so its head and tail cannot report different velocities.
uniform sampler3D velocity_field : filter_linear, repeat_disable;
uniform sampler3D ink_field : filter_linear, repeat_disable;
uniform bool section = false;
uniform vec3 section_center;

float line_distance(vec2 p,vec2 a,vec2 b) {
	vec2 ab=b-a;
	return length(p-a-ab*clamp(dot(p-a,ab)/max(.000001,dot(ab,ab)),0.,1.));
}

vec3 section_color(vec3 p,mat3 camera,float level) {
	vec2 grid=vec2(dot(p-section_center,camera[0]),dot(p-section_center,camera[1]))/(pitch*.59);
	vec2 local=fract(grid+.5)-.5;
	vec3 node=p-(camera[0]*local.x+camera[1]*local.y)*pitch*.59;
	vec3 uvw=(node-lower)/extent;
	vec3 vel=textureLod(velocity_field,uvw,0.).xyz;
	vec2 planar=vec2(dot(vel,camera[0]),dot(vel,camera[1]));
	float speed=length(planar);
	vec2 dir=planar/max(speed,.0001);
	vec2 glyph=vec2(dot(dir,local),dot(vec2(-dir.y,dir.x),local));
	float len=.074+.30*(1.-exp(-speed*1.8));
	float stem=line_distance(glyph,vec2(-len,0.),vec2(len,0.));
	float head=line_distance(vec2(glyph.x,abs(glyph.y)),vec2(len,0.),vec2(len*.35,.14));
	float weight=(1.-smoothstep(.019,.047,min(stem,head)))*smoothstep(.016,.1,speed);
	weight*=smoothstep(level,level+.032,density(node,level));
	vec4 trace=textureLod(ink_field,(p-lower)/extent,0.);
	vec3 tint=mix(vec3(.007,.023,.056),vec3(.016,.20,.27),clamp(.30+trace.r,0.,1.));
	tint+=vec3(.08,.14,.13)*trace.g;
	tint+=vec3(.06,.15,.18)*(1.-smoothstep(level,level+.13,density(p,level)));
	vec3 accent=mix(vec3(1.,.40,.12),vec3(.08,.98,.83),smoothstep(-.35,.35,dir.x));
	return mix(tint,accent,weight);
}
