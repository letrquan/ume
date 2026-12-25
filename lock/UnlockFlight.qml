import QtQuick
import qs.common

// The unlock morph's flight (Style.unlockMorph): once you're in, never
// before, the lock's big time shrinks and flies to the bar clock's place
// (`target`, from the shell: lock.qml reads $XDG_RUNTIME_DIR/
// mine-bar-clock.json), turning on the way into the bar's own digits
// (common/ClockDigits.qml, drawn exactly like the bar's), on the motion
// demo's spring (Motion.springUnlockK/C). When it's there to under a pixel
// and nearly still, it's put exactly there for a frame and `landed` goes
// off: lock.qml lets go of the session then, and the shell's bar clock is
// in that very spot (services/UnlockMorph.qml).
// The big time is a picture of the style's own (`source`, hidden meanwhile),
// so both styles fly the same way. Until start() this draws nothing.
// startIn(): the same way back as the lock comes up (the mac style): from
// the bar's clock down to the big time, which shows itself again then.
Item {
    id: root

    property Item source: null          // the style's big time
    property var target: null           // [x, y, w, h] on the screen (= here: the lock covers it)
    property date now: new Date()
    property bool started: false
    property bool done: false
    property bool reverse: false
    signal landed()

    property rect from: Qt.rect(0, 0, 0, 0)

    function start() {
        return go(false);
    }
    function startIn() {
        return go(true);
    }
    function go(back) {
        // In before the way in is over (the grace, a quick password): it
        // turns round on the way, keeping its speed.
        if (started && reverse && !back && !done) {
            reverse = false;
            flight.to(1);
            return true;
        }
        if (started || !source || !target || source.width <= 0 || source.height <= 0)
            return false;
        const p = source.mapToItem(root, 0, 0);
        from = Qt.rect(p.x, p.y, source.width, source.height);
        reverse = back;
        done = false;
        started = true;
        flight.set(back ? 1 : 0);
        flight.to(back ? 0 : 1);
        return true;
    }

    SpringValue {
        id: flight
        k: Motion.springUnlockK
        c: Motion.springUnlockC
        onValueChanged: {
            const end = root.reverse ? 0 : 1;
            if (!root.started || root.done || Math.abs(end - value) > 0.004 || Math.abs(velocity) > 0.08)
                return;
            root.done = true;
            set(end);
            if (root.reverse)
                root.started = false;   // the big time shows itself again
            else
                settle.start();
        }
    }
    // One frame in the exact place, then let go.
    Timer {
        id: settle
        interval: 34
        onTriggered: root.landed()
    }

    readonly property real t: flight.value
    function lerp(a, b, x) {
        return a + (b - a) * x;
    }
    function smooth(x) {
        const k = Math.max(0, Math.min(1, x));
        return k * k * (3 - 2 * k);
    }
    // Where the time's middle is, and how much smaller than at the start.
    readonly property real tw: target ? target[2] : 1
    readonly property real th: target ? target[3] : 1
    readonly property real cx: lerp(from.x + from.width / 2, target ? target[0] + tw / 2 : 0, t)
    readonly property real cy: lerp(from.y + from.height / 2, target ? target[1] + th / 2 : 0, t)
    // Even steps of size (a zoom feels even that way), and never past the
    // bar's size when the spring swings a little past the end: a 2 % swing
    // there would make the digits 17 % too small for a moment.
    readonly property real shrink: Math.pow(th / Math.max(1, from.height), Math.max(0, Math.min(1, t)))
    // The big time gives way to the bar's digits halfway.
    readonly property real handover: smooth((t - 0.35) / 0.4)

    ShaderEffectSource {
        id: picture
        visible: root.started && opacity > 0
        sourceItem: root.started ? root.source : null
        hideSource: root.started
        live: false
        mipmap: true
        smooth: true
        width: root.from.width * root.shrink
        height: root.from.height * root.shrink
        x: root.cx - width / 2
        y: root.cy - height / 2
        opacity: 1 - root.handover
    }

    ClockDigits {
        id: digits
        visible: root.started
        now: root.now
        opacity: root.handover
        // At the end exactly the bar's place and size (no scaling at all).
        x: root.done && !root.reverse ? root.target[0] : root.cx - width / 2
        y: root.done && !root.reverse ? root.target[1] : root.cy - height / 2
        scale: root.done && !root.reverse ? 1 : root.shrink * root.from.height / Math.max(1, root.th)
    }
}
