import QtQuick

// The dots look's play button: red while something plays (the one live thing
// on the screen), white while it's paused.
MouseArea {
    id: root

    required property var player
    readonly property bool playing: player?.isPlaying ?? false
    property real size: 48
    readonly property real navRadius: width / 2

    implicitWidth: size
    implicitHeight: size
    cursorShape: Qt.PointingHandCursor
    onClicked: player?.togglePlaying()

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.playing ? Style.dotRed : Colors.textOnSurface
        scale: root.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Motion.fast } }
    }
    Icon {
        anchors.centerIn: parent
        name: root.playing ? "pause" : "play_arrow"
        size: Math.round(root.size * 0.54)
        color: root.playing ? "white" : "black"
    }
}
