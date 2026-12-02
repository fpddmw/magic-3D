shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform sampler2D mineral:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D fault:repeat_disable,filter_linear_mipmap;
uniform int kind=0; // socket, charcoal, torn tenon, gravitational spall
uniform float opacity=1.;
float hash(vec2 p){return fract(sin(dot(p,vec2(17.17,61.73)))*4194.14);}
float noise2(vec2 p){vec2 c=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(c),hash(c+vec2(1,0)),f.x),mix(hash(c+vec2(0,1)),hash(c+1.),f.x),f.y);}
void fragment(){
	vec2 p=2.*UV-1.;
	float a=atan(p.y,p.x+.0001),r=length(p);
	float grain=noise2(p*18.)+.55*noise2(p*45.);
	float b=kind==2 ? max(abs(p.x),abs(p.y)) : pow(pow(abs(p.x),3.)+pow(abs(p.y),3.),.3333);
	float lip=.54+.046*sin(5.*a)+.039*sin(9.*a+.71)+grain*.063;
	float mask=1.-smoothstep(lip-.012,lip+.016,b);
	float ledge=smoothstep(lip-.18,lip-.04,b)*(1.-smoothstep(lip-.035,lip+.009,b));
	vec3 pigment=texture(mineral,UV*(kind==2 ? vec2(1.2,4.9):vec2(3.6))).rgb;
	vec3 bed=mix(vec3(.008,.010,.012),pigment*(kind==2?vec3(1.55,.75,.35):vec3(.73)),.38+.32*grain);
	float directional=.39+.61*max(0.,dot(normalize(p+.0001),vec2(-.53,.848)));
	vec3 stone=mix(bed,vec3(.12,.115,.096)*(.47+.61*grain),ledge*directional);
	float breaks=texture(fault,UV).r*smoothstep(.19,.49,r)*(1.-smoothstep(.75,.99,r));
	float ash=(1.-smoothstep(.33,.9,r+.10*grain));
	if(kind==1){stone=mix(vec3(.014,.010,.011),vec3(.080,.043,.029),grain*.54);mask=ash;}
	// Angular branches fork and taper; outside the gouge the original deck shows through.
	float sector=(a/TAU+.5)*11.;
	float id=floor(sector),s=fract(sector)-.5;
	float jog=noise2(vec2(r*8.,id*12.))-.5;
	float ray=abs(s+.24*jog+.23*sin(id*7.5));
	float feather=max(.009,fwidth(ray));
	float faultline=1.-smoothstep(.003,.010+min(feather,.016),ray*(.29+r));
	float extent=.79+.13*sin(6.*a+.42);
	faultline*=smoothstep(.07,.21,r)*(1.-smoothstep(extent-.10,extent,r));
	if(kind==3){
		float crushed=noise2(p*25.)*.55+noise2(p*63.)*.45;
		float crater=1.-smoothstep(.17,.36,r+grain*.055);
		mask=crater*mix(.67,1.,crushed);
		stone=mix(vec3(.013,.016,.020),vec3(.13,.12,.11),crushed*crushed);
		breaks=max(breaks*.57,faultline);
	}else if(kind==0){
		stone*=mix(.56,1.33,noise2(p*36.));
		breaks=max(breaks*.70,.92*faultline);
	}
	ALBEDO=mix(stone,vec3(.009,.012,.014),breaks);
	ALPHA=clamp(max(mask,breaks*1.7)*opacity,0.,1.);
}
