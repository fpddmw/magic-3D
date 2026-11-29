shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float phase;
uniform float develop = 1.;
uniform int kind = 0; // 0 outer folds, 1 crossing disk, 2 underlying historic flow
void vertex() {
    if (kind == 0) {
        float u = UV.x;
        float t = phase*.96 + u*7.1 + UV2.x*12.;
        float wave = sin(t + .6*sin(t*.63+UV2.x*6.));
        vec3 n = normalize(vec3(-.248,-.13,.960));
        vec3 tangent = normalize(cross(n,VERTEX));
        float travel = sin(3.14159*u);
        VERTEX += (tangent * .10 + n*.067) * wave * travel;
        VERTEX -= normalize(VERTEX)*.048*travel*sin(t+1.2);
    }
}

void fragment() {
    float u=UV.x, v=UV.y, seed=UV2.x;
    float clock=phase*(kind==0 ? .10 : .069);
    float bend=.041*sin(11.*u+9.*seed+clock)+.018*sin(24.*u+15.*seed);
    float lanes=v+bend;
    float mineral=texture(fibers,vec2(u*.68+clock+.39*seed,lanes*.73+seed)).b;
    float breakup=texture(erosion,vec2(u*.64+clock*.64+seed,lanes*.68+seed*.23)).r;
    float grain=texture(fibers,vec2(u*1.48+clock,lanes*1.18+seed*.35)).b;
    float line=.5+.5*sin(79.*lanes+2.9*sin(u*11.+seed*21.)+mineral*12.);
    float lip=exp(-pow((lanes-.34)/.065,2.));
    float fiber=pow(line,5.)*(.26+.74*grain);
    float margin=smoothstep(0.,.12,v)*smoothstep(0.,.12,1.-v);
    float tips=smoothstep(0.,.09,u)*smoothstep(0.,.14,1.-u);
    float slit=smoothstep(.09,.44,breakup+.15*grain+.11*line);
    vec3 silver=vec3(1.06,1.025,1.);
    float energy, alpha;
    if (kind==0) {
        float inward=pow(1.-u,1.25);
        float foldshade=.5+.5*cos(lanes*12.+1.7*sin(u*4.+seed*16.));
        float torn=.085*sin(17.*u+seed*40.)+.04*sin(36.*u+seed*7.);
        margin=smoothstep(torn,torn+.13,v)*smoothstep(-torn,.13-torn,1.-v);
        float glint=smoothstep(.30,.78,breakup+.29*grain)*(.2+.8*inward);
        float crest=pow(max(0.,mineral*.83+fiber*.38),3.5);
        energy=.002+.037*pow(foldshade,3.)+.014*mineral+.027*fiber+.50*inward*crest+lip*glint*.14;
        alpha=(.76+.23*breakup)*(.34+.66*slit)*margin*tips;
    } else if (kind==1) {
        float fleck=smoothstep(.18,.72,breakup+.36*grain);
        float main = 1.-smoothstep(.08,.20,seed);
        float knots=.18+.82*pow(.5+.5*cos(8.4*u+5.6*seed+1.34*sin(12.*u)),1.9);
        float gleam=smoothstep(.23,.73,mineral*.65+grain*.62+fiber*.32);
        energy=.014+.048*mineral+(.06+.94*main)*(
            .085+(.55*fiber+1.5*lip)*(.24+1.45*fleck)*knots+gleam*.84);
        float shoulders=exp(-pow((u-.17)/.145,2.))+.90*exp(-pow((u-.77)/.135,2.));
        float splits = smoothstep(.10,.74,breakup*.52+grain*.36+fiber*.48);
        energy *= .24+.98*shoulders;
        alpha=(.40+.47*fleck)*margin*tips*slit*(.38+.62*splits);
    } else {
        energy=.010+.12*mineral+.28*fiber;
        alpha=.46*margin*tips*slit;
    }
    ALBEDO = silver*energy;
    ALPHA = clamp(alpha*develop,0.,.98);
}
