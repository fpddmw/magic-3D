#pragma once
#include "geometry.h"
#include <array>

namespace drape {
// SI units. The mesh does not contain rig names, part ids or animation samples.
constexpr int wire=4411;
struct Bundle {
    int id=0;
    bool loose=false;
    // Multiple samples of one soft volume must not knot as solid cables.
    // Different volumes and two load-bearing guides still collide.
    bool overlaps(const Bundle &other)const{
        return id!=0&&id==other.id&&(loose||other.loose);
    }
};
struct Point {
    V x,prev,v;
    float w=0, radius=0, friction=0;
    V rest;
    int frame=-1,component=-1;
    Bundle fibre;
    float mass=0;
    float gauge=0,front=0,back=0,crush=0;
    V normal,support,smoothed,incident,supportTravel;
    float mobile(V n)const{
        // A unilateral support takes load only when a contact would push
        // this degree of freedom *into* the solid.
        return w*(1-sq(std::clamp(support.dot(n),-1.f,0.f)));
    }
    float extent(V direction)const{
        float s=normal.dot(direction);
        return gauge+max(front*s,-back*s);
    }
};
struct Attachment {
    int frame;
    V pos;
    float weight;
};
struct Offset {
    int frame, channel;
    V delta;
};
struct Eye {
    int i,frame,gate;
    V local;
    float compliance;
    V lambda;
    vector<Attachment> parts;
    vector<Offset> shape;
    V position(const vector<Frame> &frames,const vector<float> &values) const{
        V p=parts.empty()?frames[frame](local):V{};
        for(const auto &a:parts)p+=frames[a.frame](a.pos)*a.weight;
        for(const auto &s:shape)p+=frames[s.frame].q.rot(s.delta)*values[s.channel];
        return p;
    }
};
struct Tie {
    int a,b;
    float length, compliance, viscosity, lambda=0;
    bool unilateral,needsAnchor;
};
struct Hinge {
    int a,b,c,d;
    float theta,compliance,viscosity,lambda=0;
};
struct Face {
    int a,b,c;
    float drag,skin;
    Q invRest;
    float exposure=1,minArea=0;
};
struct Rod {
    int a,b,parent,root;
    Bundle fibre;
    float length, invInertia, axial, bend, torsion, width, drag, viscosity;
    Q natural,intrinsic,rotation,old,spin;
    V stretchLambda,twistLambda;
    float exposure=1;
};
struct Capsule {
    int i,j;
    V a,b;
    float ra,rb,friction;
};
struct Pose {
    vector<Frame> frames;
    vector<float> held,values;
    float density=0, planeHeight=0;
    V gravity,wind,planeNormal;
    struct Gust {V position,velocity;float radius;};
    vector<Gust> sources;
    V air(V p)const{
        V flow=wind;
        for(const auto &g:sources){
            float r=(p-g.position).norm2()/sq(g.radius);
            if(r<1)flow+=g.velocity*sq(1-r);
        }
        return flow;
    }
};
struct Support {
    int a,b,c;
    V weights, pivot;
    // Bind pose in the local space of an optional moving parent.
    int parent;
    Frame relative;
};
struct Pair {
    int i,j; V a,b,deltaA,deltaB;
    float ra,rb,mu;
    Box box;
};
struct Node {
    Box box;
    int stop=0,leaf=-1;
};
// Swept intervals binned along three axes. The masks can only cull
// separated boxes. The final test always uses the unquantized bounds.
struct Intervals {
    using Mask=uint64_t;
    static constexpr int bins=96;
    vector<Mask> table;
    vector<int> order;

