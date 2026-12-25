import QtQuick
import Quickshell
import qs.common
import qs.services

// Workspaces as dots (Style.workspaceStyle "dots"): one per slot, bright
// while it has windows, faint while empty; the current one is a longer
// pill in the accent color that stretches over to the next one. Click a
// dot to go there, scroll to move left/right; hover: what's open on it.
// (bar/Workspaces.qml is the other style: numbers or app icons.)
//
// Style.workspaceElastic: the pill is drawn on its own over the dots and
// its two ends are springs: the end it moves toward is the stiff one
// (Motion.wsLead*), the other the soft one (wsTrail*), swapped when it
// turns back (each keeps its speed), so it stretches like a rubber band
// and snaps. The dots make room for it on a stiff spring of their own.
Item {
    id: root

    required property var mango     // MangoMonitor of this screen

    readonly property int activeIndex: mango.activeTag - 1
    readonly property real dot: Style.dots ? 8 : 6
    readonly property real pill: Style.dots ? 26 : 20
    readonly property real gap: Style.dots ? 9 : 6
    // Each dot sits in a cell this wide, so it's easy to hit.
    readonly property real cell: dot + gap

    // ---- Elastic pill (Style.workspaceElastic) ----------------------------------------
    readonly property bool elastic: Style.workspaceElastic
    // The slot the pill is at or going to (mango's own overview shows every
    // workspace at once, activeTag 0: it stays, and fades out).
    property int heldIndex: Math.max(0, activeIndex)
    // Which way it's going: that end leads.
    property bool rightward: true
    onActiveIndexChanged: {
        if (activeIndex < 0)
            return;
        if (activeIndex !== heldIndex)
            rightward = activeIndex > heldIndex;
        heldIndex = activeIndex;
        // At once without the knob, and on the first word from mango.
        moveTo(activeIndex, elastic && mango.started);
    }
    onElasticChanged: moveTo(heldIndex, false)
    function moveTo(i, animated) {
        for (const s of [leftEnd, rightEnd, room]) {
            if (animated)
                s.to(i);
            else
                s.set(i);
        }
    }
    // The pill's two ends and where the dots make room for it, in slots.
    SpringValue {
        id: leftEnd
        k: root.rightward ? Motion.wsTrailK : Motion.wsLeadK
        c: root.rightward ? Motion.wsTrailC : Motion.wsLeadC
        Component.onCompleted: set(root.heldIndex)
    }
    SpringValue {
        id: rightEnd
        k: root.rightward ? Motion.wsLeadK : Motion.wsTrailK
        c: root.rightward ? Motion.wsLeadC : Motion.wsTrailC
        Component.onCompleted: set(root.heldIndex)
    }
    SpringValue {
        id: room
        k: Motion.wsLeadK
        c: Motion.wsLeadC
        Component.onCompleted: set(root.heldIndex)
    }
    property real present: activeIndex >= 0 ? 1 : 0
    Behavior on present {
        enabled: root.elastic
        NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultEffects }
    }
    // The pill's ends if it rested at slot f (it may be in between).
    function pillLeft(f) {
        return gap / 2 + f * cell;
    }
    // How much of the pill's extra length cell i holds (all of it when the
    // pill rests there; two neighbours share it on the way).
    function share(i) {
        return Math.max(0, 1 - Math.abs(i - room.value)) * present;
    }
    // Always show `workspacesShown` dots, more when a later one is in use.
    readonly property int needed: {
        let n = Style.workspacesShown;
        for (const t of mango.tags)
            if (t.clients > 0 || t.active)
                n = Math.max(n, t.index);
        return n;
    }
    // Elastic: the dots the pill still reaches stay until it has left them
    // (going back from 9 to 1, the ones past 5 go as its back end passes),
    // and the row narrows with it, so it never hangs past the last dot.
    readonly property real farEnd: Math.max(leftEnd.value, rightEnd.value)
    // (Never more than mango has: the spring swings a hair past the last one.)
    readonly property int count: elastic ? Math.max(needed, Math.min(mango.tags.length || 9, Math.ceil(farEnd - 0.01) + 1)) : needed

    // The window titles on workspace `tag` (1-based), for its tip (as in
    // Workspaces.qml).
    function titlesOn(tag) {
        let list = [];
        try {
            list = JSON.parse(MangoClients.lastLine || "{}").clients ?? [];
        } catch (e) {
            return [];
        }
        return list.filter(c => c.monitor === mango.monitor && (c.tags ?? []).includes(tag) && !c.is_scratchpad && !c.is_namedscratchpad)
                   .sort((a, b) => a.id - b.id)
                   .map(c => (c.title || c.appid || "").replace(/^[·✢✳✶✻✽◐-◓⠀-⣿]+\s+(?=\S)/, ""));
    }

    // The window list (for the tips) runs while this is on the bar.
    Component.onCompleted: MangoClients.use(1)
    Component.onDestruction: MangoClients.use(-1)

    anchors.verticalCenter: parent?.verticalCenter
    implicitWidth: elastic ? Math.max(needed * cell + (pill - dot), pillLeft(farEnd) + pill + gap / 2)
                   : count * cell + (pill - dot)
    implicitHeight: Style.itemHeight

    // Scrolling anywhere on the dots; touchpads add up to one notch first.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property real sum: 0
        onWheel: wheel => {
            sum += wheel.angleDelta.y || -wheel.angleDelta.x;
            if (sum >= 120) {
                root.mango.viewLeft();
                sum = 0;
            } else if (sum <= -120) {
                root.mango.viewRight();
                sum = 0;
            }
        }
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        x: root.gap / 2

        Repeater {
            model: root.count

            Item {
                id: cellItem

                required property int index
                readonly property var tag: root.mango.tags[index]
                readonly property bool active: index === root.activeIndex
                readonly property bool busy: (tag?.clients ?? 0) > 0
                readonly property bool urgent: tag?.urgent ?? false

                width: root.elastic ? root.dot + root.gap + (root.pill - root.dot) * root.share(index)
                     : (active ? root.pill : root.dot) + root.gap
                height: root.implicitHeight

                Behavior on width {
                    enabled: !root.elastic
                    NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    // Elastic: always a dot, in the middle of its room (the
                    // pill is drawn over it).
                    x: root.elastic ? (parent.width - root.gap - root.dot) / 2 : 0
                    width: root.elastic ? root.dot : parent.width - root.gap
                    height: root.dot
                    radius: root.dot / 2
                    readonly property bool lit: cellItem.active && !root.elastic
                    color: lit ? Colors.primary : cellItem.urgent ? Colors.error : Colors.textOnSurface
                    opacity: lit || cellItem.urgent ? 1 : cellItem.busy ? (Style.dots ? 0.56 : 0.85) : Style.dots ? 0.2 : 0.28

                    Behavior on color { ColorAnimation { duration: Motion.normal } }
                    Behavior on opacity { NumberAnimation { duration: Motion.normal } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.mango.view(cellItem.index + 1)
                }

                // Its tip: the workspace, its keys, what's open on it.
                TipArea {
                    id: cellTip
                    tip: "Workspace " + (cellItem.index + 1)
                    tipShortcut: "func:view," + (cellItem.index + 1)
                    tipDetail: {
                        if (Tooltips.source !== cellTip)
                            return "";
                        const titles = root.titlesOn(cellItem.index + 1);
                        const n = cellItem.tag?.clients ?? titles.length;
                        if (titles.length === 0)
                            return n > 0 ? n + (n === 1 ? " window" : " windows") : "Empty";
                        const shown = titles.slice(0, 6);
                        return shown.join("\n") + (titles.length > 6 ? "\n+" + (titles.length - 6) + " more" : "");
                    }
                }
            }
        }
    }

    // The elastic pill: from the back end to the front end.
    Rectangle {
        visible: root.elastic && opacity > 0
        anchors.verticalCenter: parent.verticalCenter
        x: root.pillLeft(Math.min(leftEnd.value, rightEnd.value))
        width: root.pillLeft(Math.max(leftEnd.value, rightEnd.value)) + root.pill - x
        height: root.dot
        radius: root.dot / 2
        color: Colors.primary
        opacity: root.present
    }
}
