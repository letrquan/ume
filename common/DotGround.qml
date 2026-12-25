import QtQuick

// The dots look's ground: black with a faint grid. Behind the power menu,
// the password dialog, the overview and the lock, where the glass look has
// the wallpaper.
Rectangle {
    color: "black"

    ShaderEffect {
        anchors.fill: parent
        readonly property real pitch: 24
        readonly property vector2d itemSize: Qt.vector2d(width, height)
        readonly property color color: "#1d1d1d"
        fragmentShader: Qt.resolvedUrl("shaders/dotgrid.frag.qsb")
    }
}
