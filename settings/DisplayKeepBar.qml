import QtQuick
import qs.common
import qs.services

// Settings › Displays: after a screen changes, this rises at the bottom of
// the window, like GNOME's:
//   ╭─────────────────────────────────────────────────────────────╮
//   │ Keep these display settings?               ( Revert ) (Keep) │
//   │ Back to the old ones in 12 s                                 │
//   ╰─────────────────────────────────────────────────────────────╯
// Keep saves them (Displays.keep), Revert or 15 s without an answer puts the
// old ones back (Displays.revert). Over every page, so it's seen wherever
// the window is scrolled.
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    readonly property bool shown: Displays.pending

    height: 68
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    transform: Translate {
        y: root.shown ? 0 : 24
        Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel } }
    }
    Behavior on opacity { NumberAnimation { duration: Motion.fast } }

    // Clicks stay on the bar.
    MouseArea {
        anchors.fill: parent
    }

    Glass {
        anchors.fill: parent
        radius: root.calm ? Style.radiusL : height / 2
        color: Style.alpha(Colors.surfaceContainerHigh, 0.94)
    }

    Column {
        anchors.left: parent.left
        anchors.leftMargin: 22
        anchors.right: buttons.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: "Keep these display settings?"
            role: "title"
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            text: "Back to the old ones in " + Displays.secondsLeft + " s"
            role: "caption"
            font.features: ({ "tnum": 1 })
            color: Colors.textOnSurfaceVariant
        }
    }

    Row {
        id: buttons
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Repeater {
            model: [{ id: "revert", label: "Revert" }, { id: "keep", label: "Keep" }]

            MouseArea {
                id: button
                required property var modelData
                readonly property bool main: modelData.id === "keep"
                objectName: "displays-" + modelData.id

                width: label.implicitWidth + 32
                height: 34
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: main ? Displays.keep() : Displays.revert()

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    // Keep is the main button: the accent.
                    color: button.main ? Colors.primary : Style.alpha(Colors.textOnSurface, Style.fill(button.containsMouse, button.pressed))

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colors.textOnPrimary
                        opacity: button.main ? (button.pressed ? Style.pressTint : button.containsMouse ? Style.hoverTint : 0) : 0
                    }
                }
                StyledText {
                    id: label
                    anchors.centerIn: parent
                    text: button.modelData.label
                    role: "label"
                    color: button.main ? Colors.textOnPrimary : Colors.textOnSurface
                }
            }
        }
    }
}
