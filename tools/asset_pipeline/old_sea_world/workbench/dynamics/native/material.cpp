// Adapted from PositionBasedDynamics (XPBD::solve_DistanceConstraint,
// PositionBasedCosseratRods) and Jolt Physics (SoftBodyMotionProperties,
// dihedral and rod projections). See ../notices and ../upstream.lock.
#include "solver.h"
namespace drape {
// XPBD with a material time constant for strain-rate damping. Multipliers
// survive solver passes, never substeps. A slack tether only resists tension.
void Solver::project(float k,int pass){
    for(auto &e:eyes){
        auto &p=pts[e.i];
        if(!p.w||(e.gate>=0&&!sub.held[e.gate]))continue;
        float alpha=e.compliance*k;
        V dl=(e.position(sub.frames,sub.values)-p.x-e.lambda*alpha)/(p.w+alpha);
        e.lambda+=dl;
        p.x+=dl*p.w;
    }
    float invH=sqrtf(k);
    int end=int(ties.size());
    for(int it=0;it<end;++it){
        auto &c=ties[pass&1?end-1-it:it];
        auto &a=pts[c.a],&b=pts[c.b];
        if(!pass)c.lambda=0;
        if(c.needsAnchor&&b.w>0)continue; // its support has been released
        V d=b.x-a.x;
        float len=d.length();
        if(len<1.e-8f||a.w+b.w==0)continue;
        V dir=d/len;
        float residual=len-c.length;
        if(c.unilateral&&residual<=0&&c.lambda==0)continue;
        float alpha=c.compliance*k, gamma=c.viscosity*invH;
        float viscous=gamma*dir.dot(d-(b.prev-a.prev));
        float dl=-(residual+alpha*c.lambda+viscous)/((a.w+b.w)*(1+gamma)+alpha);
        if(c.unilateral)dl=min(dl,-c.lambda);
        c.lambda+=dl;
        a.x-=dir*(a.w*dl);b.x+=dir*(b.w*dl);
        if(pass==iterations-1&&c.length>.001f)stats.stretch=max(stats.stretch,residual/c.length);
    }
}
// Once the yarn crimp has been pulled straight its tangent stiffness
// increases sharply. A unilateral strain limit on the actual material
// edges leaves folding, compression and lateral movement free.
void Solver::limit_strain(int pass){
    int n=int(fibreLimits.size());
    for(int i=0;i<n;++i){
        const auto &l=fibreLimits[pass&1?i:n-1-i];
        auto &a=pts[l.a],&b=pts[l.b];
        V d=b.x-a.x;
        float d2=d.norm2();
        if(d2<=sq(l.limit))continue;
        float length=sqrtf(d2);
        V dir=d/length;
        float wa=a.mobile(dir),wb=b.mobile(-dir);
        if(wa+wb<=eps)continue;
        V correction=dir*((length-l.limit)/(wa+wb));
        a.x+=correction*wa;
        b.x-=correction*wb;
    }
    // Coarse elements can collapse to a line under a moving boundary.
    // Resist extreme in-plane loss of area without a target normal.
    // Rigid rotation, drape and folds around shared edges are free.
    for(const auto &f:faces){
        auto &a=pts[f.a],&b=pts[f.b],&c=pts[f.c];
        V u=b.x-a.x,v=c.x-a.x,n=u.cross(v);
        if(n.norm2()>=sq(f.minArea))continue;
        float area=n.length();
        n=n.normal(a.normal);
        V gb=v.cross(n),gc=n.cross(u),ga=-gb-gc;
        float s=a.w*ga.norm2()+b.w*gb.norm2()+c.w*gc.norm2();
        if(s<eps)continue;
        float impulse=(f.minArea-area)/s;
        a.x+=ga*(impulse*a.w);
        b.x+=gb*(impulse*b.w);
        c.x+=gc*(impulse*c.w);
    }
}
// Signed dihedral around directed edge a-b. Opposite vertices c and d.
// The two normals agree for a flat sheet regardless of global orientation.
void Solver::flex(float k,int pass){
    float invH=sqrtf(k);
    int end=int(hinges.size());
    for(int it=0;it<end;++it){
        Hinge &s=hinges[pass&1?end-1-it:it];
        if(!pass)s.lambda=0;
        Point &a=pts[s.a],&b=pts[s.b],&c=pts[s.c],&d=pts[s.d];
        V edge=b.x-a.x,u=c.x-b.x,v=d.x-b.x;
        float len=edge.length();
        V l=edge.cross(u),r=v.cross(edge);
        float L=l.norm2(),R=r.norm2();
        if(min(L,R)<1e-19f||len<1.e-7f)continue;
        float err=atan2f(r.cross(l).dot(edge)/len,l.dot(r))-s.theta;
        if(err>pi)err-=2*pi;
        if(err<-pi)err+=2*pi;
        l*=1/L;r*=1/R;
        V ga=(l*u.dot(edge)+r*v.dot(edge))/len;
        V gc=l*len,gd=r*len,gb=-ga-gc-gd;
        float alpha=s.compliance*k,gamma=s.viscosity*invH;
        float w=a.w*ga.norm2()+b.w*gb.norm2()+c.w*gc.norm2()+d.w*gd.norm2();
        if(w<eps)continue;
        float viscous=gamma*(ga.dot(a.x-a.prev)+gb.dot(b.x-b.prev)+gc.dot(c.x-c.prev)+gd.dot(d.x-d.prev));
        float dl=-(err+alpha*s.lambda+viscous)/(w*(1+gamma)+alpha);
        s.lambda+=dl;
        a.x+=ga*(dl*a.w);b.x+=gb*(dl*b.w);
        c.x+=gc*(dl*c.w);d.x+=gd*(dl*d.w);
    }
}
// Position and orientation based Cosserat rods. The only frame tied to
// the rig is a clamped root. Other frames retain a relative material twist.
void Solver::filament(float k,int pass){
    int end=int(rods.size());
    for(int it=0;it<end;it++){
        Rod &r=rods[pass&1?end-1-it:it];
        Point &a=pts[r.a],&b=pts[r.b];
        float wi=r.root<0?r.invInertia:0;
        float alpha=r.axial*k;
        float denom=a.w+b.w+4*wi*sq(r.length)+alpha;
        if(denom>eps){
            Q q=r.rotation;
            V delta=(b.x-a.x-q.director()*r.length+r.stretchLambda*alpha)/denom;
            r.stretchLambda-=delta;
            a.x+=delta*a.w;
            b.x-=delta*b.w;
            Q bar{{-q.v.y,q.v.x,-q.w},q.v.z};
            r.rotation=(q+(Q{delta,0}*bar)*(2*wi*r.length)).normal();
        }
        if(r.parent<0)continue;
        Rod &parent=rods[r.parent];
        float wp=parent.root<0?parent.invInertia:0;
        if(wi+wp==0)continue;
        Q x=parent.rotation,y=r.rotation;
        Q omega=x.inv()*y;
        V diff=(omega.dot(r.intrinsic)<0?omega+r.intrinsic:omega-r.intrinsic).v;
        float alphaB=r.bend*k,alphaT=r.torsion*k;
        V impulse{(diff.x+alphaB*r.twistLambda.x)/(wi+wp+alphaB),
                  (diff.y+alphaB*r.twistLambda.y)/(wi+wp+alphaB),
                  (diff.z+alphaT*r.twistLambda.z)/(wi+wp+alphaT)};
        r.twistLambda-=impulse;
        parent.rotation=(x+(y*Q{impulse,0})*wp).normal();
        r.rotation=(y-(x*Q{impulse,0})*wi).normal();
    }
}
}
