import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common

// A tray app's menu, drawn by the shell in the same glass as everything
// else (so the shell doesn't need Qt Widgets for "platform" menus).
// Submenus open in place with a back row; a click outside closes it.
PopupWindow {
    id: root

    required property QsMenuHandle handle

    signal dismissed()

    // Submenus opened so far; the last one is shown.
    property var stack: [handle]
    readonly property var current: stack[stack.length - 1]

    function back() {
        if (stack.length > 1)
            stack = stack.slice(0, -1);
    }

    // The window keeps one size the whole time it is open; the card grows
    // and shrinks inside it. Resizing an open popup makes Qt and Quickshell
    // both ask the compositor to move it, and when both asks land together
    // the compositor answers only the last (Quickshell's). Qt then waits
    // forever for its own answer and never draws the popup: an invisible
    // menu that still holds the click grab. The empty part lets clicks
    // through (mask).
    readonly property int frameWidth: 360
    property int frameHeight: 600
    // Where the card's middle goes, in window coordinates (set on open).
    property real cardCenter: frameWidth / 2

    color: "transparent"
    grabFocus: true
    implicitWidth: frameWidth
    implicitHeight: frameHeight
    mask: Region { item: card }
    onVisibleChanged: if (!visible) dismissed()

    QsMenuOpener {
        id: opener
        menu: root.current
    }

    Glass {
        id: card

        x: Math.max(0, Math.min(root.frameWidth - width, root.cardCenter - width / 2))
        width: Math.max(200, Math.min(root.frameWidth, rows.implicitWidth + 12))
        height: Math.min(root.frameHeight, rows.implicitHeight + 12)
        clip: true
        radius: 18
        color: Style.pane(0.92)
        opacity: 0
        Component.onCompleted: opacity = 1

        Behavior on opacity {
            NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        }

        // Right click or the back button on a submenu: one level up.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton | Qt.BackButton
            onClicked: root.back()
        }

        Column {
            id: rows
            x: 6
            y: 6
            width: card.width - 12

            TrayMenuRow {
                width: rows.width
                visible: root.stack.length > 1
                label: "Back"
                glyph: "chevron_left"
                onActivated: root.back()
            }

            Repeater {
                model: opener.children

                TrayMenuRow {
                    required property QsMenuEntry modelData

                    width: rows.width
                    separator: modelData.isSeparator
                    enabled: modelData.enabled
                    label: modelData.text
                    iconSource: modelData.icon
                    buttonType: modelData.buttonType
                    checkState: modelData.checkState
                    hasChildren: modelData.hasChildren
                    onActivated: {
                        if (modelData.hasChildren) {
                            root.stack = root.stack.concat([modelData]);
                        } else {
                            modelData.triggered();
                            root.visible = false;
                        }
                    }
                }
            }
        }
    }
}
