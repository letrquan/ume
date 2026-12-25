pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Services.UPower
import qs.common

// The shell's own commands, for the launcher (Style.launcherActions):
// typing "night", "dark", "record", "screenshot", "lock", "wifi", "silent",
// "keep awake", "color", "airplane", "hotspot", "timer 10", "power",
// "shut down"… lists them (services/Apps.qml, kind "action"), with their
// state as the second line where they have one ("On", "Off"); Enter runs
// it, right here in the shell, through the same services the control
// center's tiles use (so their dry-run flags hold: MINE_NIGHT_DRYRUN,
// MINE_CC_DRYRUN, MINE_RECORD_DRYRUN…).
//
// Shut down, Restart, Log out (and Restart to Windows, Switch to GNOME)
// never act from here: they open the power menu with that button picked,
// which still asks for its second press. Screenshots, recording, the color
// picker and the lock wait until the launcher has gone back into the bar,
// so it isn't in the picture.
//
// ADDING ONE is a line in `table` below:
//     { id, title (or arg => title), words (lower case; "timer" with
//       takesArg: true also finds "timer 10" and passes "10"), icon,
//       detail: () => the second line ("On", "Off", "" for none),
//       available: () => false hides it (optional),
//       later: true waits for the launcher to go (optional),
//       run: arg => … }
Singleton {
    id: root

    // ---- The actions -----------------------------------------------------------------
    readonly property var table: [
        { id: "nightlight", title: "Night light", icon: "nightlight",
          words: ["night light", "night shift", "warm colors", "blue light"],
          detail: () => !NightLight.available ? "Install wlsunset" : NightLight.isOn ? "On" : "Off",
          run: () => NightLight.toggle() },
        { id: "darkmode", title: "Dark mode", icon: () => Theme.dark ? "dark_mode" : "light_mode",
          words: ["dark mode", "light mode", "theme"],
          detail: () => Theme.mode === "auto" ? "Auto · " + (Theme.dark ? "night" : "day") : Theme.dark ? "On" : "Off",
          run: () => Theme.toggle() },
        { id: "silent", title: "Silent", icon: () => Notifs.dnd ? "do_not_disturb_on" : "notifications",
          words: ["silent", "dnd", "do not disturb", "quiet", "mute notifications"],
          detail: () => Notifs.dnd ? "On" : "Off",
          run: () => Notifs.toggleDnd() },
        { id: "awake", title: "Keep awake", icon: "coffee",
          words: ["keep awake", "awake", "stay awake", "caffeine", "coffee"],
          detail: () => Idle.keepAwake ? "On" : "Off",
          run: () => Idle.keepAwake = !Idle.keepAwake },
        { id: "keeprunning", title: "Keep running with the lid shut", icon: "laptop_chromebook",
          words: ["keep running", "lid", "lid shut", "lid closed", "close the lid", "clamshell", "gập máy", "gap may"],
          detail: () => Lid.keepRunning ? "On" : "Off",
          run: () => Lid.toggle() },
        // Waits for the launcher to go; any input after that brings it back.
        { id: "screenoff", title: "Screen off", icon: "desktop_access_disabled",
          words: ["screen off", "turn off the screen", "display off", "monitor off", "blank screen", "tắt màn hình", "tat man hinh"],
          detail: () => "The laptop keeps running", later: true,
          run: () => Idle.screenOffNow() },
        { id: "wifi", title: "Wi-Fi", icon: () => Networking.wifiEnabled ? "wifi" : "wifi_off",
          words: ["wifi", "wi-fi", "wireless", "wlan"],
          detail: () => !Networking.wifiEnabled ? "Off" : ControlState.wifiNetwork?.name ?? "On",
          run: () => ControlState.setWifi(!Networking.wifiEnabled) },
        { id: "bluetooth", title: "Bluetooth", icon: () => ControlState.adapter?.enabled ? "bluetooth" : "bluetooth_disabled",
          words: ["bluetooth", "bt"],
          available: () => ControlState.adapter !== null,
          detail: () => ControlState.adapter?.enabled ? "On" : "Off",
          run: () => ControlState.setBluetooth(!(ControlState.adapter?.enabled ?? false)) },
        { id: "airplane", title: "Airplane mode", icon: () => Airplane.on ? "airplanemode_active" : "airplanemode_inactive",
          words: ["airplane mode", "flight mode", "aeroplane", "plane mode"],
          detail: () => Airplane.busy !== "" || Airplane.error !== "" ? Airplane.detail : Airplane.on ? "On" : "Off",
          run: () => Airplane.toggle() },
        // On and off; when it would leave your Wi-Fi network (or isn't known
        // yet), its page in the control center, which says so first.
        { id: "hotspot", title: "Hotspot", icon: "wifi_tethering",
          words: ["hotspot", "tethering", "share connection", "share wi-fi"],
          detail: () => !Hotspot.known ? "" : Hotspot.on ? "On" : Hotspot.leaving !== "" ? "Leaves " + Hotspot.leaving : Hotspot.detail,
          run: () => {
              if (Hotspot.busy !== "")
                  return;
              if (Hotspot.on)
                  Hotspot.setOn(false);
              else if (!Hotspot.known || Hotspot.leaving !== "")
                  ControlState.show("hotspot", LauncherState.screen);
              else
                  Hotspot.setOn(true);
          } },
        { id: "powermode", title: "Power mode", icon: "balance",
          words: ["power mode", "power profile", "performance", "power saver", "battery saver", "balanced"],
          detail: () => PowerProfiles.profile === PowerProfile.PowerSaver ? "Saver"
                      : PowerProfiles.profile === PowerProfile.Performance ? "Performance" : "Balanced",
          run: () => ControlState.nextProfile() },
        { id: "screenshot", title: "Screenshot", icon: "screenshot_region",
          words: ["screenshot", "screen shot", "capture", "snip", "print screen"],
          detail: () => "Pick a region", later: true,
          run: () => Screenshot.region() },
        { id: "screenshot-window", title: "Screenshot of a window", icon: "select_window",
          words: ["screenshot window", "window screenshot"],
          detail: () => "", later: true,
          run: () => Screenshot.window() },
        { id: "screenshot-screen", title: "Screenshot of the screen", icon: "fullscreen",
          words: ["screenshot screen", "full screenshot"],
          detail: () => "", later: true,
          run: () => Screenshot.screen() },
        { id: "copytext", title: "Copy text from the screen", icon: "text_fields",
          words: ["copy text", "ocr", "read text", "text from screen"],
          detail: () => "Pick a region", later: true,
          run: () => Screenshot.text() },
        { id: "record", title: () => Recorder.recording ? "Stop recording" : "Record the screen", icon: "screen_record",
          words: ["record", "recording", "screen record", "video"],
          detail: () => Recorder.recording ? "Recording" : "",
          later: true,
          run: () => Recorder.recording ? Recorder.stop() : Recorder.start("screen") },
        { id: "record-region", title: "Record a region", icon: "screen_record",
          words: ["record region", "record a region"],
          available: () => !Recorder.recording,
          detail: () => "", later: true,
          run: () => Recorder.start("region") },
        { id: "picker", title: "Pick a color", icon: "colorize",
          words: ["color picker", "colour picker", "pick a color", "eyedropper", "hex"],
          detail: () => ColorPicker.last !== "" ? "Last " + ColorPicker.last : "", later: true,
          run: () => ColorPicker.pick() },
        // "timer 10", "timer 1h 30m", "timer 90s" start one that long.
        { id: "timer", takesArg: true, icon: "hourglass_top",
          title: arg => arg ? "Start a " + Timers.lengthText(Timers.parseLength(arg)) + " timer" : "Timer",
          words: ["timer", "countdown"],
          // (no live count: a new second line every second would redraw the list)
          detail: arg => arg ? "Ends at " + Qt.formatTime(new Date(Date.now() + Timers.parseLength(arg)), "HH:mm")
                      : Timers.ringing && Timers.ringKind === "timer" ? "Done · Enter stops it"
                      : Timers.timerState === "running" ? "Running · ends at " + Qt.formatTime(new Date(Timers.timerEndsAt), "HH:mm")
                      : Timers.timerState === "paused" ? "Paused · " + Timers.clockText(Math.ceil(Timers.timerLeftPaused / 1000)) + " left"
                      : "Starts " + Timers.lengthText(Timers.lastLength),
          valid: arg => !arg || Timers.parseLength(arg) > 0,
          run: arg => {
              if (arg)
                  Timers.startTimer(Timers.parseLength(arg));
              else if (Timers.ringing && Timers.ringKind === "timer")
                  Timers.stopRing();
              else
                  Timers.toggleTimer();
          } },
        { id: "stopwatch", title: "Stopwatch", icon: "timer",
          words: ["stopwatch", "stop watch"],
          detail: () => Timers.swRunning ? "Running" : Timers.swStarted ? "Paused" : "Off",
          run: () => Timers.toggleStopwatch() },
        { id: "alarm", title: "Alarms", icon: "alarm",
          words: ["alarm", "alarms", "wake me"],
          detail: () => Timers.nextAlarm ? "Next " + Timers.whenText(Timers.nextAlarm.at) : "No alarm set",
          run: () => {
              Timers.pageTab = "alarms";
              ControlState.show("timers", LauncherState.screen);
          } },
        { id: "lock", title: "Lock", icon: "lock",
          words: ["lock", "lock screen", "lock the screen"],
          detail: () => "", later: true,
          run: () => Idle.lock() },
        { id: "sleep", title: "Sleep", icon: "bedtime",
          words: ["sleep", "suspend"],
          detail: () => "",
          run: () => SessionState.run("suspend") },
        { id: "power", title: "Power menu", icon: "power_settings_new",
          words: ["power", "power menu", "session"],
          detail: () => "",
          run: () => SessionState.show() },
        { id: "logout", title: "Log out", icon: "logout",
          words: ["log out", "logout", "sign out"],
          detail: () => "In the power menu",
          run: () => root.menuAt("logout") },
        { id: "reboot", title: "Restart", icon: "restart_alt",
          words: ["restart", "reboot"],
          detail: () => "In the power menu",
          run: () => root.menuAt("reboot") },
        { id: "poweroff", title: "Shut down", icon: "power_settings_new",
          words: ["shut down", "shutdown", "power off", "poweroff"],
          detail: () => "In the power menu",
          run: () => root.menuAt("poweroff") },
        { id: "windows", title: "Restart to Windows", icon: "window",
          words: ["restart to windows", "windows", "boot windows"],
          available: () => root.inMenu("windows"),
          detail: () => "In the power menu",
          run: () => root.menuAt("windows") },
        { id: "gnome", title: "Switch to GNOME", icon: "swap_horiz",
          words: ["switch to gnome", "gnome"],
          available: () => root.inMenu("gnome"),
          detail: () => "In the power menu",
          run: () => root.menuAt("gnome") }
    ]

    function inMenu(id) {
        return SessionState.actions.some(a => a.id === id);
    }
    // The power menu, on that button (SessionState.showAt; without it, the
    // menu as it opens).
    function menuAt(id) {
        if (typeof SessionState.showAt === "function")
            SessionState.showAt(id);
        else
            SessionState.show();
    }

    function valueOf(x, arg) {
        return typeof x === "function" ? x(arg) : x;
    }

    // ---- Finding -------------------------------------------------------------------------
    // How well an action fits what's typed (lower case, trimmed), on the
    // launcher's scale for an app's name (Apps.matchOf): 120 its title,
    // 110 one of its words ("dnd"), 100 the start of its title, 90 the
    // start of a word ("night" → night light), 85 the start of a word in
    // its title. A start counts from 3 letters ("sl" isn't Sleep yet,
    // "lo" isn't Lock), a whole word from 2 ("bt"). With takesArg, "timer
    // 10" is its word and then the rest. { s, arg }, s 0: not at all.
    function matchOf(a, q) {
        const none = { s: 0, arg: "" };
        if (a.available && !a.available())
            return none;
        for (const w of a.words) {
            if (a.takesArg && q.startsWith(w + " ")) {
                const arg = q.slice(w.length + 1).trim();
                return a.valid && !a.valid(arg) ? none : { s: 110, arg: arg };
            }
        }
        const title = String(valueOf(a.title, "")).toLowerCase();
        let s = 0;
        if (title === q)
            s = 120;
        else if (a.words.includes(q))
            s = 110;
        else if (q.length >= 3 && title.startsWith(q))
            s = 100;
        else if (q.length >= 3 && a.words.some(w => w.startsWith(q)))
            s = 90;
        else if (q.length >= 3 && title.split(/\s+/).some(w => w.startsWith(q)))
            s = 85;
        return { s: s, arg: "" };
    }

    // The launcher's rows for `q` (lower case, trimmed; 2 letters or
    // more), best first: [{ s, r }].
    function search(q) {
        if (q.length < 2)
            return [];
        const found = [];
        for (const a of table) {
            const m = matchOf(a, q);
            if (m.s <= 0)
                continue;
            found.push({ s: m.s, r: {
                kind: "action",
                title: valueOf(a.title, m.arg),
                subtitle: valueOf(a.detail, m.arg) ?? "",
                icon: valueOf(a.icon, m.arg),
                value: { id: a.id, arg: m.arg }
            } });
        }
        return found.sort((x, y) => y.s - x.s);
    }

    // ---- Running ---------------------------------------------------------------------------
    // From Apps.run(): { id, arg }. The launcher closes right after.
    function run(value) {
        const a = table.find(x => x.id === value?.id);
        if (!a || (a.available && !a.available()))
            return false;
        console.log("launcher: action", a.id + (value.arg ? " " + value.arg : ""));
        if (a.later) {
            pending = { a: a, arg: value.arg };
            runLater.restart();
        } else {
            a.run(value.arg);
        }
        return true;
    }

    // Once the launcher is back in the bar (as the control center's tiles
    // wait for it).
    property var pending: null
    Timer {
        id: runLater
        interval: Motion.morphOut + 150
        onTriggered: {
            const p = root.pending;
            root.pending = null;
            if (p)
                p.a.run(p.arg);
        }
    }

    // ---- The hotspot's state -----------------------------------------------------------
    // Hotspot only reads its state (nmcli) while someone shows it: from
    // when its row could show until the launcher closes or the text goes.
    property bool usingHotspot: false
    function prepare(q) {
        const want = q.length >= 2 && Style.launcherActions && matchOf(table.find(x => x.id === "hotspot"), q).s > 0;
        if (want && !usingHotspot) {
            usingHotspot = true;
            Hotspot.use(true);
        } else if (q === "" && usingHotspot) {
            usingHotspot = false;
            Hotspot.use(false);
        }
    }
}
