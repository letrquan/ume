#version 440
// dots/DotWall.qml: a picture (one pixel to a dot) as a screen of dots.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pitch;        // px between dots
    float level;        // the brightest dot, 0-1
    vec2 itemSize;      // px
    vec4 uvRect;        // the part of the picture shown (crop)
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 g = qt_TexCoord0 * itemSize / pitch;
    vec2 cell = floor(g) + 0.5;
    vec3 t = texture(source, uvRect.xy + clamp(cell * pitch / itemSize, 0.0, 1.0) * uvRect.zw).rgb;
    float v = pow(smoothstep(0.05, 0.92, dot(t, vec3(0.299, 0.587, 0.114))), 1.35);
    // Quiet behind the time and the cards.
    float shade = mix(0.16, 1.0, smoothstep(0.30, 0.62, qt_TexCoord0.y));
    float r = 0.07 + 0.35 * v;
    float px = max(fwidth(g.x), 1e-4);
    float a = clamp(0.5 - (length(g - cell) - r) / px, 0.0, 1.0);
    fragColor = vec4(vec3(shade * level * (0.30 + 0.70 * v)), 1.0) * (a * qt_Opacity);
}
