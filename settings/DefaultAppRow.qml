import QtQuick
import qs.common
import qs.services

// One role of Settings → Default apps (services/DefaultApps.qml):
//   Web browser                       [Use Brave for all] [(icon) Brave  ⌄]
//   Links and web pages (or, split: which types open in which app)
// The button opens the list of apps that can do it right under the row
// (the card grows; the one in use has a check); a click picks one for
// every type of the role and the list closes. "Use X for all" shows only
// when the role is split. The Terminal row is gone when there's no
// xdg-terminals.list to write: its Sections row says shown() false (the
// Settings window leaves such a row out) and this has height 0.
// Same paddings as SettingRow; Style.panelCalm: grey fills, the accent only
// on the check.
Item {
    id: root

    readonly property bool calm: Style.panelCalm

    // The Sections.qml row: { kind: "defaultapp", role, label, desc }.
    required property var r
    readonly property var info: DefaultApps.byRole[r.role] ?? null
    readonly property bool ready: info !== null && info.ready
    // Terminal without a list: nothing to change, so no row.
    readonly property bool shown: !ready || info.available
    property bool open: false

    readonly property real headHeight: Math.max(58, texts.implicitHeight + 24)
    implicitHeight: !shown ? 0 : headHeight + (open ? list.implicitHeight + 8 : 0)
    clip: true

    Behavior on implicitHeight {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
    }

    // The page is shown: what opens what now.
    Component.onCompleted: DefaultApps.refresh()

    // A button's pill, like SettingRow's action buttons.
    component Pill: Rectangle {
        property bool hovered: false
        property bool down: false
        anchors.fill: parent
        radius: height / 2
        color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fill(hovered, down)) : Colors.secondaryContainer
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.textOnSurface
            opacity: root.calm ? 0 : parent.down ? Style.pressTint : parent.hovered ? Style.hoverTint : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        }
    }

    Column {
        id: texts
        visible: root.shown
        x: root.calm ? 16 : 18
        y: (root.headHeight - height) / 2
        width: controls.x - x - 16
        spacing: 2

        StyledText {
            width: parent.width
            text: root.r.label
            role: "title"
            elide: Text.ElideRight
        }
        StyledText {
            // A change for this row that didn't work says why, until the next one.
            readonly property bool failed: DefaultApps.problem !== "" && DefaultApps.problemRole === root.r.role
            width: parent.width
            text: failed ? DefaultApps.problem
                : root.ready && root.info.split ? root.info.detail
                : root.r.desc ?? ""
            visible: text !== ""
            role: "caption"
            color: failed ? Colors.error : Colors.textOnSurfaceVariant
            wrapMode: Text.Wrap
        }
    }

    Row {
        id: controls
        visible: root.shown
        x: root.width - width - (root.calm ? 16 : 14)
        y: (root.headHeight - height) / 2
        spacing: 8

        // Split: one app for all of its types.
        MouseArea {
            id: forAll
            objectName: "useForAll"
            visible: root.ready && root.info.split && root.info.current !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: forAllText.width + 28
            height: 32
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.open = false;
                DefaultApps.useForAll(root.r.role);
            }

            Pill {
                hovered: forAll.containsMouse
                down: forAll.pressed
            }
            StyledText {
                id: forAllText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 190)
                text: root.ready ? "Use " + root.info.name + " for all" : ""
                role: "label"
                elide: Text.ElideMiddle
                color: root.calm ? Colors.textOnSurface : Colors.textOnSecondaryContainer
            }
        }

        // The app in use now; opens the list.
        MouseArea {
            id: picker
            objectName: "picker"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(260, pickRow.implicitWidth + 24)
            height: 36
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: root.ready
            onClicked: root.open = !root.open

            Pill {
                hovered: picker.containsMouse || root.open
                down: picker.pressed
            }

            Row {
                id: pickRow
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.ready && root.info.current !== ""
                    implicitSize: 22
                    source: root.ready ? root.info.icon : ""
                    name: root.ready ? root.info.name : ""
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: root.ready && root.info.current !== "" ? 0 : 6
                    width: Math.min(implicitWidth, 260 - 24 - 22 - 8 - 8 - (root.calm ? Style.iconS : 18) - 8)
                    text: !root.ready ? "…" : root.info.current !== "" ? root.info.name : "None"
                    role: "label"
                    elide: Text.ElideRight
                    color: !root.calm ? Colors.textOnSecondaryContainer
                        : root.ready && root.info.current !== "" ? Colors.textOnSurface : Colors.textOnSurfaceVariant
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.open ? "expand_less" : "expand_more"
                    size: root.calm ? Style.iconS : 18
                    color: root.calm ? Colors.textOnSurfaceVariant : Colors.textOnSecondaryContainer
                }
            }
        }
    }

    // The apps that can do it.
    Column {
        id: list
        visible: root.shown && root.open
        x: root.calm ? 8 : 10
        y: root.headHeight
        width: root.width - x * 2

        Repeater {
            model: root.ready ? root.info.apps : []

            MouseArea {
                id: app
                required property var modelData
                required property int index
                objectName: "app:" + modelData.entry
                width: list.width
                height: 40
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.open = false;
                    if (!modelData.current)
                        DefaultApps.set(root.r.role, modelData.entry);
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.calm ? Style.radiusS : 12
                    color: Colors.textOnSurface
                    opacity: root.calm ? Style.hoverFill(app.containsMouse, app.pressed) : app.pressed ? Style.pressTint : app.containsMouse ? Style.hoverTint : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }

                AppIcon {
                    id: appIcon
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 26
                    source: app.modelData.icon
                    name: app.modelData.name
                }
                StyledText {
                    anchors.left: appIcon.right
                    anchors.leftMargin: 12
                    anchors.right: only.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: app.modelData.name
                    weight: app.modelData.current ? 650 : 500
                    elide: Text.ElideRight
                }
                StyledText {
                    id: only
                    anchors.right: check.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: app.modelData.only
                    role: "caption"
                    color: Colors.textOnSurfaceVariant
                }
                Icon {
                    id: check
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: root.calm ? Style.iconM : 20
                    color: Colors.primary
                    opacity: app.modelData.current ? 1 : 0
                }
            }
        }

        StyledText {
            visible: root.ready && root.info.apps.length === 0
            x: 8
            width: list.width - 16
            height: 40
            text: "No app here says it opens these"
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
    }
}
