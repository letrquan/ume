pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The shell's half of the unlock morph (Style.unlockMorph; the lock's half
// is lock/UnlockFlight.qml, in another process):
//  - Where the bar's clock is. Each bar Clock tells us its digits and its
//    island; their place on the screen goes to $XDG_RUNTIME_DIR/
//    mine-bar-clock.json whenever it changes ({ "<screen>": { "digits":
//    [x, y, w, h], "island": [x, y, w, h], "keepGlass": b } }), for the lock
//    to fly its clock to. Nothing is written while it stays put.
//  - What the lock does comes in $XDG_RUNTIME_DIR/mine-unlock-morph, one
//    word and the time (ms since 1970):
//      locking   qs-lock is starting a lock: the bar folds into its clock
//                and the dock goes down, quickly, before the lock covers
//                the screen. Has to be done by then: nothing behind a lock
//                is drawn again until it lets go, so the screen would show
//                the bar as it was for a frame when it does.
//      flying    you're in, the lock's clock is on its way here.
//      released  the lock let go, its clock is where ours is: the bar comes
//                in from the top, the dock from the bottom, the island grows
//                around the clock (`progress`, a spring); then the real
//                island takes over from the stand-in (bar/UnlockArrival.qml).
//      unlocked  let go without the flight (hyprlock, the knob off there):
//                everything is back at once.
//    Hidden with no lock up any more (no qs-lock.secure for a while, e.g. a
//    lock that couldn't start): back too.
// Off (the knob): nothing is read or written, nothing changes.
Singleton {
    id: root

    readonly property bool enabled: Style.unlockMorph
    readonly property string run: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string geometryPath: run + "/mine-bar-clock.json"
    readonly property string signalPath: run + "/mine-unlock-morph"

    property string phase: ""       // "" | "leaving" | "away" (behind the lock) | "in" (coming in)
    readonly property bool active: phase !== ""
    // The real island shows again (the stand-in fades on top of it).
    property bool handedOver: false
    readonly property bool coverIsland: active && !handedOver
    property real lockingAt: 0

    // How much of the bar is there: 1 as always, 0 folded into its clock.
    SpringValue {
        id: spring
        k: root.phase === "leaving" ? Motion.springLeaveK : Motion.springArriveK
        c: root.phase === "leaving" ? Motion.springLeaveC : Motion.springArriveC
        value: 1
        target: 1
        // (Also when it jumps there: Style.reduceMotion.)
        onArrived: {
            if (root.phase === "leaving")
                root.phase = "away";
            else if (root.phase === "in")
                root.handOver();
        }
    }
    readonly property real progress: active ? spring.value : 1
    function clamp01(x) {
        return Math.max(0, Math.min(1, x));
    }
    // What the bar, the dock and the stand-in follow (as in the demo).
    readonly property real barShift: active ? -(Style.barBottom + 12) * (1 - Math.min(1, progress)) : 0
    readonly property real barOpacity: active ? clamp01((progress - 0.1) / 0.5) : 1
    readonly property real dockShift: active ? 70 * (1 - Math.min(1, progress)) : 0
    readonly property real dockOpacity: active ? clamp01((progress - 0.2) / 0.5) : 1
    readonly property real grow: active ? clamp01((progress - 0.15) / 0.75) : 1
    property real standInFade: 1

    function heard(text) {
        const p = (text ?? "").trim().split(/\s+/);
        const age = Date.now() - Number(p[1]);
        if (!enabled || !(age >= -1000 && age < 5000))
            return;
        if (p[0] === "locking") {
            fadeOut.stop();
            phase = "leaving";
            lockingAt = Date.now();
            handedOver = false;
            standInFade = 1;
            spring.to(0);
            lockCheck.restart();
        } else if (p[0] === "flying" && (phase === "" || phase === "in")) {
            // (The locking was missed, e.g. the shell started while locked.)
            fadeOut.stop();
            phase = "away";
            handedOver = false;
            standInFade = 1;
            spring.set(0);
            lockCheck.restart();
        } else if (p[0] === "released" && phase !== "" && phase !== "in") {
            phase = "in";
            lockCheck.stop();
            spring.to(1);
        } else if (p[0] === "unlocked" && phase !== "" && phase !== "in") {
            back();
        }
    }
    function back() {
        lockCheck.stop();
        fadeOut.stop();
        phase = "";
        handedOver = false;
        standInFade = 1;
        spring.set(1);
    }
    // The spring has settled: the real island shows, the stand-in fades off it.
    function handOver() {
        handedOver = true;
        fadeOut.restart();
    }
    NumberAnimation {
        id: fadeOut
        target: root
        property: "standInFade"
        to: 0
        duration: 140
        onFinished: root.back()
    }

    // Still locked? (lock.qml's qs-lock.secure.) Twice not there, a few
    // seconds after "locking": no lock is up, everything back.
    Timer {
        id: lockCheck
        interval: 2000
        repeat: true
        property int missing: 0
        onTriggered: lockFile.reload()
    }
    FileView {
        id: lockFile
        path: root.enabled ? root.run + "/qs-lock.secure" : ""
        printErrors: false
        onLoaded: lockCheck.missing = 0
        onLoadFailed: {
            if (++lockCheck.missing >= 2 && Date.now() - root.lockingAt > 6000 && root.phase !== "in")
                root.back();
        }
    }

    FileView {
        id: signalFile
        path: root.enabled ? root.signalPath : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.heard(text())
        // Made at start, so there's a file to watch (qs-lock and the lock
        // write into it, never replacing it).
        onLoadFailed: setText("idle 0\n")
    }

    // ---- Where the bar's clock is ------------------------------------------------------
    // screen name -> { digits: Item, island: Item }
    property var clocks: ({})
    function track(screen, digits, island) {
        if (screen === "")
            return;
        const all = Object.assign({}, clocks);
        all[screen] = { digits: digits, island: island };
        clocks = all;
        publishSoon();
    }
    function untrack(screen, digits) {
        if (clocks[screen]?.digits !== digits)
            return;
        const all = Object.assign({}, clocks);
        delete all[screen];
        clocks = all;
        publishSoon();
    }
    function publishSoon() {
        if (enabled && !active)
            publisher.restart();
    }
    Timer {
        id: publisher
        interval: 250
        onTriggered: root.publish()
    }
    onEnabledChanged: publishSoon()
    onActiveChanged: publishSoon()
    Connections {
        target: IslandState
        enabled: root.enabled
        function onCenterWidthChanged() { root.publishSoon(); }
        function onLeftWidthChanged() { root.publishSoon(); }
        function onRightWidthChanged() { root.publishSoon(); }
    }

    property string published: ""
    function publish() {
        const out = {};
        for (const name in clocks) {
            const c = clocks[name];
            if (!c.digits || !c.digits.visible || c.digits.width <= 0)
                continue;
            // Where they rest: an island drops in at start under a Translate
            // (common/Island.qml), so its y is Style.islandTop, not where
            // it's drawn while it drops.
            const d = c.digits.mapToItem(null, 0, 0);
            const i = c.island ? c.island.mapToItem(null, 0, 0) : null;
            const drop = i ? i.y - Style.islandTop : 0;
            out[name] = {
                digits: [d.x, d.y - drop, c.digits.width, c.digits.height],
                island: i ? [i.x, Style.islandTop, c.island.width, c.island.height] : null,
                // The island's look (common/Island.qml): its own glass in one bar?
                keepGlass: c.island?.keepGlass ?? false
            };
        }
        const text = JSON.stringify(out);
        if (text === published)
            return;
        published = text;
        geometryFile.setText(text + "\n");
    }
    FileView {
        id: geometryFile
        path: root.enabled ? root.geometryPath : ""
        atomicWrites: true
        printErrors: false
    }

    // What the stand-ins draw (bar/UnlockArrival.qml): the same rects.
    readonly property var geometry: {
        try {
            return JSON.parse(published || "{}");
        } catch (e) {
            return {};
        }
    }
}
