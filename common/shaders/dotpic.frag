#version 440
// DotPicture.qml: a tiny picture (one pixel to a dot) as dots: the brighter
// (or, `ink`, the more solid) the pixel, the bigger and lighter its dot.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float across;       // dots to a side
    float side;         // px
    float rounded;      // 1 = cut to a circle, dot by dot
    float ink;          // 1 = by the pixel's alpha, one color
    vec4 uvRect;        // the part of the picture shown (crop)
    vec4 color;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 g = qt_TexCoord0 * across;
    vec2 cell = clamp(floor(g), 0.0, across - 1.0) + 0.5;
    vec4 t = texture(source, uvRect.xy + cell / across * uvRect.zw);
    float v = dot(t.rgb, vec3(0.299, 0.587, 0.114));
    float light, r;
    if (ink > 0.5) {
        light = 1.0;
        r = t.a < 0.12 ? 0.0 : 0.16 + 0.24 * t.a;
    } else {
        v = smoothstep(0.04, 0.86, v);
        light = 0.25 + 0.72 * v;
        r = 0.15 + 0.29 * v;
    }
    if (rounded > 0.5 && length(cell / across - 0.5) > 0.49)
        r = 0.0;
    float px = max(fwidth(g.x), 1e-4);
    float a = r > 0.0 ? clamp(0.5 - (length(g - cell) - r) / px, 0.0, 1.0) : 0.0;
    fragColor = vec4(color.rgb * light * color.a, color.a) * (a * qt_Opacity);
}
