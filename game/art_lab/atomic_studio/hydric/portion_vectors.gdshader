shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D samples : filter_nearest, repeat_disable;
uniform float interval_s = .027;
varying vec2 local;
varying float strength;
varying float tagged;
varying float extent;

void vertex(){
	int width=textureSize(samples,0).x/2;
	ivec2 site=ivec2(2*(INSTANCE_ID%width),INSTANCE_ID/width);
	vec4 p=texelFetch(samples,site,0);
	vec4 d=texelFetch(samples,site+ivec2(1,0),0);
	strength=sqrt(p.w/(p.w+8.));
	tagged=d.w;
	vec3 head=(VIEW_MATRIX*vec4(p.xyz,1.)).xyz;
	vec3 offset=(mat3(VIEW_MATRIX)*d.xyz)*interval_s;
	vec2 line=offset.xy-offset.z*head.xy/head.z;
	float span=length(line);
	vec2 dir=span>1.e-6?line/span:vec2(0.,1.);
	// Keep subpixel arrows legible in wide inspection views. Only the
	// ink width has a pixel floor. Head, tail and depth stay in metres.
	float pixel=2.*abs(head.z)/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	float r=max(.0021+.0033*strength,pixel*(.98+.78*strength));
	extent=span/r;
	local=vec2(2.*UV.x-1.,mix(1.,-extent-1.,UV.y));
	vec3 point=head-offset*UV.y;
	point.xy+=r*(dir*(1.-2.*UV.y)+vec2(-dir.y,dir.x)*local.x);
	POSITION=PROJECTION_MATRIX*vec4(point,1.);
}

void fragment(){
	float dot_mask=1.-smoothstep(.48,1.,length(local));
	float tail=clamp(1.+local.y/max(.001,extent),0.,1.);
	float body=(1.-smoothstep(.18,.74,abs(local.x)))*tail*step(local.y,0.);
	vec3 ink=mix(vec3(.066,1.14,1.83),vec3(2.4,.70,.078),tagged);
	ALBEDO=ink*(.56+.40*tail)+vec3(.62,.76,.95)*dot_mask;
	ALPHA=strength*max(dot_mask,.69*body);
}
