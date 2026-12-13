shader_type spatial;
render_mode unshaded,cull_disabled;
void vertex(){
	float s=sign(VERTEX.z);
	float r=abs(VERTEX.z);
	float stroke=.13+INSTANCE_CUSTOM.x*(.88-.43*smoothstep(.31,.73,r));
	VERTEX.z=s*r*cos(stroke);
	VERTEX.y+=r*sin(stroke);
}
void fragment(){
	ALBEDO=vec3(.027,.044,.086);
}
