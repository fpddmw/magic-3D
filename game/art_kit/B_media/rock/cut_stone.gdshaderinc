// Metric stone support. A thin coating and the exposed substrate
// can sample the same pigment, bedding joints and grain.
uniform vec3 stone_tone : source_color = vec3(0.);
float stone_hash(vec2 cell) {
    vec3 h=fract(cell.xyx*vec3(.11369,.13787,.1031));
    h+=dot(h,h.yzx+19.19);
    return fract((h.x+h.y)*h.z);
}
float mottling(vec2 p) {
    vec2 a=floor(p),f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(stone_hash(a),stone_hash(a+vec2(1,0)),f.x),
               mix(stone_hash(a+vec2(0,1)),stone_hash(a+1.),f.x),f.y);
}
vec3 cut_stone(vec2 p,out vec2 grain){
    float aa=max(.0001,length(fwidth(p))*.28);
    float grain_a=mottling(p*6.4);
    float grain_b=mottling(p*46.+grain_a*.38);
    float wash=.46*grain_a+.33*grain_b+.21*mottling(p*230.);
    grain=vec2(grain_a+grain_b-.95,grain_b-.5+(grain_a-.5)*.45);
    float seam=min(abs(fract(p.x/.42+.31)-.5)*.42,abs(fract(p.y/.31+.24)-.5)*.31);
    float groove=1.-smoothstep(.0007,.0024+aa,seam);
    float lip=1.-smoothstep(.0,.002+aa,abs(seam-.0034));
    return stone_tone*(.57+.66*wash)*(1.-.63*groove+.14*lip);
}