    V lo,scale;
    int words=0;
    int bin(float p,float a,float s)const{
        return int(std::clamp((p-a)*s,0.f,float(bins-1)));
    }
    void refit(const vector<Node>& tree);
    void find(const vector<Node>& tree,Box box,vector<int>& found)const;
};
struct Proximity {
    int face;
    V weights;
    float d2;
};
struct Witness {
    int face; float side;
};
struct Contact {
    int i,a,b,c; V weights,n;
    float clearance,mu;
    bool pressed=false;
    float load=0;
};
struct EdgeHit {
    int a,b,c,d;
    float u,v;
    V n;
    float radius,mu;
    bool pressed=false;
    float load=0;
};
struct SolidRange {
    Box domain;
    int start,end;
};
struct ObstacleHit {
    int a,b,c;
    V w,position,translation,n;
    float radius,friction;
};
struct WakeCell {
    float depth, velocity, absorption;
    int owner;
};
struct Stats {
    int steps=0,queries=0,touches=0,slides=0,sweeps=0;
    float stretch=0, maxDepth=0;
};
struct Solver {
    vector<Point> pts;
    vector<Eye> eyes;
    vector<Tie> ties;
    struct Strain { int a,b; float limit; };
    vector<Strain> fibreLimits;
    vector<V> pivots;
    void limit_strain(int);
    vector<Hinge> hinges;
    vector<Face> faces;
    vector<Rod> rods;
    vector<Capsule> capsules;
    vector<Support> skin;
    vector<Pair> pairs;
    vector<Node> tree;
    Intervals intervals;
    V sweepOrigin;
    vector<Contact> hits;
    vector<vector<Witness>> memory;
    vector<vector<int>> fan;
    struct Approach { int region; bool opposing; float sign=0;int seen=0,weight=0,vote=0; };
    vector<vector<Approach>> approach;
    struct Query {int id,first,end;};
    vector<Query> queries;
    vector<Proximity> candidates;
    void survey(int);
    void conclude();
    vector<vector<Witness>> prior;
    vector<vector<Proximity>> nearby;
    vector<int> rim;
    vector<std::array<int,3>> adjoining;
    struct Region {int point, face;float side,orientation;};
    vector<Region> manifold;
    void intersections();
    void select(int,int,V,V);
    void patch(const Query&);
    void resolve_piercing(int,const Face&,V,float);
    vector<EdgeHit> crossings;
    vector<ObstacleHit> obstacleHits;
    vector<SolidRange> ranges;
    vector<int> solids;
    vector<Box> solidBounds;
    // Each range owns its scratch space. No parallel projection or
    // unordered accumulation into material points.
    struct alignas(64) Batch {
        vector<int> neighbours,found;
        vector<Contact> hits;
        vector<EdgeHit> crossings;
        int sweeps=0,queries=0;
    };
    vector<Batch> batches;
    vector<int> solidFaces;
    float longest=0;
    vector<std::array<int,2>> boundaries;
    vector<std::array<int,2>> wires;
    vector<vector<int>> skip;
    vector<Q> rotation,avg;
    vector<float> incidence;
    vector<Frame> display;
    vector<V> impulse;
    vector<WakeCell> shadow;
    vector<V> airCoords;
    float airAge=0;
    // Points live in a non-rotating inertial frame. Only the initial
    // uniform velocity belongs to the frame, never support acceleration.
    V origin,drift,groundTravel;
    std::array<double,3> distance{};
    void rebase();
    void localize(float dt);
    Pose last,now,sub;
    int iterations=0;
    bool preserveLayers=false,curveCaps=false;
    float hz=0, reach=0;
    bool ready=false,contacts=true,relief=false;
    Stats stats;
    explicit Solver(Reader&);
    void read_pose(Reader&);
    void place(V);
    void advance(float);
    void integrate(float);
    void exposure(float);
    void project(float,int);
    void flex(float,int);
    void filament(float,int);
    void build_tree();
    vector<int> islands,active,changed,zoneIndex,componentBounds;
    vector<V> candidate;
    void impacts();
    void detect();
    void proximity(int,int,Batch&);
    void edges(int,int,Batch&);
    struct Separation {const Face *face;const Pair *body;V normal;float height;};
    vector<Separation> planes;
    void barrier(const Face&,const Pair&);
    void separate();
    void obstacles();
    void predict(bool);
    void constrain(float,bool);
    void respond_contact(float);
    void finish(float);
    void inelastic(float);
    vector<float> crest,indent,retained;
    void compress(float);
    float loft_scale(const Support &s) const{
        return s.a==s.b&&s.a==s.c ? retained[s.a] : 1.f;
    }
    void map(bool);
    void respond(vector<float>&,int);
};
struct Session {
    Solver *world=nullptr;
    vector<float> result;
    ~Session(){delete world;}
    const float* request(const float*,size_t,size_t&) noexcept;
};
} // namespace drape
