shader_type spatial;
render_mode unshaded,cull_back,depth_draw_opaque;
#include "flight.gdshaderinc"

uniform vec3 key=vec3(-.55,.78,.31);

void vertex(){
    vec3 centre=MODEL_MATRIX[3].xyz;
    float t_age,alpha;
    vec3 p=flight(INSTANCE_CUSTOM,centre,COLOR,t_age,alpha);
    age=t_age;visibility=alpha;seed=COLOR;
    width=length(MODEL_MATRIX[0].xyz);
    float a=age*(3.+19.*seed.r);
    mat2 turn=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
    VERTEX.xy=turn*VERTEX.xy;
    NORMAL.xy=turn*NORMAL.xy;
    VERTEX.yz=turn*VERTEX.yz;
    NORMAL.yz=turn*NORMAL.yz;
    VERTEX.z*=.64+1.3*seed.a;
    VERTEX*=sqrt(visibility);
    MODELVIEW_MATRIX[3]=VIEW_MATRIX*vec4(p,1.);
}

void fragment(){
    vec3 n=mat3(INV_VIEW_MATRIX)*NORMAL;
    vec3 v=mat3(INV_VIEW_MATRIX)*VIEW;
    float edge=pow(1.-max(.0,dot(n,v)),3.);
    float face=max(0.,dot(n,key));
    float flash=pow(max(0.,dot(reflect(-v,n),normalize(vec3(.22,.79,-.51)))),6.);
    vec3 color=mix(vec3(.074,.26,.56),vec3(1.15,1.86,2.46),face);
    color+=vec3(.45,.97,1.5)*(edge+5.3*flash);
    ALBEDO=pure_clay?vec3(.23+.7*face):color*(.85+1.45*seed.g);
}
