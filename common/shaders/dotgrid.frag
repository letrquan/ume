#version 440
// dots/GroundWindow.qml: faint dots all over the desktop.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pitch;
    vec2 itemSize;
    vec4 color;
};

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float px = max(fwidth(p.x), 1e-4);
    float d = length(mod(p, pitch) - pitch * 0.5) - 1.0;
    fragColor = vec4(color.rgb, 1.0) * (clamp(0.5 - d / px, 0.0, 1.0) * qt_Opacity);
}
