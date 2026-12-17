shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_front, depth_draw_always, fog_disabled;
#define MATERIAL_PLANES
#include "volume_bounds.gdshaderinc"

uniform sampler3D curved : filter_linear, repeat_disable;
uniform sampler2D planes : filter_nearest, repeat_disable;
uniform bool faceted = false;
uniform bool damaged = false;
uniform bool measured = false;
uniform bool partitioned = false;
uniform sampler3D uptake : filter_linear, repeat_disable;
uniform bool has_curves = true;
uniform sampler3D liquid_chart : filter_linear, repeat_disable;
uniform sampler3D current_field : filter_linear, repeat_disable;
uniform sampler3D front_data : filter_linear, repeat_disable;
uniform sampler3D air_sites : filter_nearest, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear;
uniform int inspect = 0;
uniform bool has_solid = true;
uniform bool has_liquid = true;
uniform vec3 light_direction = vec3(-.55,.78,.31);
uniform vec3 rim_direction = vec3(.55,.43,-.71);
uniform vec3 light_energy = vec3(1.);
uniform vec3 source_origin;
uniform float source_radius;
uniform float source_flux;
uniform float section_offset = 0.;

vec2 surfaces(vec3 p) {
    vec4 f=lookup(p);
    if(faceted)f.xz=textureLod(curved,(p-lower)/extent,0.).rg;
    // Retain thin interfaces below one display voxel. Their actual
    // thickness goes into transmission and cannot add material to the world.
    vec3 unit=extent/vec3(textureSize(occupancy,0))/pitch;
    float support=min(.31,.45*max(unit.x,max(unit.y,unit.z)));
    // A solid loses weight at an outer boundary as well as in a film.
    // Only a supported mid-surface may extend its measured chord.
    vec2 g=vec2(f.x,f.y-max(0.,support-f.w)*smoothstep(0.,.06,f.w));
    // Trilinearly interpolate the signed mid-surface *before* folding
    // it. A folded distance alone has no negative texels when a sheet is
    // thinner than the spacing. Bound the correction to one cell, require
    // a local sheet and retain the original bed and the measured chord.
    // Fade out once the half-thickness resolves on the actual display
    // grid. A well-aligned column is not itself evidence of a thin sheet.
    if(has_solid&&f.z>0.&&f.z<1.04*support&&f.x<.63){
        vec2 mid=textureLod(front_data,(p-lower)/extent,0.).xy;
        float valid=smoothstep(.16,.61,mid.y)*(1.-smoothstep(.44*support,1.04*support,f.z));
        float radius=max(f.z,.076);
        float film=max(abs(mid.x)-radius,(bed_y-p.y)/pitch);
        film=max(film,f.x-support*1.55);
        g.x=mix(g.x,min(g.x,film),valid);
    }
    if(has_liquid&&f.w>.001&&f.w<.63&&f.y<.91){
        // Interpolate the signed plane before intersecting its two faces.
        // A detached spray can enlarge the grid without erasing a thin
        // film elsewhere. Never grow past its actual support or the bed.
        vec2 mid=textureLod(uptake,(p-lower)/extent,0.).zw;
        float film=max(abs(mid.x)-f.w,(bed_y-p.y)/pitch);
        film=max(film,f.y-min(.97,.81*length(unit)));
        g.y=mix(g.y,film,smoothstep(.22,.72,mid.y));
    }
    if(inspect==1) g.y=4.;
    if(inspect==2||inspect==6) g.x=4.;
    return g;
}
float nearest(vec3 p){
    vec2 h=surfaces(p);
    return min(h.x,h.y);
}
float surface_d(vec3 p,bool ice){
    vec2 h=surfaces(p);
    return ice?h.x:h.y;
}
vec3 union_normal(vec3 p){
    vec3 h=max(extent/vec3(textureSize(occupancy,0)),vec3(.19*pitch));
    vec3 u=vec3(h.x,0.,0.),v=vec3(0.,h.y,0.),w=vec3(0.,0.,h.z);
    vec3 n=vec3(lookup(p+u).x-lookup(p-u).x,lookup(p+v).x-lookup(p-v).x,
        lookup(p+w).x-lookup(p-w).x);
    return normalize(n/h+vec3(.00001));
}
vec3 slope(vec3 p,bool ice){
    vec3 a=max(.72*extent/vec3(textureSize(occupancy,0)),vec3(.13*pitch));
    vec3 u=vec3(a.x,0.,0.),v=vec3(0.,a.y,0.),w=vec3(0.,0.,a.z);
    if(ice){
        vec3 mid=(p-lower)/extent;
        vec2 sheet=textureLod(front_data,mid,0.).xy;
        float half_depth=faceted?textureLod(curved,mid,0.).g:lookup(p).z;
        if(half_depth<.19&&sheet.y>.72&&abs(sheet.x)<.32){
            // Keep a single normal across both halves of a subtexel skin.
            // A gradient of abs(distance) aliases at the zero crossing.
            vec3 signed_slope=vec3(
                textureLod(front_data,mid+u/extent,0.).x-textureLod(front_data,mid-u/extent,0.).x,
                textureLod(front_data,mid+v/extent,0.).x-textureLod(front_data,mid-v/extent,0.).x,
                textureLod(front_data,mid+w/extent,0.).x-textureLod(front_data,mid-w/extent,0.).x)/a;
            return normalize(signed_slope+vec3(1.e-6))*(sheet.x<0.?-1.:1.);
        }
    }
    vec3 n=vec3(surface_d(p+u,ice)-surface_d(p-u,ice),surface_d(p+v,ice)-surface_d(p-v,ice),
        surface_d(p+w,ice)-surface_d(p-w,ice))/a;
    return normalize(n+vec3(.00001));
}
float exposed(vec3 p,vec3 n,vec3 key) {
    float shadow=0.;
    for(int i=0;i<8;++i){
        float t=.9+float(i)*(1.1+.33*float(i));
        vec3 q=(p+pitch*(n*.55+key*t)-lower)/extent;
        if(any(lessThan(q,vec3(0.)))||any(greaterThan(q,vec3(1.))))break;
        vec2 f=textureLod(occupancy,q,0.).rg;
        shadow+=smoothstep(-.48,.2,-min(f.x,f.y));
    }
    return exp(-shadow*.58);
}
vec3 neutral(vec3 p,vec3 n,vec3 eye){
    float key=max(0.,dot(n,light_direction))*exposed(p,n,light_direction);
    float sky=.33+.46*n.y;
    float rim=max(dot(n,rim_direction),0.);
    float openness=exposed(p,n,normalize(n+vec3(.1,.61,.21)));
    float ambient=(.23+.77*openness)*(.52+.48*smoothstep(0.,pitch*2.,p.y-bed_y));
    float card=pow(max(0.,dot(reflect(-eye,n),normalize(vec3(.53,.73,.44)))),16.);
    return (vec3(.59,.65,.76)*(.038+sky*.37)+vec3(.23,.26,.31)*max(0.,dot(n,eye))*.27)*ambient
        +vec3(.68,.675,.664)*(key*.85+.14*card)+vec3(.32,.42,.63)*
        (rim*.63+.17*pow(1.-abs(dot(n,eye)),3.))*ambient;
}

