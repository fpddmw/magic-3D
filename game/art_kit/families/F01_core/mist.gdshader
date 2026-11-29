shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform int pack = 0;
uniform float phase = 0.;
uniform float retreat = 0.;
varying vec3 direction;
void vertex() { direction = normalize(VERTEX); }
void fragment() {
    float shell = UV2.x;
    bool corona = pack == 4;
    vec3 n = normalize(direction);
    // Three nested inclinations. The density vanishes across each latitude,
    // across the outer silhouette, and through the gaps along the stream.
    float tilt = -.34 + shell*.14;
    vec3 axis = normalize(vec3(tilt,1.,.40+shell*.18));
    vec3 east = normalize(cross(axis, vec3(0.,0.,1.)));
    float lat = dot(n,axis);
    float lon = atan(dot(n,cross(east,axis)),dot(n,east));
    float t = phase*(corona ? .12 : .41);
    float lane = lat + .13 - .10*sin(2.*lon-t+shell*.75) - .068*(shell-.5);
    vec2 uv = vec2(lon/TAU - t*.085 + shell*.27, lane*1.7+shell*.3);
    vec2 drift = texture(fibers,uv).rg*2.-1.;
    vec2 filament_uv = uv*vec2(2.,.75)+.032*drift+vec2(-t*.033,0.);
    float ink = mix(textureLod(fibers,filament_uv,2.5).b,textureLod(fibers,filament_uv,5.).b,.59);
    float cloud = texture(erosion,uv*vec2(2.,.6)+vec2(-t*.026,0.)).r;
    float profile = exp(-pow(lane/(.126+.074*cloud+.065*shell),2.));
    float contour = clamp(dot(normalize(NORMAL),VIEW),0.,1.);
    float feather = smoothstep(0.,.21,contour);
    float limb = pow(1.-contour, 3.);
    float strands = smoothstep(.15,.88,ink);
    float density = profile*(.16+.84*strands)*(.29+.71*cloud);
    density *= .62+.38*sin(lon-t*.55+shell*.8);
    vec3 smoke = mix(vec3(.10,.105,.13), vec3(.63,.56,.47),strands);
    if (corona) {
        smoke = mix(vec3(.27,.33,.48),vec3(1.,.83,.54),strands);
        float inner = exp(-pow((contour-.38)/.17,2.));
        density = density*.14 + inner*(.12+.22*cloud) + limb*(.32+.30*cloud);
        smoke = mix(vec3(.27,.34,.48),vec3(.82,.70,.49),.38+.33*sin(lon+t*.15)+.18*cloud);
    }
    ALBEDO = smoke*(.72 + .44*limb);
    ALPHA = clamp(density*(corona ? .91 : 1.08)*feather*(1.-retreat),0.,.77);
}
