import QtQuick

// A number that moves like a spring, shared by every motion feature (the
// press physics, the notification fling, the morphs, the workspace depth):
// `value` is pulled toward `target` by a spring of stiffness `k` and damping
// `c` on a `mass` (1: the motion demo page's numbers, see Motion.qml). It
// keeps its speed when the target changes on the way, so an interrupted
// move turns round without a stall or a jump, and it can start at a speed
// of its own (a card thrown at 1200 px/s).
//
// The motion is solved exactly (the damped spring's own formula, from where
// it is now, each frame), on the clock every NumberAnimation in the shell
// runs on, and that clock only runs while it moves: nothing runs at rest.
// (Thanks to springs' common/Spring.qml for the clock and the formula.)
//
//   to(t, v)    head for t, starting at speed v (units/s; left out: as now)
//   set(x)      be at x now, at rest, no animation
//   target: …   a binding works too (a change starts it); to() and set()
//               replace such a binding, so use one or the other
//   running     moving now; arrived() once it's there and still (or landed)
//   overshoot   false: reaching the target ends the motion right there
//   live        false: `value` simply is the target (as with
//               Style.reduceMotion): nothing moves, nothing runs
QtObject {
    id: root

    property real target: 0
    property real value: 0
    property real velocity: 0          // units per second, in and out
    property real k: 300               // stiffness
    property real c: 22                // damping
    property real mass: 1
    // There and still: closer than this, slower than 10× it per second.
    property real epsilon: 0.001
    property bool overshoot: true
    property bool live: true
    // The first value is the target itself (off: `value` as given, heading
    // for the target from there).
    property bool startAtTarget: true

    readonly property bool running: clock.running
    readonly property bool moving: running
    readonly property bool jumps: !live || Style.reduceMotion === true

    signal arrived()

    function to(t: real, v: var) {
        if (v !== undefined)
            velocity = v;
        target = t;
        if (!jumps && value === t && velocity === 0) {
            clock.stop();
            arrived();
            return;
        }
        go();
    }

    function set(x: real) {
        clock.stop();
        velocity = 0;
        value = x;
        target = x;      // (after value: nothing left to run)
    }

    // ---- Internals -------------------------------------------------------------------------
    property bool ready: false
    Component.onCompleted: {
        if (startAtTarget)
            value = target;
        ready = true;
        go();
    }
    onTargetChanged: if (ready) go()
    onJumpsChanged: if (jumps) go()

    function go() {
        if (jumps) {
            const was = clock.running || value !== target;
            clock.stop();
            velocity = 0;
            value = target;
            if (was)
                arrived();
            return;
        }
        if (value === target && velocity === 0) {
            if (clock.running) {
                clock.stop();
                arrived();
            }
            return;
        }
        if (!clock.running) {
            last = 0;
            clock.restart();
        }
    }

    // The clock: a plain animation of time (ms), so the spring steps with
    // the same frames and the same clock as every animation in the shell.
    property real now: 0
    property real last: 0
    property NumberAnimation clock: NumberAnimation {
        target: root
        property: "now"
        from: 0
        to: 600000
        duration: 600000
        // (Ten minutes on the way: carry on.)
        onFinished: if (root.value !== root.target || root.velocity !== 0) {
            root.last = 0;
            restart();
        }
    }

    onNowChanged: {
        if (!clock.running)
            return;
        const dt = (now - last) / 1000;
        last = now;
        if (dt <= 0)
            return;
        const m = Math.max(0.0001, mass);
        const kk = Math.max(0.0001, k);
        const w0 = Math.sqrt(kk / m);
        const zeta = Math.max(0, c) / (2 * Math.sqrt(kk * m));
        const d0 = value - target, v0 = velocity;
        let d = 0, v = 0;
        if (zeta < 0.9999) {
            const a = zeta * w0;
            const wd = w0 * Math.sqrt(1 - zeta * zeta);
            const e = Math.exp(-a * dt), cs = Math.cos(wd * dt), sn = Math.sin(wd * dt);
            d = e * (d0 * cs + (v0 + a * d0) / wd * sn);
            v = e * (v0 * cs - (a * v0 + w0 * w0 * d0) / wd * sn);
        } else if (zeta > 1.0001) {
            const s = w0 * Math.sqrt(zeta * zeta - 1);
            const r1 = -zeta * w0 + s, r2 = -zeta * w0 - s;
            const c2 = (v0 - r1 * d0) / (r2 - r1), c1 = d0 - c2;
            const e1 = Math.exp(r1 * dt), e2 = Math.exp(r2 * dt);
            d = c1 * e1 + c2 * e2;
            v = r1 * c1 * e1 + r2 * c2 * e2;
        } else {
            const e = Math.exp(-w0 * dt), b = v0 + w0 * d0;
            d = e * (d0 + b * dt);
            v = e * (v0 - w0 * b * dt);
        }
        // Landed (no swinging past), or there and still.
        const landed = !overshoot && ((d0 > 0 && d <= 0) || (d0 < 0 && d >= 0));
        if (landed || (Math.abs(d) < epsilon && Math.abs(v) < epsilon * 10)) {
            clock.stop();
            velocity = 0;
            value = target;
            arrived();
            return;
        }
        velocity = v;
        value = target + d;
    }
}
