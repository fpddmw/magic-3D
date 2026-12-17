// Microscopic growth fronts. The support, the exit chord and the material
// coordinates are supplied by the real interface. No screen or time noise.
vec3 frozen_surface(vec3 radiance,vec3 p,vec3 local,vec3 n,vec3 eye,float pixel,
        float wet,float stress,float edge,float visibility,float air) {
    vec3 tint=vec3(.69,.83,.89);
    vec3 base=radiance*tint+vec3(.009,.172,.052)*radiance.b;
    if(!measured)return base;
    float advance;
    float distance_to_top=0.;
    float depth=0.;
    float side=0.;
    if(planar) {
        int row=int(formation.w+.5);
        vec4 change=texelFetch(planes,ivec2(32,row),0);
        vec3 axis=texelFetch(planes,ivec2(33,row),0).xyz;
        advance=change.w;
        distance_to_top=max(.0,dot(change.xyz-p,axis));
        depth=distance_to_top/max(.001,pitch);
        side=dot(n,axis);
    }else{
        advance=textureLod(uptake,(p-lower)/extent,0.).x;
    }
    // Split long strokes at real edges and dislocations. Guide marks in
    // an old grain stay attached during displacement and a later cut.
    float unit=max(.016,.79*pitch);
    vec3 q=local/unit;
    vec3 slope_q=q*vec3(.79,.19,.72);
    slope_q.y+=.18*q.x-.12*q.z;
    float cloud=strata_noise(slope_q);
    float broken=strata_noise(q*1.8+vec3(.17*cloud));
    float grain=strata_noise(q*3.67);
    float detail=1.-smoothstep(.09,.39,pixel/unit);
    float ledger=seam_margin(slope_q*.83+vec3(.085*broken));
    float crack=(1.-smoothstep(.007,.048+pixel/unit,ledger))*detail;
    float brush=abs(strata_noise(slope_q*vec3(4.2,1.4,3.8)+vec3(.34*broken))-.49);
    float mark=(1.-smoothstep(.003,.073,brush))*detail;
    float dust=clamp(.54+1.62*(cloud-.5)+.93*(broken-.5)+.51*(grain-.5),0.,1.);
    float white=smoothstep(.21,.8,dust);
    float rough=planar?clamp(.54*stress+.65*edge+.23*max(.0,side),0.,1.):
        clamp(.17+.56*air+.31*max(.0,n.y)+.45*stress,0.,1.);
    float clean=clamp(1.-wet*.91,.09,1.);
    float light=.33+.67*visibility;
    float moving=1.-exp(-advance*(planar?1.5:4.7));
    float reach=.85+2.65*moving+1.32*dust;
    float fresh=moving*(1.-smoothstep(.075,reach,depth))*(.26+.74*white);
    float fillet=edge*(.35+.9*white)*light;
    float crystals=white*rough*clean*(.12+.34*mark+.27*crack);
    float layer=clamp(crystals+.19*fresh+.15*fillet,0.,.8);
    float sky=max(.0,dot(n,normalize(rim_direction+vec3(.0,.54,.0))));
    float fresnel=pow(max(.0,1.-abs(dot(n,eye))),3.);
    vec3 rim=vec3(.58,.97,1.24)*light*(.52+.63*sky+.47*fresnel);
    vec3 c=mix(base,rim,layer);
    c+=vec3(.36,1.09,1.75)*(fillet*.36+crack*crystals*.30);
    c+=vec3(.66,2.65,3.12)*fresh*(.72+1.22*crack+1.53*mark+fillet+1.36*sky);
    return c;
}
