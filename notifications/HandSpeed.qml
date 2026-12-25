import QtQuick

// How fast the hand was moving when it let go (px/s), for the notification
// fling (Fling.qml, IslandCard's flick): from where it was over the last
// ~60 ms, so one odd event (the release right after a move, a pointer held
// at the screen's edge) can't make a spike of it, and none if it had
// stopped before letting go. Capped at 6000 px/s.
//   reset() on press, add(x, y) on every move, speed() on release
QtObject {
    property var samples: []

    function reset() {
        samples = [];
    }

    function add(x: real, y: real) {
        const t = Date.now();
        samples.push([t, x, y]);
        while (samples.length > 2 && t - samples[0][0] > 150)
            samples.shift();
    }

    function speed(): point {
        if (samples.length < 2)
            return Qt.point(0, 0);
        const last = samples[samples.length - 1];
        if (Date.now() - last[0] > 100)
            return Qt.point(0, 0);
        // The newest sample at least 60 ms older than the last (or the oldest).
        let first = samples[0];
        for (const s of samples)
            if (last[0] - s[0] >= 60)
                first = s;
        const dt = Math.max(0.008, (last[0] - first[0]) / 1000);
        const cap = v => Math.max(-6000, Math.min(6000, v));
        return Qt.point(cap((last[1] - first[1]) / dt), cap((last[2] - first[2]) / dt));
    }
}
