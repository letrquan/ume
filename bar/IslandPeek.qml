import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The middle island pulled down (bar/IslandGestures.qml), drawn in a window
// of its own: a see-through strip across the top of the screen, as tall as
// the island can stretch, that never takes a click (empty mask; the finger
// stays with the bar). Its own layer above the bar, so mango blurs behind
// the stretched island like behind the bar's (the bar's window is only as
// tall as the bar, and growing it on the way makes mango stretch its last
// picture for a few frames). Made at the first pull, gone a moment after.
//
// It shows the island exactly where it is, in its look laid over the bar's
// glass (bar/IslandGoo.qml), with a picture of what's in it (taken as the
// pull starts, `gestures.faceShot`) that fades as it stretches, and the
// card's first look fading in under it.
PanelWindow {
    id: root

    required property Item gestures
    required property Item island

    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: Style.islandTop + Style.islandHeight + 170
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}

    WlrLayershell.namespace: "mine-islandpeek"
    WlrLayershell.layer: WlrLayer.Top

    // Once it has drawn (the island under the finger can't wait for
    // Settle's quiet frames; the stretch catches up instead).
    property int frames: 0
    readonly property bool ready: frames >= 2
    FrameAnimation {
        running: !root.ready
        onTriggered: root.frames++
    }
    onReadyChanged: gestures.peekReady = ready
    Component.onDestruction: gestures.peekReady = false

    // Where the island is (the bar's window starts at the screen's corner,
    // as this one does).
    Item {
        id: stage

        x: root.island.x
        y: root.island.y
        width: root.island.width
        height: Style.islandHeight
        visible: root.gestures.peekShown

        readonly property rect r: root.gestures.stretchRect

        IslandGoo {
            island: root.island
            overBar: true
            x: stage.r.x - 2
            y: -2
            width: stage.r.width + 4
            height: stage.r.height + 4
            a: Qt.rect(2, 2, stage.r.width, stage.r.height)
            radiusA: root.gestures.stretchRadius
        }

        // What's in the island (its picture), fading as it turns into the card.
        Image {
            width: root.island.width
            height: Style.islandHeight
            source: root.gestures.faceShot
            opacity: root.gestures.faceFade
            cache: false
        }

        // The card's first look.
        Loader {
            x: stage.r.x + 16
            y: 12
            width: stage.r.width - 32
            active: root.gestures.pullTarget !== ""
            visible: opacity > 0
            opacity: Math.max(0, Math.min(1, (root.gestures.open - 0.35) / 0.4))
            sourceComponent: root.gestures.pullTarget === "nowplaying" ? peekSong
                : root.gestures.pullTarget === "calendar" ? peekDay
                : root.gestures.pullTarget === "agents" ? peekAgent
                : root.gestures.pullTarget === "timers" ? peekTimer : null
        }
    }

    // A picture (or symbol) and two lines.
    component PeekRow: Row {
        property alias first: one.text
        property alias second: two.text
        default property alias lead: leadHolder.data
        spacing: 12

        Item {
            id: leadHolder
            width: 44
            height: 44
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 56
            spacing: 2

            StyledText {
                id: one
                width: parent.width
                role: "title"
                weight: 650
                elide: Text.ElideRight
            }
            StyledText {
                id: two
                width: parent.width
                visible: text !== ""
                role: "label"
                color: Colors.textOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }
    component PeekIcon: Rectangle {
        property alias name: glyph.name
        anchors.fill: parent
        radius: 12
        color: Colors.secondaryContainer

        Icon {
            id: glyph
            anchors.centerIn: parent
            size: 24
            color: Colors.textOnSecondaryContainer
        }
    }

    Component {
        id: peekSong
        PeekRow {
            first: Players.active?.trackTitle ?? ""
            second: Players.active?.trackArtist ?? ""
            IslandCover {
                player: Players.active
                size: 44
                radius: 12
            }
        }
    }
    Component {
        id: peekDay
        PeekRow {
            first: Qt.formatDate(new Date(), "dddd d MMMM")
            second: Events.soon ? Events.time(Events.soon.start) + "  " + Events.soon.title : "Calendar and weather"
            PeekIcon { name: "calendar_month" }
        }
    }
    Component {
        id: peekAgent
        PeekRow {
            readonly property var session: Agents.waitingList[0] ?? Agents.workingList[0] ?? null
            readonly property int count: Agents.workingCount + Agents.waitingCount
            first: session?.name || "Claude Code"
            second: (session?.waiting ? "Needs you" : "Working") + (count > 1 ? " · " + count + " sessions" : "")
            PeekIcon { name: "terminal" }
        }
    }
    Component {
        id: peekTimer
        PeekRow {
            first: Timers.ringing ? Timers.ringTitle : Timers.timerText
            second: Timers.timerState === "paused" ? "Timer · paused" : "Timer"
            PeekIcon { name: "hourglass_top" }
        }
    }
}
