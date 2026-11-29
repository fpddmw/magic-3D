shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D fibers : repeat_enable, filter_linear_mipmap;
uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float phase;
uniform float fold;
uniform float develop = 1.;
uniform int kind = 0; // 0 outer folds, 1 crossing disk, 2 underlying historic flow
void fragment() {
    float u=UV.x, v=UV.y, seed=UV2.x;
    float clock=phase*(kind==0 ? .10 : .069);
    float bend=.041*sin(11.*u+9.*seed+clock)+.018*sin(24.*u+15.*seed);
    float lanes=v+bend;
    float mineral=texture(fibers,vec2(u*.68+clock+.39*seed,lanes*.73+seed)).b;
    float breakup=texture(erosion,vec2(u*.64+clock*.64+seed,lanes*.68+seed*.23)).r;
    float grain=texture(fibers,vec2(u*1.48+clock,lanes*1.18+seed*.35)).b;
    float line=.5+.5*sin(79.*lanes+2.9*sin(u*11.+seed*21.)+mineral*12.);
    float lip=exp(-pow((lanes-.32)/.065,2.));
    float fiber=pow(line,5.)*(.26+.74*grain);
    float margin=smoothstep(0.,.12,v)*smoothstep(0.,.12,1.-v);
    float tips=smoothstep(0.,.09,u)*smoothstep(0.,.14,1.-u);
    float slit=smoothstep(.09,.44,breakup+.15*grain+.11*line);
    vec3 silver=vec3(1.06,1.025,1.);
    float energy, alpha;
    if (kind==0) {
        float inward=pow(1.-u,1.25);
        float crest=pow(max(0.,mineral*.92+fiber*.48),2.8);
        energy=.010+.047*mineral+.15*fiber+.85*inward*crest+lip*.12*breakup;
        alpha=(.33+.55*breakup)*slit*margin*tips;
    } else if (kind==1) {
        float fleck=smoothstep(.18,.72,breakup+.36*grain);
        energy=.063+.19*mineral+fiber*(1.15+1.15*fleck)+lip*(.38+1.2*fleck);
        alpha=(.60+.39*fleck)*margin*tips*slit;
    } else {
        energy=.010+.12*mineral+.28*fiber;
        alpha=.46*margin*tips*slit;
    }
    ALBEDO = silver*energy;
    ALPHA = clamp(alpha*develop,0.,.98);
}
