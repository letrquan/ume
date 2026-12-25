import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.services

// The power menu of the dots look, over the whole screen: the actions as
// big dotted words, the picked one much bigger, and how long the computer
// has been on in a ring of the battery, round the blossom. Keys, the second
// press and what runs are SessionView's.
//
//     1  LOCK
//     2  SLEEP                            . · ˙ ˙ · .
//     …                                 ·   Up for    ·
//     ●  SHUT DOWN                      ·   10:30     ·
//        Press Enter twice                ' · . . · '
Item {
    id: root

    required property var view            // SessionView
    readonly property bool open: view.open
    readonly property bool hasBattery: UPower.displayDevice?.isLaptopBattery ?? false
    readonly property real battery: UPower.displayDevice?.percentage ?? 0
    readonly property real k: Math.min(width / 1536, height / 960)
    // What the word is on the big screen: short, in capitals.
    readonly property var words: ({ gnome: "GNOME", windows: "Windows" })

    opacity: open ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultEffects }
    }

    Column {
        x: Math.round(120 * root.k)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Math.round(-14 * root.k)
        spacing: Math.round(6 * root.k)

        Repeater {
            model: root.view.actions

            Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool selected: index === root.view.selected
                readonly property bool armed: index === root.view.armedIndex
                readonly property string word: (root.words[modelData.id] ?? modelData.label).toUpperCase()

                width: Math.round(780 * root.k)
                height: Math.round((selected ? 150 : 54) * root.k)
                Behavior on height {
                    NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                }

                StyledText {
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.selected
                    text: row.index + 1
                    font.pixelSize: Math.max(13, Math.round(17 * root.k))
                    color: Colors.outline
                }
                // The one live thing here: what Enter would do.
                Rectangle {
                    visible: row.selected
                    x: Math.round(-4 * root.k)
                    y: Math.round(50 * root.k)
                    width: Math.round(26 * root.k)
                    height: width
                    radius: width / 2
                    color: row.modelData.confirm ? Style.dotRed : Colors.textOnSurface
                }
                // Two texts, not one that grows: a new font size is a new
                // layout on every frame. Only the picked one is in dots.
                DotText {
                    visible: !row.selected
                    x: Math.round(44 * root.k)
                    anchors.verticalCenter: parent.verticalCenter
                    dotted: false
                    px: Math.round(46 * root.k)
                    text: row.word
                    color: Colors.outline
                }
                DotText {
                    visible: row.selected
                    x: Math.round(44 * root.k)
                    y: Math.round(-14 * root.k)
                    px: Math.round((row.word.length > 9 ? 104 : 124) * root.k)
                    font.wordSpacing: -px * 0.28
                    text: row.word
                }
                StyledText {
                    visible: row.selected
                    x: Math.round(52 * root.k)
                    anchors.bottom: parent.bottom
                    font.pixelSize: Math.max(13, Math.round(18 * root.k))
                    text: row.armed ? "Press Enter again" : row.modelData.confirm ? "Press Enter twice" : "Press Enter"
                    color: row.armed ? Colors.textOnSurface : Colors.textOnSurfaceVariant
                }
                // The time left to press again, running out.
                DotRow {
                    visible: row.armed
                    x: Math.round(52 * root.k + 150)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    width: 160
                    value: root.view.armLeft
                }

                MouseArea {
                    // (Over the gaps too: a click there would close the menu.)
                    anchors.fill: parent
                    anchors.topMargin: -Math.ceil(3 * root.k)
                    anchors.bottomMargin: -Math.ceil(3 * root.k)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // (Only a real move picks: the rows shift as the pick grows.)
                    property point last: Qt.point(-1, -1)
                    onPositionChanged: mouse => {
                        const p = mapToItem(null, mouse.x, mouse.y);
                        const moved = last.x >= 0 && Math.abs(p.x - last.x) + Math.abs(p.y - last.y) > 3;
                        last = p;
                        if (moved)
                            root.view.selected = row.index;
                    }
                    onExited: last = Qt.point(-1, -1)
                    onClicked: {
                        root.view.selected = row.index;
                        root.view.press(row.index);
                    }
                }
            }
        }
    }

    // ---- How long it has been on, and the battery round it ----------------------------
    Item {
        x: root.width - Math.round(120 * root.k) - width
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(480 * root.k)
        height: width

        Blossom {
            anchors.centerIn: parent
            width: Math.round(400 * root.k)
            height: width
            pitch: width / 50
            level: 0.13
        }
        DotRing {
            anchors.fill: parent
            count: 60
            dot: 5 * root.k
            off: "#3a3a3a"
            value: root.hasBattery ? root.battery : 1
        }
        Column {
            anchors.centerIn: parent
            spacing: Math.round(-4 * root.k)

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Up for"
                font.pixelSize: Math.max(13, Math.round(18 * root.k))
                color: Colors.textOnSurfaceVariant
            }
            DotText {
                centred: true
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property int minutes: Math.floor(root.view.uptime / 60)
                px: Math.round(108 * root.k)
                text: minutes >= 6000 ? Math.floor(minutes / 1440) + "d" : Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0")
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (Quickshell.env("USER") ?? "") + (root.hasBattery ? "  ·  battery " + Math.round(root.battery * 100) + "%" : "")
                font.pixelSize: Math.max(13, Math.round(18 * root.k))
                color: Colors.textOnSurfaceVariant
            }
        }
    }

    StyledText {
        visible: UpdateRun.busy
        x: Math.round(164 * root.k)
        y: Math.round(56 * root.k)
        text: "Updates are installing: Sleep, Restart and Shut down are blocked until they're done"
        role: "title"
    }

    Row {
        x: Math.round(164 * root.k)
        y: root.height - Math.round(64 * root.k)
        spacing: 34

        Repeater {
            model: [["↑ ↓", "choose"], ["1–" + root.view.actions.length, "jump"], ["Enter", "confirm"], ["Esc", "close"]]

            Row {
                required property var modelData
                spacing: 9
                StyledText { text: parent.modelData[0]; role: "title" }
                StyledText { text: parent.modelData[1]; role: "title"; color: Colors.outline }
            }
        }
    }
}
