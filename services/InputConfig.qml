pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The touchpad and the mouse, for Settings → Touchpad & mouse: mango's own
// settings for them (tap_to_click, trackpad_natural_scrolling, ...), which
// mango gives every device of the kind (libinput).
//
// The shell never edits mango's config.conf. It writes its own file,
// ~/.config/mango/mine-input.conf (next to the config), which mango reads
// after config.conf: shell-mine.conf ends with
//   source_optional=./mine-input.conf
// and in mango a key read later wins over the same key read before (each
// line just sets the value; a source= file is read where its line is).
// _optional: no file there (before the first change) is no error.
// After each save `mmsg dispatch reload_config`: mango puts the settings on
// the devices again (its reload does, for every pointer). mango also
// reloads by itself when a file it read changes (auto_reload_config, on by
// default), so that's a second reload, which changes nothing more.
//
// The first change seeds the file with what the config sets now (the keys
// config.conf has, as they are), so the only difference is the change. Keys
// the config doesn't have show mango's own default (from its source,
// set_value_default) and go in the file once you change them. "Back to the
// config" writes the file with the config's values again.
//
// What's read: the config with every source= file in its place
// (scripts/mango-binds.sh), so the last line for a key is the one mango
// uses; the shell's own file is read by itself too (StateFile), so the page
// shows its values even when mango doesn't read it (`sourced` false: the
// page says so) or something read after it sets the same key (`later`).
// Only once the page (or a search) shows a row, and each time the page comes back.
//
// Tests: MINE_INPUT_DRYRUN=1 (nothing is written or reloaded: logged, and
// the page shows the change), MINE_INPUT_CONFIG (another mango config;
// else MINE_BINDS_CONFIG, like the cheat sheet), MINE_INPUT_FILE (the
// shell's file; else mine-input.conf next to the config).
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_INPUT_DRYRUN") === "1"
    readonly property string configPath: Quickshell.env("MINE_INPUT_CONFIG") || Quickshell.env("MINE_BINDS_CONFIG")
        || (Quickshell.env("HOME") + "/.config/mango/config.conf")
    readonly property string filePath: Quickshell.env("MINE_INPUT_FILE")
        || (configPath.replace(/\/[^\/]*$/, "") + "/mine-input.conf")
    readonly property var reloadCommand: ["mmsg", "dispatch", "reload_config"]

    // Every key the page has, in the file's order, with mango 0.18's default
    // and its range (mango clamps to it).
    readonly property var keys: [
        { key: "tap_to_click", def: 1, min: 0, max: 1 },
        { key: "tap_and_drag", def: 1, min: 0, max: 1 },
        { key: "trackpad_natural_scrolling", def: 0, min: 0, max: 1 },
        { key: "trackpad_scroll_factor", def: 1, min: 0.1, max: 10, real: true },
        { key: "trackpad_disable_while_typing", def: 1, min: 0, max: 1 },
        { key: "trackpad_click_method", def: 1, min: 0, max: 2 },
        { key: "trackpad_accel_speed", def: 0, min: -1, max: 1, real: true },
        { key: "trackpad_accel_profile", def: 2, min: 0, max: 2 },
        { key: "mouse_natural_scrolling", def: 0, min: 0, max: 1 },
        { key: "axis_scroll_factor", def: 1, min: 0.1, max: 10, real: true },
        { key: "mouse_accel_speed", def: 0, min: -1, max: 1, real: true },
        { key: "mouse_accel_profile", def: 2, min: 0, max: 2 },
        { key: "mouse_left_handed", def: 0, min: 0, max: 1 }
    ]
    function spec(key) {
        return keys.find(k => k.key === key) ?? null;
    }

    // ---- What was read ------------------------------------------------------------------
    property var configValues: ({})       // what the config sets (without the shell's file)
    property var fileValues: ({})         // what the shell's file says
    property bool fileExists: false
    property bool sourced: false          // mango reads the shell's file (seen in the config)
    property var later: []                // keys something read after it sets again
    property bool configKnown: false
    property bool fileKnown: false
    readonly property bool ready: configKnown && fileKnown
    property string problem: ""

    // The value the page shows: the shell's file, else the config, else mango's default.
    function value(key) {
        return fileValues[key] ?? configValues[key] ?? spec(key)?.def ?? 0;
    }

    // What the page says about it all.
    readonly property string status: {
        if (problem !== "")
            return problem;
        if (!ready)
            return "Reading mango's config…";
        if (!fileExists)
            return "As mango's config.conf sets them. A change goes in " + shortPath(filePath) + ", which mango reads after it";
        if (!sourced)
            return "mango doesn't read " + shortPath(filePath) + " yet: add source_optional=./mine-input.conf at the end of shell-mine.conf";
        const over = later.filter(k => fileValues[k] !== undefined);
        if (over.length > 0)
            return "Read after the shell's file, mango's config sets " + over.join(", ") + " again: those stay as it says";
        return "In " + shortPath(filePath) + "; mango takes a change at once";
    }
    function shortPath(p) {
        const home = Quickshell.env("HOME");
        return home && p.startsWith(home + "/") ? "~" + p.slice(home.length) : p;
    }

    // ---- Reading ------------------------------------------------------------------------
    // Made when a row first wants a value (the page, or a search showing
    // one), so read then, and again each time the page comes back.
    readonly property bool wanted: SettingsState.open && SettingsState.section === "input"
    onWantedChanged: if (wanted) refresh()
    Component.onCompleted: refresh()

    // `fresh` (after a save): a read already running may be from before it.
    property bool again: false
    function refresh(fresh) {
        file.load();
        if (expand.running) {
            if (fresh)
                again = true;
            return;
        }
        expand.running = true;
    }

    StateFile {
        id: file
        path: root.filePath
        onLoaded: text => {
            // A change not saved yet is newer than what's on disk.
            if (root.pendingSave)
                return;
            root.fileExists = text !== "";
            root.fileValues = root.parse(text);
            root.fileKnown = true;
        }
        onRefused: why => {
            root.problem = root.shortPath(root.filePath) + " is " + why + "; the next change puts a plain file there";
            root.fileExists = false;
            root.fileValues = {};
            root.fileKnown = true;
        }
        onSaved: ok => root.savedFile(ok)
    }

    // key=value lines (a # starts a comment) -> { key: number }, only our keys.
    function parse(text) {
        const out = {};
        for (const raw of String(text).split("\n")) {
            const m = /^\s*([a-z_]+)\s*=\s*([^#]*)/.exec(raw);
            if (!m || !spec(m[1]))
                continue;
            const v = Number(m[2].trim());
            if (m[2].trim() !== "" && !isNaN(v))
                out[m[1]] = v;
        }
        return out;
    }

    // "/a/./b//c" -> "/a/b/c", so the script's paths compare with ours.
    function clean(p) {
        return String(p).replace(/\/(\.\/)+/g, "/").replace(/\/{2,}/g, "/");
    }

    Process {
        id: expand
        command: ["sh", Quickshell.shellDir + "/scripts/mango-binds.sh", root.configPath]
        stdout: StdioCollector {
            onStreamFinished: root.takeConfig(text)
        }
        onExited: {
            if (root.again) {
                root.again = false;
                running = true;
            }
        }
    }

    function takeConfig(text) {
        const ours = clean(filePath);
        const found = {};
        const after = {};
        let inOurs = false;
        let seen = false;
        for (const line of text.split("\n")) {
            if (line.startsWith("\u0001file ")) {
                inOurs = clean(line.slice(6)) === ours;
                if (inOurs) {
                    seen = true;
                    for (const k in after)
                        delete after[k];
                }
                continue;
            }
            const one = parse(line);
            for (const k in one) {
                if (inOurs)
                    continue;
                found[k] = one[k];
                if (seen)
                    after[k] = true;
            }
        }
        configValues = found;
        sourced = seen;
        later = Object.keys(after);
        configKnown = true;
    }

    // ---- Changing -----------------------------------------------------------------------
    function set(key, v) {
        const s = spec(key);
        if (!s || !ready || isNaN(Number(v)))
            return;
        let n = Math.max(s.min, Math.min(s.max, Number(v)));
        n = s.real ? Math.round(n * 100) / 100 : Math.round(n);
        if (fileExists && fileValues[key] === n)
            return;
        // The first change: what the config sets now, plus this.
        const next = Object.assign({}, fileExists || pendingSave ? fileValues : seed());
        next[key] = n;
        fileValues = next;
        fileExists = true;
        schedule();
    }
    function flip(key) {
        set(key, value(key) ? 0 : 1);
    }

    // The config's values for our keys (only the ones it sets).
    function seed() {
        const out = {};
        for (const k of keys)
            if (configValues[k.key] !== undefined)
                out[k.key] = configValues[k.key];
        return out;
    }

    // "Back to the config": the file holds the config's values again.
    function restore() {
        if (!ready)
            return;
        fileValues = seed();
        fileExists = true;
        schedule();
    }

    function text() {
        const lines = [
            "# Touchpad and mouse, from the shell's Settings (Touchpad & mouse).",
            "# The shell writes this whole file again on each change there.",
            "# mango reads it after config.conf (source_optional=./mine-input.conf",
            "# at the end of shell-mine.conf), so these win over the same keys there."
        ];
        for (const k of keys) {
            const v = fileValues[k.key];
            if (v !== undefined)
                lines.push(k.key + "=" + (k.real ? String(Math.round(v * 100) / 100) : String(Math.round(v))));
        }
        return lines.join("\n") + "\n";
    }

    // A slider sends many values: saved (and mango reloaded) once it rests.
    property bool pendingSave: false
    function schedule() {
        pendingSave = true;
        problem = "";
        saveTimer.restart();
    }
    Timer {
        id: saveTimer
        interval: 400
        onTriggered: root.save()
    }
    function save() {
        if (dryRun) {
            console.log("input (dry run): would write", filePath, JSON.stringify(text()));
            console.log("input (dry run): would run", JSON.stringify(reloadCommand));
            pendingSave = false;
            return;
        }
        file.save(text());
    }
    function savedFile(ok) {
        pendingSave = false;
        if (!ok) {
            problem = "Couldn't write " + shortPath(filePath);
            return;
        }
        if (reload.running)
            reload.again = true;
        else
            reload.running = true;
    }

    Process {
        id: reload
        property bool again: false
        command: root.reloadCommand
        onExited: code => {
            if (code !== 0)
                console.warn("input:", JSON.stringify(root.reloadCommand), "->", code);
            if (again) {
                again = false;
                running = true;
                return;
            }
            // Is the file read now (and nothing after it)? Read the config again.
            root.refresh(true);
        }
    }
}
