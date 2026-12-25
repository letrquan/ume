pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// How your other machines are doing (Style.tailscaleMachines): CPU, memory,
// disk, heat, battery, for the Tailscale page, the desktop widget, and
// automatic alerts. scripts/machine-stats.sh asks each one over ssh with your
// key (multiplexed, zero-sleep delta CPU after the first sample), and only
// reads.
//
// Polling tiers:
//  - Tailscale page open (`pageUsers > 0`): every Style.tailscaleMachinesPoll s
//    (default 10 s), all online machines.
//  - Desktop widget visible (`desktopUsers > 0`, paused when covered or screen
//    off): every Style.tailscaleMachinesDesktopPoll s (default 30 s).
//  - Background alerts (`Style.tailscaleMachinesNotify`): offline/online comes
//    free from Tailscale (0 ssh); Linux / battery machines (e.g. home-server) get a
//    lightweight background check every Style.tailscaleMachinesWatch min
//    (default 2 min), while Windows gaming PCs without a battery (desktop) are
//    never poked in the background.
//
// Tests: MINE_MACHINES_DRYRUN=1 logs alerts instead of running notify-send;
// MINE_MACHINES_STATE overrides ~/.local/state/mine-shell/machines.json;
// MINE_MACHINES_OFFLINE_HOLD overrides the offline confirmation delay (s).
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_MACHINES_DRYRUN") === "1"
    readonly property string statePath: Quickshell.env("MINE_MACHINES_STATE")
        || (Quickshell.env("HOME") + "/.local/state/mine-shell/machines.json")
    readonly property int offlineHoldMs: Math.max(1, Number(Quickshell.env("MINE_MACHINES_OFFLINE_HOLD")) || 15) * 1000

    // Through a JSON key so changing an unrelated setting in Settings.values
    // never destroys and recreates the watchers or UI rows.
    readonly property string namesKey: JSON.stringify(Style.tailscaleMachines ?? [])
    readonly property var names: {
        try {
            const list = JSON.parse(namesKey);
            return Array.isArray(list) ? list.filter(n => typeof n === "string" && n.trim() !== "") : [];
        } catch (e) {
            return [];
        }
    }

    // By name: { up (s), cpu (%), memUsed, memTotal, diskName, diskFree,
    // diskTotal (bytes), temp (°C), gpuTemp, gpuUtil, battery (%), health (%),
    // ac (bool), at (ms) }; what the machine doesn't have is missing.
    property var stats: ({})
    // By name: true when the last try got no whole answer.
    property var silent: ({})
    // By name: { total, idle, at } raw CPU counters for zero-sleep delta polls.
    property var lastCpuRaw: ({})

    // Persisted per-machine alert flags (survives restarts, prevents spam):
    // { offline, unplugged, hot, diskLow, diskCritical, hasBattery, wornOut, lastOnline }
    property var alertState: ({})
    property bool stateLoaded: false

    // Which of them are on this tailnet.
    readonly property var here: names.filter(n => peerOf(n) !== null)

    // Background watching active (shell.qml reads this at start).
    readonly property bool watching: Style.tailscaleMachinesNotify && names.length > 0

    // Keep Tailscale polled at the bar interval whenever alerts or the desktop
    // widget need peer online/offline state, even if Tailscale isn't on the bar.
    readonly property bool needTailscale: watching || desktopUsers > 0
    property bool heldTailscale: false
    function syncTailscale() {
        if (needTailscale === heldTailscale)
            return;
        heldTailscale = needTailscale;
        Tailscale.use("bar", heldTailscale);
    }
    onNeedTailscaleChanged: syncTailscale()
    Component.onCompleted: syncTailscale()
    Component.onDestruction: if (heldTailscale) Tailscale.use("bar", false)

    function peerOf(name) {
        return Tailscale.peers.find(p => p.name === name || p.label === name) ?? null;
    }
    function isMine(d) {
        return names.includes(d.name) || names.includes(d.label);
    }

    // ---- Usage counters ---------------------------------------------------------------
    property int pageUsers: 0
    property int desktopUsers: 0
    readonly property int users: pageUsers + desktopUsers

    // `use(on)` stays the page's API (TailscalePage.qml).
    function use(on) {
        pageUsers = Math.max(0, pageUsers + (on ? 1 : -1));
    }
    function useDesktop(on) {
        desktopUsers = Math.max(0, desktopUsers + (on ? 1 : -1));
    }
    signal refresh()

    // ---- Shared metric helpers (for TailscalePage & desktop widget) -------------------
    function memoryPercent(s) {
        return s?.memTotal > 0 ? s.memUsed / s.memTotal * 100 : NaN;
    }
    function diskPercent(s) {
        return s?.diskTotal > 0 ? (1 - s.diskFree / s.diskTotal) * 100 : NaN;
    }
    // A battery that holds next to nothing: 0% while plugged in is normal, not news.
    function isWornOut(s) {
        return s?.battery <= 5 && s?.health > 0 && s?.health < 50 && s?.ac === true;
    }
    function isDiskLow(s) {
        return diskPercent(s) >= Style.statsWarnDisk;
    }
    function isHot(s) {
        return s?.temp >= Style.statsWarnTemp;
    }
    function isUnplugged(s) {
        return s?.battery !== undefined && s?.ac === false;
    }
    function hasTrouble(name) {
        const p = peerOf(name);
        const s = stats[name];
        return p?.online === true && silent[name] !== true && s !== undefined
            && (isDiskLow(s) || isHot(s) || isUnplugged(s));
    }
    // Urgent state worth marking quietly on the bar icon (excludes persistent
    // disk-full so the bar doesn't stay red all day).
    readonly property string urgentSummary: {
        const issues = [];
        for (const n of names) {
            const p = peerOf(n);
            if (!p)
                continue;
            if (!p.online && alertState[n]?.offline === true) {
                issues.push(n + " offline");
                continue;
            }
            const s = stats[n];
            if (!p.online || silent[n] === true || !s)
                continue;
            if (isUnplugged(s))
                issues.push(n + " unplugged");
            else if (isHot(s))
                issues.push(n + " " + Math.round(s.temp) + "°");
        }
        return issues.join(" · ");
    }
    readonly property bool urgentIssue: urgentSummary !== ""
    function since(sec) {
        if (sec === undefined || isNaN(sec))
            return "";
        if (sec < 3600)
            return Math.max(1, Math.round(sec / 60)) + "m";
        if (sec < 86400)
            return Math.floor(sec / 3600) + "h";
        const d = Math.floor(sec / 86400);
        const h = Math.floor(sec % 86400 / 3600);
        return h > 0 ? d + "d " + h + "h" : d + "d";
    }
    function sinceLong(sec) {
        if (sec === undefined || isNaN(sec))
            return "";
        if (sec < 3600)
            return Math.max(1, Math.round(sec / 60)) + " min";
        if (sec < 86400)
            return Math.floor(sec / 3600) + " h";
        return Math.floor(sec / 86400) + " d " + Math.floor(sec % 86400 / 3600) + " h";
    }

    // ---- Persisted alert state --------------------------------------------------------
    function saveState() {
        if (!stateLoaded)
            return;
        stateFile.setText(JSON.stringify(alertState, null, 1) + "\n");
    }

    FileView {
        id: stateFile
        path: root.statePath
        atomicWrites: true
        printErrors: false
        onLoaded: {
            const raw = text();
            Qt.callLater(() => root.restoreState(raw));
        }
        onLoadFailed: Qt.callLater(() => root.restoreState(""))
    }

    function restoreState(raw) {
        let parsed = {};
        try {
            const o = JSON.parse(raw || "{}");
            if (o && typeof o === "object" && !Array.isArray(o))
                parsed = o;
        } catch (e) {}
        alertState = parsed;
        stateLoaded = true;
    }

    function stateOf(name) {
        const cur = alertState[name];
        return cur ? Object.assign({}, cur) : {
            offline: false, unplugged: false, hot: false,
            diskLow: false, diskCritical: false,
            hasBattery: false, wornOut: false, lastOnline: false
        };
    }
    function setState(name, next) {
        if (JSON.stringify(alertState[name] ?? null) === JSON.stringify(next))
            return;
        const all = Object.assign({}, alertState);
        all[name] = next;
        alertState = all;
        saveState();
    }

    // ---- Notifications ----------------------------------------------------------------
    function notify(urgency, icon, summary, body) {
        if (!Style.tailscaleMachinesNotify)
            return;
        const cmd = ["notify-send", "-a", "Your machines", "-u", urgency, "-i", icon,
                     "-h", "string:category:device", "-h", "boolean:x-mine-own:true",
                     "-A", "default=Open", "-A", "open=Open", "--", summary, body];
        if (dryRun) {
            console.log("machines (dry run):", urgency, summary, "|", body);
            return;
        }
        console.log("machines: notify", urgency, summary, "|", body);
        notice.createObject(root).exec(cmd);
    }

    Component {
        id: notice

        Process {
            stdout: SplitParser {
                onRead: line => {
                    if (line === "default" || line === "open")
                        ControlState.toggle("tailscale");
                }
            }
            onExited: destroy()
        }
    }

    // Local Tailscale looks healthy (not our own laptop disconnected from Wi-Fi).
    function localNetHealthy() {
        if (!Tailscale.known || !Tailscale.running)
            return false;
        if (Tailscale.self && Tailscale.self.online === false)
            return false;
        return !Tailscale.health.some(h => /not connected|no internet|network.*down|offline/i.test(h));
    }

    // ---- Parsing & delta CPU ----------------------------------------------------------
    function hasFreshRaw(name) {
        const prev = lastCpuRaw[name];
        return prev !== undefined && Date.now() - prev.at < 5 * 60 * 1000;
    }
    function clearRaw(name) {
        if (lastCpuRaw[name] === undefined)
            return;
        const next = Object.assign({}, lastCpuRaw);
        delete next[name];
        lastCpuRaw = next;
    }

    // One line of the script's per thing; the "ok" at the end says it's whole.
    function take(name, text) {
        const got = {};
        for (const line of text.split("\n")) {
            const w = line.trim().split(/\s+/);
            if (w[0] !== "")
                got[w[0]] = w.slice(1);
        }
        const whole = got.ok !== undefined;
        if (whole) {
            const n = (key, i) => {
                const v = got[key] ? Number(got[key][i]) : NaN;
                return isFinite(v) ? v : undefined;
            };
            const now = Date.now();
            const up = n("up", 0);
            const prevStats = stats[name];
            // Rebooted: drop old CPU counters.
            if (up !== undefined && prevStats?.up !== undefined && up + 60 < prevStats.up)
                clearRaw(name);

            let cpu = n("cpu", 0);
            const rawTotal = n("cpuraw", 0);
            const rawIdle = n("cpuraw", 1);
            if (rawTotal !== undefined && rawIdle !== undefined) {
                const prev = lastCpuRaw[name];
                if (cpu === undefined && prev !== undefined && rawTotal > prev.total && now - prev.at < 10 * 60 * 1000) {
                    const dt = rawTotal - prev.total;
                    const di = rawIdle - prev.idle;
                    if (dt > 0 && di >= 0)
                        cpu = Math.round(Math.max(0, Math.min(100, 100 * (1 - di / dt))));
                }
                lastCpuRaw = Object.assign({}, lastCpuRaw, { [name]: { total: rawTotal, idle: rawIdle, at: now } });
            }
            if (cpu === undefined && prevStats?.cpu !== undefined)
                cpu = prevStats.cpu;

            const d = {
                up: up, cpu: cpu,
                memUsed: n("mem", 0), memTotal: n("mem", 1),
                diskName: got.disk?.[0] ?? "", diskFree: n("disk", 1), diskTotal: n("disk", 2),
                temp: n("temp", 0), gpuTemp: n("gpu", 0), gpuUtil: n("gpu", 1),
                battery: n("battery", 0), health: n("battery", 2),
                ac: got.ac ? got.ac[0] === "1" : undefined,
                at: now
            };
            stats = Object.assign({}, stats, { [name]: d });
            evaluateStats(name, d);
        }
        silent = Object.assign({}, silent, { [name]: !whole });
    }

    // ---- Alert evaluation on fresh stats ----------------------------------------------
    function evaluateStats(name, d) {
        if (!stateLoaded)
            return;
        const st = stateOf(name);
        const worn = isWornOut(d) || (d.battery !== undefined && d.health > 0 && d.health < 50);
        if (d.battery !== undefined) {
            st.hasBattery = true;
            st.wornOut = worn;
        }
        st.lastOnline = true;

        // 1. Power loss (unplugged on a battery machine like home-server).
        if (d.battery !== undefined && d.ac === false) {
            if (!st.unplugged) {
                st.unplugged = true;
                const urgent = st.wornOut || d.battery <= 15;
                notify("critical", "battery-caution",
                       urgent ? name + " lost power" : name + " on battery",
                       st.wornOut
                           ? "Unplugged at " + Math.round(d.battery) + "% (battery worn out) — plug it back in now."
                           : "Running on battery (" + Math.round(d.battery) + "%).");
            }
        } else if (d.ac === true && st.unplugged) {
            st.unplugged = false;
            notify("normal", "battery-good-charging",
                   name + " plugged back in", "Back on AC power.");
        }

        // 2. High CPU temperature (5 °C hysteresis).
        if (d.temp !== undefined) {
            if (d.temp >= Style.statsWarnTemp) {
                if (!st.hot) {
                    st.hot = true;
                    notify(d.temp >= Style.statsWarnTemp + 10 ? "critical" : "normal",
                           "dialog-warning",
                           name + " running hot",
                           "CPU temperature is " + Math.round(d.temp) + "°C.");
                }
            } else if (d.temp <= Style.statsWarnTemp - 5 && st.hot) {
                st.hot = false;
            }
        }

        // 3. Disk space low / critically low (3% hysteresis).
        const dp = diskPercent(d);
        if (!isNaN(dp)) {
            const critical = dp >= 98 || (d.diskFree !== undefined && d.diskFree < 3 * 1024 * 1024 * 1024);
            const low = dp >= Style.statsWarnDisk;
            const freeText = d.diskFree !== undefined ? SysStats.size(d.diskFree) : "";
            const drive = d.diskName || "disk";
            if (critical && !st.diskCritical) {
                st.diskCritical = true;
                st.diskLow = true;
                notify("critical", "drive-harddisk",
                       name + " disk almost full",
                       freeText + " left on " + drive + " (" + Math.round(dp) + "%).");
            } else if (low && !st.diskLow) {
                st.diskLow = true;
                notify("normal", "drive-harddisk",
                       name + " disk low",
                       freeText + " left on " + drive + " (" + Math.round(dp) + "%).");
            } else {
                if (dp <= Style.statsWarnDisk - 3) {
                    st.diskLow = false;
                    st.diskCritical = false;
                } else if (!critical && dp <= 96 && (d.diskFree === undefined || d.diskFree >= 4 * 1024 * 1024 * 1024)) {
                    st.diskCritical = false;
                }
            }
        }

        setState(name, st);
    }

    // ---- Per-machine watchers ---------------------------------------------------------
    Instantiator {
        model: root.names

        QtObject {
            id: machine
            required property string modelData
            readonly property var peer: root.peerOf(modelData)
            readonly property bool online: peer?.online === true
            readonly property bool isWindows: peer?.os === "windows"

            // Background ssh watch: only Linux or battery-equipped machines (never
            // poke a Windows gaming PC like desktop when nothing is showing it).
            readonly property bool watchSsh: root.watching && (!isWindows || root.alertState[modelData]?.hasBattery === true)
            readonly property bool activeUi: root.pageUsers > 0 || root.desktopUsers > 0
            readonly property bool wanted: Tailscale.running && online && (activeUi || watchSsh)
            readonly property int pollMs: root.pageUsers > 0 ? Math.max(5, Style.tailscaleMachinesPoll) * 1000
                : root.desktopUsers > 0 ? Math.max(10, Style.tailscaleMachinesDesktopPoll) * 1000
                : Math.max(1, Style.tailscaleMachinesWatch) * 60000

            // Track whether this machine was seen online so we only alert on drops.
            property bool seenOnline: false

            function ask() {
                if (!wanted || asker.running)
                    return;
                const os = isWindows ? "windows" : "linux";
                const mode = root.hasFreshRaw(modelData) ? "delta" : "sample";
                asker.command = ["sh", Quickshell.shellDir + "/scripts/machine-stats.sh", modelData, os, mode];
                asker.running = true;
            }

            // Online/offline transition handling (free from Tailscale).
            function checkOnline() {
                if (!root.stateLoaded || !Tailscale.known || !peer)
                    return;
                const st = root.stateOf(modelData);
                if (online) {
                    offlineConfirm.stop();
                    seenOnline = true;
                    if (st.offline) {
                        st.offline = false;
                        st.lastOnline = true;
                        root.setState(modelData, st);
                        root.notify("normal", "network-transmit-receive",
                                    modelData + " is back online",
                                    "Reachable on Tailscale again.");
                    } else if (!st.lastOnline) {
                        st.lastOnline = true;
                        root.setState(modelData, st);
                    }
                } else {
                    root.clearRaw(modelData);
                    if (root.watching && (seenOnline || st.lastOnline) && !st.offline && root.localNetHealthy()) {
                        if (!offlineConfirm.running)
                            offlineConfirm.start();
                    }
                }
            }

            onOnlineChanged: checkOnline()
            onPeerChanged: checkOnline()

            readonly property Connections stateConn: Connections {
                target: root
                function onStateLoadedChanged() {
                    if (root.stateLoaded)
                        machine.checkOnline();
                }
                function onRefresh() {
                    machine.ask();
                }
            }

            // Confirm offline after offlineHoldMs (and one fresh Tailscale check)
            // so a momentary Wi-Fi blip never triggers a false alarm.
            readonly property Timer offlineConfirm: Timer {
                id: offlineConfirm
                interval: root.offlineHoldMs
                onTriggered: {
                    if (!root.watching || !root.stateLoaded || machine.online || !machine.peer)
                        return;
                    if (!root.localNetHealthy())
                        return;
                    const st = root.stateOf(machine.modelData);
                    if (st.offline)
                        return;
                    st.offline = true;
                    st.lastOnline = false;
                    root.setState(machine.modelData, st);
                    root.notify(st.wornOut ? "critical" : "normal",
                                "network-offline",
                                machine.modelData + " is offline",
                                st.wornOut
                                    ? "Lost connection — battery is worn out, check its power cord."
                                    : "No longer reachable on Tailscale.");
                }
            }

            // Halfway into the offline hold, ask Tailscale once more so we have
            // fresh peer state before firing.
            readonly property Timer offlineRecheck: Timer {
                running: offlineConfirm.running
                interval: Math.max(500, Math.floor(root.offlineHoldMs / 2))
                onTriggered: Tailscale.refresh()
            }

            readonly property Timer timer: Timer {
                running: machine.wanted
                interval: machine.pollMs
                repeat: true
                triggeredOnStart: true
                onTriggered: machine.ask()
            }

            readonly property Process process: Process {
                id: asker
                stdout: StdioCollector {
                    onStreamFinished: root.take(machine.modelData, text)
                }
            }

            Component.onCompleted: checkOnline()
        }
    }
}
