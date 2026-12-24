#include <metal_stdlib>
#include <SwiftUI/SwiftUI.h>
using namespace metal;

// The ground of the living pages (owner, 2026-12-23, approved boards BlueLightA, FullHomeClearDawn, CalmDusk, CalmNight, OwnTrends,
// OwnLibrary, OwnFood), ported from the WebGL mockup: `livingHome` is its Home branch, `livingSection` the branch of a section's own
// colour, `livingMelt` the foot of Home's mountain. All of it is written for a page 390 points wide: `unit` turns a view's point into
// one of those, `scroll` says how far down the page the screen stands, `page` how long the page is. The clouds are only worked out
// near the mountain, and only at the hours that have them.

static float groundHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float groundNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = groundHash(i), b = groundHash(i + float2(1.0, 0.0));
    float c = groundHash(i + float2(0.0, 1.0)), d = groundHash(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static float2 groundTurn(float2 p) {
    return float2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 2.03 + 17.0;
}

/// Three octaves, 0 to 1.
static float groundSoft(float2 p) {
    float v = 0.5 * groundNoise(p);
    p = groundTurn(p);
    v += 0.25 * groundNoise(p);
    p = groundTurn(p);
    v += 0.125 * groundNoise(p);
    return v / 0.875;
}

/// Four octaves: what is finer does not show at the size this is drawn.
static float groundRough(float2 p) {
    float v = 0.0, a = 0.525;
    for (int i = 0; i < 4; i++) {
        v += a * groundNoise(p);
        p = groundTurn(p);
        a *= 0.5;
    }
    return v;
}

static float groundCloud(float2 p, float t) {
    float2 w = float2(groundSoft(p * 0.9 + t * 0.012), groundSoft(p * 0.9 + float2(5.2, 1.3) - t * 0.009));
    float a = groundRough(p + 1.5 * (w - 0.5) + float2(t * 0.016, 0.0));
    float b = 1.0 - abs(2.0 * groundRough(p * 1.7 + w + 9.0) - 1.0);
    return a * 0.72 + b * 0.34;
}

/// A soft patch: 1 in its middle, gone at about twice `r`.
static float groundSpot(float2 d, float2 r) {
    float2 q = d / r;
    return exp(-dot(q, q));
}

/// As fine as paper; it also keeps the dark slopes from showing steps.
static float groundGrain(float2 px) {
    return (groundHash(px * 1.7 + 0.5) - 0.5) * 0.02;
}

/// How much of the foot's colour lies in the ground here: none until `foot.z` above the foot of the screen, then slowly more, all of it
/// at the very edge, where the bottom bar stands. `foot`: this view's upper edge on the screen, the screen's foot, that reach, and 1 or
/// 0 for whether it deepens at all; in the view's own points. The curve is `LivingFoot.share`, held to its contrast by a test.
static float groundFoot(float y, float4 foot) {
    float down = clamp(1.0 - (foot.y - foot.x - y) / foot.z, 0.0, 1.0);
    return foot.w * pow(down, 2.7);
}

/// Home, by its hour. `melt`: where the mountain begins and ends to dissolve. `amount`: light patches, veils, clouds, night (0 to 1).
[[ stitchable ]] half4 livingHome(float2 position, half4 color, float unit, float scroll, float page, float time, float2 melt, float4 amount,
                                  float4 foot, float3 ground,
                                  float3 deep, float3 middle, float3 low, float3 light, float3 corner, float3 veil, float3 shade) {
    float2 px = float2(position.x * unit, (position.y + scroll) * unit);
    float2 p = px / 390.0;
    float y = px.y, end = max(page * unit, melt.x + 400.0), start = melt.x;
    float sunk = groundFoot(position.y, foot), calm = 1.0 - 0.9 * sqrt(sunk);

    // A slope down the page, one light at its head and one at its end, and one corner of another colour.
    float along = clamp((y - start) / (end - start) + (p.x - 0.5) * 0.16, 0.0, 1.0);
    float3 s = mix(deep, middle, smoothstep(0.0, 0.55, along));
    s = mix(s, low, smoothstep(0.5, 1.0, along));
    float slow = time * 0.06;
    s = mix(s, corner, 0.62 * groundSpot(px - float2(8.0, start + 10.0), float2(330.0, 300.0)));
    s = mix(s, corner, 0.4 * groundSpot(px - float2(400.0, end - 90.0), float2(330.0, 380.0)));
    s = mix(s, light, 0.42 * groundSpot(px - float2(250.0 + 22.0 * sin(slow), start + 300.0 + 16.0 * cos(slow)), float2(300.0, 300.0)));
    s = mix(s, light, 0.34 * calm * groundSpot(px - float2(60.0, end - 200.0), float2(330.0, 330.0)));

    // The light breathes: broad patches of light and of shade all the way down, only the four nearest worked out.
    if (amount.x > 0.01) {
        float breath = 0.5 + 0.5 * sin(time * 0.42);
        float2 w = (float2(groundSoft(p * 0.8 + time * 0.008), groundSoft(p * 0.8 + float2(7.0, time * 0.01))) - 0.5) * float2(150.0, 190.0);
        float first = floor((y + w.y - start - 130.0) / 330.0) - 1.0;
        for (int i = 0; i < 4; i++) {
            float k = first + float(i);
            if (k < 0.0) { continue; }
            float side = fmod(k, 2.0) * 2.0 - 1.0, yy = start + 130.0 + k * 330.0;
            float2 dark = px + w - float2(195.0 - side * 215.0, yy + 40.0);
            float2 bright = px + w * 0.8 - float2(195.0 + side * 165.0, yy + 10.0 * breath);
            s = mix(s, shade, min(1.0, calm * amount.x * 0.62 * groundSpot(dark, float2(210.0 + 18.0 * breath, 165.0 + 14.0 * breath))));
            s = mix(s, light, min(1.0, calm * amount.x * (0.5 + 0.16 * breath) * groundSpot(bright, float2(190.0 + 34.0 * breath, 150.0 + 26.0 * breath))));
        }
    }

    // Orbi's thin veils, and the clouds the mountain comes out of.
    if (amount.z > 0.02) {
        float2 q = p * 2.1;
        float a = q.x * 0.95 - q.y * 0.3, b = q.x * 0.3 + q.y * 0.95, t = time * 0.035;
        float n1 = groundNoise(float2(a * 0.8 + t, b * 1.5));
        float n2 = groundNoise(float2(a * 1.1 + n1 * 2.4 - t, b * 2.9 + n1 * 1.6));
        float n3 = groundNoise(float2(a * 2.6 + n2 * 1.7 + t, b * 6.2 + n1 * 2.0));
        float v = clamp((0.3 * n1 + 0.45 * n2 + 0.25 * n3 - 0.38) / 0.42, 0.0, 1.0);
        v = v * v * (3.0 - 2.0 * v);
        s = mix(s, mix(veil, light, n1), v * calm * amount.z * amount.y);
        s = mix(s, shade, (1.0 - smoothstep(0.2, 0.55, n2)) * amount.z * 0.22 * amount.w);
        if (y < melt.y + 290.0) {
            float2 c = p * float2(1.5, 2.6) + float2(time * 0.012, 0.0);
            float n = groundCloud(c, time), lit = clamp((n - groundCloud(c + float2(0.05, -0.11), time)) * 3.4, -1.0, 1.0);
            float k = (1.0 - smoothstep(melt.y + 10.0, melt.y + 190.0, y + (n - 0.5) * 150.0)) * amount.z;
            s = mix(s, shade, max(-lit, 0.0) * k * 0.42);
            s = mix(s, veil, (max(lit, 0.0) * 0.62 + smoothstep(0.48, 0.84, n) * 0.5) * k * mix(0.92, 0.5, amount.w));
        }
    }
    s = mix(s, ground, sunk);
    s = clamp(s + groundGrain(px), 0.0, 1.0);
    return half4(half3(s), 1.0h);
}

/// A section's own colour: deep at the top, lighter down the page, the deep one coming back in patches.
[[ stitchable ]] half4 livingSection(float2 position, half4 color, float unit, float scroll, float page, float time, float4 foot, float3 ground,
                                     float3 deep, float3 middle, float3 low, float3 light, float3 corner) {
    float2 px = float2(position.x * unit, (position.y + scroll) * unit);
    float2 p = px / 390.0;
    float y = px.y, v = y / max(page * unit, 1200.0);
    float3 s = mix(deep, middle, smoothstep(0.02, 0.2, v));
    s = mix(s, low, smoothstep(0.16, 0.5, v));
    s = mix(s, mix(middle, low, 0.55), smoothstep(0.82, 1.0, v));

    float sunk = groundFoot(position.y, foot), calm = 1.0 - 0.9 * sqrt(sunk);
    float breath = 0.5 + 0.5 * sin(time * 0.42);
    float2 w = (float2(groundSoft(p * 0.9 + time * 0.009), groundSoft(p * 0.9 + float2(7.0, time * 0.011))) - 0.5) * float2(190.0, 230.0);
    float first = floor((y + w.y - 430.0) / 300.0) - 1.0;
    float3 back = mix(deep, corner, 0.35);
    for (int i = 0; i < 4; i++) {
        float k = first + float(i);
        if (k < 0.0) { continue; }
        float side = fmod(k, 2.0) * 2.0 - 1.0, yy = 430.0 + k * 300.0;
        float2 bright = px + w - float2(195.0 + side * 150.0, yy - 120.0);
        float2 dark = px + w - float2(195.0 - side * 170.0, yy + 60.0);
        s = mix(s, light, calm * (0.34 + 0.14 * breath) * groundSpot(bright, float2(200.0 + 24.0 * breath, 150.0 + 20.0 * breath)));
        s = mix(s, back, 0.8 * groundSpot(dark, float2(230.0, 120.0 + 10.0 * breath)));
    }
    s = mix(s, corner, 0.42 * groundSpot(px - float2(380.0, -10.0), float2(300.0, 240.0)));
    s = mix(s, light, 0.07 * groundSpot(px - float2(60.0, 190.0 + 14.0 * breath), float2(230.0, 150.0)));
    s = mix(s, deep, 0.8 * (1.0 - smoothstep(120.0, 470.0, y)));
    s = mix(s, ground, sunk);
    s = clamp(s + groundGrain(px), 0.0, 1.0);
    return half4(half3(s), 1.0h);
}

/// Home's mountain, given its own picture: its foot stands in the air of the hour, then goes along the shape of the clouds, so the
/// ground behind shows. `clouds`: 0 by day (a soft edge), 1 at dawn. `tint`: the hour's light on the picture.
[[ stitchable ]] half4 livingMelt(float2 position, half4 color, float unit, float time, float2 melt, float clouds, float3 tint, float3 air) {
    float2 px = position * unit;
    float2 p = px / 390.0;
    float y = px.y;
    float3 photo = clamp(float3(color.rgb) * tint, 0.0, 1.0);
    if (y < melt.x - 170.0) { return half4(half3(photo), 1.0h); }
    float edge = 0.0;
    if (clouds > 0.02) {
        edge = (groundCloud(p * float2(1.5, 2.6) + float2(time * 0.012, 0.0), time) - 0.52) * 150.0 * clouds;
    }
    float ragged = (groundSoft(p * float2(2.4, 3.6) + time * 0.01) - 0.5) * mix(48.0, 80.0, clouds) + (p.x - 0.5) * 20.0 - 8.0;
    float gone = smoothstep(melt.x, melt.y, y + edge * smoothstep(melt.x - 70.0, melt.x + 90.0, y) + ragged);
    float haze = smoothstep(melt.x - 50.0, melt.x + 100.0, y) * 0.5 * (1.0 - gone);
    // The haze is mostly the ground itself: that part is left open.
    float here = (1.0 - gone) * (1.0 - haze), mist = (1.0 - gone) * haze * 0.35;
    return half4(half3(photo * here + air * mist), half(here + mist));
}
