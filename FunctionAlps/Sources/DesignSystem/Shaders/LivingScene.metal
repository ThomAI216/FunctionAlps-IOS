#include <metal_stdlib>
#include <SwiftUI/SwiftUI.h>
using namespace metal;

// A living scene's drawing (the web player's fragment shader, `player.js`, ported): the camera over the composed picture, the places that
// squeeze (bent, their reds deepened), colour kept on what the story looks at, the rest faded to the paper, and soft edges.
// Every length is in the view's points; the drawing's units are `size`. Used with `.colorEffect` on a plain rectangle (`LivingCanvas`).

constant half3 kLivingScenePaper = half3(0.9961, 0.9961, 0.9922);

// 1 inside the lit rectangles (four floats each: centre, half sides), 0 outside, soft between; 1 when there is none.
static float livingSceneLit(device const float *rects, float count, float2 w) {
    int n = int(count);
    if (n == 0) { return 1.0; }
    float most = 0.0;
    for (int i = 0; i < n; i++) {
        float4 q = float4(rects[i * 4], rects[i * 4 + 1], rects[i * 4 + 2], rects[i * 4 + 3]);
        float r = min(min(q.z, q.w), 14.0);
        float2 d = max(abs(w - q.xy) - q.zw + r, float2(0.0));
        most = max(most, smoothstep(0.0, 1.0, (r + 5.0 - length(d)) / 7.0));
    }
    return most;
}

// `blobs`: seven floats each (x, y, rx, ry, amplitude, lean, glow). `fade`: top edge, bottom edge, left edge.
[[ stitchable ]] half4 livingScene(float2 position, half4 color,
                                   float2 size, float2 cam, float2 org, float zoom, float dpr, float mixed, float3 fade,
                                   device const float *blobs, int blobFloats, float blobCount,
                                   device const float *from, int fromFloats, float fromCount,
                                   device const float *to, int toFloats, float toCount,
                                   texture2d<half> img) {
    constexpr sampler linearly(address::clamp_to_edge, filter::linear);
    float2 w = cam + (position - org) / zoom;
    float2 d = float2(0.0);
    float g = 0.0;
    int nb = int(blobCount);
    for (int i = 0; i < nb; i++) {
        device const float *b = blobs + i * 7;
        float2 a = w - float2(b[0], b[1]);
        float c = cos(b[5]), n = sin(b[5]);
        float2 u = float2(a.x * c + a.y * n, -a.x * n + a.y * c);
        float2 q = u / float2(b[2], b[3]);
        float e = exp(-dot(q, q) * 0.5) * b[4];
        float2 v = float2(-u.x * e, u.y * e * 0.45);
        d += float2(v.x * c - v.y * n, v.x * n + v.y * c);
        g += exp(-dot(q, q) * 0.8) * b[4] * b[6];
    }
    float2 t = (w + d) / size;
    half3 col = kLivingScenePaper;
    if (t.x > 0.0 && t.x < 1.0 && t.y > 0.0 && t.y < 1.0) {
        // Seen small, four samples inside each pixel keep the fine lines from shimmering.
        float texels = float(img.get_width()) / size.x / (zoom * dpr);
        if (texels > 1.3) {
            float2 o = 0.25 / (zoom * dpr) / size;
            col = (img.sample(linearly, t + float2(-o.x, -o.y)).rgb + img.sample(linearly, t + float2(o.x, -o.y)).rgb
                 + img.sample(linearly, t + float2(-o.x, o.y)).rgb + img.sample(linearly, t + float2(o.x, o.y)).rgb) * 0.25h;
        } else {
            col = img.sample(linearly, t).rgb;
        }
    }
    float red = clamp((float(col.r) - float(col.g) - 0.1) * 4.2, 0.0, 1.0) * clamp(g, 0.0, 1.0);
    col *= half3(1.0 - red * float3(0.02, 0.38, 0.42));
    float m = mix(livingSceneLit(from, fromCount, w), livingSceneLit(to, toCount, w), mixed);
    m = mix(0.07, 1.0, m);
    m *= smoothstep(fade.x, fade.x + 50.0, position.y) * (1.0 - smoothstep(fade.y - 60.0, fade.y, position.y))
       * smoothstep(fade.z, fade.z + 70.0, position.x);
    return half4(mix(kLivingScenePaper, col, half(m)), 1.0h);
}
