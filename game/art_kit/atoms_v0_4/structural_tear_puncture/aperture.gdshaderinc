// Hole centres and tangent directions are stored on the moving receiver.
// World-space lengths keep a metre circular under non-uniform instance scale.
uniform vec4 tear_centres[8];
uniform vec3 tear_axes_u[8];
uniform vec3 tear_axes_v[8];
uniform vec4 tear_dye:source_color=vec4(.56,.76,.98,1.);
uniform vec4 tear_profiles[64];
uniform int tear_count=0;
vec2 tear_distance(vec3 position, mat4 model) {
	float best=99.,fissure=0.;
	for(int i=0;i<tear_count;i++) {
		vec3 delta=position-(model*vec4(tear_centres[i].xyz,1.)).xyz;
		vec3 u=normalize(mat3(model)*tear_axes_u[i]),v=normalize(mat3(model)*tear_axes_v[i]);
		vec2 uv=vec2(dot(delta,u),dot(delta,v))/tear_centres[i].w;
		float r=length(uv),a=atan(uv.y,uv.x+.000001);
		float sector=mod(a+TAU,TAU)*32./TAU;
		int k=int(floor(sector))%32,j=(k+1)%32;
		float d=fract(sector)*TAU/32.;
		float ra=tear_profiles[i*8+k/4][k%4], rb=tear_profiles[i*8+j/4][j%4];
		float edge=sin(TAU/32.)/(sin(TAU/32.-d)/max(.01,ra)+sin(d)/max(.01,rb));
		if(abs(dot(delta,cross(u,v)))>tear_centres[i].w*.94)continue;
		best=min(best,r-edge);
		float vein=abs(sin(a*6.+.42*sin(a*3.)+1.32*r+.37*sin(r*14.)));
		fissure=max(fissure,(1.-smoothstep(.018,.085,vein))*smoothstep(.97,1.04,r)*(1.-smoothstep(1.10,1.67,r)));
	}
	return vec2(best,fissure);
}
