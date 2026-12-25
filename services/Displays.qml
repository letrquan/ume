pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "binds.js" as Binds
import "displays.js" as Dp

// The screens, for Settings › Displays: what each one is and how mango shows
// it, and changing its scale, rotation, resolution and refresh.
//
// Reading (refresh(): when the page opens, after a change, when Qt sees the
// screens change): scripts/displays-info.sh prints mango's screens (`mmsg
// get all-monitors`: name, place, size in the layout, scale), mango's config
// (its monitor_rule lines), each connected screen's EDID and sizes from
// /sys/class/drm (the maker, model, inches, its own mode), and, when it's
// installed, `wlr-randr --json` (every mode with its refresh, the rotation).
// Without wlr-randr the rotation is Qt's (the screen's orientation, as
// services/AutoRotate.qml reads it) and the sizes come from the kernel's list.
//
// Changing: mango has no command for a screen's scale or rotation; a
// monitor_rule added with `mmsg dispatch setoption,monitor_rule,<rule>`
// (as AutoRotate turns the screen) is applied at once. Rules set no field
// "as it is" (no scale means 1), so each one carries the screen's mode,
// scale and rotation, plus whatever mango's own rule for it sets
// (displays.js rule()). After a change a bar asks to keep it (`pending`,
// `secondsLeft`); not kept in 15 s (or Revert): the rule before goes back.
//
// Keeping: the rules go into a file of the shell's own, mine-displays.conf
// next to mango's config.conf (one line per screen; others there stay).
// mango only reads it when its config sources it:
//   source_optional=./mine-displays.conf      (at the end of shell-mine.conf)
// and then (auto_reload_config) reads it again as soon as it's written. A
// reload drops the rules setoption added, so until it's sourced a kept change
// lasts until mango next reloads (the wallpaper's colors do that). At login
// mango takes the FIRST rule that fits a screen, so an earlier one (the
// eDP-1 line in config.conf) wins there: `loginRule` says which.
//
// MINE_BINDS_CONFIG (tests): another mango config.conf (mine-displays.conf
// goes next to it); MINE_DISPLAYS_FILE: another file to save to;
// MINE_DISPLAYS_DRYRUN=1: dispatches logged, not run; MINE_DISPLAYS_KEEP_MS:
// how long the bar waits (15000); MINE_DISPLAYS_INTERNAL: a screen to call
// built-in (besides eDP-*, LVDS-*, DSI-*); MINE_DISPLAYS_RANDR and
// MINE_DISPLAYS_SYSFS (displays-info.sh).
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_DISPLAYS_DRYRUN") === "1"
    readonly property int keepMs: Number(Quickshell.env("MINE_DISPLAYS_KEEP_MS") || 15000)
    readonly property string internalName: Quickshell.env("MINE_DISPLAYS_INTERNAL") ?? ""
    readonly property string configPath: Quickshell.env("MINE_BINDS_CONFIG")
        || (Quickshell.env("HOME") + "/.config/mango/config.conf")
    readonly property string savedPath: Quickshell.env("MINE_DISPLAYS_FILE")
        || (configPath.substring(0, configPath.lastIndexOf("/")) + "/mine-displays.conf")

    // The scales the page offers.
    readonly property var scales: [1, 1.25, 1.5, 1.75, 2]

    // [{ name, internal, active (has the focus), x, y, width, height (in the
    //    layout), scale, rr (0-3, -1 unknown), pixelWidth, pixelHeight,
    //    refresh (0 unknown), maker, model, inches, sizes: [{ width, height,
    //    preferred }], modes: [{ width, height, refresh }] (with refresh;
    //    [] without wlr-randr), rule (mango's own, the last that fits),
    //    loginRule (the first: what mango uses at login) }]
    property var outputs: []
    // Changes only when a screen comes or goes, or what can be changed does
    // (the page is built from it): [{ name, internal, sizes, modes }] (counts).
    property string shape: ""
    property var shapeList: []
    property bool loaded: false
    // mine-displays.conf: is mango reading it, and its lines by screen.
    property bool sourced: false
    property var saved: ({})
    property var rules: []

    function byName(name) {
        return outputs.find(o => o.name === name) ?? null;
    }

    // mine-displays.conf's rule for this screen ("" if none).
    function nameKey(name) {
        return "^" + name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "$";
    }
    function savedRule(name) {
        return saved[nameKey(name)] ?? "";
    }

    function isInternal(name) {
        return /^(eDP|LVDS|DSI)-/.test(name) || (internalName !== "" && name === internalName);
    }

    // ---- Reading ------------------------------------------------------------------------
    function refresh() {
        if (reader.running) {
            again = true;
            return;
        }
        reader.running = true;
    }
    property bool again: false

    Process {
        id: reader
        command: ["sh", Quickshell.shellDir + "/scripts/displays-info.sh", root.configPath]
        stdout: StdioCollector {
            onStreamFinished: root.take(text)
        }
        onExited: {
            if (root.again) {
                root.again = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    function take(text) {
        const parts = Dp.sections(text);
        let mons = [];
        try {
            mons = JSON.parse(parts.mmsg.trim() || "{}").monitors ?? [];
        } catch (e) {
            console.warn("displays: can't read mango's screens");
        }
        let randr = [];
        try {
            randr = parts.randr.trim() !== "" ? JSON.parse(parts.randr) : [];
        } catch (e) {
            randr = [];
        }
        const lines = Binds.lines(parts.config);
        const list = Dp.rules(lines);
        sourced = lines.some(l => l.marker && l.file === root.savedPath);
        rules = list;

        const outs = mons.map(m => {
            const r = randr.find(h => h.name === m.name) ?? null;
            const d = parts.drm[m.name] ?? null;
            const e = d ? Dp.edid(d.edid) : null;
            const screen = Quickshell.screens.find(s => s.name === m.name) ?? null;
            const current = r?.modes?.find(x => x.current) ?? null;
            // Rotation: wlr-randr's, else Qt's view of the screen (landscape panels).
            let rr = r ? Dp.transformOf(r.transform) : -1;
            if (rr < 0 && screen) {
                const o = screen.orientation;
                rr = o === Qt.PortraitOrientation ? 1 : o === Qt.InvertedLandscapeOrientation ? 2 : o === Qt.InvertedPortraitOrientation ? 3 : 0;
            }
            const turned = rr === 1 || rr === 3 || rr === 5 || rr === 7;
            const modes = (r?.modes ?? []).map(x => ({ width: x.width, height: x.height, refresh: x.refresh, preferred: x.preferred === true }));
            const sizes = modes.length > 0 ? Dp.sizes(modes)
                : Dp.sizes((d?.modes ?? []).map(Dp.size).filter(x => x).map((x, i) => ({ width: x.width, height: x.height, preferred: i === 0 })));
            // The mode in use: wlr-randr's, else the layout size times the scale,
            // onto a size the screen has (2560 / 1.5 is 1706 in the layout: 2559).
            let pw = current ? current.width : Math.round((turned ? m.height : m.width) * m.scale);
            let ph = current ? current.height : Math.round((turned ? m.width : m.height) * m.scale);
            if (!current) {
                const near = sizes.concat(e?.timings ?? []).find(s => Math.abs(s.width - pw) <= 3 && Math.abs(s.height - ph) <= 3);
                if (near) {
                    pw = near.width;
                    ph = near.height;
                }
            }
            // Refresh: wlr-randr's, else the screen's own timing when that's the size in use.
            let refresh = current?.refresh ?? 0;
            if (!refresh && e && e.timings.length > 0 && e.timings[0].width === pw && e.timings[0].height === ph)
                refresh = e.timings[0].refresh;
            const out = {
                name: m.name, internal: isInternal(m.name), active: m.active === true,
                x: m.x, y: m.y, width: m.width, height: m.height, scale: m.scale, rr: rr,
                vrr: m.is_vrr === true, hdr: m.is_hdr === true,
                pixelWidth: pw, pixelHeight: ph, refresh: refresh,
                maker: r?.make || e?.maker || "", model: (e?.model || r?.model || screen?.model || ""),
                inches: e?.inches ?? (r?.physical_size?.width > 0 ? Math.round(Math.hypot(r.physical_size.width, r.physical_size.height) / 25.4 * 10) / 10 : 0),
                rule_make: r?.make ?? null, rule_model: r?.model ?? null, rule_serial: r?.serial ?? null,
                sizes: sizes, modes: modes, edidTimings: e?.timings ?? []
            };
            out.rule = Dp.lastRule(list, out);
            out.loginRule = Dp.firstRule(list, out);
            return out;
        });
        // The built-in screen first, then left to right.
        outs.sort((a, b) => (b.internal - a.internal) || (a.x - b.x) || (a.y - b.y));

        const mine = {};
        for (const r of list)
            if (r.file === root.savedPath)
                mine[Dp.field(r.fields, "name") ?? ""] = r.value;
        // Not sourced: read the file itself (its lines aren't in mango's config).
        if (!sourced)
            savedFile.load();
        else
            saved = mine;

        outputs = outs;
        const s = outs.map(o => o.name + ":" + o.sizes.length + ":" + o.modes.length).join(" ");
        if (s !== shape) {
            shapeList = outs.map(o => ({ name: o.name, internal: o.internal, sizes: o.sizes.length, modes: o.modes.length }));
            shape = s;
        }
        loaded = true;
    }

    // mine-displays.conf as it is (StateFile: never through a link).
    StateFile {
        id: savedFile
        path: root.savedPath
        onLoaded: text => {
            const out = {};
            for (const l of text.split("\n")) {
                const m = /^\s*monitor_rule\s*=\s*(.*)$/.exec(l);
                if (m)
                    out[Dp.field(Dp.fields(m[1]), "name") ?? ""] = m[1].trim();
            }
            root.saved = out;
            root.savedText = text;
        }
        onSaved: ok => {
            root.lastSaveOk = ok;
            root.refresh();
        }
    }
    property string savedText: ""
    property bool lastSaveOk: true

    // While the page is on screen (`watching`, DisplaysPage): mango's own
    // stream of its screens, so a change from elsewhere (a reload, a screen
    // turned) shows. It says something on every focus or workspace change
    // too; only a new place, size or scale reads everything again.
    property bool watching: false
    property string heardShape: ""
    Process {
        running: root.watching
        command: ["mmsg", "watch", "all-monitors"]
        stdout: SplitParser {
            onRead: line => {
                let mons = null;
                try {
                    mons = JSON.parse(line).monitors;
                } catch (e) {
                    return;
                }
                if (!mons)
                    return;
                const s = mons.map(m => [m.name, m.x, m.y, m.width, m.height, m.scale].join(" ")).join("|");
                if (s !== root.heardShape) {
                    root.heardShape = s;
                    settleTimer.restart();
                }
            }
        }
    }

    // Qt sees the screens change (one plugged in, a new scale or rotation).
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.loaded)
                settleTimer.restart();
        }
    }
    Timer {
        id: settleTimer
        interval: 300
        onTriggered: root.refresh()
    }

    // ---- Changing -----------------------------------------------------------------------
    // The rule each screen had before the changes waiting to be kept, and
    // the ones sent since: { "<name>": "<rule>" }.
    property var before: ({})
    property var after: ({})
    readonly property bool pending: Object.keys(after).length > 0
    property int secondsLeft: 0
    // Every dispatch (tests read it).
    property var sent: []

    // change: { scale, rr, width, height, refresh } (any of them).
    function apply(name, change) {
        const out = byName(name);
        if (!out)
            return;
        const b = Object.assign({}, before);
        // A rule without a mode leaves the mode as it is: the way back from a
        // new mode names the old one.
        const mode = change.width !== undefined || change.refresh !== undefined;
        if (b[name] === undefined)
            b[name] = Dp.rule(out.rule, out, mode && out.refresh > 0 ? { width: out.pixelWidth, height: out.pixelHeight, refresh: out.refresh } : {});
        // Over a change still waiting: on top of what was sent.
        const base = after[name] !== undefined ? { fields: Dp.fields(after[name]) } : out.rule;
        const now = Object.assign({}, out, after[name] !== undefined ? fromRule(after[name], out) : {});
        const next = Dp.rule(base, now, change);
        const a = Object.assign({}, after);
        a[name] = next;
        before = b;
        after = a;
        dispatch(next);
        secondsLeft = Math.ceil(keepMs / 1000);
        countdown.restart();
        keepTimer.interval = keepMs;
        keepTimer.restart();
        settleTimer.restart();
    }

    // What a rule sets, as the screen's values (to build the next one on).
    function fromRule(rule, out) {
        const f = Dp.fields(rule);
        const v = {};
        const n = k => Dp.field(f, k);
        if (n("scale") !== undefined)
            v.scale = Number(n("scale"));
        if (n("rr") !== undefined)
            v.rr = Number(n("rr"));
        if (n("width") !== undefined && n("height") !== undefined) {
            v.pixelWidth = Number(n("width"));
            v.pixelHeight = Number(n("height"));
        }
        if (n("refresh") !== undefined)
            v.refresh = Number(n("refresh"));
        return v;
    }

    function dispatch(rule) {
        const cmd = ["mmsg", "dispatch", "setoption,monitor_rule," + rule];
        sent = sent.concat([rule]);
        if (dryRun) {
            console.log("displays (dry run): " + JSON.stringify(cmd));
            return;
        }
        Quickshell.execDetached(cmd);
    }

    // Keep: the changed screens' rules go into mine-displays.conf.
    function keep() {
        if (!pending)
            return;
        const lines = Object.assign({}, saved);
        for (const name in after)
            lines[nameKey(name)] = after[name];
        const text = "# Settings › Displays (my shell) writes this file: one monitor_rule per screen.\n"
            + "# mango reads it once its config has  source_optional=./mine-displays.conf\n"
            + Object.keys(lines).sort().map(k => "monitor_rule=" + lines[k]).join("\n") + "\n";
        saved = lines;
        savedText = text;
        stopWaiting();
        if (dryRun) {
            console.log("displays (dry run): save " + root.savedPath + "\n" + text);
            return;
        }
        savedFile.save(text);
    }

    // Revert (or not kept in time): the rules before, back.
    function revert() {
        if (!pending)
            return;
        const back = before;
        stopWaiting();
        for (const name in back)
            dispatch(back[name]);
        settleTimer.restart();
    }

    function stopWaiting() {
        keepTimer.stop();
        countdown.stop();
        secondsLeft = 0;
        before = {};
        after = {};
    }

    Timer {
        id: keepTimer
        onTriggered: root.revert()
    }
    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: root.secondsLeft = Math.max(0, root.secondsLeft - 1)
    }
}
