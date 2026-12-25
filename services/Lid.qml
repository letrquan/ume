pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// "Keep running" (the control center's tile, the launcher, `mine lid on`):
// shutting the lid doesn't put the laptop to sleep. While it's on:
//  - logind leaves the lid alone: a "block" inhibitor on handle-lid-switch
//    (systemd-inhibit … cat) is held the whole time, as the shell's own
//    child, so it ends with the shell (a shell that's gone can't keep the
//    laptop up by mistake). No password needed for the logged-in user.
//    logind.conf stays as it is (HandleLidSwitch=suspend): with the switch
//    off, or no shell, shutting the lid puts the laptop to sleep as before.
//  - the lid shut: the built-in screen goes off (mango's sleep_monitor; a
//    screen plugged in stays on), and the lock comes up if Lock before
//    sleep is on (Settings), as it would have before sleeping.
//  - the lid open again: the built-in screen comes back. Opening the lid is
//    no input to mango, so this does it, and opened() tells
//    services/Idle.qml, which brings back what it had put off (screen off
//    by hand or after idle) the way it does after a sleep.
//  - services/Idle.qml leaves the built-in screen off while the lid is shut
//    (any input brings screens back, but not that one), and its Sleep on
//    battery doesn't put the laptop to sleep either.
// Not kept across restarts, like Keep awake: a new shell starts with it off.
//
// The lid: logind's LidClosed, read once the listener is up, then its
// PropertiesChanged signal (gdbus monitor), both only while the switch is
// on. While a screen is off for the lid, ~/.local/state/mine-shell/lid.json
// lists it, so a shell restarted in the middle wakes it again.
//
// MINE_LID_DRYRUN=1 (tests): the screen and lock commands are only printed
// (the inhibitor is still taken). MINE_LID_MONITOR: a command printing
// gdbus-monitor-style lines instead of logind's, MINE_LID_CLOSED=true|false
// the first read. MINE_LID_STATE: another file instead of lid.json.
// MINE_LOCK_CMD: instead of qs-lock.
Singleton {
    id: root

    property bool keepRunning: false

    readonly property bool dryRun: Quickshell.env("MINE_LID_DRYRUN") === "1"
    readonly property string fakeMonitor: Quickshell.env("MINE_LID_MONITOR") || ""
    readonly property string fakeClosed: Quickshell.env("MINE_LID_CLOSED") || ""
    readonly property string lockCmd: Quickshell.env("MINE_LOCK_CMD") || (Quickshell.env("HOME") + "/.local/bin/qs-lock")

    // The lid, as logind last said (known only while the switch is on).
    property bool shut: false
    // The built-in screens put off for the lid (kept in lid.json).
    property var asleep: []
    // logind is holding the lid off for us.
    readonly property bool holding: hold.running

    function toggle() {
        keepRunning = !keepRunning;
    }

    // The laptop's own panel (not one plugged in).
    function builtIn(name) {
        return /^(eDP|LVDS|DSI)-/.test(name);
    }
    // Off under the shut lid: services/Idle.qml doesn't wake it.
    function underLid(name) {
        return keepRunning && shut && builtIn(name);
    }

    // The lid opened (or Keep running went off with it shut).
    signal opened()

    function run(what, cmd) {
        if (dryRun)
            console.log("lid (dry run):", what, JSON.stringify(cmd));
        else
            Quickshell.execDetached(cmd);
    }

    onKeepRunningChanged: {
        if (keepRunning) {
            console.log("lid: Keep running on, the lid doesn't put the laptop to sleep");
            tries = 0;
            hold.running = true;
            monitor.running = true;
        } else {
            console.log("lid: Keep running off, the lid puts the laptop to sleep again");
            reHold.stop();
            reMonitor.stop();
            hold.running = false;
            monitor.running = false;
            const wasShut = shut;
            shut = false;
            screensBack("Keep running off");
            if (wasShut)
                opened();
        }
    }

    function setShut(closed) {
        if (!keepRunning || closed === shut)
            return;
        shut = closed;
        if (closed) {
            const names = Quickshell.screens.map(s => s.name).filter(n => builtIn(n));
            console.log("lid: shut, keeps running;", names.length > 0 ? names.join(", ") + " off" : "no built-in screen on");
            asleep = asleep.concat(names.filter(n => !asleep.includes(n)));
            save();
            for (const n of names)
                run("screen off", ["mmsg", "dispatch", "sleep_monitor," + n]);
            if (Style.lockBeforeSleep)
                run("lock", [lockCmd]);
        } else {
            console.log("lid: open");
            screensBack("lid open");
            opened();
        }
    }

    function screensBack(why) {
        if (asleep.length === 0)
            return;
        for (const n of asleep)
            run(why, ["mmsg", "dispatch", "wakeup_monitor," + n]);
        asleep = [];
        save();
    }

    // ---- The inhibitor ------------------------------------------------------------
    // `cat` waits on stdin, which closes when we stop it. Taken again if it
    // ends on its own; after a few tries in a row, Keep running gives up
    // (the tile goes off) rather than look on while the lid would sleep.
    property int tries: 0
    Process {
        id: hold
        stdinEnabled: true
        command: ["systemd-inhibit", "--what=handle-lid-switch", "--mode=block", "--who=mine shell",
                  "--why=Keep running with the lid shut", "cat"]
        onExited: code => {
            if (!root.keepRunning)
                return;
            root.tries++;
            if (root.tries >= 5) {
                console.warn("lid: logind won't hold the lid (systemd-inhibit ended with", code + "), Keep running is off");
                root.keepRunning = false;
            } else {
                console.warn("lid: the inhibitor ended (" + code + "), taking it again");
                reHold.start();
            }
        }
    }
    Timer {
        id: reHold
        interval: 1000
        onTriggered: if (root.keepRunning && !hold.running) hold.running = true
    }
    // Held a while: the next time it ends counts from zero again.
    Timer {
        running: hold.running && root.tries > 0
        interval: 10000
        onTriggered: root.tries = 0
    }

    // ---- The lid ----------------------------------------------------------------------
    Process {
        id: monitor
        command: root.fakeMonitor !== ""
            ? ["sh", "-c", root.fakeMonitor]
            : ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/'LidClosed': <(true|false)>/);
                if (m)
                    root.setShut(m[1] === "true");
            }
        }
        // Listening first, then read: a change in between isn't missed.
        onStarted: readLid.running = true
        onExited: if (root.keepRunning) reMonitor.start()
    }
    Timer {
        id: reMonitor
        interval: 2000
        onTriggered: if (root.keepRunning && !monitor.running) monitor.running = true
    }
    Process {
        id: readLid
        command: root.fakeClosed !== ""
            ? ["echo", "b " + root.fakeClosed]
            : ["busctl", "--system", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
               "org.freedesktop.login1.Manager", "LidClosed"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (t === "b true" || t === "b false")
                    root.setShut(t === "b true");
            }
        }
    }

    // ---- After a restart ----------------------------------------------------------------
    readonly property string statePath: Quickshell.env("MINE_LID_STATE")
        || (Quickshell.env("HOME") + "/.local/state/mine-shell/lid.json")

    function save() {
        stateFile.setText(asleep.length === 0 ? "{}\n" : JSON.stringify({ outputs: asleep }, null, 1));
    }

    // Read once at start: a screen still off for the lid when the last shell
    // stopped comes back (this shell starts with Keep running off).
    FileView {
        id: stateFile
        path: root.statePath
        atomicWrites: true
        printErrors: false

        onLoaded: {
            let saved = {};
            try {
                saved = JSON.parse(text() || "{}");
            } catch (e) {
                return;
            }
            const outs = (saved.outputs ?? []).filter(n => typeof n === "string" && /^[A-Za-z0-9._-]+$/.test(n));
            if (outs.length === 0 || root.keepRunning)
                return;
            console.log("lid: off for the lid when the last shell stopped, waking", outs.join(", "));
            for (const n of outs)
                root.run("screen on", ["mmsg", "dispatch", "wakeup_monitor," + n]);
            root.save();
        }
    }
}
