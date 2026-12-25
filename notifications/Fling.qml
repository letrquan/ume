import QtQuick
import qs.common

// Throwing a notification card away (Style.notifFling). Drag it sideways
// with the touchpad, the mouse, a finger or the pen and it follows; let go
// past Motion.flingDistance, or faster than Motion.flingSpeed, and it flies
// off the way it was thrown, starting at the hand's speed (`thrown`);
// otherwise it springs back, with that speed. The springs are the demo's
// (Motion.flingOut*, Motion.flingBack*).
//
// Put it in the item that stays where it is (the card) and move what
// slides by `offset` (a Translate), tilted by `tilt` and faded by `fade`.
// A press on one of the `keepOff` items (its buttons, its reply field, its
// menu) never becomes a throw: they keep their clicks, and selecting text
// in the field still works. `blocked`: the list is scrolling.
// throwAway() does the same as a throw (the × button).
DragHandler {
    id: root

    // The gesture is on (the drawing follows offset either way).
    property bool on: true
    property bool blocked: false
    property var keepOff: []
    // How wide the card is: it flies past that to be gone.
    property real span: 400

    readonly property real offset: slide.value
    readonly property real tilt: offset * Motion.flingTilt
    readonly property real fade: Math.max(0, 1 - Math.abs(offset) / Motion.flingFade)
    // Thrown (−1 left, 1 right; 0 = still here).
    property int thrownDir: 0
    readonly property bool gone: thrownDir !== 0

    signal thrown(int dir)

    target: null
    enabled: Style.notifFling && on && !blocked && !gone
    yAxis.enabled: false
    // A press on a keepOff item: this gesture never gets far enough to be
    // a drag. (Ancestors' single-point handlers never see a press a button
    // has taken, so it's decided here, where the press arrives anyway.)
    property bool keptOff: false
    dragThreshold: keptOff ? 30000 : 8    // (it's a 16-bit number: 100000 wraps round)
    onGrabChanged: (transition, point) => {
        if (transition === PointerDevice.GrabPassive)
            keptOff = within(keepOff, point.scenePosition);
    }
    function within(items: var, scene: point): bool {
        for (const i of items) {
            if (!i || !i.visible || i.width <= 0 || i.height <= 0)
                continue;
            const p = i.mapFromItem(null, scene.x, scene.y);
            if (p.x >= 0 && p.y >= 0 && p.x <= i.width && p.y <= i.height)
                return true;
        }
        return false;
    }
    // Once it has the drag, the list (or a button) can't take it back.
    grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType

    property SpringValue slide: SpringValue {
        k: Motion.flingBackK
        c: Motion.flingBackC
        epsilon: 0.05
    }

    // The hand's speed when it lets go.
    property HandSpeed hand: HandSpeed {}
    property real startOffset: 0

    onActiveChanged: {
        if (active) {
            startOffset = slide.value;
            slide.set(startOffset);
            hand.reset();
            hand.add(activeTranslation.x, 0);
        } else {
            release();
        }
    }
    onCentroidChanged: {
        if (!active)
            return;
        slide.set(startOffset + activeTranslation.x);
        hand.add(activeTranslation.x, 0);
    }
    onCanceled: if (!gone) back(0)

    function release() {
        const speed = hand.speed().x;
        const x = slide.value;
        if (Math.abs(speed) > Motion.flingSpeed)
            throwAway(Math.sign(speed), speed);
        else if (Math.abs(x) > Motion.flingDistance)
            throwAway(Math.sign(x), speed);
        else
            back(speed);
    }

    // Off it goes (dir −1 / 1), starting at `speed` px/s.
    function throwAway(dir: int, speed: real) {
        if (gone)
            return;
        thrownDir = dir;
        slide.k = Motion.flingOutK;
        slide.c = Motion.flingOutC;
        slide.to(dir * (span + 60), speed);
        thrown(dir);
    }

    function back(speed: real) {
        slide.k = Motion.flingBackK;
        slide.c = Motion.flingBackC;
        slide.to(0, speed);
    }

    // Here again, at rest (the card now shows another notification).
    function reset() {
        thrownDir = 0;
        slide.k = Motion.flingBackK;
        slide.c = Motion.flingBackC;
        slide.set(0);
    }
}
