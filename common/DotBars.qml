import QtQuick

// The music's levels as columns of dots (up to eight). Levels come in whole
// dots (services/Visualizer.qml), so it's drawn again only when one changes.
ShaderEffect {
    id: root

    property var levels: []             // 0-1 each
    property int rows: 4
    property real dot: 1.5
    property color color: Colors.textOnSurface

    function dots(i) {
        return Math.max(1, Math.round((levels[i] ?? 0) * rows));
    }
    readonly property vector4d low: Qt.vector4d(dots(0), dots(1), dots(2), dots(3))
    readonly property vector4d high: Qt.vector4d(dots(4), dots(5), dots(6), dots(7))
    property real columns: 5
    readonly property real rowPitch: dot * 2 + 1.5
    readonly property real dotRadius: dot
    readonly property vector2d itemSize: Qt.vector2d(width, height)

    implicitWidth: columns * (dot * 2 + 3)
    implicitHeight: rows * rowPitch
    fragmentShader: Qt.resolvedUrl("shaders/dotbars.frag.qsb")
}
