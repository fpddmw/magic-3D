shader_type spatial;
render_mode unshaded,cull_back,depth_draw_opaque;

uniform sampler2D moments : filter_nearest, repeat_disable;
uniform int copies = 1;
uniform bool clay = false;
uniform vec3 key=vec3(-.55,.78,.31);
uniform float diameter_m = .018;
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
    float spread=1.+.72*clamp(length(flow.xyz)*.29,0.,1.);
    vec3 pos=head.xyz+vec3(lateral.x,(c-.5)*1.6,lateral.y)*head.w*spread;
    pos+=vec3(cos(theta+wave),.0,sin(wave-theta))*.21*head.w;
    float size=diameter_m*(.53+1.21*pow(hash(id+19.41),2.));
    // Each flight carries a distribution. Fission into lighter shares
    // must not produce a fresh full-sized field of flakes per share.
    size*=smoothstep(mass.z,mass.z+.043,pos.y)*sqrt(1.-exp(-mass.x*124.));
    float turn=theta+wave*(1.+.68*a);
    mat2 twirl=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)));
    VERTEX.yz=twirl*VERTEX.yz;
    NORMAL.yz=twirl*NORMAL.yz;
    VERTEX.xy=twirl*VERTEX.xy;
    NORMAL.xy=twirl*NORMAL.xy;
    VERTEX*=size;
    // A brief exposure of the measured travel brings out changes in
    // direction while retaining the facets of a slow flake.
    vec3 drift=head.xyz-texelFetch(moments,ivec2(1,row),0).xyz;
    vec3 stride=drift/max(.001,length(drift));
    VERTEX+=stride*dot(VERTEX,stride)*min(1.48,length(drift)*12.);
    MODELVIEW_MATRIX[3]=VIEW_MATRIX*vec4(pos,1.);
    glint=mix(.75,1.43,a);
}

void fragment(){
    vec3 normal=mat3(INV_VIEW_MATRIX)*NORMAL;
    vec3 dir=mat3(INV_VIEW_MATRIX)*VIEW;
    float light=max(0.,dot(normal,normalize(key)));
    float sheen=pow(max(0.,dot(normal,normalize(dir+key))),12.);
    vec3 pearl=mix(vec3(.36,.52,.79),vec3(1.86,2.14,2.58),light);
    ALBEDO=clay?vec3(.21+.73*light):glint*(pearl+vec3(3.7,4.2,4.8)*sheen);
}
