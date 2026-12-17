shader_type spatial;
render_mode unshaded,cull_back,depth_draw_opaque;

uniform sampler2D moments : filter_nearest, repeat_disable;
uniform int copies = 1;
uniform bool clay = false;
uniform vec3 key=vec3(-.55,.78,.31);
uniform float diameter_m = .009;
varying float glint;

float hash(float i){
    float t=fract(i*.1031);
    t*=t+19.19;
    return fract(t*(t+t));
}

void vertex(){
    int row=INSTANCE_ID/copies;
    vec4 head=texelFetch(moments,ivec2(0,row),0);
    vec4 flow=texelFetch(moments,ivec2(5,row),0);
    vec3 mass=texelFetch(moments,ivec2(6,row),0).xyz;
    float id=flow.w*19.+float(INSTANCE_ID%copies);
    float a=hash(id+1.1),b=hash(id+2.47),c=hash(id+5.1);
    float theta=6.283*b;
    float wave=dot(head.xyz,vec3(2.1,-4.7,1.7))*(.63+c);
    vec2 lateral=vec2(cos(theta),sin(theta))*sqrt(a);
    vec3 pos=head.xyz+vec3(lateral.x,c-.5,lateral.y)*head.w;
    pos+=vec3(cos(theta+wave),.0,sin(wave-theta))*.21*head.w;
    float size=diameter_m*(.47+1.06*pow(hash(id+19.41),3.));
    size*=smoothstep(mass.z,mass.z+.043,pos.y)*smoothstep(0.,.0019,mass.x);
    float turn=theta+wave*(1.+.68*a);
    mat2 twirl=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)));
    VERTEX.yz=twirl*VERTEX.yz;
    NORMAL.yz=twirl*NORMAL.yz;
    VERTEX.xy=twirl*VERTEX.xy;
    NORMAL.xy=twirl*NORMAL.xy;
    VERTEX*=size;
    MODELVIEW_MATRIX[3]=VIEW_MATRIX*vec4(pos,1.);
    glint=mix(.47,1.31,a);
}

void fragment(){
    vec3 normal=mat3(INV_VIEW_MATRIX)*NORMAL;
    vec3 dir=mat3(INV_VIEW_MATRIX)*VIEW;
    float light=max(0.,dot(normal,normalize(key)));
    float sheen=pow(max(0.,dot(normal,normalize(dir+key))),12.);
    vec3 pearl=mix(vec3(.12,.22,.41),vec3(1.86,2.14,2.58),light);
    ALBEDO=clay?vec3(.21+.73*light):glint*(pearl+vec3(3.7,4.2,4.8)*sheen);
}
