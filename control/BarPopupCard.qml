import QtQuick
import qs.common

// The glass card of a small bar popup (the battery, the USB drives): it
// grows out of the bar item it was opened from, sits right under it (kept
// inside the screen) and shrinks back into the item when it closes, like
// the volume popup. What's inside is `body` (a Component; its implicitHeight
// sets the card's height, which eases when it changes).
// Style.panelCalm: corners radiusL, so a row 12 px in (pad) gets radiusS.
Item {
    id: root

    // The item it grows out of, in this item's (the screen's) coordinates;
    // empty: the right end of the bar.
    property rect from: Qt.rect(0, 0, 0, 0)
    property bool open: false
    property real toWidth: 320
    property Component body: null
    readonly property Item content: loader.item

    // Back in the item and hidden: the window can go now.
    readonly property bool settled: !open && t === 0
    // Closed while still growing (springs): the window keeps the keyboard
    // until it turns back (letting go pauses the animations for a couple of
    // frames; at the turn nothing moves). See MorphCard.
    readonly property bool keepKeys: !open && spring.moving && spring.velocity > 0
    readonly property bool deferKeys: open && reopening
    property bool reopening: false

    readonly property rect origin: from.width > 0 ? from
        : Qt.rect(width - Style.islandSide - 48, Style.islandTop, 40, Style.islandHeight)

    // ---- Where the card goes ----------------------------------------------------------------
    readonly property real toX: Math.max(Style.marginEdge,
        Math.min(width - toWidth - Style.marginEdge, origin.x + origin.width / 2 - toWidth / 2))
    readonly property real toY: Style.barBottom + Style.osdGap
    property real toHeight: (loader.item?.implicitHeight ?? 0) + 2 * pad
    Behavior on toHeight {
        enabled: !Style.motionSprings
        NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
    }
    // Style.motionSprings: the height glides on a stiff spring instead.
    readonly property real shownHeight: Style.motionSprings ? heightSpring.value : toHeight
    SpringValue {
        id: heightSpring
        k: Motion.springResizeK
        c: Motion.springResizeC
        epsilon: 0.25
    }
    onToHeightChanged: {
        if (!Style.motionSprings)
            return;
        if (root.t > 0)
            heightSpring.to(toHeight);
        else
            heightSpring.set(toHeight);
    }
    Component.onCompleted: heightSpring.set(toHeight)
    readonly property int pad: 12

    // 0 = the item, 1 = the card.
    property real t: 0
    onOpenChanged: {
        morph.stop();
        // Style.motionSprings: on a spring, so going back on the way turns
        // around at once (it lands in the item, never past it).
        if (Style.motionSprings) {
            if (!spring.moving && spring.value !== t)
                spring.set(t);
            if (open && t === 0)
                heightSpring.set(toHeight);
            reopening = open && spring.moving && spring.velocity < 0;
            spring.to(open ? 1 : 0);
            return;
        }
        morph.to = open ? 1 : 0;
        morph.duration = open ? Motion.morphIn : Motion.morphOut;
        morph.start();
    }
    NumberAnimation {
        id: morph
        target: root
        property: "t"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Motion.emphasized
    }
    SpringValue {
        id: spring
        k: target > 0.5 ? Motion.springMorphK : Motion.springBackK
        c: target > 0.5 ? Motion.springMorphC : Motion.springBackC
        overshoot: target > 0.5
        onValueChanged: root.t = value
        onVelocityChanged: if (velocity >= 0) root.reopening = false
    }

    function lerp(a, b) {
        return a + (b - a) * t;
    }

    // A click on the card itself must not reach the window's "outside" catcher.
    MouseArea {
        x: card.x
        y: card.y
        width: card.width
        height: card.height
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: card

        x: root.lerp(root.origin.x, root.toX)
        y: root.lerp(root.origin.y, root.toY)
        width: root.lerp(root.origin.width, root.toWidth)
        height: root.lerp(root.origin.height, root.shownHeight)
        // Fades in over the first bit, so it doesn't start as a solid pill
        // over the item.
        opacity: Math.min(1, root.t * 5)
        visible: root.t > 0

        Glass {
            anchors.fill: parent
            radius: root.lerp(root.origin.height / 2, Style.panelCalm ? Style.radiusL : Style.radiusPopup)
            color: Style.pane(Style.islandOpacity + (Style.ccOpacity - Style.islandOpacity) * Math.min(1, root.t))
        }

        // The content: clipped to the card, slides in near the end of the
        // opening and leaves first when closing (like MorphCard).
        Item {
            anchors.fill: parent
            clip: true
            readonly property bool revealed: root.open && root.t > 0.6
            opacity: revealed ? 1 : 0
            transform: Translate {
                y: parent.revealed ? 0 : 6
                Behavior on y {
                    NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: parent.revealed ? Motion.contentIn : Motion.contentOut
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: parent.revealed ? Motion.emphasizedDecel : Motion.emphasizedAccel
                }
            }

            Loader {
                id: loader
                x: root.pad
                y: root.pad
                width: root.toWidth - 2 * root.pad
                sourceComponent: root.body
            }
        }
    }
}
