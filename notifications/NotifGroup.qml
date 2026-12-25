import QtQuick
import Quickshell
import qs.common
import qs.services

// One app's notifications in the list (Style.notifGroupByApp).
//   (icon) Discord  3                      ⌄  ✕
//   ╭ newest card ──────────────────────────────╮
//   ╰───────────────────────────────────────────╯
//     ╰─────────── the others, peeking ───────╯
// Click the header (or the peeking edges) to see them all; ✕ clears the
// app's notifications; right-click: mute the app, or list only (RuleMenu).
// Style.notifFling: throw a card away (Fling.qml); folded, the whole group
// goes, as its ✕ does; the cards below move up on springs (FlipY).
// Just one: only its card, as before.
// Style.panelCalm: a grey count; the header's icon and ✕ line up with the
// cards' picture and ✕.
Item {
    id: root

    readonly property bool calm: Style.panelCalm

    // [{ id, app, entries }] from Notifs.groups; null once the app's last
    // one is gone (the row then fades out still showing it).
    required property var group
    property var lastEntries: []
    property string lastApp: ""
    onGroupChanged: remember()
    Component.onCompleted: remember()
    function remember() {
        if (!group)
            return;
        lastEntries = group.entries;
        lastApp = group.app;
    }
    readonly property var entries: group?.entries ?? lastEntries
    readonly property bool many: entries.length > 1
    property bool expanded: false
    // The other cards are only made once the group is first unfolded
    // (then kept, so folding can still animate): with a long list, making
    // every folded card up front stalled the panel's opening.
    property bool unfolded: false
    onExpandedChanged: if (expanded) unfolded = true
    onManyChanged: if (!many) {
        expanded = false;
        menuOpen = false;
    }
    // The header's right-click menu is open.
    property bool menuOpen: false

    implicitHeight: collapsed ? 1 : column.implicitHeight

    // ---- Fling (Style.notifFling) ----------------------------------------------
    // The list scrolling: no throw starts (a long scroll drifting sideways
    // would otherwise grab a card).
    readonly property bool listBusy: ListView.view ? ListView.view.dragging || ListView.view.flicking : false
    // This row moving up in the list (CenterPanel starts it, or a row above
    // closing its slot: flipBelow).
    property FlipY flip: FlipY {
        item: root
    }
    transform: Translate {
        y: root.flip.offset
    }
    // Thrown, its slot closes while it flies on (1 px high, still drawn):
    // the rows below move up under it, one after the other. (Not 0: the
    // list takes a row of no height at the top as above the view, and on
    // removing it shifts its origin instead of moving the rows up.)
    property bool collapsed: false
    function makeRoom() {
        flipRowsBelow(0);
        collapsed = true;
    }
    // The rows under this one: kept where they are now, then (`base`
    // steps later, one step each) on their springs to wherever they go.
    function flipRowsBelow(base: int) {
        const view = root.ListView.view;
        if (!view)
            return;
        const below = view.contentItem.children.filter(i => i !== root && i.visible && i.flip !== undefined && i.y > root.y)
            .sort((a, b) => a.y - b.y);
        below.forEach((row, k) => row.flip.from(Motion.flingStagger * (base + k)));
    }
    // A card of the open group going: the group's height follows at once
    // (no curve, no clipping) while everything moves on springs.
    property bool settling: false
    Timer {
        id: settled
        interval: 800
        onTriggered: root.settling = false
    }
    function cardGoing(cardY: real, base: int) {
        const under = rest.children.filter(c => c.flip !== undefined && c.visible && c.y > cardY).length;
        armFlip(cardY, base);
        // (The newest going: the next one comes up in its place, then the
        // rest of the group, then the rows; a card inside: those under it.)
        flipRowsBelow(under);
        settling = true;
        settled.restart();
    }
    // Folded with others: the drag throws the whole group (gone like its ✕).
    readonly property bool folded: many && !expanded
    Fling {
        id: groupFling
        span: root.width
        on: root.folded
        blocked: root.listBusy
        keepOff: [headerButtons, groupMenu].concat(newest.item?.keepOff ?? [])
        onThrown: groupRoom.restart()
        onFadeChanged: if (gone && fade <= 0.02) Qt.callLater(root.leaveGroup)
    }
    Timer {
        id: groupRoom
        interval: Motion.flingLeaveDelay
        onTriggered: root.makeRoom()
    }
    Timer {
        running: groupFling.gone && !root.groupLeft
        interval: 900
        onTriggered: root.leaveGroup()
    }
    property bool groupLeft: false
    function leaveGroup() {
        if (groupLeft)
            return;
        groupLeft = true;
        Notifs.dismissApp(root.group?.app ?? root.lastApp);
    }
    // A card of this open group is going: the ones under it move up on
    // springs, one after the other (restFlip below): those below `fromY`,
    // `base` steps late.
    property bool flipArmed: false
    property int flipBase: 0
    property real flipFromY: -1
    function armFlip(fromY: real, base: int) {
        flipFromY = fromY;
        flipBase = base;
        flipArmed = true;
        disarm.restart();
    }
    Timer {
        id: disarm
        interval: 200
        onTriggered: root.flipArmed = false
    }

    Column {
        id: column
        width: parent.width
        spacing: 0
        opacity: groupFling.fade
        rotation: groupFling.tilt
        transform: Translate {
            x: groupFling.offset
        }

        // ---- Header (only for a group) -------------------------------------------
        MouseArea {
            id: header
            visible: root.many
            width: parent.width
            height: 34
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded

            // Right-click; keeps the click (see NotifCard). On an Item of its
            // own: a handler on the MouseArea itself would make it take every
            // button (a right-click would also fold / unfold).
            Item {
                anchors.fill: parent
                TapHandler {
                    gesturePolicy: TapHandler.WithinBounds
                    acceptedButtons: Qt.RightButton
                    onTapped: root.menuOpen = !root.menuOpen
                }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: root.calm ? 12 : 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20

                    AppIcon {
                        id: appIcon
                        anchors.fill: parent
                        source: root.entries[0]?.icon ?? ""
                        name: root.group?.app ?? root.lastApp
                        visible: source !== ""
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: !appIcon.visible
                        name: "notifications"
                        size: root.calm ? Style.iconS : 18
                        color: Colors.textOnSurfaceVariant
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.group?.app ?? root.lastApp
                    weight: 650
                    role: "body"
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(height, count.implicitWidth + 10)
                    height: 18
                    radius: 9
                    color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fillHover) : Colors.secondaryContainer

                    StyledText {
                        id: count
                        anchors.centerIn: parent
                        text: root.entries.length
                        role: "micro"
                        color: root.calm ? Colors.textOnSurfaceVariant : Colors.textOnSecondaryContainer
                    }
                }
            }

            Row {
                id: headerButtons
                anchors.right: parent.right
                anchors.rightMargin: root.calm ? 10 : 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Clickable {
                    implicitHeight: 28
                    padding: 4
                    onClicked: root.expanded = !root.expanded

                    Icon {
                        name: "expand_more"
                        size: 20
                        color: Colors.textOnSurfaceVariant
                        rotation: root.expanded ? 180 : 0
                        Behavior on rotation {
                            NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
                        }
                    }
                }

                // Clear this app's notifications.
                Clickable {
                    implicitHeight: 28
                    padding: 4
                    onClicked: Notifs.dismissApp(root.group?.app ?? root.lastApp)

                    Icon {
                        name: "close"
                        size: root.calm ? Style.iconS : 18
                        color: Colors.textOnSurfaceVariant
                    }
                }
            }
        }

        // ---- The header's right-click menu ----------------------------------------------
        Item {
            width: parent.width
            height: root.menuOpen && root.many ? groupMenu.implicitHeight + 10 : 0
            clip: true
            visible: height > 0

            Behavior on height {
                NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
            }

            RuleMenu {
                id: groupMenu
                calm: root.calm
                x: root.calm ? 12 : 6
                width: parent.width - x * 2
                app: root.group?.app ?? root.lastApp
                opacity: root.menuOpen ? 1 : 0
                onDone: root.menuOpen = false
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            }
        }

        // ---- The newest -----------------------------------------------------------
        Loader {
            id: newest
            width: parent.width
            active: root.entries.length > 0
            sourceComponent: NotifCard {
                entry: root.entries[0]
                flipItem: newest
                flingSelf: !root.folded
                listBusy: root.listBusy
                // Alone: its row closes. With others it stays, showing the
                // next one once it's gone.
                onRoomTime: if (!root.many) root.makeRoom()
                onLeaving: {
                    if (!root.many)
                        return;
                    const next = root.expanded ? rest.children.find(c => c.flip !== undefined && c.visible) : null;
                    riseFrom = next ? next.mapToItem(null, 0, 0).y : NaN;
                    root.cardGoing(-1, 1);
                }
            }
        }

        // ---- The others, peeking out while folded --------------------------------------
        Item {
            width: parent.width
            height: root.many && !root.expanded ? 6 * Math.min(2, root.entries.length - 1) : 0
            visible: height > 0

            Behavior on height {
                NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
            }

            Repeater {
                model: Math.max(0, Math.min(2, root.entries.length - 1))

                Rectangle {
                    required property int index
                    x: 12 * (index + 1)
                    y: 6 * index - 2
                    z: -index
                    width: parent.width - 24 * (index + 1)
                    height: 8
                    radius: 4
                    color: Style.alpha(Colors.surfaceContainerHigh, 0.85 - index * 0.25)
                    border.width: 1
                    border.color: Style.islandBorder
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = true
            }
        }

        // ---- The others, unfolded -----------------------------------------------------------
        Item {
            width: parent.width
            height: root.expanded ? rest.implicitHeight : 0
            clip: !root.settling
            visible: height > 0

            Behavior on height {
                enabled: !root.settling
                NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            }

            Column {
                id: rest
                width: parent.width
                topPadding: 8
                spacing: 8
                opacity: root.expanded ? 1 : 0

                // Style.notifFling, while a card of the group goes: the
                // ones under it move up on springs, one after the other
                // (FlipY; the y animation of 0 ms only keeps the card at its
                // old place until the script has seen it).
                move: Style.notifFling && root.flipArmed ? restFlip : null
                property Transition restFlip: Transition {
                    id: restFlipT
                    SequentialAnimation {
                        ScriptAction {
                            script: {
                                const card = restFlipT.ViewTransition.item;
                                const rank = rest.children.filter(c => c.flip !== undefined && c.visible
                                                                  && c.y > root.flipFromY && c.y < card.y).length;
                                card.flip.from(Motion.flingStagger * (root.flipBase + rank));
                            }
                        }
                        NumberAnimation { property: "y"; duration: 0 }
                    }
                }

                Behavior on opacity { NumberAnimation { duration: Motion.normal } }

                Repeater {
                    model: ScriptModel {
                        values: root.many && root.unfolded ? root.entries.slice(1) : []
                    }

                    NotifCard {
                        required property var modelData
                        width: rest.width
                        entry: modelData
                        listBusy: root.listBusy
                        // Its slot in the open group closes while it flies.
                        onRoomTime: {
                            root.cardGoing(y, 0);
                            collapsed = true;
                        }
                        onLeaving: root.cardGoing(y, 0)
                    }
                }
            }
        }
    }
}
