#version 440
// Animated wallpaper shared by the greeter and the session.
// Deterministic in (time, seed, progress): two processes rendering the same
// uniforms produce the same pixels, which is what makes the login -> session
// handoff look continuous.
//   progress = 0  login look   (deep, dramatic, dimmed for legibility)
//   progress = 1  session look (warmer, brighter, calmer)
// The change spreads outward from `origin` as a wave.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;        // seconds, derived from wall clock
    float progress;    // 0..1
    float seed;
    vec2 resolution;   // logical size in px (for aspect)
    vec2 origin;       // wave origin, uv space
    // Palette: login look (la, lb, lc) and session look (sa, sb, sc),
    // each dark -> mid -> highlight.
    vec4 la; vec4 lb; vec4 lc;
    vec4 sa; vec4 sb; vec4 sc;
};

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21) + seed * 17.0);
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 r = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 5; i++) {
        v += a * noise(p);
        p = r * p * 2.02;
        a *= 0.5;
    }
    return v;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = resolution.x / max(resolution.y, 1.0);
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);

    // Wave: `front` is how far past this pixel the transition has travelled.
    float d = length((uv - origin) * vec2(aspect, 1.0));
    float front = progress * 2.4 - d;
    float w = smoothstep(0.0, 0.9, front);          // local 0..1 blend

    // Domain-warped fbm: slow silk/aurora flow.
    float t = time * 0.035;
    vec2 q = vec2(fbm(p * 1.6 + t), fbm(p * 1.6 + vec2(5.2, 1.3) - t));
    vec2 r = vec2(fbm(p * 1.4 + 3.0 * q + vec2(1.7, 9.2) + 0.6 * t),
                  fbm(p * 1.4 + 3.0 * q + vec2(8.3, 2.8) - 0.4 * t));
    float f = fbm(p * 1.2 + 2.5 * r + w * 0.35);

    vec3 a = mix(la.rgb, sa.rgb, w);
    vec3 b = mix(lb.rgb, sb.rgb, w);
    vec3 c = mix(lc.rgb, sc.rgb, w);

    vec3 col = mix(a, b, smoothstep(0.15, 0.85, f));
    col = mix(col, c, smoothstep(0.55, 1.05, length(r) * f * 1.25));
    col += 0.06 * vec3(0.6, 0.7, 1.0) * smoothstep(0.6, 0.9, q.y);

    // Vignette: heavy on login (UI legibility), light in session.
    float vig = smoothstep(1.25, 0.25, length(p * vec2(0.85, 1.0)));
    col *= mix(0.45 + 0.55 * vig, 0.80 + 0.20 * vig, w);

    // Light ring riding the wave front, only while transitioning.
    float ring = exp(-pow(front * 7.0, 2.0));
    float inTransition = smoothstep(0.0, 0.05, progress) * (1.0 - smoothstep(0.8, 1.0, progress));
    col += ring * inTransition * vec3(1.0, 0.85, 0.75) * 0.35;

    // No dither here: this renders at reduced resolution and gets upscaled,
    // which turns per-pixel noise into a visible grid.

    fragColor = vec4(col, 1.0) * qt_Opacity;
}
