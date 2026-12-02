shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D paint:source_color,repeat_enable,filter_linear_mipmap;
instance uniform vec4 clip_a;
instance uniform vec4 clip_b;
instance uniform int lithology=0;
instance uniform float edge_heat=0.;
varying vec3 wp;
varying vec3 wn;
varying vec3 section_position;
void vertex(){
	section_position=VERTEX;
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 w=pow(abs(wn),vec3(5.));w/=max(dot(w,vec3(1.)),.0001);
	vec3 stone=texture(paint,wp.zy*1.83).rgb*w.x+texture(paint,wp.xz*1.83).rgb*w.y+texture(paint,wp.xy*1.83).rgb*w.z;
	float bed=sin(wp.y*37.+wp.x*12.+3.*stone.r);
	ALBEDO=stone*(1.36+.38*bed)+vec3(.018,.021,.021)*smoothstep(.51,1.,wn.y);
	ROUGHNESS=.86;SPECULAR=.17;
	float face=max(dot(clip_a.xyz,section_position)-clip_a.w,dot(clip_b.xyz,section_position)-clip_b.w);
	float exposed=smoothstep(-.026,-.001,face);
	if(lithology==1){
		float fibre=.5+.5*sin(section_position.x*7.+section_position.z*96.+section_position.y*71.+stone.g*16.);
		ALBEDO=mix(vec3(.085,.042,.021),vec3(.29,.168,.082),fibre*.55+exposed*.21+COLOR.r*.12);
	}else if(lithology==2){
		ALBEDO=mix(vec3(.12,.30,.34),vec3(.46,.65,.70),.38*exposed+.21*COLOR.r+.27*abs(bed));
		ROUGHNESS=.40;SPECULAR=.32;
	}else{
		ALBEDO+=vec3(.027,.030,.028)*(COLOR.r+.54*exposed);
	}
	EMISSION=mix(vec3(.74,.022,.014),vec3(1.62,.43,.13),edge_heat)*edge_heat*exposed*(.42+.46*abs(bed));
}