#include "interface_optics.gdshaderinc"
#include "metal_boundary.gdshaderinc"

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
    float t=0.;
    bool cut=false;
    if(planar){
        if(partitioned&&(any(lessThan(entry,lower))||any(greaterThan(entry,lower+extent))))discard;
        if(inspect==2||inspect==6||(section&&dot(entry-section_center,INV_VIEW_MATRIX[2].xyz)>section_offset))discard;
    }else{
        vec2 segment=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
        t=segment.x;
        if(section){
            vec3 axis=INV_VIEW_MATRIX[2].xyz;
            float slice=(dot(entry-section_center,axis)-section_offset)/max(.0001,dot(axis,eye));
            t=max(t,slice);
            vec2 on_cut=surfaces(entry-eye*t);
            cut=min(on_cut.x,on_cut.y)<=0.;
        }
        if(!cut){
            if(!has_curves)discard;
            float last=t;
            bool hit=false;
            for(int i=0;i<216;i++){
                if(t>segment.y)break;
                float dist=nearest(entry-eye*t);
                if(dist<=0.){hit=true;break;}
                last=t;
                t+=pitch*clamp(dist*.76,.13,8.);
            }
            if(!hit)discard;
            for(int i=0;i<5;i++){
                float mid=.5*(last+t);
                if(nearest(entry-eye*mid)>0.)last=mid;else t=mid;
            }
        }
    }
    vec3 p=entry-eye*t;
    vec4 clip=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
    DEPTH=clip.z/clip.w;
    if(textureLod(scene_depth,SCREEN_UV,0.).r>DEPTH+.000002)discard;
    vec2 d=surfaces(p);
    bool ice=planar||(cut?d.x<=0.:d.x<d.y);
    vec3 n=planar?normalize(plane_normal):slope(p,ice);
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    vec3 color;
    if(inspect==6){
        // Inspect the same interpolated physical velocities used for
        // liquid optics. Sample liquid only, even beneath a solid skin.
        float speed=length(textureLod(current_field,(p-lower)/extent,0.).xyz);
        float t=clamp(log2(1.+speed/.02)/4.,0.,1.);
        color=mix(vec3(.016,.047,.096),vec3(.047,.62,.72),smoothstep(0.,.55,t));
        color=mix(color,vec3(1.28,.69,.19),smoothstep(.55,1.,t));
    }else if(inspect==5){
        vec3 shaded=neutral(p,n,eye);
        if(!ice||!damaged)color=shaded*vec3(.18,.32,.50);
        else{
            ivec3 size=textureSize(curved,0);
            ivec3 at=clamp(ivec3((p-lower)/extent*vec3(size)),ivec3(0),size-1);
            float key=planar?texelFetch(planes,ivec2(31,int(formation.w+.5)),0).z:texelFetch(curved,at,0).z;
            vec3 tint=.14+.72*(1.+cos(6.2831853*vec3(key,key-.333333,key-.666667)));
            color=shaded*tint*1.34;
        }
    }else if(cut)color=ice?vec3(.27,.63,1.04):vec3(.016,.41,.36);
    else if((pure_clay&&inspect!=4)||inspect==3){
        color=neutral(p,n,eye);
        if(inspect==3)color*=ice?vec3(.38,.72,1.28):vec3(.045,.65,.66);
    }else if(conductor.r>0.&&inspect!=4) {
        color=metallic_boundary(p,n,eye,ice,pixel);
    }else color=phase_lighting(p,n,eye,ice,SCREEN_UV,VIEW_MATRIX,PROJECTION_MATRIX,pixel);
    LIGHT_VERTEX=(VIEW_MATRIX*vec4(p,1.)).xyz;
    NORMAL=normalize(mat3(VIEW_MATRIX)*n);
    ALBEDO=color;
    EMISSION=color*(1.-key_shadow);
}
