#version 440
// dots/: a picture in greys, straight from its texture.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 t = texture(source, qt_TexCoord0);
    fragColor = vec4(vec3(min(t.a, dot(t.rgb, vec3(0.299, 0.587, 0.114)) * 1.12)), t.a) * qt_Opacity;
}
