//@ pragma Env QT_QPA_PLATFORMTHEME=none
//@ pragma Env QT_QPA_PLATFORMTHEME_QT6=none
//@ pragma Env MINE_WEATHER_READONLY=1
//@ pragma IconTheme ZorinGrey-Dark
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs.common
import qs.lock
import "common/sounds.js" as SoundFiles

// The lock screen. A second way into this shell (shell.qml never loads
// lock/), so it has the same colors, glass, fonts and settings
// (Settings → Lock screen) as the bar. It locks the session as soon as it
// starts and quits after a successful unlock, so it uses no memory while
// you're not locked.
//
// Start it with ~/.local/bin/qs-lock (it runs `qs -n -p <this file>` under
// scripts/lock-keeper.sh, which brings it back if it crashes); never from a
// terminal you need: the screen locks right away.
// The look: lock/LockView.qml. To see it without locking: lock-preview.qml.
ShellRoot {
    id: shell

    // A running lock never reloads itself (e.g. while the shell is updated).
    settings.watchFiles: false

    property string password: ""
    property string authState: "idle"     // idle | busy | failed | success
    property string authMessage: ""
    readonly property string marker: Quickshell.env("XDG_RUNTIME_DIR") + "/qs-lock.secure"
    readonly property date lockedAt: new Date()

    // ---- The password ------------------------------------------------------------------
    function submit() {
        if (authState === "busy" || authState === "success" || password.length === 0)
            return;
        authState = "busy";
        authMessage = "";
        if (!pam.start()) {
            authState = "failed";
            authMessage = "Could not start authentication";
        }
    }

    function unlock() {
        if (authState === "success")
            return;
        const morph = morphStart();
        authState = "success";      // LockView plays the unlock animation
        if (face.active)
            face.abort();
        if (morph)
            morphCap.start();
        else
            unlockTimer.start();
        playSound("unlock");
    }

    // ---- The unlock morph (Style.unlockMorph) ---------------------------------------------
    // Only from unlock() (the password, your face or the grace went through):
    // the time flies to the bar's clock on each screen (lock/UnlockFlight.qml
    // in LockView) and the session is let go once it has landed, never
    // earlier; until then the lock covers everything, as always. Where the
    // bar's clock is comes from the shell ($XDG_RUNTIME_DIR/
    // mine-bar-clock.json, services/UnlockMorph.qml); none for any screen
    // here (no shell, or the knob off there): the usual way out. The shell
    // is told "flying" and "released" in $XDG_RUNTIME_DIR/mine-unlock-morph,
    // and brings the bar and the dock in after the clock. A crash in the
    // middle leaves the session locked (lock-keeper.sh starts the lock again:
    // no unlock was written).
    property bool morphing: false
    property var barClocks: ({})
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    FileView {
        id: barClockFile
        path: Style.unlockMorph ? shell.runDir + "/mine-bar-clock.json" : ""
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: morphSignal
        path: Style.unlockMorph ? shell.runDir + "/mine-unlock-morph" : ""
        printErrors: false
    }
    // The way in: the bar's clock as the lock comes up (the time flies down
    // from it, the mac style), read once at start.
    Component.onCompleted: {
        readWallpaperPans();
        if (Style.unlockMorph)
            readBarClocks();
    }

    // ---- The picture where the desktop has it (workspace depth) -----------------------------
    // With the shell's workspace depth (Style.workspaceDepth) the desktop's
    // picture sits a little to one side; the shell writes where, per screen,
    // to $XDG_RUNTIME_DIR/mine-wallpaper-pan.json (services/WallpaperPan.qml).
    // Read once at start; each style puts its picture there
    // (common/wallplate.js), so locking and unlocking don't shift it. No
    // file, depth off, another picture or another screen size: centred.
    // MINE_WALLPAPER_PAN: another file (tests).
    property var wallpaperPans: ({})
    FileView {
        id: panFile
        path: Quickshell.env("MINE_WALLPAPER_PAN") || shell.runDir + "/mine-wallpaper-pan.json"
        blockLoading: true
        printErrors: false
    }
    function readWallpaperPans() {
        panFile.reload();
        try {
            const d = JSON.parse(panFile.text() || "{}");
            wallpaperPans = d?.version === 1 && d.depth === true && d.screens && typeof d.screens === "object" ? d.screens : {};
        } catch (e) {
            wallpaperPans = {};
        }
    }
    function readBarClocks() {
        barClockFile.reload();
        let places = {};
        try {
            places = JSON.parse(barClockFile.text() || "{}");
        } catch (e) {
            return false;
        }
        const mine = {};
        let any = false;
        for (const s of Quickshell.screens) {
            const d = places[s.name]?.digits;
            if (Array.isArray(d) && d.length === 4 && d.every(v => typeof v === "number" && isFinite(v))) {
                mine[s.name] = d;
                any = true;
            }
        }
        barClocks = mine;
        return any;
    }
    function morphStart() {
        if (!Style.unlockMorph || !readBarClocks())
            return false;
        morphing = true;
        morphSignal.setText("flying " + Date.now() + "\n");
        return true;
    }
    // The first screen's clock has landed (or it took too long): let go.
    function morphLanded() {
        if (!morphing || released)
            return;
        morphCap.stop();
        morphSignal.setText("released " + Date.now() + "\n");
        release();
    }
    Timer {
        id: morphCap
        interval: 1400
        onTriggered: shell.morphLanded()
    }

    // ---- Your face ----------------------------------------------------------------------
    // Howdy and the IR camera, beside the password (Settings → Lock screen →
    // Unlock with your face). Its own PAM conversation on /etc/pam.d/mine-face
    // (pam_howdy then pam_deny, set up by setup/face-setup.sh); the password
    // one above stays on "login" and is never touched, so a missing camera or
    // a broken face setup can't stop you typing your password. It doesn't
    // look the moment the lock is up (you may be getting up to leave, still
    // in front of the camera): the first look waits for you to type or move
    // the mouse on the lock (faceWake). After that, only when you come back
    // to a resting lock or click your picture; never in a loop. A failed look
    // doesn't count as a wrong password (no faillock in that file).
    property string faceState: "off"      // off | idle | looking | failed
    property bool faceReady: false        // that PAM file and your face model are there
    property real faceStartedAt: 0

    function faceTry() {
        if (!faceReady || !Style.lockFace || face.active || !lock.secure
            || authState === "busy" || authState === "success" || graceOn)
            return;
        faceStartedAt = Date.now();
        faceState = "looking";
        if (!face.start())
            faceState = "failed";
    }

    // You're there (a key or a mouse move on the lock): the first look, not
    // within 2 s of locking (hands still leaving the keyboard), and not again
    // by itself after "not recognized".
    function faceWake() {
        if (faceState === "idle" && Date.now() - lockedAt.getTime() > 2000)
            faceTry();
    }

    Process {
        running: true
        command: ["sh", "-c", "test -r /etc/pam.d/mine-face && test -r \"/etc/howdy/models/$USER.dat\""]
        onExited: code => {
            shell.faceReady = code === 0;
            shell.faceState = shell.faceReady && Style.lockFace ? "idle" : "off";
        }
    }

    PamContext {
        id: face
        configDirectory: "/etc/pam.d"
        config: "mine-face"

        // pam_howdy asks nothing; its notes ("Failure, timeout reached") aren't shown.
        onPamMessage: {
            if (this.responseRequired)
                this.respond("");
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                shell.unlock();
                return;
            }
            if (shell.faceState !== "looking")
                return;
            // An answer within a moment means it didn't look at all (the lid
            // is shut, e.g. docked): stay quiet instead of "not recognized".
            shell.faceState = Date.now() - shell.faceStartedAt < 800 ? "idle" : "failed";
        }
        onError: error => {
            if (shell.faceState === "looking")
                shell.faceState = "failed";
        }
    }

    // Locking / unlocking sounds (Settings → Sounds; the files:
    // common/sounds.js). Detached, so the unlock one outlives the lock.
    function playSound(name) {
        if (!Style.soundLock || Style.soundVolume <= 0)
            return;
        const cmd = SoundFiles.command(name, Style.soundVolume);
        if (Quickshell.env("MINE_SOUNDS_DRYRUN") === "1")
            console.log("sounds (dry run):", name, JSON.stringify(cmd));
        else
            Quickshell.execDetached(cmd);
    }

    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "login"

        onPamMessage: {
            if (this.responseRequired)
                this.respond(shell.password);
            else if (this.messageIsError)
                shell.authMessage = this.message;
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                shell.unlock();
            } else {
                shell.password = "";
                shell.authState = "failed";
                if (result === PamResult.MaxTries)
                    shell.authMessage = "Too many tries, wait a moment";
                resetTimer.restart();
            }
        }
        onError: error => {
            shell.password = "";
            shell.authState = "failed";
            shell.authMessage = "Authentication error";
            resetTimer.restart();
        }
    }

    // After a wrong password, back to normal once the shake has played.
    Timer {
        id: resetTimer
        interval: 2200
        onTriggered: if (shell.authState === "failed") shell.authState = "idle"
    }

    // Let the unlock animation play, then let go of the lock and quit.
    Timer {
        id: unlockTimer
        interval: 700      // LockView's closing animation (~650 ms)
        onTriggered: shell.release()
    }
    property bool released: false
    function release() {
        if (released || authState !== "success")
            return;
        released = true;
        if (!morphing && Style.unlockMorph)
            morphSignal.setText("unlocked " + Date.now() + "\n");
        Quickshell.execDetached(["rm", "-f", shell.marker]);
        lock.locked = false;
        if (shell.runId !== "")
            unlockedProof.setText(shell.runId + "\n");
        Qt.quit();
    }

    // scripts/lock-keeper.sh (qs-lock runs the lock under it) starts the
    // lock again whenever it ends without this: written here only, once
    // unlocked (the password, your face or the grace), with the id the
    // keeper gave this start. A crash, a kill or any other quit leaves it
    // out, so the lock comes back.
    readonly property string runId: Quickshell.env("MINE_LOCK_RUN_ID") ?? ""
    FileView {
        id: unlockedProof
        path: shell.runId !== "" ? Quickshell.env("XDG_RUNTIME_DIR") + "/qs-lock.unlocked" : ""
        blockWrites: true
        printErrors: false
    }

    // Tells qs-lock that the compositor has confirmed the lock.
    Process {
        id: markSecure
        command: ["touch", shell.marker]
    }

    // ---- No password for a moment (only after the idle lock) ------------------------
    // Settings → Lock screen → Ask for the password after: when the lock
    // came up by itself because you left the laptop alone (services/Idle.qml
    // runs `qs-lock --grace N`, and nothing else does), a key, a click, a
    // touch or a real mouse move in its first N s unlocks without the
    // password, like a Mac's "Require password … after the screen saver
    // begins". LockView shows how long that lasts.
    // qs-lock hands it over in $XDG_RUNTIME_DIR/qs-lock.grace ("<id> <s>
    // <ms since 1970>"), taken (renamed, read, deleted) once at start. It
    // counts only with the same id in MINE_LOCK_GRACE_ID and while it's a
    // few seconds old: a lock started any other way, and one Quickshell
    // brings back after a crash (same environment, file gone), asks for the
    // password.
    // It ends for good when the time is up, and earlier when the laptop is
    // about to sleep, the lid closes, a screen goes off or goes away
    // (scripts/lock-grace-watch.sh, under its own sleep inhibitor so the
    // laptop can't sleep before this file has ended it), or when that
    // watcher can't run or stops. Every input checks the clock as well (the
    // timer doesn't count while the laptop sleeps). From then on it's the
    // password, or your face, as always.
    readonly property string graceFile: Quickshell.env("XDG_RUNTIME_DIR") + "/qs-lock.grace"
    readonly property string graceId: Quickshell.env("MINE_LOCK_GRACE_ID") ?? ""
    property int graceSeconds: 0         // from the file (0: none)
    property real graceIssued: 0         // when qs-lock wrote it
    property real graceFrom: 0           // the window opened (the lock was up)
    property int graceScreens: 0         // screens then
    property bool graceReady: false      // the watcher watches
    property bool graceOver: false       // ended for good
    readonly property real graceEnds: graceFrom > 0 ? graceFrom + graceSeconds * 1000 : 0
    readonly property bool graceOn: graceSeconds > 0 && graceFrom > 0 && graceReady && !graceOver

    function graceTake(text) {
        const p = text.trim().split(/\s+/);
        const age = Date.now() - Number(p[2]);
        if (p.length !== 3 || p[0] !== graceId || !/^[0-9]{1,2}$/.test(p[1])
            || Number(p[1]) < 1 || Number(p[1]) > 60 || !(age >= -1000 && age <= 5000)) {
            if (text.trim() !== "")
                console.log("lock: a no-password file that isn't this lock's, ignored");
            return;
        }
        graceIssued = Number(p[2]);
        graceSeconds = Number(p[1]);
        graceArm();
    }
    // Opens once the lock is up (and the file read), within 5 s of qs-lock.
    function graceArm() {
        if (graceSeconds <= 0 || graceFrom > 0 || graceOver || !lock.secure)
            return;
        if (Date.now() - graceIssued > 5000) {
            graceEnd("the lock took too long to come up");
            return;
        }
        graceFrom = Date.now();
        graceScreens = Quickshell.screens.length;
        graceTimer.interval = graceSeconds * 1000;
        graceTimer.start();
        graceWatch.running = true;
    }
    function graceEnd(why) {
        if (graceOver)
            return;
        graceOver = true;
        graceTimer.stop();
        // Lets go of its sleep inhibitor, now that the grace is over.
        graceWatch.running = false;
        if (graceSeconds > 0 && why !== "")
            console.log("lock: the password is needed now:", why);
    }
    function graceLive() {
        const now = Date.now();
        return graceOn && lock.secure && authState !== "success" && now >= graceFrom && now < graceEnds;
    }
    // A key, click, touch or move on the lock (LockView).
    function graceInput(what) {
        if (!graceOn)
            return;
        if (!graceLive()) {
            graceEnd("time up");
            return;
        }
        console.log("lock: unlocked without the password (" + what + ", "
            + ((Date.now() - graceFrom) / 1000).toFixed(1) + " s in)");
        graceEnd("");
        unlock();
    }

    Process {
        id: graceRead
        running: shell.graceId !== ""
        command: ["sh", "-c", 't="$1.$$"; mv -f -- "$1" "$t" 2>/dev/null || exit 0; cat -- "$t"; rm -f -- "$t"',
                  "sh", shell.graceFile]
        stdout: StdioCollector {
            onStreamFinished: shell.graceTake(this.text)
        }
    }
    Timer {
        id: graceTimer
        onTriggered: shell.graceEnd("time up")
    }
    Process {
        id: graceWatch
        stdinEnabled: true
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=mine lock screen",
                  "--why=Ask for the password again before sleep",
                  "bash", Quickshell.shellDir + "/scripts/lock-grace-watch.sh"]
        stdout: SplitParser {
            onRead: line => {
                if (line === "ready" && !shell.graceOver)
                    shell.graceReady = true;
                else
                    shell.graceEnd(line === "sleep" ? "the laptop is going to sleep"
                        : line === "lid" ? "the lid closed"
                        : line === "screen" ? "a screen went off"
                        : line === "dark" ? "no screen was on"
                        : "can't watch for sleep (" + line + ")");
            }
        }
        onExited: shell.graceEnd("the watcher stopped")
    }
    Connections {
        target: Quickshell
        enabled: shell.graceFrom > 0 && !shell.graceOver
        function onScreensChanged() {
            if (Quickshell.screens.length < shell.graceScreens)
                shell.graceEnd("a screen went away");
        }
    }

    WlSessionLock {
        id: lock
        locked: true
        onSecureChanged: {
            if (secure) {
                markSecure.running = true;
                shell.playSound("lock");
                shell.graceArm();
            } else {
                shell.graceEnd("not locked");
            }
        }

        WlSessionLockSurface {
            id: surface
            color: Colors.surface

            LockView {
                id: view
                anchors.fill: parent
                morphing: shell.morphing
                barClock: shell.barClocks[surface.screen?.name ?? ""] ?? null
                onLanded: shell.morphLanded()
                comeIn: lock.secure
                wallpaperPan: shell.wallpaperPans[surface.screen?.name ?? ""] ?? null
                userName: Quickshell.env("USER") ?? "user"
                avatar: Quickshell.env("HOME") + "/.face"
                lockedAt: shell.lockedAt
                authState: shell.authState
                authMessage: shell.authMessage
                faceState: shell.faceState
                onFaceTry: shell.faceTry()
                onWoke: shell.faceWake()
                graceSeconds: shell.graceOn ? shell.graceSeconds : 0
                graceEnds: shell.graceOn ? shell.graceEnds : 0
                onGraceInput: what => shell.graceInput(what)

                // One password shared by every screen (copied both ways by
                // hand: LockView hands it on to the style that's showing).
                Component.onCompleted: password = shell.password
                Connections {
                    target: shell
                    function onPasswordChanged() {
                        if (view.password !== shell.password)
                            view.password = shell.password;
                    }
                }
                onPasswordChanged: {
                    if (password !== shell.password) {
                        shell.password = password;
                        if (shell.authState === "failed")
                            shell.authState = "idle";
                        shell.authMessage = "";
                    }
                }

                onSubmit: shell.submit()
                onPower: name => {
                    if (name === "suspend")
                        Quickshell.execDetached(["systemctl", "suspend"]);
                    else if (name === "reboot")
                        Quickshell.execDetached(["systemctl", "reboot"]);
                    else if (name === "poweroff")
                        Quickshell.execDetached(["systemctl", "poweroff"]);
                }
            }
        }
    }
}
