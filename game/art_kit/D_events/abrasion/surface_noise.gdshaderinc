float mineral(vec2 p){
	vec3 x=fract(p.xyx*vec3(.1371,.1031,.1169));
	x+=dot(x,x.zyx+31.79);
	return fract((x.z+x.y)*x.x);
}
float mottling(vec2 p){
	vec2 cell=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(mineral(cell),mineral(cell+vec2(1.,0.)),f.x),
		mix(mineral(cell+vec2(0.,1.)),mineral(cell+1.),f.x),f.y);
}
