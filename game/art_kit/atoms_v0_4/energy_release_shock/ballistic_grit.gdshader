shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform float age;
uniform float reach;
uniform float energy;
uniform float launch_height;
uniform vec3 shape;
uniform float tangential;
uniform vec4 pigment:source_color;
uniform vec4 glow:source_color;
uniform float glow_gain;
mat3 tumble(vec3 v){
	vec3 c=cos(v),s=sin(v);
	return mat3(vec3(c.y*c.z+s.y*s.x*s.z,c.x*s.z,-s.y*c.z+c.y*s.x*s.z),
		vec3(-c.y*s.z+s.y*s.x*c.z,c.x*c.z,s.y*s.z+c.y*s.x*c.z),vec3(s.y*c.x,-s.x,c.y*c.x));
}
void vertex(){
	vec4 k=INSTANCE_CUSTOM;
	float angle=float(INSTANCE_ID)*2.399963+.34*k.x;
	float s=max(0.,age-k.z*.14);
	vec3 n=vec3(cos(angle),0.,sin(angle));
	float velocity=reach*(1.6+2.2*k.x)*energy;
	vec3 p=(n+vec3(-n.z,0.,n.x)*tangential*(k.w-.24))*velocity*s;
	p.y=max(.035,launch_height+(1.9+k.z*3.5)*s-6.8*s*s);
	float life=smoothstep(0.,.065,s)*(1.-smoothstep(.51+k.y*.23,1.59+k.y*.2,s));
	float size=clamp(reach*.29,.12,1.2)*(.5+1.2*k.y)*life;
	mat3 rotation=tumble(vec3(angle+s*6.,2.*angle,s*9.));
	VERTEX=p+rotation*(VERTEX*shape*max(.001,size));
	NORMAL=rotation*normalize(NORMAL/shape);
}
void fragment(){
	ALBEDO=pigment.rgb;
	ROUGHNESS=.85;
	EMISSION=glow.rgb*glow_gain;
}
