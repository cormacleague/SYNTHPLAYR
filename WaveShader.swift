/// Compiled at runtime, so `swiftc` remains the only build step.
let waveShader = """
#include <metal_stdlib>
using namespace metal;

constant int trackCount = 16;
constant int ripplesPerTrack = 4;
constant int ribbonsPerTrack = 3;

struct Uniforms {
    float4 globals; // phase, aspect
    float4 base;
    float4 colors[trackCount];
    float4 params[trackCount]; // energy, pitch, presence
    float4 ripples[trackCount * ripplesPerTrack]; // origin x, age, strength
};

struct Varyings {
    float4 position [[position]];
    float2 uv;
};

vertex Varyings wave_vertex(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    return { float4(corner * float2(2, -2) + float2(-1, 1), 0, 1), corner };
}

fragment float4 wave_fragment(Varyings in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float2 uv = in.uv;
    float t = u.globals.x;
    float aspect = u.globals.y;
    float3 color = u.base.rgb;

    // Broad atmosphere that takes on the color of whichever tracks are sounding.
    float3 atmosphere = float3(0);
    for (int i = 0; i < trackCount; ++i) {
        atmosphere += u.colors[i].rgb * (0.16 * u.params[i].z + 0.22 * u.params[i].x);
    }
    float2 p = (uv - float2(0.72, 0.4)) * float2(aspect, 1);
    color += atmosphere * exp(-dot(p, p) * 2.4) * 0.3;

    for (int track = 0; track < trackCount; ++track) {
        if (u.params[track].w == 0) continue;
        float3 tint = u.colors[track].rgb;
        float energy = u.params[track].x;
        float pitch = u.params[track].y;
        float presence = u.params[track].z;

        // Each recent note sends a packet of ripples outward along this track's ribbons.
        float displacement = 0;
        float flash = 0;
        for (int i = 0; i < ripplesPerTrack; ++i) {
            float4 ripple = u.ripples[track * ripplesPerTrack + i];
            if (ripple.z <= 0) continue;
            float distance = abs(uv.x - ripple.x) * aspect;
            float front = distance - ripple.y * 0.6;
            float packet = exp(-front * front / 0.014) * exp(-ripple.y * 2.8);
            displacement += 0.05 * packet * sin(distance * 34 - ripple.y * 13);
            flash += packet;
        }

        float gain = (0.65 + 0.35 * presence) * (0.75 + 0.7 * energy + 1.1 * saturate(flash));
        float3 hot = mix(tint, float3(1), saturate(flash) * 0.35);
        for (int ribbon = 0; ribbon < ribbonsPerTrack; ++ribbon) {
            float k = float(track * ribbonsPerTrack + ribbon);
            float center = 0.63 - uv.x * 0.46
                         + 0.16 * sin(uv.x * 5.2 + t + k * 0.22)
                         + 0.045 * sin(uv.x * 9.0 - t + k * 0.5)
                         + (float(track % 3) - 1) * 0.17
                         + float(ribbon) * 0.028
                         - (pitch - 0.5) * 0.09
                         + displacement * (1 + float(ribbon) * 0.25);
            float d = uv.y - center;
            float halo = exp(-d * d / (0.009 * (1 + 1.5 * energy))) * 0.035;
            float body = exp(-abs(d) / (0.009 + float(ribbon) * 0.002 + 0.004 * energy)) * 0.22;
            float core = exp(-abs(d) / 0.0014) * 0.16;
            color += hot * (halo + body + core) * gain;
        }
    }

    // Soft limit, so stacked ribbons keep their hue and the labels above them stay readable.
    float limit = 0.62;
    color = limit * (1 - exp(-color / limit));

    // Static, faint dithering reduces banding without flickering noise.
    float noise = fract(sin(dot(in.position.xy, float2(12.9898, 78.233))) * 43758.5453);
    return float4(color + (noise - 0.5) / 255.0, 1);
}
"""
