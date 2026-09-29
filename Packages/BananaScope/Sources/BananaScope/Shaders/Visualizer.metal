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
    // Kick punches luminance; hats add a short sparkle — both decay on the CPU envelope.
    float kick = u.beatPulse;
    float hat = u.pad1;
    float lift = 0.82 + 0.42 * u.energy + 0.38 * kick + 0.12 * hat;
    color.rgb *= lift;
    color.rgb += kick * (0.16 + 0.28 * u.bass) + hat * float3(0.14, 0.12, 0.2);
    return color;
}

static inline float bandAt(constant EffectUniforms &u, int i) {
    return u.bands[clamp(i, 0, 15)];
}

static inline float spec(constant EffectUniforms &u, float t) {
    float x = clamp(t, 0.0, 0.999) * 15.0;
    int i = int(x);
    float f = fract(x);
    return mix(u.bands[i], u.bands[min(i + 1, 15)], f);
}

static inline float waveAt(constant float *wave, float x) {
    float t = clamp(x, 0.0, 0.999) * 255.0;
    int i = int(t);
    float f = fract(t);
    return mix(wave[i], wave[min(i + 1, 255)], f);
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
                          constant float *wave [[buffer(1)]],
                          texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    float t = u.time;
    float w = waveAt(wave, p.x);
    float2 q = p - 0.5;
    q.y += w * (0.06 + 0.14 * u.bass + 0.08 * u.beatPulse);
    q += 0.05 * u.beatPulse * float2(sin(t * 9.0), cos(t * 7.3));
    float v = 0.0;
    v += sin(p.x * (5.0 + 10.0 * spec(u, p.y)) + t * (0.7 + u.mid * 1.8));
    v += sin((p.y + w * 0.15) * (4.0 + 9.0 * u.treble) + t * (0.8 + u.bass));
    v += sin((p.x + p.y) * (3.2 + 8.0 * u.bass) + t * 0.7);
    v += sin(length(q) * (6.0 + 18.0 * u.energy + 8.0 * u.beatPulse) - t * (1.0 + u.bass * 2.8));
    v += sin(p.x * (2.0 + 7.0 * spec(u, 0.8)) + p.y * (5.0 + 9.0 * u.mid) + t * 0.5);
    v *= 0.14 + 0.32 * u.bass + 0.16 * u.beatPulse;
    float idx = v * 0.5 + 0.5;
    idx += spec(u, p.x) * 0.24 + u.beatPulse * 0.12 + abs(w) * 0.08;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_tunnel(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         constant float *wave [[buffer(1)]],
                         texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    p *= 1.0 - 0.16 * u.beatPulse;
    float r = length(p) + 1e-4;
    float a = atan2(p.y, p.x);
    float w = waveAt(wave, fract(a / 6.2831853 + 0.5));
    a += (0.4 * u.mid + 0.55 * u.beatPulse) * sin(r * (4.0 + 12.0 * u.treble) + u.time);
    a += w * (0.25 + 0.45 * u.bass);
    float z = 1.0 / r + u.time * (0.55 + u.energy * 2.8 + u.bass * 1.6 + u.beatPulse * 2.0);
    float rings = 0.07 + 0.32 * spec(u, fract(a * 0.15915494 + 0.5));
    float idx = fract(z * rings) + fract(a / 3.14159265 + u.time * (0.03 + 0.28 * u.treble));
    idx += 0.38 * u.bass * sin(a * (4.0 + 12.0 * u.bass) + u.time * (0.8 + u.energy * 2.0));
    idx += u.pad1 * 0.18 * sin(z * 3.0);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_julia(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        constant float *wave [[buffer(1)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv * 2.0 - 1.0;
    p.x *= u.resX / max(u.resY, 1.0);
    p *= 1.55 - 0.6 * u.bass - 0.28 * u.beatPulse - 0.2 * u.energy;
    float w = waveAt(wave, in.uv.x);
    float2 c = float2(
        -0.42 + 0.5 * sin(u.time * (0.18 + 0.4 * u.mid)),
        0.58 * cos(u.time * (0.16 + 0.35 * u.treble))
    );
    c += float2(u.bass - 0.35, u.mid - 0.3) * 0.48;
    c += u.beatPulse * float2(0.1, -0.07);
    c.x += w * 0.12 * u.bass;
    float2 z = p;
    float i = 0.0;
    const int maxI = 48;
    for (int n = 0; n < maxI; n++) {
        z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        if (dot(z, z) > 12.0) break;
        i += 1.0;
    }
    float idx = pow(i / float(maxI), 0.5 + 0.3 * (1.0 - u.treble));
    idx += u.beatPulse * 0.14 + spec(u, idx) * 0.2 + abs(w) * 0.06;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_mandel(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         constant float *wave [[buffer(1)]],
                         texture2d<float> pal [[texture(0)]]) {
    float2 target = float2(-0.743643887037151, 0.131825904205330);
    float zoom = exp(fmod(u.time * (0.045 + 0.18 * u.energy + 0.1 * u.bass), 11.0));
    float2 p = in.uv * 2.0 - 1.0;
    p.x *= u.resX / max(u.resY, 1.0);
    float w = waveAt(wave, in.uv.y);
    float2 drift = float2(sin(u.time * 0.17), cos(u.time * 0.13)) * (0.0015 + 0.008 * u.beatPulse);
    drift += float2(u.bass - 0.4, u.treble - 0.3) * 0.004;
    drift.y += w * 0.002 * u.mid;
    float2 c = target + drift + p * (2.4 / zoom);
    float2 z = 0.0;
    float i = 0.0;
    const int maxI = 56;
    for (int n = 0; n < maxI; n++) {
        z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        if (dot(z, z) > 16.0) break;
        i += 1.0;
    }
    float idx = pow(i / float(maxI), 0.55 + 0.35 * u.mid);
    idx += spec(u, in.uv.x) * 0.2 * (1.0 - idx) + u.beatPulse * 0.12;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_rotozoom(FSIn in [[stage_in]],
                           constant EffectUniforms &u [[buffer(0)]],
                           constant float *wave [[buffer(1)]],
                           texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    float w = waveAt(wave, in.uv.x);
    float ang = u.time * (0.2 + 0.9 * u.energy + 0.85 * u.beatPulse) + u.mid * 0.7 + w * 0.35 * u.bass;
    p = rot(p, ang);
    float scale = 1.2 + u.bass * 3.6 + 0.7 * sin(u.time * (0.18 + u.treble)) + u.beatPulse * 0.9;
    p *= scale;
    p += float2(u.time * (0.06 + 0.3 * u.energy), u.time * (0.03 + 0.16 * u.mid));
    p.y += (spec(u, in.uv.x) - 0.35) * 0.45;
    uint x = uint(abs(p.x) * (48.0 + 40.0 * u.treble));
    uint y = uint(abs(p.y) * (48.0 + 40.0 * u.mid));
    float idx = fract(float(x ^ y) / 256.0 + spec(u, fract(abs(p.x) * 0.03)) * 0.5 + u.beatPulse * 0.2);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_metaballs(FSIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            constant float *wave [[buffer(1)]],
                            texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    p.y += waveAt(wave, p.x) * (0.03 + 0.08 * u.bass);
    float field = 0.0;
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float b = bandAt(u, i);
        float b2 = bandAt(u, i + 8);
        float2 c = float2(
            0.5 + (0.1 + 0.36 * b) * sin(u.time * (0.3 + fi * 0.11 + b * 0.5) + fi),
            0.5 + (0.08 + 0.34 * b2) * cos(u.time * (0.26 + fi * 0.09) + fi * 1.7)
        );
        if (i < 2) {
            c += u.beatPulse * 0.09 * float2(sin(fi + u.time * 2.0), cos(fi));
        }
        float rad = 0.016 + 0.085 * b + 0.03 * u.energy + (i < 3 ? 0.045 * u.beatPulse : 0.0);
        float2 d = p - c;
        field += rad / (dot(d, d) + 0.00055);
    }
    float edge = 0.4 + 0.4 * (1.0 - u.bass);
    float idx = smoothstep(edge, edge + 1.35 + u.treble * 1.2, field);
    idx = fract(idx * (0.85 + 0.3 * u.mid) + spec(u, p.x) * 0.22);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_starfield(FSIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            texture2d<float> pal [[texture(0)]]) {
    float2 uv = in.uv * 2.0 - 1.0;
    uv.x *= u.resX / max(u.resY, 1.0);
    float speed = 0.18 + u.energy * 2.2 + u.bass * 1.3 + u.beatPulse * 1.8;
    float acc = 0.0;
    for (int layer = 0; layer < 3; layer++) {
        float lf = 1.0 + float(layer) * 0.7;
        for (int i = 0; i < 8; i++) {
            float id = float(i + layer * 17);
            float z = fract(hash11(id * 3.1) + u.time * speed * (0.1 + 0.14 * lf));
            float2 pos = (float2(hash11(id), hash11(id + 4.2)) * 2.0 - 1.0) * (0.95 + 0.55 * u.mid);
            float2 q = pos / max(z, 0.03);
            float d = length(uv - q);
            float band = bandAt(u, (i + layer * 3) % 16);
            float streak = (0.0014 + 0.008 * u.bass + 0.006 * band) * (1.0 + u.beatPulse * 1.4) / z;
            acc += smoothstep(streak, 0.0, d) * (1.0 - z) * (0.3 + 1.15 * band + 0.45 * u.pad1);
        }
    }
    float idx = clamp(acc, 0.0, 1.0);
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_voxel(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        constant float *wave [[buffer(1)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 uv = in.uv;
    float camH = 0.34 + 0.32 * u.bass + 0.08 * sin(u.time * 0.4) + 0.14 * u.beatPulse;
    float2 ro = float2(u.time * (0.18 + u.energy * 0.95 + u.beatPulse * 0.4), u.mid * 0.55);
    float y = (0.72 - uv.y);
    float idx = 0.05 + uv.y * (0.08 + 0.1 * u.treble);
    const int steps = 48;
    for (int i = 0; i < steps; i++) {
        float z = 0.55 + float(i) * (0.32 + 0.1 * u.energy);
        float2 p = ro + float2((uv.x - 0.5) * z * (1.2 + 0.4 * u.mid), z);
        float n = sin(p.x * (0.4 + 0.8 * u.mid)) * (0.16 + 0.32 * u.bass);
        n += sin(p.x * 1.3 + p.y * (0.25 + 0.7 * u.treble)) * 0.16;
        n += spec(u, fract(p.x * 0.04)) * 0.36;
        n += waveAt(wave, fract(p.x * 0.02)) * 0.12 * u.bass;
        n += hash21(floor(p * 0.4)) * (0.04 + 0.12 * u.pad1);
        float h = 0.16 + n;
        float sy = (camH - h) / z * 1.8;
        if (y > sy) {
            idx = h * 0.7 + z * 0.012;
            idx += 0.18 * spec(u, uv.x) + 0.08 * u.beatPulse;
            break;
        }
    }
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_copper(FSIn in [[stage_in]],
                         constant EffectUniforms &u [[buffer(0)]],
                         constant float *wave [[buffer(1)]],
                         texture2d<float> pal [[texture(0)]]) {
    float y = in.uv.y;
    float field = 0.08 + 0.16 * u.energy;
    field += 0.12 * sin(y * (8.0 + 22.0 * u.treble) + u.time * (1.0 + u.mid * 2.4));
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float b = bandAt(u, i * 2);
        float by = 0.06 + b * 0.9;
        by += waveAt(wave, fi / 8.0) * (0.03 + 0.06 * u.bass);
        by += 0.05 * sin(u.time * (0.7 + fi * 0.17) + fi) * (1.0 - u.syncAmount);
        float h = 0.01 + 0.11 * b + 0.03 * u.beatPulse + 0.025 * bandAt(u, i * 2 + 1);
        float d = abs(y - by);
        float bar = 1.0 - smoothstep(0.0, h, d);
        field = max(field, bar * (0.4 + 0.7 * b));
    }
    field += u.pad1 * 0.22 * smoothstep(0.5, 0.0, abs(y - (0.2 + 0.6 * u.treble)));
    return finish(samplePalette(pal, field, u.paletteOffset + u.bass * 0.2, u), u);
}

fragment float4 fs_moire(FSIn in [[stage_in]],
                        constant EffectUniforms &u [[buffer(0)]],
                        constant float *wave [[buffer(1)]],
                        texture2d<float> pal [[texture(0)]]) {
    float2 p = in.uv;
    p += 0.04 * waveAt(wave, p.x) * float2(u.bass, u.mid);
    float2 c1 = float2(
        0.5 + (0.05 + 0.34 * u.bass) * sin(u.time * (0.28 + u.mid)),
        0.5 + (0.04 + 0.3 * u.mid) * cos(u.time * 0.33)
    );
    float2 c2 = float2(
        0.5 + (0.04 + 0.32 * u.treble) * cos(u.time * (0.2 + u.bass * 0.5)),
        0.5 + (0.05 + 0.32 * spec(u, 0.65)) * sin(u.time * 0.45 + u.beatPulse)
    );
    c1 += u.beatPulse * 0.07 * float2(1.0, -0.6);
    float k = 28.0 + 90.0 * u.energy + 55.0 * u.treble + 40.0 * u.beatPulse;
    float v = sin(length(p - c1) * k) * sin(length(p - c2) * (k * (0.78 + 0.28 * u.mid)));
    float idx = v * 0.5 + 0.5;
    idx += spec(u, p.x) * 0.2 + u.pad1 * 0.08;
    return finish(samplePalette(pal, idx, u.paletteOffset, u), u);
}

fragment float4 fs_twister(FSIn in [[stage_in]],
                          constant EffectUniforms &u [[buffer(0)]],
                          constant float *wave [[buffer(1)]],
                          texture2d<float> pal [[texture(0)]]) {
    float y = in.uv.y;
    float twist = 2.4 + 10.0 * u.mid + 6.0 * spec(u, y);
    float ang = u.time * (0.45 + 1.7 * u.energy + 0.9 * u.beatPulse) + y * twist;
    ang += waveAt(wave, y) * (0.4 + u.bass);
    float c = cos(ang);
    float s = sin(ang);
    float w = (abs(c) + abs(s)) * (0.04 + 0.2 * u.bass + 0.12 * u.beatPulse + 0.1 * spec(u, y));
    float cx = 0.5 + (0.06 + 0.32 * u.mid) * sin(u.time * (0.45 + u.bass) + y * (1.2 + 4.0 * u.treble));
    float x = in.uv.x - cx;
    float idx = 0.02;
    if (abs(x) < w) {
        float uface = (x / max(w, 1e-4)) * 0.5 + 0.5;
        float shade = 0.28 + 0.72 * pow(1.0 - abs(x) / w, 0.55);
        idx = fract(uface * (0.25 + 0.4 * u.treble) + y * (1.0 + u.bass) + u.paletteOffset) * shade + shade * 0.25;
        idx += spec(u, y) * 0.15;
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
    float scale = 0.45 + 0.6 * u.bass + 0.22 * u.energy + 0.42 * u.beatPulse;
    float spin = 0.28 + u.energy * 1.2 + u.mid * 0.7;
    for (int i = 0; i < 48; i++) {
        float3 p = ro + rd * tHit;
        p = float3(rot(p.xz, u.time * spin), p.y).xzy;
        p.xz = rot(p.xz, u.time * (0.25 + 0.9 * u.treble) + u.pad1);
        p.xy = rot(p.xy, u.time * (0.1 + 0.55 * u.beatPulse));
        float d = sdOctahedron(p, scale);
        acc += (0.02 + 0.045 * u.treble + 0.035 * u.pad1) / (abs(d) + 0.012 + 0.025 * (1.0 - u.bass));
        tHit += max(abs(d) * (0.85 + 0.3 * (1.0 - u.energy)), 0.015);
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
                          constant float *wave [[buffer(1)]],
                          texture2d<float> prev [[texture(0)]],
                          texture2d<float> pal [[texture(1)]]) {
    float2 p = in.uv - 0.5;
    p.x *= u.resX / max(u.resY, 1.0);
    float a = atan2(p.y, p.x);
    float r = length(p);
    float slices = 4.0 + floor(u.bass * 8.0 + u.beatPulse * 3.0 + u.mid * 2.0);
    float tau = 6.2831853 / max(slices, 3.0);
    a = abs(fmod(a, tau) - tau * 0.5);
    a += waveAt(wave, r) * 0.35 * u.treble;
    float2 q = float2(cos(a), sin(a)) * r;
    q = rot(q, u.time * (0.06 + 0.28 * u.mid + 0.22 * u.beatPulse));
    q *= 0.9 + 0.08 * u.energy - 0.08 * u.beatPulse - 0.06 * u.bass;
    float2 sampleUV = q + 0.5;
    sampleUV.y = 1.0 - sampleUV.y;
    float4 old = prev.sample(fbSampler, sampleUV);
    float plasma = 0.5 + 0.5 * sin(r * (10.0 + 22.0 * u.treble) - u.time * (1.1 + u.energy * 2.2) + a * (3.0 + 8.0 * u.mid));
    float4 ink = samplePalette(pal, plasma + spec(u, r) * 0.4 + u.bass * 0.18, u.paletteOffset, u);
    float inject = 0.03 + 0.14 * u.energy + 0.4 * u.beatPulse + 0.18 * u.pad1;
    return mix(old * (0.93 - 0.05 * u.bass), ink, inject);
}

fragment float4 fs_feedback(FSIn in [[stage_in]],
                           constant EffectUniforms &u [[buffer(0)]],
                           constant float *wave [[buffer(1)]],
                           texture2d<float> prev [[texture(0)]],
                           texture2d<float> pal [[texture(1)]]) {
    float2 p = in.uv - 0.5;
    p *= 0.92 + 0.06 * (1.0 - u.bass) - 0.05 * u.beatPulse + 0.025 * u.energy;
    p = rot(p, 0.01 + 0.12 * u.mid + 0.18 * u.beatPulse + 0.06 * u.treble);
    p += 0.012 * u.pad1 * float2(sin(u.time * 7.0), cos(u.time * 5.5));
    p.x += waveAt(wave, in.uv.y) * 0.02 * u.bass;
    float2 sampleUV = p + 0.5;
    sampleUV.y = 1.0 - sampleUV.y;
    float4 old = prev.sample(fbSampler, sampleUV);
    float2 q = in.uv - 0.5;
    float spark = smoothstep(0.24, 0.0, length(q)) * (0.12 + 0.5 * u.bass + 0.85 * u.beatPulse);
    float ringR = 0.08 + 0.34 * u.treble + 0.08 * u.beatPulse;
    float ring = smoothstep(0.025, 0.0, abs(length(q) - ringR)) * (0.15 + 0.9 * max(u.pad1, u.mid * 0.4));
    float4 ink = samplePalette(pal, fract(u.time * (0.06 + u.energy * 0.25) + length(q) * (1.0 + 2.0 * u.mid) + spec(u, in.uv.x)), u.paletteOffset, u);
    float4 mixed = old * (0.93 - 0.04 * u.energy) + ink * (spark + ring);
    mixed += (0.025 + 0.12 * u.treble) * samplePalette(pal, in.uv.y * (1.0 + u.bass) + u.paletteOffset, 0.0, u);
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
    float t = log(1.0 + float(v) * (1.0 + u.energy + u.beatPulse)) / log(36.0 + 48.0 * (1.0 - u.bass));
    t = clamp(t, 0.0, 1.0);
    t += spec(u, uv.x) * 0.08 * t;
    return finish(samplePalette(pal, t, u.paletteOffset, u), u);
}

fragment float4 fs_scopeBackground(FSIn in [[stage_in]],
                                  constant EffectUniforms &u [[buffer(0)]],
                                  texture2d<float> pal [[texture(0)]]) {
    float grid = 0.0;
    float cells = 6.0 + 8.0 * u.energy;
    float2 g = abs(fract(in.uv * cells) - 0.5);
    if (min(g.x, g.y) < 0.012) grid = 0.07 + 0.14 * u.mid;
    if (abs(in.uv.y - (0.62)) < 0.002) grid = 0.2 + 0.25 * u.beatPulse;
    float4 bg = samplePalette(pal, 0.03 + in.uv.y * (0.05 + 0.14 * u.bass), u.paletteOffset, u) * (0.16 + 0.28 * u.energy);
    return bg + float4(grid) * (0.1 + 0.18 * u.treble);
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
        float ampX = 0.16 + 0.42 * u.bass + 0.14 * u.beatPulse;
        float ampY = 0.16 + 0.42 * u.treble + 0.12 * u.energy;
        p = float2(0.5 + ampX * s, 0.5 + ampY * t);
    } else {
        float x = float(vid) / 255.0;
        float amp = 0.16 + 0.58 * u.energy + 0.28 * u.bass + 0.16 * u.beatPulse;
        p = float2(x, 0.62 + amp * s);
    }
    ScopeIn out;
    out.position = float4(p.x * 2.0 - 1.0, p.y * 2.0 - 1.0, 0.0, 1.0);
    out.t = float(vid) / 255.0;
    return out;
}

fragment float4 fs_scopeLine(ScopeIn in [[stage_in]],
                            constant EffectUniforms &u [[buffer(0)]],
                            texture2d<float> pal [[texture(0)]]) {
    float4 c = samplePalette(pal, in.t + u.paletteOffset + u.mid * 0.25, u.beatPulse * 0.2, u);
    c.a = 0.55 + 0.45 * u.energy;
    c.rgb *= 1.05 + 0.7 * u.beatPulse + 0.35 * u.treble;
    return c;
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
        float col = spec(u, float(gid.x) / float(w));
        float n = hash21(float2(float(gid.x), floor(u.time * 60.0)));
        int wi = int((float(gid.x) / float(w)) * 255.0);
        float wf = abs(wave[wi]);
        heat = n * (0.15 + 1.05 * col) + wf * (0.45 + 0.55 * u.bass);
        heat += u.beatPulse * (0.25 + 0.7 * col);
        if (u.pad1 > 0.2) heat = max(heat, (0.35 + 0.6 * col) * u.pad1);
    } else {
        uint x = gid.x;
        uint y = gid.y;
        float s = src.read(uint2(x, y + 1)).r;
        s += src.read(uint2(min(x + 1, w - 1), y + 1)).r;
        s += src.read(uint2(x > 0 ? x - 1 : 0, y + 1)).r;
        s += src.read(uint2(x, min(y + 2, h - 1))).r;
        float rise = spec(u, float(x) / float(w));
        heat = s * (0.22 + 0.05 * u.energy + 0.03 * rise) - (0.017 - 0.011 * u.bass - 0.005 * u.beatPulse);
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
    neu *= 0.988 + 0.006 * u.energy;
    float2 drop = float2(u.param0, u.param1);
    float2 uv = float2(float(x) / float(w), float(y) / float(h));
    float d = length(uv - drop);
    float radius = 0.03 + 0.05 * u.bass + 0.035 * u.beatPulse;
    if (u.beatPulse > 0.35 && d < radius) {
        neu += (radius - d) * (7.0 + 10.0 * u.bass) * u.beatPulse;
    }
    int wi = int(uv.x * 255.0);
    neu += wave[wi] * (0.03 + 0.11 * u.bass + 0.05 * u.energy) * (0.25 + 0.75 * uv.y);
    neu += sin(uv.x * (5.0 + 30.0 * spec(u, uv.x)) + u.time * (2.5 + u.mid * 5.0)) * (0.006 + 0.035 * u.mid);
    if (u.pad1 > 0.15) {
        float2 hat = float2(fract(0.2 + u.treble * 0.7 + u.param0 * 0.3), 0.25 + 0.5 * u.treble);
        float hd = length(uv - hat);
        if (hd < 0.045) neu += (0.045 - hd) * 6.0 * u.pad1;
    }
    float display = clamp(neu * 0.5 + 0.5, 0.0, 1.0);
    dst.write(float4(neu, hv.r, display, 1.0), gid);
}

kernel void cs_ifsDecay(device uint *acc [[buffer(0)]],
                        constant uint2 &dim [[buffer(1)]],
                        constant uint &clear [[buffer(2)]],
                        constant uint &keep [[buffer(3)]],
                        uint id [[thread_position_in_grid]]) {
    uint n = dim.x * dim.y;
    if (id >= n) return;
    if (clear) {
        acc[id] = 0;
    } else {
        uint k = clamp(keep, 11u, 15u);
        acc[id] = acc[id] * k / 16u;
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
        float w0 = 0.1 + 0.45 * u.bass;
        float w1 = 0.08 + 0.4 * u.mid;
        float w2 = 0.08 + 0.35 * u.treble;
        if (r < w0) {
            p = p * (0.35 + 0.3 * u.bass) + float2(-0.45 - 0.2 * u.beatPulse, -0.35);
        } else if (r < w0 + w1) {
            float d = dot(p, p) + 0.0015;
            p = p / d * (0.22 + 0.28 * u.mid + 0.1 * u.beatPulse);
        } else if (r < w0 + w1 + w2) {
            float a = 0.35 + u.energy * 1.8 + u.beatPulse * 0.9;
            p = float2(p.x * sin(p.y * a), p.y * cos(p.x * a));
        } else {
            float d = length(p) + 1e-4;
            p = float2((p.x - p.y) * (p.x + p.y), 2.0 * p.x * p.y) / d;
            p *= 0.85 + 0.4 * u.treble;
        }
        p = rot(p, u.time * (0.02 + 0.25 * u.energy) + u.beatPulse * 0.6 + u.pad1 * 0.4);
        float2 uv = p * (0.16 + 0.18 * u.bass + 0.08 * u.beatPulse) + 0.5;
        if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x < 1.0 && uv.y < 1.0) {
            uint x = uint(uv.x * float(dim.x));
            uint y = uint(uv.y * float(dim.y));
            atomic_fetch_add_explicit(&acc[y * dim.x + x], 1u, memory_order_relaxed);
        }
    }
}
