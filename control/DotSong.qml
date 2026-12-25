import QtQuick
import qs.common

// What's playing, in the dots look's control center: the cover in dots, the
// song, the buttons, and how far along it is (click to jump).
Item {
    id: root

    readonly property var player: Players.active
    readonly property bool playing: player?.isPlaying ?? false
    readonly property real length: player?.length ?? 0
    readonly property real position: player?.position ?? 0

    visible: player !== null && (player.trackTitle ?? "") !== ""
    implicitHeight: visible ? (length > 0 ? 100 : 66) : 0

    function time(seconds) {
        const s = Math.max(0, Math.floor(seconds));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // Mpris doesn't push the position: ask for it while we're on screen.
    Timer {
        running: root.visible && root.playing
        interval: 1000
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    DotPicture {
        width: 64
        height: 64
        across: 20
        source: Players.art(root.player)
    }
    StyledText {
        x: 80
        y: 8
        width: buttons.x - x - 8
        text: root.player?.trackTitle ?? ""
        font.pixelSize: 18
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 15
        height: 24
        elide: Text.ElideRight
    }
    StyledText {
        x: 80
        y: 34
        width: buttons.x - x - 8
        text: root.player?.trackArtist ?? ""
        color: Colors.textOnSurfaceVariant
        elide: Text.ElideRight
    }
    Row {
        id: buttons
        anchors.right: parent.right
        y: 7
        height: 50
        spacing: 2

        Clickable {
            enabled: root.player?.canGoPrevious ?? false
            opacity: enabled ? 1 : 0.35
            implicitHeight: 36
            onClicked: root.player.previous()
            Icon { name: "skip_previous"; size: 27 }
        }
        PlayButton {
            anchors.verticalCenter: parent.verticalCenter
            player: root.player
            size: 50
        }
        Clickable {
            enabled: root.player?.canGoNext ?? false
            opacity: enabled ? 1 : 0.35
            implicitHeight: 36
            onClicked: root.player.next()
            Icon { name: "skip_next"; size: 27 }
        }
    }

    Item {
        y: 80
        width: parent.width
        height: 20
        visible: root.length > 0

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.time(root.position)
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
        StyledText {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.time(root.length)
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
        DotRow {
            id: bar
            x: total.width + 12
            width: parent.width - 2 * x
            height: parent.height
            value: root.position / Math.max(1, root.length)

            MouseArea {
                anchors.fill: parent
                enabled: root.player?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor

                // The keys (control/KeyNav.qml): ← → jump 5% of the song.
                readonly property string navKind: "slider"
                readonly property real navRadius: height / 2
                function navStep(by) {
                    root.player.position = Math.max(0, Math.min(root.length, root.position + by * root.length));
                }
                onClicked: mouse => root.player.position = Math.max(0, Math.min(1, mouse.x / width)) * root.length
            }
        }
    }
}
