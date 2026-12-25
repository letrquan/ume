#version 440
// DotRow.qml: a row (or a column, from the bottom up) of dots, the first
// `lit` of them on, with an optional round knob in a gap of its own.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float count;
    float lit;
    float pitch;
    vec2 itemSize;
    float first;        // where the first dot's middle is
    float upright;      // 1 = a column
    float onRadius;
    float offRadius;
    float knobAt;       // px along the row
    float knobRadius;   // 0 = none
    vec4 onColor;
    vec4 offColor;
};

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float px = max(max(fwidth(p.x), fwidth(p.y)), 1e-4);
    vec2 q = upright > 0.5 ? vec2(itemSize.y - p.y, p.x - itemSize.x * 0.5) : vec2(p.x, p.y - itemSize.y * 0.5);
    float i = clamp(floor((q.x - first) / pitch + 0.5), 0.0, count - 1.0);
    float c = first + i * pitch;
    float on = i < lit ? 1.0 : 0.0;
    float a = clamp(0.5 - (length(vec2(q.x - c, q.y)) - mix(offRadius, onRadius, on)) / px, 0.0, 1.0);
    vec4 col = mix(offColor, onColor, on);
    if (knobRadius > 0.0) {
        if (abs(c - knobAt) < knobRadius + pitch * 0.5)
            a = 0.0;
        float k = clamp(0.5 - (length(vec2(q.x - knobAt, q.y)) - knobRadius) / px, 0.0, 1.0);
        if (k > a) {
            a = k;
            col = onColor;
        }
    }
    fragColor = vec4(col.rgb * col.a, col.a) * (a * qt_Opacity);
}
