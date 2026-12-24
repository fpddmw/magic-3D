#pragma once
// Local, convex regions of deposited matter. A grain can have many such
// regions, e.g. after a local melt. The walls are authoritative. The rim
// loops cache the result of clipping, for contact, moments and readout.
namespace matter {
constexpr int wall_limit=28, facet_limit=512;
struct Wall {
    Vec n;
    float d=0;
    float side(Vec p)const{return n.dot(p)-d;}
};
struct Shell {
    Wall planes[wall_limit];
    Vec points[6*wall_limit];  // sum of face valences <= 6F-12
    uint8_t ends[wall_limit]{};
    int count=0,size=0;
    Vec center;
    float volume=0,area=0,radius=0,intrinsic=0;
    int start(int f)const{return f?ends[f-1]:0;}
    float bound(Vec n)const{
        // Independent lanes reduce the long dependency chain over face
        // loops. Keep all vertices, including nearly coincident corners.
        int i=0;
        float a=-1.e20f,b=a,c=a,d=a;
        for(;i+3<size;i+=4){
            a=std::max(a,n.dot(points[i]));
            b=std::max(b,n.dot(points[i+1]));
            c=std::max(c,n.dot(points[i+2]));
            d=std::max(d,n.dot(points[i+3]));
        }
        float v=std::max(std::max(a,b),std::max(c,d));
        for(;i<size;i++)v=std::max(v,n.dot(points[i]));
        return v;
    }
    float gap(Vec p,int& face)const{
        float v=-1.e20f;
        for(int k=0;k<count;k++){
            float q=planes[k].side(p);
            if(q>v){v=q;face=k;}
        }
        return v;
    }
};
inline Vec orthogonal(Vec n){
    return n.cross(std::abs(n.x)<.67f?Vec{1,0,0}:Vec{0,0,1}).unit();
}
struct Planes {
    Wall plane[wall_limit];
    int count=0;
    bool add(Vec a,float offset){
        float inv=1.f/std::max(1.e-10f,a.length());
        a*=inv;offset*=inv;
        for(int i=0;i<count;++i)if((plane[i].n-a).norm2()<1.e-10f){
            plane[i].d=std::min(offset,plane[i].d);
            return true;
        }
        if(count>=wall_limit)return false;
        plane[count++]={a,offset};
        return true;
    }
    void copy(const Shell& s){
        count=s.count;
        std::copy(s.planes,s.planes+s.count,plane);
    }
    // Clip one tangent polygon at a time. Accumulate oriented tetrahedra
    // about an interior reference so thin, oblique layers stay conditioned.
    bool intersect(Shell& out,float range)const{
        if(count<4)return false;
        out.size=out.count=0;
        double vol=0,moment=0;
        Vec sum,ref;
        float surface=0;
        for(int f=0;f<count;f++){
            const Wall& w=plane[f];
            Vec u=orthogonal(w.n)*range,v=w.n.cross(u),p=w.n*w.d;
            Vec q[2][wall_limit+6];
            Vec* a=q[0];Vec* b=q[1];
            a[0]=p-u-v;a[1]=p+u-v;a[2]=p+u+v;a[3]=p-u+v;
            int size=4;
            for(int k=0;k<count&&size>=3;k++)if(k!=f){
                int n=0;
                Vec prev=a[size-1];
                float last=plane[k].side(prev);
                for(int j=0;j<size;j++){
                    if(n>wall_limit+4)return false;
                    float d=plane[k].side(a[j]);
                    if((d>0)!=(last>0))b[n++]=prev+(a[j]-prev)*(last/(last-d));
                    if(d<=0)b[n++]=a[j];
                    last=d;prev=a[j];
                }
                std::swap(a,b);size=n;
            }
            if(size<3)continue;
            if(!out.size)ref=a[0];
            float area=0;
            Vec x=a[0]-ref;
            for(int j=2;j<size;j++){
                Vec y=a[j-1]-ref,z=a[j]-ref;
                Vec c=(y-x).cross(z-x);
                area+=c.length()*.5f;
                double t=std::max(0.f,x.dot(c));
                vol+=t;
                Vec mean=x+y+z;
                sum+=mean*float(t);
                moment+=t*(mean.norm2()+x.norm2()+y.norm2()+z.norm2());
            }
            if(area<1.e-12f)continue;
            if(out.size+size>6*wall_limit)return false;
            surface+=area;
            std::copy(a,a+size,out.points+out.size);
            out.size+=size;
            out.planes[out.count]=w;
            out.ends[out.count++]=uint8_t(out.size);
        }
        if(vol<1.e-13||out.count<4)return false;
        Vec mean=sum/float(4*vol);
        out.center=ref+mean;
        out.volume=float(vol/6);
        out.intrinsic=std::max(1.e-12f,float((moment/(20*vol)-mean.norm2())*(2./3.)));
        out.area=surface;
        float r2=0;
        for(int j=0;j<out.size;j++)r2=std::max(r2,(out.points[j]-out.center).norm2());
        out.radius=std::sqrt(r2);
        return out.center.valid()&&std::isfinite(out.volume);
    }
};
struct Crystal {
    Shell shell;
    Planes prior;            // unadvanced boundary until the next connectivity solve
    Basis axes;
    Vec chart;              // material origin, fixed even if the COM changes
    Vec site;               // receiving footprint, carried with the body
    Vec aimed;              // corresponding world direction
    Vec preferred;          // incident preference in the material chart
    Vec slope;
    Vec transverse;         // long direction of the incident footprint, in axes
    float anisotropy=0;     // vanishes continuously at a circular section
    uint32_t host=0;        // uid at contact, never an array index
    float footing[4]{};     // reach of the supporting patch, in the material chart
    uint32_t branch=0;      // uid of the finite shoulder that supports this site
    uint32_t unbound=0;     // no substrate at nucleation
    float aspect=1,rate=0,limit=0,taper=0,length=0;
    float incidence=0;
    uint32_t key=0,stream=0;
    int pinned=0;
    uint32_t sealed=0;
    Vec origin(const Cell& c)const{return c.p-axes.world(shell.center);}
    Vec advance()const{return slope+Vec{0,1,0};}
    Vec front(const Cell& c)const{
        // Sample the real outermost face, including a clipped or eroded end.
        Vec n=advance(),best=shell.points[0];
        for(int i=1;i<shell.size;i++)if(n.dot(shell.points[i])>n.dot(best))best=shell.points[i];
        return origin(c)+axes.world(best);
    }
    Vec local(const Cell& c,Vec point)const{return axes.local(point-c.p)+shell.center;}
    Vec vertex(const Cell& c,int k)const{return c.p+axes.world(shell.points[k]-shell.center);}
    float support(Vec n)const{
        Vec u=axes.local(n);
        return shell.bound(u)-shell.center.dot(u);
    }
    float distance(const Cell& c,Vec p,int& f)const{return shell.gap(local(c,p),f);}
    void place(Cell& c,Vec root)const{
        c.p=root+axes.world(shell.center);
        c.normal=axes.y;c.area=.5f*shell.area;c.rest=chart+shell.center;
    }
    // Constrain the plane of a *new* face only. Never retract old material.
    bool bound(Planes& pp,Vec normal,float distance)const{
        return pp.add(normal,shell.count?std::max(shell.bound(normal),distance):distance);
    }
};
static_assert(std::is_trivially_copyable<Crystal>::value);
}
