import QtQuick
import Quickshell.Widgets
import qs.common

// One launcher result: an app or file icon (or a shape with a glyph for
// the calculator, web, action and hint rows), the name, and a quiet
// description (a file's folder; a window's app and workspace). A selected
// app shows "→ Actions": its menu (AppMenu), also on a right click or a
// long press. The first row of a group can carry its heading above it
// (Style.launcherHeadings).
Item {
    id: root

    required property var modelData
    required property int index
    property bool selected: false
    // The "→ Actions" chip (the launcher decides: selected apps).
    property bool actionsHint: false
    // Style.launcherCalm: no accent on the selected row; the launcher
    // decides which second lines help.
    property bool calm: false
    property bool showSubtitle: true
    // "Windows" over the row (the first of its group); "" = none.
    property string heading: ""
    property real headingSize: 26
    readonly property real headingHeight: heading !== "" ? headingSize : 0

    signal hoveredRow(int index)
    signal chosen(int index)
    signal menuRequested(int index)

    readonly property bool isApp: modelData.kind === "app" || modelData.kind === "file" || modelData.kind === "window"
    readonly property bool isHint: modelData.kind === "hint"

    width: ListView.view?.width ?? 0
    height: Style.launcherRowHeight + headingHeight

    // Like the calm look's "Suggested".
    StyledText {
        x: 12
        height: root.headingHeight
        verticalAlignment: Text.AlignVCenter
        visible: root.heading !== ""
        text: root.heading
        role: "caption"
        weight: 600
        color: Colors.textOnSurfaceVariant
    }

    // The row itself, under its heading.
    Item {
        y: root.headingHeight
        width: root.width
        height: Style.launcherRowHeight

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: root.isHint ? Qt.ArrowCursor : Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // Only a real mouse move selects, so scrolling with the keys
            // doesn't fight a still cursor.
            onPositionChanged: root.hoveredRow(root.index)
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    if (root.modelData.kind === "app")
                        root.menuRequested(root.index);
                } else {
                    root.chosen(root.index);
                }
            }
            onPressAndHold: mouse => {
                if (root.modelData.kind === "app")
                    root.menuRequested(root.index);
            }
        }

        // "→ Actions": the key that opens the app's menu.
        Row {
            id: chip
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            opacity: root.actionsHint ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 18
                radius: 5
                color: "transparent"
                border.width: 1
                border.color: Style.alpha(Colors.textOnSurface, 0.22)

                StyledText {
                    anchors.centerIn: parent
                    text: "→"
                    role: "micro"
                    color: root.calm ? Colors.textOnSurfaceVariant : Colors.primary
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Actions"
                role: "caption"
                color: Colors.textOnSurfaceVariant
            }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12 + (root.actionsHint ? chip.implicitWidth + 10 : 0)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            // An app icon on a tile gets a slightly bigger box, so the icon
            // itself stays about as big as a bare one.
            Item {
                id: iconBox
                anchors.verticalCenter: parent.verticalCenter
                width: Style.appIconStyle === "plain" ? 32 : 36
                height: width

                // Apps on their tile (a letter when the icon is missing); files
                // keep their type's icon (it has its own fallback).
                AppIcon {
                    readonly property bool app: root.modelData.kind === "app" || root.modelData.kind === "window"
                    anchors.fill: parent
                    visible: app
                    source: app ? root.modelData.icon : ""
                    name: app ? root.modelData.appName ?? root.modelData.title : ""
                    appId: app ? root.modelData.entry?.id ?? "" : ""
                    categories: app ? root.modelData.entry?.categories ?? [] : []
                    monoFill: 0.7
                }
                IconImage {
                    anchors.fill: parent
                    visible: root.modelData.kind === "file"
                    source: root.modelData.kind === "file" ? root.modelData.icon : ""
                    asynchronous: true
                }

                Shape {
                    anchors.fill: parent
                    visible: !root.isApp && !Style.dots
                    shape: root.modelData.kind === "calc" ? "Cookie4Sided" : "Cookie9Sided"
                    color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fillHover)
                         : root.selected ? Colors.primary : Colors.secondaryContainer
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                }
                Icon {
                    anchors.centerIn: parent
                    visible: !root.isApp
                    name: root.modelData.icon ?? ""
                    size: Style.dots ? 24 : 18
                    color: root.calm ? Colors.textOnSurface
                         : root.selected ? Colors.textOnPrimary : Colors.textOnSecondaryContainer
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - iconBox.width - 12 - (sub.visible ? sub.width + 12 : 0))
                text: root.modelData.title
                role: root.modelData.kind === "calc" ? "headline" : "title"
                color: root.isHint ? Colors.textOnSurfaceVariant : root.selected && !root.calm ? Colors.primary : Colors.textOnSurface
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                elide: Text.ElideRight
            }

            StyledText {
                id: sub
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, (parent.width - iconBox.width - 12) * 0.55)
                text: root.modelData.subtitle
                role: "caption"
                color: Colors.textOnSurfaceVariant
                // A folder path keeps its start and its end.
                elide: root.modelData.kind === "file" ? Text.ElideMiddle : Text.ElideRight
                visible: text !== "" && root.showSubtitle
            }
        }
    }
}
