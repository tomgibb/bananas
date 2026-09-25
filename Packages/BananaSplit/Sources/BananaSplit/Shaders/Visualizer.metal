#include <metal_stdlib>
using namespace metal;

struct EffectUniforms {
    float time;
    float paletteOffset;
    float resX;
    float resY;
    float energy;
    float bass;
    float mid;
    float treble;
    float beatPulse;
    float syncAmount;
    float param0;
    float param1;
    float param2;
    float param3;
    float pad0;
    float pad1;
    float bands[16];
};

struct FSIn {
    float4 position [[position]];
    float2 uv;
};

constexpr sampler palSampler(coord::normalized, address::repeat, filter::linear);
constexpr sampler palNearestSampler(coord::normalized, address::repeat, filter::nearest);
constexpr sampler texSampler(coord::normalized, address::clamp_to_edge, filter::linear);
constexpr sampler nearestSampler(coord::normalized, address::clamp_to_edge, filter::nearest);
constexpr sampler fbSampler(coord::normalized, address::repeat, filter::linear);

static inline float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

static inline float hash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float2 rot(float2 p, float a) {
    float s = sin(a);
    float c = cos(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

static inline float4 samplePalette(texture2d<float> pal, float t, float offset, constant EffectUniforms &u) {
    float2 uv = float2(fract(t + offset), 0.5);
    if (u.pad0 > 0.5) {
        return pal.sample(palNearestSampler, uv);
    }
    return pal.sample(palSampler, uv);
}

static inline float4 finish(float4 color, constant EffectUniforms &u) {
    return mix(color, float4(1.0), u.beatPulse * 0.28);
}

static inline float bandAt(constant EffectUniforms &u, int i) {
    return u.bands[i];
}

vertex FSIn vs_fullscreen(uint vid [[vertex_id]]) {
    FSIn out;
    float2 uv = float2((vid << 1) & 2, vid & 2);
    out.position = float4(uv * 2.0 - 1.0, 0.0, 1.0);
    out.uv = uv;
    return out;
}

fragment float4 fs_plasma(FSIn in [[stage_in]],
                          constant EffectUniforms &u [[buffer(0)]],
                          texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    float t = u.time;
    float v = 0.0;
    v += sin(p.x * 8.0 + t);
    v += sin(p.y * 7.0 + t * 1.13);
    v += sin((p.x + p.y) * 6.0 + t * 0.7);
    float2 q = p - 0.5;
    v += sin(length(q) * (10.0 + 8.0 * u.energy) - t * 1.6);
    v += sin(p.x * 3.0 + p.y * 9.0 + t * 0.5);
    v *= 0.2 + 0.15 * u.bass;
    float idx = v * 0.5 + 0.5;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_tunnel(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    float r = length(p) + 1e-4;
    float a = atan2(p.y, p.x);
    float z = 1.0 / r + u.time * (1.4 + u.energy * 2.0);
    float idx = fract(z * 0.15) + fract(a / 3.14159265 + u.time * 0.08);
    idx += 0.15 * u.bass * sin(a * 8.0 + u.time);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_julia(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv * 2.0 - 1.0;
    p.x *= u.resX / max(u.resY, 1.0);
    p *= 1.35 - 0.35 * u.energy;
    float2 c = float2(-0.4 + 0.38 * sin(u.time * 0.31), 0.58 * cos(u.time * 0.27));
    c += float2(u.bass, u.mid) * 0.18 * u.syncAmount;
    float2 z = p;
    float i = 0.0;
    const int maxI = 48;
    for (int n = 0; n < maxI; n++) {
        z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        if (dot(z, z) > 12.0) break;
        i += 1.0;
    }
    float idx = i / float(maxI);
    idx = pow(idx, 0.7);
    return finish(samplePalette(pal, idx + u.beatPulse * 0.08, u.paletteOffset, u), u);
}

fragment float4 fs_mandel(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         texture2d<float> pal [[texture(0)]]) {
    float2 target = float2(-0.743643887037151, 0.131825904205330);
    float zoom = exp(fmod(u.time * 0.11, 11.0));
    float2 p = in.uv * 2.0 - 1.0;
    p.x *= u.resX / max(u.resY, 1.0);
    float2 c = target + p * (2.4 / zoom);
    float2 z = 0.0;
    float i = 0.0;
    const int maxI = 56;
    for (int n = 0; n < maxI; n++) {
        z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        if (dot(z, z) > 16.0) break;
        i += 1.0;
    }
    float idx = i / float(maxI);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_rotozoom(FSIn in [[stage_in]],
                           constant EffectUniforms &u [[buffer(0)]],
                           texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    float ang = u.time * (0.35 + 0.4 * u.energy);
    p = rot(p, ang);
    float scale = 2.2 + 1.4 * sin(u.time * 0.22) + u.bass * 1.5;
    p *= scale;
    p += float2(u.time * 0.15, u.time * 0.07);
    uint x = uint(abs(p.x) * 64.0);
    uint y = uint(abs(p.y) * 64.0);
    float idx = float(x ^ y) / 256.0;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_metaballs(FSIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    float field = 0.0;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float2 c = float2(
            0.5 + 0.32 * sin(u.time * (0.4 + fi * 0.17) + fi),
            0.5 + 0.28 * cos(u.time * (0.33 + fi * 0.13) + fi * 1.7)
        );
        float rad = 0.035 + 0.03 * bandAt(u, i) + 0.02 * u.energy;
        float2 d = p - c;
        field += rad / (dot(d, d) + 0.0008);
    }
    float idx = smoothstep(0.6, 2.4, field);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_starfield(FSIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            texture2d<float> pal [[texture(0)]]) {
    float2 uv = in.uv * 2.0 - 1.0;
    uv.x *= u.resX / max(u.resY, 1.0);
    float speed = 0.35 + u.energy * 1.4 + u.beatPulse * 0.8;
    float acc = 0.0;
    for (int layer = 0; layer < 3; layer++) {
        float lf = 1.0 + float(layer) * 0.7;
        for (int i = 0; i < 8; i++) {
            float id = float(i + layer * 17);
            float z = fract(hash11(id * 3.1) + u.time * speed * (0.15 + 0.1 * lf));
            float2 pos = (float2(hash11(id), hash11(id + 4.2)) * 2.0 - 1.0) * 1.2;
            pos += uv * 0.0;
            float2 q = pos / max(z, 0.04);
            float d = length(uv - q);
            float streak = 0.0025 * (1.0 + u.energy * 2.0) / z;
            acc += smoothstep(streak, 0.0, d) * (1.0 - z);
        }
    }
    float idx = clamp(acc, 0.0, 1.0);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_voxel(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 uv = in.uv;
    float camH = 0.55 + 0.08 * sin(u.time * 0.4) + u.bass * 0.12;
    float2 ro = float2(u.time * (0.35 + u.energy * 0.4), 0.0);
    float y = (0.72 - uv.y);
    float idx = 0.05 + uv.y * 0.12;
    const int steps = 48;
    for (int i = 0; i < steps; i++) {
        float z = 0.6 + float(i) * 0.38;
        float2 p = ro + float2((uv.x - 0.5) * z * 1.35, z);
        float n = sin(p.x * 0.55) * 0.25 + sin(p.x * 1.3 + p.y * 0.4) * 0.12;
        n += hash21(floor(p * 0.4)) * 0.08;
        float h = 0.22 + n;
        float sy = (camH - h) / z * 1.8;
        if (y > sy) {
            idx = h * 0.65 + z * 0.015 + u.paletteOffset * 0.0;
            idx += 0.1 * u.treble;
            break;
        }
    }
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_copper(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         texture2d<float> pal [[texture(0)]]) {
    float y = in.uv.y;
    float field = 0.5 + 0.5 * sin(y * 18.0 + u.time * 2.0 + u.paletteOffset * 6.0);
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float by = 0.5 + 0.38 * sin(u.time * (0.55 + fi * 0.11) + fi);
        if (u.syncAmount > 0.5) {
            by = 0.12 + (fi / 8.0) * 0.76 + (bandAt(u, i * 2) - 0.4) * 0.12;
        }
        float h = 0.018 + 0.04 * bandAt(u, i) + 0.01 * u.energy;
        float d = abs(y - by);
        field = max(field, 1.0 - smoothstep(0.0, h, d));
    }
    return finish(samplePalette(pal, field, u.paletteOffset, u), u);
}

fragment float4 fs_moire(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    float2 c1 = float2(0.5 + 0.18 * sin(u.time * 0.4), 0.5 + 0.12 * cos(u.time * 0.33));
    float2 c2 = float2(0.5 + 0.16 * cos(u.time * 0.27), 0.5 + 0.18 * sin(u.time * 0.45));
    float k = 70.0 + 40.0 * u.energy;
    float v = sin(length(p - c1) * k) * sin(length(p - c2) * (k * 0.93));
    float idx = v * 0.5 + 0.5;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_twister(FSIn in [[stage_in]],
                          constant EffectUniforms &u [[buffer(0)]],
                          texture2d<float> pal [[texture(0)]]) {
    float y = in.uv.y;
    float ang = u.time * (1.1 + u.energy) + y * (6.0 + 2.0 * u.mid);
    float c = cos(ang);
    float s = sin(ang);
    float w = (abs(c) + abs(s)) * (0.12 + 0.06 * u.bass);
    float cx = 0.5 + 0.22 * sin(u.time * 0.7 + y * 2.4);
    float x = in.uv.x - cx;
    float idx = 0.02;
    if (abs(x) < w) {
        float uface = (x / max(w, 1e-4)) * 0.5 + 0.5;
        float shade = 0.35 + 0.65 * pow(1.0 - abs(x) / w, 0.6);
        idx = fract(uface * 0.35 + y + u.paletteOffset) * shade + shade * 0.2;
    }
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

static inline float sdOctahedron(float3 p, float s) {
    p = abs(p);
    return (p.x + p.y + p.z - s) * 0.57735027;
}

fragment float4 fs_glenz(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 uv = in.uv * 2.0 - 1.0;
    uv.x *= u.resX / max(u.resY, 1.0);
    float3 ro = float3(0.0, 0.0, -2.4);
    float3 rd = normalize(float3(uv, 1.6));
    float tHit = 0.0;
    float acc = 0.0;
    float scale = 0.85 + 0.2 * u.energy + 0.15 * u.beatPulse;
    for (int i = 0; i < 48; i++) {
        float3 p = ro + rd * tHit;
        p = float3(rot(p.xz, u.time * 0.7), p.y).xzy;
        p.xz = rot(p.xz, u.time * 0.45);
        p.xy = rot(p.xy, u.time * 0.2);
        float d = sdOctahedron(p, scale);
        acc += 0.035 / (abs(d) + 0.02);
        tHit += max(abs(d), 0.02);
        if (tHit > 6.0) break;
    }
    float idx = clamp(acc * 0.12, 0.0, 1.0);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_presentScalar(FSIn in [[stage_in]],
                                constant EffectUniforms &u [[buffer(0)]],
                                texture2d<float> src [[texture(0)]],
                                texture2d<float> pal [[texture(1)]]) {
    float2 uv = float2(in.uv.x, 1.0 - in.uv.y);
    float4 s = src.sample(texSampler, uv);
    float t = s.b;
    return finish(samplePalette(pal, t, u.paletteOffset, u), u);
}

fragment float4 fs_blit(FSIn in [[stage_in]],
                       constant EffectUniforms &u [[buffer(0)]],
                       texture2d<float> src [[texture(0)]],
                       texture2d<float> pal [[texture(1)]]) {
    float2 uv = float2(in.uv.x, 1.0 - in.uv.y);
    float4 c = src.sample(texSampler, uv);
    return finish(c, u);
}

fragment float4 fs_blitNearest(FSIn in [[stage_in]],
                              constant EffectUniforms &u [[buffer(0)]],
                              texture2d<float> src [[texture(0)]],
                              texture2d<float> pal [[texture(1)]]) {
    float2 uv = float2(in.uv.x, 1.0 - in.uv.y);
    return src.sample(nearestSampler, uv);
}

fragment float4 fs_kaleido(FSIn in [[stage_in]],
                          constant EffectUniforms &u [[buffer(0)]],
                          texture2d<float> prev [[texture(0)]],
                          texture2d<float> pal [[texture(1)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    float a = atan2(p.y, p.x);
    float r = length(p);
    float slices = 8.0;
    float tau = 6.2831853 / slices;
    a = abs(fmod(a, tau) - tau * 0.5);
    float2 q = float2(cos(a), sin(a)) * r;
    q = rot(q, u.time * 0.12);
    q *= 0.96 + 0.02 * u.energy;
    float2 sampleUV = q + 0.5;
    sampleUV.y = 1.0 - sampleUV.y;
    float4 old = prev.sample(fbSampler, sampleUV);
    float plasma = 0.5 + 0.5 * sin(r * 18.0 - u.time * 2.0 + a * 6.0);
    float4 ink = samplePalette(pal, plasma + u.bass * 0.2, u.paletteOffset, u);
    float inject = 0.08 + 0.12 * u.beatPulse;
    return mix(old * 0.97, ink, inject);
}

fragment float4 fs_feedback(FSIn in [[stage_in]],
                           constant EffectUniforms &u [[buffer(0)]],
                           texture2d<float> prev [[texture(0)]],
                           texture2d<float> pal [[texture(1)]]) {
    float2 p = in.uv - 0.5;
    p *= 0.955 + 0.03 * u.energy;
    p = rot(p, 0.025 + 0.06 * u.beatPulse);
    float2 sampleUV = p + 0.5;
    sampleUV.y = 1.0 - sampleUV.y;
    float4 old = prev.sample(fbSampler, sampleUV);
    float2 q = in.uv - 0.5;
    float spark = smoothstep(0.18, 0.0, length(q)) * (0.25 + 0.75 * u.beatPulse);
    float4 ink = samplePalette(pal, fract(u.time * 0.1 + length(q) * 2.0), u.paletteOffset, u);
    float4 mixed = old * 0.96 + ink * spark;
    mixed += 0.04 * samplePalette(pal, in.uv.y + u.paletteOffset, 0.0, u) * u.treble;
    return mixed;
}

fragment float4 fs_ifsPresent(FSIn in [[stage_in]],
                             constant EffectUniforms &u [[buffer(0)]],
                             device uint *acc [[buffer(1)]],
                             constant uint2 &dim [[buffer(2)]],
                             texture2d<float> pal [[texture(0)]]) {
    float2 uv = float2(in.uv.x, 1.0 - in.uv.y);
    uint x = min(uint(uv.x * float(dim.x)), dim.x - 1);
    uint y = min(uint(uv.y * float(dim.y)), dim.y - 1);
    uint v = acc[y * dim.x + x];
    float t = log(1.0 + float(v)) / log(80.0);
    t = clamp(t, 0.0, 1.0);
    return finish(samplePalette(pal, t, u.paletteOffset, u), u);
}

fragment float4 fs_scopeBackground(FSIn in [[stage_in]],
                                  constant EffectUniforms &u [[buffer(0)]],
                                  texture2d<float> pal [[texture(0)]]) {
    float grid = 0.0;
    float2 g = abs(fract(in.uv * 8.0) - 0.5);
    if (min(g.x, g.y) < 0.012) grid = 0.12;
    if (abs(in.uv.y - 0.5) < 0.002) grid = 0.28;
    float4 bg = samplePalette(pal, 0.05 + in.uv.y * 0.08, u.paletteOffset, u) * 0.25;
    return bg + grid * 0.15;
}

struct ScopeIn {
    float4 position [[position]];
    float t;
};

vertex ScopeIn vs_scope(uint vid [[vertex_id]],
                        constant EffectUniforms &u [[buffer(0)]],
                        constant float *wave [[buffer(1)]],
                        constant float &lissajous [[buffer(2)]]) {
    float s = wave[vid];
    float2 p;
    if (lissajous > 0.5) {
        float t = wave[(vid + 64) & 255];
        p = float2(0.5 + 0.4 * s, 0.5 + 0.4 * t);
    } else {
        float x = float(vid) / 255.0;
        p = float2(x, 0.5 + 0.42 * s * (0.5 + 0.5 * u.energy));
    }
    ScopeIn out;
    out.position = float4(p.x * 2.0 - 1.0, p.y * 2.0 - 1.0, 0.0, 1.0);
    out.t = float(vid) / 255.0;
    return out;
}

fragment float4 fs_scopeLine(ScopeIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            texture2d<float> pal [[texture(0)]]) {
    float4 c = samplePalette(pal, in.t + u.paletteOffset, 0.0, u);
    c.a = 0.85;
    return finish(c, u);
}

kernel void cs_fire(texture2d<float, access::read> src [[texture(0)]],
                    texture2d<float, access::write> dst [[texture(1)]],
                    constant EffectUniforms &u [[buffer(0)]],
                    constant float *wave [[buffer(1)]],
                    uint2 gid [[thread_position_in_grid]]) {
    uint w = dst.get_width();
    uint h = dst.get_height();
    if (gid.x >= w || gid.y >= h) return;
    float heat = 0.0;
    if (gid.y >= h - 2) {
        float n = hash21(float2(float(gid.x), floor(u.time * 60.0)));
        int wi = int((float(gid.x) / float(w)) * 255.0);
        float wf = wave[wi] * 0.5 + 0.5;
        heat = n * (0.45 + 0.55 * u.bass) + wf * 0.25 * u.syncAmount;
        if (u.beatPulse > 0.45) heat = max(heat, 0.75 + 0.25 * n);
    } else {
        uint x = gid.x;
        uint y = gid.y;
        float s = src.read(uint2(x, y + 1)).r;
        s += src.read(uint2(min(x + 1, w - 1), y + 1)).r;
        s += src.read(uint2(x > 0 ? x - 1 : 0, y + 1)).r;
        s += src.read(uint2(x, min(y + 2, h - 1))).r;
        heat = s * 0.25 - (0.011 + 0.012 * (1.0 - u.energy));
    }
    dst.write(float4(heat, 0.0, heat, 1.0), gid);
}

kernel void cs_water(texture2d<float, access::read> src [[texture(0)]],
                     texture2d<float, access::write> dst [[texture(1)]],
                     constant EffectUniforms &u [[buffer(0)]],
                     constant float *wave [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    uint w = dst.get_width();
    uint h = dst.get_height();
    if (gid.x >= w || gid.y >= h) return;
    uint x = gid.x;
    uint y = gid.y;
    float2 hv = src.read(gid).rg;
    float left = src.read(uint2(x > 0 ? x - 1 : x + 1, y)).r;
    float right = src.read(uint2(min(x + 1, w - 1), y)).r;
    float up = src.read(uint2(x, y > 0 ? y - 1 : y + 1)).r;
    float down = src.read(uint2(x, min(y + 1, h - 1))).r;
    float neu = (left + right + up + down) * 0.5 - hv.g;
    neu *= 0.992;
    float2 drop = float2(u.param0, u.param1);
    float2 uv = float2(float(x) / float(w), float(y) / float(h));
    float d = length(uv - drop);
    if (u.beatPulse > 0.55 && d < 0.05) {
        neu += (0.05 - d) * 4.0 * u.beatPulse;
    }
    int wi = int(uv.x * 255.0);
    neu += wave[wi] * 0.01 * u.syncAmount * uv.y;
    float display = clamp(neu * 0.5 + 0.5, 0.0, 1.0);
    dst.write(float4(neu, hv.r, display, 1.0), gid);
}

kernel void cs_ifsDecay(device uint *acc [[buffer(0)]],
                        constant uint2 &dim [[buffer(1)]],
                        constant uint &clear [[buffer(2)]],
                        uint id [[thread_position_in_grid]]) {
    uint n = dim.x * dim.y;
    if (id >= n) return;
    if (clear) {
        acc[id] = 0;
    } else {
        acc[id] = acc[id] * 13u / 14u;
    }
}

kernel void cs_ifs(constant EffectUniforms &u [[buffer(0)]],
                   device atomic_uint *acc [[buffer(1)]],
                   constant uint2 &dim [[buffer(2)]],
                   uint id [[thread_position_in_grid]]) {
    float seed = float(id) * 0.137 + u.time * 0.01;
    float2 p = float2(hash11(seed), hash11(seed + 1.7)) * 2.0 - 1.0;
    for (int i = 0; i < 28; i++) {
        float r = hash11(seed + float(i) * 7.13 + p.x * 3.1);
        float w0 = 0.28 + 0.1 * u.bass;
        float w1 = 0.25 + 0.1 * u.mid;
        float w2 = 0.24 + 0.08 * u.treble;
        if (r < w0) {
            p = p * 0.5 + float2(-0.5, -0.4);
        } else if (r < w0 + w1) {
            float d = dot(p, p) + 0.002;
            p = p / d * 0.35;
        } else if (r < w0 + w1 + w2) {
            float a = 0.8 + u.energy;
            p = float2(p.x * sin(p.y * a), p.y * cos(p.x * a));
        } else {
            float d = length(p) + 1e-4;
            p = float2((p.x - p.y) * (p.x + p.y), 2.0 * p.x * p.y) / d;
        }
        p = rot(p, u.time * 0.05);
        float2 uv = p * 0.28 + 0.5;
        if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x < 1.0 && uv.y < 1.0) {
            uint x = uint(uv.x * float(dim.x));
            uint y = uint(uv.y * float(dim.y));
            atomic_fetch_add_explicit(&acc[y * dim.x + x], 1u, memory_order_relaxed);
        }
    }
}
