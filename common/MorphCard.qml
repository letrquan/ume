import QtQuick

// A glass card that grows out of an island and shrinks back into it. Used
// by the notification island and the launcher (middle island), the
// control center (right island) and the System popup (any island), so they
// all move the same way.
//
//   open:  the card appears exactly on the island (same size, same glass),
//          the island hides a frame later, then one progress value (t)
//          carries size, corners and position together to the card; the
//          content slides in near the end.
//   close: the content leaves, t carries the card back to the island's
//          size, and only when that has finished the island shows again
//          and the card hides a couple of frames later. `settled` then
//          says the window can go.
//
// Big shapes use M3's emphasized curve (smooth, no bounce), so the card
// never shrinks past the island on its way back.
//
// Style.motionSprings: t moves on a spring instead (common/SpringValue.qml):
// told to go back on the way, the card turns around at once with the speed
// it has, grows a little past its size and settles; shrinking back it
// lands in the island, never past it. A change of size while open glides
// on a stiffer spring with no swing. Content still fades on timed curves.
//
// Style.motionFromSource (`swaps`): a card that closes because another one
// opens (MorphSwap) keeps its shape; the new card starts from that shape
// and carries on into its own (q), and the old one goes once it's covered.
Item {
    id: root

    // The island it grows out of, in this item's coordinates.
    property real fromX: 0
    property real fromY: 0
    property real fromWidth: 200
    property real fromHeight: Style.islandHeight
    // Which edge stays put while growing: "center", "left" or "right".
    property string grow: "center"

    property real toWidth: 400
    property real toHeight: 200
    property real radius: 28
    property real glassOpacity: 0.84
    property color borderColor: Style.islandBorder
    property bool open: false
    // Extra vertical offset of the whole card (drag to dismiss).
    property real pullY: 0
    // The morph's curve and times. Big cards keep M3's emphasized curve; a
    // small change of size (a live activity barely wider than the island)
    // takes Motion.gentle, like the bar's own reveals.
    property var curve: Motion.emphasized
    property int durationIn: Motion.morphIn
    property int durationOut: Motion.morphOut
    // The springs (Style.motionSprings): growing, and shrinking back.
    property real springK: Motion.springMorphK
    property real springC: Motion.springMorphC
    property real springBackK: Motion.springBackK
    property real springBackC: Motion.springBackC
    // Opening from a pulled island (dragged down, the islandGestures
    // helper): the shape it's stretched to when let go, read once as `open`
    // turns on (-1 = off: from the island at rest), and its speed then (px/s
    // along the height). The card starts there, in the island's glass, and
    // carries on into its own; closing still goes back to the island at rest.
    property real openFromWidth: -1
    property real openFromHeight: -1
    property real openFromRadius: -1
    property real openVelocity: 0
    // May turn into another card, or another into it (Style.motionFromSource).
    // Only for cards in windows that cover the whole screen (they share
    // coordinates).
    property bool swaps: false
    // Hangs from the bar's lower edge (the dots look): square on top, no edge
    // line there, and it grows down out of nothing (fromHeight 0) instead of
    // standing in for an island.
    property bool hangs: false
    // A color mixed into the glass (the Now Playing card: its cover's), as
    // much as tintStrength (0 = none), growing with the card so the island
    // size is still plain glass. Only the color changes, never how
    // see-through the glass is.
    property color tint: "transparent"
    property real tintStrength: 0

    default property alias content: inner.data
    readonly property alias card: card

    // While true the bar hides the real island.
    readonly property bool covering: islandHidden
    // Content shown: from late in the opening until closing starts (taking
    // over from another card: once the shape is well on its way).
    readonly property bool revealed: open && t > 0.6 && q > 0.4
    // Fully back in the island and hidden: the window can go now.
    readonly property bool settled: !open && !cardShown
    // Closed while still growing (springs): its window keeps the keyboard
    // until the card turns back. Letting go of the keyboard pauses the
    // shell's animations for a couple of frames (the compositor's focus
    // change); at the turn nothing moves, so the pause doesn't show.
    readonly property bool keepKeys: !open && springs && !holding && cardShown && tSpring.moving && tSpring.velocity > 0
    // ...and opened again while still shrinking, it takes the keyboard once
    // it turns out again (a few frames), for the same reason.
    readonly property bool deferKeys: open && reopening
    property bool reopening: false

    // ---- Internals -------------------------------------------------------------------------
    property real t: 0                  // 0 = the island, 1 = the card
    property bool cardShown: false
    property bool islandHidden: false
    // The card's height eases on its own, so content changes glide too.
    property real targetHeight: toHeight
    Behavior on targetHeight {
        enabled: !root.springs
        NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
    }

    readonly property bool springs: Style.motionSprings

    onOpenChanged: {
        hideLate = false;
        if (!open && swaps && MorphSwap.switching && cardShown && t > 0.5 && screenName !== "") {
            // Another card is opening in its place: keep this shape (the
            // content goes) until that one is on screen.
            holding = true;
            MorphSwap.hold(screenName, root);
            holdTimer.restart();
            return;
        }
        if (open && holding)
            stopHolding();
        if (open && swaps && Style.motionFromSource && !cardShown && takeOver())
            return;
        if (open && !cardShown && openFromWidth > 0 && openFromHeight > 0) {
            openFromPull();
            return;
        }
        // Still out (shrinking back): it can't start as the other card, so
        // that one doesn't wait for it.
        if (open && swaps && cardShown) {
            const other = MorphSwap.take(screenName, root);
            if (other && other.holding)
                other.cancelHold();
        }
        if (springs) {
            morph.stop();
            if (open) {
                showCard.stop();
                cardShown = true;
                hideIsland.restart();
            }
            if (!tSpring.moving && tSpring.value !== t)
                tSpring.set(t);
            reopening = open && tSpring.moving && tSpring.velocity < 0;
            tSpring.to(open ? 1 : 0);
            return;
        }
        tSpring.set(t);
        morph.stop();
        if (open) {
            showCard.stop();
            cardShown = true;
            hideIsland.restart();       // a frame after the card is on screen
            morph.to = 1;
            morph.duration = root.durationIn;
        } else {
            morph.to = 0;
            morph.duration = root.durationOut;
        }
        morph.start();
    }

    // t at once, at rest (the spring too, so it goes on from there).
    function setT(v) {
        tSpring.set(v);
        t = v;
    }

    // Back at the island's exact size: hand over. The island comes back
    // first, the card goes a couple of frames later, so the two surfaces
    // never leave a gap between them.
    function handBack() {
        hideIsland.stop();
        root.islandHidden = false;
        showCard.restart();
    }

    NumberAnimation {
        id: morph
        target: root
        property: "t"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.curve
        onFinished: {
            if (root.open)
                return;
            root.handBack();
        }
    }

    // t on a spring (Style.motionSprings): the open pair while it grows (and
    // swings a little past), the back pair while it shrinks (lands exactly
    // on the island).
    SpringValue {
        id: tSpring
        k: target > 0.5 ? root.springK : root.springBackK
        c: target > 0.5 ? root.springC : root.springBackC
        overshoot: target > 0.5
        onValueChanged: root.t = value
        onVelocityChanged: if (velocity >= 0) root.reopening = false
        onArrived: if (!root.open && !root.holding && target === 0) root.handBack()
    }

    // Size changes while it's out, on the stiffer spring (springs only; off,
    // targetHeight's Behavior and the views' own ones do it).
    SpringValue {
        id: wSpring
        k: Motion.springResizeK
        c: Motion.springResizeC
        epsilon: 0.25
    }
    SpringValue {
        id: hSpring
        k: Motion.springResizeK
        c: Motion.springResizeC
        epsilon: 0.25
    }
    function follow(s, v) {
        if (!springs)
            return;
        if (cardShown)
            s.to(v);
        else
            s.set(v);
    }
    onToWidthChanged: follow(wSpring, toWidth)
    onToHeightChanged: follow(hSpring, toHeight)
    onCardShownChanged: if (!cardShown && springs) {
        wSpring.set(toWidth);
        hSpring.set(toHeight);
    }
    onSpringsChanged: {
        wSpring.set(toWidth);
        hSpring.set(toHeight);
    }
    Component.onCompleted: {
        wSpring.set(toWidth);
        hSpring.set(toHeight);
    }

    Timer {
        id: hideIsland
        interval: 16
        onTriggered: root.islandHidden = true
    }
    Timer {
        id: showCard
        interval: 34
        onTriggered: root.cardShown = false
    }

    // ---- Turning into another card (MorphSwap, Style.motionFromSource) ---------------------
    readonly property string screenName: Screen.name
    // Holding its shape for a card that's taking over.
    property bool holding: false
    // Taking over: the shape it started from ({x, y, w, h, radius, color},
    // in this item's coordinates) and how far it is from there to its own (q).
    property var swapFrom: null
    property real q: 1
    readonly property bool swapping: swapFrom !== null

    SpringValue {
        id: qSpring
        value: 1
        target: 1
        k: Motion.springSwapK
        c: Motion.springSwapC
        onValueChanged: root.q = value
        onArrived: if (target === 1) {
            root.swapFrom = null;
            root.fromPull = false;
        }
    }

    // Nobody took over in time: close the usual way.
    Timer {
        id: holdTimer
        interval: 450
        onTriggered: {
            if (!root.holding)
                return;
            root.stopHolding();
            if (!root.open)
                root.closeNow();
        }
    }
    function stopHolding() {
        holding = false;
        holdTimer.stop();
        MorphSwap.drop(screenName, root);
    }
    // The card opening can't take over after all: close the usual way now.
    function cancelHold() {
        if (!holding)
            return;
        stopHolding();
        if (!open)
            closeNow();
    }
    function closeNow() {
        if (springs) {
            morph.stop();
            if (!tSpring.moving && tSpring.value !== t)
                tSpring.set(t);
            tSpring.to(0);
        } else {
            tSpring.set(t);
            morph.stop();
            morph.to = 0;
            morph.duration = root.durationOut;
            morph.start();
        }
    }

    // The shape shown right now, in `into`'s coordinates (both windows
    // cover the whole screen, so their own coordinates are the screen's).
    function shape(into) {
        const p = card.mapToItem(null, 0, 0);
        const at = into.mapFromItem(null, p.x, p.y);
        return { x: at.x, y: at.y, w: card.width, h: card.height, radius: glass.radius, color: glass.color };
    }
    // The card taking over is on screen: go (a couple of frames later, so
    // there's never a frame with neither), and give the island back.
    function handOver() {
        if (!holding)
            return;
        stopHolding();
        release.restart();
    }
    Timer {
        id: release
        interval: 34
        onTriggered: {
            if (root.open)
                return;
            morph.stop();
            root.setT(0);
            hideIsland.stop();
            root.islandHidden = false;
            root.cardShown = false;
        }
    }
    // Opening while another card on this screen holds for us: start as
    // exactly that card and carry on into this one.
    function takeOver() {
        const other = MorphSwap.take(screenName, root);
        if (!other || !other.holding)
            return false;
        swapFrom = other.shape(root);
        morph.stop();
        showCard.stop();
        setT(1);
        wSpring.set(toWidth);
        hSpring.set(toHeight);
        qSpring.set(0);
        cardShown = true;
        // Out of a card over the same island (it's hidden already): cover
        // it at once, so it never shows between the two. Out of anything
        // else (the notification center): hide the island once the card is
        // nearly on it, not while it's still far away.
        const sameIsland = other.fromX === fromX && other.fromY === fromY && other.fromWidth === fromWidth;
        if (sameIsland)
            hideIsland.restart();
        else
            hideLate = true;
        qSpring.to(1);
        other.handOver();
        return true;
    }
    property bool hideLate: false
    // Started from the pulled island (its edge light comes in with q).
    property bool fromPull: false
    function openFromPull() {
        const w = openFromWidth;
        const h = openFromHeight;
        const x = grow === "right" ? fromX + fromWidth - w : grow === "left" ? fromX : fromX + fromWidth / 2 - w / 2;
        swapFrom = { x: x, y: fromY, w: w, h: h, radius: openFromRadius >= 0 ? openFromRadius : Style.islandRadius, color: islandColor };
        fromPull = true;
        morph.stop();
        showCard.stop();
        setT(1);
        wSpring.set(toWidth);
        hSpring.set(toHeight);
        qSpring.set(0);
        cardShown = true;
        hideIsland.restart();
        const room = toHeight - h;
        qSpring.to(1, room > 1 ? openVelocity / room : 0);
    }
    onQChanged: if (hideLate && q > 0.85) {
        hideLate = false;
        if (open)
            islandHidden = true;
    }

    // In one bar (Style.barJoined) a side island is a group with no glass
    // of its own; the middle one keeps its glass (Style.barCenterIsland).
    readonly property bool fromGroup: Style.barJoined && !(grow === "center" && Style.barCenterIsland)
    // ...and that one may be near-black instead of glass (Style.barIslandDark).
    readonly property bool fromDark: Style.barJoined && grow === "center" && Style.barCenterIsland && Style.barIslandDark
    // Out of a group or the dark island: no glass edge to start with.
    readonly property bool plainStart: fromGroup || fromDark
    // ...and out of the dark island it stays dark, edge and all.
    // (Style.surfaceStyle "solid": every card is, wherever it comes from.)
    readonly property bool darkCard: Style.solid || (fromDark && Style.barIslandCards)

    // Its own size when out (springs: gliding to it), and the shape it's
    // heading for: its own, or (taking over) from the other card's to its own.
    readonly property real openWidth: springs ? wSpring.value : toWidth
    readonly property real openHeight: springs ? hSpring.value : targetHeight
    readonly property real openX: grow === "right" ? fromX + fromWidth - openWidth
        : grow === "left" ? fromX : fromX + fromWidth / 2 - openWidth / 2
    readonly property real endX: swapping ? swapFrom.x + (openX - swapFrom.x) * q : openX
    readonly property real endY: swapping ? swapFrom.y + (fromY - swapFrom.y) * q : fromY
    readonly property real endWidth: swapping ? swapFrom.w + (openWidth - swapFrom.w) * q : openWidth
    readonly property real endHeight: swapping ? swapFrom.h + (openHeight - swapFrom.h) * q : openHeight

    // What it stands in for: the island's glass, or (one bar) that or the
    // group's pill (if any) over the bar's glass.
    readonly property color islandColor: {
        // The bar under it (Style.barColor) and an island's own pane: the
        // very colors bar/BarBack.qml and common/Glass.qml draw.
        const base = Style.barColor;
        const own = Style.pane(Style.islandOpacity);
        const k = fromDark ? Style.barIslandOpacity : fromGroup ? (Style.barGroups ? Style.barGroupTint : 0) : own.a;
        const top = fromDark ? Style.barIslandColor : fromGroup ? Colors.textOnSurface : own;
        const under = Style.barJoined ? base.a : 0;
        const fa = Math.max(0.001, k + under * (1 - k));
        return Qt.rgba((k * top.r + under * (1 - k) * base.r) / fa, (k * top.g + under * (1 - k) * base.g) / fa,
                       (k * top.b + under * (1 - k) * base.b) / fa, fa);
    }

    readonly property real currentWidth: fromWidth + (endWidth - fromWidth) * t
    readonly property real currentHeight: fromHeight + (endHeight - fromHeight) * t

    Item {
        id: card

        x: root.swapping ? root.fromX + (root.endX - root.fromX) * root.t
         : root.grow === "right" ? root.fromX + root.fromWidth - width
         : root.grow === "left" ? root.fromX
         : root.fromX + root.fromWidth / 2 - width / 2
        y: (root.swapping ? root.fromY + (root.endY - root.fromY) * root.t : root.fromY) + root.pullY
        width: root.currentWidth
        height: root.currentHeight
        visible: root.cardShown

        Glass {
            id: glass
            anchors.fill: parent
            radius: {
                const end = root.swapping ? root.swapFrom.radius + (root.radius - root.swapFrom.radius) * root.q : root.radius;
                return Style.islandRadius + (end - Style.islandRadius) * root.t;
            }
            topLeftRadius: root.hangs ? 0 : radius
            topRightRadius: root.hangs ? 0 : radius
            Rectangle {
                visible: root.hangs
                x: 1
                width: parent.width - 2
                height: 1
                color: glass.color
            }
            // It starts as exactly what it grows out of and gets its own
            // glass on the way; out of a group (fromGroup) that has no
            // glass edge, so the edge light comes in with it too.
            color: {
                const base = Colors.surfaceContainer;
                const s = root.tint.a > 0 ? Math.max(0, Math.min(1, root.tintStrength)) : 0;
                // Out of the dark island it stays dark (Style.barIslandCards).
                const ground = root.darkCard ? Colors.surfaceContainerLowest : base;
                let to = Qt.rgba(ground.r + (root.tint.r - ground.r) * s, ground.g + (root.tint.g - ground.g) * s,
                                 ground.b + (root.tint.b - ground.b) * s,
                                 Style.solid ? Style.solidOpacity : root.darkCard ? Style.barIslandCardOpacity : root.glassOpacity);
                // Taking over: from the other card's glass to its own.
                if (root.swapping) {
                    const o = root.swapFrom.color;
                    const u = Math.max(0, Math.min(1, root.q));
                    to = Qt.rgba(o.r + (to.r - o.r) * u, o.g + (to.g - o.g) * u, o.b + (to.b - o.b) * u, o.a + (to.a - o.a) * u);
                }
                const from = root.islandColor;
                // (A spring swings a little past 1: the color doesn't.)
                const t = Math.min(1, root.t);
                return Qt.rgba(from.r + (to.r - from.r) * t, from.g + (to.g - from.g) * t,
                               from.b + (to.b - from.b) * t, from.a + (to.a - from.a) * t);
            }
            readonly property real edge: Math.min(1, root.t) * (root.fromPull ? Math.max(0, Math.min(1, root.q)) : 1)
            rimScale: root.darkCard ? 0 : root.plainStart ? edge : 1
            border.color: {
                const to = root.darkCard && !Style.dots ? Style.alpha(root.borderColor, Math.min(root.borderColor.a, 0.06))
                    : root.borderColor;
                // Out of the dark island: from its own edge line (Style.barIslandEdge) to the card's.
                if (root.fromDark) {
                    const from = Style.barIslandEdge;
                    const u = edge;
                    return Qt.rgba(from.r + (to.r - from.r) * u, from.g + (to.g - from.g) * u,
                                   from.b + (to.b - from.b) * u, from.a + (to.a - from.a) * u);
                }
                return root.plainStart ? Style.alpha(to, to.a * edge) : to;
            }
            Behavior on border.color {
                enabled: !root.plainStart
                ColorAnimation { duration: Motion.normal }
            }
        }

        // The content: clipped to the card, slides in near the end of the
        // opening and leaves first when closing.
        Item {
            id: inner
            anchors.fill: parent
            clip: true
            opacity: root.revealed ? 1 : 0
            transform: Translate {
                y: root.revealed ? 0 : 6
                Behavior on y {
                    NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: root.revealed ? Motion.contentIn : Motion.contentOut
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.revealed ? Motion.emphasizedDecel : Motion.emphasizedAccel
                }
            }
        }
    }
}
