#version 440
// DotRing.qml: dots round a circle, the first `lit` of them on, from the top.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float count;
    float lit;
    float side;
    float dotRadius;
    vec4 onColor;
    vec4 offColor;
};

void main() {
    const float TAU = 6.28318530718;
    vec2 p = (qt_TexCoord0 - 0.5) * side;
    float px = max(fwidth(p.x), 1e-4);
    float ring = side * 0.5 - dotRadius - 1.0;
    float turn = atan(p.x, -p.y) / TAU;     // 0 at the top, clockwise
    float i = mod(floor(turn * count + 0.5), count);
    float a = i / count * TAU;
    float d = length(p - ring * vec2(sin(a), -cos(a))) - dotRadius;
    vec4 col = i < lit ? onColor : offColor;
    fragColor = vec4(col.rgb * col.a, col.a) * (clamp(0.5 - d / px, 0.0, 1.0) * qt_Opacity);
}
