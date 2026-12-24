#include <metal_stdlib>
using namespace metal;
constexpr sampler lin(coord::normalized, address::clamp_to_zero, filter::linear);

struct Camera {
    float4 eye, look, right, up;
    float4 origin, extent, controls;
};
struct Beam {
    float3 rgb;
    float T;
};

float2 bounds(float3 p, float3 dir, float3 low, float3 extent) {
    float3 a = (low - p) / dir, b = (low + extent - p) / dir;
    return float2(max(0.f, max3(min(a, b).x, min(a, b).y, min(a, b).z)),
                  min3(max(a, b).x, max(a, b).y, max(a, b).z));
}
// Integrate a narrow luminous band over the interval between consecutive samples.
// A smooth CDF keeps oblique views of a nearly tangent fold from aliasing.
float stripe(float a, float b, float center, float width) {
    float lo = min(a, b), hi = max(a, b), reach = max(.0001f, hi - lo);
    float2 x = (float2(lo, hi) - center) / width;
    if (hi - lo < 1.e-4f)
        return fast::exp(-x.x * x.x);
    float2 e = fast::tanh(x * (1.152 + .086 * x * x));
    return max(0.f, .88623 * width * (e.y - e.x) / reach);
}
Beam integrate(texture3d<half> body, float3 o, float3 v, float maxD, constant Camera &cam) {
    float3 lo = cam.origin.xyz, extent = cam.extent.xyz;
    float2 t = bounds(o, v, lo, extent);
    float end = min(maxD, t.y);
    float step = cam.origin.w * .56;
    float3 em = 0;
    float T = 1, old = 0;
    for (float d = t.x + step * .5; d < end && T > .002; d += step) {
        float3 p = o + d * v;
        float3 uv = (p - lo) / extent;
        float4 f = float4(body.sample(lin, uv.zyx));
        float before = old;
        old = f.x;
        if (f.x < .0002 && f.z < .0002 && before < .0002)
            continue;
        float s = .5 * (before + f.x);
        if (cam.controls.x > 0.f) {
            // Raw line integral of the flame marker. Same scale in metres for all studies.
            // Temperature, soot, luminous ridges and opacity are deliberately bypassed.
            em += float3(2.6f * s * step);
            continue;
        }
        float sm = f.z;
        float h = f.y;
        // The translucent blue foot passes into a hot edge, then into a cool red veil.
        float gold = stripe(f.x, before, .668, .046);
        float amber = stripe(f.x, before, .492, .076);
        float lip = stripe(f.x, before, .275, .075);
        float inner = stripe(f.x, before, .773, .12);
        float outglow = smoothstep(.01, .18, s) * (1. - smoothstep(.19, .38, s));
        float clear = smoothstep(.84, .96, s);
        float warmth = smoothstep(.1, 1.1, h);
        float haze = smoothstep(.07, .48, s) * (1 - smoothstep(.62, .93, s));
        float3 E = warmth * (float3(1., .645, .325) * (gold * 15.45 + inner * 2.78) +
                             float3(1., .247, .034) * amber * 4.95 +
                             float3(1., .079, .0055) * (.99 * lip + .23 * haze) +
                             float3(.481, .088, .01) * .16 * outglow + float3(.18, .24, .78) * .32 * clear);
        float absorb = sm * 18.2 + (.66 * haze + .74 * gold + .6 * amber);
        // Light per metre of hot gas plus a contribution per folded front crossed.
        // The latter integrates |d flame|, without amplifying a uniform warm region.
        // Absorption has its own path length; padding a domain changes neither law.
        float crossing = abs(f.x - before);
        em += T * (.66f * step + .05f * crossing) * E;
        T *= exp(-.82f * step * absorb);
    }
    return {em * cam.extent.w, T};
}
kernel void study(texture3d<half> body [[texture(0)]], texture2d<half, access::write> dest [[texture(1)]],
                  constant Camera &cam [[buffer(0)]], uint2 ij [[thread_position_in_grid]]) {
    float2 coord = 2. * (float2(ij) + .5) / float2(dest.get_width(), dest.get_height()) - 1.;
    float3 v = normalize(cam.look.xyz + coord.x * cam.right.xyz - coord.y * cam.up.xyz);
    Beam out = integrate(body, cam.eye.xyz, v, 1000., cam);
    dest.write(half4(half3(out.rgb), half(out.T)), ij);
}

// The film lighting is incidental to the flame. This pass is omitted in the
// neutral view and in *every* arm of the spatial-information comparison.
struct Set {
    Camera camera;
    float4 strengths[4], patch;
};
kernel void room(texture3d<half> body [[texture(0)]], texture2d<half, access::read> scene [[texture(1)]],
                 texture3d<half, access::read> lamps [[texture(2)]],
                 texture2d<half, access::read> person [[texture(3)]],
                 texture2d<half, access::read> depth_shadow [[texture(4)]],
                 texture2d<half, access::write> dest [[texture(5)]], constant Set &stage [[buffer(0)]],
                 uint2 ij [[thread_position_in_grid]]) {
    constant Camera &cam = stage.camera;
    float2 coord = 2. * (float2(ij) + .5) / float2(dest.get_width(), dest.get_height()) - 1.;
    float3 v = normalize(cam.look.xyz + coord.x * cam.right.xyz - coord.y * cam.up.xyz);
    float4 set = float4(scene.read(ij));
    float z = set.a;
    float3 warm = 0;
    for (uint l = 0; l < lamps.get_depth(); l++) {
        warm += stage.strengths[l / 4][l % 4] * float3(lamps.read(uint3(ij, l)).xyz);
    }
    float3 o = cam.eye.xyz;
    float floor_z = cam.controls.y;
    float4 subject = 0;
    float3 shadow = 1;
    int2 local = int2(ij) - int2(stage.patch.xy);
    if (all(local >= 0) && all(local < int2(stage.patch.zw))) {
        subject = float4(person.read(uint2(local)));
        float4 probe = float4(depth_shadow.read(uint2(local)));
        shadow = probe.rgb;
        if (subject.a > .5)
            z = min(z, probe.w);
    }
    float face = min(z, v.z < 0.f ? (floor_z - o.z) / v.z : 1000.f);
    Beam fire = integrate(body, o, v, face, cam);
    float edge = 1 - .167 * dot(coord, coord);
    float3 light = (set.rgb + warm * cam.controls.z) * shadow * (1. - subject.a) + subject.rgb;
    // Only the receiving surfaces and the figure see the set lights.
    // Smoke catches a little of the cold light left after cutoff.
    float3 scattered = float3(.017, .022, .028) * (1. - fire.T);
    dest.write(half4(half3((light * fire.T + fire.rgb + scattered) * edge), half(fire.T)), ij);
}

// Large low-frequency bounced colour. Mirror only the volume that is above the floor.
kernel void mirror(texture3d<half> body [[texture(0)]], texture2d<half, access::write> dest [[texture(1)]],
                   constant Camera &cam [[buffer(0)]], uint2 ij [[thread_position_in_grid]]) {
    float2 coord = 2. * (float2(ij) + .5) / float2(dest.get_width(), dest.get_height()) - 1.;
    float3 v = normalize(cam.look.xyz + coord.x * cam.right.xyz - coord.y * cam.up.xyz);
    float3 o = cam.eye.xyz;
    o.z = cam.controls.y * 2 - o.z;
    v.z = -v.z;
    float3 c = 0;
    if (v.z > 0.0001) {
        o += v * (cam.controls.y - o.z) / v.z;
        c = integrate(body, o, v, 1000., cam).rgb;
    }
    dest.write(half4(half3(c), 1.h), ij);
}
