shader_type sky;
uniform float drift_m;
float rnd(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.1087,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float cloud(vec2 p){
	vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(rnd(i),rnd(i+vec2(1,0)),f.x),mix(rnd(i+vec2(0,1)),rnd(i+vec2(1)),f.x),f.y);
}
float strata(vec2 p){
	float v=0.;
	float k=.52;
	for (int i=0;i<6;i++){
		v+=k*cloud(p);
		p=mat2(vec2(1.84,.88),vec2(-.75,1.98))*p+vec2(7.,43.);
		k*=.51;
	}
	return v;
}
void sky(){
	vec2 p=EYEDIR.xy/max(.1,-EYEDIR.z);
	float low=smoothstep(-.24,.004,p.y);
	vec3 sky=mix(vec3(.046,.086,.154),vec3(.519,.305,.229),low);
	sky=mix(sky,vec3(.023,.048,.133),smoothstep(-.03,.17,p.y));
	vec2 disc=p-vec2(-.165,.064);
	float r=length(disc);
	sky+=vec3(1.,.61,.33)*(.46*exp(-r*10.)+.28*exp(-r*48.));
	float terrain=strata(p*vec2(18.,8.));
	float m=(terrain-.48)*.18-.026;
	vec3 valley=mix(vec3(.053,.079,.142),vec3(.24,.21,.27),low);
	float q=cloud(disc*146.)+.34*cloud(disc*476.);
	sky+=vec3(1.,.805,.532)*(1.-smoothstep(.023,.0236,r))*(.88-.26*q);
	vec2 st=p*vec2(6.85,30.)+vec2(-drift_m*.015,13.);
	st.y+=.28*sin(2.2*st.x+drift_m*.011)+cloud(st*1.3)*.56+.22*strata(st*4.35);
	float n=strata(st)+.137*(strata(vec2(1.,3.4)*st*2.)-.52);
	float rim=smoothstep(.436,.549,n)*(1.-smoothstep(.55,.61,n));
	vec3 shade=mix(vec3(.045,.071,.151),vec3(.31,.188,.213),1.-smoothstep(.49,.71,n));
	sky=mix(sky,shade,smoothstep(.38,.665,n)*smoothstep(-.07,.0,p.y)*.94);
	sky+=vec3(.69,.414,.25)*rim*.51;
	sky+=vec3(.67,.49,.31)*exp(-r*45.);
	sky=mix(sky,valley,1.-smoothstep(m,m+.003,p.y));
	COLOR=sky;
}
