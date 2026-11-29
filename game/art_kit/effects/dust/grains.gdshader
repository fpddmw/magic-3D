shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never;
uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, repeat_disable;
varying vec4 grain;
void vertex() {
    grain = COLOR;
    bool wave = COLOR.g>.94 && (abs(COLOR.b-.25)<.02 || COLOR.b>.7);
    bool impact = COLOR.b>.24 && COLOR.b<.3;
    bool hot = COLOR.b>.4;
    float r = COLOR.r;
    vec2 dims = vec2(.021,.027)*(.6+r);
    if (COLOR.g<.22) { dims = vec2(.008,.064)*(.7+r); }
    if (COLOR.g>.80) { dims = vec2(.063,.091)*(.7+r); }
    if (wave) { dims = (impact ? vec2(.33,.29) : vec2(.77,.52))*(.65+.85*r); }
    else if(COLOR.b>.7) { dims *= vec2(1.65,2.25); }
    vec3 center = MODELVIEW_MATRIX[3].xyz;
    vec2 heading = normalize((MODELVIEW_MATRIX[1].xy)+vec2(.00001));
    vec2 side = vec2(heading.y,-heading.x);
    VERTEX = center + vec3(side*VERTEX.x*dims.x+heading*VERTEX.y*dims.y,0.);
}
void fragment() {
    vec2 xy = UV*2.-1.;
    bool hot = grain.b>.4;
    bool wave = grain.g>.94 && (abs(grain.b-.25)<.02 || grain.b>.7);
    float noise = texture(erosion,UV*.34+grain.r*3.).r;
    float radius = dot(xy,xy);
    float mask = 1.-smoothstep(.18,1.,radius);
    vec3 tone = mix(vec3(.13,.11,.085),vec3(.62,.55,.46),grain.r);
    if(grain.g<.22) { tone = mix(vec3(.25,.29,.32),vec3(.60,.54,.47),grain.r); }
    if(hot) { tone = mix(vec3(1.1,.20,.035),vec3(3.1,1.25,.22),grain.r); }
    if(grain.g>.80) {
        tone = hot && !wave ? vec3(.87,.33,.105) : mix(vec3(.17,.16,.15),vec3(.43,.37,.29),grain.r);
        mask *= (.10+.68*noise)*(wave ? .71 : .54);
    } else if(grain.g>.22) {
        mask = (1.-smoothstep(.60,.95,abs(xy.x+xy.y*.19)))*(1.-smoothstep(.32,.91,abs(xy.y)+abs(xy.x)*.47));
        tone *= .60+.62*noise;
    }
    ALBEDO = tone*(grain.b<.1 ? .48 : 1.0);
    vec4 bg = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(depth,SCREEN_UV).r,1.);
    ALPHA = smoothstep(.0,.13,VERTEX.z-bg.z/bg.w)*grain.a*mask;
}
