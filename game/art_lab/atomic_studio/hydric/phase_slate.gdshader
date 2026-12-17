shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
// The study plinth receives a soft contact and a blurred reflection from
// the inspected support. This material belongs to the studio, not the body.
uniform bool pure_clay = false;
#include "res://art_kit/B_media/matter/local_occlusion.gdshaderinc"
uniform vec3 conductor = vec3(.0);
varying vec3 pos;

void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}

// The reference illumination is already integrated. Only the
// visibility of its key is borrowed from the scene shadow map.
uniform float key_shadow : hint_range(0.,1.) = 0.;
void light(){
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
    if(populated&&mist<1.){
        vec3 p=pos+vec3(0.,pitch*.28,0.);
        float occlusion=0.;
        for(int i=0;i<5;i++){
            float n=nearby(p+vec3(0.,pitch*(.41+1.4*float(i)),0.));
            occlusion=max(occlusion,(1.-smoothstep(-.3,1.2,n))/(1.+float(i)*.86));
        }
        vec2 shadow=trace(p,light_direction);
        c*=1.-.58*shadow.x;
        if(!pure_clay){
            vec2 mirror=trace(p,reflect(-eye,vec3(0.,1.,0.)));
            vec3 tint=conductor.r>0.?conductor*vec3(.067,.044,.027):vec3(.002,.029,.079);
            c+=tint*(.38*mirror.x+.69*mirror.y);
            c+=tint*shadow.y*(1.-shadow.x*.73);
        }
        c*=1.-.87*occlusion;
    }
    vec3 result=mix(c,vec3(.0176,.0242,.041),mist);
    ALBEDO=result;
    EMISSION=result*(1.-key_shadow);
}
