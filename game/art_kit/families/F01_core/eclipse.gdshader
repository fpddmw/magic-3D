shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform sampler2D fissures : repeat_enable, filter_linear_mipmap;
uniform int layer = 0;
uniform int pack = 0;
uniform float retreat = 0.;
uniform float pressure = 0.;
uniform float split = 0.;
uniform vec4 corona_color : source_color = vec4(1.);
uniform vec4 umbra_color : source_color = vec4(0.0);
uniform float corona_hdr = 0.;

varying vec3 surface;
void vertex() { surface = normalize(VERTEX); }

void fragment() {
    vec3 axis = pow(abs(surface), vec3(4.0));
    axis /= max(.001, dot(axis,vec3(1.)));
    vec3 p = surface * 1.35;
    float grain = dot(axis,vec3(texture(erosion,p.yz).r,texture(erosion,p.zx).r,texture(erosion,p.xy).r));
    if (retreat > .38 + .62*grain) { discard; }
    float rim = 1.-clamp(dot(normalize(NORMAL),VIEW),0.,1.);
    ROUGHNESS = .94;
    ALBEDO = vec3(.002,.0028,.004);
    EMISSION = vec3(.33,.38,.48)*pow(rim,14.)*(.35+.65*grain);
    if (corona_hdr > 0.0 && layer == 0) {
        ALBEDO = umbra_color.rgb * .24;
        EMISSION = corona_color.rgb * corona_hdr * pow(rim, 5.4) * (.65 + grain * .35);
    }
    if (pack == 2) {
        vec3 ember = mix(vec3(1.,.095,.009),vec3(1.85,.57,.078),grain);
        float heat = .67 + pressure*1.9 + split*1.4;
        if (layer == 0) {
            EMISSION = ember * heat * (.04 + 2.1*pow(smoothstep(.17,.84,grain),2.));
        } else {
            float fissure = texture(fissures,UV*1.72 + vec2(UV2.y*.64)).r;
            float seams = (1.-smoothstep(.0,.86,UV2.x)) * (.21+.79*grain);
            ALBEDO = vec3(.14,.117,.099)*(.21+grain*1.7);
            EMISSION = ember * heat * (seams*.66 + smoothstep(.052,.43,fissure)*(.45+grain))
                       + vec3(.06,.036,.026)*pow(rim,3.);
        }
    }
}
