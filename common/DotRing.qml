import QtQuick

// Dots round a circle, lit from the top as far as `value` goes (0-1).
ShaderEffect {
    id: root

    property real value: 0
    property real count: 36
    property real dot: 2.4
    property color on: Colors.textOnSurface
    property color off: Style.dotOff

    readonly property real lit: Math.round(Math.max(0, Math.min(1, value)) * count)
    readonly property real side: width
    readonly property real dotRadius: dot
    readonly property color onColor: on
    readonly property color offColor: off

    implicitWidth: 108
    implicitHeight: width
    fragmentShader: Qt.resolvedUrl("shaders/dotring.frag.qsb")
}
