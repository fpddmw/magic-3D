shader_type spatial;
render_mode ambient_light_disabled;
// The study plinth receives a soft contact and a blurred reflection from
// the inspected support. This material belongs to the studio, not the body.
uniform bool pure_clay = false;
#include "res://art_kit/B_media/matter/local_occlusion.gdshaderinc"
uniform vec3 conductor = vec3(.0);
varying vec3 pos;
uniform bool gallery = false;
#include "res://art_kit/B_media/rock/cut_stone.gdshaderinc"
uniform vec2 working_xz = vec2(0.);
varying float polish;
varying vec2 grain;

// Study marks are engraved in the same floor that receives illumination.
// Angular joints alternate; all widths are in metres and pixel filtered.
vec2 joints(vec2 p,float aa){
    float r=length(p);
    float gap=10.,inlay=10.,angle=atan(p.y,p.x)/6.283185;
    const float radii[9]=float[9](.74,1.6,2.7,3.58,4.76,6.32,8.65,12.04,16.3);
    int ring=0;
    for(int k=0;k<9;k++){
        gap=min(gap,abs(r-radii[k]));
        if(r>radii[k])ring=k+1;
    }
    float n=min(36.,4.+4.*float(ring));
    float side=abs(fract(angle*n-.37*float(ring%2)+.5)-.5)*6.283185*r/n;
    gap=min(gap,side);
    const float fillets[7]=float[7](.713,1.56,3.51,3.542,4.655,4.709,6.251);
    for(int k=0;k<7;k++)inlay=min(inlay,abs(r-fillets[k]));
    float tick=abs(fract(angle*96.+.5)-.5)*6.283185*r/96.;
    float tick_id=mod(round(angle*96.),8.);
    float inner=tick_id<.5?4.44:(mod(tick_id,2.)<.5?4.532:4.585);
    inlay=min(inlay,max(tick,max(inner-r,r-4.62)));
    return vec2(1.-smoothstep(.0,.004+aa,gap),1.-smoothstep(.0,.011+aa,inlay))*
           min(1.,.021/aa);
}

void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}

// The reference illumination is already integrated. Only the
// visibility of its key is borrowed from the scene shadow map.
uniform float key_shadow : hint_range(0.,1.) = 0.;
void light(){
    if(!LIGHT_IS_DIRECTIONAL && !pure_clay){
        // Low roughness in the grazing reflection of the slate.
        float nl=max(0.,dot(NORMAL,LIGHT));
        float grazing=pow(max(0.,dot(reflect(-LIGHT,NORMAL),VIEW)),12.);
        vec3 reflected=vec3(.052,.048,.043)*grazing*nl;
        if(gallery) {
            vec3 glint=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(grain.x,0.,grain.y)*.047);
            float spec=pow(max(.0,dot(reflect(-LIGHT,glint),VIEW)),17.);
            reflected=vec3(.46,.39,.29)*spec+.062*nl*vec3(1.,.86,.76);
            SPECULAR_LIGHT+=LIGHT_COLOR*ATTENUATION*reflected*polish;
        } else SPECULAR_LIGHT+=LIGHT_COLOR*ATTENUATION*(reflected+vec3(.021,.017,.014)*nl);
    }
    if(key_shadow>0.&&LIGHT_IS_DIRECTIONAL){
        vec3 source=mat3(INV_VIEW_MATRIX)*LIGHT;
        if(dot(source,normalize(light_direction))>.995)DIFFUSE_LIGHT+=vec3(key_shadow*ATTENUATION);
    }
}

void fragment(){
    vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
    float r=length(pos.xz)/scale_m;
    float field=exp(-r*r*.72);
    float mist=smoothstep(1.,8.,r);
    vec3 c=pure_clay ? vec3(.068,.081,.104)*(.51+.49*field) :
        mix(vec3(.002,.004,.010),vec3(.011,.023,.044),field);
    grain=vec2(0.);
    polish=1.;
    if(gallery&&!pure_clay) {
        vec2 p=pos.xz;
        float aa=clamp(length(fwidth(p))*.25,.001,.18);
        vec2 groove=joints(p,aa);
        float grain_a=mottling(p*3.92);
        float grain_b=mottling(p*17.7);
        float grain_c=mottling(p*110.)*(1.-smoothstep(.005,.02,aa));
        float stone=mottling(p*.96)*.31+grain_a*.26+grain_b*.21+grain_c*.22;
        grain=vec2(grain_a+grain_b-.95,grain_b-.5+(grain_c-.49)*.45);
        polish=(.57+stone)*(.97+.34*groove.y-.52*groove.x);
        float pool=.55+.45*exp(-dot(p,p)*.027);
        c=mix(vec3(.003,.005,.008),vec3(.022,.029,.039),stone*pool);
        c+=vec3(.03,.033,.041)*pow(max(0.,dot(reflect(-eye,vec3(0.,1.,0.)),normalize(vec3(.61,.26,-1.)))),17.);
        c=mix(c,vec3(.047,.027,.011),groove.y*.75)*(.93-.62*groove.x);
        if(working_xz.x>0.){
            vec2 q=abs(p)-working_xz;
            float edge=abs(max(q.x,q.y));
            float rim=abs(length(p)-8.);
            float copper=1.-smoothstep(.008,.015+aa,min(edge,abs(edge-.068)*2.));
            c=mix(c,vec3(.125,.071,.035),copper*min(1.,.034/aa));
            c=mix(c,vec3(.074,.082,.088),1.-smoothstep(.015,.026+aa,rim));
        }
        mist=smoothstep(11.,19.,length(p));
    }
    // Neutral and warm sample stones share scale, cuts and illumination.
    if(!pure_clay&&dot(stone_tone,stone_tone)>0.) {
        c=cut_stone(pos.xz,grain)*(.86+.14*field);
        polish=.44;
    }
    if(populated&&mist<1.){
        vec3 p=pos+vec3(0.,pitch*.28,0.);
        float occlusion=0.;
        for(int i=0;i<5;i++){
            float n=nearby(p+vec3(0.,pitch*(.41+1.4*float(i)),0.));
            occlusion=max(occlusion,(1.-smoothstep(-.3,1.2,n))/(1.+float(i)*.86));
        }
        vec2 shadow=trace(p,light_direction);
        c*=1.-(pure_clay||conductor.r>0.?.58:.24)*shadow.x;
        if(!pure_clay){
            vec2 mirror=trace(p,reflect(-eye,vec3(0.,1.,0.)));
            if(conductor.r>0.){
                vec3 tint=conductor*vec3(.067,.044,.027);
                c+=tint*(.38*mirror.x+.69*mirror.y);
                c+=tint*shadow.y*(1.-shadow.x*.73);
            }else{
                // A clear surface changes the value of the stone, not its hue.
                c*=1.+(.08*mirror.x+.38*mirror.y+.32*shadow.y)*(1.-shadow.x*.73);
            }
        }
        c*=1.-(conductor.r>0.||pure_clay?.87:.27)*occlusion;
    }
    vec3 result=mix(c,(gallery?vec3(.011,.0145,.0225):vec3(.0176,.0242,.041)),mist);
    ALBEDO=result;
    EMISSION=result*(1.-key_shadow);
}
