import QtQuick

// ume's flower in dots (shaders/blossom.frag). It never moves, so it's drawn
// with the desktop and not again.
ShaderEffect {
    property real pitch: 8
    property real level: 0.42
    readonly property real side: width

    fragmentShader: Qt.resolvedUrl("shaders/blossom.frag.qsb")
}
