import QtQuick
import qs.common
import qs.services

// What's playing: the cover in dots, the song, how far along it is, the
// buttons, and with timed lyrics the line being sung between the one before
// and the one after. It's drawn once a second while it plays (the time).
// When it's on the desktop: Style.desktopMusicWhen, as the glass card's.
Card {
    id: root

    readonly property var player: Players.active
    readonly property bool wanted: player !== null && (player.trackTitle ?? "") !== ""
    readonly property bool shownNow: wanted && (Style.desktopMusicWhen !== "lyrics" || lyricMode)
    readonly property bool playing: player?.isPlaying ?? false
    readonly property real length: player?.length ?? 0
    property real position: 0
    property bool seen: true            // not under a window (dots/CardsWindow.qml)

    implicitWidth: 436
    implicitHeight: lyricMode ? 262 : 140

    function time(seconds) {
        const s = Math.max(0, Math.floor(seconds));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // ---- Lyrics (services/Lyrics.qml; as in desktop/MusicCard.qml) ----------------------
    property bool lyricMode: false
    readonly property bool lyricsHere: Style.lyricsEnabled && Style.lyricsOnDesktop && Lyrics.player === player
    function updateMode() {
        if (lyricsHere && Lyrics.synced)
            lyricMode = true;
        else if (!lyricsHere || !Lyrics.pending)
            lyricMode = false;
    }
    onLyricsHereChanged: Qt.callLater(updateMode)
    Connections {
        target: Lyrics
        function onSyncedChanged() { Qt.callLater(root.updateMode); }
        function onPendingChanged() { Qt.callLater(root.updateMode); }
    }
    Component.onCompleted: {
        Lyrics.desktopViews++;
        updateMode();
    }
    Component.onDestruction: Lyrics.desktopViews--

    // Mpris doesn't push the position.
    Timer {
        running: root.visible && root.seen && root.playing && root.length > 0
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.position = root.player?.position ?? 0
    }
    onPlayerChanged: position = player?.position ?? 0

    DotPicture {
        x: 20
        y: 20
        width: 100
        height: 100
        across: 25
        source: Players.art(root.player)
    }

    StyledText {
        id: title
        x: 138
        y: root.length > 0 ? 22 : 42
        width: buttons.x - x - 10
        text: root.player?.trackTitle ?? ""
        height: 26
        font.pixelSize: 20
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 15
        elide: Text.ElideRight
    }
    StyledText {
        x: 138
        anchors.top: title.bottom
        anchors.topMargin: 2
        width: title.width
        text: root.player?.trackArtist ?? ""
        color: Colors.textOnSurfaceVariant
        elide: Text.ElideRight
    }
    DotRow {
        id: bar
        visible: root.length > 0
        x: 136
        y: 84
        width: title.width
        height: 12
        spacing: 9
        dot: 2.2
        dotOff: 2.2
        value: root.position / Math.max(1, root.length)

        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            enabled: root.player?.canSeek ?? false
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                root.player.position = Math.max(0, Math.min(1, (mouse.x - 6) / bar.width)) * root.length;
                root.position = root.player.position;
            }
        }
    }
    StyledText {
        visible: bar.visible
        x: 138
        y: 99
        text: root.time(root.position)
        role: "caption"
        color: Colors.textOnSurfaceVariant
    }
    StyledText {
        visible: bar.visible
        x: title.x + title.width - width
        y: 99
        text: root.time(root.length)
        role: "caption"
        color: Colors.textOnSurfaceVariant
    }

    Row {
        id: buttons
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: 44
        spacing: 2

        Clickable {
            enabled: root.player?.canGoPrevious ?? false
            opacity: enabled ? 1 : 0.35
            implicitHeight: 34
            onClicked: root.player.previous()
            Icon { name: "skip_previous"; size: 26 }
        }
        PlayButton {
            anchors.verticalCenter: parent.verticalCenter
            player: root.player
        }
        Clickable {
            enabled: root.player?.canGoNext ?? false
            opacity: enabled ? 1 : 0.35
            implicitHeight: 34
            onClicked: root.player.next()
            Icon { name: "skip_next"; size: 26 }
        }
    }

    // ---- The line before, the one being sung, the one after ----------------------------------
    component Line: StyledText {
        id: line
        property int at: 0              // which line of the song
        readonly property string words: root.lyricMode ? (Lyrics.lines[at]?.text ?? "") : ""
        x: 22
        width: root.width - 44
        height: 26
        text: words
        font.pixelSize: 18
        elide: Text.ElideRight

        MouseArea {
            anchors.fill: parent
            enabled: line.words !== "" && (root.player?.canSeek ?? false)
            cursorShape: Qt.PointingHandCursor
            onClicked: root.player.position = Lyrics.timeOf(line.at)
        }
    }
    Line {
        visible: root.lyricMode
        y: 144
        at: Lyrics.index - 1
        color: "#6f6f6f"
    }
    Line {
        visible: root.lyricMode
        y: 176
        height: 32
        at: Lyrics.index
        text: words !== "" ? words : "···"
        font.pixelSize: words.length > 34 ? 18 : 23
    }
    Line {
        visible: root.lyricMode
        y: 214
        at: Lyrics.index + 1
        color: Colors.outline
    }
}
