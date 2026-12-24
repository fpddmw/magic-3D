#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>
#include <stdexcept>

namespace drape {
using std::max;
using std::min;
using std::vector;
constexpr float eps=1e-12f;
constexpr float pi=3.14159265358979323846f;
inline float sq(float a){ return a*a; }
inline float unit(float x){ return std::clamp(x,0.f,1.f); }
struct V {
    float x=0,y=0,z=0;
    V operator-()const{return {-x,-y,-z};}
    V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
    V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
    V operator*(float s)const{return {x*s,y*s,z*s};}
    V operator/(float s)const{return *this*(1.f/s);}
    V& operator+=(V b){return *this=*this+b;}
    V& operator-=(V b){return *this=*this-b;}
    V& operator*=(float s){return *this=*this*s;}
    float at(int i)const{return i==0?x:(i==1?y:z);}
    float dot(V b)const{return x*b.x+y*b.y+z*b.z;}
    V cross(V b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
    float norm2()const{return dot(*this);}
    float length()const{return sqrtf(norm2());}
    V normal(V fallback={0,0,0})const{
        float s=norm2();
        return s>1.e-18f?*this/sqrtf(s):fallback;
    }
};
inline V mix(V a,V b,float t){return a+(b-a)*t;}
inline V low(V a,V b){return {min(a.x,b.x),min(a.y,b.y),min(a.z,b.z)};}
inline V high(V a,V b){return {max(a.x,b.x),max(a.y,b.y),max(a.z,b.z)};}
inline V perp(V a){return a.cross(fabsf(a.x)>.8f?V{0,1,0}:V{1,0,0}).normal({0,0,1});}
struct Box {
    V lo,hi;
    Box expand(float r)const{V d{r,r,r};return {lo-d,hi+d};}
    bool overlaps(const Box &b)const{
        return (lo.x<=b.hi.x)&(hi.x>=b.lo.x)&(lo.y<=b.hi.y)&(hi.y>=b.lo.y)&(lo.z<=b.hi.z)&(hi.z>=b.lo.z);
    }
    void add(V p){lo=low(lo,p);hi=high(hi,p);}
    void merge(const Box &b){lo=low(lo,b.lo);hi=high(hi,b.hi);}
};
inline Box span(V a,V b){return {low(a,b),high(a,b)};}
struct Q {
    V v{};
    float w=1;
    Q inv()const{return {-v,w};}
    Q operator-()const{return {-v,-w};}
    Q operator+(Q b)const{return {v+b.v,w+b.w};}
    Q operator-(Q b)const{return {v-b.v,w-b.w};}
    Q operator*(float s)const{return {v*s,w*s};}
    Q operator*(Q b)const{return {v*b.w+b.v*w+v.cross(b.v),w*b.w-v.dot(b.v)};}
    float dot(Q b)const{return v.dot(b.v)+w*b.w;}
    Q normal()const{float s=dot(*this);return s>eps?*this*(1.f/sqrtf(s)):Q{};}
    V rot(V p)const{return p+v.cross(p*w+v.cross(p))*2.f;}
    V director()const{return {2*(v.x*v.z+w*v.y),2*(v.y*v.z-w*v.x),1.f-2*(v.x*v.x+v.y*v.y)};}
    static Q between(V a,V b){
        float d=1+a.dot(b);
        return d>1.e-6f?Q{a.cross(b),d}.normal():Q{perp(a),0};
    }
    static Q basis(V x,V y,V z){
        float t=x.x+y.y+z.z;
        if(t>0) return Q{{y.z-z.y,z.x-x.z,x.y-y.x},1+t}.normal();
        if(x.x>=y.y&&x.x>=z.z)return Q{{1+x.x-y.y-z.z,x.y+y.x,x.z+z.x},y.z-z.y}.normal();
        if(y.y>=z.z)return Q{{x.y+y.x,1+y.y-x.x-z.z,y.z+z.y},z.x-x.z}.normal();
        return Q{{x.z+z.x,y.z+z.y,1+z.z-x.x-y.y},x.y-y.x}.normal();
    }
};
inline Q mix(Q a,Q b,float t){return (a*(1-t)+b*(a.dot(b)<0?-t:t)).normal();}
struct Frame {
    V p; Q q;
    V operator()(V x)const{return p+q.rot(x);}
    Frame operator*(Frame b)const{return {(*this)(b.p),q*b.q};}
    Frame inv()const{return {q.inv().rot(-p),q.inv()};}
};
inline Frame mix(Frame a,Frame b,float t){return {mix(a.p,b.p,t),mix(a.q,b.q,t)};}
struct Reader {
    const float *p,*end;
    explicit Reader(const float *src,size_t n):p(src),end(src+n){}
    static void need(bool ok){if(!ok)throw std::runtime_error("malformed dynamics data");}
    float scalar(float l=-1e12f,float h=1e12f){
        need(p<end);
        float v=*p++;
        need(v>=l&&v<=h);
        return v;
    }
    int count(int limit=1000000,int lo=0){
        float v=scalar(float(lo),float(limit));
        int r=int(v);
        need(v==float(r));
        return r;
    }
    int index(int n,bool optional=false){return count(n-1,optional?-1:0);}
    V vec(){return {scalar(),scalar(),scalar()};}
    Q quat(){Q q{vec(),scalar()}; need(q.dot(q)>.5f&&q.dot(q)<1.5f);return q.normal();}
    Frame frame(){return {vec(),quat()};}
    void done(){need(p==end);}
};
inline void emit(vector<float>& dst, V a){
    dst.push_back(a.x); dst.push_back(a.y); dst.push_back(a.z);
}
inline void emit(vector<float>& dst, Q a){emit(dst,a.v);dst.push_back(a.w);}
} // namespace drape
