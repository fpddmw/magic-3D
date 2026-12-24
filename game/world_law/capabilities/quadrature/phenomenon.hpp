#pragma once
#include "cells.hpp"

namespace matter {
// Observation is local to one resident. No receipt or right can be
// manufactured from a component's intensity, its descendants or its ID.
namespace phenomena {
enum Signal {Reaction, Rotation, Excess};
struct Evidence {
    float density=0;
    Vec axis;
};
struct Component {
    int key=0;
    double sum=0;
    Vec centre,axis,velocity;
    vector<int> sites,parents;
};

struct Layer {
    uint64_t stamp=0;
    int next=1;
    vector<Component> regions;
    vector<Evidence> values;
    vector<int> labels;

    // Different physical measures can use the same connected support and
    // association. The measure provides normalized low and high cutoffs.
    template<class Grid,class Sample>
    void read(const Grid& a,Sample sample,float high,int minimum){
        if(stamp==a.generation)return;
        values.resize(a.size);
        labels.assign(a.size,-1);
        a.cells([&](int i){
            values[i]=a.solid[i]?Evidence{}:sample(i);
            if(values[i].density>=1)labels[i]=0;
        });
        // A chain of gradually bending neighbouring vectors must not
        // join opposed cores. Grow outwards from the firmest evidence.
        vector<int> seeds;
        a.cells([&](int i){if(!labels[i]&&values[i].density>=high)seeds.push_back(i);});
        std::sort(seeds.begin(),seeds.end(),[&](int u,int v){
            return values[u].density!=values[v].density?values[u].density>values[v].density:u<v;
        });
        vector<Component> fresh;
        Component b;
        for(int i:seeds){
            if(labels[i])continue;
            labels[i]=-1;b.sites.push_back(i);
            for(size_t k=0;k<b.sites.size();k++){
                int u=b.sites[k];
                for(int d=0;d<3;d++)for(int s:{-a.stride[d],a.stride[d]}){
                    int j=u+s;
                    if(labels[j]||!a.get(a.open[s<0?j:u],d))continue;
                    if(values[i].axis.norm2()&&(values[j].axis.dot(values[i].axis)<.45f||
                            values[j].axis.dot(values[u].axis)<0))continue;
                    labels[j]=-1;b.sites.push_back(j);
                }
            }
            if(int(b.sites.size())<minimum){b.sites.clear();continue;}
            for(int j:b.sites){
                float w=values[j].density;
                b.sum+=w;b.centre+=a.position[j]*w;b.axis+=values[j].axis*w;
                b.velocity+=a.mid[j]*w;
            }
            b.centre=b.centre/float(b.sum);b.axis=b.axis.unit();b.velocity=b.velocity/float(b.sum);
            fresh.push_back(std::move(b));b=Component{};
        }
        // A saturated observer may lose weak regions, but can never switch
        // a stale reference to the newly nearest peak.
        constexpr int limit=64;
        if(fresh.size()>limit){
            std::partial_sort(fresh.begin(),fresh.begin()+limit,fresh.end(),[](auto& l,auto& r){
                return l.sum!=r.sum?l.sum>r.sum:l.sites.front()<r.sites.front();
            });
            fresh.resize(limit);
        }
        for(int k=0;k<int(fresh.size());k++)for(int i:fresh[k].sites)labels[i]=k+1;
        // A stationary source may replenish itself as its carrier flows
        // through it. Check both that footprint and unobstructed advection.
        std::array<int,limit> substantial{};
        if(stamp+1==a.generation)for(auto& old:regions){
            std::array<int,limit+1> fixed{},moved{};
            for(int i:old.sites){
                if(labels[i]>0)fixed[labels[i]]++;
                Vec p=a.position[i],q=p+old.velocity*a.interval;
                if(a.inside(q)&&labels[a.cell(q)]>0&&a.reach(p,q)>=1)moved[labels[a.cell(q)]]++;
            }
            int sole=-1;
            for(int j=0;j<int(fresh.size());j++){
                auto& now=fresh[j];
                int shared=std::max(fixed[j+1],moved[j+1]);
                if(!shared||(old.axis.norm2()&&old.axis.dot(now.axis)<.45f))continue;
                size_t small=std::min(old.sites.size(),now.sites.size());
                if(5*size_t(shared)<small)continue;
                now.parents.push_back(old.key);
                // Keep weak fringes in the history. Only an overlap that
                // explains a material part of *both* regions competes for
                // continuity. Two substantial heirs close the old reference.
                if(5*size_t(shared)<std::max(old.sites.size(),now.sites.size()))continue;
                substantial[j]++;
                sole=sole==-1?j:-2;
            }
            if(sole>=0)fresh[sole].key=old.key;
        }
        for(size_t i=0;i<fresh.size();i++)if(!fresh[i].key||substantial[i]!=1)fresh[i].key=next++;
        regions.swap(fresh);stamp=a.generation;
    }
    const Component* find(int key,uint64_t at)const{
        if(at==stamp)for(auto& r:regions)if(r.key==key)return &r;
        return nullptr;
    }
};

inline void write(Bytes& b,double x){
    const auto* data=reinterpret_cast<const uint8_t*>(&x);
    b.insert(b.end(),data,data+sizeof(x));
}
inline void write(Bytes& b,Vec p){write(b,p.x);write(b,p.y);write(b,p.z);}

template<class Grid,class GasState>
Bytes inspect(const Grid& a,const GasState* g,Layer& layer,int type,Vec focus){
    if(type==Rotation){
        // Q = -trace(grad(v)^2)/2. Pure translation and planar shear have
        // Q=0 even when their speed or vorticity is large.
        layer.read(a,[&](int i)->Evidence{
            Vec m[3];
            for(int d=0;d<3;d++){
                int s=a.stride[d];
                if(!a.get(a.open[i],d)||!a.get(a.open[i-s],d)||
                   !a.inside(a.position[i+s])||!a.inside(a.position[i-s]))return {};
                m[d]=(a.mid[i+s]-a.mid[i-s])*(.5f/a.h);
            }
            auto x=m[0],y=m[1],z=m[2];
            float q=-.5f*(sq(x.x)+sq(y.y)+sq(z.z))-x.y*y.x-x.z*z.x-y.z*z.y;
            if(q<4.f)return {};
            return {q*.25f,Vec{y.z-z.y,z.x-x.z,x.y-y.x}.unit()};
        },4,4);
    }else{
        if(a.generation&&(!g||g->generation!=a.generation))return {};
        layer.read(a,[&](int i)->Evidence{
            if(type==Excess)return {g->mix[i].heat/(g->capacity*45.f),{}};
            return {g->glow[i].reacted/(g->dt*a.h*a.h*a.h*3500.f),{}};
        },type==Excess?3:10,1);
    }
    Bytes out;
    write(out,layer.stamp);write(out,layer.regions.size());
    for(auto& b:layer.regions){
        // The nearest *occupied* sample decides pointing. A centroid in a
        // wall, hole or the gap between two arms gives no access.
        int at=-1;float best=std::numeric_limits<float>::max();
        for(int i:b.sites){
            float dist=(a.position[i]-focus).norm2();
            if(dist<best&&a.reach(focus,a.position[i])>=1){at=i;best=dist;}
        }
        write(out,b.key);write(out,b.centre);write(out,b.velocity);write(out,b.axis);
        write(out,at<0?b.centre:a.position[at]);write(out,at>=0);
        write(out,b.sum);write(out,b.sites.size());write(out,b.parents.size());
        for(int id:b.parents)write(out,id);
    }
    return out;
}

struct Portion {
    double joules=0;
    Vec location,velocity;
    void add(Vec p,Vec v,double j){
        joules+=j;location+=p*float(j);velocity+=v*float(j);
    }
};
struct Request {
    int type=0,key=0;
    Vec centre;
    float radius=0;
    double joules=0,impulse=0,delta=0;
    Vec removed_impulse,removed_moment;
    std::array<Portion,8> bins;
    void grant(Vec p,Vec v,double j){
        int id=int(p.x>centre.x)+2*int(p.y>centre.y)+4*int(p.z>centre.z);
        bins[id].add(p,v,j);
    }
};

// Receipts for gas are part of its proposal. Kinetic debits are part of
// the earlier fluid step. A rejected proposal cannot be redeemed.
struct Exchange {
    std::array<Layer,3> layers;
    vector<Request> requests;
    void read(Reader& r,uint64_t stamp){
        vector<Request> plan(r.left?r.integer(32):0);
        for(auto& d:plan){
            d.type=r.integer(Excess);d.key=r.integer(0x7fffffff);d.centre=r.vec();
            d.radius=r.real();d.joules=r.real();d.impulse=r.real();d.delta=r.real();
            check(layers[d.type].find(d.key,stamp)&&d.radius>0&&d.radius<=10&&
                d.joules>0&&d.joules<=1.e7&&d.impulse>=0&&d.delta>=0);
        }
        check(!r.left);requests.swap(plan);
    }
    // Plan each consumer against the same cells. Where consumers overlap,
    // divide only the amount actually removed in proportion to the bids.
    template<class Grid,class Available,class Debit>
    void share(const Grid& a,vector<Request>& out,bool mechanical,Available available,Debit debit)const{
        struct Bid {int k;double amount;};
        struct Site {int at;double stock;vector<Bid> bids;};
        vector<Site> sites;
        std::unordered_map<int,int> slots;
        for(int k=0;k<int(out.size());k++){
            auto& d=out[k];
            if(mechanical!=(d.type==Rotation))continue;
            auto* b=layers[d.type].find(d.key,a.generation-1);
            check(b!=nullptr);
            double joules=0,impulse=0,peak=0;
            vector<std::pair<int,double>> bids;
            for(int i:b->sites){
                Vec p=a.position[i];
                if(a.solid[i]||(p-d.centre).norm2()>sq(d.radius)||a.reach(d.centre,p)<1)continue;
                auto add=[&](int index,double stock,double speed){
                    if(stock<=0)return;
                    auto it=slots.emplace(index,int(sites.size()));
                    if(it.second)sites.push_back({index,stock,{}});
                    int id=it.first->second;
                    bids.emplace_back(id,stock);
                    joules+=stock;impulse+=a.kg*speed;peak=std::max(peak,speed);
                };
                available(i,*b,d,add);
            }
            if(!joules)continue;
            // Cap the joint withdrawal below. Prematurely saturating both
            // bids at 1 would split a scarce cell equally at unequal rates.
            double fraction=d.joules/joules;
            if(mechanical){
                double speed=std::min(d.impulse/impulse,d.delta/peak);
                fraction=std::min(fraction,speed);
            }
            for(auto it:bids)sites[it.first].bids.push_back({k,it.second*fraction});
        }
        for(auto& s:sites){
            double total=0;
            for(auto b:s.bids)total+=b.amount;
            if(total<=0)continue;
            Vec point,velocity,recoil;
            double paid=debit(s.at,std::min(s.stock,total),point,velocity,recoil);
            for(auto b:s.bids){
                auto& d=out[b.k];
                double part=b.amount/total;
                d.grant(point,velocity,paid*part);
                Vec j=recoil*float(part);
                d.removed_impulse+=j;
                d.removed_moment+=(point-d.centre).cross(j);
            }
        }
    }
    template<class Grid>
    void brake(Grid& a){
        // Use only faces rotating in the detected direction. Reserve the
        // linear fraction of speed as well, so simultaneous brakes respect
        // each impulse bound even on a fully depleted face.
        share(a,requests,true,[&](int i,const Component& b,const Request& bid,auto add){
            for(int d=0;d<3;d++){
                if(!a.get(a.open[i],d))continue;
                Vec site=a.position[i]+a.axis[d]*(.5f*a.h);
                Vec rad=site-b.centre;
                float turn=a.get(b.axis.cross(rad),d);
                float u=a.get(a.flow[i],d);
                float w=u+a.get(a.front[i],d);
                if(turn*w<=0||turn*u<=0||turn*(u-a.get(b.velocity,d))<=0)continue;
                if((site-bid.centre).norm2()>sq(bid.radius)||a.reach(bid.centre,site)<1)continue;
                double speed=std::min({std::abs(w),std::abs(u),std::abs(u-a.get(b.velocity,d))});
                double raw=double(u)+a.get(a.front[i],d);
                add(3*i+d,a.kg*(std::abs(raw)-.5*speed)*speed,speed);
            }
        },[&](int k,double want,Vec& point,Vec& v,Vec& recoil){
            int i=k/3,d=k%3;
            point=a.position[i]+a.axis[d]*(.5f*a.h);v=a.mid[i];
            float& u=a.part(a.flow[i],d);
            double before=u,raw=before+a.get(a.front[i],d);
            double speed=std::abs(raw);
            double change=speed-std::sqrt(std::max(0.,speed*speed-2*want/a.kg));
            u=float(before-std::copysign(change,before));
            // Never grant even a rounding ulp more than the measured loss.
            double dv=before-u;
            if(double(a.kg)*(raw-.5*dv)*dv>want){
                u=std::nextafter(u,float(before));dv=before-u;
            }
            recoil=a.axis[d]*float(dv*a.kg);
            return std::max(0.,double(a.kg)*(raw-.5*dv)*dv);
        });
    }
    template<class Grid,class Mixture>
    double cool(const Grid& a,Mixture& gas,vector<Request>& out)const{
        double removed=0;
        share(a,out,false,[&](int i,const Component&,const Request&,auto add){add(i,gas[i].heat,0);},
        [&](int i,double want,Vec& point,Vec& v,Vec&){
            point=a.position[i];v=a.mid[i];
            float& h=gas[i].heat;
            double old=h;
            h=float(std::max(0.,old-want));
            if(old-h>want)h=std::nextafter(h,float(old));
            removed+=old-h;
            return old-h;
        });
        return removed;
    }
    Bytes receipt(uint64_t stamp,const vector<Request>* proposal)const{
        Bytes out;
        write(out,stamp);write(out,requests.size());
        for(size_t k=0;k<requests.size();k++){
            auto& d=requests[k];
            if(d.type!=Rotation&&(!proposal||proposal->size()!=requests.size()))return {};
            auto& entry=d.type==Rotation?d:(*proposal)[k];
            write(out,entry.key);
            write(out,entry.removed_impulse);write(out,entry.removed_moment);
            for(auto& b:entry.bins){
                write(out,b.joules);
                if(b.joules>0){write(out,b.location/float(b.joules));write(out,b.velocity/float(b.joules));}
            }
        }
        return out;
    }
};
}
}
