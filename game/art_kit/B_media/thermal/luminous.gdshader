shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://art_kit/B_media/matter/volume_bounds.gdshaderinc"
#include "thermal_lens.gdshaderinc"
#include "res://art_kit/B_media/matter/foreground.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D source_field : repeat_disable, filter_linear;
uniform sampler3D flame_field : repeat_disable, filter_linear;
uniform bool show_emission=true;
uniform bool show_aerosol=true;
uniform bool show_vapour=true;
uniform bool show_source=false;
uniform float exposure=1.59;
uniform float extinction=1.13;
uniform float body_gain : hint_range(.1,2.)=1.12;
uniform float rim_gain : hint_range(.1,2.)=1.1;
uniform bool full_sampling=true;
uniform float highlight_compression : hint_range(0.,.45)=0.;
// Average all four luminous bands over a ray segment. This is the
// integral of a compact quadratic profile, including a nearly flat step.
vec4 bands(float left,float right){
    vec4 c=vec4(.675,.488,.275,.796);
    vec4 r=vec4(.054,.097,.096,.147);
    float lo=min(left,right),hi=max(left,right);
    vec4 x=clamp((lo-c)/r,-1.,1.);
    vec4 y=clamp((hi-c)/r,-1.,1.);
    vec4 integral=(y-x)*(1.-(x*x+y*y+x*y)*.3333333);
    return hi-lo>.0004?integral*r/(hi-lo):1.-x*x;
}

void fragment(){
    vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
    vec2 span=march_limits(eye,INV_VIEW_MATRIX[3].xyz);
    float depth=textureLod(scene_depth,SCREEN_UV,0.).r;
    vec4 surface=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
    if(surface.w>0.)span.y=min(span.y,dot(entry-surface.xyz/surface.w,eye));
    float dist=max(0.,span.y-span.x);
    // Intersect the optical field over complete segments. Changing the
    // quadrature never changes the support, clock, or 3D reconstruction.
    float ds=show_source?.185*pitch:(full_sampling?max(.56*pitch,dist/72.):max(.67*pitch,dist/56.));
    int count=int(ceil(dist/ds));
    vec3 inc=-eye/extent;
    vec3 tex=(entry-eye*span.x-lower)/extent;
    float trans=1.;
    vec3 radiance=vec3(0.);
    float path=0.;
    float old=0.;
    vec3 chord=vec3(0.);
    bool unresolved=matter_visible&&!show_source;
    float near_t=dot(entry-INV_VIEW_MATRIX[3].xyz,eye);
    for(int i=0;i<count;i++,tex+=ds*inc){
        if(trans<.006)break;
        float segment=min(ds,dist-float(i)*ds);
        vec3 middle=tex+inc*(.5*segment);
        if(show_source){
            float power=textureLod(source_field,middle,0.).x;
            radiance+=vec3(segment*power*2.6);
            continue;
        }
        vec4 probe=textureLod(occupancy,middle,0.);
        // A single bounded query per occupied pixel. Fire in front of
        // the chord retains its full radiance and extinction.
        if(unresolved&&max(max(probe.x,old),max(probe.g,probe.a))>.0004){
            chord=foreground(INV_VIEW_MATRIX[3].xyz,-eye,span.y-near_t);
            unresolved=false;
        }
        float through=chord.y*smoothstep(chord.x,max(chord.x+.001,chord.z),
            span.x+float(i)*ds+.5*segment-near_t);
        float transmission=exp(-through*6.);
        path+=segment*probe.b*transmission;
        float soot=show_aerosol?probe.g:0.;
        float mist=show_vapour?probe.a:0.;
        if(soot+mist>.0004){
            vec3 fog=mix(vec3(.015,.025,.038),vec3(.55,.61,.68),mist/(mist+soot));
            float opacity=(1.-exp(-segment*extinction*(soot*2.3+mist*3.9)))*transmission;
            radiance+=fog*trans*opacity;
            trans*=1.-opacity;
        }
        if(!show_emission||max(probe.x,old)<.003)continue;
        int layers=full_sampling?4:3;
        float stride=segment/float(layers);
        vec3 filter_rgb=exp(-through*vec3(8.4,6.1,3.4));
        for(int j=0;j<layers;j++){
            vec3 pos=tex+inc*((float(j)+.5)*stride);
            float now=textureLod(flame_field,pos,0.).r*body_gain;
            float v=.5*(now+old);
            float diff=abs(now-old);
            vec4 w=bands(old,now);
            old=now;
            float layer=smoothstep(.062,.42,v)*(1.-smoothstep(.59,.94,v));
            float veil=smoothstep(.014,.16,v)*(1.-smoothstep(.16,.38,v));
            float hot=1.-exp(-v*(6.2+probe.b));
            vec3 fire=(vec3(1.,.565,.177)*(w.x*16.3*rim_gain+w.w*2.53) +
                       vec3(1.,.197,.018)*w.y*5.38 +
                       vec3(1.,.054,.003)*(1.52*w.z+.28*layer+.135*veil)+
                       vec3(.23,.22,.64)*smoothstep(.86,1.,v)*.82)*hot;
            float loss=.83*(.69*layer+1.05*w.x+.78*w.y+.30*w.w);
            if(pure_clay)fire=vec3(dot(fire,vec3(.2126,.7152,.0722)));
            radiance+=trans*(.62*stride+.049*diff)*fire*exposure*filter_rgb;
            // Multiple crossings of a folded sheet add light but also
            // screen the hotter faces behind them. Retain the dark cuts.
            trans*=exp(-(stride+.19*diff)*loss*extinction*transmission);
        }
    }
    if(!show_source && !pure_clay){
        // Soft shoulder on the combined light. Compress deep stacks of
        // luminous folds together to preserve hue and leave the dim tips.
        float brightness=dot(radiance,vec3(.2126,.7152,.0722));
        radiance/=1.+max(brightness-1.5,0.)*highlight_compression;
    }
    refract_heat(SCREEN_UV,VIEWPORT_SIZE,path,radiance,trans);
    if(show_source)trans=0.;
    float opacity=max(.0001,1.-trans);
    ALBEDO=radiance/opacity;
    ALPHA=opacity;
}
