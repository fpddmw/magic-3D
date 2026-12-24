#[compute]
#version 450
// Reconstruct a scalar in three dimensions, once per completed interval.
// It has no colour, dependence on the observer or independent lifetime.
layout(local_size_x=8,local_size_y=4,local_size_z=4) in;
layout(set=0,binding=0) uniform sampler3D body;
layout(set=0,binding=1) uniform sampler3D traceA;
layout(set=0,binding=2) uniform sampler3D traceB;
layout(set=0,binding=3) uniform sampler3D eddies;
layout(set=0,binding=4,r8) uniform writeonly image3D fine;
layout(set=0,binding=5,std430) readonly buffer Field {vec4 values[];};
#include "luminous_path.glslinc"
layout(push_constant,std430) uniform Detail {vec4 lower_h;vec4 extent_gain;vec4 renewal;vec4 scale;vec4 first_voxel;vec4 axis_from;vec4 axis_to;};

vec4 fibre(vec3 p,vec3 a,vec3 b){
    // Interpolating coordinates would drag the whole pattern backwards.
    vec4 x=textureLod(eddies,p-a,0.);
    vec4 y=textureLod(eddies,p-b,0.);
    float t=renewal.z;
    float spread=inversesqrt(1.-1.39*t*(1.-t)*smoothstep(.0,.012,dot(a-b,a-b)));
    return (mix(x,y,t)-.5)*(2.09*spread);
}

void main(){
    ivec3 i=ivec3(gl_GlobalInvocationID)+ivec3(first_voxel.xyz);
    ivec3 n=imageSize(fine);
    if(any(greaterThanEqual(i,n)))return;
    vec3 uv=(vec3(i)+.5)/vec3(n);
    vec3 cells=round(extent_gain.xyz/lower_h.w);
    vec3 site=tap_inside(uv,cells,textureSize(body,0));
    float base=textureLod(body,site,0.).r;
    if(base<.006||extent_gain.w==0.){
        imageStore(fine,i,vec4(base));
        return;
    }
    vec3 extent=extent_gain.xyz;
    vec3 at=tap_inside(uv,cells,textureSize(traceA,0));
    vec4 first=textureLod(traceA,at,0.),second=textureLod(traceB,at,0.);
    float unit=clamp(scale.x*lower_h.w,.84,2.56);
    vec3 p=(lower_h.xyz+uv*extent)/unit;
    // Renew a hidden chart only where there has been travel. A static
    // volume has no distance, hence no phase drift as the charts change.
    vec3 shift=vec3(.23,-.45,.68);
    vec3 a=first.xyz/unit+shift*renewal.x*smoothstep(.0,.07,first.w);
    vec3 b=second.xyz/unit+shift*renewal.y*smoothstep(.0,.07,second.w);
    vec4 broad=fibre(p,a,b);
    // Long rolls need relative travel. On a gently rising edge keep
    // the small folds, without letting them break the stalk in two.
    float travel=mix(first.w,second.w,renewal.z);
    float intensity=.54+.46*smoothstep(.025,.35,travel);
    // Each shorter band follows the displacement of the larger roll.
    // A motion receipt alone never lights a stationary or empty cell.
    vec3 offset=lower_h.xyz+uv*extent-axis_from.xyz;
    vec3 axis=axis_to.xyz-axis_from.xyz;
    float distance_m=length(offset-axis*clamp(dot(axis,offset)/max(.0001,dot(axis,axis)),0.,1.));
    float reach=max(.001,axis_from.w);
    float carried=smoothstep(.045,.48,travel)*(1.-smoothstep(.44*reach,reach,distance_m));
    float quiet=carried*scale.w;
    float afterbeat=carried*renewal.w;
    float emphasis=carried*first_voxel.w;
    float middle=1.-.54*quiet+.36*afterbeat;
    float point=1.-.80*quiet+.61*afterbeat;
    vec3 bend=.183*broad.xyz*(scale.y*intensity)*(1.-.28*quiet+.47*emphasis);
    vec4 mid=fibre((p+bend)*2.61,2.61*a,2.61*b);
    bend+=.081*mid.xyz*scale.y*middle;
    vec4 tip=fibre((p+bend)*6.37,6.37*a,6.37*b);
    bend+=.035*tip.xyz*scale.y*point;
    vec3 warped=uv+bend*unit*extent_gain.w/extent;
    warped=tap_inside(warped,cells,textureSize(body,0));
    float sheet=clear_path(uv*cells,warped*cells,ivec3(cells))?textureLod(body,warped,0.).r:base;
    // A fold near an obstacle may cut into a lit sheet, but should
    // not pull a bright front out of an almost empty contact fringe.
    if(gates(ivec3(uv*cells),ivec3(cells))!=0)sheet=min(sheet,1.42*base);
    float core=mix(base,sheet,.9);
    float folds=broad.w*(.24+.23*emphasis)+mid.w*.247*middle+tip.w*.175*point;
    core*=1.+.18*quiet+.49*emphasis;
    float margin=smoothstep(.006,.108,base);
    float strength=smoothstep(.044,.29,core);
    float s=core+scale.z*folds*strength*extent_gain.w*(.5+.5*intensity);
    imageStore(fine,i,vec4(margin*clamp(s,0.,1.)));
}
