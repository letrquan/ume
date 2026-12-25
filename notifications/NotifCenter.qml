import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The list panel on one screen. The window covers the whole screen (see-
// through) so a click anywhere outside the panel closes it; Escape too.
// shell.qml creates it only while open (Notifs.centerMapped), and it never
// comes back open after a reload or restart.
// Style.motionFromSource: opened from the control center (a click on the
// bell under it), the control center's card turns into this panel: its
// glass starts as that card and carries on into the panel (MorphSwap); a
// click on the control center's button here turns it back the same way.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // Once the new window has settled (Settle), so the entry animation
    // doesn't jump over its slow first frames.
    readonly property bool open: settle.settled
    Settle { id: settle }
    readonly property bool shown: open && (Notifs.centerOpen || holding) && !handedOver


    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "mine-notification-center"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // A click outside the panel closes it (on the control center's button:
    // turns it into the control center, Style.motionFromSource).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: mouse => {
            if (Style.motionFromSource && mouse.button === Qt.LeftButton
                    && IslandState.spotAt(root.modelData.name, mouse.x, mouse.y) === "status") {
                MorphSwap.begin();
                Notifs.setCenter(false);
                ControlState.show("main", root.modelData.name);
                MorphSwap.end();
                return;
            }
            Notifs.setCenter(false);
        }
    }

    CenterPanel {
        id: panel

        x: parent.width - width - Style.marginEnds
        y: Style.barBottom + Style.osdGap
        maxHeight: root.height * 0.75
        focus: true
        Keys.onEscapePressed: Notifs.setCenter(false)

        // Turning in from another card: the glass from its shape to the panel's.
        frame: root.swapping ? Qt.rect(root.sx + (0 - root.sx) * root.q, root.sy + (0 - root.sy) * root.q,
                                       root.sw + (width - root.sw) * root.q, root.sh + (height - root.sh) * root.q)
                             : Qt.rect(0, 0, width, height)
        frameRadius: root.swapping ? root.swapFrom.radius + (panelRadius - root.swapFrom.radius) * Math.max(0, Math.min(1, root.q)) : panelRadius
        contentOpacity: root.holding || root.swapPending || (root.swapping && root.q < 0.4) ? 0 : 1
        // ...its tint from that card's to its own, so the first frame matches it.
        frameColor: {
            const own = ownGlassColor;
            if (!root.swapping)
                return own;
            const o = root.swapFrom.color;
            const u = Math.max(0, Math.min(1, root.q));
            return Qt.rgba(o.r + (own.r - o.r) * u, o.g + (own.g - o.g) * u, o.b + (own.b - o.b) * u, o.a + (own.a - o.a) * u);
        }

        transformOrigin: Item.TopRight
        opacity: root.shown ? 1 : 0
        scale: root.shown || root.swapIn ? 1 : 0.94
        transform: Translate {
            y: root.shown || root.swapIn ? 0 : -10
            Behavior on y {
                enabled: !root.swapIn
                NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
            }
        }

        Behavior on opacity {
            enabled: !root.swapIn && !root.handedOver
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultEffects }
        }
        Behavior on scale {
            enabled: !root.swapIn
            NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
        }
    }

    // ---- Turning into it, and out of it (MorphSwap, Style.motionFromSource) ------------------
    // In: the card it took over from ({x, y, w, h, radius, color}, the
    // window's coordinates) and how far from there to the panel (q).
    property var swapFrom: null
    readonly property bool swapping: swapFrom !== null
    // Came in that way: shows at once (the glass is already on screen).
    property bool swapIn: false
    // Made while a card holds for it: the list stays out from the first
    // frame (it fades in once the glass is on its way).
    property bool swapPending: false
    Component.onCompleted: if (Style.motionFromSource && MorphSwap.holders[modelData.name]) {
        swapPending = true;
        swapIn = true;
    }
    readonly property real q: qSpring.value
    readonly property real sx: swapping ? swapFrom.x - panel.x : 0
    readonly property real sy: swapping ? swapFrom.y - panel.y : 0
    readonly property real sw: swapping ? swapFrom.w : 0
    readonly property real sh: swapping ? swapFrom.h : 0
    SpringValue {
        id: qSpring
        value: 1
        target: 1
        k: Motion.springSwapK
        c: Motion.springSwapC
        onArrived: if (target === 1) {
            root.swapFrom = null;
            root.swapIn = false;
        }
    }
    onShownChanged: {
        if (!shown || !Style.motionFromSource)
            return;
        const other = MorphSwap.take(modelData.name, root);
        swapPending = false;
        if (!other || !other.holding) {
            swapIn = false;
            return;
        }
        swapFrom = other.shape(panel.parent);
        swapIn = true;
        qSpring.set(0);
        qSpring.to(1);
        other.handOver();
    }

    // Out: closed for the control center: keeps its glass (the list goes)
    // until the control center's card is on screen, then goes at once.
    property bool holding: false
    property bool handedOver: false
    Connections {
        target: Notifs
        function onCenterOpenChanged() {
            if (Notifs.centerOpen) {
                root.handedOver = false;
                return;
            }
            if (MorphSwap.switching && root.open && panel.opacity > 0.99) {
                root.holding = true;
                MorphSwap.hold(root.modelData.name, root);
                holdTimer.restart();
            }
        }
    }
    Timer {
        id: holdTimer
        interval: 450
        onTriggered: {
            if (!root.holding)
                return;
            root.holding = false;
            MorphSwap.drop(root.modelData.name, root);
            // Nobody took over: fade away the usual way (and the window then).
            Notifs.setCenter(false);
        }
    }
    function shape(into) {
        const p = panel.mapToItem(null, panel.frame.x, panel.frame.y);
        const at = into.mapFromItem(null, p.x, p.y);
        return { x: at.x, y: at.y, w: panel.frame.width, h: panel.frame.height, radius: panel.frameRadius, color: panel.glassColor };
    }
    function cancelHold() {
        if (!holding)
            return;
        holding = false;
        holdTimer.stop();
        MorphSwap.drop(modelData.name, root);
        Notifs.setCenter(false);
    }
    function handOver() {
        if (!holding)
            return;
        holding = false;
        holdTimer.stop();
        MorphSwap.drop(modelData.name, root);
        release.restart();
    }
    Timer {
        id: release
        interval: 34
        onTriggered: if (!Notifs.centerOpen) root.handedOver = true
    }
}
