#pragma once
#include "air.hpp"

namespace matter {
// A moment estimate on the current portions. No persistent fluid state.
// These lengths describe the size of a fold, not the air or image pitch.
// Only occupied neighbourhoods are stored, even in a large open volume.
template<class Value,int Centimetres> struct FlameSupport {
    static constexpr float width=Centimetres/100.f,volume=width*width*width;
    struct Site {
        int64_t key;
        int next;
        Vec point;
        Value value;
    };
    struct Stencil {
        int n=0,index[8];
        float weight[8];
        template<class F>void each(F visit)const{
            for(int j=0;j<n;j++)visit(index[j],weight[j]);
        }
    };
    vector<Site> sites;
    vector<int> bins;
    vector<Stencil> stencil;
    int stride[3];
    int mask;
    int bucket(int64_t k)const{
        return int((uint64_t(k)*0x9e3779b97f4a7c15ULL)>>32)&mask;
    }
    int64_t address(const Air& a,Vec p)const{
        Vec d=(p-a.corner)/width;
        return int(d.x)+stride[1]*int(d.y)+int64_t(stride[2])*int(d.z);
    }
    int lookup(int64_t key)const{
        for(int i=bins[bucket(key)];i>=0;i=sites[i].next)if(sites[i].key==key)return i;
        return -1;
    }
    int insert(int64_t key,Vec p){
        int i=lookup(key);
        if(i>=0)return i;
        auto& head=bins[bucket(key)];
        sites.push_back({key,head,p,{}});
        return head=int(sites.size()-1);
    }
    static int cells(int count,float h){return int(std::ceil(count*h/width))+4;}
    void reset(const Air& a,size_t count){
        stride[0]=1;stride[1]=cells(a.nx,a.h);stride[2]=stride[1]*cells(a.ny,a.h);
        size_t bins_needed=256;
        while(bins_needed<2*count)bins_needed*=2;
        bins.assign(bins_needed,-1);mask=int(bins_needed-1);
        sites.clear();stencil.clear();
        if(stencil.capacity()<count)stencil.reserve(2*count);
    }
    // The motion step changes velocities, never positions. Retain the
    // previous stencils when new releases join after the selection.
    template<class Portions>void include(const Air::Barriers& walls,const Portions& cloud){
        const Air& a=walls.a;
        for(size_t k=stencil.size();k<cloud.size();++k){
            Vec p=cloud[k].p;
            Vec d=(p-a.corner)/width+Vec{.5f,.5f,.5f};
            int x=int(d.x),y=int(d.y),z=int(d.z);
            Vec b=d-Vec{float(x),float(y),float(z)};
            int64_t key=x+1+(y+1)*stride[1]+int64_t(z+1)*stride[2];
            Vec base=p-b*width;
            auto& s=stencil.emplace_back();
            bool test=walls.nearby(p,width+weld_epsilon);
            float total=0;
            for(int u=0;u<8;u++){
                int i=u&1,j=(u>>1)&1,t=u>>2;
                Vec q=base+Vec{float(i),float(j),float(t)}*width;
                float w=(i?b.x:1-b.x)*(j?b.y:1-b.y)*(t?b.z:1-b.z);
                if(!w||!a.inside(q)||(test&&walls.separates(p,q)))continue;
                s.index[s.n]=insert(key+i+j*stride[1]+t*stride[2],q);
                s.weight[s.n++]=w;total+=w;
            }
            if(total)for(int j=0;j<s.n;j++)s.weight[j]/=total;
        }
    }
};

// The same occupied points serve two questions. The wider view estimates
// which motion is common to a moving fold. It carries no state between
// steps and cannot contribute to contact, heat, membership or emission.
struct FlameMoment {
    Vec p,v,spin;
    float sum=0,spread=0,speed2=0,exchange=0;
};
struct FlameFolds:FlameSupport<FlameMoment,56> {
    template<class Portions>void resolve(const Air::Barriers& walls,const Portions& cloud){
        include(walls,cloud);
        for(size_t k=0;k<cloud.size();k++){
            const auto& c=cloud[k];
            stencil[k].each([&](int i,float w){
                Vec r=c.p-sites[i].point;
                float q=w*c.left;
                auto& e=sites[i].value;
                e.p+=r*q;e.v+=c.v*q;
                e.spin+=r.cross(c.v)*q;e.spread+=q*r.norm2();
                e.sum+=q;e.speed2+=q*c.v.norm2();
            });
        }
        // Centring both moments removes translation, including motion
        // shared by the aperture and nearby fire. Collinear opposed
        // streams have no lever arm and do not pick a side.
        for(auto& site:sites){
            auto& e=site.value;
            float inv=1.f/std::max(e.sum,1.e-18f);
            e.p*=inv;
            e.spin=(e.spin-e.p.cross(e.v))*inv;
            float variance=std::max(0.f,e.spread*inv-e.p.norm2());
            float weight=e.sum/(e.sum+3.e4f*width*width*width);
            // A stream turning as one is already resolved. Restore
            // circulation only when the local velocities disagree.
            float speed2=std::max(0.f,e.speed2*inv-(e.v*inv).norm2());
            float coherent=e.spin.norm2()/(variance+.001f);
            float disorder=sat((speed2-coherent)/(speed2+.25f));
            e.spin=(e.spin*(weight*std::sqrt(disorder)/(variance+.012f))).limit(5.f);
            e.v*=inv;
            e.exchange=weight*fade(.5f,6.f,speed2)*8.f;
            e.p+=site.point;
        }
    }
    // Both pieces sum to zero over a neighbourhood before the pointwise
    // acceleration cap. Pull a fast crossing slightly toward the common
    // motion without assigning its velocity, position or membership.
    Vec fold(size_t k,Vec p,Vec v)const{
        Vec force;
        stencil[k].each([&](int i,float w){
            const auto& e=sites[i].value;
            force+=(e.spin.cross(p-e.p)*20.f+(e.v-v)*e.exchange)*w;
        });
        return force;
    }
};

// Local compression and peeling use the finer support. Keep the edges
// that can see one another, never the near side of an intervening wall.
struct FlameSite {
    int side[6]{};
    Vec mean,spin,force,centre,current,ambient;
    float amount=0,fill=0,turn=0,stretch=0,packed=0;
};
struct FlameFlow:FlameSupport<FlameSite,16> {
    template<class Portions>void gather(const Air::Barriers& walls,const Portions& cloud){
        include(walls,cloud);
        for(size_t k=0;k<cloud.size();k++){
            const auto& c=cloud[k];
            stencil[k].each([&](int j,float w){
                auto& f=sites[j].value;
                float q=c.left*w;
                f.amount+=q;f.mean+=c.v*q;f.centre+=c.p*q;
            });
        }
        for(int i=0;i<int(sites.size());++i){
            auto& site=sites[i];
            auto& f=site.value;
            f.fill=f.amount/(f.amount+7.9e4f*volume);
            float inv=1.f/std::max(f.amount,1.e-18f);
            f.mean*=inv;f.centre*=inv;
            f.packed=fade(7.f,26.f,f.amount/(2.72e5f*volume));
            // Use the host's drift once. A fast sheet shears against
            // free air on both sides, even if the air contains no fire.
            f.ambient=walls.a.velocity(site.point);
            f.current=f.mean+(f.ambient-f.mean)*sq(1-f.fill);
            // Make each visible edge once. Opposite sides of a plate
            // never contribute a velocity jump to the same curl.
            bool test=walls.nearby(site.point,width+weld_epsilon);
            for(int d=0;d<3;d++)for(int sign:{-1,1}){
                int side=d*2+(sign>0);
                if(f.side[side])continue;
                int j=lookup(site.key+sign*stride[d]);
                Vec q=site.point+walls.a.axis[d]*(width*sign);
                bool sealed=(walls.a.ground&&q.y<walls.a.corner.y)||(test&&walls.separates(site.point,q));
                if(sealed)f.side[side]=-1;
                else if(j>=0)f.side[side]=j+1;
                if(j>=0)sites[j].value.side[side^1]=sealed?-1:i+1;
            }
        }
    }
    void resolve(const Air& a){
        constexpr int reach=3;
        auto beside=[&](int i,int d,int sign,int steps){
            for(int l=0;l<steps;l++){
                int j=sites[i].value.side[2*d+(sign>0)];
                if(j<=0)break;
                i=j-1;
            }
            return i;
        };
        for(int i=0;i<int(sites.size());++i){
            auto& f=sites[i].value;
            if(f.fill<.0001f)continue;
            Vec curl,roll,gradient;
            Vec change[3];
            Vec air=f.ambient;
            float expansion=0,slope2=0;
            for(int d=0;d<3;d++){
                int j=beside(i,d,-1,1),k=beside(i,d,1,1);
                bool left=f.side[2*d]!=0,right=f.side[2*d+1]!=0;
                auto& low=sites[j].value;
                auto& high=sites[k].value;
                Vec dv=((right?high.current:air)-(left?low.current:air))*(.5f/width);
                curl+=a.axis[d].cross(dv);
                expansion+=Air::get(dv,d);
                slope2+=dv.norm2();
                Air::part(gradient,d)=(left?low.fill:0)-(right?high.fill:0);
                // Air tears a moving edge, but an empty neighbour does not
                // obstruct its advance. Measure crowding only between
                // occupied, mutually visible portions of the current.
                change[d]=((high.mean-f.mean)*high.fill+(f.mean-low.mean)*low.fill)*(.5f/width);
                int l=beside(i,d,-1,reach),r=beside(i,d,1,reach);
                roll+=a.axis[d].cross(sites[r].value.current-sites[l].value.current)*(.5f/(width*reach));
            }
            float strain=std::sqrt(std::max(0.f,slope2-.5f*curl.norm2()));
            f.stretch=std::max({0.f,expansion,.68f*strain+.32f*expansion});
            // Symmetric velocity difference: a turn of the whole stream
            // does not squeeze it. A converging stream gives way across
            // the collision, favouring the open sides. S/|S| has no
            // eigenvalue outside [-1,1], including a head-on impact.
            float closing=0;
            Vec sweep;
            float deformation=0;
            for(int d=0;d<3;d++){
                Vec column=(change[d]+Vec{Air::get(change[0],d),Air::get(change[1],d),
                                           Air::get(change[2],d)})*.5f;
                closing-=Air::get(column,d);
                sweep+=column*Air::get(gradient,d);
                deformation+=column.norm2();
            }
            float rate=std::sqrt(1.f+deformation);
            Vec spread=gradient+sweep/rate;
            float pressure=std::min(32.f,2.4f*std::max(0.f,closing)+.42f*(rate-1.f));
            f.force=(gradient*1.6f+spread*pressure)*f.fill;
            f.spin=curl*.56f+roll*.91f;
            f.turn=f.spin.length();
        }
        for(int i=0;i<int(sites.size());++i){
            auto& f=sites[i].value;
            if(f.turn<.01f)continue;
            Vec g;
            for(int d=0;d<3;d++){
                auto delta=[&](int steps){
                    return sites[beside(i,d,1,steps)].value.turn-sites[beside(i,d,-1,steps)].value.turn;
                };
                Air::part(g,d)=delta(1)+.68f*delta(reach);
            }
            Vec n=g/std::sqrt(1.f+g.norm2());
            f.force+=n.cross(f.spin).limit(7.f)*(.71f+1.01f*f.fill);
        }
    }
    struct Local {
        Vec mean,force;
        float fill=0,stretch=0,packed=0;
    };
    Local read(size_t k,Vec p)const{
        Local r;
        stencil[k].each([&](int j,float w){
            auto& f=sites[j].value;
            r.fill+=w*f.fill;r.stretch+=w*f.stretch;r.packed+=w*f.packed;
            r.mean+=f.mean*(w*f.fill);
            r.force+=(f.force+f.spin.cross(p-f.centre).limit(1.96f)*(1.87f*f.fill))*w+
                     (p-f.centre)*(w*f.packed*(48.f/width));
        });
        if(r.fill>0)r.mean=r.mean/r.fill;
        return r;
    }
};
}
