#version 440
// DotBars.qml: up to eight columns of dots growing from the middle, each as
// tall as its level (whole dots: the picture changes only when one does).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float columns;
    float rowPitch;
    float dotRadius;
    vec2 itemSize;
    vec4 low;           // dots in columns 1-4
    vec4 high;          // ...5-8
    vec4 color;
};

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float px = max(fwidth(p.x), 1e-4);
    float w = itemSize.x / columns;
    float i = clamp(floor(p.x / w), 0.0, columns - 1.0);
    int k = int(i + 0.5);
    vec4 half4 = k < 4 ? low : high;
    int m = k < 4 ? k : k - 4;
    float n = m == 0 ? half4.x : m == 1 ? half4.y : m == 2 ? half4.z : half4.w;
    // n dots round the middle: at (j - (n - 1) / 2) rows.
    float shift = (n - 1.0) * 0.5;
    float y = (p.y - itemSize.y * 0.5) / rowPitch;
    float j = clamp(floor(y + shift + 0.5), 0.0, n - 1.0);
    vec2 d = vec2(p.x - (i + 0.5) * w, (y - (j - shift)) * rowPitch);
    fragColor = vec4(color.rgb * color.a, color.a) * (clamp(0.5 - (length(d) - dotRadius) / px, 0.0, 1.0) * qt_Opacity);
}
