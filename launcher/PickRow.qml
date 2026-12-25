import QtQuick
import qs.common

// One row of `mine pick`'s list (PickList.qml), drawn like the launcher's
// own rows (ResultRow.qml): the line's text, an icon when the list has an
// icon column (on the app tile, a letter if it's missing), and with --multi
// a ring in front that fills with a check once the row is marked. The hint
// row ("Enter uses …") has a shape with a glyph, like the launcher's.
Item {
    id: root

    property string title: ""
    property string icon: ""
    property bool showIcon: false
    property bool multi: false
    property bool marked: false
    property bool selected: false
    property bool calm: false
    // The quiet row when nothing matches.
    property bool hint: false
    property string hintIcon: "keyboard_return"

    signal hoveredRow()
    signal clicked(bool ctrl)
    signal markClicked()

    height: Style.launcherRowHeight

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.hint ? Qt.ArrowCursor : Qt.PointingHandCursor
        // Only a real mouse move selects, so scrolling with the keys doesn't
        // fight a still cursor.
        onPositionChanged: if (!root.hint) root.hoveredRow()
        onClicked: mouse => {
            if (!root.hint)
                root.clicked((mouse.modifiers & Qt.ControlModifier) !== 0);
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        // --multi: the ring (a tap on it marks, for fingers: no Ctrl there).
        Item {
            id: ring
            anchors.verticalCenter: parent.verticalCenter
            visible: root.multi && !root.hint
            width: 22
            height: 22

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: root.marked ? Colors.primary : "transparent"
                border.width: root.marked ? 0 : 1.5
                border.color: Style.alpha(Colors.textOnSurface, 0.32)
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
            Icon {
                anchors.centerIn: parent
                visible: root.marked
                name: "check"
                size: 16
                color: Colors.textOnPrimary
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: root.markClicked()
            }
        }

        Item {
            id: iconBox
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showIcon || root.hint
            width: root.hint ? 36 : Style.appIconStyle === "plain" ? 32 : 36
            height: width

            AppIcon {
                anchors.fill: parent
                visible: root.showIcon && !root.hint
                source: visible ? root.icon : ""
                name: root.title
            }
            Shape {
                anchors.fill: parent
                visible: root.hint
                shape: "Cookie9Sided"
                color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fillHover) : Colors.secondaryContainer
            }
            Icon {
                anchors.centerIn: parent
                visible: root.hint
                name: root.hintIcon
                size: 18
                color: root.calm ? Colors.textOnSurface : Colors.textOnSecondaryContainer
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (ring.visible ? ring.width + 12 : 0) - (iconBox.visible ? iconBox.width + 12 : 0)
            text: root.title
            role: "title"
            color: root.hint ? Colors.textOnSurfaceVariant : root.selected && !root.calm ? Colors.primary : Colors.textOnSurface
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            elide: Text.ElideRight
        }
    }
}
