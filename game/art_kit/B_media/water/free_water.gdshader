shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void fragment(){
	float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
	vec3 n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float top=smoothstep(.18,.9,n.y);
	ALBEDO=mix(vec3(.047,.159,.276),vec3(.169,.54,.626),top)+rim*vec3(.38,.56,.62);
	BACKLIGHT=ALBEDO*.48;
	ROUGHNESS=.29;
	SPECULAR=.4;
}
