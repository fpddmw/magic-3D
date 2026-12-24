#[compute]
#version 450
// A tile of stationary, divergence-free displacement and an independent
// scalar. Integer spatial frequencies make opposite edges agree. Motion
// and scale are supplied by the consumer. No frame or scene input.
layout(local_size_x=4,local_size_y=4,local_size_z=4) in;
layout(set=0,binding=0,rgba8) uniform writeonly image3D basis;
const float tau=6.283185307;
uint hash(uint n){
    n^=n>>16;
    n*=0x7feb352du;
    n^=n>>15;
    n*=0x846ca68bu;
    return n^(n>>16);
}
vec3 unit(uint n){
    return vec3(hash(3u*n),hash(3u*n+1u),hash(3u*n+2u))*(1./4294967296.);
}
void main(){
    ivec3 i=ivec3(gl_GlobalInvocationID);
    vec3 p=(vec3(i)+.5)/vec3(imageSize(basis));
    vec4 flow=vec4(0.);
    for(uint m=1u;m<=40u;m++){
        vec3 seed=unit(m+40u);
        vec3 k=round(normalize(unit(m)-.5)*(1.6+seed.x*2.8));
        vec3 tangent=normalize(cross(k,unit(m+80u)-.5));
        float phase=dot(k,p);
        flow+=vec4(tangent*sin(tau*(phase+seed.y)),.58*sin(tau*(phase+seed.z)));
    }
    imageStore(basis,i,.5+.062*flow);
}
