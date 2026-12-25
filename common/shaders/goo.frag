#version 440
// bar/IslandGoo.qml: the middle island and a live activity's drop drawn as
// one shape while the drop pulls out of the island or merges back into it
// (and the island stretched down while it's pulled): two rounded boxes
// joined by a smooth minimum, so a bridge of "water" runs between them
// until it snaps. Filled and edged like the island's own Rectangle / Glass:
// the edge line replaces the fill under it (as a Rectangle's border does),
// and Glass's soft light lies on the top half inside the edge. Colors come
// premultiplied.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 boxA;          // the island: x, y, w, h in the item
    float radiusA;
    vec4 boxB;          // the drop (w or h 0: none)
    float radiusB;
    float blend;        // how far the two melt into each other, px (0: plain union)
    vec4 fillPm;
    float borderWidth;
    vec4 borderPm;
    float sheen;        // Glass's light: white this strong at the top inside,
    float sheenTop;     // from this y,
    float sheenHeight;  // gone at 55 % of this height
};

// Distance to a rounded box (< 0 inside).
float rounded(vec2 p, vec4 b, float r) {
    vec2 h = b.zw * 0.5;
    r = clamp(r, 0.0, min(h.x, h.y));
    vec2 q = abs(p - b.xy - h) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    // One screen pixel, in the item's units.
    float px = max(fwidth(p.x), 1e-4);
    float d = rounded(p, boxA, radiusA);
    if (boxB.z > 0.0 && boxB.w > 0.0) {
        float db = rounded(p, boxB, radiusB);
        if (blend > 0.0) {
            // Polynomial smooth minimum: a neck while the gap is under
            // blend / 2, that thins and snaps as they move apart.
            float k = max(blend - abs(d - db), 0.0) / blend;
            d = min(d, db) - k * k * blend * 0.25;
            // ...but never taller than the two: where they overlap the
            // smooth minimum would swell them above and below.
            float top = min(boxA.y, boxB.y);
            float bottom = max(boxA.y + boxA.w, boxB.y + boxB.w);
            d = max(d, abs(p.y - (top + bottom) * 0.5) - (bottom - top) * 0.5);
        } else {
            d = min(d, db);
        }
    }
    float inside = clamp(0.5 - d / px, 0.0, 1.0);
    if (inside <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec4 c = fillPm;
    if (sheen > 0.0) {
        float t = clamp((p.y - sheenTop) / max(sheenHeight * 0.55, 1.0), 0.0, 1.0);
        float a = sheen * (1.0 - t) * clamp(0.5 - (d + borderWidth) / px, 0.0, 1.0);
        c = vec4(a) + c * (1.0 - a);
    }
    if (borderWidth > 0.0) {
        float ring = clamp(0.5 + (d + borderWidth) / px, 0.0, 1.0);
        c = mix(c, borderPm, ring);
    }
    fragColor = c * (inside * qt_Opacity);
}
