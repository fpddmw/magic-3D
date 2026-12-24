#include <metal_stdlib>
using namespace metal;
constexpr sampler linear_zero(coord::normalized, address::clamp_to_zero, filter::linear);
struct Parameters {
    float scale, previous, slope, contrast;
    float4 fine;      // texture dimensions (Z,Y,X) and second-moment gain
    float4 low, high; // fixed simulation interior [low,high)
};
bool outside(uint3 id, constant Parameters &cfg) {
    return any(id < uint3(cfg.low.xyz)) || any(id >= uint3(cfg.high.xyz));
}
using Field = texture3d<half, access::sample>;
using Sink = texture3d<half, access::write>;
uint3 dims(Field f) { return uint3(f.get_width(), f.get_height(), f.get_depth()); }

// All sums are made independently inside one coarse cell. Zero pad partial edge cells.
struct Means {
    float4 material;
    float3 slope;
    float3 speed, diag, crossed;
};
Means restrict_cells(Field fields, Field flow, uint3 cell, uint r, bool move) {
    float4 mean = 0;
    float3 d = 0, v = 0, diag = 0, mix2 = 0;
    // Discrete orthogonal basis. u, u^2 - E[u^2], and u_i u_j are mutually
    // orthogonal on a complete block. A quadratic term measures thickness
    // and orientation independently of the first moment (the centroid).
    float var = (1.f - 1.f / (r * r)) / 12.f;
    uint3 base = cell * r;
    uint3 span = min(dims(fields) - base, uint3(r));
    float norm = 1.f / (r * r * r);
    // Linear regression against coordinates in [-.5,.5] in cell units.
    float coeff = 12.f * r * r / (r * r - 1);
    for (uint z = 0; z < span.z; z++)
        for (uint y = 0; y < span.y; y++)
            for (uint x = 0; x < span.x; x++) {
                uint3 q = uint3(x, y, z);
                float3 f = float3(fields.read(base + q).xyz);
                mean += float4(f, f.x * f.x);
                float3 u = (float3(q) + .5) / float(r) - .5;
                d += u * f.x;
                diag += (u * u - var) * f.x;
                mix2 += u * u.yzx * f.x;
                if (move)
                    v += float3(flow.read(base + q).zyx) * f.x;
            }
    return {mean * norm, d * (coeff * norm), v / max(mean.x, 1.e-7f),
            diag * norm * 180. / ((1. - 1. / (r * r)) * (1. - 4. / (r * r))), mix2 * norm / (var * var)};
}
kernel void reduce_volume(Field fields [[texture(0)]], Field flow [[texture(1)]], Sink average [[texture(2)]],
                          Sink drift [[texture(3)]], Sink first [[texture(4)]], Sink bend [[texture(5)]],
                          constant Parameters &cfg [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    Means m = restrict_cells(fields, flow, id, uint(cfg.scale), true);
    average.write(half4(m.material), id);
    drift.write(half4(half3(m.speed), half(m.diag.x)), id);
    first.write(half4(half3(m.slope), half(m.diag.y)), id);
    bend.write(half4(half3(m.crossed), half(m.diag.z)), id);
}

float deviation(float4 m) { return sqrt(max(0.f, m.w - m.x * m.x)); }
kernel void predict(Field average [[texture(0)]], Field drift [[texture(1)]], Field previous [[texture(2)]],
                    Sink straight [[texture(3)]], Sink prediction [[texture(4)]],
                    constant Parameters &cfg [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    if (outside(id, cfg)) {
        straight.write(half4(0), id);
        prediction.write(half4(0), id);
        return;
    }
    float3 q = (float3(id) + .5) / cfg.scale;
    float3 uv = q / float3(dims(average));
    float4 m = float4(average.sample(linear_zero, uv));
    straight.write(half4(half3(m.xyz), 0), id);
    float s = m.x;
    if (s > .0002 && cfg.previous > 0) {
        float3 v = float3(drift.sample(linear_zero, uv).xyz);
        float3 xyz = (float3(id) + .5) / cfg.fine.xyz;
        // One displacement calibration for all inlets. No per-shot timing or future.
        float history = previous.sample(linear_zero, xyz - 1.4 * v).x;
        float sigma = deviation(m);
        s += cfg.previous * clamp(history - s, -1.55 * sigma, 1.55 * sigma);
    }
    prediction.write(half4(half(s), half(m.y), half(m.z), 0), id);
}

// Compare the current hypothesis with the *saved low-resolution observations*.
kernel void residual(Field average [[texture(0)]], Field drift [[texture(1)]], Field first [[texture(2)]],
                     Field bend [[texture(3)]], Field estimate [[texture(4)]], Sink diff [[texture(5)]],
                     Sink tilt [[texture(6)]], Sink d2 [[texture(7)]], Sink m2 [[texture(8)]],
                     constant Parameters &cfg [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    float4 a = float4(average.read(id));
    Means p = restrict_cells(estimate, estimate, id, uint(cfg.scale), false);
    float sigma = deviation(a), current = deviation(p.material);
    diff.write(half4(half3(a.xyz - p.material.xyz), half((sigma - current) / (.06f + current))), id);
    tilt.write(half4(half3(float3(first.read(id).xyz) - p.slope), half(p.material.x)), id);
    float3 diag = float3(drift.read(id).w, first.read(id).w, bend.read(id).w);
    d2.write(half4(half3(diag - p.diag), 0), id);
    m2.write(half4(half3(float3(bend.read(id).xyz) - p.crossed), 0), id);
}

// The same orthogonal basis also makes a useful lower-cost reconstruction.
// It has one output field, no residuals, no velocity and no memory across frames.
float curvature(float3 z, float var, float3 diag, float3 mixed) {
    return dot(z * z - var, diag) + dot(z * z.yzx, mixed);
}

kernel void spatial(Field average [[texture(0)]], Field drift [[texture(1)]], Field tilt [[texture(2)]],
                    Field m2 [[texture(3)]], Sink result [[texture(4)]],
                    constant Parameters &cfg [[buffer(0)]], uint3 id [[thread_position_in_grid]]) {
    if (outside(id, cfg)) {
        result.write(half4(0), id);
        return;
    }
    float3 q = (float3(id) + .5) / cfg.scale;
    float3 uv = q / float3(dims(average));
    float3 obs = float3(average.sample(linear_zero, uv).xyz);
    float f = 0;
    if (obs.x > .0001) {
        int3 lower = int3(floor(q - .5f));
        float3 frac = q - .5f - float3(lower);
        // Smoothly overlap fits within a half-cell-wide transition region.
        float3 t = smoothstep(.25f, .75f, frac);
        float var = (1.f - 1.f / (cfg.scale * cfg.scale)) / 12.f;
        for (uint i = 0; i < 8; i++) {
            int3 offset = int3(i & 1, (i >> 1) & 1, i >> 2);
            int3 p = lower + offset;
            if (any(p < 0) || any(p >= int3(dims(average))))
                continue;
            float3 weight = mix(1.f - t, t, float3(offset));
            float mean = float(average.read(uint3(p)).x);
            float4 slope = float4(tilt.read(uint3(p)));
            float4 mixed = float4(m2.read(uint3(p)));
            float3 diag = float3(drift.read(uint3(p)).w, slope.w, mixed.w);
            float3 z = frac - float3(offset);
            float value = mean + dot(slope.xyz, z) + curvature(z, var, diag, mixed.xyz);
            f += value * (weight.x * weight.y * weight.z);
        }
    }
    result.write(half4(half(saturate(f)), half(obs.y), half(obs.z), 0), id);
}

// Blend corrections from eight cells. C1 weights suppress lattice edges where
// neighbouring cells disagree. A void in the current input always rejects history.
kernel void correct(Field average [[texture(0)]], Field diff [[texture(1)]], Field tilt [[texture(2)]],
                    Field d2 [[texture(3)]], Field m2 [[texture(4)]], Field estimate [[texture(5)]],
                    Sink result [[texture(6)]], constant Parameters &cfg [[buffer(0)]],
                    uint3 id [[thread_position_in_grid]]) {
    if (outside(id, cfg)) {
        result.write(half4(0), id);
        return;
    }
    float3 q = (float3(id) + .5) / cfg.scale;
    float3 uv = q / float3(dims(average));
    float4 obs = float4(average.sample(linear_zero, uv));
    float3 value = float3(estimate.read(id).xyz);
    float3 delta = 0;
    if (obs.x > .0001) {
        int3 lower = int3(floor(q - .5));
        float3 frac = q - .5 - float3(lower);
        float3 t = smoothstep(0.f, 1.f, frac);
        for (uint i = 0; i < 8; i++) {
            int3 offset = int3(i & 1, (i >> 1) & 1, i >> 2);
            int3 p = lower + offset;
            if (any(p < 0) || any(p >= int3(dims(average))))
                continue;
            float3 weight = mix(1.f - t, t, float3(offset));
            float4 correction = float4(diff.read(uint3(p)));
            float4 slope = float4(tilt.read(uint3(p)));
            float3 z = frac - float3(offset);
            float linear = dot(slope.xyz, z);
            float var = (1.f - 1.f / (cfg.scale * cfg.scale)) / 12.f;
            float width = cfg.fine.w;
            float extra = curvature(z, var, float3(d2.read(uint3(p)).xyz), float3(m2.read(uint3(p)).xyz));
            correction.x += width * extra;
            float missing = (value.x - slope.w) * clamp(correction.w, -.45f, .7f);
            correction.x += cfg.slope * linear + cfg.contrast * missing;
            delta += correction.xyz * (weight.x * weight.y * weight.z);
        }
    } else {
        delta = float3(diff.sample(linear_zero, uv).xyz);
    }
    value = clamp(value + delta, float3(0), float3(1, 4, 3));
    value.x = min(value.x, obs.x + 2.4f * deviation(obs));
    result.write(half4(half3(value), 0), id);
}
