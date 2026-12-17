shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
#include "flight.gdshaderinc"

void vertex(){
    vec3 centre=MODEL_MATRIX[3].xyz;
    float t_age,alpha;
    vec3 p=flight(INSTANCE_CUSTOM,centre,COLOR,t_age,alpha);
    age=t_age;visibility=alpha;seed=COLOR;
    width=length(MODEL_MATRIX[0].xyz);
    float a=(seed.r-.5)*6.283+age*(seed.b-.5)*3.;
    mat2 tilt=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
    VERTEX.xy=tilt*(VERTEX.xy*vec2(.95,.55+.84*seed.r))*width*(.68+age*1.69)*step(.0001,visibility);
    MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),VIEW_MATRIX*vec4(p,1.));
}

// A sparse broken veil, punctuated by short specular facets. All
// variation belongs to this flake and is filtered before it goes subpixel.
float mote(vec2 c){
    vec3 q=fract(c.xyx*vec3(.123,.091,.087));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float frost(vec2 x){
    vec2 a=floor(x),b=fract(x);
    b=b*b*(3.-2.*b);
    return mix(mix(mote(a),mote(a+vec2(1.,0.)),b.x),
        mix(mote(a+vec2(0.,1.)),mote(a+vec2(1.)),b.x),b.y);
}
void fragment(){
    vec2 q=UV*2.-1.;
    float fade=visibility*(1.-smoothstep(.12,.93,length(q)));
    vec2 u=q+5.6*seed.ba;
    float mask=frost(u*4.);
    float shear=frost(vec2(u.y+mask*.2,u.x*.67)*10.);
    float body=smoothstep(.35,.83,.63*mask+.37*shear);
    float falloff=exp(-3.6*dot(q,q));
    vec2 a=abs(q);
    float r=length(q);
    float shine=pow(max(.0,1.-abs(age-.32-.26*seed.b)*4.5),2.)*smoothstep(.54,.92,seed.a);
    float point=1.-smoothstep(.02,.075,r);
    float ray=exp(-100.*min(a.x,a.y)-3.5*max(a.x,a.y));
    float sparkle=shine*(3.5*point+4.*ray);
    ALBEDO=pure_clay?vec3(.65):mix(vec3(.17,.63,1.33),vec3(.67,1.4,2.2),seed.g);
    ALPHA=fade*(body*.106*falloff+.14*point*seed.r+(pure_clay?0.:sparkle));
}
