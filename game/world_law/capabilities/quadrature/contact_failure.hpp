#pragma once
// A finite impact can split a local plug before the entire section bends.
// Trace a pressure cone through actual adjacent matter. A void or an old
// dry crack stops the trace, even if another surface is on the same ray.
// Large indivisible grains keep their own exact polyhedral cut.
namespace matter {
struct ImpactZone {
    static constexpr float slope=.31f;
    Vec center,axis;
    float radius=0;
    float rim(Vec p)const{
        Vec r=p-center;
        float depth=r.dot(axis);
        float side=(r-axis*depth).length();
        return std::max({side-radius-slope*std::max(0.f,depth),depth-3.4f*radius,-depth-radius*.5f});
    }
    Vec outward(Vec p)const{
        Vec v=p-center;
        if(v.dot(axis)>3.32f*radius)return axis;
        return ((v-axis*v.dot(axis)).unit()-axis*slope).unit();
    }
};
struct Spall {
    ImpactZone zone;
    vector<int> members;
    float speed=0,impulse=0;
};
}
