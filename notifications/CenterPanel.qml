import QtQuick
import Quickshell
import qs.common
import qs.services

// The list of all notifications (opened by the bell): a header with
// do-not-disturb and clear-all, then the cards, newest first, one card per
// app (NotifGroup: click it for the rest).
// Style.panelCalm: the panel's corners radiusPanel (the cards' follow), a
// grey count, the accent only on Silent while it's on.
// Style.notifFling: a card thrown away (Fling.qml), the rows below move up
// one after the other on springs.
Item {
    id: root

    property real maxHeight: 700
    readonly property bool calm: Style.panelCalm
    readonly property int panelRadius: calm ? Style.radiusPanel : Style.notifRadius + 4

    implicitWidth: Style.notifWidth + 24
    implicitHeight: Math.min(maxHeight, header.height + 12 + body.height + 12)

    // The glass's own place, in the panel (the whole panel; turning in from
    // the control center, NotifCenter carries it from that card's shape),
    // and how much of the list shows.
    property rect frame: Qt.rect(0, 0, width, height)
    property real frameRadius: panelRadius
    property real contentOpacity: 1
    readonly property color ownGlassColor: Style.pane(Style.islandOpacity)
    property color frameColor: ownGlassColor
    readonly property color glassColor: glass.color

    // mango doesn't blur this window (it can't fade its blur): the frost
    // is the shell's own, so it comes and goes with the panel.
    WallpaperFrost {
        x: root.frame.x
        y: root.frame.y
        width: root.frame.width
        height: root.frame.height
        at: Qt.point(root.x + root.frame.x, root.y + root.frame.y)
        radius: root.frameRadius
    }
    Glass {
        id: glass
        x: root.frame.x
        y: root.frame.y
        width: root.frame.width
        height: root.frame.height
        radius: root.frameRadius
        color: root.frameColor
    }

    // Clicks on the panel stay on the panel (right-clicks too: they open a
    // card's menu, and must not reach the click-outside-closes behind).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: header
        x: 12
        y: 12
        width: parent.width - 24
        height: 32
        opacity: root.contentOpacity
        Behavior on opacity {
            enabled: root.opacity > 0.01
            NumberAnimation { duration: root.contentOpacity > 0 ? Motion.contentIn : Motion.contentOut; easing.type: Easing.BezierSpline; easing.bezierCurve: root.contentOpacity > 0 ? Motion.emphasizedDecel : Motion.emphasizedAccel }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Notifications"
                role: "title"
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: Notifs.list.length > 0
                width: Math.max(height, count.implicitWidth + 12)
                height: 20
                radius: 10
                color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fillHover) : Colors.secondaryContainer

                StyledText {
                    id: count
                    anchors.centerIn: parent
                    text: Notifs.list.length
                    role: "micro"
                    color: root.calm ? Colors.textOnSurfaceVariant : Colors.textOnSecondaryContainer
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            // Do not disturb: no popups or sound, they still land in the list.
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: dndButton.width
                height: dndButton.height

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Colors.primary
                    opacity: Notifs.dnd ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }

                Clickable {
                    id: dndButton
                    implicitHeight: 32
                    padding: 10
                    onClicked: Notifs.toggleDnd()

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "do_not_disturb_on"
                        size: root.calm ? Style.iconS : 18
                        fill: Notifs.dnd ? 1 : 0
                        color: Notifs.dnd ? Colors.textOnPrimary : Colors.textOnSurface
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Silent"
                        role: "label"
                        color: Notifs.dnd ? Colors.textOnPrimary : Colors.textOnSurface
                    }
                }
            }

            Clickable {
                implicitHeight: 32
                enabled: Notifs.list.length > 0
                opacity: enabled ? 1 : 0.4
                onClicked: Notifs.clearAll()

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "clear_all"
                    size: 20
                }
            }
        }
    }

    // Style.notifFling: the panel gets shorter only after the cards have
    // moved up (a moment later, on a spring), so it never cuts off the last
    // one on its way; it grows at once, as before.
    readonly property real bodyHeight: Notifs.list.length > 0 ? Math.min(list.contentHeight, root.maxHeight - header.height - 32) : empty.height
    SpringValue {
        id: bodySpring
        k: Motion.settleK
        c: Motion.settleC
        epsilon: 0.1
    }
    Timer {
        id: shrinkLater
        interval: Motion.flingStagger * 3
        onTriggered: bodySpring.to(root.bodyHeight)
    }
    onBodyHeightChanged: {
        if (!Style.notifFling) {
            bodySpring.set(bodyHeight);
            return;
        }
        if (bodyHeight >= bodySpring.value) {
            shrinkLater.stop();
            bodySpring.set(bodyHeight);
        } else if (!shrinkLater.running && !bodySpring.running) {
            shrinkLater.restart();
        } else if (bodySpring.running) {
            bodySpring.to(bodyHeight);
        }
    }
    Component.onCompleted: bodySpring.set(bodyHeight)

    Item {
        id: body
        x: 12
        y: header.y + header.height + 8
        width: parent.width - 24
        opacity: root.contentOpacity
        Behavior on opacity {
            enabled: root.opacity > 0.01
            NumberAnimation { duration: root.contentOpacity > 0 ? Motion.contentIn : Motion.contentOut; easing.type: Easing.BezierSpline; easing.bezierCurve: root.contentOpacity > 0 ? Motion.emphasizedDecel : Motion.emphasizedAccel }
        }
        height: Style.notifFling ? bodySpring.value : root.bodyHeight

        ListView {
            id: list
            anchors.fill: parent
            visible: Notifs.list.length > 0
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            // One row per app (or per notification, Style.notifGroupByApp
            // off), by id, so a row stays put (and open) as its app's
            // notifications come and go.
            model: ScriptModel {
                values: Notifs.groups.map(g => g.id)
            }

            delegate: NotifGroup {
                required property string modelData
                width: list.width
                group: Notifs.groups.find(g => g.id === modelData) ?? null
            }

            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: Motion.fast }
            }
            displaced: Style.notifFling ? springDisplaced : curveDisplaced
            readonly property Transition curveDisplaced: Transition {
                NumberAnimation { property: "y"; duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
                NumberAnimation { property: "opacity"; to: 1; duration: Motion.fast }
            }
            // Style.notifFling: each row below moves on a spring of its own
            // (NotifGroup's FlipY), Motion.flingStagger ms after the one
            // above. The y animation of 0 ms only keeps the row at its old
            // place until the script has seen it there.
            readonly property Transition springDisplaced: Transition {
                id: springT
                SequentialAnimation {
                    ScriptAction {
                        script: springT.ViewTransition.item.flip.from(
                            Motion.flingStagger * Math.max(0, springT.ViewTransition.index - (springT.ViewTransition.targetIndexes[0] ?? 0)))
                    }
                    NumberAnimation { property: "y"; duration: 0 }
                }
                NumberAnimation { property: "opacity"; to: 1; duration: Motion.fast }
            }
        }

        // Nothing here.
        EmptyState {
            id: empty
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Notifs.list.length === 0
            // The panel fades in once its window has settled (NotifCenter).
            active: root.opacity > 0.3
            shape: "Cookie12Sided"
            icon: Notifs.dnd ? "notifications_paused" : "done_all"
            title: "You're all caught up"
            hint: Notifs.dnd ? "Silent is on: new ones land here without a popup or sound"
                             : "New notifications show up here"
        }
    }
}
