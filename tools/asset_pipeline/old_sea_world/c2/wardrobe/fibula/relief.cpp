// Tangent-space relief carried by the common two-dimensional pattern.
// Each call is made on one piece only. An adjacent layer never enters the bake.
#include <algorithm>
#include <cmath>
#include <cstdint>

using std::min;
using std::max;
using std::sqrt;
using byte = uint8_t;

struct V {
    float x,y,z;
    V operator+(const V& b)const {return {x+b.x,y+b.y,z+b.z};}
    V operator-(const V& b)const {return {x-b.x,y-b.y,z-b.z};}
    V operator*(float s)const {return {x*s,y*s,z*s};}
};
inline float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
inline V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
inline V unit(V a){return a*(1.f/sqrt(max(dot(a,a),1.e-18f)));}
inline V read(const float*p){return {p[0],p[1],p[2]};}
inline float saturate(float x){return max(0.f,min(1.f,x));}
inline float ease(float a,float b,float x){float t=saturate((x-a)/(b-a));return t*t*(3.f-2.f*t);}
inline byte pack(float x){return byte(.5f+255.f*saturate(x));}
inline void set(byte* p,V a){p[0]=pack(a.x);p[1]=pack(a.y);p[2]=pack(a.z);}
inline void normal(byte* p,V a){set(p,unit(a)*.5f+V{.5f,.5f,.5f});}

extern "C" int lay_down(int w,int h,int stride,int count,const int* tris,
                        const float* uv,const float* data,float* grid,byte* valid){
    int empty=0;
    for(int f=0;f<count;f++){
        int i=tris[f*3],j=tris[f*3+1],k=tris[f*3+2];
        const float *a=&uv[i*2], *b=&uv[j*2], *c=&uv[k*2];
        double bx=b[0]-a[0],cx=c[0]-a[0],by=b[1]-a[1],cy=c[1]-a[1];
        double den=bx*cy-cx*by;
        if(std::abs(den)<1.e-13){++empty;continue;}
        int x0=max(0,int(std::floor(min(a[0],min(b[0],c[0])))));
        int x1=min(w,int(std::ceil(max(a[0],max(b[0],c[0])))));
        int y0=max(0,int(std::floor(min(a[1],min(b[1],c[1])))));
        int y1=min(h,int(std::ceil(max(a[1],max(b[1],c[1])))));
        for(int y=y0;y<y1;y++) for(int x=x0;x<x1;x++){
            double dx=x+.5-a[0],dy=y+.5-a[1];
            float s=float((dx*cy-dy*cx)/den),t=float((dy*bx-dx*by)/den),z=1.f-s-t;
            if(s<-.000002f||t<-.000002f||z<-.000002f)continue;
            int p=y*w+x;
            valid[p]=1;
            for(int v=0;v<stride;v++)
                grid[p*stride+v]=z*data[i*stride+v]+s*data[j*stride+v]+t*data[k*stride+v];
        }
    }
    return empty;
}

// The two closest bands of samples measure the cut profile. The outer
// bands carry the longer pinches and the inside turn. Never sample past
// a shoulder cut, and never bake the shadow of hair onto the cloth.
inline float horizon(int w,int h,int x,int y,const float*hi,const byte*valid,
                     bool pin,V pos,V n,float &crest) {
    static const int offsets[8][2]={{1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1},{0,-1},{1,-1}};
    float valley=0.f;
    crest=0.f;
    for(int i=0;i<8;i++){
        float upper=0.f,lower=0.f;
        for(int j=0;j<5;j++){
            int step=pin?(2<<j):(3<<j);
            if(i%2)step=(step*7+5)/10;
            int s=x+step*offsets[i][0],t=y+step*offsets[i][1];
            if(s<0||s>=w||t<0||t>=h||!valid[t*w+s])break;
            V delta=read(hi+12*(t*w+s))-pos;
            float v=dot(n,delta)/sqrt(dot(delta,delta)+.0001f);
            float weight=1.f-.06f*j;
            upper=max(upper,(v-.029f)*weight);
            lower=max(lower,(-v-.042f)*weight);
        }
        valley+=upper;
        crest+=lower;
    }
    crest=saturate(crest*.338f);
    return saturate(valley*.431f);
}

inline float sq(float x){return x*x;}
inline float stripe(float at,float width,float x){return ease(width+.32f,width-.21f,std::abs(x-at));}

extern "C" void stamp(int w,int h,int piece,const float*hi,const float*lo,
                      const byte*valid,byte*sculpt,byte*mask,byte*emphasis){
    bool pin=piece==5;
    for(int y=0;y<h;y++) for(int x=0;x<w;x++){
        int j=y*w+x;
        if(!valid[j])continue;
        const float *p=hi+j*12,*q=lo+j*7;
        V n=unit(read(p+3)),b=unit(read(q)),t=unit(read(q+3)-b*dot(b,read(q+3)));
        V bitan=cross(b,t)*q[6];
        V m=unit({dot(n,t),dot(n,bitan),dot(n,b)});
        normal(sculpt+3*j,m);
        float peak;
        float bowl=horizon(w,h,x,y,hi,valid,pin,read(p),n,peak);
        float cavity=saturate(1.f-bowl*(pin?.82f:.59f));
        if(pin) {
            set(mask+3*j,{p[6],p[7],cavity});
        } else {
            float edge=p[6],s=p[9],d=p[8];
            d+=.33f*std::sin(.076f*s+.83f)+.18f*std::cos(.12f*s)+.27f*std::cos(.023f*s+1.5f);
            if(piece==0)d*=1.16f;
            float reserve=ease(2.f,8.4f,edge);
            float tape=ease(7.2f,10.f,d)*ease(27.6f,24.6f,d)*reserve;
            float gold=max(stripe(11.6f,.94f,d),stripe(20.2f,1.82f,d))*reserve;
            float facing=.56f*ease(6.1f,4.4f,edge);
            set(mask+3*j,{gold,max(facing,tape),cavity});
        }
        set(emphasis+3*j,{peak,bowl,1.f-saturate(m.z)});
    }
}

