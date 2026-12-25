import QtQuick
import qs.common

// A player's cover, round-cornered (straight from its texture, no offscreen
// copy), or a note on the accent while it has none. For the island's song
// (bar/IslandGestures.qml) and its peek (bar/IslandPeek.qml).
Item {
    id: root

    property var player: null
    property real size: 20
    property real radius: size / 2

    width: size
    height: size

    Image {
        id: art
        visible: false
        source: Players.art(root.player)
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        asynchronous: true
    }
    Rectangle {
        anchors.fill: parent
        visible: art.status !== Image.Ready
        radius: root.radius
        color: Colors.secondaryContainer

        Icon {
            anchors.centerIn: parent
            name: "music_note"
            size: Math.round(root.size * 0.6)
            color: Colors.textOnSecondaryContainer
        }
    }
    RoundedTexture {
        anchors.fill: parent
        visible: art.status === Image.Ready
        source: art
        radius: root.radius
    }
}
