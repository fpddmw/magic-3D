shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,blend_mix;
uniform sampler2D deposit: filter_linear,repeat_disable;
uniform sampler2D grain: filter_linear_mipmap,repeat_enable;
uniform sampler2D scatter: filter_linear_mipmap,repeat_enable;
uniform mat4 receiver;
uniform vec3 half_size;
uniform float trace=0.;
uniform bool clay=false;
varying vec3 site;
varying vec3 plane;
void vertex(){
	site=(receiver*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	plane=mat3(receiver)*MODEL_NORMAL_MATRIX*NORMAL;
}
// Branches are etched into the local coating. Coverage advances their
// tips from the root. The branch spacing is in metres, independent of UVs.
float fern(vec2 p,float heading,float cover,float seed){
	float c=cos(heading),s=sin(heading);
	vec2 a=mat2(vec2(c,-s),vec2(s,c))*p;
	a*=vec2(11.,5.8);
	vec2 tile=floor(a);
	float h=fract(sin(dot(tile,vec2(31.7,93.4))+seed)*1631.);
	vec2 q=fract(a);
	q.x-=.31+.35*h+.11*sin(3.8*q.y+h*5.);
	q.y=fract(q.y+.27*sin(3.4*tile.x+seed));
	float hgt=(.48+.49*h)*smoothstep(.02,.84,cover);
	float shaft=abs(q.x);
	float height=q.y-shaft*.54;
	float width=.035+.34*max(0.,1.-q.y);
	float f=height*(8.+6.*h)+h;
	float rib=abs(fract(f)-.5);
	float aa=clamp(fwidth(f),.016,.29);
	float comb=(1.-smoothstep(.07,.115+aa,rib))*smoothstep(0.,.11,width-shaft);
	float trunk=1.-smoothstep(.003,.026+aa*.11,shaft);
	return max(comb,trunk)*smoothstep(0.,.08,height)*(1.-smoothstep(hgt-.09,hgt,q.y));
}
void fragment(){
	vec3 n=abs(plane);
	int axis=n.x>n.y && n.x>n.z?0:(n.y>n.z?1:2);
	int u=(axis+1)%3,v=(axis+2)%3;
	vec2 p=vec2(site[u],site[v]);
	vec2 uv=p/vec2(half_size[u],half_size[v])*.5+.5;
	float face=float(axis*2)+step(0.,plane[axis]);
	vec4 field=texture(deposit,(clamp(uv,vec2(.022),vec2(.978))+vec2(face,0.))/vec2(6.,1.));
	vec4 g=texture(grain,p*2.6);
	vec4 b=texture(scatter,p*1.91);
	float density=1.-exp(-field.b*4.);
	float water=1.-exp(-field.r*4.);
	float ice=1.-exp(-field.g*4.);
	float speck=clamp(.51*g.r+.32*b.a+.17*g.b,0.,1.);
	float r=smoothstep(.025,.68,density+(speck-.5)*.39)*smoothstep(0.,.12,density);
	float a=.49*field.a/max(.00001,field.b);
	vec2 xy=axis==0?p.yx:p;
	xy+=.012*(g.rg-.5);
	float feathers=max(fern(xy*.85,a-.43,r,.7),.56*fern(xy*1.36,a+.71,r,2.1));
	float halo=pow(1.-max(0.,dot(normalize(NORMAL),normalize(VIEW))),2.);
	float white=clamp(.08+.70*feathers+.38*speck+.26*b.r+.13*halo,0.,1.);
	vec3 coat=mix(vec3(.065,.18,.31),vec3(.95,1.27,1.55),white);
	vec3 slick=mix(vec3(.009,.025,.056)+.11*b.b,vec3(.05,.2,.33)+.28*b.b+.19*g.g,ice)+.39*halo;
	float dry=trace*.14*smoothstep(.34,.68,speck);
	float frost=max(dry,r*(.49+.51*white));
	ALBEDO=clay?vec3(.62):mix(slick,coat,clamp(frost*1.45,0.,1.));
	ALPHA=max(frost,max(water*.81,ice*.88));
}
