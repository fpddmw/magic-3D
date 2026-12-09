shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D paint:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D relief:repeat_enable,filter_linear_mipmap;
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
	vec4 rel=texture(relief,wp.zy*1.83)*w.x+texture(relief,wp.xz*1.83)*w.y+texture(relief,wp.xy*1.83)*w.z;
	float bed=sin(wp.y*37.+wp.x*12.+3.*stone.r);
	float face=max(dot(clip_a.xyz,section_position)-clip_a.w,dot(clip_b.xyz,section_position)-clip_b.w);
	float exposed=smoothstep(-.026,-.001,face);
	NORMAL_MAP=vec3(rel.rg*.72+.14,1.);
	NORMAL_MAP_DEPTH=.95;
	AO=clamp(.52+.48*rel.a,0.3,1.0);
	if(lithology==1){
		float fibre=.5+.5*sin(section_position.x*7.+section_position.z*96.+section_position.y*71.+stone.g*16.);
		ALBEDO=mix(vec3(.075,.038,.018),vec3(.26,.152,.074),fibre*.55+exposed*.21+COLOR.r*.12);
		ROUGHNESS=clamp(.68+.20*rel.b,0.45,0.92);
		SPECULAR=.22;
	}else if(lithology==2){
		float ice_grain=clamp(.32*exposed+.24*COLOR.r+.28*abs(bed)+.16*rel.r,0.0,1.0);
		ALBEDO=mix(vec3(.02,.10,.15),vec3(.32,.66,.78),ice_grain);
		ROUGHNESS=.08;
		SPECULAR=.85;
		CLEARCOAT=.92;
		CLEARCOAT_ROUGHNESS=.04;
	}else{
		ALBEDO=clamp(stone*vec3(.32,.36,.40)*(1.05+.28*bed)+vec3(.018,.024,.028)*smoothstep(.51,1.,wn.y),vec3(.02),vec3(.24));
		ALBEDO+=vec3(.024,.030,.034)*(COLOR.r+.48*exposed);
		ROUGHNESS=clamp(.58+.28*rel.b-.16*exposed,0.42,0.92);
		SPECULAR=.24;
	}
	EMISSION=mix(vec3(.74,.022,.014),vec3(1.62,.43,.13),edge_heat)*edge_heat*exposed*(.42+.46*abs(bed));
}
