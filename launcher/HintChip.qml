import QtQuick
import qs.common

// A chip under the empty search field: the sign that starts a mode, and
// its name ( [:] Emoji ). A click types the sign for you.
Rectangle {
    id: root

    property string sign: ""
    property string label: ""
    property string icon: ""
    property bool clickable: true
    // Style.launcherCalm: a line of hints, not chips (no fill until hovered,
    // no icon, no accent).
    property bool quiet: false

    signal picked()

    width: line.implicitWidth + 16
    height: 28
    radius: 14
    color: Style.alpha(Colors.textOnSurface, area.containsMouse && clickable ? (quiet ? Style.fillHover : 0.12) : quiet ? 0 : 0.06)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Row {
        id: line
        anchors.centerIn: parent
        spacing: 6

        // The sign, like a key.
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.dots ? signText.implicitWidth : Math.max(18, signText.implicitWidth + 8)
            height: 18
            radius: 5
            color: "transparent"
            border.width: Style.dots ? 0 : 1
            border.color: Style.alpha(Colors.textOnSurface, 0.22)

            StyledText {
                id: signText
                anchors.centerIn: parent
                text: root.sign
                role: "micro"
                color: Style.dots ? Colors.textOnSurface : root.quiet ? Colors.textOnSurfaceVariant : Colors.primary
            }
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.quiet
            name: root.icon
            size: 15
            color: Colors.textOnSurfaceVariant
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            role: "label"
            color: Colors.textOnSurfaceVariant
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: root.picked()
    }
}
