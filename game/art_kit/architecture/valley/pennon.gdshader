shader_type spatial;
render_mode cull_disabled;
uniform float drift_m;
uniform float wind_m_s;
varying vec2 loom;
void vertex(){
	loom=VERTEX.xy;
	float d=VERTEX.x;
	float lift=smoothstep(0.,2.7,abs(wind_m_s));
	float w=sin(d*6.-drift_m*3.2+VERTEX.y*2.)*.19+sin(d*10.-drift_m*4.7)*.061;
	VERTEX.z+=w*d*lift;
	VERTEX.y+=.2*d*w*lift-d*.11;
	NORMAL.x+=.48*cos(d*6.-drift_m*3.2)*lift;
}
void fragment(){
	float gold=1.-smoothstep(.003,.016,abs(abs(loom.y+.26+.049*loom.x)-.207));
	ALBEDO=mix(vec3(.288,.028,.035),vec3(.68,.324,.094),gold);
	BACKLIGHT=ALBEDO*.67;
	ROUGHNESS=.67;
}
