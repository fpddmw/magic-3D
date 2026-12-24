// Read only the branch that actually froze. Warped strata in the old
// material frame stay put as the surface turns or a piece breaks away.
float frozen_surface(vec3 p,vec3 local,float pixel,float wet,float stress,float edge,float air){
    float growing=0.;
    vec3 q=local*vec3(10.8,4.3,9.7);
    if(planar&&measured){
        int slot=int(formation.w+.5);
        vec4 front=texelFetch(planes,ivec2(32,slot),0);
        vec3 direction=texelFetch(planes,ivec2(33,slot),0).xyz;
        float depth=max(0.,dot(front.xyz-p,direction));
        growing=(1.-exp(-front.w*1.5))*exp(-depth/.043);
    }else if(measured){
        growing=1.-exp(-4.7*textureLod(uptake,(p-lower)/extent,0.).x);
    }
    q+=strata_curl(q*1.63)*.39;
    q+=strata_curl(q*8.2)*.061;
    float cloud=strata_fog(q);
    float dust=strata_noise(local*93.+cloud*.57);
    // Fine streaks along the growth chart break up the broad faces.
    // Keep clear areas between the brighter pockets of entrained air.
    float streak=strata_noise(q*vec3(4.7,1.41,4.75)+.23*cloud)-.5;
    float patch=smoothstep(-.012,.374,cloud+.19*(dust-.45)+.26*streak);
    float vein=abs(strata_noise(q*1.37+cloud*.38)-.52);
    float thread=1.-smoothstep(.002,.015+pixel*1.62,vein);
    float white=(.32+.68*air+.46*stress)*patch*patch*(.19+1.35*dust);
    white+=.058*smoothstep(-.085,.41,streak+cloud*.77)*(.32+.94*dust);
    white+=thread*(.25+.49*stress+.24*air)*smoothstep(-.12,.13,cloud)*(1.-smoothstep(.002,.009,pixel));
    float skin=(.22+.81*patch)*edge+(.22+.73*patch)*clamp(growing,0.,1.);
    return clamp(white+skin*(1.-wet*.84),0.,1.);
}
