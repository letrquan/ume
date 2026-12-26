#version 440
// dots/Blossom.qml: ume's own flower, five petals of apricot blossom (hoa
// mai) with their stamens, in dots: bigger and lighter toward the petals' edge.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float side;         // px
    float pitch;
    float level;        // how bright, 0-1
};

const float PI = 3.14159265359;
const float TWO_PI = 6.28318530718;
const float STAMEN_STEP = TWO_PI / 15.0;

// Unit directions of the five petals (a = -PI/2 + i * 2*PI/5): avoids 10
// trig calls per pixel. Branches, not a const array: on NVIDIA Qt runs on
// OpenGL ES and takes the GLSL 100 es version, which has no array constants
// (Mesa runs it on desktop OpenGL).
vec2 petal(int i) {
    if (i == 0) return vec2( 0.0,         -1.0);
    if (i == 1) return vec2( 0.951056516, -0.309016994);
    if (i == 2) return vec2( 0.587785252,  0.809016994);
    if (i == 3) return vec2(-0.587785252,  0.809016994);
    return vec2(-0.951056516, -0.309016994);
}

float flower(vec2 d, float R) {
    float lenD = length(d);
    float r = lenD / R;
    // Fast exits: bright pistil center and everything outside the 5 petals
    // (D + P = 0.60 + 0.39 = 0.99; stamens end at 0.418).
    if (r < 0.065)
        return 1.1;
    if (r >= 0.995)
        return 0.0;

    float D = 0.60 * R;
    float invP2 = 1.0 / (0.39 * R * 0.39 * R);
    float bSq = 81.0, b2Sq = 81.0;
    for (int i = 0; i < 5; i++) {
        vec2 u = d - D * petal(i);
        float qSq = dot(u, u) * invP2;
        if (qSq < bSq) {
            b2Sq = bSq;
            bSq = qSq;
        } else if (qSq < b2Sq) {
            b2Sq = qSq;
        }
    }
    float v = 0.0;
    if (bSq < 1.0) {
        float b = sqrt(bSq);
        v = 0.30 + 0.62 * pow(b, 2.2);
        if (b2Sq < 1.5625 && sqrt(b2Sq) - b < 0.13)
            v *= 0.25;
    }
    // Fifteen stamens of three lengths, each with a bright tip.
    // Computed directly from the nearest stamen index (O(1) instead of a
    // 15-iteration trig loop; skipped completely outside r < 0.42).
    float st = 0.0;
    if (r < 0.42) {
        float th = atan(d.y, d.x) + PI * 0.5;
        if (th < 0.0)
            th += TWO_PI;
        float jf = floor(th / STAMEN_STEP + 0.5);
        int j = int(jf);
        if (j >= 15)
            j -= 15;
        float e = abs(th - jf * STAMEN_STEP);
        int m = j - (j / 3) * 3;
        float len = m == 0 ? 0.40 : m == 1 ? 0.31 : 0.35;
        float off = e * lenD;
        if (r > 0.10 && r < len && off < pitch * 0.52)
            st = 0.75;
        if (abs(r - len) < 0.018 && off < pitch * 0.8)
            st = 1.25;
    }
    if (r < 0.40 && st == 0.0)
        v *= 0.35;
    if (st > 0.0)
        v = st;
    return v;
}

void main() {
    vec2 p = qt_TexCoord0 * side;
    float px = max(fwidth(p.x), 1e-4);
    vec2 c = (floor(p / pitch) + 0.5) * pitch;
    float v = flower(c - side * 0.5 + 0.01, side * 0.5);
    float r = v <= 0.02 ? 0.0 : min(0.46, 0.14 + 0.30 * v) * pitch;
    float a = r > 0.0 ? clamp(0.5 - (length(p - c) - r) / px, 0.0, 1.0) : 0.0;
    fragColor = vec4(vec3(min(1.0, level * (0.45 + 0.75 * v))), 1.0) * (a * qt_Opacity);
}
