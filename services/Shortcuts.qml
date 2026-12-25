pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "binds.js" as Binds

// mango's keys, read from its config and its source= files
// (scripts/mango-binds.sh, services/binds.js), for three readers:
//  - the bar's tips, by what they do: keys("mine:session") -> "Super+X"
//    (binds.js shortcuts()). Read when a tip first shows (refresh()), and
//    again on a later tip a minute or more after: binds change while you
//    tweak mango.
//  - the cheat sheet (CheatSheetState): `sheet`, read again each time it
//    opens (load()).
//  - Settings › Keyboard shortcuts (settings/ShortcutsPage.qml): `groups`,
//    the same with the switchbinds (folding into a tablet), each row with
//    the file and line of its binds and its conflicts.
// One reader for all of them. A read that finds the same binds as before
// (the same text, or only other lines changed: the wallpaper's colors are in
// a sourced file too) changes nothing, so the Settings page isn't built
// again for nothing.
//
// MINE_BINDS_CONFIG (tests): another mango config.conf to read.
Singleton {
    id: root

    property var map: ({})
    property real readAt: 0

    // The cheat sheet's groups, and Settings' (see binds.js parse()).
    property var sheet: []
    property var groups: []
    property bool loaded: false
    // Every bind (a row of 1–9 counts 9), and the files they came from.
    property int count: 0
    property var files: []
    // Pairs of binds on the same keys, as mango's own check finds them:
    // [{ keys, first: { desc, file, line }, second: { … } }]; mango uses the first.
    property var conflicts: []
    // mango reads its files again by itself when one is saved
    // (auto_reload_config, on unless the config says 0).
    property bool autoReload: true

    property string text: ""
    property string sig: ""

    readonly property string configPath: Quickshell.env("MINE_BINDS_CONFIG")
        || (Quickshell.env("HOME") + "/.config/mango/config.conf")

    function keys(id) {
        return id ? (map[id] ?? "") : "";
    }

    // For the bar's tips: at most once a minute.
    function refresh() {
        const now = Date.now();
        if (reader.running || now - readAt < 60000)
            return;
        readAt = now;
        reader.running = true;
    }

    // Now (the cheat sheet or Settings opens, a file was saved).
    property bool again: false
    function load() {
        if (reader.running) {
            again = true;
            return;
        }
        readAt = Date.now();
        reader.running = true;
    }

    function take(text) {
        loaded = true;
        if (text === root.text)
            return;
        root.text = text;
        const keyMap = Binds.shortcuts(text);
        const sheetGroups = Binds.parse(text);
        const all = Binds.parse(text, { switches: true });
        let n = 0;
        const pairs = [];
        const seen = {};
        for (const g of all) {
            for (const r of g.rows) {
                n += r.where.length;
                for (const c of r.conflicts) {
                    const at = r.where[0].file + ":" + r.where[0].line;
                    const other = c.file + ":" + c.line;
                    const id = at < other ? at + "|" + other : other + "|" + at;
                    if (seen[id])
                        continue;
                    seen[id] = true;
                    const mine = { desc: r.desc, file: r.where[0].file, line: r.where[0].line };
                    const theirs = { desc: c.desc, file: c.file, line: c.line };
                    pairs.push({ keys: c.keys, first: c.before ? theirs : mine, second: c.before ? mine : theirs });
                }
            }
        }
        const list = [];
        let reload = 1;
        for (const l of Binds.lines(text)) {
            if (l.marker) {
                if (!list.includes(l.file))
                    list.push(l.file);
                continue;
            }
            const m = /^\s*auto_reload_config\s*=\s*(\S+)/.exec(l.text);
            if (m)
                reload = Number(m[1]);
        }
        const sig = JSON.stringify([all, sheetGroups, keyMap, list, reload]);
        if (sig === root.sig)
            return;
        root.sig = sig;
        map = keyMap;
        sheet = sheetGroups;
        count = n;
        files = list;
        conflicts = pairs;
        autoReload = reload !== 0;
        groups = all;
    }

    Process {
        id: reader
        command: ["sh", Quickshell.shellDir + "/scripts/mango-binds.sh", root.configPath]
        stdout: StdioCollector {
            onStreamFinished: root.take(text)
        }
        onExited: {
            if (root.again) {
                root.again = false;
                Qt.callLater(root.load);
            }
        }
    }
}
