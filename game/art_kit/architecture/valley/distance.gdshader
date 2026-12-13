shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float drift_m;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 point;
varying vec3 n;
void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	float grit=texture(stone,UV*.32).r;
	float dist=length(CAMERA_POSITION_WORLD-point);
	float haze=1.-exp(-max(0.,dist-16.)*.019);
	float low=1.-smoothstep(-4.,5.6,point.y+.36*grit);
	float key=clamp(dot(normalize(n),vec3(-.776,.58,-.3)),0.,1.);
	float glass=step(.956,COLOR.r);
	vec3 shade=COLOR.rgb*(vec3(.25,.29,.46)+vec3(1.68,.92,.55)*key)*(.56+grit*.7);
	float x=point.x-.12*drift_m;
	float mist=sin(.42*x+.18*point.z+point.y*1.7)*.043+.036*cos(x*.23-point.y*2.6)+.029*sin(point.z+.41*x+4.7*point.y);
	vec3 fog=mix(vec3(.183,.176,.26),vec3(.062,.109,.18),low);
	vec3 c=mix(shade,fog,clamp(haze*.81+low*(.41+mist),0.,.98));
	c+=vec3(2.9,1.18,.32)*glass*pow(1.-haze,.72)*(.68+.28*grit);
	ALBEDO=c;
}
